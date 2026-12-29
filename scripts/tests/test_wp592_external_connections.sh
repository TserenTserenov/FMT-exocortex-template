#!/usr/bin/env bash
# test_wp592_external_connections.sh — WP-592 F6: a connection made once, outside of what an update refreshes,
# must not become outdated in silence. Contract:
#   R  setup/external-connections.tsv has a row for every program setup.sh runs and update.sh does not, and for
#      every setup/install-* program setup.sh does not run; each row is true (file, function, call site);
#   N  the scan notices a missing row, a stale row and a function nobody calls;
#   M  update.sh names the command when the Codex access to the memory no longer fits, and only then.
# update.sh and setup.sh are read, not run; the functions under test run as defined in update.sh.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
TMP=$(mktemp -d "${TMPDIR:-/tmp}/iwe-connections.XXXXXX") && TMP=$(cd "$TMP" && pwd -P)
trap 'rm -rf "${TMP:?}"' EXIT
PY=$(command -v python3) || { echo "SKIP: no python3"; exit 0; }

FAILS=0
ok()   { echo "  ok: $1"; }
fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

cat > "$TMP/scan.py" <<'PYEOF'
"""Compare the register with setup.sh and update.sh: scan.py ROOT REGISTER UPDATE_SH; prints the problems."""
import re
import sys
from pathlib import Path

root, register, update_path = map(Path, sys.argv[1:])
PROGRAM = re.compile(r"\$\{?(?:TEMPLATE_DIR|SCRIPT_DIR)\}?/([\w./-]+\.(?:sh|py))")
SEEN = re.compile(r"fn:\w+|update|tells|static|manual")


def code(path):
    """The lines of a script without comments and without lines that only print."""
    lines = path.read_text(encoding="utf-8").split("\n")
    return "\n".join(line for line in lines if not re.match(r"\s*(#|(\|\|\s*)?echo\s)", line))


def function_body(text, name):
    found = re.search(rf"(?ms)^{name}\(\) \{{\n(.*?)^\}}$", text)
    return found.group(1) if found else None


update_text = update_path.read_text(encoding="utf-8")
in_setup = set(PROGRAM.findall(code(root / "setup.sh")))
# By name: update.sh reaches some programs through a computed folder.
update_code = code(update_path)
needed = {path for path in in_setup if Path(path).name not in update_code}
needed |= {f"setup/{path.name}" for path in (root / "setup").glob("install-*")} - in_setup

problems, rows = [], {}
for line in register.read_text(encoding="utf-8").splitlines():
    if line.startswith("#"):
        continue
    cells = line.split("\t")
    if len(cells) != 4 or not all(cells) or not SEEN.fullmatch(cells[2]):
        problems.append(f"bad row: {line}")
        continue
    if cells[0] in rows:
        problems.append(f"two rows: {cells[0]}")
    rows[cells[0]] = cells[2]
problems += [f"no row: {path}" for path in sorted(needed - set(rows))]

reported = function_body(update_text, "report_outdated_connections") or ""
for step, seen in rows.items():
    if not (root / step.removeprefix("doc:").split("#")[0]).is_file():
        problems.append(f"no such file: {step}")
    if not step.startswith("doc:") and step not in needed:
        problems.append(f"stale row, an update runs it: {step}")
    if seen.startswith("fn:"):
        name = seen[3:]
        body = function_body(update_text, name)
        if body is None or step not in body:
            problems.append(f"{name} does not check {step}")
        if not re.search(rf"^\s*{name}$", reported, re.M):
            problems.append(f"{name} is not called by report_outdated_connections")
    if seen == "update" and step not in update_text:
        problems.append(f"update.sh does not name {step}")
if len(needed) < 5 or len(in_setup) < 10:
    problems.append(f"the scan found too little: {len(in_setup)} programs in setup.sh, {len(needed)} need a row")
print("\n".join(problems))
sys.exit(1 if problems else 0)
PYEOF

REGISTER="$ROOT/setup/external-connections.tsv"
scan() { "$PY" "$TMP/scan.py" "$ROOT" "$1" "$2"; }

echo "== R: the register =="
if out=$(scan "$REGISTER" "$ROOT/update.sh"); then ok "complete and true"; else fail "$out"; fi

echo "== N: the scan is able to fail =="
# notices NAME EXPECTED REGISTER UPDATE_SH
notices() {
  local out
  if out=$(scan "$3" "$4"); then fail "$1: not noticed"
  elif grep -qF "$2" <<<"$out"; then ok "$1"
  else fail "$1: $out"; fi
}
grep -v '^scripts/kimi-lock-prepare.sh' "$REGISTER" > "$TMP/missing.tsv"
notices "a missing row" "no row: scripts/kimi-lock-prepare.sh" "$TMP/missing.tsv" "$ROOT/update.sh"
{ cat "$REGISTER"; printf 'setup/build-runtime.sh\tx\tstatic\tx\n'; } > "$TMP/stale.tsv"
notices "a step the update already runs" "stale row" "$TMP/stale.tsv" "$ROOT/update.sh"
grep -v '^    report_outdated_codex_memory$' "$ROOT/update.sh" > "$TMP/update-uncalled.sh"
notices "a check nobody calls" "is not called by" "$REGISTER" "$TMP/update-uncalled.sh"

echo "== M: Codex and the memory =="
WS="$TMP/my IWE"
CONFIG="$WS/.codex/config.toml"
INSTALLER="$ROOT/setup/install-codex-memory.sh"
export HOME="$TMP/home"
unset CODEX_HOME
mkdir -p "$WS/.codex" "$HOME/.codex"
for slug in old new; do
  mkdir -p "$HOME/.claude/projects/$slug/memory"
  : > "$HOME/.claude/projects/$slug/memory/MEMORY.md"
done
point_memory() { rm -f "$WS/memory"; ln -s "$HOME/.claude/projects/$1/memory" "$WS/memory"; }

awk 'index($0, "report_outdated_codex_memory() {") == 1 { found = 1 } found { print } found && /^}$/ { exit }' \
  "$ROOT/update.sh" > "$TMP/func.sh"
[ -s "$TMP/func.sh" ] || { echo "FATAL: report_outdated_codex_memory not found" >&2; exit 2; }
TEMPLATE="$ROOT"
report() (
  set -e
  # shellcheck disable=SC2034  # read by the sourced function
  SCRIPT_DIR="$TEMPLATE" WORKSPACE_DIR="$WS"
  # shellcheck disable=SC1091
  . "$TMP/func.sh"
  report_outdated_codex_memory
)
# expect NAME yes|no — the reminder, exit 0 and an untouched config
expect() {
  local out rc got=no
  cp "$CONFIG" "$TMP/before"
  out=$(report 2>&1); rc=$?
  grep -qF "install-codex-memory.sh\" --workspace \"$WS\"" <<<"$out" && got=yes
  if [ "$rc" -eq 0 ] && [ "$got" = "$2" ] && cmp -s "$TMP/before" "$CONFIG" && { [ "$2" = yes ] || [ -z "$out" ]; }
  then ok "$1"; else fail "$1: rc=$rc reminder=$got out=$out"; fi
}
cp "$ROOT/.codex/config.toml" "$CONFIG"
point_memory old
expect "never opened: silent" no
bash "$INSTALLER" --workspace "$WS" >/dev/null || fail "the installer refused"
expect "opened and current: silent" no
point_memory new
expect "the memory folder moved: reminds" yes
TEMPLATE="$TMP/older"
mkdir -p "$TEMPLATE/setup"
echo 'touch "$0.ran"; exit 4' > "$TEMPLATE/setup/install-codex-memory.sh"
expect "an older installer without --check: silent" no
if [ ! -e "$TEMPLATE/setup/install-codex-memory.sh.ran" ]; then ok "and it is not run"; else fail "the older installer was run"; fi
TEMPLATE="$ROOT"
bash "$INSTALLER" --workspace "$WS" >/dev/null || fail "the installer refused after the move"
expect "opened again: silent" no
printf '[sandbox_workspace_write]\nwritable_roots = ["/opt/own"]\n' > "$HOME/.codex/config.toml"
expect "the user has a list of their own by now: reminds" yes
bash "$INSTALLER" --workspace "$WS" >/dev/null 2>&1
expect "the command took our section back: silent" no

# The command refuses or has nothing to open, and still takes back a section that no longer fits.
# opened NAME — the access is opened with the ordinary memory folder; the caller then changes the setup
opened() {
  rm -f "$HOME/.codex/config.toml"
  cp "$ROOT/.codex/config.toml" "$CONFIG"
  point_memory old
  bash "$INSTALLER" --workspace "$WS" >/dev/null || fail "$1: the installer refused"
}
# taken_back NAME — reminded before the command, silent after it, the config is the template's again
taken_back() {
  expect "$1: reminds" yes
  bash "$INSTALLER" --workspace "$WS" >/dev/null 2>&1
  expect "$1: silent after the command" no
  if cmp -s "$ROOT/.codex/config.toml" "$CONFIG"; then ok "$1: only our section is gone"; else fail "$1: config differs"; fi
}
opened inside
rm "$WS/memory"
mkdir "$WS/memory"
: > "$WS/memory/MEMORY.md"
taken_back "the memory is inside the workspace now"
rm "$WS/memory/MEMORY.md"
rmdir "$WS/memory"
opened elsewhere
mkdir -p "$TMP/vault"
: > "$TMP/vault/MEMORY.md"
rm "$WS/memory"
ln -s "$TMP/vault" "$WS/memory"
taken_back "the memory link leads to another folder"
opened empty
rm "$HOME/.claude/projects/new/memory/MEMORY.md"
point_memory new
taken_back "the new memory folder has no MEMORY.md"
opened linked
mv "$CONFIG" "$TMP/own-config.toml"
ln -s "$TMP/own-config.toml" "$CONFIG"
: > "$HOME/.claude/projects/new/memory/MEMORY.md"
point_memory new
expect "the config is the user's own file behind a link: silent" no

echo
if [ "$FAILS" -gt 0 ]; then
  echo "FAILED: $FAILS check(s)"
  exit 1
fi
echo "PASS"
