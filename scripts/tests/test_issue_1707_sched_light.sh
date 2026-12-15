#!/usr/bin/env bash
# Issue #1707: the Day Open "Scheduler/триаж" light was red every day because of
# two benign scheduler log lines:
#   1. extractor.sh warned "токен не настроен" whenever the token files were
#      missing, even though Claude Code was logged in on its own (claude.ai);
#   2. strategist.sh logs "GAVE UP scenario: day-plan (шлюз модели не настроен"
#      for a scenario switched off on purpose.
# Checks: a Claude Code login silences the WARN at the source (with a fake CLI,
# no real `claude` call); no login keeps the WARN; the deliberately disabled
# scenario shows a neutral ⚪ row; a real ERROR / FAILED / other GAVE UP stays
# red even next to the disabled line.
# EXTRACTOR / SCAFFOLD env overrides point the test at another copy (used to
# confirm it fails on the code before the fix).
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
EXTRACTOR="${EXTRACTOR:-$ROOT/roles/extractor/scripts/extractor.sh}"
SCAFFOLD="${SCAFFOLD:-$ROOT/scripts/day-open-scaffold.sh}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FAILS=0
ok()   { echo "  ok: $1"; }
fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }
assert_contains() { case "$2" in *"$3"*) ok "$1" ;; *) fail "$1 (want «$3»; got «$2»)" ;; esac; }
assert_lacks()    { case "$2" in *"$3"*) fail "$1 (unexpected «$3»)" ;; *) ok "$1" ;; esac; }

echo "== #1707 token check counts a Claude Code login"
LOG_FILE="$TMP/extractor.log"
log() { printf '%s\n' "$*" >> "$LOG_FILE"; }
# The script falls back to a perl timeout() where coreutils is missing (macOS); the extracted
# function calls timeout, so take the same fallback block from the script (finding Н5, 0.43.2).
eval "$(sed -n '/^if ! command -v timeout/,/^fi$/p' "$EXTRACTOR")"
eval "$(sed -n '/^ai_cli_is_claude()/,/^}/p' "$EXTRACTOR")"
eval "$(sed -n '/^load_claude_subscription_token()/,/^}/p' "$EXTRACTOR")"

# fake_cli NAME LOGGED_IN → path of a stub that answers `auth status --json`
fake_cli() {
  local bin="$TMP/bin-$1/claude"
  mkdir -p "$(dirname "$bin")"
  printf '#!/bin/sh\n[ "$1 $2" = "auth status" ] || exit 2\nprintf %s\n' \
    "'{\"loggedIn\": $2, \"authMethod\": \"claude.ai\"}'" > "$bin"
  chmod +x "$bin"
  echo "$bin"
}
token_log() {
  : > "$LOG_FILE"
  mkdir -p "$TMP/home-empty"
  ( HOME="$TMP/home-empty"; unset CLAUDE_CODE_OAUTH_TOKEN
    AI_CLI="$1"; CLAUDE_PATH="$1"
    load_claude_subscription_token )
  cat "$LOG_FILE"
}
out=$(token_log "$(fake_cli in true)")
assert_lacks "logged-in Claude Code: no token WARN" "$out" "WARN:"
out=$(token_log "$(fake_cli out false)")
assert_contains "not logged in: token WARN stays" "$out" "WARN: токен не настроен"

echo "== #1707 scheduler row: disabled scenario is not red"
TODAY=2026-09-26
base="$TMP/ws1707"
mkdir -p "$base/ws/DS-strategy/current" "$base/ws/memory" "$base/home/logs/synchronizer"
ln -s "$ROOT/scripts" "$base/ws/scripts"
SCHED="$base/home/logs/synchronizer/scheduler-$TODAY.log"
scheduler_row() {
  env -i PATH="$PATH" HOME="$base/home" IWE_ROOT="$base/ws" IWE_WORKSPACE="$base/ws" \
    IWE_GOVERNANCE_REPO=DS-strategy DAY_OPEN_FORCE_STRATEGY_DAY=1 bash "$SCAFFOLD" "$TODAY" 2>/dev/null |
    grep -F '| Scheduler/триаж |' | head -1
}
write_log() {
  {
    printf '[%s 06:00:00] [scheduler] dispatch started (hour=06, dow=6)\n' "$TODAY"
    printf '[%s 06:00:01] GAVE UP scenario: day-plan (шлюз модели не настроен — автоматический утренний план выключен, сообщение уже отправлено; вручную: «открывай»)\n' "$TODAY"
    [ -n "${1:-}" ] && printf '[%s 06:00:02] %s\n' "$TODAY" "$1"
    printf '[%s 06:00:03] [scheduler] dispatch completed\n' "$TODAY"
  } > "$SCHED"
}

write_log
r=$(scheduler_row)
assert_lacks "disabled day-plan alone is not red" "$r" "🔴"
assert_contains "disabled day-plan shows the neutral state" "$r" "⚪"
assert_contains "disabled day-plan says it is switched off" "$r" "выключен"

write_log "ERROR: strategist morning failed (rc=1)"
assert_contains "real ERROR next to disabled scenario stays red" "$(scheduler_row)" "🔴"
write_log "FAILED scenario: week-review (rc=1)"
assert_contains "FAILED scenario stays red" "$(scheduler_row)" "🔴"
write_log "GAVE UP scenario: week-review (3 attempts failed)"
assert_contains "other GAVE UP stays red" "$(scheduler_row)" "🔴"

printf '[%s 06:00:00] [scheduler] dispatch started (hour=06, dow=6)\n[%s 06:00:03] [scheduler] dispatch completed\n' \
  "$TODAY" "$TODAY" > "$SCHED"
assert_contains "clean run without disabled scenario stays green" "$(scheduler_row)" "🟢"

if [ "$FAILS" -eq 0 ]; then
  echo "✅ test_issue_1707: all checks passed"
  exit 0
fi
echo "❌ test_issue_1707: $FAILS check(s) failed"
exit 1
