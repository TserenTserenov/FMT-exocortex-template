#!/bin/bash
# claude-hook: true
# Event: PostToolUse (matcher: Skill), UserPromptSubmit
#
# Logs every launch of the /verify skill, so that Day Close states whether it ran
# today from a record and not from the closing agent's memory (WP-592 Ф6: a day
# with two launches was closed as "/verify was not run").
# One JSON line per launch in <workspace>/.iwe-runtime/verify-runs.jsonl; the skill
# adds the verdict itself, scripts/day_facts.py reads both. The two events do not
# overlap: a typed "/verify ..." is expanded without a Skill call.
# Never blocks and never adds context; a failure is one line on stderr.

INPUT=$(cat)
command -v jq >/dev/null 2>&1 || { echo "verify-run-record: jq not found, the launch is not logged" >&2; exit 0; }

RECORD=$(jq -c --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
  (if .hook_event_name == "UserPromptSubmit" then
     (.prompt // "" | capture("^\\s*/verify(?<args>\\s.*)?$"; "s") | .args // "")
   elif .tool_name == "Skill" and .tool_input.skill == "verify" then
     (.tool_input.args // "")
   else empty end) as $args
  | {ts: $ts, event: "launch", agent: "claude-code", conversation: (.session_id // ""),
     subject: ($args | tostring | gsub("\\s+"; " ") | ltrimstr(" ") | .[0:200])}
' <<<"$INPUT" 2>/dev/null) || { echo "verify-run-record: unreadable hook input, the launch is not logged" >&2; exit 0; }
[ -n "$RECORD" ] || exit 0

RUNTIME="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)/.iwe-runtime"
{ mkdir -p "$RUNTIME" && printf '%s\n' "$RECORD" >> "$RUNTIME/verify-runs.jsonl"; } 2>/dev/null \
  || echo "verify-run-record: cannot write $RUNTIME/verify-runs.jsonl, the launch is not logged" >&2
exit 0
