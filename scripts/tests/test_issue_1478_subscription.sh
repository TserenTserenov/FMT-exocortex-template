#!/usr/bin/env bash
# test_issue_1478_subscription.sh - scheduled day plan on the user's Claude
# subscription when no model gateway is configured (issue #1478).
#
# Contract:
#   1. off by default: without a gateway the pipeline still stops with exit 9;
#   2. `day_open_subscription: true` lets the pipeline use the Claude Code CLI after one
#      real probe call; a missing CLI or a dead login stops the run with exit 12;
#   3. a configured gateway always wins, the CLI is not even started;
#   4. the CLI runs without tools, settings or a gateway from the environment, and the
#      token never reaches the output;
#   5. a failed section stays PENDING, exactly as with the gateway.
# The real pipeline blocks are extracted, not re-typed; `claude` is a stand-in.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
PIPELINE="$ROOT/scripts/day-open-pipeline.sh"
FILL="$ROOT/scripts/day-open-llm-fill.py"
CLI_MODULE="$ROOT/scripts/lib/claude_cli.py"

PY=$("$ROOT/scripts/lib/find-python3.sh" 2>/dev/null) || { echo "SKIP: no python3 with PyYAML"; exit 0; }

fail=0
ok()  { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=$((fail + 1)); }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: expected '$2', got '$3'"; fi; }
has() { case "$2" in *"$3"*) ok "$1" ;; *) bad "$1: no '$3' in: $2" ;; esac; }
lacks() { case "$2" in *"$3"*) bad "$1: unexpected '$3'" ;; *) ok "$1" ;; esac; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/iwe-issue-1478.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home"
mkdir -p "$HOME/.secrets" "$TMP/bin" "$TMP/ws"
unset CLAUDE_CODE_OAUTH_TOKEN CLAUDE_CLI_PATH IWE_RUNTIME CAP_EXTRA_DIRS HOMEBREW_PREFIX
FIXTURE_LOGIN=fixture-1478

# --- stand-in claude: records how it was called, answers as FAKE_MODE says
FAKE="$TMP/bin/claude"
cat > "$FAKE" <<'STUB'
#!/usr/bin/env bash
{
  echo "args:$*"
  echo "cwd_files:$(ls -A | wc -l | tr -d ' ')"
  echo "base:${ANTHROPIC_BASE_URL:-none} key:${ANTHROPIC_API_KEY:-none} auth:${ANTHROPIC_AUTH_TOKEN:-none} headers:${ANTHROPIC_CUSTOM_HEADERS:-none} nested:${CLAUDECODE:-none} cloud:${CLAUDE_CODE_USE_BEDROCK:-none}"
  echo "login:${CLAUDE_CODE_OAUTH_TOKEN:-none}"
} >> "$FAKE_LOG"
cat > "$FAKE_LOG.prompt"
case "${FAKE_MODE:-ok}" in
  ok)      echo '{"is_error":false,"result":"Готовый текст раздела"}' ;;
  badauth) echo '{"is_error":true,"result":"Invalid bearer token"}'; exit 1 ;;
  soft)    echo '{"is_error":true,"subtype":"error_during_execution"}' ;;
  empty)   echo '{"is_error":false,"result":"  "}' ;;
  garbage) echo 'unknown option --tools' >&2; exit 1 ;;
  leak)    echo "bad login ${CLAUDE_CODE_OAUTH_TOKEN:-none} $(printf 'x%.0s' {1..900})" >&2; exit 1 ;;
  slow)    exec sleep 20 ;;
esac
STUB
chmod +x "$FAKE"
export FAKE_LOG="$TMP/fake.log"

ask() { # <mode> [timeout] -> answer or the error text
    FAKE_MODE="$1" "$PY" - "$ROOT/scripts/lib" "$FAKE" "${2:-20}" <<'PYEOF' 2>&1
import sys
sys.path.insert(0, sys.argv[1])
import claude_cli
try:
    print("ANSWER", claude_cli.ask("вопрос", claude_cli.ClaudeCli(sys.argv[2], "haiku"), int(sys.argv[3])))
except claude_cli.ClaudeCliError as exc:
    print("ERROR", exc)
PYEOF
}

echo "== 1: one call"
printf '%s\n' "$FIXTURE_LOGIN" > "$HOME/.secrets/claude_code_oauth_token"
: > "$FAKE_LOG"
OUT=$(ANTHROPIC_BASE_URL=http://gw.invalid ANTHROPIC_API_KEY=k ANTHROPIC_AUTH_TOKEN=a ANTHROPIC_CUSTOM_HEADERS=h CLAUDECODE=1 CLAUDE_CODE_USE_BEDROCK=1 ask ok)
LOG=$(cat "$FAKE_LOG")
check "answer text is returned" "ANSWER Готовый текст раздела" "$OUT"
check "prompt goes through stdin" "вопрос" "$(cat "$FAKE_LOG.prompt")"
has "tools and settings are off" "$LOG" "--tools  --strict-mcp-config --setting-sources  --disable-slash-commands"
has "the session is not saved" "$LOG" "--no-session-persistence"
has "the task is set by its own system prompt" "$LOG" "--system-prompt Ты заполняешь один раздел плана дня"
has "model is passed" "$LOG" "--model haiku"
has "gateway, API key and nesting mark are dropped" "$LOG" "base:none key:none auth:none headers:none nested:none cloud:none"
has "working directory is empty" "$LOG" "cwd_files:0"
has "login is read from the raw file" "$LOG" "login:$FIXTURE_LOGIN"

rm "$HOME/.secrets/claude_code_oauth_token"
{
    printf 'export %s="old"\r\n' CLAUDE_CODE_OAUTH_TOKEN
    printf '%s="%s" # note\r\n' CLAUDE_CODE_OAUTH_TOKEN "$FIXTURE_LOGIN"
} > "$HOME/.secrets/claude-subscription"
: > "$FAKE_LOG"; ask ok >/dev/null
check "login is read from the KEY=value file (last line, quotes, CRLF)" "login:$FIXTURE_LOGIN" "$(grep '^login:' "$FAKE_LOG")"
printf '%s=\nOTHER_SETTING=neighbour\n' CLAUDE_CODE_OAUTH_TOKEN > "$HOME/.secrets/claude-subscription"
: > "$FAKE_LOG"; ask ok >/dev/null
check "an empty value never takes the next line of the file" "login:none" "$(grep '^login:' "$FAKE_LOG")"
: > "$FAKE_LOG"; CLAUDE_CODE_OAUTH_TOKEN=from-env ask ok >/dev/null
has "an explicit login in the environment wins" "$(cat "$FAKE_LOG")" "login:from-env"
rm "$HOME/.secrets/claude-subscription"
: > "$FAKE_LOG"; ask ok >/dev/null
has "without login files the CLI uses its own login" "$(cat "$FAKE_LOG")" "login:none"

echo "== 2: failures of one call"
has "bad login names the reason" "$(ask badauth)" "ERROR claude вернул ошибку (код 1): Invalid bearer token"
has "is_error with exit 0 is a failure" "$(ask soft)" "ERROR claude вернул ошибку (код 0): error_during_execution"
has "empty answer is a failure" "$(ask empty)" "ERROR claude вернул пустой ответ"
has "output that is not JSON is a failure" "$(ask garbage)" "без ответа: unknown option --tools"
OUT=$(CLAUDE_CODE_OAUTH_TOKEN="$FIXTURE_LOGIN" ask leak)
has "the login is cut out of the CLI's own error text" "$OUT" "bad login ***"
if [ "${#OUT}" -lt 420 ]; then ok "a long error text is cut"; else bad "error text is ${#OUT} characters long"; fi
has "a hung CLI is stopped" "$(ask slow 1)" "ERROR claude не ответил за 1 с"

echo "== 3: the pipeline picks the way to the model"
awk '/^SUBSCRIPTION_CLI=""$/ { on = 1 } on { print } on && /^}$/ { exit }' "$PIPELINE" > "$TMP/select.sh"
awk '/^if \[ -n "\$LLM_PROXY_URL" \] \|\| ! select_subscription_model; then$/ { on = 1 } on { print } /^fi  # gateway path$/ { exit }' "$PIPELINE" > "$TMP/step2.sh"
grep -q 'select_subscription_model()' "$TMP/select.sh" && grep -q '^fi  # gateway path$' "$TMP/step2.sh" \
    || { bad "could not extract the pipeline blocks (markers moved?)"; echo "Result: $fail FAIL"; exit 1; }

step2() { # <params lines> <gateway> <PATH> [VAR=value ...]; prints output, ends with rc=<exit code>
    local params="$1" gateway="$2" path="$3"; shift 3
    printf '%s\n' "$params" > "$TMP/ws/params.yaml"
    [ -n "${KEEP_RECORD:-}" ] || rm -rf "$TMP/ws/.iwe-runtime"
    : > "$FAKE_LOG"
    env "$@" LLM_PROXY_URL="$gateway" SCRIPT_HOME="$ROOT/scripts" IWE="$TMP/ws" PROXY_IS_LOCAL=false \
        TEST_PATH="$path" "$BASH" -c '
        set -uo pipefail
        PATH="$TEST_PATH"
        abort() { echo "ABORT $1"; exit "${2:-1}"; }
        tg_notify() { :; }
        curl() { case "$*" in *http_code*) printf 200 ;; *) echo ok ;; esac; }
        . "$1"; . "$2"
        echo "CHOSEN cli=${SUBSCRIPTION_CLI:-none} model=${SUBSCRIPTION_MODEL:-none}"
    ' _ "$TMP/select.sh" "$TMP/step2.sh" 2>&1
    echo "rc=$?"
}
runs() { grep -c '^args:' "$FAKE_LOG" || true; }
WITH_CLI="$TMP/bin:$PATH"

OUT=$(step2 "" "" "$WITH_CLI")
has "no key: exit 9 as before" "$OUT" "rc=9"
check "no key: claude is not started" "0" "$(runs)"
OUT=$(step2 "day_open_subscription: false" "" "$WITH_CLI")
has "false: exit 9 as before" "$OUT" "rc=9"
OUT=$(step2 'day_open_subscription: "true"' "" "$WITH_CLI")
has "a quoted value does not switch it on" "$OUT" "rc=9"
has "a quoted value is reported" "$OUT" "day_open_subscription «\"true\"» неизвестно"
OUT=$(step2 "day_open_subscription: true  # мой выбор" "" "$WITH_CLI")
has "true: the subscription is chosen" "$OUT" "CHOSEN cli=$FAKE model=sonnet"
check "true: exactly one probe call" "1" "$(runs)"
OUT=$(step2 $'day_open_subscription: true\nscheduler_model_day_plan: claude-haiku-4-5' "" "$WITH_CLI")
has "the day-plan model key is respected" "$OUT" "model=claude-haiku-4-5"
OUT=$(step2 $'day_open_subscription: true\nscheduler_model_day_plan:' "" "$WITH_CLI")
has "an empty model key stops the run" "$OUT" "rc=12"
OUT=$(step2 "day_open_subscription: true" "https://gateway.example" "$WITH_CLI")
has "a configured gateway wins" "$OUT" "CHOSEN cli=none"
check "a configured gateway: claude is not started" "0" "$(runs)"
OUT=$(step2 "day_open_subscription: true" "" "$WITH_CLI" FAKE_MODE=badauth)
has "dead login: exit 12" "$OUT" "rc=12"
has "dead login: the reason and the command are named" "$OUT" "Invalid bearer token). Проверьте вход: bash \$IWE_TEMPLATE/roles/extractor/scripts/connect.sh"
mkdir -p "$TMP/elsewhere" && cp "$FAKE" "$TMP/elsewhere/claude"
OUT=$(step2 "day_open_subscription: true" "" "$WITH_CLI" CLAUDE_CLI_PATH="$TMP/elsewhere/claude")
has "the path handed over by the strategist comes first" "$OUT" "CHOSEN cli=$TMP/elsewhere/claude"
mkdir -p "$TMP/ws/rel" && cp "$FAKE" "$TMP/ws/rel/claude"
OUT=$(cd "$TMP/ws" && step2 "day_open_subscription: true" "" "$WITH_CLI" CLAUDE_CLI_PATH=rel/claude)
has "a relative path is not used" "$OUT" "CHOSEN cli=$FAKE"
has "the strategist hands its path over" "$(grep 'bash "$DAY_OPEN_PIPELINE"' "$ROOT/roles/strategist/scripts/strategist.sh")" 'CLAUDE_CLI_PATH="$CLAUDE_PATH"'
# A PATH with only the tools these blocks need, so that a real claude cannot be found.
mkdir -p "$TMP/tools"
for tool in bash env grep head sed python3 dirname cat; do ln -sf "$(type -P "$tool")" "$TMP/tools/$tool"; done
mkdir -p "$TMP/ws/.iwe-runtime/state/capabilities"
printf 'status: present\nvalue: %s\n' "$TMP/elsewhere/claude" > "$TMP/ws/.iwe-runtime/state/capabilities/claude_cli"
OUT=$(KEEP_RECORD=1 step2 "day_open_subscription: true" "" "$TMP/tools")
has "a short scheduler PATH: the path recorded at install is used" "$OUT" "CHOSEN cli=$TMP/elsewhere/claude"
if [ -x /usr/local/bin/claude ] || [ -x /usr/bin/claude ] || [ -x /bin/claude ] || [ -x /snap/bin/claude ]; then
    echo "SKIP: a system-wide claude is installed, its absence cannot be staged"
else
    OUT=$(step2 "day_open_subscription: true" "" "$TMP/tools" CLAUDE_CLI_PATH='{{CLAUDE_PATH}}')
    has "no CLI: exit 12" "$OUT" "rc=12"
    has "no CLI: said plainly" "$OUT" "программа claude не найдена"
fi
if diff <(sed 2d "$ROOT/seed/strategy/scripts/lib/iwe-capabilities.sh") "$ROOT/scripts/lib/iwe-capabilities.sh" >/dev/null; then
    ok "the installed copy of the program record is the same"
else
    bad "seed/strategy/scripts/lib/iwe-capabilities.sh differs from scripts/lib/"
fi

echo "== 4: the plan itself"
awk '/^  if \[ -n "\$SUBSCRIPTION_CLI" \]; then$/ { on = 1 } on { print } on && /FILL_EXIT=\$\?$/ { exit }' "$PIPELINE" > "$TMP/step4.sh"
step4() { # <cli> <gateway> -> the arguments the real step 4 gives the filler
    env SUBSCRIPTION_CLI="$1" SUBSCRIPTION_MODEL=haiku LLM_PROXY_URL="$2" LLM_PROXY_SECRET=s FILL_ERR_TMP="$TMP/err" "$BASH" -c '
        _RESOLVED_PYTHON3=echo SCRIPT_HOME=x DAYPLAN_PATH=p WEEKPLAN_PATH=w WP_REGISTRY=r DS_STRATEGY=d CP_PROFILE=c CALENDAR_OUT=o
        . "$1"' _ "$TMP/step4.sh"
}
OUT=$(step4 /x/claude "")
has "step 4 hands the subscription to the filler" "$OUT" "--claude-cli /x/claude --claude-model haiku"
lacks "step 4 gives no gateway along with it" "$OUT" "--proxy-url"
has "step 4 with a gateway is as before" "$(step4 "" https://gw.example)" "--proxy-url https://gw.example --proxy-secret s"
printf '# Plan\n' > "$TMP/week.md"; printf '# Registry\n' > "$TMP/reg.md"; mkdir -p "$TMP/inbox"
fill() { # <mode> -> exit code; plan in $TMP/plan.md
    printf '# DayPlan\n\n<details>\n<summary><b>Заметки</b></summary>\n\n<!-- PENDING: notes -->\n\n</details>\n' > "$TMP/plan.md"
    FAKE_MODE="$1" LLM_PROXY_URL=http://127.0.0.1:9 "$PY" "$FILL" --scaffold "$TMP/plan.md" --weekplan "$TMP/week.md" \
        --wp-registry "$TMP/reg.md" --wp-dir "$TMP/inbox" --out "$TMP/plan.md" \
        --claude-cli "$FAKE" --claude-model haiku > "$TMP/fill.out" 2>&1
    echo $?
}
check "a section is filled" "0" "$(fill ok)"
PLAN=$(cat "$TMP/plan.md")
has "the answer is in the plan" "$PLAN" "Готовый текст раздела"
has "the section title is kept" "$PLAN" "<summary><b>Заметки</b></summary>"
lacks "no marker is left" "$PLAN" "<!-- PENDING"
printf '%s\n' "$FIXTURE_LOGIN" > "$HOME/.secrets/claude_code_oauth_token"
check "a failed section: partial result, exit 2" "2" "$(fill leak)"
has "a failed section keeps its marker" "$(cat "$TMP/plan.md")" "<!-- PENDING: notes -->"
lacks "the login is not in the output" "$(cat "$TMP/fill.out")" "$FIXTURE_LOGIN"

echo "== 5: the alarm names the reason"
alarm() {
    DATE=2026-12-26 DAY_OPEN_FAILED_REASON=pipeline-failed DAY_OPEN_FAILED_RC="$1" "$BASH" -c '
        eval "$(sed -n "/^build_day_open_failed_message()/,/^}/p" "$1")"; build_day_open_failed_message' _ \
        "$ROOT/roles/synchronizer/scripts/templates/strategist.sh"
}
has "exit 12 says the subscription did not work" "$(alarm 12)" "через подписку Claude включён (day_open_subscription), но не сработал"
lacks "another code does not blame the subscription" "$(alarm 1)" "подписк"

"$PY" "$CLI_MODULE" --check --cli "$TMP/bin/none" >/dev/null 2>&1
check "--check fails without the program" "1" "$?"

echo "Result: $fail FAIL"
[ "$fail" -eq 0 ]
