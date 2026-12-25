#!/usr/bin/env bash
# glossary-run-issue.sh — one open GitHub issue for all failed Glossary Supplier runs.
#
# Usage: glossary-run-issue.sh failure|success
#   failure  comment on the open alert, or open one when there is none
#   success  comment on every open alert and close it
#
# Environment: GH_TOKEN (issues: write), GITHUB_REPOSITORY, RUN_URL, SHA, RUN_ATTEMPT,
# ALERT_ASSIGNEE (optional login).
#
# The alert is recognised by its exact title AND its author, github-actions[bot]: the
# repository is public, so anyone can open an issue with the same title. No label is used:
# the previous alert relied on one that GitHub silently did not attach (24.12.2026).

set -euo pipefail

TITLE="Glossary supplier is failing"
ALERT_AUTHOR="github-actions[bot]"

die() { echo "glossary-run-issue: $1" >&2; exit 2; }

open_alerts() {
  gh api --method GET --paginate "repos/$GITHUB_REPOSITORY/issues" \
    -f state=open -f creator="$ALERT_AUTHOR" -f per_page=100 \
    | jq -r --arg title "$TITLE" --arg author "$ALERT_AUTHOR" \
      '.[] | select(.state == "open" and .pull_request == null and .title == $title and .user.login == $author) | .number'
}

comment() {
  gh api --method POST "repos/$GITHUB_REPOSITORY/issues/$1/comments" -f body="$2" --silent
}

report_failure() {
  local run_line="Прогон упал: $RUN_URL (коммит ${SHA:0:7}, попытка $RUN_ATTEMPT)."
  local alerts first
  alerts=$(open_alerts)
  if [ -n "$alerts" ]; then
    first=${alerts%%$'\n'*}
    comment "$first" "$run_line"
    echo "commented on #$first"
    return
  fi
  local number assignees
  number=$(gh api --method POST "repos/$GITHUB_REPOSITORY/issues" -f title="$TITLE" \
    -f body="$run_line Старый снимок терминов остаётся в силе. Следующие сбои допишутся сюда комментариями, после первого успешного прогона обращение закроется само." \
    --jq .number)
  echo "opened #$number"
  [ -n "${ALERT_ASSIGNEE:-}" ] || return 0
  # Separate from creation: a refused login must not cost us the alert itself. GitHub may also
  # accept the request and drop the login, so the answer is checked, not only the exit code.
  if ! assignees=$(gh api --method POST "repos/$GITHUB_REPOSITORY/issues/$number/assignees" \
      -f "assignees[]=$ALERT_ASSIGNEE" --jq '.assignees[].login') \
    || ! grep -qixF -- "$ALERT_ASSIGNEE" <<< "$assignees"; then
    echo "::warning::Alert #$number is open but could not be assigned."
  fi
}

report_success() {
  local alerts number
  alerts=$(open_alerts)
  for number in $alerts; do
    comment "$number" "Прогон прошёл: $RUN_URL. Закрываю."
    gh api --method PATCH "repos/$GITHUB_REPOSITORY/issues/$number" \
      -f state=closed -f state_reason=completed --silent
    echo "closed #$number"
  done
}

for name in GITHUB_REPOSITORY RUN_URL SHA RUN_ATTEMPT; do
  [ -n "${!name:-}" ] || die "$name is not set"
done

case "${1:-}" in
  failure) report_failure ;;
  success) report_success ;;
  *) die "usage: glossary-run-issue.sh failure|success" ;;
esac
