#!/bin/bash
# test_issue_1773_sessions_root.sh — issue #1773: after the move to MC-sessions some parts of
# the template still used only <governance-repo>/sessions. Checks the two scripts that read the
# sessions root at run time; both must take MC-sessions when it exists and fall back to the
# governance repo's sessions/ otherwise (the rule of iwe_sessions_dir in scripts/lib/common.sh):
#   1. scripts/peer-session-finalize.sh --validate names the session folder it looked in;
#   2. _check_orz_filled() of .claude/hooks/rule-engine.sh finds today's ORZ file.
# The Day Close digest (scripts/day-close-prepare.sh) is covered by test_day_close_prepare.py.

set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/iwe-1773-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

FAIL=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*" >&2; FAIL=$((FAIL + 1)); }

# make_iwe DIR WITH_MC — a workspace with a governance repo, and MC-sessions when WITH_MC=1.
make_iwe() {
    mkdir -p "$1/DS-strategy/sessions"
    [ "$2" = 1 ] && mkdir -p "$1/MC-sessions"
    return 0
}

# --- 1. peer-session-finalize.sh: the folder it looks in -------------------------------------
SESSION_ID="2026-12-05-01-test-session"
finalize_path() {  # $1 = IWE dir; prints the path from «Сессия не найдена: <path>»
    env -i HOME="$TMP/home" PATH="/usr/bin:/bin" IWE_DIR="$1" IWE_GOVERNANCE_REPO=DS-strategy \
        bash "$ROOT/scripts/peer-session-finalize.sh" --validate "$SESSION_ID" 2>&1 \
        | sed -n 's/.*Сессия не найдена: //p'
}
mkdir -p "$TMP/home"
make_iwe "$TMP/with-mc" 1
make_iwe "$TMP/no-mc" 0
got=$(finalize_path "$TMP/with-mc")
if [ "$got" = "$TMP/with-mc/MC-sessions/2026-12/05/$SESSION_ID" ]; then
    pass "finalize looks in MC-sessions when it exists"
else
    fail "finalize with MC-sessions looked in: ${got:-<nothing printed>}"
fi
got=$(finalize_path "$TMP/no-mc")
if [ "$got" = "$TMP/no-mc/DS-strategy/sessions/2026-12/05/$SESSION_ID" ]; then
    pass "finalize falls back to the governance repo's sessions/"
else
    fail "finalize without MC-sessions looked in: ${got:-<nothing printed>}"
fi

out=$(env -i HOME="$TMP/home" PATH="/usr/bin:/bin" IWE_DIR="$TMP/no-mc" IWE_GOVERNANCE_REPO=DS-strategy \
    IWE_SESSIONS_ROOT="$TMP/no-such-folder" bash "$ROOT/scripts/peer-session-finalize.sh" --validate "$SESSION_ID" 2>&1); rc=$?
if [ "$rc" -ne 0 ] && grep -qF "папки журналов из IWE_SESSIONS_ROOT нет" <<<"$out" && ! grep -qF "DS-strategy/sessions" <<<"$out"; then
    pass "finalize stops when the folder named by IWE_SESSIONS_ROOT is missing (0.43.1 red team)"
else
    fail "finalize with a missing IWE_SESSIONS_ROOT: rc=$rc, $out"
fi

# --- 2. rule-engine.sh _check_orz_filled -----------------------------------------------------
FN=$(awk '/^_check_orz_filled\(\) \{/{copy=1} copy{print} copy && /^}/{exit}' "$ROOT/.claude/hooks/rule-engine.sh")
[ -n "$FN" ] || { fail "_check_orz_filled() not found in rule-engine.sh"; exit 1; }
eval "$FN"
today=$(date +%Y-%m-%d)
month=$(date +%Y-%m)
orz() {  # $1 = root of the ORZ month folder; writes a filled ORZ file there
    mkdir -p "$1/$month"
    printf '# Сессия\n\n## Главный инсайт\n\nтекст инсайта\n' > "$1/$month/$today-test.md"
}
orz "$TMP/with-mc/MC-sessions"
out=$(RULE_REPO_DIR="$TMP/with-mc/DS-strategy" IWE_SESSIONS_ROOT="" _check_orz_filled)
case "$out" in
    *'"result":"ok"'*MC-sessions*) pass "orz_filled finds today's file in MC-sessions" ;;
    *) fail "orz_filled with MC-sessions: $out" ;;
esac
orz "$TMP/no-mc/DS-strategy/sessions"
out=$(RULE_REPO_DIR="$TMP/no-mc/DS-strategy" IWE_SESSIONS_ROOT="" _check_orz_filled)
case "$out" in
    *'"result":"ok"'*DS-strategy/sessions*) pass "orz_filled falls back to the governance repo's sessions/" ;;
    *) fail "orz_filled without MC-sessions: $out" ;;
esac

if [ "$FAIL" -eq 0 ]; then echo "ALL PASS"; else echo "$FAIL FAIL"; fi
exit "$FAIL"
