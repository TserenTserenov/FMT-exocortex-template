#!/usr/bin/env bash
# Regression for issue #1925: the daily cloud Health Check counted every line of the
# append-only inbox/open-sessions.log as an "unclosed session" and warned every day.
# The real block of .github/workflows/cloud-scheduler.yml is cut out and run here against
# a synthetic journal: it must count only the last complete day (in the workflow zone), print the
# date and the zone, and never raise a warning.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
WF="$ROOT/.github/workflows/cloud-scheduler.yml"
# The workflow runs on ubuntu; `date -d yesterday` is GNU date.
date -d yesterday >/dev/null 2>&1 || { echo "  SKIP: needs GNU date"; exit 0; }
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
fail=0
pass() { echo "  ✅ PASS: $*"; }
fail_test() { echo "  ❌ FAIL: $*" >&2; fail=1; }

BLOCK="$TMP/block.sh"
sed -n '/# ── 4\. Сессии/,/# ── 5\./p' "$WF" | sed '$d' | sed 's/^          //' > "$BLOCK"
grep -q 'open-sessions.log' "$BLOCK" || { fail_test "block 4 not found in cloud-scheduler.yml"; exit 1; }

mkdir -p "$TMP/repo/inbox"
DAY_UTC=$(TZ=UTC date -d yesterday +%Y-%m-%d)
{
    echo "2026-10-18 17:30 | WP-521 | claude-code | old open"
    echo "2026-10-19 10:14 | WP-602 | claude-code | old open"
    echo "$DAY_UTC 08:00 | WP-529 | claude-code | yesterday 1"
    echo "$DAY_UTC 09:30 | WP-484 | codex | yesterday 2"
    echo "$(TZ=UTC date +%Y-%m-%d) 00:30 | WP-1 | codex | today, not counted"
} > "$TMP/repo/inbox/open-sessions.log"

# The block writes to /tmp/health.txt; point it at this test's own file.
sed -i.bak "s|/tmp/health.txt|$TMP/health.txt|g" "$BLOCK"
printf '\necho "WARNINGS=$WARNINGS"\n' >> "$BLOCK"

run_block() { # extra env assignments as arguments
    : > "$TMP/health.txt"
    out=$(cd "$TMP/repo" && env -u TZ WARNINGS=0 "$@" bash -e "$BLOCK" 2>&1)
    line=$(cat "$TMP/health.txt")
}

run_block
case "$line" in
    *"за ${DAY_UTC} (UTC): 2 "*) pass "counts only yesterday's 2 records, shows date and zone" ;;
    *) fail_test "expected yesterday's count 2 with date and zone, got: $line" ;;
esac
case "$line" in *"⚠️"*) fail_test "warning sign still printed: $line" ;; *) pass "no warning sign" ;; esac
case "$out" in *"WARNINGS=0"*) pass "WARNINGS not incremented" ;; *) fail_test "WARNINGS changed: $out" ;; esac

# Zone: the workflow TZ (Europe/Moscow in env) picks the day the filter uses and is named in the line.
run_block TZ=Pacific/Kiritimati
KIRI=$(TZ=Pacific/Kiritimati date -d yesterday +%Y-%m-%d)
case "$line" in
    *"за ${KIRI} (Pacific/Kiritimati)"*) pass "TZ names the zone and the day it filtered by" ;;
    *) fail_test "TZ not honoured: $line" ;;
esac

exit "$fail"
