#!/usr/bin/env bash
# WP-529: step 7c of the week close told the agent to commit and push every dirty
# repository, so somebody else's or half-done work went out without a question
# (live run of 0.43.0-rc.3). The step must show the list, ask, and send nothing
# without an answer; the general "any Close" rule must not order the opposite.
# ROOT_UNDER_TEST=<path> checks another tree (used to confirm the test fails on the old text).
set -uo pipefail

ROOT="${ROOT_UNDER_TEST:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
SKILL="$ROOT/.claude/skills/week-close/SKILL.md"
STEP="$(awk '/^#### 7c\. /{on=1; next} /^#### /{on=0} on' "$SKILL")"

fail=0
expect() {
    # expect <present|absent> <what it means> <pattern> <text>
    local got=absent
    printf '%s\n' "$4" | grep -qE -- "$3" && got=present
    if [ "$got" = "$1" ]; then echo "  PASS: $2"; else echo "  FAIL: $2 ($3 is $got)" >&2; fail=1; fi
}

[ -n "$STEP" ] || { echo "  FAIL: step 7c not found in $SKILL" >&2; exit 1; }
expect present "7c still runs the scan" 'check-dirty-repos\.sh' "$STEP"
expect absent "7c does not order to commit everything" '→ закоммитить и запушить' "$STEP"
expect present "7c shows the list and asks" 'спросить' "$STEP"
expect present "7c: no answer means nothing is sent" 'Нет ответа' "$STEP"
expect present "7c: the general push rule does not cover this list" 'не даёт согласия' "$STEP"

expect absent "the checklist does not demand everything to be sent" 'Все изменения закоммичены' "$(cat "$SKILL")"

PUSH_RULE="$(grep -E '^2\. \*\*Push:\*\*' "$ROOT/CLAUDE.md")"
LAZY_RULE="$(grep -E '^2\. \*\*Push:\*\*' "$ROOT/.claude/rules-lazy/blocking-rules-full.md")"
for rule in "$PUSH_RULE" "$LAZY_RULE"; do
    expect absent "the Close rule does not send everything it finds" 'незафиксированн(ое|ые изменения →) ?commit' "$rule"
    expect present "the Close rule sends only the changes of the session" 'только изменения этой сессии' "$rule"
done
exit "$fail"
