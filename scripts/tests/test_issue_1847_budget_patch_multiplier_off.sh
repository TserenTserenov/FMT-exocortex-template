#!/usr/bin/env bash
# Issue #1847: day-open-budget-patch.py wrote «~Xh физ / Плановый мультипликатор»
# even with `multiplier_enabled: false` in params.yaml, because it never read
# params.yaml. Contract checked here (--params <params.yaml>):
#   1. multiplier_enabled: false -> exactly «~Yh РП всего; мультипликатор не считаю», no «физ»,
#      no multiplier value;
#   2. multiplier_enabled: true  -> the full multiplier-on line, as before;
#   3. key absent, no --params, missing / unreadable / undecodable file -> multiplier-on line;
#   4. the skill (step 7a3) and the pipeline pass --params to the patch;
#   5. the real commit check accepts the multiplier-off line of the patch and of the plan
#      template, and still rejects a line with neither a value nor the disclaimer;
#   6. a draft whose budget line is still the scaffold hint does not pass on the hint's own text.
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
is_off() { [ "$LINE" = '**Портфель в работе:** ~7h РП всего; мультипликатор не считаю' ]; }

# 1. multiplier off
printf 'multiplier_enabled: false\n' > "$TMP/params-off.yaml"
run_patch "$TMP/params-off.yaml"
OFF_LINE=$LINE
[ "$RC" = 0 ] && is_off && check "off: hours and the disclaimer" ok || check "off: hours and the disclaimer" bad "rc=$RC line: $LINE"
if grep -qE 'физ|~[0-9]+[.,]?[0-9]*x' <<< "$LINE"; then check "off: no «физ», no multiplier value" bad "line: $LINE"; else check "off: no «физ», no multiplier value" ok; fi
printf 'multiplier_enabled: false  # no WakaTime\n' > "$TMP/params-off-c.yaml"
run_patch "$TMP/params-off-c.yaml"
[ "$RC" = 0 ] && is_off && check "off with trailing comment" ok || check "off with trailing comment" bad "rc=$RC line: $LINE"

# The value in quotes and in another case, read without PyYAML (a module that fails to import).
mkdir -p "$TMP/no-yaml"
printf 'raise ImportError("no PyYAML")\n' > "$TMP/no-yaml/yaml.py"
for value in '"false"' "'false'" 'False'; do
    printf 'multiplier_enabled: %s\n' "$value" > "$TMP/params-off-q.yaml"
    PYTHONPATH="$TMP/no-yaml" run_patch "$TMP/params-off-q.yaml"
    [ "$RC" = 0 ] && is_off && check "off without PyYAML: $value" ok || check "off without PyYAML: $value" bad "rc=$RC line: $LINE"
done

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

# 5. the real commit check on the same line (it reads the staged blob, so it needs a repository).
# The plan is incomplete on purpose: the complaint about its sections proves that the check ran.
GOV="$TMP/ws/DS-strategy"
mkdir -p "$GOV/current"
git -C "$GOV" init -q
commit_check() { # <budget line>: sets OUT
    printf '# DayPlan\n\n%s\n' "$1" > "$GOV/current/DayPlan 2026-12-17.md"
    git -C "$GOV" add "current/DayPlan 2026-12-17.md"
    OUT=$(cd "$GOV" && IWE_WORKSPACE="$TMP/ws" IWE_SCRIPTS="$ROOT/scripts" \
        bash "$ROOT/scripts/validate-staged-artifacts.sh" 2>&1)
}
accepted() { grep -q 'пропущена секция' <<< "$OUT" && ! grep -q 'мультипликатор не найден' <<< "$OUT"; }
rejected() { grep -q 'мультипликатор не найден' <<< "$OUT"; }
commit_check "$OFF_LINE"
accepted && ! grep -q 'бюджет дня не в формате' <<< "$OUT" && check "commit check accepts the patched line" ok \
    || check "commit check accepts the patched line" bad "$OUT"
SAMPLE=$(sed -n 's/^<!-- multiplier:off -->\(\*\*Бюджет дня:.*\)<!-- \/multiplier:off -->$/\1/p' "$ROOT/memory/templates-dayplan.md")
commit_check "$SAMPLE"
[ -n "$SAMPLE" ] && accepted && check "commit check accepts the template sample" ok \
    || check "commit check accepts the template sample" bad "sample: $SAMPLE; $OUT"
commit_check '**Портфель в работе:** ~7h РП всего'
rejected && check "commit check still rejects a bare line" ok || check "commit check still rejects a bare line" bad "$OUT"

# 6. the real scaffold with the multiplier off, budget not filled in
mkdir -p "$GOV/exocortex" "$GOV/inbox" "$GOV/drafts"
printf 'multiplier_enabled: false\n' > "$TMP/ws/params.yaml"
printf '{}\n' > "$GOV/exocortex/day-rhythm-config.yaml"
SCAFFOLD="${BUDGET_SCAFFOLD:-$ROOT/scripts/day-open-scaffold.sh}"
draft_line() {
    IWE_WORKSPACE="$TMP/ws" IWE_ROOT="$TMP/ws" IWE_GOVERNANCE_REPO=DS-strategy \
        bash "$SCAFFOLD" 2026-12-17 2>/dev/null | grep '^\*\*Бюджет дня:'
}
for value in '"false"' "'FALSE'" 'False'; do
    printf 'multiplier_enabled: %s\n' "$value" > "$TMP/ws/params.yaml"
    OFF_DRAFT=$(draft_line)
    case "$OFF_DRAFT" in *'multiplier_enabled: false'*) check "scaffold is off: $value" ok ;;
        *) check "scaffold is off: $value" bad "line: $OFF_DRAFT" ;; esac
done
printf 'multiplier_enabled: false\n' > "$TMP/ws/params.yaml"
DRAFT_LINE=$(draft_line)
commit_check "$DRAFT_LINE"
case "$DRAFT_LINE" in *'multiplier_enabled: false'*) rejected ;; *) false ;; esac \
    && check "unfilled draft does not pass on the hint" ok \
    || check "unfilled draft does not pass on the hint" bad "line: $DRAFT_LINE; $OUT"

[ "$fails" -eq 0 ] || { echo "$fails check(s) failed" >&2; exit 1; }
echo "All checks passed"
