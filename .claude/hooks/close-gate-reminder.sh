#!/bin/bash
# Close Gate Reminder Hook (v4 — texts and trigger phrases from language catalogs)
# Event: UserPromptSubmit
# Day Close → DIRECT INSTRUCTION to call /run-protocol day-close (not a reminder).
# Session Close → compact checklist.
# Read-only: only JSON additionalContext.
# Day Close is checked first: a prompt matching both gets the day instruction.
# Push ("заливай"/"запуши") is checked last and only reminds about commit + push:
# a prompt that also asks to close ("заливай и закрывай") gets the close
# instruction (issue #1472). Quoted words are not requests: «…», „…“, "…" and “…”
# are cut out before matching, so "я не писал «закрывай»" stays silent.
# A close word about another object ("закрывай Ф80", "закрывай этот вопрос") is not a
# session close; if the prompt also names the session, it is (WP-529, WP-616 F28).
# A catalog failure exits non-zero with a diagnostic and no JSON (WP-610 F9).

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HOOK_DIR/../lib/i18n.sh" || { echo "close-gate-reminder: cannot load i18n.sh" >&2; exit 1; }

INPUT=$(cat)
# Resilience to multiline prompts: a literal \n in a JSON value
# is invalid for jq. Replace all control chars with spaces before parsing.
SANITIZED=$(printf '%s' "$INPUT" | LC_ALL=C tr '\n\r\t' '   ')
PROMPT=$(printf '%s' "$SANITIZED" \
  | jq -r '(.prompt // "") | gsub("«[^»]*»|„[^“]*“|\"[^\"]*\"|“[^”]*”"; " ")' \
  | tr '[:upper:]' '[:lower:]')

emit() {
  local ctx
  ctx=$(i18n_msg "$1" && printf x) || exit 1
  jq -n --arg ctx "${ctx%x}" '{"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": $ctx}}'
}

# "закрывай Ф80" closes a phase, not the session: such phrases are cut out before the
# session check, but only when the object ends the clause. "закрывай вопросов нет" and
# "закрывай Ф80 и выходим" go on, so they still close the session; so does a prompt
# that names the session elsewhere ("закрывай Ф80, сессию тоже").
OTHER_OBJECT=$(i18n_pattern recognition.close_other_object) || exit 1
SESSION_PROMPT=$(printf '%s' "$PROMPT" \
  | jq -Rr --arg re "$OTHER_OBJECT" 'gsub("(?:" + $re + ")(?=\\s*(?:$|[.,;:!?()—–]|-\\s))"; " "; "i")') || exit 1
i18n_match recognition.close_session_named "$SESSION_PROMPT"
case $? in
  0) SESSION_PROMPT=$PROMPT ;;
  1) ;;
  *) exit 1 ;;
esac

for gate in day session push; do
  key="recognition.close_$gate"
  text=$PROMPT
  [ "$gate" = push ] && key="recognition.push_only"
  [ "$gate" = session ] && text=$SESSION_PROMPT
  i18n_match "$key" "$text"
  case $? in
    0) emit "agent.close_gate.$gate"; exit 0 ;;
    1) ;;
    *) exit 1 ;;
  esac
done
echo '{}'
exit 0
