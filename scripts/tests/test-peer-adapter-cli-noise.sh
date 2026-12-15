#!/usr/bin/env bash
# Regression test for two peer-adapter defects found on tsekh-1 12.12 (WP-524,
# inbox item 3):
#   1. kimi-code echoes its UserPromptSubmit hook output as a separate assistant
#      message before the reply; the adapter must drop exactly that message and
#      keep a genuine reply that merely starts with "<Word> hook".
#   2. codex exec failures used to surface only as cli_exit=1; the adapter must
#      print the API error fields, never the CLI stderr itself (it echoes the prompt).
# Fake CLIs stand in for kimi and codex, so no network or quota is needed.
#
# Usage: bash scripts/tests/test-peer-adapter-cli-noise.sh
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KIMI_ADAPTER="${KIMI_ADAPTER:-$REPO_ROOT/scripts/kimi-peer-adapter.sh}"
CODEX_ADAPTER="${CODEX_ADAPTER:-$REPO_ROOT/scripts/codex-peer-adapter.sh}"

ROOT=$(mktemp -d)
trap 'rm -rf "$ROOT"' EXIT
# Keep the adapters off the real home: no real CLI config, status registry or
# lock state is read or written, and the ChatGPT app's codex is never picked.
export HOME="$ROOT/home" IWE_CHATGPT_APP_CODEX="$ROOT/no-chatgpt-app/codex"
mkdir -p "$HOME"
PASS=0
FAIL=0
ok()  { echo "  ✅ $1"; PASS=$((PASS+1)); }
bad() { echo "  ❌ $1 — получили: ${2:-}"; FAIL=$((FAIL+1)); }

PROMPT_MARKER='SECRET-PROMPT-MARKER-524'
REPLY=$'---\nagent: test\n---\nответ'

# --- codex -------------------------------------------------------------------

# Fake codex: echoes the prompt into stderr like the real CLI, then prints the
# lines from $FAKE_CODEX_STDERR and fails.
cat > "$ROOT/fake-codex" <<'EOF'
#!/bin/bash
printf 'user\n' >&2
cat >&2
[ -f "$FAKE_CODEX_STDERR" ] && cat "$FAKE_CODEX_STDERR" >&2
exit 1
EOF
chmod +x "$ROOT/fake-codex"

run_codex() {  # $1 = file with extra stderr lines (may not exist)
  printf '%s\n' "$PROMPT_MARKER" | \
    FAKE_CODEX_STDERR="$1" CODEX_BIN="$ROOT/fake-codex" IWE_PEER_PLAIN=1 \
    IWE_TEMPLATE="$REPO_ROOT" \
    bash "$CODEX_ADAPTER" >/dev/null 2>"$ROOT/codex.err"
  CODEX_RC=$?
  CODEX_ERR=$(cat "$ROOT/codex.err")
}

printf '%s\n' \
  'ERROR: {"type":"error","status":400,"error":{"code":"model_not_found","subreason":"model_not_in_accessible_catalog","message":"line one\nline two"}}' \
  'ERROR: {"type":"error","status":400,"error":{"code":"model_not_found","subreason":"model_not_in_accessible_catalog","message":"line one\nline two"}}' \
  > "$ROOT/api-error.txt"
run_codex "$ROOT/api-error.txt"
[ "$CODEX_RC" -eq 1 ] && ok "codex: отказ CLI → код 1" || bad "codex: отказ CLI → код 1" "$CODEX_RC"
n=$(printf '%s\n' "$CODEX_ERR" | grep -c '^CODEX_API_ERROR: status=400 code=model_not_found subreason=model_not_in_accessible_catalog')
[ "$n" -eq 1 ] && ok "codex: причина отказа выведена один раз (дубль убран)" || bad "codex: причина отказа один раз" "$n"
printf '%s\n' "$CODEX_ERR" | grep -q "message='line one\\\\nline two'" \
  && ok "codex: перевод строки в сообщении не разрывает строку причины" \
  || bad "codex: перевод строки в сообщении" "$CODEX_ERR"
printf '%s\n' "$CODEX_ERR" | grep -q "$PROMPT_MARKER" \
  && bad "codex: текст запроса не утекает в stderr" "$CODEX_ERR" \
  || ok "codex: текст запроса не утекает в stderr"

run_codex "$ROOT/does-not-exist"
printf '%s\n' "$CODEX_ERR" | grep -q '^CODEX_API_ERROR: none recorded in CLI stderr$' \
  && ok "codex: без записей об ошибке — явная строка «none recorded»" \
  || bad "codex: без записей об ошибке" "$CODEX_ERR"

printf '%s\n' 'ERROR: {broken json' 'ERROR: {"type":"warning"}' > "$ROOT/junk.txt"
run_codex "$ROOT/junk.txt"
printf '%s\n' "$CODEX_ERR" | grep -q '^CODEX_API_ERROR: none recorded in CLI stderr$' \
  && ok "codex: битый JSON и не-ошибки не выдаются за причину" \
  || bad "codex: битый JSON и не-ошибки" "$CODEX_ERR"

# Default model refused for this login -> one retry with the fallback model, but
# only when the fallback is in the CLI's accessible-model cache (WP-524, 13.12).
cat > "$ROOT/fake-codex-model" <<'EOF'
#!/bin/bash
out=""; model=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    -m) model="$2"; shift 2 ;;
    *) shift ;;
  esac
done
cat > /dev/null
echo "call model=${model:-default}" >> "$FAKE_CODEX_LOG"
case "${FAKE_MODE:-}" in
  sleep) sleep 10; exit 1 ;;
  other400) echo 'ERROR: {"type":"error","status":400,"error":{"code":"bad_request","subreason":"other","message":"x"}}' >&2; exit 1 ;;
  multi) echo 'ERROR: {"type":"error","status":400,"error":{"code":"model_not_found","subreason":"model_not_in_accessible_catalog","message":"m"}}' >&2
         echo 'ERROR: {"type":"error","status":400,"error":{"code":"other","subreason":"x","message":"later"}}' >&2
         [ "$model" = "gpt-5.6-sol" ] || exit 1 ;;
  refuse_then_sleep) if [ -z "$model" ]; then echo 'ERROR: {"type":"error","status":400,"error":{"code":"model_not_found","subreason":"model_not_in_accessible_catalog","message":"m"}}' >&2; exit 1; fi; sleep 40; exit 1 ;;
  always_refuse) echo 'ERROR: {"type":"error","status":400,"error":{"code":"model_not_found","subreason":"model_not_in_accessible_catalog","message":"not supported"}}' >&2; exit 1 ;;
  # codex-cli 0.169 prints the same refusal as a plain line, without the JSON record.
  plain_refusal) if [ "$model" != "gpt-5.6-sol" ]; then echo "ERROR: The 'gpt-6.3-astra' model is not supported when using Codex with a ChatGPT account." >&2; exit 1; fi ;;
  # Lines that only resemble the refusal (indented, with a tail, another error): no retry.
  near_refusal) echo "  ERROR: The 'x' model is not supported when using Codex with a ChatGPT account." >&2
                echo "ERROR: The 'x' model is not supported when using Codex with a ChatGPT account. PROMPT_TAIL" >&2
                echo "ERROR: unauthorized" >&2; exit 1 ;;
esac
if [ "$model" = "gpt-5.6-sol" ]; then
  printf -- '---\nagent: codex\n---\nответ\n' > "$out"
  exit 0
fi
echo 'ERROR: {"type":"error","status":400,"error":{"code":"model_not_found","subreason":"model_not_in_accessible_catalog","message":"not supported"}}' >&2
exit 1
EOF
chmod +x "$ROOT/fake-codex-model"
mkdir -p "$ROOT/codex-home-ok" "$ROOT/codex-home-empty"
echo '{"models": [{"slug": "gpt-5.6-sol"}]}' > "$ROOT/codex-home-ok/models_cache.json"
echo '{"models": [{"slug": "gpt-5.6-luna"}]}' > "$ROOT/codex-home-empty/models_cache.json"
run_codex_model() {  # $1 = CODEX_HOME, $2 = FAKE_MODE, rest = adapter args
  local home="$1" mode="${2:-}"
  shift; [ $# -gt 0 ] && shift
  : > "$ROOT/codex-calls.log"
  printf '%s\n' "$PROMPT_MARKER" | \
    FAKE_MODE="$mode" FAKE_CODEX_LOG="$ROOT/codex-calls.log" CODEX_HOME="$home" CODEX_BIN="$ROOT/fake-codex-model" \
    IWE_PEER_PLAIN=1 CODEX_PEER_TIMEOUT_SEC=3 IWE_TEMPLATE="$REPO_ROOT" \
    bash "$CODEX_ADAPTER" "$@" >"$ROOT/codex.out" 2>"$ROOT/codex.err"
  CODEX_RC=$?
}
run_codex_model "$ROOT/codex-home-ok"
if [ "$CODEX_RC" -eq 0 ] && grep -q 'ответ' "$ROOT/codex.out" \
   && [ "$(tr '\n' '|' < "$ROOT/codex-calls.log")" = "call model=default|call model=gpt-5.6-sol|" ] \
   && grep -q '^WARN: Codex default model is not available' "$ROOT/codex.err"; then
  ok "codex: модель по умолчанию недоступна — один повтор с запасной, ответ получен, предупреждение есть"
else
  bad "codex: повтор с запасной моделью" "rc=$CODEX_RC calls=$(tr '\n' '|' < "$ROOT/codex-calls.log") err=$(tail -2 "$ROOT/codex.err" | tr '\n' '|')"
fi
run_codex_model "$ROOT/codex-home-ok" plain_refusal
if [ "$CODEX_RC" -eq 0 ] && grep -q 'ответ' "$ROOT/codex.out" \
   && [ "$(tr '\n' '|' < "$ROOT/codex-calls.log")" = "call model=default|call model=gpt-5.6-sol|" ] \
   && grep -q '^WARN: Codex default model is not available' "$ROOT/codex.err"; then
  ok "codex: отказ по модели обычной строкой — тоже один повтор с запасной"
else
  bad "codex: отказ по модели обычной строкой" "rc=$CODEX_RC calls=$(tr '\n' '|' < "$ROOT/codex-calls.log") err=$(tail -2 "$ROOT/codex.err" | tr '\n' '|')"
fi
run_codex_model "$ROOT/codex-home-ok" near_refusal
if [ "$CODEX_RC" -eq 1 ] && [ "$(grep -c '' "$ROOT/codex-calls.log")" -eq 1 ] \
   && ! grep -q 'PROMPT_TAIL' "$ROOT/codex.err"; then
  ok "codex: строки, лишь похожие на отказ, — повтора нет и наружу не выходят"
else
  bad "codex: ложное срабатывание на похожей строке" "rc=$CODEX_RC calls=$(tr '\n' '|' < "$ROOT/codex-calls.log") err=$(tail -3 "$ROOT/codex.err" | tr '\n' '|')"
fi
run_codex_model "$ROOT/codex-home-empty"
if [ "$CODEX_RC" -eq 1 ] && [ "$(grep -c '' "$ROOT/codex-calls.log")" -eq 1 ]; then
  ok "codex: запасной модели нет в списке доступных — повтора нет, отказ"
else
  bad "codex: без запасной модели в списке" "rc=$CODEX_RC calls=$(tr '\n' '|' < "$ROOT/codex-calls.log")"
fi

run_codex_model "$ROOT/codex-home-ok" multi
[ "$CODEX_RC" -eq 0 ] && [ "$(grep -c '' "$ROOT/codex-calls.log")" -eq 2 ] \
  && ok "codex: нужная ошибка не последняя среди записей — повтор всё равно состоялся" \
  || bad "codex: несколько записей об ошибке" "rc=$CODEX_RC calls=$(tr '\n' '|' < "$ROOT/codex-calls.log")"
run_codex_model "$ROOT/codex-home-ok" refuse_then_sleep
if [ "$CODEX_RC" -eq 1 ] && grep -q 'timed out' "$ROOT/codex.err" \
   && grep -q '^first attempt (default model): CODEX_API_ERROR: status=400 code=model_not_found' "$ROOT/codex.err"; then
  ok "codex: повтор оборвался по сроку — исходная причина всё равно напечатана"
else
  bad "codex: повтор по сроку" "rc=$CODEX_RC err=$(tail -3 "$ROOT/codex.err" | tr '\n' '|')"
fi
one_call() { [ "$(grep -c '' "$ROOT/codex-calls.log")" -eq 1 ]; }
run_codex_model "$ROOT/codex-home-ok" "" --model gpt-6.2-sol
[ "$CODEX_RC" -eq 1 ] && one_call && ok "codex: модель задана явно — повтора нет" \
  || bad "codex: явная модель" "rc=$CODEX_RC calls=$(tr '\n' '|' < "$ROOT/codex-calls.log")"
run_codex_model "$ROOT/codex-home-ok" sleep
[ "$CODEX_RC" -eq 1 ] && one_call && grep -q 'timed out' "$ROOT/codex.err" && ok "codex: обрыв по сроку — повтора нет" \
  || bad "codex: обрыв по сроку" "rc=$CODEX_RC calls=$(tr '\n' '|' < "$ROOT/codex-calls.log")"
run_codex_model "$ROOT/codex-home-ok" other400
[ "$CODEX_RC" -eq 1 ] && one_call && ok "codex: другая ошибка 400 — повтора нет" \
  || bad "codex: другая ошибка" "rc=$CODEX_RC calls=$(tr '\n' '|' < "$ROOT/codex-calls.log")"
run_codex_model "$ROOT/codex-home-ok" always_refuse
if [ "$CODEX_RC" -eq 1 ] && [ "$(grep -c '' "$ROOT/codex-calls.log")" -eq 2 ] \
   && grep -q '^first attempt (default model): CODEX_API_ERROR: status=400 code=model_not_found' "$ROOT/codex.err"; then
  ok "codex: повтор тоже отказал — исходная причина сохранена"
else
  bad "codex: исходная причина при неудачном повторе" "rc=$CODEX_RC err=$(tail -3 "$ROOT/codex.err" | tr '\n' '|')"
fi

# --- kimi --------------------------------------------------------------------

# Fake kimi: answers --help/--version for the adapter's probes and, for a prompt
# call, prints the stream-json lines from $FAKE_KIMI_STREAM.
cat > "$ROOT/fake-kimi" <<'EOF'
#!/bin/bash
for arg in "$@"; do
  case "$arg" in
    --help|-h) echo "Usage: kimi [OPTIONS] -p, --prompt TEXT --output-format TEXT --agent-file PATH"; exit 0 ;;
    --version|-V) echo "kimi, version 0.99.0"; exit 0 ;;
  esac
done
printf '%s\n' "$*" > "${FAKE_KIMI_ARGS:-/dev/null}"
cat "$FAKE_KIMI_STREAM"
EOF
chmod +x "$ROOT/fake-kimi"

# The Kimi adapter shares one OAuth lock per computer and refuses every call
# until a one-time cutover; give the test its own lock root and do it there.
export IWE_PEER_LOCK_DIR="$ROOT/kimi-locks"
IWE_OAUTH_CUTOVER_QUIESCED=1 KIMI_BIN="$ROOT/fake-kimi" \
  bash "$KIMI_ADAPTER" --cutover-oauth-lineage-v4 >"$ROOT/kimi-cutover.out" 2>&1
KIMI_RC=$?
[ "$KIMI_RC" -eq 0 ] && [ -L "$IWE_PEER_LOCK_DIR/kimi-oauth-refresh.lockdir" ] \
  && ok "kimi: разовый переход замка OAuth в отдельном каталоге теста" \
  || bad "kimi: переход замка OAuth" "rc=$KIMI_RC $(tail -2 "$ROOT/kimi-cutover.out" | tr '\n' '|')"

stream_line() {  # $1 = assistant text
  python3 -c 'import json,sys; print(json.dumps({"role": "assistant", "content": sys.argv[1]}, ensure_ascii=False))' "$1"
}

run_kimi() {  # $1 = stream file, $2 = IWE_PEER_PLAIN (default 0)
  printf '%s\n' "$PROMPT_MARKER" | \
    FAKE_KIMI_STREAM="$1" KIMI_BIN="$ROOT/fake-kimi" IWE_PEER_PLAIN="${2:-0}" \
    IWE_TEMPLATE="$REPO_ROOT" \
    bash "$KIMI_ADAPTER" >"$ROOT/kimi.out" 2>"$ROOT/kimi.err"
  KIMI_RC=$?
}

{ stream_line $'UserPromptSubmit hook\n\nГлавное правило стиля...'; stream_line "$REPLY"; } > "$ROOT/echo.jsonl"
run_kimi "$ROOT/echo.jsonl"
if [ "$KIMI_RC" -eq 0 ] && [ "$(head -1 "$ROOT/kimi.out")" = "---" ] && ! grep -q 'UserPromptSubmit' "$ROOT/kimi.out"; then
  ok "kimi: эхо обработчика отброшено, реплика проходит проверку формата"
else
  bad "kimi: эхо обработчика" "rc=$KIMI_RC out=$(head -3 "$ROOT/kimi.out" | tr '\n' '|') err=$(tail -3 "$ROOT/kimi.err" | tr '\n' '|')"
fi
grep -q '^DIAGNOSTIC: dropped 1 kimi hook-output message' "$ROOT/kimi.err" \
  && ok "kimi: о сброшенном эхе есть строка в stderr" \
  || bad "kimi: строка о сброшенном эхе" "$(tail -3 "$ROOT/kimi.err" | tr '\n' '|')"

# Plain mode switches the frontmatter gate off, so the only thing between the
# parser and stdout is the hook-echo filter: the text must come back byte-exact.
LOOKALIKE=$'Something hook\nи дальше настоящий ответ без шапки'
stream_line "$LOOKALIKE" > "$ROOT/lookalike.jsonl"
run_kimi "$ROOT/lookalike.jsonl" 1
if [ "$KIMI_RC" -eq 0 ] && [ "$(cat "$ROOT/kimi.out")" = "$LOOKALIKE" ]; then
  ok "kimi: ответ, похожий на эхо другого события, сохранён дословно"
else
  bad "kimi: похожий ответ" "rc=$KIMI_RC out=$(tr '\n' '|' < "$ROOT/kimi.out")"
fi
grep -q 'dropped' "$ROOT/kimi.err" \
  && bad "kimi: похожий ответ не считается эхом" "$(grep dropped "$ROOT/kimi.err")" \
  || ok "kimi: похожий ответ не считается эхом"

{ echo '42'; echo '[1, 2]'; stream_line "$REPLY"; } > "$ROOT/nondict.jsonl"
run_kimi "$ROOT/nondict.jsonl"
[ "$KIMI_RC" -eq 0 ] && [ "$(head -1 "$ROOT/kimi.out")" = "---" ] \
  && ok "kimi: строки потока, которые не объекты, не роняют разбор" \
  || bad "kimi: не-объекты в потоке" "rc=$KIMI_RC err=$(tail -3 "$ROOT/kimi.err" | tr '\n' '|')"

# A tool event in a tool-less peer call: the whole reply is refused, its text
# never reaches stdout (WP-524, review 15.08).
{ python3 -c 'import json; print(json.dumps({"role": "assistant", "content": [{"type": "tool_use", "name": "shell"}]}))'
  stream_line "$REPLY"; } > "$ROOT/tool.jsonl"
run_kimi "$ROOT/tool.jsonl"
if [ "$KIMI_RC" -eq 1 ] && [ ! -s "$ROOT/kimi.out" ] && grep -q '^TOOL-CALL-REFUSED: 1 tool event' "$ROOT/kimi.err"; then
  ok "kimi: вызов инструмента — ответ отвергнут целиком, в stdout пусто"
else
  bad "kimi: вызов инструмента" "rc=$KIMI_RC out=$(head -2 "$ROOT/kimi.out" | tr '\n' '|') err=$(tail -2 "$ROOT/kimi.err" | tr '\n' '|')"
fi
python3 -c 'import json; print(json.dumps({"role": "tool", "content": "ls output"}))' > "$ROOT/toolrole.jsonl"
stream_line "$REPLY" >> "$ROOT/toolrole.jsonl"
run_kimi "$ROOT/toolrole.jsonl"
[ "$KIMI_RC" -eq 1 ] && [ ! -s "$ROOT/kimi.out" ] \
  && ok "kimi: событие с ролью tool тоже отвергает ответ" \
  || bad "kimi: событие с ролью tool" "rc=$KIMI_RC"


{ python3 -c 'import json; print(json.dumps({"role": "assistant", "content": "", "tool_calls": [{"id": "1"}]}))'
  stream_line "$REPLY"; } > "$ROOT/toolcalls.jsonl"
run_kimi "$ROOT/toolcalls.jsonl"
[ "$KIMI_RC" -eq 1 ] && [ ! -s "$ROOT/kimi.out" ] \
  && ok "kimi: tool_calls в корне события отвергает ответ" \
  || bad "kimi: tool_calls в корне" "rc=$KIMI_RC"
{ python3 -c 'import json; print(json.dumps({"role": "assistant", "content": [{"type": "function_call", "name": "x"}]}))'
  stream_line "$REPLY"; } > "$ROOT/funccall.jsonl"
run_kimi "$ROOT/funccall.jsonl"
[ "$KIMI_RC" -eq 1 ] && [ ! -s "$ROOT/kimi.out" ] \
  && ok "kimi: блок function_call отвергает ответ" \
  || bad "kimi: блок function_call" "rc=$KIMI_RC"
{ python3 -c 'import json; print(json.dumps({"role": "assistant", "content": [{"type": "think", "think": "hmm"}, {"type": "text", "text": "---\nagent: test\n---\nответ"}]}))'; } > "$ROOT/think.jsonl"
run_kimi "$ROOT/think.jsonl"
[ "$KIMI_RC" -eq 0 ] && [ "$(head -1 "$ROOT/kimi.out")" = "---" ] \
  && ok "kimi: блок размышления (think) не считается инструментом" \
  || bad "kimi: блок think" "rc=$KIMI_RC err=$(tail -2 "$ROOT/kimi.err" | tr '\n' '|')"

# --diagnose-quota: verdict from the probe's own stream; no agent file passed.
run_kimi_diag() {  # $1 = stream file
  FAKE_KIMI_STREAM="$1" FAKE_KIMI_ARGS="$ROOT/kimi-args.txt" KIMI_BIN="$ROOT/fake-kimi" \
    IWE_TEMPLATE="$REPO_ROOT" \
    bash "$KIMI_ADAPTER" --diagnose-quota </dev/null >"$ROOT/kimi.out" 2>"$ROOT/kimi.err"
  KIMI_RC=$?
}
python3 -c '
import json
print(json.dumps({"role": "meta", "type": "turn.step.retrying", "status_code": 429,
                  "error_name": "APIProviderRateLimitError", "error_message": "429 weekly usage limit"}))' > "$ROOT/diag-quota.jsonl"
run_kimi_diag "$ROOT/diag-quota.jsonl"
if [ "$KIMI_RC" -eq 1 ] && grep -q "^KIMI_QUOTA: exhausted status=429 error=APIProviderRateLimitError message='429 weekly usage limit'" "$ROOT/kimi.err" \
   && ! grep -q -- '--agent-file' "$ROOT/kimi-args.txt"; then
  ok "kimi --diagnose-quota: квота исчерпана — названа причина, файл агента не передан"
else
  bad "kimi --diagnose-quota: квота" "rc=$KIMI_RC err=$(grep KIMI_QUOTA "$ROOT/kimi.err") args=$(cat "$ROOT/kimi-args.txt")"
fi
{ cat "$ROOT/diag-quota.jsonl"; stream_line "ок"; } > "$ROOT/diag-retry-ok.jsonl"
run_kimi_diag "$ROOT/diag-retry-ok.jsonl"
[ "$KIMI_RC" -eq 0 ] && grep -q '^KIMI_QUOTA: ok$' "$ROOT/kimi.err" \
  && ok "kimi --diagnose-quota: 429, потом ответ — квота в порядке" \
  || bad "kimi --diagnose-quota: 429 и ответ" "rc=$KIMI_RC err=$(grep KIMI_QUOTA "$ROOT/kimi.err")"
python3 -c '
import json
print(json.dumps({"role": "meta", "type": "turn.step.retrying", "status_code": 429,
                  "error_name": "APIProviderRateLimitError", "error_message": "429 too many requests, slow down"}))' > "$ROOT/diag-rate.jsonl"
run_kimi_diag "$ROOT/diag-rate.jsonl"
[ "$KIMI_RC" -eq 1 ] && grep -q '^KIMI_QUOTA: rate_limited status=429' "$ROOT/kimi.err" \
  && ok "kimi --diagnose-quota: временный 429 без признака квоты — rate_limited, не exhausted" \
  || bad "kimi --diagnose-quota: временный 429" "rc=$KIMI_RC err=$(grep KIMI_QUOTA "$ROOT/kimi.err")"
python3 -c '
import json
print(json.dumps({"role": "meta", "type": "turn.step.retrying", "status_code": 429,
                  "error_name": "E", "error_message": "Weekly Usage Limit reached"}))' > "$ROOT/diag-upper.jsonl"
run_kimi_diag "$ROOT/diag-upper.jsonl"
grep -q '^KIMI_QUOTA: exhausted' "$ROOT/kimi.err" \
  && ok "kimi --diagnose-quota: «Usage Limit» с заглавными — тоже exhausted" \
  || bad "kimi --diagnose-quota: регистр" "err=$(grep KIMI_QUOTA "$ROOT/kimi.err")"
python3 -c 'import json; print(json.dumps({"role": "assistant", "content": [{"type": "text", "text": "ок"}]}))' > "$ROOT/diag-blocks.jsonl"
run_kimi_diag "$ROOT/diag-blocks.jsonl"
[ "$KIMI_RC" -eq 0 ] && grep -q '^KIMI_QUOTA: ok$' "$ROOT/kimi.err" \
  && ok "kimi --diagnose-quota: ответ блоками текста — тоже ok" \
  || bad "kimi --diagnose-quota: блоки текста" "rc=$KIMI_RC err=$(grep KIMI_QUOTA "$ROOT/kimi.err")"
cat "$ROOT/diag-rate.jsonl" "$ROOT/diag-quota.jsonl" > "$ROOT/diag-rate-then-quota.jsonl"
run_kimi_diag "$ROOT/diag-rate-then-quota.jsonl"
grep -q "^KIMI_QUOTA: exhausted status=429 error=APIProviderRateLimitError message='429 weekly usage limit'" "$ROOT/kimi.err" \
  && ok "kimi --diagnose-quota: сначала временный 429, потом квота — exhausted" \
  || bad "kimi --diagnose-quota: временный, потом квота" "err=$(grep KIMI_QUOTA "$ROOT/kimi.err")"
IWE_PEER_TIMEOUT_SECONDS=45 run_kimi_diag "$ROOT/diag-quota.jsonl"
grep -q '^KIMI_QUOTA_PROBE: deadline=150s' "$ROOT/kimi.err" \
  && ok "kimi --diagnose-quota: внешний срок 45 с не укорачивает пробу (150 с)" \
  || bad "kimi --diagnose-quota: срок пробы" "err=$(grep KIMI_QUOTA_PROBE "$ROOT/kimi.err")"
KIMI_DIAGNOSE_TIMEOUT_SECONDS=30 run_kimi_diag "$ROOT/diag-quota.jsonl"
grep -q '^KIMI_QUOTA_PROBE: deadline=90s' "$ROOT/kimi.err" \
  && ok "kimi --diagnose-quota: собственный срок ниже 90 с поднят до 90" \
  || bad "kimi --diagnose-quota: нижняя граница срока" "err=$(grep KIMI_QUOTA_PROBE "$ROOT/kimi.err")"
{ python3 -c 'import json; print(json.dumps({"role": "assistant", "content": [{"type": "tool_use", "name": "shell"}]}))'; stream_line "ок"; } > "$ROOT/diag-tool.jsonl"
run_kimi_diag "$ROOT/diag-tool.jsonl"
grep -q '^KIMI_QUOTA_PROBE: tool_events=1' "$ROOT/kimi.err" \
  && ok "kimi --diagnose-quota: событие инструмента в пробе посчитано и названо" \
  || bad "kimi --diagnose-quota: события инструментов" "err=$(grep KIMI_QUOTA "$ROOT/kimi.err")"
stream_line "ок" > "$ROOT/diag-ok.jsonl"
run_kimi_diag "$ROOT/diag-ok.jsonl"
[ "$KIMI_RC" -eq 0 ] && grep -q '^KIMI_QUOTA: ok$' "$ROOT/kimi.err" \
  && ok "kimi --diagnose-quota: ответ пришёл — квота в порядке" \
  || bad "kimi --diagnose-quota: ответ" "rc=$KIMI_RC err=$(grep KIMI_QUOTA "$ROOT/kimi.err")"

# Token-guard refusal (exit 77): the guard now streams stdout through, so the
# adapter must still print nothing when the call ends with 77 (Codex, 13.12).
cat > "$ROOT/fake-kimi-77" <<'EOF'
#!/bin/bash
for arg in "$@"; do
  case "$arg" in
    --help|-h) echo "Usage: kimi [OPTIONS] -p, --prompt TEXT --output-format TEXT --agent-file PATH"; exit 0 ;;
    --version|-V) echo "kimi, version 0.99.0"; exit 0 ;;
  esac
done
cat "$FAKE_KIMI_STREAM"
exit 77
EOF
chmod +x "$ROOT/fake-kimi-77"
stream_line "$REPLY" > "$ROOT/ok.jsonl"
printf '%s\n' "$PROMPT_MARKER" | \
  FAKE_KIMI_STREAM="$ROOT/ok.jsonl" KIMI_BIN="$ROOT/fake-kimi-77" IWE_PEER_PLAIN=0 \
  IWE_TEMPLATE="$REPO_ROOT" \
  bash "$KIMI_ADAPTER" >"$ROOT/kimi.out" 2>"$ROOT/kimi.err"
KIMI_RC=$?
if [ "$KIMI_RC" -eq 1 ] && [ ! -s "$ROOT/kimi.out" ] && grep -q 'token guard' "$ROOT/kimi.err"; then
  ok "kimi: отказ ограничителя токенов (77) — валидный ответ не утекает в stdout"
else
  bad "kimi: отказ ограничителя токенов" "rc=$KIMI_RC out=$(head -2 "$ROOT/kimi.out" | tr '\n' '|') err=$(tail -2 "$ROOT/kimi.err" | tr '\n' '|')"
fi

echo
echo "Итог: $PASS прошло, $FAIL не прошло"
[ "$FAIL" -eq 0 ]
