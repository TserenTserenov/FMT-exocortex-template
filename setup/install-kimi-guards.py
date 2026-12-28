#!/usr/bin/env python3
"""Connect the workspace guards to Kimi (WP-592 F6, F16).

Kimi reads hooks only from the user's own config file, so this script adds one managed block to
~/.kimi/config.toml (terminal Kimi) and ~/.kimi-code/config.toml (Kimi Code extension), whichever
exist. The block runs .codex/hooks/kimi_guard_adapter.py of one workspace before every tool call.
In a Kimi Code config (folder .kimi-code or $KIMI_CODE_HOME) the block also holds memory, style and
pilot-prompt witness hooks. The first two supply JSON additionalContext to the model; the witness
recorder keeps the pilot's own prompts for consent checks. Terminal Kimi CLI does not pass hook output
to the model at all, so its config gets the guard only. Nothing runs this script automatically: the person decides.

    python3 install-kimi-guards.py --workspace PATH [--check | --check-any | --dry-run | --remove]
                                   [--kimi-home DIR ...]

--check-any (0.43 code audit, finding install-1): does any config hold a hook of ours for this
workspace, in any version? update.sh asks it before a rollback to a release without the adapter:
such a hook would deny every Kimi action in the workspace. Exit 0 - yes (the config paths are printed),
1 - no, 3 - a config could not be read (nothing is known).

The config holds the user's keys: it is never printed, the copy kept next to it and the new file get
mode 600, and the file is replaced atomically only when the result parses as TOML and differs from the
old one in nothing but our hooks. Our hooks are recognised by their command, not by the comment lines:
Kimi drops comments when it saves its config.

Exit codes: 0 done / connected, 1 refused (nothing written) or --check found no block, 2 usage.
"""
import argparse
import os
import re
import shlex
import sys
import tempfile
import time
from pathlib import Path

ADAPTER = ".codex/hooks/kimi_guard_adapter.py"
KEPT_COPIES = 3
HOOK_TIMEOUT = 60  # above the 55 s limit of the adapter
CONTEXT_TIMEOUT = 15
MEMORY_HOOK = ".claude/hooks/memory-index-for-agent.sh"
STYLE_HOOK = ".claude/hooks/inject-communication-style.sh"
PILOT_WITNESS_HOOK = ".claude/hooks/pilot-witness-recorder.sh"
# The style hook runs outside Kimi's sandbox: no code of a subscribed pack (PACK-rhetoric dispatcher).
STYLE_ENV = 'CLAUDE_PROJECT_DIR="$W" IWE_STYLE_NO_PACK_CODE=1 '
BEGIN = "# >>> IWE guards (install-kimi-guards): "
END = "# <<< IWE guards: "


class Refuse(Exception):
    """The config cannot be changed safely; the text says why."""


def command_head(workspace):
    """How every version of the hook command of this workspace begins."""
    return f"W={shlex.quote(str(workspace))}; A=\"$W/{ADAPTER}\"; "


def hook_command(workspace):
    """The shell command of the hook. Kimi allows on anything but exit 2, so every doubt is exit 2."""
    return (
        command_head(workspace) +
        "if [ -f \"$A\" ]; then t=iwe-kimi-ok-$$; o=$(IWE_ADAPTER_DONE=$t python3 -I \"$A\"); rc=$?; "
        "[ \"$rc\" = 0 ] && [ \"$o\" = \"$t\" ] && exit 0; "
        "[ \"$rc\" = 2 ] || echo \"IWE: защитная проверка не отработала (код $rc)\" >&2; exit 2; fi; "
        "case \"$(pwd -P)/\" in \"$W\"/*) echo \"IWE: нет переходника защитных проверок $A; "
        "обновите установку или уберите блок: install-kimi-guards.py --remove\" >&2; exit 2 ;; esac; exit 0"
    )


def context_head(workspace):
    """How every context hook command of this workspace begins."""
    return f"W={shlex.quote(str(workspace))}; S=\"$W/"


def context_command(workspace, script, env=""):
    """Run script of the workspace only when Kimi works inside it; a missing script is no error.

    The output is passed on only when the script succeeds, and the hook always exits 0: Kimi Code
    blocks the prompt on exit 2, which bash also returns on a syntax error in a damaged script.
    """
    return (context_head(workspace) + f"{script}\"; "
            f"case \"$(pwd -P)/\" in \"$W\"/*) [ -f \"$S\" ] && o=$({env}bash \"$S\") "
            "&& [ -n \"$o\" ] && printf '%s\\n' \"$o\" ;; esac; exit 0")


def expected_hooks(workspace, code_home):
    """The hooks of ours a config must hold: the guard everywhere, the context hooks in Kimi Code."""
    hooks = [{"event": "PreToolUse", "command": hook_command(workspace), "timeout": HOOK_TIMEOUT}]
    if code_home:
        # ^startup$: a resumed conversation already holds the index, a second copy would repeat it.
        hooks.append({"event": "SessionStart", "matcher": "^startup$",
                      "command": context_command(workspace, MEMORY_HOOK), "timeout": CONTEXT_TIMEOUT})
        hooks.append({"event": "UserPromptSubmit",
                      "command": context_command(workspace, STYLE_HOOK, STYLE_ENV),
                      "timeout": CONTEXT_TIMEOUT})
        hooks.append({"event": "UserPromptSubmit",
                      "command": context_command(workspace, PILOT_WITNESS_HOOK),
                      "timeout": CONTEXT_TIMEOUT})
    return hooks


def is_code_home(home):
    """Kimi Code keeps its config in ~/.kimi-code, or in $KIMI_CODE_HOME when that is set."""
    if Path(os.path.realpath(home)).name == ".kimi-code":  # "--kimi-home ." from inside it, too
        return True
    named = os.environ.get("KIMI_CODE_HOME")
    return bool(named) and os.path.realpath(named) == os.path.realpath(home)


def toml_string(value):
    """A TOML basic string."""
    escaped = value.replace("\\", "\\\\").replace('"', '\\"')
    return f'"{escaped}"'


def block(workspace, code_home):
    tables = []
    for hook in expected_hooks(workspace, code_home):
        lines = ["[[hooks]]", f"event = {toml_string(hook['event'])}"]
        if hook.get("matcher"):
            lines.append(f"matcher = {toml_string(hook['matcher'])}")
        lines += [f"command = {toml_string(hook['command'])}", f"timeout = {hook['timeout']}"]
        tables.append("\n".join(lines) + "\n")
    return f"{BEGIN}{workspace}\n" + "".join(tables) + f"{END}{workspace}\n"


def parse(text):
    try:
        import tomllib
    except ImportError:
        raise Refuse("нужен python 3.11 или новее: без него нечем проверить файл настроек")
    try:
        return tomllib.loads(text)
    except tomllib.TOMLDecodeError as exc:
        raise Refuse(f"файл настроек не читается как TOML ({exc})")


def our_hooks(data, workspace):
    hooks = data.get("hooks")
    if not isinstance(hooks, list):
        return []
    heads = (command_head(workspace), context_head(workspace))
    return [hook for hook in hooks
            if isinstance(hook, dict) and str(hook.get("command", "")).startswith(heads)]


def others(data, workspace):
    """The config without our hooks: what an install or a removal must leave exactly as it was."""
    rest = dict(data)
    mine = our_hooks(data, workspace)
    kept = [hook for hook in rest.get("hooks", []) if hook not in mine]
    if kept:
        rest["hooks"] = kept
    else:
        rest.pop("hooks", None)
    return rest


def without_block(text, workspace):
    """text without every [[hooks]] table of ours and without our comment lines."""
    marks = {BEGIN + str(workspace), END + str(workspace)}
    chunks = [[]]
    for line in text.split("\n"):
        if line.startswith("["):
            chunks.append([])
        if line not in marks:
            chunks[-1].append(line)
    kept = []
    for chunk in chunks:
        if chunk and chunk[0].startswith("[[hooks]]"):
            try:
                if our_hooks(parse("\n".join(chunk)), workspace):
                    # Comments written after our table belong to the user.
                    last = max(i for i, line in enumerate(chunk) if line.strip() and not line.startswith("#"))
                    chunk = chunk[last + 1:]
            except Refuse:
                pass  # not a table on its own: left as it is, the comparison in change() decides
        kept.extend(chunk)
    return "\n".join(kept)


def with_block(text, workspace, code_home):
    base = without_block(text, workspace)
    # "hooks = []" and [[hooks]] tables cannot both define the key; only the top level is meant.
    top = len(base) if "\n[" not in base else base.index("\n[")
    if base.startswith("["):
        top = 0
    empty = re.search(r"(?m)^hooks[ \t]*=[ \t]*\[[ \t]*\][ \t]*(#.*)?\n?", base[:top])
    if empty:
        base = base[:empty.start()] + base[empty.end():]
    elif re.search(r"(?m)^hooks[ \t]*=", base[:top]):
        raise Refuse("в файле есть свой список «hooks = [...]»; перенесите его записи в блоки [[hooks]]")
    base = base.rstrip("\n")
    return (base + "\n\n" if base else "") + block(workspace, code_home)


def shape(hook):
    """What decides whether a hook works: Kimi saves an empty matcher, which matches everything."""
    return (hook.get("event"), hook.get("matcher") or "", hook.get("command"), hook.get("timeout"))


def connected(data, workspace, code_home):
    # Exactly the current hooks: a matcher or a short timeout added by hand would leave a guard that
    # no longer protects, an old copy beside the new one would run the hook twice.
    # repr as the key: a hook edited by hand may miss a field, and None does not compare with int.
    return (sorted(map(shape, our_hooks(data, workspace)), key=repr)
            == sorted(map(shape, expected_hooks(workspace, code_home)), key=repr))


def change(text, workspace, mode, code_home):
    """The new text, or None when there is nothing to change."""
    old = parse(text)
    mine = our_hooks(old, workspace)
    if mode == "remove":
        if not mine:
            return None
        new = without_block(text, workspace).rstrip("\n") + "\n"
        wanted = 0
    else:
        if connected(old, workspace, code_home):
            return None
        new = with_block(text, workspace, code_home)
        wanted = len(expected_hooks(workspace, code_home))
    after = parse(new)
    if others(after, workspace) != others(old, workspace) or len(our_hooks(after, workspace)) != wanted:
        raise Refuse("правка задела бы что-то кроме блока защитных проверок — измените файл вручную")
    return new


def private_file(folder, prefix, suffix, text):
    """A new file nobody else can have planted or can read (mkstemp: O_EXCL, mode 600)."""
    fd, name = tempfile.mkstemp(dir=folder, prefix=prefix, suffix=suffix)
    with os.fdopen(fd, "w", encoding="utf-8", newline="") as handle:
        handle.write(text)
    return Path(name)


def write(path, old_text, new_text):
    """Keep a copy of the current file and replace it atomically; only the last copies stay."""
    prefix = f"{path.name}.iwe-"
    copy = private_file(path.parent, f"{prefix}{time.strftime('%Y%m%d-%H%M%S')}-", ".bak", old_text)
    os.replace(private_file(path.parent, f".{path.name}.", ".iwe-new", new_text), path)
    copies = sorted(path.parent.glob(f"{prefix}*.bak"), key=lambda item: item.stat().st_mtime_ns)
    for stale in copies[:-KEPT_COPIES]:
        stale.unlink()
    return copy


def process(config, workspace, mode):
    """(ok, line to show) for one config file."""
    path = Path(os.path.realpath(config))  # a symlinked config stays a link
    code_home = is_code_home(Path(config).parent)
    what = "защитные проверки, память, стиль и журнал сообщений" if code_home else "защитные проверки"
    with open(path, encoding="utf-8", newline="") as handle:
        text = handle.read()
    if mode == "check":
        data = parse(text)
        if connected(data, workspace, code_home):
            return True, f"{config}: подключено ({what})"
        old = "подключена старая версия, запустите команду установки" if our_hooks(data, workspace) else "не подключено"
        return False, f"{config}: {old}"
    new = change(text, workspace, mode, code_home)
    if new is None:
        return True, f"{config}: менять нечего"
    if mode == "dry-run":
        return True, f"{config}: будет добавлен блок ({what}; файл не менялся)"
    copy = write(path, text, new)
    verb = "блок убран" if mode == "remove" else f"блок добавлен ({what})"
    return True, f"{config}: {verb}; прежняя версия: {copy}"


def check_any(configs, workspace):
    """0 when some config holds a hook of ours for workspace (paths printed), 1 when none, 3 when unknown."""
    found, unknown = [], False
    for config in configs:
        try:
            with open(os.path.realpath(config), encoding="utf-8", newline="") as handle:
                data = parse(handle.read())
        except (Refuse, OSError, UnicodeDecodeError) as exc:
            print(f"✗ {config}: не прочитан — {exc}", file=sys.stderr)
            unknown = True
            continue
        if our_hooks(data, workspace):
            found.append(config)
    for config in found:
        print(config)
    if found:
        return 0
    return 3 if unknown else 1


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--workspace", required=True)
    parser.add_argument("--kimi-home", action="append", help="folder holding config.toml; may repeat")
    group = parser.add_mutually_exclusive_group()
    for name in ("check", "check-any", "dry-run", "remove"):
        group.add_argument(f"--{name}", dest="mode", action="store_const", const=name)
    args = parser.parse_args(argv)
    mode = args.mode or "install"

    if os.name == "nt":
        print("✗ на Windows команда запуска проверки не сработала бы, и Kimi разрешал бы всё: не подключаю",
              file=sys.stderr)
        return 1
    workspace = Path(os.path.realpath(args.workspace))
    if mode in ("install", "dry-run"):
        for needed in (ADAPTER, ".codex/hooks/guard_adapter.py", ".claude/hooks/destructive-guard.sh"):
            if not (workspace / needed).is_file():
                print(f"✗ в рабочей папке нет {needed}: сначала установите или обновите IWE", file=sys.stderr)
                return 1
    if args.kimi_home:
        homes = [Path(home) for home in args.kimi_home]
    else:
        homes = [Path.home() / ".kimi", Path.home() / ".kimi-code"]
        homes += [Path(os.environ[name]) for name in ("KIMI_SHARE_DIR", "KIMI_CODE_HOME") if os.environ.get(name)]
        homes = list(dict.fromkeys(homes))
    configs = [home / "config.toml" for home in homes if (home / "config.toml").is_file()]
    if mode == "check-any":
        return check_any(configs, workspace)
    if not configs:
        print("✗ файл настроек Kimi не найден: запустите Kimi один раз и повторите", file=sys.stderr)
        return 1

    ok = True
    for config in configs:
        try:
            done, line = process(config, workspace, mode)
        except (Refuse, OSError, UnicodeDecodeError) as exc:
            done, line = False, f"{config}: не изменён — {exc}"
        ok = ok and done
        print(("✓ " if done else "✗ ") + line)
    if ok and mode == "install":
        print("Перезапустите Kimi (расширению — перезагрузить окно VS Code) и проверьте защиту: "
              "попросите Kimi выполнить bash .claude/scripts/guard-readiness.sh begin и следовать выводу.")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
