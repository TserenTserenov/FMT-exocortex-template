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

# Portable watchdog (no external `timeout`: absent on stock macOS).
# run_limited <seconds> <cmd...>: prints the exit code, 124 if it had to be killed.
run_limited() {
    local limit="$1" i=0 pid rc
    shift
    "$@" >/dev/null 2>&1 &
    pid=$!
    while kill -0 "$pid" 2>/dev/null; do
        if [ "$i" -ge $((limit * 10)) ]; then
            kill -9 "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
            echo 124; return 0
        fi
        sleep 0.1; i=$((i + 1))
    done
    wait "$pid"; rc=$?
    echo "$rc"
}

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

# --- a flag without a value exits 2 and does not hang.
rc=$(run_limited 10 bash "$SCRIPT" --date)
[ "$rc" = 2 ] && pass "--date without a value exits 2 (no hang)" || fail_test "--date alone rc=$rc (124 = hang)"
rc=$(run_limited 10 bash "$SCRIPT" --governance-dir)
[ "$rc" = 2 ] && pass "--governance-dir without a value exits 2" || fail_test "--governance-dir alone rc=$rc"

# --- a same-numbered report of another year is not this week's report.
GOV=$(new_gov)
: > "$GOV/current/WeekReport W50 2025-12-08.md"
out=$(bash "$SCRIPT" --date 2026-12-09 --governance-dir "$GOV" 2>&1)
if [ -f "$GOV/current/WeekReport W50 2026-12-07.md" ] && printf '%s' "$out" | grep -q '^WEEKREPORT: created'; then
    pass "report W50 of 2025 does not hide the 2026 week"
else
    fail_test "stale-year report taken as current: '$out' files=$(ls "$GOV/current")"
fi

# --- no flag: the week of today (expected label computed by the shared helper).
GOV=$(new_gov)
read -r NUM START _SRC <<< "$(. "$ROOT/scripts/lib/week-label.sh"; resolve_week_label "$(date +%Y-%m-%d)" "$GOV")"
bash "$SCRIPT" --governance-dir "$GOV" >/dev/null 2>&1
if [ -f "$GOV/current/WeekReport W${NUM#0} $START.md" ]; then
    pass "default (no --date) is the week of today"
else
    fail_test "default week wrong, expected W${NUM#0} $START: $(ls "$GOV/current")"
fi

exit $fail
