#!/usr/bin/env bash
# Issue #1820 (remainder): day-open-pipeline.sh's Sunday-after-23:00 "week
# closed?" guard looked for `WeekReport W<ISO> <monday>.md` only. With its own
# week numbering (`WeekPlan W11 2026-12-07.md` while ISO says W50) the closed
# week was never found and Day Open stayed deferred (exit 7) all night.
# The guard now uses the DayPlan's rule (scripts/lib/week-label.sh): the
# WeekPlan whose 7-day window covers the day, else ISO.
#   1. WeekPlan W11 + WeekReport W11 -> week counted closed.
#   2. WeekPlan W11 but no WeekReport -> still deferred (exit 7).
#   3. No WeekPlan, ISO-named WeekReport W50 -> counted closed (ISO keeps working).
# ROOT may be overridden to run the same checks against another tree.
set -uo pipefail

ROOT="${TEST_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
PIPELINE="$ROOT/scripts/day-open-pipeline.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail=0
pass() { echo "  PASS: $*"; }
fail_test() { echo "  FAIL: $*" >&2; fail=1; }

g() { git -c user.email=t@t -c user.name=t -c init.defaultBranch=main "$@"; }

SUNDAY="2026-12-13"   # ISO W50; the local plan numbers this week W11

helpers="$TMP/helpers.sh"
{
    echo 'set -uo pipefail'
    awk '/^day_open_[a-z_]*\(\) \{$/ {on=1} on {print} on && /^\}$/ {on=0}' "$PIPELINE"
    awk '/^portable_date_field\(\) \{$/ {on=1} on {print} on && /^\}$/ {on=0}' "$PIPELINE"
    echo 'tg_notify() { :; }'
    echo '[ -f "$SCRIPT_HOME/lib/week-label.sh" ] && . "$SCRIPT_HOME/lib/week-label.sh"'
    grep '^GOV_BRANCH=' "$PIPELINE" || true
} > "$helpers"
# From "TARGET_DOW=" to the "fi" that closes the guard (after its "proceeding" line).
week_guard="$(awk '/^TARGET_DOW=\$\(portable_date_field/ {on=1} on {print} on && /already closed/ {last=1} on && last && /^fi$/ {exit}' "$PIPELINE")"
[ -n "$week_guard" ] || { echo "week-closed guard block not found in the pipeline" >&2; exit 2; }

# new_repo <file>...: governance repo with origin, the given files under current/.
new_repo() {
    rm -rf "$TMP/origin.git" "$TMP/gov"
    g init -q --bare "$TMP/origin.git"
    g -C "$TMP/origin.git" symbolic-ref HEAD refs/heads/main
    g clone -q "$TMP/origin.git" "$TMP/gov" 2>/dev/null
    g -C "$TMP/gov" checkout -q -b main 2>/dev/null
    mkdir -p "$TMP/gov/current"
    printf 'seed\n' > "$TMP/gov/README.md"
    local f
    for f in "$@"; do printf '# %s\n' "$f" > "$TMP/gov/current/$f"; done
    g -C "$TMP/gov" add -A
    g -C "$TMP/gov" commit -qm "week files"
    g -C "$TMP/gov" push -q -u origin main 2>/dev/null
    g -C "$TMP/gov" remote set-head origin main >/dev/null 2>&1
}

# run_guard: the production guard on Sunday at 23:xx; prints output, returns its exit.
run_guard() {
    (cd "$TMP" && env SCRIPT_HOME="$ROOT/scripts" DS_STRATEGY="$TMP/gov" IWE="$TMP" IWE_TZ="" \
        bash -c ". \"$helpers\"
date() { if [ \"\$*\" = \"+%H\" ]; then echo 23; else command date \"\$@\"; fi; }
FORCE=false; DATE=$SUNDAY
$week_guard" 2>&1)
}

# 1. Local numbering: WeekPlan W11 + WeekReport W11 -> closed.
new_repo "WeekPlan W11 2026-12-07.md" "WeekReport W11 2026-12-07.md"
out="$(run_guard)"; rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q "Week W11 2026-12-07 already closed"; then
    pass "WeekPlan W11 + WeekReport W11: week counted closed"
else
    fail_test "WeekPlan W11 + WeekReport W11: exit $rc, output: $out"
fi

# 2. Local numbering without the report -> deferred.
new_repo "WeekPlan W11 2026-12-07.md"
out="$(run_guard)"; rc=$?
if [ "$rc" -eq 7 ] && printf '%s' "$out" | grep -q "Week W11 2026-12-07 not closed yet"; then
    pass "WeekPlan W11 without WeekReport: deferred (exit 7)"
else
    fail_test "WeekPlan W11 without WeekReport: exit $rc, output: $out"
fi

# 3. No WeekPlan: the ISO label still finds the ISO-named report.
new_repo "WeekReport W50 2026-12-07.md"
out="$(run_guard)"; rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q "Week W50 2026-12-07 already closed"; then
    pass "no WeekPlan, WeekReport W50: ISO label keeps working"
else
    fail_test "no WeekPlan, WeekReport W50: exit $rc, output: $out"
fi

# 4. One rule, two callers: the scaffold and the pipeline both use lib/week-label.sh.
if grep -q 'lib/week-label.sh' "$ROOT/scripts/day-open-scaffold.sh" \
   && grep -q 'lib/week-label.sh' "$PIPELINE" \
   && ! grep -q '^resolve_week_label() {' "$ROOT/scripts/day-open-scaffold.sh"; then
    pass "scaffold and pipeline share lib/week-label.sh"
else
    fail_test "week label rule is not shared through lib/week-label.sh"
fi

[ "$fail" -eq 0 ] && echo "issue #1820 pipeline week-closed guard: all checks passed"
exit "$fail"
