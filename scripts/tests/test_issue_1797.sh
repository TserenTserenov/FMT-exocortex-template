#!/usr/bin/env bash
# Regression for issue #1797: scripts/ledger-append.sh left <ledger>.yaml.lock and
# <ledger>.yaml.bak (and <ledger>.yaml.lockdir/ without flock) next to a ledger the
# governance repo tracks, so `git status` of that repo collected untracked files after
# every Week Close. The script now removes the backup after a successful write and
# hides its lock state through the repo's local .git/info/exclude.
#
# Usage: test_issue_1797.sh [path-to-ledger-append.sh]
#   The optional argument runs the same checks against another copy of the script
#   (e.g. the pre-fix version from `git show origin/main:scripts/ledger-append.sh`
#   placed next to the current scripts/lib/).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
SCRIPT="${1:-$ROOT/scripts/ledger-append.sh}"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/ledger-1797.XXXXXX")"
trap 'rm -rf -- "$TMP"' EXIT
mkdir -p "$TMP/home" "$TMP/tmp"
# ledger-append.sh needs PyYAML; a --user install lives under the real HOME (same pin as run-issue-tests.sh)
PYTHONUSERBASE="${PYTHONUSERBASE:-$(python3 -m site --user-base 2>/dev/null || true)}"
export PYTHONUSERBASE
export HOME="$TMP/home" TMPDIR="$TMP/tmp"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
unset IWE_ROOT IWE_WORKSPACE IWE_GOVERNANCE_REPO IWE_TEMPLATE IWE_LEDGER_DIR
# ledger-append.sh kicks a publisher unit through systemctl; a stub keeps a test
# run from starting the real one on a host that has it.
mkdir -p "$TMP/stub-bin"
printf '#!/bin/sh\nexit 1\n' > "$TMP/stub-bin/systemctl"
chmod +x "$TMP/stub-bin/systemctl"
export PATH="$TMP/stub-bin:$PATH"

PASSES=0
FAILS=0
ok()  { echo "  ✅ PASS: $*"; PASSES=$((PASSES + 1)); }
bad() { echo "  ❌ FAIL: $*" >&2; FAILS=$((FAILS + 1)); }

LEDGER_REL="machine/ledger/week/2099/week-2099-W01.yaml"

new_repo() {  # -> path of a governance-like repo with one commit
  local d
  d=$(mktemp -d "$TMP/case.XXXXXX")
  git init -q -b main "$d/gov"
  echo seed > "$d/gov/README.md"
  git -C "$d/gov" add README.md && git -C "$d/gov" commit -q -m seed
  printf '%s\n' "$d/gov"
}

append() {  # <repo> <answer> [PATH override]
  IWE_LEDGER_DIR="$1/machine/ledger" bash "$SCRIPT" week 2099-W01 pilot_answer \
    "{\"subtype\":\"preclose_retro\",\"retro_worked\":\"$2\"}" week-close >/dev/null 2>&1
}

event_count() {  # <ledger file>
  python3 -c 'import sys,yaml; print(len(yaml.safe_load(open(sys.argv[1]))["events"]))' "$1" 2>/dev/null || echo 0
}

untracked() {  # <repo> -> untracked paths, one per line
  git -C "$1" status --porcelain --untracked-files=all | sed -n 's/^?? //p'
}

echo "--- #1797 A: append + commit leaves a clean working tree ---"
R=$(new_repo)
append "$R" first
if [ -f "$R/$LEDGER_REL" ]; then ok "ledger written"; else bad "ledger not written"; fi
git -C "$R" add "$LEDGER_REL" && git -C "$R" commit -q -m "week-close: W01"
append "$R" second   # second write: the ledger exists, so the backup step runs
git -C "$R" add "$LEDGER_REL" && git -C "$R" commit -q -m "week-close: W01 again"
left=$(untracked "$R")
if [ -z "$left" ]; then ok "no untracked files after two appends"; else bad "untracked files left: $left"; fi
if [ ! -e "$R/$LEDGER_REL.bak" ]; then ok "backup removed after a successful write"; else bad "backup still on disk"; fi
if [ "$(event_count "$R/$LEDGER_REL")" = 2 ]; then ok "both events recorded"; else bad "expected 2 events, got $(event_count "$R/$LEDGER_REL")"; fi

echo "--- #1797 B: mkdir-fallback lock (no flock on PATH) leaves nothing behind ---"
R=$(new_repo)
BIN="$TMP/noflock-bin"
mkdir -p "$BIN"
ln -sf "$TMP/stub-bin/systemctl" "$BIN/systemctl"
# python3 is linked into $BIN, away from its own virtual environment (a venv finds its packages next to the
# path it was started from), so PyYAML would vanish from a venv or uv interpreter: point at it explicitly.
PYYAML_DIR=$(python3 -c 'import os, yaml; print(os.path.dirname(os.path.dirname(yaml.__file__)))')
for tool in bash python3 git mkdir rm rmdir mv cp cat date dirname mktemp tr awk sed grep printf sleep chmod basename head tail env uname id readlink; do
  p=$(command -v "$tool" 2>/dev/null) && ln -sf "$p" "$BIN/$tool"
done
PATH="$BIN" PYTHONPATH="$PYYAML_DIR" IWE_LEDGER_DIR="$R/machine/ledger" "$BIN/bash" "$SCRIPT" week 2099-W01 pilot_answer \
  '{"subtype":"preclose_retro"}' week-close >/dev/null 2>&1
PATH="$BIN" PYTHONPATH="$PYYAML_DIR" IWE_LEDGER_DIR="$R/machine/ledger" "$BIN/bash" "$SCRIPT" week 2099-W01 pilot_answer \
  '{"subtype":"preclose_retro"}' week-close >/dev/null 2>&1
if [ "$(event_count "$R/$LEDGER_REL")" = 2 ]; then ok "fallback path wrote both events"; else bad "fallback path wrote $(event_count "$R/$LEDGER_REL") events"; fi
git -C "$R" add "$LEDGER_REL" && git -C "$R" commit -q -m "ledger"
left=$(untracked "$R")
if [ -z "$left" ]; then ok "no untracked files on the fallback path"; else bad "untracked files left: $left"; fi

echo "--- #1797 C: a crashed run's .lockdir/.bak stay out of git status ---"
R=$(new_repo)
append "$R" first
git -C "$R" add "$LEDGER_REL" && git -C "$R" commit -q -m ledger
mkdir -p "$R/$LEDGER_REL.lockdir" && echo "pid=1" > "$R/$LEDGER_REL.lockdir/owner"
echo stale > "$R/$LEDGER_REL.bak"
left=$(untracked "$R")
if [ -z "$left" ]; then ok "leftovers of a crashed run are not reported as untracked"; else bad "untracked files left: $left"; fi

echo "--- #1797 D: concurrent appends still serialise ---"
R=$(new_repo)
append "$R" seed
pids=()
for i in 1 2 3 4 5 6 7 8; do
  append "$R" "w$i" &
  pids+=("$!")
done
for p in "${pids[@]}"; do wait "$p"; done
n=$(event_count "$R/$LEDGER_REL")
if [ "$n" = 9 ]; then ok "9 events after 1 + 8 parallel appends (no lost update)"; else bad "expected 9 events, got $n"; fi
git -C "$R" add "$LEDGER_REL" && git -C "$R" commit -q -m ledger
left=$(untracked "$R")
if [ -z "$left" ]; then ok "no untracked files after parallel appends"; else bad "untracked files left: $left"; fi

echo "--- #1797 E: ledger directory outside any git repo still works ---"
OUT="$TMP/plain/ledger"
IWE_LEDGER_DIR="$OUT" bash "$SCRIPT" week 2099-W01 pilot_answer '{"x":1}' >/dev/null 2>&1
if [ "$(event_count "$OUT/week/2099/week-2099-W01.yaml")" = 1 ]; then ok "append outside a repo"; else bad "append outside a repo failed"; fi

echo "--- #1797 F: seed .gitignore covers the leftovers for new installs ---"
R=$(new_repo)
cp "$ROOT/seed/strategy/.gitignore" "$R/.gitignore"
mkdir -p "$R/machine/ledger/week/2099/x.yaml.lockdir"
touch "$R/machine/ledger/week/2099/x.yaml.lock" "$R/machine/ledger/week/2099/x.yaml.bak" "$R/machine/ledger/week/2099/x.yaml.lockdir/owner"
for f in x.yaml.lock x.yaml.bak x.yaml.lockdir/owner; do
  if git -C "$R" check-ignore -q "machine/ledger/week/2099/$f"; then ok "seed .gitignore ignores $f"; else bad "seed .gitignore does not ignore $f"; fi
done
if git -C "$R" check-ignore -q "machine/ledger/week/2099/x.yaml"; then bad "seed .gitignore hides the ledger itself"; else ok "ledger itself stays tracked"; fi

echo
echo "issue #1797: $PASSES passed, $FAILS failed"
[ "$FAILS" -eq 0 ]
