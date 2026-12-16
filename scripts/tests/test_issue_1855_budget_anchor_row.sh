#!/usr/bin/env bash
# Issue #1855 item 5: day-open-budget-patch.py reported an anchor row
# (`| 🟢 | Т | опора | **Фламенко** | 1,5 | pending |`) as «строк(и) плана с
# колонкой «h» не распознаны как число часов» and left the budget line
# unpatched. The non-numeric «#» was not the cause: the local hours regex
# rejected the comma decimal «1,5». Contract checked here:
#   1. an anchor row with «1,5» is summed: no «не распознаны» finding, budget
#      line carries the full sum;
#   2. an anchor row with «1.5» is summed the same way (anchor rows count);
#   3. the comma decimal counts in the «сегодня» figure as well;
#   4. a cell that is not an hour estimate still produces the finding.
# BUDGET_PATCH overrides the program under test.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PATCH="${BUDGET_PATCH:-$ROOT/scripts/day-open-budget-patch.py}"
PY="$(bash "$ROOT/scripts/lib/find-python3.sh")" || {
    echo "FAIL: no usable python3 found" >&2
    exit 1
}
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fails=0
check() { if [ "$2" = ok ]; then echo "PASS: $1"; else echo "FAIL: $1 $3"; fails=$((fails + 1)); fi; }

# write_plan <wp-2 hours> <anchor hours>
write_plan() {
    cat > "$TMP/DayPlan.md" <<PLAN
# DayPlan

**Бюджет дня:** 45-52h всего / ~7-8×

<details open><summary><b>Требует внимания</b></summary>

</details>

| 🚦 | # | ТВС | РП | h | Статус |
|----|---|-----|----|---|--------|
| 🟢 | 2 | В | **WP-2** | ${1} | pending |
| 🟢 | Т | опора | **Фламенко** | ${2} | pending |
PLAN
}

run_patch() {
    "$PY" "$PATCH" --dayplan "$TMP/DayPlan.md" --priorities "$TMP/priorities.yaml" 2>"$TMP/err" || true
}

printf 'phys_hours: 8\n' > "$TMP/priorities.yaml"

# 1. Anchor row with the comma decimal.
write_plan "2,5h" "1,5"
run_patch
if grep -q 'не распознаны' "$TMP/DayPlan.md" "$TMP/err"; then
    check "anchor row with 1,5: no «не распознаны» finding" fail "($(cat "$TMP/err"))"
else
    check "anchor row with 1,5: no «не распознаны» finding" ok
fi
if grep -q '^\*\*Портфель в работе:\*\* ~4h РП' "$TMP/DayPlan.md"; then
    check "anchor row with 1,5: budget line sums 2,5 + 1,5 = ~4h" ok
else
    check "anchor row with 1,5: budget line sums 2,5 + 1,5 = ~4h" fail "($(grep -E 'Бюджет дня|Портфель' "$TMP/DayPlan.md"))"
fi

# 2. Anchor row with the dot decimal: summed like any other row.
write_plan "2.5h" "1.5"
run_patch
if grep -q '^\*\*Портфель в работе:\*\* ~4h РП' "$TMP/DayPlan.md" && ! grep -q 'не распознаны' "$TMP/DayPlan.md"; then
    check "anchor row with 1.5: counted in the budget line" ok
else
    check "anchor row with 1.5: counted in the budget line" fail "($(grep -E 'Бюджет дня|Портфель' "$TMP/DayPlan.md"))"
fi

# 3. The «сегодня» figure reads the comma decimal too.
printf 'phys_hours: 8\ntoday:\n  - WP-2\n' > "$TMP/priorities.yaml"
write_plan "3,0" "1,5"
run_patch
if grep -q 'РП на сегодня: ~3h' "$TMP/DayPlan.md"; then
    check "today-scoped hours read 3,0 as 3h" ok
else
    check "today-scoped hours read 3,0 as 3h" fail "($(grep -E 'Бюджет дня|Портфель' "$TMP/DayPlan.md"))"
fi
printf 'phys_hours: 8\n' > "$TMP/priorities.yaml"

# 4. A real non-estimate still raises the finding and leaves the line alone.
write_plan "2h" "много"
run_patch
if grep -q '1 из 2 строк(и) плана с колонкой «h» не распознаны' "$TMP/DayPlan.md" \
    && grep -q '^\*\*Бюджет дня:\*\* 45-52h всего' "$TMP/DayPlan.md"; then
    check "unparsable «h» cell still reported, line left as written" ok
else
    check "unparsable «h» cell still reported, line left as written" fail "($(cat "$TMP/err"))"
fi

if [ "$fails" -ne 0 ]; then
    echo "FAILED: $fails check(s)"
    exit 1
fi
echo "OK: all checks passed"
