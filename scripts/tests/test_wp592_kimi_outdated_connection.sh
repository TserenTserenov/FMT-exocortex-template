#!/usr/bin/env bash
# shellcheck disable=SC2034  # the subshell sets variables that the functions sourced from the scripts read
# test_wp592_kimi_outdated_connection.sh — WP-592 F6: an update never edits the user's Kimi config, so after
# 0.43.2 -> 0.44 a connected Kimi Code silently had no memory and no style. Contract:
#   U  update.sh report_outdated_kimi_connection names the command when a Kimi config holds an outdated block
#      of this workspace, also without tomllib and after a rollback; it is silent for a current block, for a
#      block of another workspace and for someone who never connected Kimi; the config stays byte for byte;
#   G  session-guard.sh open --agent kimi says the same to Kimi, and only to Kimi;
#   P  update.sh calls the report in both final summaries, before the CLAUDE.md conflict exit, not in --check.
# The functions run as defined in the scripts; the scripts themselves are not run. Python 3.11+ (tomllib).
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
INSTALLER="$ROOT/setup/install-kimi-guards.py"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/iwe-kimi-outdated.XXXXXX") && TMP=$(cd "$TMP" && pwd -P)
trap 'rm -rf "${TMP:?}"' EXIT
PY=$(command -v python3)
"$PY" -c 'import tomllib' 2>/dev/null || { echo "SKIP: python3 without tomllib (3.11+)"; exit 0; }

FAILS=0
ok()   { echo "  ok: $1"; }
fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

export HOME="$TMP/home"
unset KIMI_SHARE_DIR KIMI_CODE_HOME
WS="$TMP/my IWE"
CONFIG="$HOME/.kimi-code/config.toml"
mkdir -p "$WS/.codex" "$WS-old" "$WS/.claude/hooks" "$HOME/.kimi-code"
cp -R "$ROOT/.codex/hooks" "$WS/.codex/hooks"
: > "$WS/.claude/hooks/destructive-guard.sh"

# write_config KIND — a config with a block of: current | 0.43 (guard only) | 0.44 (every program named) |
# other, other-0.44 (a block of a workspace whose path begins with this one's; its folder exists) |
# moved, moved-0.44 (the folder is gone) | unplugged (its parent too) | linked (a link to this workspace) | none
write_config() {
  "$PY" - "$INSTALLER" "$WS" "$1" > "$CONFIG" <<'PYEOF'
import importlib.util, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("installer", sys.argv[1])
installer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(installer)
ws, kind = Path(sys.argv[2]), sys.argv[3]
if kind.startswith("other"):
    ws = Path(str(ws) + "-old")
if kind.startswith("moved"):
    ws = Path(str(ws) + "'s \\ gone")
print('default_model = "mine"\n')
if kind == "unplugged":
    ws = Path("/no such disk/IWE")
if kind == "linked":
    ws = Path(str(ws) + "-link")
if kind in ("current", "other", "moved", "unplugged", "linked"):
    print(installer.block(ws, True))
elif kind != "none":
    print(installer.block(ws, False))
if kind.endswith("0.44"):
    for event, script in (("SessionStart", "memory-index-for-agent.sh"),
                          ("UserPromptSubmit", "inject-communication-style.sh")):
        command = (installer.context_head(ws) + f'.claude/hooks/{script}"; case "$(pwd -P)/" in "$W"/*) '
                   '[ -f "$S" ] && o=$(bash "$S") && [ -n "$o" ] && printf \'%s\\n\' "$o" ;; esac; exit 0')
        print(f"[[hooks]]\nevent = \"{event}\"\ncommand = {installer.toml_string(command)}\ntimeout = 15")
PYEOF
}

# extract FILE FUNCTION... — append the functions as defined in FILE to $FUNCS
extract() {
  local file="$1" fn; shift
  for fn in "$@"; do
    awk -v signature="$fn() {" 'index($0, signature) == 1 { found = 1 } found { print } found && /^}$/ { exit }' \
      "$file" >> "$FUNCS"
    grep -q "^$fn() {" "$FUNCS" || { echo "FATAL: $fn not found in $file" >&2; exit 2; }
  done
}

FUNCS="$TMP/update-funcs.sh"
extract "$ROOT/update.sh" py_available kimi_configs_naming_workspace report_outdated_kimi_connection
TEMPLATE_DIR="$ROOT"
report() (  # report [PY] — PY stands in for the Python update.sh picked
  # shellcheck disable=SC1090
  . "$FUNCS"
  set -e
  SCRIPT_DIR="$TEMPLATE_DIR" WORKSPACE_DIR="$WS" PY_BIN="${1-$PY}"
  report_outdated_kimi_connection
)
reminds() { grep -qF "install-kimi-guards.py\" --workspace \"$WS\"" <<<"$1"; }

# expect NAME CONFIG_KIND yes|no [PY]
expect() {
  local out rc got=no
  write_config "$2"
  cp "$CONFIG" "$TMP/before"
  if [ $# -ge 4 ]; then out=$(report "$4" 2>&1); rc=$?; else out=$(report 2>&1); rc=$?; fi
  reminds "$out" && got=yes
  if [ "$rc" -eq 0 ] && [ "$got" = "$3" ] && cmp -s "$TMP/before" "$CONFIG" && { [ "$3" = yes ] || [ -z "$out" ]; }
  then ok "$1"; else fail "$1: rc=$rc reminder=$got out=$out"; fi
}

echo "== U: update.sh =="
expect "a block of 0.43 (guard only): reminds" 0.43 yes
expect "a block of 0.44 (programs named one by one): reminds" 0.44 yes
expect "a current block: silent" current no
expect "a block of another workspace: silent" other no
expect "an old block of another workspace: silent" other-0.44 no
expect "Kimi never connected: silent" none no

echo "== U: a moved workspace =="
# expect_moved NAME CONFIG_KIND yes|no — the message about a folder that is gone, exit 0, an untouched config
expect_moved() {
  local out rc got=no
  write_config "$2"
  cp "$CONFIG" "$TMP/before"
  out=$(report 2>&1); rc=$?
  grep -qF "которой больше нет" <<<"$out" && got=yes
  if [ "$rc" -eq 0 ] && [ "$got" = "$3" ] && cmp -s "$TMP/before" "$CONFIG" && { [ "$3" = yes ] || [ -z "$out" ]; }
  then ok "$1"; else fail "$1: rc=$rc message=$got out=$out"; fi
}
expect_moved "a current block of a folder that is gone: told" moved yes
expect_moved "an old block of a folder that is gone: told" moved-0.44 yes
# Both printed commands work as printed.
write_config moved
report > "$TMP/advice" 2>&1
connect=$(grep -F -- '--workspace' "$TMP/advice" | grep -vF -- '--remove')
remove=$(grep -F -- '--remove' "$TMP/advice")
eval "$remove" > /dev/null
if [ -z "$(report 2>&1)" ] && ! grep -qF kimi_guard_adapter "$CONFIG"; then ok "the printed removal takes the old block away"
else fail "removal: $remove"; fi
write_config moved
eval "$connect" > /dev/null
if [ -z "$(report 2>&1)" ] && grep -qF "gone" "$CONFIG"; then ok "the printed connection ends the message, the old block stays"
else fail "connection: $connect"; fi
expect_moved "the parent folder is gone as well (an unplugged disk): silent" unplugged no
mkdir -p "$HOME/.kimi"
write_config moved
mv "$CONFIG" "$HOME/.kimi/config.toml"
expect_moved "terminal Kimi names the gone folder, Kimi Code is connected here: silent" current no
expect_moved "only terminal Kimi is connected, to the gone folder: told" none yes
printf 'not = [toml\n' > "$CONFIG"
if grep -qF "которой больше нет" <<<"$(report 2>&1)"; then ok "an unreadable second config does not change the text"
else fail "unreadable second config: $(report 2>&1)"; fi
rm "$HOME/.kimi/config.toml"
ln -s "$WS" "$WS-link"
expect "moved, a link is left at the old place: reminds as outdated" linked yes

echo "== U: without Python 3.11 =="
NO_TOML="$TMP/python-no-tomllib"
printf '#!/bin/sh\nexit 3\n' > "$NO_TOML"
chmod +x "$NO_TOML"
expect "no tomllib, a block of 0.43: reminds" 0.43 yes "$NO_TOML"
expect "no tomllib, a current block: silent" current no "$NO_TOML"
expect "no python at all, a block of 0.44: reminds" 0.44 yes ""
expect "no tomllib, an old block of another workspace: silent" other-0.44 no "$NO_TOML"

mv "$WS/.codex/hooks/kimi_context_adapter.py" "$TMP/adapter"
# The installer of 0.44 does not know the context adapter and answers 1 to a block of a later release.
TEMPLATE_DIR="$TMP/template-0.44"
mkdir -p "$TEMPLATE_DIR/setup"
echo 'raise SystemExit(1)' > "$TEMPLATE_DIR/setup/install-kimi-guards.py"
expect "a rollback to 0.44 left the new block without its adapter: reminds" current yes
expect "a rollback, the block of 0.44 fits: silent" 0.44 no
mv "$TMP/adapter" "$WS/.codex/hooks/kimi_context_adapter.py"
TEMPLATE_DIR="$ROOT"

echo "== G: session-guard.sh =="
FUNCS="$TMP/guard-funcs.sh"
extract "$ROOT/scripts/session-guard.sh" _warn_outdated_kimi_connection
opened() (  # opened AGENT
  # shellcheck disable=SC1090
  . "$FUNCS"
  set -e
  AGENT="$1" IWE_ROOT="$WS" SESSION_GUARD_SELF="$ROOT/scripts/session-guard.sh"
  _warn_outdated_kimi_connection
)
write_config 0.43
out=$(opened kimi 2>&1); rc=$?
if [ "$rc" -eq 0 ] && reminds "$out"; then ok "kimi with an old block: told"; else fail "kimi, old block: rc=$rc $out"; fi
if [ -z "$(opened kimi 2>/dev/null)" ]; then ok "nothing goes to stdout (callers parse it)"; else fail "stdout is not empty"; fi
out=$(opened claude-code 2>&1); rc=$?
if [ "$rc" -eq 0 ] && [ -z "$out" ]; then ok "another agent: silent"; else fail "claude-code: rc=$rc $out"; fi
for kind in current none; do
  write_config "$kind"
  out=$(opened kimi 2>&1); rc=$?
  if [ "$rc" -eq 0 ] && [ -z "$out" ]; then ok "kimi, config '$kind': silent"; else fail "kimi, $kind: rc=$rc $out"; fi
done
write_config moved
out=$(opened kimi 2>&1); rc=$?
if [ "$rc" -eq 0 ] && grep -qF "которой больше нет" <<<"$out" && [ -z "$(opened kimi 2>/dev/null)" ]
then ok "kimi, a moved workspace: told on stderr"; else fail "kimi, moved: rc=$rc $out"; fi
printf 'not = [toml\n' > "$CONFIG"
out=$(opened kimi 2>&1); rc=$?
if [ "$rc" -eq 0 ] && [ -z "$out" ]; then ok "an unreadable config never stops the open"; else fail "unreadable: rc=$rc $out"; fi
calls=$(grep -c '^ *_warn_outdated_kimi_connection$' "$ROOT/scripts/session-guard.sh")
if [ "$calls" -eq 2 ]; then ok "called by the WP open and by the housekeeping open"; else fail "calls: $calls"; fi

echo "== P: places in update.sh =="
first=$(grep -n '^    \$CHECK_ONLY || report_outdated_connections$' "$ROOT/update.sh" | cut -d: -f1)
last=$(grep -n '^report_outdated_connections$' "$ROOT/update.sh" | cut -d: -f1)
conflict=$(grep -n '^if \$CLAUDE_CONFLICT_DETECTED; then$' "$ROOT/update.sh" | tail -1 | cut -d: -f1)
if [ -n "$first" ]; then ok "nothing to update: reported, not in --check"; else fail "no call in the no-changes summary"; fi
if [ -n "$last" ] && [ -n "$conflict" ] && [ "$last" -lt "$conflict" ]; then ok "after an update: before the conflict exit"
else fail "call at ${last:-none}, conflict at ${conflict:-none}"; fi

echo
if [ "$FAILS" -gt 0 ]; then
  echo "FAILED: $FAILS check(s)"
  exit 1
fi
echo "PASS"
