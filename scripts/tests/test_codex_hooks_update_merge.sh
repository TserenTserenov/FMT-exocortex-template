#!/usr/bin/env bash
# WP-529, 0.43 early checks (finding A): an update keeps the user's own Codex hooks.
#
# Since #1721 update.sh delivers .codex/ into the workspace. The workspace .codex/hooks.json was
# replaced as a whole by the template's on every update (a byte copy went to .backups/), so the
# user's own Codex hooks were lost. Now update.sh merges it (.claude/scripts/codex-hooks-merge.py):
# the platform entries become the template's, every other entry stays.
#
# Runs the REAL update.sh against a sandbox, as scripts/tests/test-update-modified-hook.sh does: its own
# SCRIPT_DIR/WORKSPACE_DIR under a temp dir, a curl shim serving a fixture "upstream", stubs for
# launchctl/systemctl/crontab, and a clean environment with a fake HOME for the child only.
#
#   A  Step 5 propagation: the template clone holds an older .codex/hooks.json (the launch line of
#      740a8376), upstream ships the current one; the workspace holds the old platform entries plus
#      a user's PreToolUse/Bash group, a user's PostToolUse/Write group and a user's handler inside
#      the platform's PreToolUse/Bash group (case c).
#   B  a second update: the file stays byte for byte, no new copy.
#   S  the stale-repair path ("всё актуально"): the same user file, the clone already at upstream.
#   D  the user's file is not JSON: replaced by the template's, a copy kept, a warning (as before).
#   E  the user's file is missing: created from the template.
#   R  the user deleted a platform guard, wired a guard of their own through the adapter and a
#      platform guard under a filter of their own: the deleted guard comes back, the own guard
#      stays, the platform guard under the own filter is dropped and named in the output.
#   U  the merge script alone: inputs and outputs (old template layouts, shapes it refuses, the place
#      of an own handler inside a platform group, the --own-only mode a rollback uses).
#   F  update.sh's copy function when the merge cannot run (no python3, the script fails or is
#      killed half way): a copy, the template's file as a whole, a warning, no torn file.
# Red before the merge (A, S, R: the user's entries are gone), green after.
#
# Usage: bash scripts/tests/test_codex_hooks_update_merge.sh   (KEEP=1 keeps the temp dir)
set -uo pipefail

TEMPLATE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
HOOKS=.codex/hooks.json
OLD_HOOKS_REV=740a8376  # a template version with an older launch line of every platform hook
TEST_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/iwe-codex-hooks-merge.XXXXXX") && TEST_ROOT=$(cd "$TEST_ROOT" && pwd -P) \
    && [ -n "$TEST_ROOT" ] || { echo "cannot create a temp dir" >&2; exit 1; }
PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); echo "  ✅ PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  ❌ FAIL: $1" >&2; }
# check NAME CMD [ARG...] — CMD's exit status decides.
check() { local name="$1"; shift; if "$@"; then ok "$name"; else bad "$name"; fi; }

# shellcheck disable=SC2329  # invoked by the trap below
cleanup() { local rc=$?; [ "${KEEP:-0}" = "1" ] || rm -rf "$TEST_ROOT"; exit "$rc"; }
trap cleanup EXIT INT TERM

FAKE_HOME="$TEST_ROOT/fake-home"
UPSTREAM="$TEST_ROOT/upstream"
SCRIPT_DIR="$TEST_ROOT/repo/FMT-exocortex-template"
WORKSPACE_DIR="$TEST_ROOT/repo"
STUB_DIR="$TEST_ROOT/stubs"
FILES=(CLAUDE.md "$HOOKS" .claude/scripts/codex-hooks-merge.py .claude/scripts/settings-merge-preview.py
    setup/lib/apply-op.sh setup/lib/codex-hooks-report.sh)
mkdir -p "$FAKE_HOME" "$STUB_DIR" "$SCRIPT_DIR/.claude/lib" "$SCRIPT_DIR/scripts/lib"

OLD_HOOKS_FILE="$TEST_ROOT/old-hooks.json"
if ! git -C "$TEMPLATE_DIR" show "$OLD_HOOKS_REV:$HOOKS" > "$OLD_HOOKS_FILE" 2>/dev/null; then
    # A shallow clone may lack the old revision: the current file with the launch line renamed
    # stands in for it (the guard names stay, the bytes of every platform command differ). That
    # revision had no SessionStart entry: one renamed here would be no line the template ever
    # shipped, so it is left out, as in the real file.
    # shellcheck disable=SC2016  # the $(pwd) of the launch line is literal text here
    sed 's/d=\$(pwd -P)/d=$(pwd)/g' "$TEMPLATE_DIR/$HOOKS" | jq 'del(.hooks.SessionStart)' > "$OLD_HOOKS_FILE"
fi

# --- upstream and the template clone -------------------------------------------------------------
for f in "${FILES[@]}"; do
    mkdir -p "$(dirname "$UPSTREAM/$f")" "$(dirname "$SCRIPT_DIR/$f")"
    [ "$f" = CLAUDE.md ] && continue
    cp "$TEMPLATE_DIR/$f" "$UPSTREAM/$f"
done
printf '# Template CLAUDE.md\n\n## 1. Platform section\n\nUpstream content.\n' > "$UPSTREAM/CLAUDE.md"

# write_manifest ROOT — update-manifest.json of ROOT from the bytes of its FILES.
write_manifest() {
    python3 - "$1" "${FILES[@]}" <<'PY'
import hashlib, json, sys
from pathlib import Path
root, files = Path(sys.argv[1]), sys.argv[2:]
entry = lambda p: {"path": p, "sha256": hashlib.sha256((root / p).read_bytes()).hexdigest()}
manifest = {"schema_version": 2, "version": "0.99.0-test-codex-hooks-merge",
            "files": [entry(p) for p in files], "deprecated_files": []}
(root / "update-manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
PY
}
write_manifest "$UPSTREAM"

for f in "${FILES[@]}"; do cp "$UPSTREAM/$f" "$SCRIPT_DIR/$f"; done
cp "$OLD_HOOKS_FILE" "$SCRIPT_DIR/$HOOKS"
cp "$TEMPLATE_DIR/update.sh" "$SCRIPT_DIR/update.sh"
chmod +x "$SCRIPT_DIR/update.sh"
cp "$TEMPLATE_DIR/.claude/lib/frontmatter.sh" "$SCRIPT_DIR/.claude/lib/frontmatter.sh"
cp "$TEMPLATE_DIR/scripts/lib/common.sh" "$SCRIPT_DIR/scripts/lib/common.sh"
cp "$UPSTREAM/CLAUDE.md" "$SCRIPT_DIR/.claude.md.base"
write_manifest "$SCRIPT_DIR"
git -C "$SCRIPT_DIR" init -q -b main 2>/dev/null || git -C "$SCRIPT_DIR" init -q
git -C "$SCRIPT_DIR" config user.email t@t
git -C "$SCRIPT_DIR" config user.name t
git -C "$SCRIPT_DIR" add -- update.sh update-manifest.json .claude.md.base "${FILES[@]}" \
    .claude/lib/frontmatter.sh scripts/lib/common.sh
git -C "$SCRIPT_DIR" commit -q -m "previous template version"

printf 'GOVERNANCE_REPO="pilot-governance"\n' > "$WORKSPACE_DIR/.exocortex.env"
cp "$UPSTREAM/CLAUDE.md" "$WORKSPACE_DIR/CLAUDE.md"
cp "$UPSTREAM/CLAUDE.md" "$WORKSPACE_DIR/.claude.md.base"

# --- stubs: schedulers refuse, curl serves upstream (the shim of test-update-modified-hook.sh) ---
for tool in launchctl systemctl crontab; do
    printf '#!/bin/bash\necho "%s $*" >> "%s/scheduler-calls.log"\nexit 1\n' "$tool" "$TEST_ROOT" > "$STUB_DIR/$tool"
    chmod +x "$STUB_DIR/$tool"
done
cat > "$STUB_DIR/curl" <<SHIMEOF
#!/bin/bash
serve() {
    local rel="\${1#*/main/}"
    case "\$rel" in
        update.sh) cp "$SCRIPT_DIR/update.sh" "\$2" ;;
        *) [ -f "$UPSTREAM/\$rel" ] && cp "$UPSTREAM/\$rel" "\$2" \\
               || { echo "curl: (22) The requested URL returned error: 404" >&2; return 22; } ;;
    esac
}
if [ "\${1:-}" = "--help" ] && [ "\${2:-}" = "all" ]; then
    printf -- '  --parallel \\n  --parallel-max <num>\\n  --remove-on-error \\n'
    exit 0
fi
url="" out="" cfg=""
args=("\$@")
for ((i=0; i<\${#args[@]}; i++)); do
    case "\${args[i]}" in
        http*) url="\${args[i]}" ;;
        -o) out="\${args[i+1]}" ;;
        -K) cfg="\${args[i+1]}" ;;
    esac
done
if [ -n "\$cfg" ]; then
    rc=0 pending=""
    while IFS= read -r line || [ -n "\$line" ]; do
        case "\$line" in
            'url = '*) pending=\$(printf '%s' "\$line" | sed -e 's/^url = "//' -e 's/"\$//') ;;
            'output = '*) o=\$(printf '%s' "\$line" | sed -e 's/^output = "//' -e 's/"\$//')
                          serve "\$pending" "\$o" || rc=22; pending="" ;;
        esac
    done < "\$cfg"
    exit "\$rc"
fi
serve "\$url" "\$out"
SHIMEOF
chmod +x "$STUB_DIR/curl"

# run_update LOG — the child gets a clean environment: no IWE_ROOT, CLAUDE_PROJECT_DIR or HOME
# of the machine that runs the test.
run_update() {
    env -i HOME="$FAKE_HOME" USER=test PATH="$STUB_DIR:$PATH" TMPDIR="$TEST_ROOT" \
        IWE_UPDATE_CHANNEL=main bash "$SCRIPT_DIR/update.sh" --yes > "$1" 2>&1
}

# user_file BASE OUT — BASE plus the user's own entries: a handler inside the platform's
# PreToolUse/Bash group (case c), a PreToolUse/Bash group and a PostToolUse/Write group.
user_file() {
    python3 - "$1" "$2" <<'PY'
import json, sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
hooks = data["hooks"]
hooks["PreToolUse"][0]["hooks"].insert(1, {"type": "command", "command": "bash ~/own/inside-platform-group.sh"})
hooks["PreToolUse"].append({"matcher": "Bash", "hooks": [{"type": "command", "command": "bash ~/own/bash-check.sh", "timeout": 5}]})
hooks.setdefault("PostToolUse", []).append({"matcher": "Write", "hooks": [{"type": "command", "command": "bash ~/own/after-write.sh"}]})
json.dump(data, open(sys.argv[2], "w", encoding="utf-8"), indent=2)
PY
}

# check_merged NAME — the workspace file holds each user entry once, in its place, and exactly
# the template's platform entries, with no handler twice. Prints the failed condition.
check_merged() {
    python3 - "$TEMPLATE_DIR/$HOOKS" "$WORKSPACE_DIR/$HOOKS" <<'PY'
import json, sys
template = json.load(open(sys.argv[1], encoding="utf-8"))["hooks"]
merged = json.load(open(sys.argv[2], encoding="utf-8"))["hooks"]
key = lambda h: json.dumps(h, sort_keys=True)
platform = lambda h: "/.codex/hooks/guard_adapter.py" in h.get("command", "")
problems = []
flat = [(e, g.get("matcher"), h) for e, gs in merged.items() for g in gs for h in g["hooks"]]
# The template itself wires one guard under several matchers, so a duplicate is the same
# handler twice under one event and matcher.
if len({(e, m, key(h)) for e, m, h in flat}) != len(flat):
    problems.append("a handler appears twice under one event and matcher")
for event, groups in template.items():
    got = [[h for h in g["hooks"] if platform(h)] for g in merged.get(event, [])]
    got = [hs for hs in got if hs]
    want = [g["hooks"] for g in groups]
    if got != want:
        problems.append(f"{event}: platform entries differ from the template")
own = {(e, m, h["command"]) for e, m, h in flat if not platform(h)}
want_own = {("PreToolUse", "Bash", "bash ~/own/inside-platform-group.sh"),
            ("PreToolUse", "Bash", "bash ~/own/bash-check.sh"),
            ("PostToolUse", "Write", "bash ~/own/after-write.sh")}
if own != want_own:
    problems.append(f"own entries {sorted(own)} != {sorted(want_own)}")
first_bash = merged["PreToolUse"][0]
if first_bash.get("matcher") != "Bash" or "bash ~/own/inside-platform-group.sh" not in [h["command"] for h in first_bash["hooks"]]:
    problems.append("the handler of case c left the platform's Bash group")
if not any(g.get("matcher") == "Bash" and [h.get("timeout") for h in g["hooks"]] == [5] for g in merged["PreToolUse"]):
    problems.append("the user's own Bash group lost its shape (one handler with its own timeout field)")
print("; ".join(problems))
sys.exit(1 if problems else 0)
PY
}

backups() { find "$WORKSPACE_DIR/.backups/hooks-pre-update" -path '*/codex/hooks.json' -type f 2>/dev/null; }
# copies_are N [FILE] — N copies of the user's file are kept; with FILE, the only one equals it.
copies_are() {
    [ "$(backups | grep -c .)" -eq "$1" ] || return 1
    [ -z "${2:-}" ] || cmp -s "$(backups)" "$2"
}
# expect_merged SCENARIO — the result of check_merged as one PASS or FAIL line.
expect_merged() {
    local problems
    if problems=$(check_merged); then ok "$1: own entries kept in place, platform entries == template, no duplicates"
    else bad "$1: $problems"; fi
}
in_log() { grep -qF "$1" "$TEST_ROOT/$2"; }
not_in_log() { ! grep -qF "$1" "$TEST_ROOT/$2"; }

# report_lines LOG — the PASS/FAIL lines a Python check printed as "ok NAME" / "bad NAME".
report_lines() {
    local kind name
    while IFS=' ' read -r kind name; do
        case "$kind" in ok) ok "$name" ;; bad) bad "$name" ;; esac
    done < "$1"
}

echo "--- U: the merge script alone ---"
MERGER="$TEMPLATE_DIR/.claude/scripts/codex-hooks-merge.py"
# 280802c7: nearest-adapter walk, before the 0.43 red-team fix; 3b79fee1: the first SessionStart line
# (#1739), replaced by the one with its own time limit before the 0.43 cut - not kept as the user's.
for rev in 0a74508a e5594b69 e08d29c6 740a8376 a098b823 280802c7 3b79fee1; do
    git -C "$TEMPLATE_DIR" show "$rev:$HOOKS" > "$TEST_ROOT/unit-$rev.json" 2>/dev/null \
        || rm -f "$TEST_ROOT/unit-$rev.json"
done
python3 - "$MERGER" "$TEMPLATE_DIR/$HOOKS" "$TEST_ROOT" > "$TEST_ROOT/unit.log" 2>&1 <<'PY'
import glob, json, os, subprocess, sys
merger, template_path, root = sys.argv[1:]
template_bytes = open(template_path, "rb").read()
template = json.loads(template_bytes)

def run(data, name, raw=None):
    src = os.path.join(root, f"in-{name}.json")
    out = os.path.join(root, f"out-{name}.json")
    with open(src, "w", encoding="utf-8") as handle:
        handle.write(raw if raw is not None else json.dumps(data, indent=2))
    res = subprocess.run([sys.executable, merger, template_path, src, out],
                         capture_output=True, text=True, check=False)
    body = open(out, "rb").read() if os.path.exists(out) else None
    lines = [line.split("\t", 1) for line in res.stdout.splitlines()]
    return res.returncode, body, lines

def check(name, cond):
    print(("ok " if cond else "bad ") + "U: " + name)

rc, body, lines = run(template, "same")
check("the template's own file merges to the same bytes, nothing reported", rc == 0 and body == template_bytes and not lines)

olds = sorted(glob.glob(os.path.join(root, "unit-*.json")))
for path in olds:
    rev = os.path.basename(path)[5:-5]
    rc, body, lines = run(None, f"old-{rev}", raw=open(path, encoding="utf-8").read())
    check(f"layout {rev} merges to the template byte for byte, nothing kept or removed",
          rc == 0 and body == template_bytes and not lines)
# CI checks out the full history (validate-template.yml, fetch-depth: 0): a missing layout there is
# a failure, not a skip, or the job would pass with fewer checks.
if os.environ.get("CI"):
    check("every old layout is in the history (CI)", len(olds) == 7)
elif not olds:
    print("ok U: (no git history here: old layouts skipped)")

# 0.43 red team, findings 2-3: the user's entries next to the nearest-adapter launch line of 280802c7
# survive the move to the topmost-adapter line with the completion token.
nearest = os.path.join(root, "unit-280802c7.json")
if os.path.exists(nearest):
    data = json.load(open(nearest, encoding="utf-8"))
    data["hooks"]["PreToolUse"][0]["hooks"].append({"type": "command", "command": "my-lint.sh"})
    data["hooks"]["Stop"] = [{"hooks": [{"type": "command", "command": "notify.sh"}]}]
    rc, body, lines = run(data, "nearest-own")
    merged = json.loads(body) if body else {}
    platform = [h for g in merged.get("hooks", {}).get("PreToolUse", []) for h in g["hooks"] if "guard_adapter.py" in h.get("command", "")]
    check("nearest-walk layout with own entries: every platform line becomes the template's",
          rc == 0 and platform == [h for g in template["hooks"]["PreToolUse"] for h in g["hooks"]])
    check("nearest-walk layout with own entries: both own entries kept",
          merged["hooks"]["PreToolUse"][0]["hooks"][-1] == {"type": "command", "command": "my-lint.sh"}
          and merged["hooks"].get("Stop") == data["hooks"]["Stop"]
          and sorted(e for k, e in lines if k == "kept") == ["PreToolUse [Bash]: my-lint.sh", "Stop [*]: notify.sh"])

# WP-592 F16: the style entry is the platform's by its launch line, not only byte for byte, so a
# changed timeout is replaced, not doubled; a style handler of the user's own (other line) stays.
data = json.loads(template_bytes)
data["hooks"]["UserPromptSubmit"][0]["hooks"][0]["timeout"] = 20
own_style = {"type": "command", "command": 'bash "$HOME/my/.claude/hooks/inject-communication-style.sh"'}
data["hooks"]["UserPromptSubmit"].insert(0, {"hooks": [own_style]})
rc, body, lines = run(data, "style-timeout")
merged = json.loads(body) if body else {}
style = [h for g in merged.get("hooks", {}).get("UserPromptSubmit", []) for h in g["hooks"]]
check("a style entry with another timeout is replaced by the template's, the own one kept",
      rc == 0 and style == [own_style] + template["hooks"]["UserPromptSubmit"][0]["hooks"]
      and [e for k, e in lines if k == "kept"] == [f"UserPromptSubmit [*]: {own_style['command']}"])

# A handler of the user's own that runs the migration is theirs: only the exact launch lines the
# template shipped are the platform's (red team of the pre-cut fix, L4).
own_migrate = {"type": "command", "command": 'bash "$HOME/IWE/.claude/skills/pack-subscribe/update-pack.sh" --migrate x.md; my-start.sh'}
own_mention = {"type": "command", "command": "echo update-pack.sh --migrate /.claude/skills/pack-subscribe/update-pack.sh"}
data = json.loads(template_bytes)
data["hooks"]["SessionStart"][0]["hooks"].append(own_migrate)
data["hooks"]["PreToolUse"].append({"matcher": "Bash", "hooks": [own_mention]})
rc, body, lines = run(data, "own-migrate")
merged = json.loads(body) if body else {}
check("own handlers that run or mention update-pack.sh --migrate stay, in every event",
      rc == 0 and own_migrate in merged["hooks"]["SessionStart"][0]["hooks"]
      and {"matcher": "Bash", "hooks": [own_mention]} in merged["hooks"]["PreToolUse"])
check("own handlers that run or mention update-pack.sh --migrate are named as kept, none removed",
      sorted(k for k, _ in lines) == ["kept", "kept"])

bash = template["hooks"]["PreToolUse"][0]
destructive = next(h for h in bash["hooks"] if "destructive-guard.sh" in h["command"])
extensions = next(h for h in bash["hooks"] if "extensions-gate.sh" in h["command"])
own_guard = dict(destructive, command=destructive["command"].replace("destructive-guard.sh", "my-guard.sh"))
data = json.loads(template_bytes)
pre = data["hooks"]["PreToolUse"]
pre[0]["hooks"] = [h for h in pre[0]["hooks"] if h != destructive]
pre.append({"matcher": "Bash", "hooks": [own_guard]})
pre.append({"matcher": "Bash|apply_patch", "hooks": [extensions, {"type": "command", "command": "mine"}]})
rc, body, lines = run(data, "edited")
merged = json.loads(body) if body else {}
mpre = merged.get("hooks", {}).get("PreToolUse", [])
check("a platform guard the user deleted comes back", rc == 0 and mpre[:3] == template["hooks"]["PreToolUse"])
check("the user's own guard wired through the adapter stays",
      {"matcher": "Bash", "hooks": [own_guard]} in mpre)
check("a platform guard under the user's own filter is dropped, the user's handler there stays",
      {"matcher": "Bash|apply_patch", "hooks": [{"type": "command", "command": "mine"}]} in mpre)
kinds = {}
for kind, entry in lines:
    kinds.setdefault(kind, []).append(entry)
check("the report keeps the own guard and the own handler",
      kinds.get("kept") == ["PreToolUse [Bash]: guard_adapter.py my-guard.sh", "PreToolUse [Bash|apply_patch]: mine"])
check("the report names the dropped platform guard, and only it",
      kinds.get("removed") == ["PreToolUse [Bash|apply_patch]: guard_adapter.py extensions-gate.sh"])
rc2, body2, _ = run(merged, "again")
check("a second merge gives the same bytes", rc2 == 0 and body2 == body)

for name, raw in (("list", "[]"), ("null-hooks", '{"hooks": null}'), ("group-without-hooks", '{"hooks": {"PreToolUse": [{"matcher": "Bash"}]}}'),
                  ("empty", ""), ("not-json", "{ broken")):
    rc, body, _ = run(None, f"shape-{name}", raw=raw)
    check(f"shape {name}: exit 2, nothing written", rc == 2 and body is None)

# 0.43 early checks 01.12, row 2: an own handler written inside a platform group kept its group but
# moved to the end of it. It now keeps its place among the platform handlers.
mine = {"type": "command", "command": "bash ~/own/second.sh"}
for place in (0, 1, len(bash["hooks"])):
    data = json.loads(template_bytes)
    data["hooks"]["PreToolUse"][0]["hooks"].insert(place, mine)
    rc, body, _ = run(data, f"place-{place}")
    got = json.loads(body)["hooks"]["PreToolUse"][0]["hooks"] if rc == 0 else []
    check(f"an own handler at place {place} of the platform Bash group stays at place {place}",
          got == data["hooks"]["PreToolUse"][0]["hooks"])
# Under an older launch line the platform handlers are rewritten, the own one still follows its twin.
data = json.loads(template_bytes)
group = data["hooks"]["PreToolUse"][0]["hooks"]
for handler in group:
    handler["command"] = handler["command"].replace("d=$(pwd -P)", "d=$(pwd)")
group.insert(1, mine)
rc, body, _ = run(data, "place-old-line")
got = json.loads(body)["hooks"]["PreToolUse"][0]["hooks"] if rc == 0 else []
check("older launch line: the own handler stays second, the platform lines become the template's",
      got[1:2] == [mine] and [h for h in got if h != mine] == bash["hooks"])
rc2, body2, _ = run(json.loads(body), "place-again")
check("an own handler kept in place: a second merge gives the same bytes", rc2 == 0 and body2 == body)

# 0.43 early checks 01.12, finding B: --own-only keeps the user's handlers alone, for a rollback to a
# release without .codex/hooks.json (the adapter is gone with it).
def run_own_only(data, name):
    src = os.path.join(root, f"own-in-{name}.json")
    out = os.path.join(root, f"own-out-{name}.json")
    with open(src, "w", encoding="utf-8") as handle:
        json.dump(data, handle, indent=2)
    res = subprocess.run([sys.executable, merger, "--own-only", template_path, src, out],
                         capture_output=True, text=True, check=False)
    body = json.load(open(out, encoding="utf-8")) if os.path.exists(out) else None
    return res.returncode, body, [line.split("\t", 1) for line in res.stdout.splitlines()]

data = json.loads(template_bytes)
data["hooks"]["PreToolUse"][0]["hooks"].insert(1, mine)
data["hooks"]["PreToolUse"].append({"matcher": "Bash", "hooks": [own_guard]})
# Other spellings of an adapter call (review F1): a relative path, a path through a variable.
relative = {"type": "command", "command": "python3 .codex/hooks/guard_adapter.py rel-guard.sh"}
through_var = {"type": "command", "command": 'A="$PWD/.codex/hooks"; python3 "$A/guard_adapter.py" var-guard.sh'}
data["hooks"]["PreToolUse"].append({"matcher": "Read", "hooks": [relative, through_var]})
data["hooks"]["Stop"] = [{"hooks": [{"type": "command", "command": "notify.sh"}]}]
data["model_note"] = "kept"
rc, body, lines = run_own_only(data, "mixed")
check("--own-only: only the own handlers stay, each in its group",
      rc == 0 and body["hooks"] == {"PreToolUse": [{"matcher": "Bash", "hooks": [mine]}],
                                    "Stop": [{"hooks": [{"type": "command", "command": "notify.sh"}]}]})
check("--own-only: other top-level keys stay", rc == 0 and body.get("model_note") == "kept")
check("--own-only: the report names the kept handlers and every own adapter call as removed",
      sorted(e for k, e in lines if k == "kept") == ["PreToolUse [Bash]: bash ~/own/second.sh", "Stop [*]: notify.sh"]
      and [e for k, e in lines if k == "removed"] == [
          "PreToolUse [Bash]: guard_adapter.py my-guard.sh",
          "PreToolUse [Read]: " + relative["command"],
          "PreToolUse [Read]: " + through_var["command"]])
rc, body, lines = run_own_only(template, "platform-only")
check("--own-only: a file of platform entries alone leaves no hooks and reports nothing",
      rc == 0 and body["hooks"] == {} and not lines)
PY
report_lines "$TEST_ROOT/unit.log"
grep -v '^ok \|^bad ' "$TEST_ROOT/unit.log" || true

echo "--- F: no merge possible (update.sh functions, stubbed lookups) ---"
# The functions are taken from update.sh as defined and run by the same bash as this test;
# update.sh itself is not run. The runner gets its paths as arguments.
F_ROOT="$TEST_ROOT/f"
mkdir -p "$F_ROOT"
{
    for fn in hash_file py_available backup_hook_before_overwrite merge_codex_hooks \
            copy_platform_file_preserving_user_space; do
        awk -v fn="$fn" '$0 ~ "^" fn "\\(\\) \\{" { on = 1 } on { print } on && /^}/ { on = 0 }' "$TEMPLATE_DIR/update.sh"
    done
    # codex_hooks_merge_entries lives in this library since WP-5 F81.6 part D
    cat "$TEMPLATE_DIR/setup/lib/codex-hooks-report.sh"
    cat <<'SH'
rule_was_safe_to_update() { return 1; }
reinject_user_section() { :; }
SCRIPT_DIR="$1" WORKSPACE_DIR="$2" TMPDIR_UPDATE="$3" HOOKS_BACKUP_RUN="" HOOKS_REPLACED=()
PY_BIN=python3
[ "$4" = nopython ] && PY_BIN=""
copy_platform_file_preserving_user_space "$5" "$WORKSPACE_DIR/.codex/hooks.json" .codex/hooks.json
echo "rc=$? replaced=${HOOKS_REPLACED[*]:-}"
SH
} > "$F_ROOT/runner.sh"
# f_case MODE — nopython | fail (writes half a file, exits 1) | killed (half a file, SIGKILL)
f_case() {
    local mode="$1" ws="$F_ROOT/$1/ws" tpl="$F_ROOT/$1/tpl" out
    mkdir -p "$ws/.codex" "$tpl/.claude/scripts" "$F_ROOT/$1/tmp"
    user_file "$TEMPLATE_DIR/$HOOKS" "$ws/$HOOKS"
    cp "$ws/$HOOKS" "$F_ROOT/$1/user.json"
    cat > "$tpl/.claude/scripts/codex-hooks-merge.py" <<PY
import os, signal, sys
with open(sys.argv[3], "w", encoding="utf-8") as handle:
    handle.write('{"hooks": {"PreToolUse": [')
    handle.flush()
    if "$mode" == "killed":
        os.kill(os.getpid(), signal.SIGKILL)
sys.exit(1)
PY
    out=$("$BASH" "$F_ROOT/runner.sh" "$tpl" "$ws" "$F_ROOT/$1/tmp" "$mode" "$TEMPLATE_DIR/$HOOKS" 2>&1)
    check "F/$mode: the working file is the template's, byte for byte" cmp -s "$TEMPLATE_DIR/$HOOKS" "$ws/$HOOKS"
    check "F/$mode: no other file next to it" [ "$(find "$ws/.codex" -type f | wc -l | tr -d ' ')" -eq 1 ]
    check "F/$mode: the user's file is kept byte for byte" \
        cmp -s "$(find "$ws/.backups/hooks-pre-update" -path '*/codex/hooks.json' -type f)" "$F_ROOT/$1/user.json"
    check "F/$mode: named as replaced as a whole, with the reason" grep -q "файл заменяется целиком" <<< "$out"
    check "F/$mode: the file is listed for the summary" grep -q "rc=0 replaced=.codex/hooks.json" <<< "$out"
}
f_case nopython
f_case fail
f_case killed

mkdir -p "$WORKSPACE_DIR/.codex"

echo "--- A: Step 5 propagation, own entries next to the old platform entries ---"
user_file "$OLD_HOOKS_FILE" "$WORKSPACE_DIR/$HOOKS"
cp "$WORKSPACE_DIR/$HOOKS" "$TEST_ROOT/user-hooks.json"
run_update "$TEST_ROOT/out-a.log"; RC=$?
check "A: update exits 0 (rc=$RC)" [ "$RC" -eq 0 ]
expect_merged A
check "A: exactly one copy of the user's file, byte for byte" copies_are 1 "$TEST_ROOT/user-hooks.json"
check "A: one line names the kept entries" in_log \
    ".codex/hooks.json — записи платформы обновлены, ваши записи сохранены (3: PreToolUse [Bash]: bash ~/own/inside-platform-group.sh; PreToolUse [Bash]: bash ~/own/bash-check.sh; PostToolUse [Write]: bash ~/own/after-write.sh); прежняя версия: " out-a.log
check "A: no 'return your lines from the copy' warning" not_in_log "верните" out-a.log

echo "--- B: a second update changes nothing ---"
cp "$WORKSPACE_DIR/$HOOKS" "$TEST_ROOT/after-a.json"
run_update "$TEST_ROOT/out-b.log"; RC=$?
check "B: update exits 0 (rc=$RC)" [ "$RC" -eq 0 ]
check "B: the file is byte-identical" cmp -s "$TEST_ROOT/after-a.json" "$WORKSPACE_DIR/$HOOKS"
check "B: no new copy" copies_are 1
check "B: the file is not mentioned" not_in_log ".codex/hooks.json" out-b.log

echo "--- S: stale repair (template already up to date) ---"
rm -rf "$WORKSPACE_DIR/.backups"
user_file "$OLD_HOOKS_FILE" "$WORKSPACE_DIR/$HOOKS"
cp "$WORKSPACE_DIR/$HOOKS" "$TEST_ROOT/user-hooks.json"
run_update "$TEST_ROOT/out-s.log"; RC=$?
check "S: update exits 0 (rc=$RC)" [ "$RC" -eq 0 ]
check "S: the 'всё актуально' path" in_log "Всё актуально" out-s.log
expect_merged S
check "S: exactly one copy of the user's file, byte for byte" copies_are 1 "$TEST_ROOT/user-hooks.json"
cp "$WORKSPACE_DIR/$HOOKS" "$TEST_ROOT/after-s.json"
run_update "$TEST_ROOT/out-s2.log"
check "S: a second run leaves the file byte-identical" cmp -s "$TEST_ROOT/after-s.json" "$WORKSPACE_DIR/$HOOKS"
check "S: a second run keeps no new copy" copies_are 1

echo "--- D: the user's file is not JSON ---"
rm -rf "$WORKSPACE_DIR/.backups"
printf '{ "hooks": { "PreToolUse": [ broken\n' > "$WORKSPACE_DIR/$HOOKS"
cp "$WORKSPACE_DIR/$HOOKS" "$TEST_ROOT/broken.json"
run_update "$TEST_ROOT/out-d.log"; RC=$?
check "D: update exits 0 (rc=$RC)" [ "$RC" -eq 0 ]
check "D: the file is the template's" cmp -s "$TEMPLATE_DIR/$HOOKS" "$WORKSPACE_DIR/$HOOKS"
check "D: the broken file is kept byte for byte" copies_are 1 "$TEST_ROOT/broken.json"
check "D: the output says the file is not read as JSON and replaced" in_log \
    "ваш файл не читается как JSON подключения хуков" out-d.log
check "D: the summary tells to return own entries from the copy" in_log \
    ".codex/hooks.json слить не удалось (причина — выше), он заменён целиком: свои записи верните из копии" out-d.log

echo "--- E: no user file ---"
rm -rf "$WORKSPACE_DIR/.backups"
rm -f "$WORKSPACE_DIR/$HOOKS"
run_update "$TEST_ROOT/out-e.log"; RC=$?
check "E: update exits 0 (rc=$RC)" [ "$RC" -eq 0 ]
check "E: the file is created from the template" cmp -s "$TEMPLATE_DIR/$HOOKS" "$WORKSPACE_DIR/$HOOKS"
check "E: no copy" copies_are 0

echo "--- R: a deleted platform guard, an own guard through the adapter, a platform guard under an own filter ---"
rm -rf "$WORKSPACE_DIR/.backups"
cp "$TEST_ROOT/in-edited.json" "$WORKSPACE_DIR/$HOOKS"
cp "$WORKSPACE_DIR/$HOOKS" "$TEST_ROOT/user-r.json"
run_update "$TEST_ROOT/out-r.log"; RC=$?
check "R: update exits 0 (rc=$RC)" [ "$RC" -eq 0 ]
check "R: the workspace file is the merge of the user's file" cmp -s "$TEST_ROOT/out-edited.json" "$WORKSPACE_DIR/$HOOKS"
check "R: one copy of the user's file" copies_are 1 "$TEST_ROOT/user-r.json"
check "R: the kept line names both own entries" in_log \
    "ваши записи сохранены (2: PreToolUse [Bash]: guard_adapter.py my-guard.sh; PreToolUse [Bash|apply_patch]: mine); прежняя версия: " out-r.log
check "R: one line names the dropped platform guard and the copy" in_log \
    ".codex/hooks.json — убраны записи с проверками платформы, которых шаблон под этим событием и фильтром не подключает (1: PreToolUse [Bash|apply_patch]: guard_adapter.py extensions-gate.sh); они остались в копии: " out-r.log

# regular_file PATH — PATH is a file and not a symbolic link.
regular_file() { [ -f "$1" ] && [ ! -L "$1" ]; }
echo "--- L: the workspace file is a link to a personal file (0.43 code audit, install-4) ---"
rm -rf "$WORKSPACE_DIR/.backups"
mkdir -p "$TEST_ROOT/personal"
user_file "$OLD_HOOKS_FILE" "$TEST_ROOT/personal/hooks.json"
cp "$TEST_ROOT/personal/hooks.json" "$TEST_ROOT/user-l.json"
rm -f "$WORKSPACE_DIR/$HOOKS"
ln -s "$TEST_ROOT/personal/hooks.json" "$WORKSPACE_DIR/$HOOKS"
run_update "$TEST_ROOT/out-l.log"; RC=$?
check "L: update exits 0 (rc=$RC)" [ "$RC" -eq 0 ]
check "L: the personal file is not changed" cmp -s "$TEST_ROOT/user-l.json" "$TEST_ROOT/personal/hooks.json"
check "L: the link is replaced by a regular file" regular_file "$WORKSPACE_DIR/$HOOKS"
expect_merged L
check "L: the output names the link and its target" in_log \
    ".codex/hooks.json был ссылкой на $TEST_ROOT/personal/hooks.json: на месте ссылки теперь обычный файл, файл по ссылке не изменён." out-l.log
check "L: no temporary file left next to it" [ "$(find "$WORKSPACE_DIR/.codex" -name 'hooks.json.update-*' | wc -l | tr -d ' ')" -eq 0 ]

echo "--- L2: a link to a file that does not exist ---"
rm -f "$WORKSPACE_DIR/$HOOKS"
ln -s "$TEST_ROOT/personal/missing.json" "$WORKSPACE_DIR/$HOOKS"
run_update "$TEST_ROOT/out-l2.log"; RC=$?
check "L2: update exits 0 (rc=$RC)" [ "$RC" -eq 0 ]
check "L2: nothing is created where the link pointed" [ ! -e "$TEST_ROOT/personal/missing.json" ]
check "L2: the workspace file is a regular file" regular_file "$WORKSPACE_DIR/$HOOKS"
check "L2: the workspace file is the template's" cmp -s "$TEMPLATE_DIR/$HOOKS" "$WORKSPACE_DIR/$HOOKS"

echo "--- L3: a link to a file with the template's content (0.43.1 code audit, P2) ---"
rm -f "$WORKSPACE_DIR/$HOOKS"
cp "$TEMPLATE_DIR/$HOOKS" "$TEST_ROOT/personal/same.json"
ln -s "$TEST_ROOT/personal/same.json" "$WORKSPACE_DIR/$HOOKS"
run_update "$TEST_ROOT/out-l3.log"; RC=$?
check "L3: update exits 0 (rc=$RC)" [ "$RC" -eq 0 ]
check "L3: the link is replaced by a regular file" regular_file "$WORKSPACE_DIR/$HOOKS"
check "L3: the linked file is not changed" cmp -s "$TEMPLATE_DIR/$HOOKS" "$TEST_ROOT/personal/same.json"

echo "--- L4: the .codex folder is a link to a folder outside the workspace (0.43.1 code audit, P1) ---"
rm -f "$WORKSPACE_DIR/$HOOKS"
mkdir -p "$TEST_ROOT/outside"
mv "$WORKSPACE_DIR/.codex" "$TEST_ROOT/outside/codex"
user_file "$OLD_HOOKS_FILE" "$TEST_ROOT/outside/codex/hooks.json"
cp "$TEST_ROOT/outside/codex/hooks.json" "$TEST_ROOT/outside-before.json"
ln -s "$TEST_ROOT/outside/codex" "$WORKSPACE_DIR/.codex"
run_update "$TEST_ROOT/out-l4.log"; RC=$?
check "L4: the file in the outside folder is not changed" cmp -s "$TEST_ROOT/outside-before.json" "$TEST_ROOT/outside/codex/hooks.json"
check "L4: the output names the folder and why" in_log "$HOOKS — не обновлён: его папка ведёт по ссылке за пределы рабочей папки" out-l4.log
rm -f "$WORKSPACE_DIR/.codex"
mv "$TEST_ROOT/outside/codex" "$WORKSPACE_DIR/.codex"

if [ "$FAIL" -gt 0 ]; then
    for log in "$TEST_ROOT"/out-*.log; do
        echo "--- $(basename "$log"): lines about hooks.json ---"
        grep -n "hooks\.json" "$log" | head -10
    done
fi
echo "codex-hooks-update-merge: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
