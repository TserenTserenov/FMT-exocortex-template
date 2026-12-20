#!/usr/bin/env bash
# WP-602 F17: the /diagnose skill comes from the author copy, its rubric file belongs to
# the template. The check must pass on the shipped pair and fail on every distortion that
# would change what a person is asked or how the stage is counted.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SKILL=.claude/skills/diagnose/SKILL.md
RUBRIC=shared/rubrics/form-089.yaml
PYTHON3=$(bash "$ROOT/scripts/lib/find-python3.sh") || { echo "FAIL: python3 with PyYAML not found" >&2; exit 1; }
TMP="$(mktemp -d)" || exit 1
trap 'rm -rf "$TMP"' EXIT
failures=0

fresh_copy() {
    mkdir -p "$TMP/scripts" "$TMP/$(dirname "$SKILL")" "$TMP/$(dirname "$RUBRIC")"
    cp "$ROOT/scripts/generate-diagnose-skill.py" "$TMP/scripts/"
    cp "$ROOT/$SKILL" "$TMP/$SKILL"
    cp "$ROOT/$RUBRIC" "$TMP/$RUBRIC"
}

# must_fail <what is distorted> <file> <perl program> <expected message>
must_fail() {
    local title="$1" file="$2" program="$3" expected="$4" output rc
    fresh_copy
    perl -0pi -e "$program" "$TMP/$file"
    if cmp -s "$ROOT/$file" "$TMP/$file"; then
        echo "FAIL: $title — the distortion changed nothing"; failures=$((failures + 1)); return
    fi
    output=$("$PYTHON3" "$TMP/scripts/generate-diagnose-skill.py" --check 2>&1); rc=$?
    if [ "$rc" -eq 1 ] && [[ "$output" == *"$expected"* ]]; then
        echo "ok: $title"
    else
        echo "FAIL: $title (rc=$rc): $output"; failures=$((failures + 1))
    fi
}

fresh_copy
if "$PYTHON3" "$TMP/scripts/generate-diagnose-skill.py" --check; then
    echo "ok: shipped skill and rubric agree"
else
    echo "FAIL: shipped skill and rubric disagree"; failures=$((failures + 1))
fi
must_fail "answer replaced" "$SKILL" 's/1 — В основном интуитивно/1 — Не знаю/' "slots cp.wld"
must_fail "answer extended" "$SKILL" 's/(3 — Различаю роли[^\n]*)/$1 и ещё/' "slots cp.int"
must_fail "question commented out" "$SKILL" 's/(\*\*Вопрос 3.*?```.*?```)/<!-- $1 -->/s' "slots cp.skl"
must_fail "mastery not mandatory" "$SKILL" 's/(.*\x27cp\.wld\x27, )\x27cp\.skl\x27, /$1/s' "MANDATORY_SLOTS"
must_fail "clarifying threshold" "$SKILL" 's/(\[bottleneck_slot\] <) 3/$1 5/' "need_clarify"
must_fail "cap of stage 4 removed" "$SKILL" 's/min\(floor, 4\)/floor/' "min(floor, 4)"
must_fail "clarifying answer without a cap" "$SKILL" 's/min\(answer, 4\)/answer/' "min(answer, 4)"
must_fail "rubric section removed" "$RUBRIC" 's/self_assessment:.*?\nscoring/scoring/s' "section missing: self_assessment"

[ "$failures" -eq 0 ] || { echo "$failures check(s) failed"; exit 1; }
echo "diagnose rubric check: all passed"
