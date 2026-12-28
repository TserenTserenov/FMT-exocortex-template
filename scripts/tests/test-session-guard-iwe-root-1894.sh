#!/usr/bin/env bash
# Regression for issue #1894: with IWE_ROOT unset the guard fell back to $HOME/IWE, so on a
# machine whose workspace lives elsewhere (and another install sits in $HOME/IWE) the
# housekeeping mark landed in the other tree. The guard and every reader of its marks now
# share one rule (scripts/lib/common.sh iwe_semaphore_root): IWE_ROOT, IWE_WORKSPACE, the
# layout of the install, $HOME/IWE only as the last resort. Temp-only, no network.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
TMP=$(mktemp -d)
LIVE=$(mktemp -d)
trap 'rm -rf "$TMP" "$LIVE"' EXIT

fail=0
pass() { echo "  ✅ PASS: $*"; }
fail_test() { echo "  ❌ FAIL: $*" >&2; fail=1; }

# Workspace in a non-default place: template clone plus installed hooks.
# A second install sits in $HOME/IWE.
WS="$TMP/work/IWE"
mkdir -p "$WS/FMT-exocortex-template" "$WS/.claude" "$TMP/IWE/.iwe-runtime/sessions"
cp -R "$ROOT/scripts" "$WS/FMT-exocortex-template/"
cp "$ROOT/update-manifest.json" "$WS/FMT-exocortex-template/"
cp -R "$ROOT/.claude/hooks" "$WS/.claude/"
WS=$(cd "$WS" && pwd -P)
HID="test-1894-$$"

clean_env=(env -u IWE_ROOT -u IWE_WORKSPACE -u IWE_SCRIPTS -u IWE_FROZEN_CANONICAL_PATH -u IWE_DIR
           HOME="$TMP" IWE_AGENT=claude-code CLAUDE_CODE_SESSION_ID="$HID")
guard() { # $1 = extra env assignment or "-"; remaining: guard arguments
    local extra=$1; shift
    local envs=("${clean_env[@]}")
    [ "$extra" = - ] || envs+=("$extra")
    (cd "$WS" && "${envs[@]}" bash FMT-exocortex-template/scripts/session-guard.sh "$@" >/dev/null 2>&1)
}
mark() { echo "$1/.iwe-runtime/sessions/claude-code-housekeeping-day-close.open"; }
gate() { # commit gate installed in the workspace, IWE_ROOT unset; prints its exit code
    printf '{"tool_name":"Bash","tool_input":{"command":"git commit -m x"},"session_id":"%s"}' "$HID" \
        | (cd "$WS" && "${clean_env[@]}" bash "$WS/.claude/hooks/session-open-gate.sh" >/dev/null 2>&1)
    echo $?
}

# 1. No variables: the mark lands in the clone's workspace, not in $HOME/IWE.
guard - open --housekeeping day-close --agent claude-code
if [ -f "$(mark "$WS")" ]; then pass "unset IWE_ROOT: mark in the clone's workspace"; else fail_test "unset IWE_ROOT: no mark in $WS"; fi
if [ -e "$(mark "$TMP/IWE")" ]; then fail_test "unset IWE_ROOT: mark leaked into \$HOME/IWE"; else pass "unset IWE_ROOT: \$HOME/IWE untouched"; fi

# 2. The commit gate of this workspace sees that mark (before the fix it looked in $HOME/IWE).
got=$(gate)
[ "$got" = 0 ] && pass "commit gate: finds the mark in the same workspace" || fail_test "commit gate: exit $got, expected 0"
guard - close --housekeeping day-close --agent claude-code
got=$(gate)
[ "$got" = 2 ] && pass "commit gate: blocks once the mark is closed" || fail_test "commit gate after close: exit $got, expected 2"

# 3. IWE_WORKSPACE wins over the clone layout.
OTHER="$TMP/other"
mkdir -p "$OTHER"
guard IWE_WORKSPACE="$OTHER" open --housekeeping day-close --agent claude-code
if [ -f "$(mark "$OTHER")" ]; then pass "IWE_WORKSPACE: mark in that workspace"; else fail_test "IWE_WORKSPACE: no mark in $OTHER"; fi
guard IWE_WORKSPACE="$OTHER" close --housekeeping day-close --agent claude-code

# 4. An explicit IWE_ROOT keeps winning, as before.
EXPL="$TMP/explicit"
mkdir -p "$EXPL"
guard IWE_ROOT="$EXPL" open --housekeeping day-close --agent claude-code
if [ -f "$(mark "$EXPL")" ]; then pass "IWE_ROOT: mark in that directory"; else fail_test "IWE_ROOT: no mark in $EXPL"; fi
guard IWE_ROOT="$EXPL" close --housekeeping day-close --agent claude-code

# 4b. A guard copied without its lib/ (tests and old installs do this) keeps an explicit
#     IWE_ROOT: a failed lookup of the shared rule must not replace it with $HOME/IWE.
SOLO="$TMP/solo"
mkdir -p "$SOLO/scripts" "$TMP/solo-root"
cp "$ROOT/scripts/session-guard.sh" "$SOLO/scripts/"
(cd "$TMP" && "${clean_env[@]}" IWE_ROOT="$TMP/solo-root" bash "$SOLO/scripts/session-guard.sh" \
    open --housekeeping day-close --agent claude-code >/dev/null 2>&1)
if [ -f "$(mark "$TMP/solo-root")" ]; then pass "guard without lib/: explicit IWE_ROOT kept"; else fail_test "guard without lib/: mark not in IWE_ROOT"; fi
[ -e "$(mark "$TMP/IWE")" ] && fail_test "guard without lib/: mark leaked into \$HOME/IWE" || pass "guard without lib/: \$HOME/IWE untouched"

# 4c. The issue's own path: skills call ${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh, so
#     with the variables unset the guard of the OTHER install runs. Working in this workspace,
#     the mark still lands here and this workspace's commit gate sees it.
mkdir -p "$TMP/IWE/scripts"
cp -R "$ROOT/scripts/." "$TMP/IWE/scripts/"
(cd "$WS" && "${clean_env[@]}" bash "$TMP/IWE/scripts/session-guard.sh" \
    open --housekeeping day-close --agent claude-code >/dev/null 2>&1)
if [ -f "$(mark "$WS")" ] && [ ! -e "$(mark "$TMP/IWE")" ]; then
    pass "guard of the other install, run from this workspace: mark here"
else
    fail_test "guard of the other install: mark not in this workspace"
fi
got=$(gate)
[ "$got" = 0 ] && pass "guard of the other install: this workspace's commit gate sees the mark" || fail_test "guard of the other install: gate exit $got"
(cd "$WS" && "${clean_env[@]}" bash "$TMP/IWE/scripts/session-guard.sh" \
    close --housekeeping day-close --agent claude-code >/dev/null 2>&1)

# 4d. A stale WORKSPACE_DIR in the workspace .exocortex.env does not split guard and gate.
STALE="$TMP/stale-target"
mkdir -p "$STALE"
printf 'WORKSPACE_DIR=%s\n' "$STALE" > "$WS/.exocortex.env"
guard - open --housekeeping day-close --agent claude-code
got=$(gate)
if [ -f "$(mark "$WS")" ] && [ "$got" = 0 ]; then
    pass "stale .exocortex.env: guard and gate agree on this workspace"
else
    fail_test "stale .exocortex.env: mark here=$([ -f "$(mark "$WS")" ] && echo yes || echo no), gate exit $got"
fi
guard - close --housekeeping day-close --agent claude-code
rm -f "$WS/.exocortex.env"

# 4e. The commit gate honours IWE_WORKSPACE like the guard does.
guard IWE_WORKSPACE="$OTHER" open --housekeeping day-close --agent claude-code
got=$(printf '{"tool_name":"Bash","tool_input":{"command":"git commit -m x"},"session_id":"%s"}' "$HID" \
    | (cd "$WS" && "${clean_env[@]}" IWE_WORKSPACE="$OTHER" bash "$WS/.claude/hooks/session-open-gate.sh" >/dev/null 2>&1); echo $?)
[ "$got" = 0 ] && pass "IWE_WORKSPACE: the commit gate looks in the same workspace" || fail_test "IWE_WORKSPACE: gate exit $got"
guard IWE_WORKSPACE="$OTHER" close --housekeeping day-close --agent claude-code

# 4f. A run with a substituted HOME (as tests do) never writes outside that HOME, even when
#     it starts inside a real workspace: here LIVE stands for an install outside the HOME.
mkdir -p "$LIVE/.iwe-runtime/sessions"
(cd "$LIVE" && "${clean_env[@]}" bash "$WS/FMT-exocortex-template/scripts/session-guard.sh" \
    open --housekeeping day-close --agent claude-code >/dev/null 2>&1)
if [ ! -e "$(mark "$LIVE")" ] && [ -f "$(mark "$WS")" ]; then
    pass "substituted HOME: nothing written into a workspace outside it"
else
    fail_test "substituted HOME: mark in LIVE=$([ -e "$(mark "$LIVE")" ] && echo yes || echo no)"
fi
(cd "$LIVE" && "${clean_env[@]}" bash "$WS/FMT-exocortex-template/scripts/session-guard.sh" \
    close --housekeeping day-close --agent claude-code >/dev/null 2>&1)

# 5. The shared rule from the template clone, called outside any workspace, falls back to
#    the layout of the library: the workspace of the clone.
got=$(cd "$TMP" && "${clean_env[@]}" bash -c '. "$1" && iwe_semaphore_root' _ "$WS/FMT-exocortex-template/scripts/lib/common.sh")
[ "$got" = "$WS" ] && pass "iwe_semaphore_root: clone layout gives the workspace" || fail_test "iwe_semaphore_root: got '$got'"

uses_rule() { awk '!/^[[:space:]]*#/ && /iwe_semaphore_root/ { found = 1 } END { exit !found }' "$1"; }
# 5b. A library whose location names no install, called from a folder in HOME without
#     markers: the last resort $HOME/IWE, not the working directory.
mkdir -p "$TMP/tools/a/b/lib" "$TMP/proj/sub"
cp "$ROOT/scripts/lib/common.sh" "$TMP/tools/a/b/lib/"
got=$(cd "$TMP/proj/sub" && "${clean_env[@]}" bash -c '. "$1" && iwe_semaphore_root' _ "$TMP/tools/a/b/lib/common.sh")
[ "$got" = "$TMP/IWE" ] && pass "unknown library layout: \$HOME/IWE, not the working directory" || fail_test "unknown library layout: got '$got'"

# 6. Every script that reads the marks uses the shared rule, none keeps the bare $HOME/IWE default.
for f in session-guard.sh kimi-peer-adapter.sh kimi-standalone-preflight.sh kimi-auto-heartbeat.sh \
         agent-heartbeat.sh kimi-session-watchdog.sh wp-inbox-close-gate.sh; do
    if uses_rule "$ROOT/scripts/$f" \
       && ! grep -qE '^[A-Z_]+="\$\{IWE_(ROOT|DIR):-\$HOME/IWE\}"' "$ROOT/scripts/$f"; then
        pass "reader $f: shared rule"
    else
        fail_test "reader $f: still resolves the workspace on its own"
    fi
done
for f in session-open-gate.sh post-tool-use-scope-track.sh; do
    uses_rule "$ROOT/.claude/hooks/$f" && ! grep -qE '^IWE_ROOT="\$\{IWE_ROOT:-\$HOME/IWE\}"' "$ROOT/.claude/hooks/$f" \
        && pass "hook $f: shared rule" || fail_test "hook $f: still resolves the workspace on its own"
done

exit "$fail"
