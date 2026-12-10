#!/usr/bin/env bash
# Issue #1820: day-open-scaffold.sh took the week number only from the ISO
# calendar (`%V`). An installation with its own week numbering
# (`current/WeekPlan W11 2026-12-07.md` while ISO says W50) got `week: W50`,
# an empty week context and "Day Close not found" although the paired
# WeekReport held yesterday's summary.
#   1. Local numbering: the label comes from the WeekPlan whose week contains
#      the day; week context and yesterday's summary are found.
#   2. No WeekPlan for the week: ISO label plus an explicit "not found" line.
#   3. ISO-named plan keeps working.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$ROOT/scripts/day-open-scaffold.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail=0
pass() { echo "  PASS: $*"; }
fail_test() { echo "  FAIL: $*" >&2; fail=1; }

DAY="2026-12-10"
mkdir -p "$TMP/home" "$TMP/bin"
# No network: issue sweeps must degrade, not hang.
printf '#!/bin/sh\nexit 1\n' > "$TMP/bin/gh"
chmod +x "$TMP/bin/gh"

# Fresh governance repo from the seed for each case.
new_install() {
    rm -rf "$TMP/iwe"
    mkdir -p "$TMP/iwe"
    cp -R "$ROOT/seed/strategy" "$TMP/iwe/DS-strategy" || { echo "cannot copy seed" >&2; exit 1; }
    rm -f "$TMP/iwe/DS-strategy/current"/WeekPlan*.md
}

run_scaffold() {
    (cd "$TMP" && env PATH="$TMP/bin:$PATH" HOME="$TMP/home" IWE_ROOT="$TMP/iwe" \
        IWE_WORKSPACE="$TMP/iwe" IWE_TEMPLATE="$ROOT" IWE_SCRIPTS="$ROOT/scripts" \
        IWE_GOVERNANCE_REPO=DS-strategy bash "$SCRIPT" "$DAY" 2>/dev/null)
}

write_plan() {
    cat > "$TMP/iwe/DS-strategy/current/WeekPlan $1.md" <<'EOF'
# План недели

- R1: довести контракт недели до проверки
EOF
}

write_report() {
    cat > "$TMP/iwe/DS-strategy/current/WeekReport $1.md" <<'EOF'
# Отчёт недели

<details>
<summary><b>Итоги 09.12</b></summary>

**Завтра начать с:** проверить сборку недели

</details>
EOF
}

# --- 1. Local numbering: WeekPlan W11 for the week of 2026-12-07.
new_install
write_plan "W11 2026-12-07"
write_report "W11 2026-12-07"
out=$(run_scaffold)
grep -q '^week: W11$' <<<"$out" && pass "local plan: week: W11" \
    || fail_test "local plan: expected 'week: W11', got '$(grep '^week:' <<<"$out")'"
grep -qF 'Контекст недели (W11)' <<<"$out" && pass "local plan: week context is W11" \
    || fail_test "local plan: week context heading is not W11"
grep -qF 'R1: довести контракт недели до проверки' <<<"$out" && pass "local plan: priorities read from WeekPlan W11" \
    || fail_test "local plan: WeekPlan W11 priorities missing"
grep -qF 'проверить сборку недели' <<<"$out" && pass "local plan: yesterday's summary found in WeekReport W11" \
    || fail_test "local plan: yesterday's summary from WeekReport W11 missing"
grep -qF 'Day Close за 2026-12-09 не найден' <<<"$out" \
    && fail_test "local plan: still reports Day Close as not found" \
    || pass "local plan: no 'Day Close not found'"
grep -qF 'по календарю ISO' <<<"$out" \
    && fail_test "local plan: ISO fallback note printed although the plan exists" \
    || pass "local plan: no ISO fallback note"

# --- 2. No WeekPlan for the week: ISO label and an explicit line.
new_install
out=$(run_scaffold)
grep -q '^week: W50$' <<<"$out" && pass "no plan: ISO week: W50" \
    || fail_test "no plan: expected 'week: W50', got '$(grep '^week:' <<<"$out")'"
grep -qF 'W50 по календарю ISO' <<<"$out" && grep -qF 'не найден' <<<"$out" \
    && pass "no plan: explicit 'WeekPlan not found' line" \
    || fail_test "no plan: explicit ISO/not-found line missing"

# --- 3. ISO-named plan still works.
new_install
write_plan "W50 2026-12-07"
write_report "W50 2026-12-07"
out=$(run_scaffold)
grep -q '^week: W50$' <<<"$out" && pass "ISO plan: week: W50" \
    || fail_test "ISO plan: expected 'week: W50'"
grep -qF 'R1: довести контракт недели до проверки' <<<"$out" && pass "ISO plan: priorities read from WeekPlan W50" \
    || fail_test "ISO plan: WeekPlan W50 priorities missing"
grep -qF 'проверить сборку недели' <<<"$out" && pass "ISO plan: yesterday's summary found" \
    || fail_test "ISO plan: yesterday's summary missing"
grep -qF 'по календарю ISO' <<<"$out" \
    && fail_test "ISO plan: fallback note printed although the plan exists" \
    || pass "ISO plan: no fallback note"

if [ "$fail" -ne 0 ]; then
    echo "test_issue_1820_week_label: FAIL" >&2
    exit 1
fi
echo "test_issue_1820_week_label: PASS"
