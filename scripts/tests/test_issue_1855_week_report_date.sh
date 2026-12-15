#!/usr/bin/env bash
# Regression coverage for issue #1855, point 1: week-report-ensure.sh accepts
# --date YYYY-MM-DD (the ISO week containing that day) and creates the WeekReport
# even when the week has no WeekPlan, instead of exiting 2 / skipping.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
SCRIPT="$ROOT/scripts/week-report-ensure.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

fail=0
pass() { echo "  ✅ PASS: $*"; }
fail_test() { echo "  ❌ FAIL: $*" >&2; fail=1; }

new_gov() { rm -rf "$TMP/gov"; mkdir -p "$TMP/gov/current"; echo "$TMP/gov"; }

# --- Monday and Sunday of one ISO week give the same report (no WeekPlan at all).
GOV=$(new_gov)
out_mon=$(bash "$SCRIPT" --date 2026-12-07 --governance-dir "$GOV" 2>&1); rc_mon=$?
TARGET="$GOV/current/WeekReport W50 2026-12-07.md"
if [ "$rc_mon" = 0 ] && [ -f "$TARGET" ] && printf '%s' "$out_mon" | grep -q '^WEEKREPORT: created'; then
    pass "no WeekPlan, Monday: report created (rc=0)"
else
    fail_test "no WeekPlan, Monday: rc=$rc_mon out='$out_mon' files=$(ls "$GOV/current")"
fi
out_sun=$(bash "$SCRIPT" --date 2026-12-13 --governance-dir "$GOV" 2>&1); rc_sun=$?
n=$(find "$GOV/current" -name 'WeekReport*' | wc -l | tr -d ' ')
if [ "$rc_sun" = 0 ] && [ "$n" = 1 ] && printf '%s' "$out_sun" | grep -q "^WEEKREPORT: exists .*$TARGET\$"; then
    pass "Sunday of the same week reuses the Monday report"
else
    fail_test "Sunday: rc=$rc_sun out='$out_sun' count=$n"
fi
GOV=$(new_gov)
bash "$SCRIPT" --date 2026-12-13 --governance-dir "$GOV" >/dev/null 2>&1
if [ -f "$GOV/current/WeekReport W50 2026-12-07.md" ]; then
    pass "Sunday alone gives the same file name as Monday"
else
    fail_test "Sunday alone: $(ls "$GOV/current")"
fi

# --- the report states that the plan is absent.
if grep -q 'не найден' "$GOV/current/WeekReport W50 2026-12-07.md" \
   && grep -q '^## Итоги W50$' "$GOV/current/WeekReport W50 2026-12-07.md"; then
    pass "report notes the absent WeekPlan and keeps the «Итоги» section"
else
    fail_test "content: $(cat "$GOV/current/WeekReport W50 2026-12-07.md")"
fi

# --- the date selects the week, not the newest WeekPlan.
GOV=$(new_gov)
: > "$GOV/current/WeekPlan W11 2026-12-07.md"
: > "$GOV/current/WeekPlan W9 2026-11-23.md"
bash "$SCRIPT" --date 2026-11-25 --governance-dir "$GOV" >/dev/null 2>&1
if [ -f "$GOV/current/WeekReport W9 2026-11-23.md" ] && [ ! -f "$GOV/current/WeekReport W11 2026-12-07.md" ]; then
    pass "older --date picks its own week's WeekPlan, not the newest"
else
    fail_test "wrong week: $(ls "$GOV/current")"
fi

# --- an existing report is left untouched.
T="$GOV/current/WeekReport W9 2026-11-23.md"
echo "накопленная сводка дня" >> "$T"
before=$(cat "$T")
out=$(bash "$SCRIPT" --date 2026-11-29 --governance-dir "$GOV" 2>&1)
if [ "$before" = "$(cat "$T")" ] && printf '%s' "$out" | grep -q '^WEEKREPORT: exists'; then
    pass "existing report is not touched"
else
    fail_test "changed or wrong state: '$out'"
fi

# --- bad usage still exits 2.
bash "$SCRIPT" --date nonsense --governance-dir "$GOV" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && pass "invalid --date exits 2" || fail_test "invalid --date rc=$rc"
bash "$SCRIPT" --bogus >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && pass "unknown argument exits 2" || fail_test "unknown argument rc=$rc"

exit $fail
