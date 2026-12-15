#!/usr/bin/env bash
# WP-529 N9 (macOS tester of 0.43.2 rc.1, live run on a new installation):
#   1. Day-open step 7a3 took the newest "WeekPlan *" file, so a new installation
#      fed the seed "WeekPlan W1.md" to the week sync while the scaffold found no
#      plan for the week. Both now resolve the plan by resolve_week_plan_file.
#   2. The scaffold printed "queue clean" when inbox/extraction-reports did not
#      exist, while ke-queue-stats.sh reported a check error for the same folder.
#      The seed now ships the folder; without it the scaffold says it was not checked.
#   3. The notes table said "нет заметок" although it lists only notes awaiting a
#      decision; it now says so.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCAFFOLD="$ROOT/scripts/day-open-scaffold.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail=0
pass() { echo "  PASS: $*"; }
fail_test() { echo "  FAIL: $*" >&2; fail=1; }

# shellcheck source=../lib/week-label.sh
. "$ROOT/scripts/lib/week-label.sh"

DAY="2026-12-15"   # ISO week 51, first day 2026-12-14
GOV="$TMP/gov"

plans() {
    rm -rf "$GOV"
    mkdir -p "$GOV/current"
    local name
    for name in "$@"; do
        printf '# План недели\n' > "$GOV/current/$name"
    done
}

# expect_plan <case> <expected file name or empty> <plan file names...>
expect_plan() {
    local label="$1" want="$2" got
    shift 2
    plans "$@"
    got=$(resolve_week_plan_file "$DAY" "$GOV") || got=""
    got="${got##*/}"
    if [ "$got" = "$want" ]; then
        pass "$label"
    else
        fail_test "$label: expected '${want}', got '${got}'"
    fi
}

echo "1. week plan resolution"
expect_plan "seed W1 only: no plan for week 51" "" "WeekPlan W1.md"
expect_plan "dated plan of the week wins over a newer seed W1" "WeekPlan W51 2026-12-14.md" \
    "WeekPlan W51 2026-12-14.md" "WeekPlan W1.md"
expect_plan "own numbering: W11 starting 2026-12-14" "WeekPlan W11 2026-12-14.md" \
    "WeekPlan W11 2026-12-14.md" "WeekPlan W51.md"
expect_plan "ISO-named plan from the strategy session" "WeekPlan W51.md" "WeekPlan W51.md"
expect_plan "W5 is not W51" "" "WeekPlan W5.md"
expect_plan "probe copy is skipped" "" "WeekPlan W51 2026-12-14 (probe).md"
expect_plan "night-cycle name of the week" "WeekPlan 2026-W51 2026-12-14 (night-cycle).md" \
    "WeekPlan 2026-W51 2026-12-14 (night-cycle).md"
expect_plan "previous week's plan is not this week's" "" "WeekPlan W50 2026-12-07.md"

if grep -qF 'resolve_week_plan_file YYYY-MM-DD "$GOV"' "$ROOT/.claude/skills/day-open/SKILL.md" \
    && ! grep -qF 'ls -t "$GOV"/current/WeekPlan' "$ROOT/.claude/skills/day-open/SKILL.md"; then
    pass "step 7a3 uses resolve_week_plan_file, not the newest file"
else
    fail_test "step 7a3 of day-open/SKILL.md does not use resolve_week_plan_file"
fi

echo "2-3. scaffold on a new installation"
mkdir -p "$TMP/home" "$TMP/bin"
printf '#!/bin/sh\nexit 1\n' > "$TMP/bin/gh"   # no network
chmod +x "$TMP/bin/gh"

new_install() {
    rm -rf "$TMP/iwe"
    mkdir -p "$TMP/iwe"
    cp -R "$ROOT/seed/strategy" "$TMP/iwe/DS-strategy" || { echo "cannot copy seed" >&2; exit 1; }
}

run_scaffold() {
    (cd "$TMP" && env PATH="$TMP/bin:$PATH" HOME="$TMP/home" IWE_ROOT="$TMP/iwe" \
        IWE_WORKSPACE="$TMP/iwe" IWE_TEMPLATE="$ROOT" IWE_SCRIPTS="$ROOT/scripts" \
        IWE_GOVERNANCE_REPO=DS-strategy bash "$SCAFFOLD" "$DAY" 2>/dev/null)
}

[ -d "$ROOT/seed/strategy/inbox/extraction-reports" ] \
    && pass "seed ships inbox/extraction-reports" \
    || fail_test "seed has no inbox/extraction-reports"

new_install
out=$(run_scaffold)
grep -qF 'Очередь чиста' <<<"$out" && pass "seeded folder: queue clean" \
    || fail_test "seeded folder: expected 'Очередь чиста'"
grep -qF '| нет заметок, ждущих решения |' <<<"$out" && pass "empty notes table says 'awaiting a decision'" \
    || fail_test "notes table: expected '| нет заметок, ждущих решения |'"

rm -rf "$TMP/iwe/DS-strategy/inbox/extraction-reports"
out=$(run_scaffold)
grep -qF 'Очередь чиста' <<<"$out" \
    && fail_test "missing folder: scaffold still says 'Очередь чиста'" \
    || pass "missing folder: no 'queue clean'"
grep -qF 'очередь не проверена' <<<"$out" && pass "missing folder: says the queue was not checked" \
    || fail_test "missing folder: expected 'очередь не проверена'"

for copy in scripts seed/strategy/scripts; do
    cmp -s "$ROOT/scripts/day-open-scaffold.sh" "$ROOT/$copy/day-open-scaffold.sh" \
        && pass "$copy/day-open-scaffold.sh matches scripts/" \
        || fail_test "$copy/day-open-scaffold.sh differs from scripts/"
done

if [ "$fail" -ne 0 ]; then
    echo "test_wp529_n9_new_install_dayplan: FAIL" >&2
    exit 1
fi
echo "test_wp529_n9_new_install_dayplan: PASS"
