#!/usr/bin/env bash
# Issue #1847: day-open-budget-patch.py wrote «~Xh физ / Плановый мультипликатор»
# even with `multiplier_enabled: false` in params.yaml, because it never read
# params.yaml. Contract checked here (--params <params.yaml>):
#   1. multiplier_enabled: false -> exactly «~Yh РП всего», no «физ», no «мультипликатор»;
#   2. multiplier_enabled: true  -> the full multiplier-on line, as before;
#   3. key absent, no --params, missing / unreadable / undecodable file -> multiplier-on line;
#   4. the skill (step 7a3) and the pipeline pass --params to the patch.
# BUDGET_PATCH overrides the program under test. An old program (no --params
# option) is called the way callers called it before: without --params. Then the
# multiplier-off case fails on its observable output (the old physical-time line).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PATCH="${BUDGET_PATCH:-$ROOT/scripts/day-open-budget-patch.py}"
PY="$(bash "$ROOT/scripts/lib/find-python3.sh")" || {
    echo "FAIL: no usable python3 found" >&2
    exit 1
}
TMP="$(mktemp -d)"
trap 'chmod -R u+rwx "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT
fails=0
check() { if [ "$2" = ok ]; then echo "PASS: $1"; else echo "FAIL: $1 $3"; fails=$((fails + 1)); fi; }

if "$PY" "$PATCH" --help 2>&1 | grep -q -- '--params'; then HAS_PARAMS=1; else HAS_PARAMS=0; fi
echo "note: program under test supports --params: $HAS_PARAMS"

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
# run_patch [params-file]: sets LINE (the budget line) and RC; stderr stays visible.
run_patch() {
    write_plan
    local args=(--dayplan "$TMP/DayPlan.md" --priorities "$TMP/priorities.yaml")
    if [ $# -gt 0 ] && [ "$HAS_PARAMS" = 1 ]; then args+=(--params "$1"); fi
    "$PY" "$PATCH" "${args[@]}" >/dev/null
    RC=$?
    LINE=$(grep '^\*\*Портфель в работе' "$TMP/DayPlan.md" || true)
}
is_on() { case "$LINE" in *"~8h физ"*"Плановый мультипликатор"*) return 0 ;; *) return 1 ;; esac; }
is_off() { [ "$LINE" = '**Портфель в работе:** ~7h РП всего' ]; }

# 1. multiplier off
printf 'multiplier_enabled: false\n' > "$TMP/params-off.yaml"
run_patch "$TMP/params-off.yaml"
[ "$RC" = 0 ] && is_off && check "off: exactly «~Yh РП всего»" ok || check "off: exactly «~Yh РП всего»" bad "rc=$RC line: $LINE"
case "$LINE" in *физ*|*ультипликатор*) check "off: no «физ» / «мультипликатор»" bad "line: $LINE" ;; *) check "off: no «физ» / «мультипликатор»" ok ;; esac
printf 'multiplier_enabled: false  # no WakaTime\n' > "$TMP/params-off-c.yaml"
run_patch "$TMP/params-off-c.yaml"
[ "$RC" = 0 ] && is_off && check "off with trailing comment" ok || check "off with trailing comment" bad "rc=$RC line: $LINE"

# 2. multiplier on
printf 'multiplier_enabled: true\n' > "$TMP/params-on.yaml"
run_patch "$TMP/params-on.yaml"
[ "$RC" = 0 ] && is_on && check "on: full line" ok || check "on: full line" bad "rc=$RC line: $LINE"

# 3. documented default and error fallback: multiplier on
printf 'reflection_enabled: false\n' > "$TMP/params-nokey.yaml"
run_patch "$TMP/params-nokey.yaml"
[ "$RC" = 0 ] && is_on && check "key absent: multiplier on" ok || check "key absent: multiplier on" bad "rc=$RC line: $LINE"
run_patch
[ "$RC" = 0 ] && is_on && check "no --params: multiplier on" ok || check "no --params: multiplier on" bad "rc=$RC line: $LINE"
run_patch "$TMP/missing.yaml"
[ "$RC" = 0 ] && is_on && check "missing file: multiplier on" ok || check "missing file: multiplier on" bad "rc=$RC line: $LINE"
printf 'multiplier_enabled: false\n\xff\xfe\x80 not utf-8\n' > "$TMP/params-bad-bytes.yaml"
run_patch "$TMP/params-bad-bytes.yaml"
[ "$RC" = 0 ] && is_on && check "undecodable file: multiplier on, no crash" ok || check "undecodable file: multiplier on, no crash" bad "rc=$RC line: $LINE"
printf 'multiplier_enabled: [unclosed\n' > "$TMP/params-bad-yaml.yaml"
run_patch "$TMP/params-bad-yaml.yaml"
[ "$RC" = 0 ] && is_on && check "invalid YAML: multiplier on, no crash" ok || check "invalid YAML: multiplier on, no crash" bad "rc=$RC line: $LINE"
if [ "$(id -u)" != 0 ]; then
    printf 'multiplier_enabled: false\n' > "$TMP/params-noperm.yaml"
    chmod 000 "$TMP/params-noperm.yaml"
    run_patch "$TMP/params-noperm.yaml"
    [ "$RC" = 0 ] && is_on && check "unreadable file: multiplier on, no crash" ok || check "unreadable file: multiplier on, no crash" bad "rc=$RC line: $LINE"
fi

# 4. callers pass the flag
grep -A3 'day-open-budget-patch.py' "$ROOT/.claude/skills/day-open/SKILL.md" | grep -q -- '--params' \
    && check "skill 7a3 passes --params" ok || check "skill 7a3 passes --params" bad
grep -A4 'day-open-budget-patch.py" *\\' "$ROOT/scripts/day-open-pipeline.sh" | grep -q -- '--params' \
    && check "pipeline passes --params" ok || check "pipeline passes --params" bad

[ "$fails" -eq 0 ] || { echo "$fails check(s) failed" >&2; exit 1; }
echo "All checks passed"
