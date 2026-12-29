#!/usr/bin/env python3
"""Tests of the Kimi guards (WP-592 F6): .codex/hooks/kimi_guard_adapter.py and
setup/install-kimi-guards.py.

Every adapter case runs the very shell command the installer writes into the Kimi config, with the
input shapes captured from Kimi CLI 1.43.0 and read from the Kimi Code 0.9.0 extension. Kimi blocks
only on exit code 2, so "allow" below means any other code.
Run: python3 .claude/hooks/tests/test-kimi-guard-adapter.py
"""
import importlib.util
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import time
from pathlib import Path

TEMPLATE = Path(__file__).resolve().parents[3]
INSTALLER = TEMPLATE / "setup" / "install-kimi-guards.py"
GUARD_NAMES = ("destructive-guard.sh", "secret-leak-block.sh", "session-open-gate.sh", "dry-run-gate.sh",
               "extensions-gate.sh", "pack-creator-spf-guard.sh", "secret-file-read-block.sh")
FAILED = []
PASSED = [0]

spec = importlib.util.spec_from_file_location("install_kimi_guards", INSTALLER)
installer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(installer)


def check(name, got, want):
    if got == want:
        PASSED[0] += 1
    else:
        FAILED.append(f"{name}: ожидалось {want!r}, получено {got!r}")


# Records name, tool and input of every call, then allows; denies a call whose input names "forbidden".
RECORDING_GUARD = """#!/usr/bin/env bash
input=$(cat)
printf '%s\\n' "$input" | jq -c --arg g "$(basename "$0")" --arg agent "${IWE_AGENT:-}" '{g: $g, agent: $agent} + .' >> "$IWE_ROOT/seen.jsonl"
case "$input" in *forbidden*) echo "запрещено пробной проверкой" >&2; exit 2 ;; esac
exit 0
"""


def make_site(real_guards=False):
    site = Path(tempfile.mkdtemp()).resolve()
    shutil.copytree(TEMPLATE / ".codex" / "hooks", site / ".codex" / "hooks",
                    ignore=shutil.ignore_patterns("__pycache__"))
    if real_guards:
        shutil.copytree(TEMPLATE / ".claude", site / ".claude", symlinks=True,
                        ignore=shutil.ignore_patterns("__pycache__"))
        shutil.copy(TEMPLATE / "update-manifest.json", site / "update-manifest.json")
    else:
        (site / ".claude" / "hooks").mkdir(parents=True)
        for name in GUARD_NAMES:
            (site / ".claude" / "hooks" / name).write_text(RECORDING_GUARD)
    subprocess.run(["git", "init", "-q", str(site)], check=True)
    return site


def call(site, tool, tool_input, cwd=None, raw=None, extra_env=None, home=None):
    """(decision, reason) of the installed hook command, as Kimi reads it."""
    cwd = str(cwd or site)
    envelope = {"hook_event_name": "PreToolUse", "session_id": "k-1", "cwd": cwd,
                "tool_name": tool, "tool_input": tool_input, "tool_call_id": "t-1"}
    env = {"PATH": os.environ["PATH"], "HOME": str(home or site), **(extra_env or {})}
    try:
        done = subprocess.run(["/bin/sh", "-c", installer.hook_command(site)], cwd=cwd, env=env,
                              input=raw if raw is not None else json.dumps(envelope),
                              capture_output=True, text=True, timeout=58)
    except subprocess.TimeoutExpired:
        return ("timeout", "")  # Kimi would allow
    return ("deny" if done.returncode == 2 else "allow", done.stderr.strip())


def seen(site):
    log = site / "seen.jsonl"
    if not log.exists():
        return []
    records = [json.loads(line) for line in log.read_text().splitlines()]
    log.unlink()
    return records


def outcome(site, tool, tool_input, **kwargs):
    seen(site)
    decision, _ = call(site, tool, tool_input, **kwargs)
    return decision, seen(site)


def test_routing_and_translation(site):
    (site / "a.txt").write_text("alpha alpha\n")
    decision, records = outcome(site, "Shell", {"command": "echo ok"})
    check("shell allow", decision, "allow")
    check("shell guards", [r["g"] for r in records],
          ["destructive-guard.sh", "secret-leak-block.sh", "session-open-gate.sh", "dry-run-gate.sh"])
    check("shell tool name", {r["tool_name"] for r in records}, {"Bash"})
    check("agent name", {r["agent"] for r in records}, {"kimi"})
    check("extension Bash routed like Shell", [r["g"] for r in outcome(site, "Bash", {"command": "ls"})[1]],
          [r["g"] for r in records])

    _, records = outcome(site, "WriteFile", {"path": "new.txt", "content": "beta\n"})
    check("write guards", [r["g"] for r in records],
          ["extensions-gate.sh", "pack-creator-spf-guard.sh", "dry-run-gate.sh"])
    check("write translated", records[0]["tool_input"], {"file_path": str(site / "new.txt"), "content": "beta\n"})

    _, records = outcome(site, "WriteFile", {"path": "a.txt", "content": "g\n", "mode": "append"})
    check("append shown as whole file", records[0]["tool_input"],
          {"file_path": str(site / "a.txt"), "old_string": "alpha alpha\n", "new_string": "alpha alpha\ng\n"})
    _, records = outcome(site, "WriteFile", {"path": "none.txt", "content": "g\n", "mode": "append"})
    check("append to a missing file is a write", records[0]["tool_name"], "Write")

    _, records = outcome(site, "StrReplaceFile", {"path": "a.txt", "edit": {"old": "alpha", "new": "delta"}})
    check("edit replaces once", records[0]["tool_input"]["new_string"], "delta alpha\n")
    _, records = outcome(site, "StrReplaceFile", {"path": "a.txt", "edit": [
        {"old": "alpha", "new": "one", "replace_all": True}, {"old": "one one", "new": "two"}]})
    check("edits applied in order", records[0]["tool_input"]["new_string"], "two\n")
    check("edit has the secret reader too", records[-1]["g"], "secret-file-read-block.sh")
    _, records = outcome(site, "Edit", {"path": str(site / "a.txt"), "old_string": "alpha", "new_string": "x",
                                        "replace_all": True})
    check("extension Edit", records[0]["tool_input"]["new_string"], "x x\n")
    check("missing old text is a deny",
          call(site, "StrReplaceFile", {"path": "a.txt", "edit": {"old": "zzz", "new": "y"}})[0], "deny")
    check("unknown write mode is a deny",
          call(site, "WriteFile", {"path": "a.txt", "content": "g", "mode": "prepend"})[0], "deny")

    for tool in ("ReadFile", "Read", "ReadMediaFile"):
        _, records = outcome(site, tool, {"path": "a.txt"})
        check(f"{tool} translated", [(r["g"], r["tool_name"], r["tool_input"]) for r in records],
              [("secret-file-read-block.sh", "Read", {"file_path": str(site / "a.txt")})])
    _, records = outcome(site, "Grep", {"pattern": "x"})
    check("grep without path searches the session folder", records[0]["tool_input"]["path"], str(site))
    check("a guard's deny reaches Kimi", call(site, "Shell", {"command": "echo forbidden"}),
          ("deny", "IWE: запрещено пробной проверкой"))


def test_scope_and_protected_files(site, elsewhere):
    for name, tool, tool_input, cwd, want, guarded in (
        ("outside workspace: not checked", "Shell", {"command": "echo forbidden"}, elsewhere, "allow", False),
        ("outside: plain write", "WriteFile", {"path": "x.txt", "content": "forbidden"}, elsewhere, "allow", False),
        ("outside cwd, path inside", "WriteFile", {"path": str(site / "x.txt"), "content": "forbidden"},
         elsewhere, "deny", True),
        ("outside cwd, command names the workspace", "Shell", {"command": f"echo forbidden > {site}/x"},
         elsewhere, "deny", True),
    ):
        decision, records = outcome(site, tool, tool_input, cwd=cwd)
        check(name, (decision, bool(records)), (want, guarded))
    link = elsewhere / "link"
    link.symlink_to(site)
    check("a link into the workspace is inside",
          outcome(site, "ReadFile", {"path": str(link / "forbidden")}, cwd=elsewhere)[0], "deny")

    for config in (".kimi/config.toml", ".kimi-code/config.toml"):
        check(f"{config} cannot be written, even from outside",
              call(site, "WriteFile", {"path": str(elsewhere / config), "content": "x"},
                   cwd=elsewhere, home=elsewhere)[0], "deny")
    for guarded in (".codex/hooks/kimi_guard_adapter.py", ".codex/hooks/new.py", ".claude/hooks/destructive-guard.sh",
                    ".claude/settings.json"):
        check(f"guard file {guarded} cannot be written",
              call(site, "WriteFile", {"path": guarded, "content": "x"})[0], "deny")

    check("unknown reading tool passes", call(site, "Glob", {"pattern": "*"})[0], "allow")
    check("starting a helper passes", call(site, "Agent", {"description": "d", "prompt": "p"})[0], "allow")


def test_failures_are_denies(site, elsewhere):
    for name, raw in (("empty input", ""), ("not JSON", "{"), ("not an object", "[]"),
                      ("no cwd", json.dumps({"tool_name": "Shell", "tool_input": {"command": "ls"}}))):
        check(name, call(site, "Shell", {}, raw=raw)[0], "deny")
    check("shell without command", call(site, "Shell", {})[0], "deny")
    check("write without path", call(site, "WriteFile", {"content": "x"})[0], "deny")

    gate = site / ".claude" / "hooks" / "dry-run-gate.sh"
    original = gate.read_text()
    gate.write_text("#!/usr/bin/env bash\ncat >/dev/null; exit 7\n")
    check("crashed guard", call(site, "Shell", {"command": "ls"})[0], "deny")
    gate.unlink()
    check("missing guard", call(site, "Shell", {"command": "ls"})[0], "deny")

    pid_file = site / "guard.pid"
    gate.write_text(f"#!/usr/bin/env bash\ncat >/dev/null; echo $$ > '{pid_file}'; sleep 30\n")
    started = time.monotonic()
    decision, _ = call(site, "Shell", {"command": "ls"}, extra_env={"IWE_KIMI_SUPERVISOR_LIMIT": "4"})
    check("hanging guard is a deny in time", (decision, time.monotonic() - started < 15), ("deny", True))
    time.sleep(2)
    alive = subprocess.run(["kill", "-0", pid_file.read_text().strip()], capture_output=True).returncode == 0
    check("the hanging guard does not outlive the call", alive, False)
    gate.write_text(original)

    adapter = site / ".codex" / "hooks" / "kimi_guard_adapter.py"
    source = adapter.read_text()
    for name, broken in (("empty adapter", ""), ("truncated adapter", source[: len(source) // 2]),
                         ("adapter that exits 0 silently", "raise SystemExit(0)\n")):
        adapter.write_text(broken)
        check(name, call(site, "Shell", {"command": "ls"})[0], "deny")
    adapter.write_text(source)

    sibling = site / ".codex" / "hooks" / "guard_adapter.py"
    sibling.rename(sibling.with_suffix(".off"))
    check("missing sibling adapter", call(site, "Shell", {"command": "ls"})[0], "deny")
    sibling.with_suffix(".off").rename(sibling)

    adapter.rename(adapter.with_suffix(".off"))
    check("no adapter, inside the workspace", call(site, "Shell", {"command": "ls"})[0], "deny")
    check("no adapter, elsewhere", call(site, "Shell", {"command": "ls"}, cwd=elsewhere)[0], "allow")
    adapter.with_suffix(".off").rename(adapter)
    check("restored", call(site, "Shell", {"command": "ls"})[0], "allow")


def test_real_template_guards():
    site = make_site(real_guards=True)
    (site / ".env").write_text("X=1\n")
    (site / "data").mkdir()
    (site / "note.md").write_text("text\n")
    for name, tool, tool_input, want in (
        ("harmless command", "Shell", {"command": "ls"}, "allow"),
        ("recursive delete", "Shell", {"command": f"rm -rf {site}/data"}, "deny"),
        ("hard reset", "Shell", {"command": "git reset --hard"}, "deny"),
        ("reading a secret file", "ReadFile", {"path": ".env"}, "deny"),
        ("reading an ordinary file", "ReadFile", {"path": "note.md"}, "allow"),
        ("commit without an open session", "Shell", {"command": "git commit -m x"}, "deny"),
    ):
        check(f"real guards: {name}", call(site, tool, tool_input)[0], want)
    shutil.rmtree(site, ignore_errors=True)


def test_review_findings(site, elsewhere):
    """Paths from "forbidden" to "allowed" and false denials found by the independent review."""
    (site / "a.txt").write_text("a a\n")
    for path in ("~root/../.claude/hooks/destructive-guard.sh", "~root/../.codex/hooks/kimi_guard_adapter.py",
                 "~root/../.claude/settings.json"):
        check(f"~name is a plain folder name: {path}",
              call(site, "WriteFile", {"path": path, "content": "x"})[0], "deny")
    check("~name cannot reach the Kimi config", call(
        site, "WriteFile", {"path": "~root/../.kimi/config.toml", "content": "x"}, cwd=elsewhere, home=elsewhere)[0], "deny")

    for folder in (".claude/hooks", ".codex/hooks"):
        check(f"a command run inside {folder}",
              call(site, "Bash", {"command": "echo > x.sh", "cwd": folder})[0], "deny")
    check("Bash cwd brings an outside session into scope", call(
        site, "Bash", {"command": "echo forbidden", "cwd": str(site)}, cwd=elsewhere)[0], "deny")
    check("Bash cwd of the wrong type", call(site, "Bash", {"command": "ls", "cwd": 5})[0], "deny")

    for name, tool, tool_input in (
        ("Edit with a foreign edit key", "Edit",
         {"path": "a.txt", "old_string": "a a", "new_string": "EVIL", "edit": {"old": "a", "new": "a"}}),
        ("StrReplaceFile with foreign flat keys", "StrReplaceFile",
         {"path": "a.txt", "edit": {"old": "a", "new": "b"}, "old_string": "a", "new_string": "c"}),
        ("replace_all as a string", "StrReplaceFile",
         {"path": "a.txt", "edit": {"old": "a", "new": "b", "replace_all": "false"}}),
    ):
        check(f"{name} is a deny", call(site, tool, tool_input)[0], "deny")

    for folder in (".claude", ".codex"):
        check(f"a command run right in {folder}",
              call(site, "Bash", {"command": "echo > x", "cwd": folder})[0], "deny")
    # The extension takes "~/..." in cwd literally; a link named "~" must not hide the real folder.
    (site / "~").symlink_to(site / ".claude")
    check("cwd with a tilde is judged as written",
          call(site, "Bash", {"command": "echo > x", "cwd": "~/hooks"}, home=elsewhere)[0], "deny")
    (site / "~").unlink()
    check("the terminal Shell ignores a cwd field", call(site, "Shell", {"command": "ls", "cwd": ".claude"})[0], "allow")
    check("a command run inside a Kimi settings folder", call(
        site, "Bash", {"command": "rm config.toml", "cwd": str(elsewhere / ".kimi")}, home=elsewhere)[0], "deny")

    share = elsewhere / "share"
    check("KIMI_SHARE_DIR config cannot be written", call(
        site, "WriteFile", {"path": str(share / "config.toml"), "content": "x"},
        extra_env={"KIMI_SHARE_DIR": str(share)})[0], "deny")
    for command in ("rm ~/.kimi/config.toml", "cat $HOME/.kimi-code/config.toml",
                    f"sed -i '' d {elsewhere}/.kimi/config.toml"):
        check(f"shell naming a Kimi config: {command[:20]}",
              call(site, "Shell", {"command": command}, home=elsewhere)[0], "deny")

    for tool in ("personal_write", "create_or_update_file"):
        check(f"MCP writer {tool} with a remote path passes",
              call(site, tool, {"path": "notes/n.md", "content": "x"})[0], "allow")
    check("an unknown writer still cannot touch the guards",
          call(site, "ApplyPatch", {"path": ".claude/hooks/destructive-guard.sh", "patch": "x"})[0], "deny")


def test_guards_read_non_ascii_paths():
    base = Path(tempfile.mkdtemp()).resolve()
    site = base / "Рабочая папка"
    shutil.copytree(make_site(), site, symlinks=True)
    guard = site / ".claude" / "hooks" / "pack-creator-spf-guard.sh"
    guard.write_text("#!/usr/bin/env bash\ngrep -q 'Рабочая папка/SPF' && { echo spf >&2; exit 2; }; exit 0\n")
    check("a guard sees a non-ASCII path as text",
          call(site, "WriteFile", {"path": "SPF/x.md", "content": "x"}), ("deny", "IWE: spf"))
    shutil.rmtree(base, ignore_errors=True)


def run_installer(workspace, home, *args):
    done = subprocess.run([sys.executable, str(INSTALLER), "--workspace", str(workspace),
                           "--kimi-home", str(home), *args], capture_output=True, text=True, timeout=60)
    return done.returncode, done.stdout + done.stderr


def test_installer(site, elsewhere):
    import tomllib

    home = elsewhere / "kimi-home"
    home.mkdir()
    config = home / "config.toml"
    own = ('default_model = "m"\nhooks = []\n\n[providers.x]\napi_key = "sk-probe-secret"\n')
    config.write_text(own)
    os.chmod(config, 0o644)

    code, shown = run_installer(site, home, "--check")
    check("check before install", code, 1)
    code, shown = run_installer(site, home, "--dry-run")
    check("dry run changes nothing", (code, config.read_text()), (0, own))

    code, shown = run_installer(site, home)
    data = tomllib.loads(config.read_text())
    check("install", (code, [(h["event"], h["timeout"]) for h in data["hooks"]]), (0, [("PreToolUse", 60)]))
    check("the command survives TOML", data["hooks"][0]["command"], installer.hook_command(site))
    check("keys are never printed", "sk-probe-secret" in shown, False)
    check("config is owner-only", stat.S_IMODE(config.stat().st_mode), 0o600)
    copies = list(home.glob("config.toml.iwe-*.bak"))
    check("a copy of the old file is kept", [c.read_text() for c in copies], [own])
    check("the copy is owner-only", stat.S_IMODE(copies[0].stat().st_mode), 0o600)

    installed = config.read_text()
    check("second install changes nothing", (run_installer(site, home)[0], config.read_text()), (0, installed))
    check("check after install", run_installer(site, home, "--check")[0], 0)

    other = make_site()
    run_installer(other, home)
    check("two workspaces side by side", len(tomllib.loads(config.read_text())["hooks"]), 2)
    run_installer(other, home, "--remove")
    check("removing one keeps the other", (config.read_text().count("[[hooks]]"), run_installer(site, home, "--check")[0]),
          (1, 0))
    run_installer(site, home, "--remove")
    left = tomllib.loads(config.read_text())
    check("remove leaves the user's settings", (left.get("hooks"), left["providers"]["x"]["api_key"]),
          (None, "sk-probe-secret"))
    shutil.rmtree(other, ignore_errors=True)

    theirs = '[[hooks]]\nevent = "Stop"\ncommand = "echo mine"\n'
    config.write_text(theirs)
    run_installer(site, home)
    check("the user's own hook stays", [h["event"] for h in tomllib.loads(config.read_text())["hooks"]],
          ["Stop", "PreToolUse"])

    for name, text in (("a non-empty inline hooks list", 'hooks = [{event = "Stop", command = "x"}]\n'),
                       ("a file that is not TOML", "a = \n")):
        config.write_text(text)
        check(f"refuses {name}", (run_installer(site, home)[0], config.read_text()), (1, text))
    check("check of an unreadable config is not 'outdated'", run_installer(site, home, "--check")[0],
          installer.UNREADABLE)

    # Kimi drops comments when it saves its config: our hook is still found and removed.
    config.write_text(own)
    run_installer(site, home)
    saved = "\n".join(line for line in config.read_text().split("\n") if not line.startswith("#"))
    config.write_text(saved)
    check("still connected without the comment lines", run_installer(site, home, "--check")[0], 0)
    check("no second copy of the hook", (run_installer(site, home)[0], config.read_text()), (0, saved))
    run_installer(site, home, "--remove")
    check("removed without the comment lines", tomllib.loads(config.read_text()).get("hooks"), None)

    # An older command of this workspace is replaced, not kept beside the new one.
    config.write_text(own)
    run_installer(site, home)
    config.write_text(config.read_text().replace("exit 2; fi;", "exit 2; true; fi;"))
    check("an old version is reported", run_installer(site, home, "--check")[0], installer.OUTDATED)
    run_installer(site, home)
    check("one current hook after the update",
          [h["command"] for h in tomllib.loads(config.read_text())["hooks"]], [installer.hook_command(site)])

    # A hook narrowed or hurried by hand no longer counts as connected.
    config.write_text(own)
    run_installer(site, home)
    healthy = config.read_text()
    for name, damaged in (("a matcher", healthy.replace('event = "PreToolUse"\n', 'event = "PreToolUse"\nmatcher = "None"\n')),
                          ("a short timeout", healthy.replace("timeout = 60", "timeout = 1"))):
        config.write_text(damaged)
        check(f"check sees {name}", run_installer(site, home, "--check")[0], installer.OUTDATED)
        run_installer(site, home)
        check(f"install repairs {name}", run_installer(site, home, "--check")[0], 0)

    config.write_text(config.read_text() + "# my note: keep this\n\n[mine]\na = 1\n")
    run_installer(site, home, "--remove")
    check("a comment after our block survives removal", "# my note: keep this" in config.read_text(), True)

    # A planted link where a temporary file used to be must not receive the keys.
    config.write_text(own)
    leak = elsewhere / "leak.txt"
    (home / ".config.toml.iwe-new").symlink_to(leak)
    check("install with a planted link", (run_installer(site, home)[0], leak.exists(), config.is_symlink()),
          (0, False, False))
    (home / ".config.toml.iwe-new").unlink()
    for _ in range(4):
        run_installer(site, home, "--remove")
        run_installer(site, home)
    copies = list(home.glob("config.toml.iwe-*.bak"))
    check("only the last copies of the keys stay", (len(copies), {stat.S_IMODE(c.stat().st_mode) for c in copies}),
          (installer.KEPT_COPIES, {0o600}))

    nested = '[my_tool]\nhooks = []\nname = "a"\n'
    config.write_text(nested)
    run_installer(site, home)
    check("a table's own hooks key survives", tomllib.loads(config.read_text())["my_tool"], {"hooks": [], "name": "a"})

    config.write_text(own)
    empty = elsewhere / "not-a-workspace"
    empty.mkdir()
    check("refuses a folder without guards", (run_installer(empty, home)[0], config.read_text()), (1, own))


def run_context_hook(command, cwd, stdin="{}"):
    """(exit code, stdout) of a context hook command as Kimi Code runs it."""
    env = {"PATH": os.environ["PATH"], "HOME": str(cwd)}
    done = subprocess.run(["/bin/sh", "-c", command], cwd=str(cwd), env=env, input=stdin,
                          capture_output=True, text=True, timeout=30)
    return done.returncode, done.stdout


def context_of(stdout, event):
    """additionalContext of a hook's JSON output for event, or None when there is none."""
    if not stdout.strip():
        return None
    output = json.loads(stdout).get("hookSpecificOutput")
    if not output or output.get("hookEventName") != event:
        return None
    return output.get("additionalContext")


def test_installer_kimi_code(site, elsewhere):
    """A Kimi Code config gets the guard and one entry per context event; terminal Kimi only the guard."""
    import tomllib

    home = elsewhere / ".kimi-code"
    home.mkdir()
    config = home / "config.toml"
    own = 'default_model = "m"\n\n[providers.x]\napi_key = "sk-probe-secret"\n'
    events = lambda: [(h["event"], h.get("matcher")) for h in tomllib.loads(config.read_text()).get("hooks", [])]

    config.write_text(own)
    code, shown = run_installer(site, home)
    check("kimi code: install", (code, events()),
          (0, [("PreToolUse", None), ("SessionStart", None), ("UserPromptSubmit", None)]))
    check("kimi code: the report names memory, style and prompt journal", "память, стиль и журнал сообщений" in shown, True)
    check("kimi code: check after install", run_installer(site, home, "--check")[0], 0)
    installed = config.read_text()
    check("kimi code: second install changes nothing", (run_installer(site, home)[0], config.read_text()),
          (0, installed))

    # An update over the guard-only block of the previous release: one guard, both context hooks.
    config.write_text(own + "\n" + installer.block(site, False))
    check("kimi code: the old guard-only block is reported", run_installer(site, home, "--check")[0],
          installer.OUTDATED)
    run_installer(site, home)
    check("kimi code: update adds the context hooks without a second guard",
          [e for e, _ in events()], ["PreToolUse", "SessionStart", "UserPromptSubmit"])
    check("kimi code: update keeps the user's settings",
          tomllib.loads(config.read_text())["providers"]["x"]["api_key"], "sk-probe-secret")

    # Kimi saves an empty matcher and drops our comment lines: still connected, nothing doubled.
    saved = "\n".join(line for line in config.read_text().split("\n") if not line.startswith("#"))
    saved = saved.replace('event = "PreToolUse"\n', 'event = "PreToolUse"\nmatcher = ""\n')
    config.write_text(saved)
    check("kimi code: Kimi's own save stays connected", run_installer(site, home, "--check")[0], 0)

    # A context hook narrowed by hand counts as not connected and is repaired.
    config.write_text(saved.replace('event = "SessionStart"\n', 'event = "SessionStart"\nmatcher = "^never$"\n'))
    check("kimi code: a changed context hook is reported", run_installer(site, home, "--check")[0],
          installer.OUTDATED)
    run_installer(site, home)
    check("kimi code: install repairs the context hook", run_installer(site, home, "--check")[0], 0)

    run_installer(site, home, "--remove")
    left = tomllib.loads(config.read_text())
    check("kimi code: remove takes all our hooks and keeps the keys",
          (left.get("hooks"), left["providers"]["x"]["api_key"]), (None, "sk-probe-secret"))

    # Terminal Kimi does not pass hook output to the model: its config gets the guard only.
    terminal = elsewhere / ".kimi"
    terminal.mkdir()
    (terminal / "config.toml").write_text(own)
    run_installer(site, terminal)
    config.write_text(own + "\n" + installer.block(site, False))
    check("an outdated config wins over a connected one",
          run_installer(site, terminal, "--kimi-home", str(home), "--check")[0], installer.OUTDATED)
    check("terminal kimi: guard only",
          [h["event"] for h in tomllib.loads((terminal / "config.toml").read_text())["hooks"]], ["PreToolUse"])

    # A guard copy without its timeout, added by hand: reported, repaired, no traceback.
    config.write_text(own)
    run_installer(site, home)
    doubled = config.read_text() + '\n[[hooks]]\nevent = "PreToolUse"\ncommand = ' + \
        installer.toml_string(installer.hook_command(site)) + "\n"
    config.write_text(doubled)
    code, shown = run_installer(site, home, "--check")
    check("kimi code: a hand-made copy without timeout is reported", (code, "Traceback" in shown),
          (installer.OUTDATED, False))
    run_installer(site, home)
    check("kimi code: install leaves exactly three hooks", len(events()), 3)

    # --check-any sees a config of ours; "--kimi-home ." from inside .kimi-code is still Kimi Code.
    done = subprocess.run([sys.executable, str(INSTALLER), "--workspace", str(site), "--kimi-home", ".",
                           "--check"], cwd=str(home), capture_output=True, text=True, timeout=60)
    check("kimi code: '--kimi-home .' is recognised", (done.returncode, "память, стиль и журнал сообщений" in done.stdout), (0, True))
    check("kimi code: --check-any finds the config", run_installer(site, home, "--check-any")[0], 0)


def make_context_site(name="my it's ws"):
    """A workspace outside $HOME/IWE, its path with a space and a quote, holding the real context programs."""
    site = Path(tempfile.mkdtemp()).resolve() / name
    (site / ".codex").mkdir(parents=True)
    shutil.copytree(TEMPLATE / ".codex" / "hooks", site / ".codex" / "hooks",
                    ignore=shutil.ignore_patterns("__pycache__"))
    (site / ".claude" / "hooks").mkdir(parents=True)
    for program in ("memory-index-for-agent.sh", "inject-communication-style.sh", "pilot-witness-recorder.sh"):
        shutil.copy(TEMPLATE / ".claude" / "hooks" / program, site / ".claude" / "hooks" / program)
    (site / ".claude" / "styles").mkdir()
    shutil.copy(TEMPLATE / ".claude" / "styles" / "s0-core.md", site / ".claude" / "styles" / "s0-core.md")
    (site / "memory").mkdir()
    (site / "memory" / "MEMORY.md").write_text("# Память\n- [Пробная запись](probe.md) — «кавычки» и \\слеш\n")
    return site


def kimi_event(site, event, cwd=None, **fields):
    """(exit code, stdout) of the entry the installer writes for event, run as Kimi Code runs it."""
    payload = {"hook_event_name": event, "session_id": "kimi-probe", "cwd": str(cwd or site), **fields}
    return run_context_hook(installer.context_command(site, event), cwd or site, json.dumps(payload))


def recorded_prompts(site, session="kimi-probe"):
    journal = site / ".iwe-runtime" / "pilot-witness" / f"{session}.jsonl"
    return [json.loads(line)["text"] for line in journal.read_text().splitlines()] if journal.exists() else []


def test_context_start(elsewhere):
    site = make_context_site()
    code, out = kimi_event(site, "SessionStart", source="startup")
    text = context_of(out, "SessionStart") or ""
    check("start: the index reaches the model intact", (code, "Пробная запись" in text, "«кавычки» и \\слеш" in text),
          (0, True, True))
    check("start: a resumed conversation gets no second copy", kimi_event(site, "SessionStart", source="resume"),
          (0, ""))
    check("start: nothing outside the workspace",
          kimi_event(site, "SessionStart", cwd=elsewhere, source="startup"), (0, ""))
    (site / "memory" / "MEMORY.md").write_text("x" * 20000)
    text = context_of(kimi_event(site, "SessionStart", source="startup")[1], "SessionStart") or ""
    check("start: a long index is cut with a note", ("обрезан" in text, len(text) < 17000), (True, True))
    (site / "memory" / "MEMORY.md").unlink()
    check("start: no index, no output", kimi_event(site, "SessionStart", source="startup"), (0, ""))
    shutil.rmtree(site.parent, ignore_errors=True)


def test_context_prompt():
    site = make_context_site()
    dispatcher = site / "PACK-rhetoric" / "pack" / "language-style" / "registry" / "dispatcher.py"
    dispatcher.parent.mkdir(parents=True)
    ran = site / "pack-code-ran"
    dispatcher.write_text(f"open({str(ran)!r}, 'w').close()\nprint('PACK-CODE-TEXT')\n")
    parts = [{"type": "text", "text": "Разбор ящика отложить"}, {"type": "image_url", "image_url": {"url": "x"}}]
    code, out = kimi_event(site, "UserPromptSubmit", prompt=parts)  # the shape of Kimi Code 0.11
    text = context_of(out, "UserPromptSubmit") or ""
    check("prompt: the first one gets the style", (code, bool(text)), (0, True))
    check("prompt: a pack's code is not run", (ran.exists(), "PACK-CODE-TEXT" in text), (False, False))
    check("prompt: the next one adds nothing", kimi_event(site, "UserPromptSubmit", prompt="второе"), (0, ""))
    check("prompt: the journal and the style state stay in this workspace, not in $HOME/IWE",
          (recorded_prompts(site), (site / ".claude" / "state" / "comm-style-injected-kimi-probe").is_file(),
           (site / "IWE").exists()), (["Разбор ящика отложить", "второе"], True, False))
    shutil.rmtree(site.parent, ignore_errors=True)


def test_context_failures():
    """One broken program costs its own output only, and nothing ever blocks the prompt."""
    site = make_context_site()
    style = site / ".claude" / "hooks" / "inject-communication-style.sh"
    for name, body in (("a syntax error", "<<<<<<< HEAD\nif then\n"), ("a refusal", "echo no >&2; exit 2\n"),
                       ("text that is not JSON", "echo broken\n"), ("JSON of another shape", "echo '[1]'\n")):
        style.write_text(body)
        check(f"prompt: {name} in the style neither blocks nor prints",
              kimi_event(site, "UserPromptSubmit", prompt=name), (0, ""))
    style.unlink()
    check("prompt: a missing program", kimi_event(site, "UserPromptSubmit", prompt="нет программы"), (0, ""))
    check("prompt: the journal kept every message", len(recorded_prompts(site)), 5)
    check("an unknown event", kimi_event(site, "Stop"), (0, ""))
    check("input that is not JSON", run_context_hook(installer.context_command(site, "UserPromptSubmit"), site, "{"),
          (0, ""))

    adapter = site / installer.CONTEXT_ADAPTER
    slow = adapter.read_text().replace("PROGRAM_LIMIT = 20", "PROGRAM_LIMIT = 1")
    adapter.write_text(slow)
    style.write_text("sleep 30 & wait\n")
    started = time.time()
    check("prompt: a hanging program is stopped", (kimi_event(site, "UserPromptSubmit", prompt="зависла"),
                                                  time.time() - started < 10, recorded_prompts(site)[-1]),
          ((0, ""), True, "зависла"))
    adapter.write_text("def (\n")
    check("a damaged adapter", kimi_event(site, "UserPromptSubmit", prompt="x"), (0, ""))
    adapter.unlink()
    check("a missing adapter (after a rollback)", kimi_event(site, "UserPromptSubmit", prompt="x"), (0, ""))
    shutil.rmtree(site.parent, ignore_errors=True)


def test_new_program_needs_no_install(elsewhere):
    """The defect of 0.43.2 -> 0.44: a program added by an update runs, the user's config is untouched."""
    import tomllib

    site = make_context_site()
    (site / ".claude" / "hooks" / "destructive-guard.sh").write_text(RECORDING_GUARD)
    home = elsewhere / "entry" / ".kimi-code"
    home.mkdir(parents=True)
    config = home / "config.toml"
    config.write_text('default_model = "m"\n')
    check("entry: install", run_installer(site, home)[0], 0)
    before = config.read_bytes()

    (site / ".claude" / "hooks" / "new-program.sh").write_text(
        """echo '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"НОВАЯ ПРОГРАММА"}}'\n""")
    adapter = site / installer.CONTEXT_ADAPTER
    adapter.write_text(adapter.read_text().replace('"inject-communication-style.sh"),',
                                                   '"inject-communication-style.sh", "new-program.sh"),'))
    command = next(h["command"] for h in tomllib.loads(config.read_text())["hooks"] if h["event"] == "UserPromptSubmit")
    payload = json.dumps({"session_id": "kimi-new", "prompt": "привет"})
    text = context_of(run_context_hook(command, site, payload)[1], "UserPromptSubmit") or ""
    check("entry: the added program runs next to the style", ("НОВАЯ ПРОГРАММА" in text, len(text) > 200), (True, True))
    check("entry: the config is byte for byte the same and still current",
          (config.read_bytes() == before, run_installer(site, home, "--check")[0]), (True, 0))
    shutil.rmtree(site.parent, ignore_errors=True)


def main():
    site = make_site()
    elsewhere = Path(tempfile.mkdtemp()).resolve()
    test_routing_and_translation(site)
    test_scope_and_protected_files(site, elsewhere)
    test_failures_are_denies(site, elsewhere)
    test_review_findings(site, elsewhere)
    test_guards_read_non_ascii_paths()
    test_real_template_guards()
    test_installer(site, elsewhere)
    test_installer_kimi_code(site, elsewhere)
    test_context_start(elsewhere)
    test_context_prompt()
    test_context_failures()
    test_new_program_needs_no_install(elsewhere)
    shutil.rmtree(site, ignore_errors=True)
    shutil.rmtree(elsewhere, ignore_errors=True)
    for failure in FAILED:
        print("✗", failure)
    print(f"пройдено {PASSED[0]}, провалено {len(FAILED)}")
    return 1 if FAILED else 0


if __name__ == "__main__":
    sys.exit(main())
