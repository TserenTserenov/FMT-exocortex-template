#!/usr/bin/env bash
# Scenarios of scripts/glossary-run-issue.sh against a fake `gh` that serves a fixed issue
# list and records every write. Each scenario checks the recorded writes.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
FAILED=0

mkdir "$TMP/bin"
cat > "$TMP/bin/gh" <<'FAKE'
#!/usr/bin/env bash
case " $* " in
  *" --method GET "*) [ -z "${FAKE_GET_FAILS:-}" ] || exit 1; cat "$FAKE_ISSUES" ;;
  *)
    printf '%s\n' "$*" >> "$FAKE_WRITES"
    case "$*" in
      *"/assignees "*) [ -z "${FAKE_ASSIGN_FAILS:-}" ] || exit 1; echo "${FAKE_ASSIGNED-Pilot}" ;;
      *"--jq .number") echo 9 ;;
    esac ;;
esac
FAKE
chmod +x "$TMP/bin/gh"

issue() { # number title author [pull_request] (STATE overrides "open")
  jq -n --argjson n "$1" --arg t "$2" --arg a "$3" --arg pr "${4:-}" --arg state "${STATE:-open}" \
    '{number: $n, state: $state, title: $t, user: {login: $a}} + (if $pr == "" then {} else {pull_request: {}} end)'
}

run() { # result, issues JSON -> RC, WRITES
  printf '%s' "$2" > "$TMP/issues.json"
  : > "$TMP/writes"
  PATH="$TMP/bin:$PATH" FAKE_ISSUES="$TMP/issues.json" FAKE_WRITES="$TMP/writes" \
    GITHUB_REPOSITORY=o/r RUN_URL=https://example.invalid/runs/7 SHA=abcdef1234 RUN_ATTEMPT=1 \
    ALERT_ASSIGNEE="${ASSIGNEE-pilot}" bash "$ROOT/scripts/glossary-run-issue.sh" "$1" > "$TMP/out" 2>&1
  RC=$?
  WRITES=$(cat "$TMP/writes")
}

check() { # description, condition result
  if [ "$2" = 0 ]; then echo "ok   $1"; else echo "FAIL $1 (rc=$RC): $WRITES"; cat "$TMP/out"; FAILED=1; fi
}
has() { case "$WRITES" in *"$1"*) return 0 ;; *) return 1 ;; esac; }

T="Glossary supplier is failing"
BOT="github-actions[bot]"

run failure '[]'
{ [ "$RC" = 0 ] && has "POST repos/o/r/issues " && has "issues/9/assignees -f assignees[]=pilot" && has "runs/7" \
  && ! grep -q "::warning::" "$TMP/out"; }
check "first failure opens an assigned issue" $?

ASSIGNEE="" run failure '[]'
{ [ "$RC" = 0 ] && has "POST repos/o/r/issues " && ! has "assignees"; }
check "no assignee variable: the issue is opened unassigned" $?

export FAKE_ASSIGN_FAILS=1
run failure '[]'
{ [ "$RC" = 0 ] && has "title=$T" && grep -q '::warning::Alert #9' "$TMP/out"; }
check "refused assignee: the issue stays open, the run warns" $?
unset FAKE_ASSIGN_FAILS

export FAKE_ASSIGNED=""
run failure '[]'
{ [ "$RC" = 0 ] && grep -q '::warning::Alert #9' "$TMP/out"; }
check "login silently dropped by GitHub: the run warns" $?

export FAKE_ASSIGNED="pilot2"
run failure '[]'
{ [ "$RC" = 0 ] && grep -q '::warning::Alert #9' "$TMP/out"; }
check "a longer login is not taken for the requested one: the run warns" $?
unset FAKE_ASSIGNED

run failure "[$(STATE=closed issue 4 "$T" "$BOT")]"
{ [ "$RC" = 0 ] && has "title=$T" && ! has "issues/4"; }
check "a closed alert is not reused" $?

run failure "[$(issue 5 "$T" "$BOT")]"
{ [ "$RC" = 0 ] && has "issues/5/comments" && ! has "title="; }
check "next failure comments on the open issue" $?

run failure "[$(issue 5 "$T" "$BOT"),$(issue 6 "$T" "$BOT")]"
{ [ "$RC" = 0 ] && has "issues/5/comments" && [ "$(grep -c . "$TMP/writes")" = 1 ]; }
check "two open alerts: the failure is recorded once" $?

run failure "[$(issue 5 "$T" stranger),$(issue 6 "$T" "$BOT" pr),$(issue 7 "$T (run 1)" "$BOT")]"
{ [ "$RC" = 0 ] && has "title=$T" && ! has "comments"; }
check "someone else's issue, a pull request and another title are not the alert" $?

run success "[$(issue 5 "$T" "$BOT"),$(issue 8 "$T" stranger)]"
{ [ "$RC" = 0 ] && has "issues/5/comments" && has "PATCH repos/o/r/issues/5 -f state=closed" && ! has "issues/8"; }
check "success closes our issue only" $?

run success '[]'
{ [ "$RC" = 0 ] && [ -z "$WRITES" ]; }
check "success without an open issue writes nothing" $?

export FAKE_GET_FAILS=1
run failure '[]'
{ [ "$RC" != 0 ] && [ -z "$WRITES" ]; }
check "unreadable issue list is an error, not a new issue" $?
unset FAKE_GET_FAILS

run cancelled '[]'
{ [ "$RC" = 2 ] && [ -z "$WRITES" ]; }
check "unknown result is refused" $?

exit "$FAILED"
