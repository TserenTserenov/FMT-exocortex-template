#!/usr/bin/env bash
# Regression for issue #1937: on Windows the memory backup was not published for
# three days. Carding a WP closed (git mv inbox/WP-N archive/...) leaves empty
# folders in the publisher's isolated worktree; Git for Windows' `git clean`
# failed on them, and the status file said only "could not prepare the copy".
#
# Git for Windows is emulated by a `git` wrapper on PATH: its `clean` fails while
# any empty directory is left in the worktree (the reported behaviour), or always
# when told to, so the failure path and its message can be checked too. The
# "network" is a local bare origin, as in test_issue_1279_exo_publish.sh.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PUBLISHER="${PUBLISHER_UNDER_TEST:-$ROOT/scripts/exocortex-publish.sh}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/iwe-1937-exo-empty.XXXXXX")"

PYTHONUSERBASE="${PYTHONUSERBASE:-$(python3 -m site --user-base 2>/dev/null || true)}"
export PYTHONUSERBASE
unset IWE_SESSIONS_ROOT IWE_FROZEN_CANONICAL_PATH IWE_CANONICAL_OWNER IWE_RUNTIME_DIR \
      IWE_EXOCORTEX_DS_PUBLISH IWE_EXOCORTEX_PUBLISH_BRANCH IWE_EXOCORTEX_PUBLISH_STALE_HOURS \
      IWE_EXOCORTEX_TRIGGER_MIN_INTERVAL

FAIL=0
fail() { echo "  ❌ FAIL: $*" >&2; FAIL=$((FAIL + 1)); }
pass() { echo "  ✅ PASS: $*"; }
trap 'rm -rf -- "$TEST_ROOT"' EXIT

WS="$TEST_ROOT/ws"
ORIGIN="$TEST_ROOT/origin.git"
CANON="$WS/governance"
MEM="$TEST_ROOT/memory"
WT="$WS/.iwe-runtime/exocortex-publish/worktree"
STATUS="$WS/.iwe-runtime/state/exocortex-publish.status"
mkdir -p "$WS/home" "$WS/extensions" "$MEM"

g() { git -c init.defaultBranch=main -c user.name=t -c user.email=t@example.invalid "$@"; }

g init -q --bare "$ORIGIN"
g -C "$ORIGIN" symbolic-ref HEAD refs/heads/main
SEED="$TEST_ROOT/seed"
g clone -q "$ORIGIN" "$SEED" 2>/dev/null
mkdir -p "$SEED/scripts" "$SEED/inbox/WP-029"
cp "$ROOT/seed/strategy/scripts/ds-publish.sh" "$SEED/scripts/ds-publish.sh"
echo "# governance" > "$SEED/README.md"
echo "card" > "$SEED/inbox/WP-029/WP-029.md"
g -C "$SEED" add README.md scripts/ds-publish.sh inbox/WP-029/WP-029.md
g -C "$SEED" commit -q -m init
g -C "$SEED" push -q origin HEAD:main
g clone -q "$ORIGIN" "$CANON" 2>/dev/null
git -C "$CANON" config user.name tester
git -C "$CANON" config user.email tester@example.invalid
echo "memory one" > "$MEM/MEMORY.md"

# Git for Windows stand-in: `clean` refuses while an empty directory is left
# (or always with FAKE_CLEAN_FAIL=always); every other command is real git.
REAL_GIT=$(command -v git)
FAKE_BIN="$TEST_ROOT/fakebin"
mkdir -p "$FAKE_BIN"
cat > "$FAKE_BIN/git" <<EOF
#!/usr/bin/env bash
dir=.; args=("\$@")
[ "\${1:-}" = -C ] && { dir="\$2"; args=("\${@:3}"); }
if [ "\${args[0]:-}" = clean ]; then
  if [ "\${FAKE_CLEAN_FAIL:-}" = always ]; then
    echo "warning: failed to remove inbox/: Directory not empty" >&2
    echo "fatal: simulated clean failure" >&2; exit 1
  fi
  if [ -n "\$(find "\$dir" -mindepth 1 -type d -empty ! -path '*/.git/*' -print -quit)" ]; then
    echo "warning: failed to remove inbox/WP-029/: Invalid argument" >&2; exit 1
  fi
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$FAKE_BIN/git"

run_env() {
    env PATH="$FAKE_BIN:$PATH" HOME="$WS/home" WORKSPACE_DIR="$WS" IWE_ROOT="$WS" IWE_WORKSPACE="$WS" \
        IWE_TEMPLATE="$ROOT" IWE_SCRIPTS="$ROOT/scripts" \
        GOVERNANCE_REPO=governance IWE_GOVERNANCE_REPO=governance \
        IWE_MEMORY_SRC="$MEM" IWE_DAY_CLOSE_LOG="$WS/logs/day-close.log" "$@"
}
origin_file() { git -C "$ORIGIN" show "main:$1" 2>/dev/null; }
status_of() { sed -n "s/^$1=//p" "$STATUS" 2>/dev/null | tail -n 1; }

# --- T1: first publish creates the worktree with inbox/WP-029 checked out ---
OUT=$(run_env bash "$PUBLISHER" run 2>&1); RC=$?
if [ "$RC" -eq 0 ] && [ "$(origin_file exocortex/MEMORY.md)" = "memory one" ] && [ -f "$WT/inbox/WP-029/WP-029.md" ]; then
    pass "T1: first publish works and leaves the worktree on the card folder"
else
    fail "T1: rc=$RC status=[$(cat "$STATUS" 2>/dev/null)] out=[$OUT]"
fi

# --- T2: the card is moved to the archive on origin (Day Close) ---
g -C "$SEED" pull -q --rebase origin main  # the publisher has pushed the backup meanwhile
mkdir -p "$SEED/archive"
g -C "$SEED" mv inbox/WP-029 archive/WP-029
g -C "$SEED" commit -q -m "archive WP-029"
g -C "$SEED" push -q origin HEAD:main
echo "memory two" > "$MEM/MEMORY.md"
OUT=$(run_env bash "$PUBLISHER" run 2>&1); RC=$?
if [ "$RC" -eq 0 ] && [ "$(status_of result)" = ok ] && [ "$(origin_file exocortex/MEMORY.md)" = "memory two" ]; then
    pass "T2a: after the card folder moved away, the backup is still published"
else
    fail "T2a: rc=$RC status=[$(cat "$STATUS" 2>/dev/null)] out=[$OUT]"
fi
if [ ! -e "$WT/inbox/WP-029" ] && [ ! -e "$WT/inbox" ]; then
    pass "T2b: no card folder is left in the worktree after the move (on Linux git removes it itself; T3 covers what Git for Windows leaves)"
else
    fail "T2b: left in worktree: $(find "$WT/inbox" 2>/dev/null | head -n 3 | tr '\n' ' ')"
fi

# --- T3: nested empty folders and a tracked file nearby survive correctly ---
mkdir -p "$WT/inbox/WP-030/sub" "$WT/inbox/WP-033"
echo "memory three" > "$MEM/MEMORY.md"
OUT=$(run_env bash "$PUBLISHER" run 2>&1); RC=$?
if [ "$RC" -eq 0 ] && [ ! -e "$WT/inbox" ] && [ -f "$WT/README.md" ] && [ -f "$WT/archive/WP-029/WP-029.md" ] \
   && [ "$(origin_file exocortex/MEMORY.md)" = "memory three" ]; then
    pass "T3: nested empty folders are removed, tracked files stay, publish goes through"
else
    fail "T3: rc=$RC inbox=[$(find "$WT/inbox" 2>/dev/null | tr '\n' ' ')] status=[$(cat "$STATUS" 2>/dev/null)]"
fi

# --- T4: when clean still fails, the status and the stale warning name git's error ---
sleep 1  # the stale check compares whole seconds: the new snapshot must be later than the last success
echo "memory four" > "$MEM/MEMORY.md"
OUT=$(run_env FAKE_CLEAN_FAIL=always bash "$PUBLISHER" run 2>&1); RC=$?
REASON=$(status_of reason)
if [ "$RC" -ne 0 ] && [ "$(status_of result)" = fail ] && printf '%s' "$REASON" | grep -q 'git clean: fatal: simulated clean failure'; then
    pass "T4a: status reason names the failed step and git's message"
else
    fail "T4a: rc=$RC reason=[$REASON]"
fi
ST_OUT=$(run_env IWE_EXOCORTEX_PUBLISH_STALE_HOURS=0 bash "$PUBLISHER" status 2>&1); ST_RC=$?
if [ "$ST_RC" -eq 3 ] && printf '%s' "$ST_OUT" | grep -q 'причина последней попытки:.*simulated clean failure'; then
    pass "T4b: the stale-backup warning shows why the last attempt failed"
else
    fail "T4b: st_rc=$ST_RC out=[$ST_OUT]"
fi

# --- T5: after a successful run, a stale warning carries no old failure reason ---
# A newer snapshot that is not published yet makes the warning fire while the
# status file holds result=ok and the old reason text is gone.
OUT=$(run_env bash "$PUBLISHER" run 2>&1); RC=$?
sleep 1
echo "memory five" > "$MEM/MEMORY.md"
run_env bash "$PUBLISHER" snapshot >/dev/null 2>&1
ST_OUT=$(run_env IWE_EXOCORTEX_PUBLISH_STALE_HOURS=0 bash "$PUBLISHER" status 2>&1)
if [ "$RC" -eq 0 ] && [ "$(origin_file exocortex/MEMORY.md)" = "memory four" ] \
   && printf '%s' "$ST_OUT" | grep -q 'не опубликован дольше' && ! printf '%s' "$ST_OUT" | grep -q 'причина последней попытки'; then
    pass "T5: after a successful retry the warning carries no stale failure reason"
else
    fail "T5: rc=$RC out=[$ST_OUT]"
fi

echo
if [ "$FAIL" -eq 0 ]; then
    echo "issue #1937: all checks passed"
else
    echo "issue #1937: $FAIL check(s) failed" >&2
    exit 1
fi
