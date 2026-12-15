#!/usr/bin/env bash
# Issue #1847: day-open-budget-patch.py wrote «~Xh физ / Плановый мультипликатор»
# even with `multiplier_enabled: false` in params.yaml, because it never read
# params.yaml. Contract checked here (--params <params.yaml>):
#   1. multiplier_enabled: false -> «~Yh РП всего», no physical time, no multiplier;
#   2. multiplier_enabled: true  -> the full multiplier-on line, as before;
#   3. key absent (or no --params) -> multiplier-on line (documented default);
#   4. the skill (step 7a3) and the pipeline pass --params to the patch.
# BUDGET_PATCH overrides the program under test (used to run the old version).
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

printf 'phys_hours: 8\n' > "$TMP/priorities.yaml"
write_plan() {
    cat > "$TMP/DayPlan.md" <<'PLAN'
# DayPlan

**Бюджет дня:** 45-52h всего / ~7-8×

| # | РП | h |
|---|----|---|
| 1 | WP-1 | 4h |
| 2 | WP-2 | 3h |
PLAN
}
run_patch() { # $@ = extra args
    write_plan
    "$PY" "$PATCH" --dayplan "$TMP/DayPlan.md" --priorities "$TMP/priorities.yaml" "$@" >/dev/null 2>&1
    grep '^\*\*Портфель в работе' "$TMP/DayPlan.md"
}
is_on() { case "$1" in *"~8h физ"*"Плановый мультипликатор"*) return 0 ;; *) return 1 ;; esac; }

# 1. multiplier off
printf 'multiplier_enabled: false\n' > "$TMP/params-off.yaml"
line=$(run_patch --params "$TMP/params-off.yaml")
[ "$line" = '**Портфель в работе:** ~7h РП всего' ] && check "off: only «~Yh РП всего»" ok \
    || check "off: only «~Yh РП всего»" bad "got: $line"
printf 'multiplier_enabled: false  # no WakaTime\n' > "$TMP/params-off-c.yaml"
line=$(run_patch --params "$TMP/params-off-c.yaml")
[ "$line" = '**Портфель в работе:** ~7h РП всего' ] && check "off with trailing comment" ok \
    || check "off with trailing comment" bad "got: $line"

# 2. multiplier on
printf 'multiplier_enabled: true\n' > "$TMP/params-on.yaml"
line=$(run_patch --params "$TMP/params-on.yaml")
is_on "$line" && check "on: full line" ok || check "on: full line" bad "got: $line"

# 3. key absent / no flag / no file
printf 'reflection_enabled: false\n' > "$TMP/params-nokey.yaml"
line=$(run_patch --params "$TMP/params-nokey.yaml")
is_on "$line" && check "key absent: multiplier on" ok || check "key absent: multiplier on" bad "got: $line"
line=$(run_patch)
is_on "$line" && check "no --params: multiplier on" ok || check "no --params: multiplier on" bad "got: $line"
line=$(run_patch --params "$TMP/missing.yaml")
is_on "$line" && check "missing file: multiplier on" ok || check "missing file: multiplier on" bad "got: $line"

# 4. callers pass the flag
grep -A3 'day-open-budget-patch.py' "$ROOT/.claude/skills/day-open/SKILL.md" | grep -q -- '--params' \
    && check "skill 7a3 passes --params" ok || check "skill 7a3 passes --params" bad
grep -A4 'day-open-budget-patch.py" *\\' "$ROOT/scripts/day-open-pipeline.sh" | grep -q -- '--params' \
    && check "pipeline passes --params" ok || check "pipeline passes --params" bad

[ "$fails" -eq 0 ] || { echo "$fails check(s) failed" >&2; exit 1; }
echo "All checks passed"
