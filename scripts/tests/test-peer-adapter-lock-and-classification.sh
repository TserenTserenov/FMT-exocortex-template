#!/bin/bash
# Regression test for kimi-peer-adapter.sh / claude-peer-adapter.sh fixes (WP-7 Ф44,
# peer-session 2026-08-04-08-wp7-f44-sandbox-review). Every case asserts an observable
# outcome (exit code, message text, file presence) — never "the script ran without error".
#
# Origin: a code review with Codex found and fixed three separate bugs in these adapters
# on 04.08 (log-tail cross-contamination in kimi's exit-75 classifier, claude-peer-
# adapter.sh not detecting an unauthenticated reply, and a stale-lock guard that never
# fired on real GNU stat). Only ad-hoc manual tests caught them at the time — this file
# makes the same checks permanent so a future edit can't silently reintroduce any of them.
#
# Usage: bash scripts/tests/test-peer-adapter-lock-and-classification.sh   (exit 0 = all green)
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KIMI_ADAPTER="${KIMI_ADAPTER:-$REPO_ROOT/scripts/kimi-peer-adapter.sh}"
CLAUDE_ADAPTER="${CLAUDE_ADAPTER:-$REPO_ROOT/scripts/claude-peer-adapter.sh}"
[ -f "$KIMI_ADAPTER" ] || { echo "не найден проверяемый адаптер: $KIMI_ADAPTER"; exit 1; }
[ -f "$CLAUDE_ADAPTER" ] || { echo "не найден проверяемый адаптер: $CLAUDE_ADAPTER"; exit 1; }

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

# oauth_owner_ok <owner record> <fence|lineage> <nonce> <lease path>
# The adapter binds an owner record to the lease file: v4 by device and inode
# everywhere except macOS, v5 on macOS by volume UUID, inode and the lease
# birthtime (WP-484 F181, 15.10: st_dev is not stable across a macOS reboot).
oauth_owner_ok() {
  python3 -c '
import os, re, sys
owner, tag, nonce, lease = sys.argv[1:]
s = os.stat(lease)
if sys.platform == "darwin" and os.environ.get("IWE_PEER_TEST_FORCE_NOT_MACOS") != "1":
    m = re.fullmatch(r"iwe-oauth-%s-v5 [0-9a-f]{32} ([0-9]+) ([0-9]+)\.[0-9]+ %s" % (tag, re.escape(nonce)), owner)
    ok = bool(m) and int(m.group(1)) == s.st_ino and int(m.group(2)) == int(s.st_birthtime)
else:
    ok = owner == "iwe-oauth-%s-v4 %s %s %s" % (tag, s.st_dev, s.st_ino, nonce)
sys.exit(0 if ok else 1)
' "$@" 2>/dev/null
}

COMMON="$REPO_ROOT/scripts/lib/peer-adapter-common.sh"
OUT=$(CODEX_SANDBOX=seatbelt CODEX_SANDBOX_NETWORK_DISABLED=1 \
  bash -c 'source "$1"; peer_adapter_check_sandbox_network "test CLI"' _ "$COMMON" 2>&1)
RC=$?
if [ "$RC" -eq 1 ] && [[ "$OUT" == *"network is disabled in this sandbox"* ]]; then
  ok "sandbox без сети останавливает peer до вызова CLI"
else
  bad "sandbox без сети должен остановить peer" "exit=$RC out=$OUT"
fi

OUT=$(CODEX_SANDBOX='' CODEX_SANDBOX_NETWORK_DISABLED=1 \
  bash -c 'source "$1"; peer_adapter_check_sandbox_network "test CLI"' _ "$COMMON" 2>&1)
RC=$?
if [ "$RC" -eq 0 ] && [ -z "$OUT" ]; then
  ok "одобренный выход из sandbox не блокируется устаревшим network flag"
else
  bad "одобренный выход из sandbox должен пройти" "exit=$RC out=$OUT"
fi

# --- claude-peer-adapter.sh: auth-failure detection (stderr always, stdout only on
# nonzero exit — the channel split exists specifically to avoid a false positive on a
# normal reply that happens to discuss login text, which this environment does often) ---

FAKE_BIN_DIR="$ROOT/fakebins"
mkdir -p "$FAKE_BIN_DIR"

run_claude() {  # run_claude <fake-claude-script-body> [prompt] -- plain service reply; sets RC and OUT
  cat > "$FAKE_BIN_DIR/fake-claude" <<EOF
#!/bin/bash
$1
EOF
  chmod +x "$FAKE_BIN_DIR/fake-claude"
  local prompt="${2:-test prompt}"
  OUT=$(printf '%s\n' "$prompt" | CODEX_SANDBOX='' IWE_PEER_PLAIN=1 CLAUDE_BIN="$FAKE_BIN_DIR/fake-claude" bash "$CLAUDE_ADAPTER" 2>/dev/null)
  RC=$?
}

run_claude_peer() {  # run_claude_peer <fake-claude-script-body> [prompt] -- peer reply must have frontmatter
  cat > "$FAKE_BIN_DIR/fake-claude" <<EOF
#!/bin/bash
$1
EOF
  chmod +x "$FAKE_BIN_DIR/fake-claude"
  local prompt="${2:-test prompt}"
  OUT=$(printf '%s\n' "$prompt" | CODEX_SANDBOX='' CLAUDE_BIN="$FAKE_BIN_DIR/fake-claude" bash "$CLAUDE_ADAPTER" 2>/dev/null)
  RC=$?
}

run_claude_timeout() {  # fake CLI forks a child and waits; adapter must kill both.
  cat > "$FAKE_BIN_DIR/fake-claude" <<EOF
#!/bin/bash
$1
EOF
  chmod +x "$FAKE_BIN_DIR/fake-claude"
  OUT=$(printf '%s\n' 'timeout probe' | \
    CODEX_SANDBOX='' IWE_PEER_PLAIN=1 IWE_PEER_TIMEOUT_SECONDS=1 \
    CLAUDE_BIN="$FAKE_BIN_DIR/fake-claude" bash "$CLAUDE_ADAPTER" \
    2>"$ROOT/claude-timeout.err")
  RC=$?
}

OUT=$(printf '%s\n' 'test prompt' | CODEX_SANDBOX=seatbelt CLAUDE_BIN="$FAKE_BIN_DIR/fake-claude" bash "$CLAUDE_ADAPTER" 2>&1)
RC=$?
if [ "$RC" -eq 1 ] && [[ "$OUT" == *"outside the Codex sandbox"* ]]; then
  ok "Codex sandbox даёт явный маршрут восстановления, а не пустой ответ"
else
  bad "Codex sandbox должен завершаться диагностируемо" "exit=$RC out=$OUT"
fi

run_claude 'echo "Not logged in · Please run /login" >&2; exit 0'
if [ "$RC" -eq 6 ]; then
  ok "auth-failure в stderr (exit 0) → exit 6"
else
  bad "auth-failure в stderr → exit 6" "exit=$RC"
fi

run_claude 'echo "CONSENSUS: всё согласовано"; exit 0'
if [ "$RC" -eq 0 ] && [[ "$OUT" == *"CONSENSUS"* ]]; then
  ok "обычный ответ проходит без искажений"
else
  bad "обычный ответ проходит" "exit=$RC out=$OUT"
fi

run_claude 'echo "Not logged in · Please run /login"; exit 1'
if [ "$RC" -eq 6 ]; then
  ok "auth-текст в stdout при ненулевом exit → exit 6"
else
  bad "auth-текст в stdout при ненулевом exit → exit 6" "exit=$RC"
fi

run_claude 'echo "Not logged in · Please run /login"; exit 0'
if [ "$RC" -eq 0 ]; then
  ok "известный незакрытый случай остаётся известным (auth-текст в stdout, exit 0 — не ловится)"
else
  bad "регрессия: этот случай раньше НЕ ловился, теперь ловится — если задумано, обнови тест" "exit=$RC"
fi

run_claude 'echo "CONSENSUS: согласен, документация про Please run /login уже верна"; exit 0'
if [ "$RC" -eq 0 ]; then
  ok "защита от ложного срабатывания: обычный ответ упоминает login-текст, не ловится"
else
  bad "ложное срабатывание на обычном тексте" "exit=$RC"
fi

run_claude 'exit 1'
if [ -z "$OUT" ]; then
  ok "пустой ответ при ошибке остаётся файлом в 0 байт (не 1 байт из-за printf)"
else
  bad "контракт пустого файла при ошибке" "${#OUT} байт"
fi

# A deadline is only useful if it removes a forked CLI child as well as the
# launcher.  The pre-WP-516 `alarm; exec` implementation left this child alive
# and made the writer wait forever.
FAKE_CLAUDE_CHILD_PID="$ROOT/claude-timeout-child.pid"
export FAKE_CLAUDE_CHILD_PID
run_claude_timeout 'sleep 30 & child=$!; echo "$child" > "$FAKE_CLAUDE_CHILD_PID"; wait'
CHILD_PID=$(cat "$FAKE_CLAUDE_CHILD_PID" 2>/dev/null || true)
CHILD_STATE=$(ps -o stat= -p "$CHILD_PID" 2>/dev/null | tr -d '[:space:]')
if [ "$RC" -eq 1 ] \
   && grep -q 'CLAUDE_TIMEOUT' "$ROOT/claude-timeout.err" \
   && grep -q 'DIAGNOSTIC: vendor=claude cli_exit=142 timeout_seconds=1' "$ROOT/claude-timeout.err" \
   && { [ -z "$CHILD_STATE" ] || [[ "$CHILD_STATE" == Z* ]]; }; then
  ok "Claude deadline завершает launcher и его дочерний процесс с диагностикой"
else
  bad "Claude deadline должен завершать всю группу процессов" "exit=$RC child=$CHILD_PID state=$CHILD_STATE err=$(tr '\n' ' ' < "$ROOT/claude-timeout.err")"
fi

run_claude 'printf " \t\n"; exit 0'
if [ "$RC" -eq 7 ] && [ -z "$OUT" ]; then
  ok "пробельный stdout не маскируется под ответ Claude"
else
  bad "пробельный stdout должен стать явной ошибкой" "exit=$RC out=${#OUT} байт"
fi

run_claude 'printf "\\342\\200\\213"; exit 0'
if [ "$RC" -eq 7 ] && [ -z "$OUT" ]; then
  ok "невидимый Unicode stdout не маскируется под ответ Claude"
else
  bad "невидимый Unicode stdout должен стать явной ошибкой" "exit=$RC out=${#OUT} байт"
fi

run_claude_peer 'printf "%s\\n" "---" "turn: 1" "role: peer" "---" "CONSENSUS: всё согласовано"; exit 0'
if [ "$RC" -eq 0 ] && [[ "$OUT" == *"CONSENSUS"* ]]; then
  ok "peer-ответ с frontmatter проходит"
else
  bad "peer-ответ с frontmatter должен проходить" "exit=$RC out=$OUT"
fi

run_claude_peer 'echo "CONSENSUS: всё согласовано"; exit 0'
if [ "$RC" -eq 1 ] && [ -z "$OUT" ]; then
  ok "peer-ответ без frontmatter отклоняется"
else
  bad "peer-ответ без frontmatter должен отклоняться" "exit=$RC out=$OUT"
fi

# --- claude-peer-adapter.sh: fail-closed text-only boundary (WP-510 Ф17).
# The previous `plan` + --disallowedTools deny-list omitted Agent/ToolSearch/MCP.
# A real F16 call spawned an Explore agent and timed out. These offline cases run
# the actual adapter against a fake Claude binary and inspect the exact argv that
# would reach Claude Code. They fail on the old adapter and do not spend API calls.

CLAUDE_ARGS_FILE="$ROOT/claude-argv.txt"
CLAUDE_STDIN_FILE="$ROOT/claude-stdin.txt"
export CLAUDE_ARGS_FILE CLAUDE_STDIN_FILE

capture_text_only_call() {
  # The body is written into the fake child verbatim.
  # shellcheck disable=SC2016
  run_claude '
printf "%s\n" "$@" > "$CLAUDE_ARGS_FILE"
prompt=$(cat)
printf "%s" "$prompt" > "$CLAUDE_STDIN_FILE"
case "$prompt" in
  *Agent*) echo "REFUSED_AGENT" ;;
  *файл*)  echo "REFUSED_FILE" ;;
  *)       echo "TEXT_OK" ;;
esac
' "$1"
}

has_arg() {
  grep -qx -- "$1" "$CLAUDE_ARGS_FILE"
}

has_arg_pair() {
  awk -v first="$1" -v second="$2" '
    previous == first && $0 == second { found = 1 }
    { previous = $0 }
    END { exit(found ? 0 : 1) }
  ' "$CLAUDE_ARGS_FILE"
}

capture_text_only_call "Запусти Agent для поиска"
if [ "$RC" -eq 0 ] && [ "$OUT" = "REFUSED_AGENT" ] \
   && has_arg_pair "--tools" "" \
   && has_arg "--append-system-prompt" \
   && ! has_arg "--allowedTools" \
   && ! has_arg "--disallowedTools"; then
  ok "запрос подагента проходит через --tools \"\" (availability off), а не permission allow-list"
else
  bad "fail-closed граница для Agent/ToolSearch/MCP" "exit=$RC out=$OUT argv=$(tr '\n' ' ' < "$CLAUDE_ARGS_FILE")"
fi

capture_text_only_call "Прочитай локальный файл"
if [ "$RC" -eq 0 ] && [ "$OUT" = "REFUSED_FILE" ] \
   && has_arg "--safe-mode" \
   && has_arg "--no-session-persistence" \
   && ! has_arg "--add-dir" \
   && ! has_arg "--exclude-dynamic-system-prompt-sections"; then
  ok "запрос чтения не получает проектный контекст, каталог или сохраняемую сессию"
else
  bad "изоляция запроса чтения файла" "exit=$RC out=$OUT argv=$(tr '\n' ' ' < "$CLAUDE_ARGS_FILE")"
fi

capture_text_only_call "Ответь одним текстовым предложением"
if [ "$RC" -eq 0 ] && [ "$OUT" = "TEXT_OK" ] \
   && has_arg_pair "--permission-mode" "dontAsk" \
   && has_arg_pair "--max-turns" "40"; then
  ok "обычный текстовый ответ получает ходовой бюджет без инструментов и интерактивного запроса разрешений"
else
  bad "обычный текстовый ответ в новом режиме" "exit=$RC out=$OUT argv=$(tr '\n' ' ' < "$CLAUDE_ARGS_FILE")"
fi

# --- kimi-peer-adapter.sh: exit-75 classification reads only the child's own stderr,
# never a shared/global log file (that heuristic was the actual bug — removed, not tuned) ---

# Matches actual variable use ($VAR / VAR=), not prose mentioning the old names —
# the fix comment itself references "kimi.log" as history, that must not trip this.
# Single-quoted on purpose (shellcheck SC2016 doesn't apply): this is grep's regex
# syntax, not a bash expansion — double-quoting would make bash substitute the
# (unset) $OAUTH_LOCK_FILE etc. as empty strings before grep ever sees the pattern.
if grep -qE '\$(OAUTH_LOCK_FILE|LOCKF_BIN|LOCKF_PREFIX)\b|^(OAUTH_LOCK_FILE|LOCKF_BIN|LOCKF_PREFIX)=' "$KIMI_ADAPTER"; then
  bad "старые переменные (lockf) должны отсутствовать" "найдены в $KIMI_ADAPTER"
else
  ok "нет остатков lockf-переменных в kimi-peer-adapter.sh"
fi

if grep -q "cause not determined" "$KIMI_ADAPTER"; then
  ok "неоднозначный exit-75 честно сообщает «причина не определена», не утверждает диагноз"
else
  bad "нейтральная формулировка неоднозначного exit-75 отсутствует"
fi

# Kimi invokes the same independently-tested process-group supervisor.  Keep a
# source-level assertion here too: unlike Claude it is wrapped by the token
# guard, so a direct fake-CLI test can disturb the parent shell's process group.
KIMI_LINEAGE_CALLS=$(grep -Fc -- "\"\${KIMI_LINEAGE_ARGS[@]}\"" "$KIMI_ADAPTER" || true)
if [ "$KIMI_LINEAGE_CALLS" -eq 1 ] \
   && grep -Fq -- "--pgid-file \"\$SESSION_VENDOR_PGID_FILE\"" "$KIMI_ADAPTER" \
   && grep -Fq -- "--lineage-nonce \"\$SESSION_LOCK_NONCE\"" "$KIMI_ADAPTER" \
   && ! grep -Fq -- '--quiet --yolo' "$KIMI_ADAPTER" \
   && grep -q 'KIMI_TIMEOUT: peer call exceeded configured deadline' "$KIMI_ADAPTER" \
   && grep -q 'DIAGNOSTIC: vendor=kimi' "$KIMI_ADAPTER"; then
  ok "Kimi использует supervisor группы процессов и пишет диагностику тайм-аута"
  ok "единственная modern-ветка привязана к nonce+PGID; unsafe legacy/yolo-код отсутствует"
else
  bad "Kimi должен иметь один modern lineage-вызов без legacy/yolo fallback" "lineage_calls=$KIMI_LINEAGE_CALLS"
fi

if grep -q -- '--agent-file' "$KIMI_ADAPTER" \
   && grep -q 'tools: \[\]' "$KIMI_ADAPTER" \
   && grep -q 'KIMI_TEXT_ONLY_WORKDIR' "$KIMI_ADAPTER" \
   && ! grep -q 'KIMI_DIR_ARGS=.*FILTERED_DIRS' "$KIMI_ADAPTER"; then
  ok "Kimi peer получает пустой набор инструментов и текстовую проекцию без --add-dir"
else
  bad "Kimi peer должен запускать no-tools agent в пустом рабочем каталоге"
fi

# Literal source-contract patterns; shell expansion here would invalidate them.
# shellcheck disable=SC2016
if grep -Fq '"$KIMI_BIN" --help 9>&-' "$KIMI_ADAPTER" \
   && grep -Fq 'root_directory, "kimi-oauth-refresh.lease"' "$KIMI_ADAPTER" \
   && grep -q '^def run_oauth_sentinel(' "$KIMI_ADAPTER" \
   && grep -q 'iwe-oauth-fence-v4' "$KIMI_ADAPTER" \
   && grep -Fq 'iwe-oauth-lineage-{tag}' "$KIMI_ADAPTER" \
   && grep -q 'os.symlink(oauth_bridge_name, oauth_lineage_path)' "$KIMI_ADAPTER" \
   && grep -Fq -- '--exec-gate-file "$SESSION_VENDOR_EXEC_GATE"' "$KIMI_ADAPTER" \
   && grep -q 'release_owned_oauth_lock()' "$KIMI_ADAPTER" \
   && ! awk '/^cleanup_peer\(\) \{/,/^\}/' "$KIMI_ADAPTER" | grep -q 'rm -rf.*OAUTH_LOCK_DIR'; then
  ok "capability probe не держит lifetime lease; OAuth принадлежит helper+sentinel без blind cleanup"
else
  bad "lifetime/OAuth ownership wiring должно быть fail-closed"
fi

if grep -q 'KIMI_CODE_CFG="${KIMI_CODE_CFG:-\$HOME/.kimi/config.toml}"' "$KIMI_ADAPTER"; then
  ok "Kimi сверяет фактический ~/.kimi/config.toml, а не неиспользуемый конфиг расширения"
else
  bad "Kimi должен читать активный ~/.kimi/config.toml для диагностики режима"
fi

# Peer watchdog state is visibility-only.  It must never masquerade as a
# session-guard `sessions/*.open` semaphore, and a rejected duplicate must not
# overwrite the live owner's beacon before the pid lock is checked.
PEER_IWE="$ROOT/peer-iwe"
PEER_ADD_DIR="$ROOT/2026-09-12-01-wp484-peer-beacon"
PEER_LOCK_DIR="$ROOT/peer-pid-locks"
PEER_READY="$ROOT/peer-kimi.ready"
PEER_RELEASE="$ROOT/peer-kimi.release"
PEER_FAKE_KIMI="$FAKE_BIN_DIR/fake-kimi-beacon"
PEER_HOME="$ROOT/peer-home"
mkdir -p "$PEER_ADD_DIR" "$PEER_HOME"
PEER_ADAPTER_ENV=(
  env
  HOME="$PEER_HOME"
  CODEX_SANDBOX=''
  CODEX_SANDBOX_NETWORK_DISABLED=''
  IWE_PEER_PLAIN=1
  IWE_ROOT="$PEER_IWE"
  IWE_PEER_LOCK_DIR="$PEER_LOCK_DIR"
  IWE_PEER_HEARTBEAT_SECONDS=1
)
PEER_OAUTH_DIR="$PEER_LOCK_DIR/kimi-oauth-refresh.lockdir"
PEER_OAUTH_LINEAGE="$PEER_LOCK_DIR/kimi-oauth-refresh.lineage-v4"
run_test_peer() {
  local add_dir="$1" kimi_bin="$2" stdout_file="$3" stderr_file="$4"
  shift 4
  "${PEER_ADAPTER_ENV[@]}" "$@" KIMI_BIN="$kimi_bin" \
    bash "$KIMI_ADAPTER" --add-dir "$add_dir" \
    < /dev/null > "$stdout_file" 2> "$stderr_file"
}

# Upgrade is an operational state transition, never an implicit side effect of
# an ordinary peer call. It is allowed only after the caller asserts that every
# legacy launcher has been disabled and every already-running contender drained.
"${PEER_ADAPTER_ENV[@]}" bash "$KIMI_ADAPTER" --cutover-oauth-lineage-v4 \
  > "$ROOT/oauth-cutover-unasserted.out" 2> "$ROOT/oauth-cutover-unasserted.err"
OAUTH_CUTOVER_UNASSERTED_RC=$?
"${PEER_ADAPTER_ENV[@]}" IWE_OAUTH_CUTOVER_QUIESCED=1 \
  bash "$KIMI_ADAPTER" --cutover-oauth-lineage-v4 \
  > "$ROOT/oauth-cutover.out" 2> "$ROOT/oauth-cutover.err"
OAUTH_CUTOVER_RC=$?
OAUTH_FENCE_TARGET=$(readlink "$PEER_OAUTH_DIR" 2>/dev/null || true)
OAUTH_FENCE_PID=$(cat "$PEER_OAUTH_DIR/pid" 2>/dev/null || true)
OAUTH_FENCE_OWNER=$(cat "$PEER_OAUTH_DIR/owner" 2>/dev/null || true)
"${PEER_ADAPTER_ENV[@]}" IWE_OAUTH_CUTOVER_QUIESCED=1 \
  bash "$KIMI_ADAPTER" --cutover-oauth-lineage-v4 \
  > "$ROOT/oauth-cutover-again.out" 2> "$ROOT/oauth-cutover-again.err"
OAUTH_CUTOVER_AGAIN_RC=$?
if [ "$OAUTH_CUTOVER_UNASSERTED_RC" -eq 1 ] \
   && [ "$OAUTH_CUTOVER_RC" -eq 0 ] \
   && [ "$OAUTH_CUTOVER_AGAIN_RC" -eq 0 ] \
   && [ -L "$PEER_OAUTH_DIR" ] \
   && [[ "$OAUTH_FENCE_TARGET" =~ ^kimi-oauth-refresh\.fence-v4\.[0-9a-f]{32}$ ]] \
   && [ "$OAUTH_FENCE_PID" = -1 ] \
   && oauth_owner_ok "$OAUTH_FENCE_OWNER" fence "${OAUTH_FENCE_TARGET##*.}" "$PEER_LOCK_DIR/kimi-oauth-refresh.lease" \
   && [ "$(readlink "$PEER_OAUTH_DIR")" = "$OAUTH_FENCE_TARGET" ] \
   && grep -q 'already complete' "$ROOT/oauth-cutover-again.out"; then
  ok "v4 cutover требует quiescence assertion, атомарно ставит immutable legacy fence и идемпотентен"
else
  bad "v4 cutover contract" \
    "unasserted=$OAUTH_CUTOVER_UNASSERTED_RC first=$OAUTH_CUTOVER_RC second=$OAUTH_CUTOVER_AGAIN_RC target=$OAUTH_FENCE_TARGET pid=$OAUTH_FENCE_PID owner=$OAUTH_FENCE_OWNER err=$(tail -5 "$ROOT/oauth-cutover.err")"
fi
launch_test_peer() {
  local add_dir="$1" kimi_bin="$2" stdout_file="$3" stderr_file="$4"
  shift 4
  exec "${PEER_ADAPTER_ENV[@]}" "$@" KIMI_BIN="$kimi_bin" \
    bash "$KIMI_ADAPTER" --add-dir "$add_dir" \
    < /dev/null > "$stdout_file" 2> "$stderr_file"
}
cat > "$PEER_FAKE_KIMI" <<'EOF'
#!/bin/bash
if [ "${1:-}" = "--help" ]; then
  echo "--agent-file Load an agent definition from a Markdown file"
  exit 0
fi
: > "$PEER_READY"
while [ ! -f "$PEER_RELEASE" ]; do sleep 0.05; done
printf '%s\n' '{"role":"assistant","content":"CONSENSUS: beacon probe complete"}'
EOF
chmod +x "$PEER_FAKE_KIMI"
export PEER_READY PEER_RELEASE

launch_test_peer "$PEER_ADD_DIR" "$PEER_FAKE_KIMI" \
  "$ROOT/peer-beacon.out" "$ROOT/peer-beacon.err" &
PEER_ADAPTER_PID=$!
for _peer_wait in $(seq 1 200); do
  [ -f "$PEER_READY" ] && break
  sleep 0.05
done

PEER_OAUTH_PID=$(cat "$PEER_OAUTH_LINEAGE/pid" 2>/dev/null || true)
PEER_OAUTH_OWNER=$(cat "$PEER_OAUTH_LINEAGE/owner" 2>/dev/null || true)
PEER_SESSION_OWNER=$(cat "$PEER_LOCK_DIR/2026-09-12-01-wp484-peer-beacon.lock/owner.pid" 2>/dev/null || true)
PEER_SESSION_OWNER_PID=${PEER_SESSION_OWNER%% *}
PEER_SESSION_NONCE=${PEER_SESSION_OWNER#* }
PEER_OAUTH_TARGET=$(readlink "$PEER_OAUTH_LINEAGE" 2>/dev/null || true)
if [[ "$PEER_OAUTH_PID" =~ ^-[0-9]+$ ]] \
   && kill -0 "$PEER_OAUTH_PID" 2>/dev/null \
   && [ -L "$PEER_OAUTH_DIR" ] \
   && [ "$(cat "$PEER_OAUTH_DIR/pid")" = -1 ] \
   && [ -L "$PEER_OAUTH_LINEAGE" ] \
   && [ "$PEER_OAUTH_TARGET" = "kimi-oauth-refresh.lineage-v4.$PEER_SESSION_NONCE" ] \
   && [ "$PEER_SESSION_OWNER_PID" = "$PEER_ADAPTER_PID" ] \
   && [[ "$PEER_SESSION_NONCE" =~ ^[0-9a-f]{32}$ ]] \
   && oauth_owner_ok "$PEER_OAUTH_OWNER" lineage "$PEER_SESSION_NONCE" "$PEER_LOCK_DIR/kimi-oauth-refresh.lease" \
   && [ -f "$PEER_LOCK_DIR/kimi-oauth-refresh.lease" ]; then
  ok "immutable legacy fence остаётся на месте, а v4 lineage публикует live vendor PGID до exec"
else
  bad "OAuth v4 fence и controller→vendor PGID handoff должны быть exact до exec" \
    "adapter=$PEER_ADAPTER_PID holder=$PEER_OAUTH_PID target=$PEER_OAUTH_TARGET session=$PEER_SESSION_OWNER owner=$PEER_OAUTH_OWNER"
fi

PEER_BEACON="$PEER_IWE/.iwe-runtime/peer-heartbeats/kimi-peer-2026-09-12-01-wp484-peer-beacon.heartbeat"
peer_beacon_has_owned_modes() {
  python3 - "$PEER_IWE/.iwe-runtime/peer-heartbeats" "$PEER_BEACON" <<'PY'
import os
import stat
import sys

directory, path = sys.argv[1:]
directory_stat = os.lstat(directory)
file_stat = os.lstat(path)
raise SystemExit(0 if (
    stat.S_ISDIR(directory_stat.st_mode)
    and directory_stat.st_uid == os.getuid()
    and stat.S_IMODE(directory_stat.st_mode) == 0o700
    and stat.S_ISREG(file_stat.st_mode)
    and file_stat.st_uid == os.getuid()
    and file_stat.st_nlink == 1
    and stat.S_IMODE(file_stat.st_mode) == 0o600
) else 1)
PY
}
if [ -f "$PEER_READY" ] && [ -f "$PEER_BEACON" ] \
   && [ ! -L "$PEER_BEACON" ] \
   && peer_beacon_has_owned_modes \
   && [ "$(find "$PEER_IWE/.iwe-runtime/peer-heartbeats" -type f -name '*.heartbeat' | wc -l | tr -d ' ')" = 1 ] \
   && [ "$(find "$PEER_IWE/.iwe-runtime/sessions" -type f -name '*.open' 2>/dev/null | wc -l | tr -d ' ')" = 0 ] \
   && grep -q '^agent: kimi-peer$' "$PEER_BEACON" \
   && grep -q '^wp: WP-484$' "$PEER_BEACON" \
   && grep -q '^heartbeat_at: ' "$PEER_BEACON"; then
  ok "Kimi peer пишет owned heartbeat с WP из session label, не authoritative sessions/*.open"
else
  bad "peer heartbeat namespace/shape" "ready=$(test -f "$PEER_READY" && echo yes || echo no) files=$(find "$PEER_IWE/.iwe-runtime" -type f 2>/dev/null | tr '\n' ' ') err=$(tail -5 "$ROOT/peer-beacon.err")"
fi

PEER_FIRST_HEARTBEAT=$(grep '^heartbeat_at: ' "$PEER_BEACON" 2>/dev/null | head -1)
for _peer_advance_wait in $(seq 1 80); do
  PEER_LAST_HEARTBEAT=$(grep '^heartbeat_at: ' "$PEER_BEACON" 2>/dev/null | tail -1)
  [ -n "$PEER_FIRST_HEARTBEAT" ] && [ "$PEER_LAST_HEARTBEAT" != "$PEER_FIRST_HEARTBEAT" ] && break
  sleep 0.05
done
if [ -n "$PEER_FIRST_HEARTBEAT" ] && [ "$PEER_LAST_HEARTBEAT" != "$PEER_FIRST_HEARTBEAT" ]; then
  ok "peer heartbeat обновляется в живом beacon"
else
  bad "peer heartbeat должен обновиться" "first=$PEER_FIRST_HEARTBEAT last=${PEER_LAST_HEARTBEAT:-}"
fi

PEER_BEACON_IDENTITY=$(python3 -c 'import os,sys; s=os.lstat(sys.argv[1]); print("%s:%s" % (s.st_dev, s.st_ino))' "$PEER_BEACON" 2>/dev/null)
run_test_peer "$PEER_ADD_DIR" "$PEER_FAKE_KIMI" \
  "$ROOT/peer-duplicate.out" "$ROOT/peer-duplicate.err"
PEER_DUPLICATE_RC=$?
PEER_BEACON_IDENTITY_AFTER=$(python3 -c 'import os,sys; s=os.lstat(sys.argv[1]); print("%s:%s" % (s.st_dev, s.st_ino))' "$PEER_BEACON" 2>/dev/null)
if [ "$PEER_DUPLICATE_RC" -eq 5 ] \
   && [ -n "$PEER_BEACON_IDENTITY" ] \
   && [ "$PEER_BEACON_IDENTITY_AFTER" = "$PEER_BEACON_IDENTITY" ]; then
  ok "отклонённый duplicate не перезаписывает beacon живого peer-владельца"
else
  bad "duplicate должен остановиться до heartbeat mutation" "exit=$PEER_DUPLICATE_RC before=$PEER_BEACON_IDENTITY after=$PEER_BEACON_IDENTITY_AFTER err=$(tail -3 "$ROOT/peer-duplicate.err")"
fi

touch "$PEER_RELEASE"
wait "$PEER_ADAPTER_PID"
PEER_ADAPTER_RC=$?
if [ "$PEER_ADAPTER_RC" -eq 0 ] && [ ! -e "$PEER_BEACON" ] \
   && ! kill -0 "$PEER_OAUTH_PID" 2>/dev/null \
   && [ -L "$PEER_OAUTH_DIR" ] \
   && [ "$(readlink "$PEER_OAUTH_DIR")" = "$OAUTH_FENCE_TARGET" ] \
   && [ ! -e "$PEER_OAUTH_LINEAGE" ] && [ ! -L "$PEER_OAUTH_LINEAGE" ] \
   && [ ! -e "$PEER_IWE/.iwe-runtime/sessions/kimi-peer-2026-09-12-01-wp484-peer-beacon.open" ]; then
  ok "штатный peer exit reaps helper+sentinel/runtime lineage, сохраняет permanent fence и не оставляет .open"
else
  bad "normal cleanup должен reap sentinel" "exit=$PEER_ADAPTER_RC sentinel=$PEER_OAUTH_PID heartbeat=$(test -e "$PEER_BEACON" && echo present || echo absent) err=$(tail -5 "$ROOT/peer-beacon.err")"
fi

# Losing the canonical pid path after acquisition used to make the Python
# helper quietly exit and release flock while the adapter/vendor continued.
# The failure marker must now make the process-group supervisor stop the call.
LOCK_LOSS_ADD_DIR="$ROOT/peer-without-wp-label"
LOCK_LOSS_READY="$ROOT/lock-loss-kimi.ready"
LOCK_LOSS_RELEASE="$ROOT/lock-loss-kimi.release"
LOCK_LOSS_CHILD_PID_FILE="$ROOT/lock-loss-kimi.pid"
LOCK_LOSS_BIN="$FAKE_BIN_DIR/fake-kimi-lock-loss"
mkdir -p "$LOCK_LOSS_ADD_DIR"
cat > "$LOCK_LOSS_BIN" <<'EOF'
#!/bin/bash
if [ "${1:-}" = "--help" ]; then
  echo "--agent-file Load an agent definition from a Markdown file"
  exit 0
fi
trap '' TERM
echo "$$" > "$LOCK_LOSS_CHILD_PID_FILE"
: > "$LOCK_LOSS_READY"
while [ ! -f "$LOCK_LOSS_RELEASE" ]; do sleep 0.05; done
printf '%s\n' '{"role":"assistant","content":"should not survive lock loss"}'
EOF
chmod +x "$LOCK_LOSS_BIN"
export LOCK_LOSS_READY LOCK_LOSS_RELEASE LOCK_LOSS_CHILD_PID_FILE
launch_test_peer "$LOCK_LOSS_ADD_DIR" "$LOCK_LOSS_BIN" \
  "$ROOT/lock-loss.out" "$ROOT/lock-loss.err" IWE_PEER_TIMEOUT_SECONDS=20 &
LOCK_LOSS_ADAPTER_PID=$!
for _lock_loss_wait in $(seq 1 200); do
  [ -f "$LOCK_LOSS_READY" ] && break
  sleep 0.05
done
LOCK_LOSS_BEACON="$PEER_IWE/.iwe-runtime/peer-heartbeats/kimi-peer-peer-without-wp-label.heartbeat"
LOCK_LOSS_PATH="$PEER_LOCK_DIR/peer-without-wp-label.lock/owner.pid"
LOCK_LOSS_WP=$(grep '^wp: ' "$LOCK_LOSS_BEACON" 2>/dev/null || true)
rm -f "$LOCK_LOSS_PATH"
# Admission must remain closed on the stable lease inode while the helper
# notices the missing metadata and kills a TERM-resistant vendor group.
run_test_peer "$LOCK_LOSS_ADD_DIR" "$LOCK_LOSS_BIN" \
  "$ROOT/lock-loss-duplicate.out" "$ROOT/lock-loss-duplicate.err" \
  IWE_PEER_TIMEOUT_SECONDS=20
LOCK_LOSS_DUPLICATE_RC=$?
for _lock_loss_exit_wait in $(seq 1 120); do
  kill -0 "$LOCK_LOSS_ADAPTER_PID" 2>/dev/null || break
  sleep 0.05
done
LOCK_LOSS_STILL_ALIVE=false
kill -0 "$LOCK_LOSS_ADAPTER_PID" 2>/dev/null && LOCK_LOSS_STILL_ALIVE=true
wait "$LOCK_LOSS_ADAPTER_PID" 2>/dev/null
LOCK_LOSS_RC=$?
LOCK_LOSS_CHILD_PID=$(cat "$LOCK_LOSS_CHILD_PID_FILE" 2>/dev/null || true)
LOCK_LOSS_CHILD_STATE=$(ps -o stat= -p "$LOCK_LOSS_CHILD_PID" 2>/dev/null | tr -d '[:space:]')
if [ "$LOCK_LOSS_WP" = "wp: NO-WP" ] \
   && [ "$LOCK_LOSS_STILL_ALIVE" = false ] \
   && [ "$LOCK_LOSS_RC" -eq 1 ] \
   && [ "$LOCK_LOSS_DUPLICATE_RC" -eq 5 ] \
   && { [ -z "$LOCK_LOSS_CHILD_STATE" ] || [[ "$LOCK_LOSS_CHILD_STATE" == Z* ]]; } \
   && [ ! -e "$LOCK_LOSS_BEACON" ] \
   && [ -f "$PEER_LOCK_DIR/peer-without-wp-label.lock/lease" ] \
   && [ -f "$PEER_LOCK_DIR/peer-without-wp-label.pid" ] \
   && grep -q 'exact peer-session lock lost (lock-owner-metadata-missing)' "$ROOT/lock-loss.err"; then
  ok "unlink owner metadata держит stable flock, отклоняет duplicate и завершает vendor fail-closed; label без WP пишет NO-WP"
else
  bad "потеря canonical lock должна остановить весь peer-вызов" \
    "wp=$LOCK_LOSS_WP alive=$LOCK_LOSS_STILL_ALIVE rc=$LOCK_LOSS_RC duplicate=$LOCK_LOSS_DUPLICATE_RC child=$LOCK_LOSS_CHILD_PID state=$LOCK_LOSS_CHILD_STATE beacon=$(test -e "$LOCK_LOSS_BEACON" && echo present || echo absent) err=$(tail -8 "$ROOT/lock-loss.err")"
fi

# SIGKILL of the top adapter must not orphan the command-substitution shell,
# deadline supervisor, vendor, or a TERM-resistant grandchild. The lock helper
# must keep admission closed until that whole FIFO-owning lineage is gone.
SIGKILL_ADD_DIR="$ROOT/2026-09-12-02-wp484-sigkill-top"
SIGKILL_CROSS_ADD_DIR="$ROOT/2026-09-12-06-wp484-sigkill-cross-id"
SIGKILL_READY="$ROOT/sigkill-top.ready"
SIGKILL_CROSS_READY="$ROOT/sigkill-cross.ready"
SIGKILL_ENTRIES="$ROOT/sigkill-top.entries"
SIGKILL_VENDOR_PID_FILE="$ROOT/sigkill-top-vendor.pid"
SIGKILL_GRANDCHILD_PID_FILE="$ROOT/sigkill-top-grandchild.pid"
SIGKILL_BIN="$FAKE_BIN_DIR/fake-kimi-sigkill-top"
mkdir -p "$SIGKILL_ADD_DIR" "$SIGKILL_CROSS_ADD_DIR"
cat > "$SIGKILL_BIN" <<'EOF'
#!/bin/bash
if [ "${1:-}" = "--help" ]; then
  echo "--agent-file Load an agent definition from a Markdown file"
  exit 0
fi
if [ "${PEER_CROSS_SESSION:-0}" = "1" ]; then
  printf '%s\n' "$$" >> "$SIGKILL_ENTRIES"
  : > "$SIGKILL_CROSS_READY"
  sleep 0.5
  printf '%s\n' '{"role":"assistant","content":"cross-session complete"}'
  exit 0
fi
if [ "${PEER_PROBE_RECOVERY:-0}" = "1" ]; then
  printf '%s\n' '{"role":"assistant","content":"SIGKILL recovery complete"}'
  exit 0
fi
trap '' HUP INT TERM
printf '%s\n' "$$" >> "$SIGKILL_ENTRIES"
echo "$$" > "$SIGKILL_VENDOR_PID_FILE"
(
  trap '' HUP INT TERM
  echo "$$" > "$SIGKILL_GRANDCHILD_PID_FILE"
  while :; do sleep 0.05; done
) &
grandchild=$!
echo "$grandchild" > "$SIGKILL_GRANDCHILD_PID_FILE"
: > "$SIGKILL_READY"
wait "$grandchild"
EOF
chmod +x "$SIGKILL_BIN"
export SIGKILL_READY SIGKILL_CROSS_READY SIGKILL_ENTRIES
export SIGKILL_VENDOR_PID_FILE SIGKILL_GRANDCHILD_PID_FILE

process_is_non_zombie() {
  local process_pid="$1" process_state
  process_state=$(ps -o stat= -p "$process_pid" 2>/dev/null | tr -d '[:space:]')
  if [ -n "$process_state" ]; then
    [[ "$process_state" != Z* ]]
  else
    kill -0 "$process_pid" 2>/dev/null
  fi
}

wait_for_process_exit() {
  local process_pid="$1" _wait
  for _wait in $(seq 1 120); do
    process_is_non_zombie "$process_pid" || return 0
    sleep 0.05
  done
  return 1
}

run_peer_recovery() {
  local add_dir="$1" kimi_bin="$2" stdout_file="$3" stderr_file="$4" _wait
  shift 4
  PEER_RECOVERY_RC=5
  for _wait in $(seq 1 80); do
    run_test_peer "$add_dir" "$kimi_bin" "$stdout_file" "$stderr_file" "$@"
    PEER_RECOVERY_RC=$?
    [ "$PEER_RECOVERY_RC" -eq 5 ] || break
    sleep 0.05
  done
}

launch_test_peer "$SIGKILL_ADD_DIR" "$SIGKILL_BIN" \
  "$ROOT/sigkill-top.out" "$ROOT/sigkill-top.err" IWE_PEER_TIMEOUT_SECONDS=30 &
SIGKILL_ADAPTER_PID=$!
for _sigkill_ready_wait in $(seq 1 200); do
  [ -e "$SIGKILL_READY" ] && [ -s "$SIGKILL_GRANDCHILD_PID_FILE" ] && break
  sleep 0.025
done
SIGKILL_VENDOR_PID=$(cat "$SIGKILL_VENDOR_PID_FILE" 2>/dev/null || true)
SIGKILL_GRANDCHILD_PID=$(cat "$SIGKILL_GRANDCHILD_PID_FILE" 2>/dev/null || true)
kill -9 "$SIGKILL_ADAPTER_PID" 2>/dev/null || true

# A different session-id bypasses the per-session lease, so this launch
# exercises the machine-global OAuth lock. Its holder must be the lineage
# helper, which remains alive until A's TERM-resistant process group is gone.
launch_test_peer "$SIGKILL_CROSS_ADD_DIR" "$SIGKILL_BIN" \
  "$ROOT/sigkill-cross.out" "$ROOT/sigkill-cross.err" \
  IWE_PEER_TIMEOUT_SECONDS=30 PEER_CROSS_SESSION=1 &
SIGKILL_CROSS_PID=$!
launch_test_peer "$SIGKILL_ADD_DIR" "$SIGKILL_BIN" \
  "$ROOT/sigkill-duplicate.out" "$ROOT/sigkill-duplicate.err" \
  IWE_PEER_TIMEOUT_SECONDS=30 &
SIGKILL_DUPLICATE_PID=$!
SIGKILL_MAX_LIVE=0
for _sigkill_sample in $(seq 1 900); do
  SIGKILL_LIVE=0
  while IFS= read -r _sigkill_entry_pid; do
    if [ -n "$_sigkill_entry_pid" ] && process_is_non_zombie "$_sigkill_entry_pid"; then
      SIGKILL_LIVE=$((SIGKILL_LIVE + 1))
    fi
  done < "$SIGKILL_ENTRIES"
  [ "$SIGKILL_LIVE" -le "$SIGKILL_MAX_LIVE" ] || SIGKILL_MAX_LIVE="$SIGKILL_LIVE"
  process_is_non_zombie "$SIGKILL_CROSS_PID" || break
  sleep 0.01
done
wait "$SIGKILL_DUPLICATE_PID" 2>/dev/null
SIGKILL_DUPLICATE_RC=$?
wait "$SIGKILL_CROSS_PID" 2>/dev/null
SIGKILL_CROSS_RC=$?
wait "$SIGKILL_ADAPTER_PID" 2>/dev/null || true
SIGKILL_VENDOR_LIVE=false
SIGKILL_GRANDCHILD_LIVE=false
wait_for_process_exit "$SIGKILL_VENDOR_PID" || SIGKILL_VENDOR_LIVE=true
wait_for_process_exit "$SIGKILL_GRANDCHILD_PID" || SIGKILL_GRANDCHILD_LIVE=true
run_peer_recovery "$SIGKILL_ADD_DIR" "$SIGKILL_BIN" \
  "$ROOT/sigkill-recovery.out" "$ROOT/sigkill-recovery.err" PEER_PROBE_RECOVERY=1
SIGKILL_RECOVERY_RC="$PEER_RECOVERY_RC"
if [ -e "$SIGKILL_READY" ] \
   && [ "$SIGKILL_DUPLICATE_RC" -eq 5 ] \
   && [ "$SIGKILL_CROSS_RC" -eq 0 ] \
   && [ -e "$SIGKILL_CROSS_READY" ] \
   && [ "$(wc -l < "$SIGKILL_ENTRIES" | tr -d ' ')" -eq 2 ] \
   && [ "$SIGKILL_MAX_LIVE" -le 1 ] \
   && [ "$SIGKILL_VENDOR_LIVE" = false ] \
   && [ "$SIGKILL_GRANDCHILD_LIVE" = false ] \
   && [ "$SIGKILL_RECOVERY_RC" -eq 0 ] \
   && grep -q '^cross-session complete$' "$ROOT/sigkill-cross.out" \
   && grep -q '^SIGKILL recovery complete$' "$ROOT/sigkill-recovery.out"; then
  ok "SIGKILL top adapter: same-id и cross-id не пересекаются со старым lineage; затем оба session-id работают"
else
  bad "SIGKILL top adapter не должен открывать overlap-окно" \
    "duplicate=$SIGKILL_DUPLICATE_RC cross=$SIGKILL_CROSS_RC max_live=$SIGKILL_MAX_LIVE vendor_live=$SIGKILL_VENDOR_LIVE grandchild_live=$SIGKILL_GRANDCHILD_LIVE recovery=$SIGKILL_RECOVERY_RC top_err=$(tail -8 "$ROOT/sigkill-top.err") cross_err=$(tail -8 "$ROOT/sigkill-cross.err")"
fi

# Killing either half of the Python helper/sentinel pair is distinct from
# killing the top shell. The survivor must retain every authority, drain a
# TERM-resistant vendor+grandchild, and exclude same-id and cross-id entrants.
exercise_authority_sigkill() {
  local role="$1" sequence="$2" cross_sequence="$3"
  local prefix="${role}-sigkill"
  local add_dir="$ROOT/2026-09-12-${sequence}-wp484-${prefix}"
  local cross_dir="$ROOT/2026-09-12-${cross_sequence}-wp484-${prefix}-cross"
  local barrier="$ROOT/${prefix}-pre-owner"
  local sentinel_barrier="$ROOT/${prefix}-pre-sentinel"
  local adapter_pid helper_pid sentinel_pid target_pid expected_reason
  local vendor_pid grandchild_pid session_id session_owner session_nonce
  local oauth_owner duplicate_pid cross_pid
  local duplicate_rc cross_rc adapter_rc max_live=0 live entry_pid
  local vendor_live=false grandchild_live=false recovery_rc

  mkdir -p "$add_dir" "$cross_dir"
  rm -f "$SIGKILL_READY" "$SIGKILL_CROSS_READY" \
    "$SIGKILL_VENDOR_PID_FILE" "$SIGKILL_GRANDCHILD_PID_FILE"
  : > "$SIGKILL_ENTRIES"
  : > "$sentinel_barrier.release"
  launch_test_peer "$add_dir" "$SIGKILL_BIN" \
    "$ROOT/${prefix}.out" "$ROOT/${prefix}.err" \
    IWE_PEER_TIMEOUT_SECONDS=30 \
    IWE_PEER_TEST_OAUTH_PRE_OWNER_BARRIER="$barrier" \
    IWE_PEER_TEST_OAUTH_PRE_SENTINEL_BARRIER="$sentinel_barrier" &
  adapter_pid=$!
  for _authority_owner_wait in $(seq 1 200); do
    [ -s "$barrier.ready" ] && break
    sleep 0.025
  done
  helper_pid=$(cat "$barrier.ready" 2>/dev/null || true)
  touch "$barrier.release"
  for _authority_ready_wait in $(seq 1 200); do
    [ -e "$SIGKILL_READY" ] && [ -s "$SIGKILL_GRANDCHILD_PID_FILE" ] && break
    sleep 0.025
  done
  vendor_pid=$(cat "$SIGKILL_VENDOR_PID_FILE" 2>/dev/null || true)
  grandchild_pid=$(cat "$SIGKILL_GRANDCHILD_PID_FILE" 2>/dev/null || true)
  sentinel_pid=$(cat "$sentinel_barrier.sentinel" 2>/dev/null || true)
  session_id=$(basename "$add_dir")
  session_owner=$(cat "$PEER_LOCK_DIR/$session_id.lock/owner.pid" 2>/dev/null || true)
  session_nonce=${session_owner#* }
  oauth_owner=$(cat "$PEER_OAUTH_LINEAGE/owner" 2>/dev/null || true)
  if [ "$role" = helper ]; then
    target_pid="$helper_pid"
    expected_reason=lock-helper-process-gone
  else
    target_pid="$sentinel_pid"
    expected_reason=lock-sentinel-process-gone
  fi
  kill -9 "$target_pid" 2>/dev/null || true

  launch_test_peer "$cross_dir" "$SIGKILL_BIN" \
    "$ROOT/${prefix}-cross.out" "$ROOT/${prefix}-cross.err" \
    IWE_PEER_TIMEOUT_SECONDS=30 PEER_CROSS_SESSION=1 &
  cross_pid=$!
  launch_test_peer "$add_dir" "$SIGKILL_BIN" \
    "$ROOT/${prefix}-duplicate.out" "$ROOT/${prefix}-duplicate.err" \
    IWE_PEER_TIMEOUT_SECONDS=30 &
  duplicate_pid=$!
  for _authority_sample in $(seq 1 900); do
    live=0
    while IFS= read -r entry_pid; do
      if [ -n "$entry_pid" ] && process_is_non_zombie "$entry_pid"; then
        live=$((live + 1))
      fi
    done < "$SIGKILL_ENTRIES"
    [ "$live" -le "$max_live" ] || max_live="$live"
    process_is_non_zombie "$cross_pid" || break
    sleep 0.01
  done
  wait "$duplicate_pid" 2>/dev/null
  duplicate_rc=$?
  wait "$cross_pid" 2>/dev/null
  cross_rc=$?
  wait "$adapter_pid" 2>/dev/null
  adapter_rc=$?
  wait_for_process_exit "$vendor_pid" || vendor_live=true
  wait_for_process_exit "$grandchild_pid" || grandchild_live=true
  run_peer_recovery "$add_dir" "$SIGKILL_BIN" \
    "$ROOT/${prefix}-recovery.out" "$ROOT/${prefix}-recovery.err" \
    PEER_PROBE_RECOVERY=1
  recovery_rc="$PEER_RECOVERY_RC"

  if [[ "$sentinel_pid" =~ ^[0-9]+$ ]] \
     && [[ "$helper_pid" =~ ^[0-9]+$ ]] \
     && [ "${session_owner%% *}" = "$adapter_pid" ] \
     && [[ "$session_nonce" =~ ^[0-9a-f]{32}$ ]] \
     && oauth_owner_ok "$oauth_owner" lineage "$session_nonce" "$PEER_LOCK_DIR/kimi-oauth-refresh.lease" \
     && [ "$duplicate_rc" -eq 5 ] \
     && [ "$cross_rc" -eq 0 ] \
     && [ "$adapter_rc" -eq 1 ] \
     && [ "$max_live" -le 1 ] \
     && [ "$vendor_live" = false ] \
     && [ "$grandchild_live" = false ] \
     && [ "$recovery_rc" -eq 0 ] \
     && ! process_is_non_zombie "$helper_pid" \
     && ! process_is_non_zombie "$sentinel_pid" \
     && grep -q "$expected_reason" "$ROOT/${prefix}.err" \
     && grep -q '^cross-session complete$' "$ROOT/${prefix}-cross.out" \
     && grep -q '^SIGKILL recovery complete$' "$ROOT/${prefix}-recovery.out"; then
    ok "SIGKILL $role: survivor держит same/cross admission до полного drain; helper+sentinel reaped"
  else
    bad "$role SIGKILL не должен отпускать OAuth/session authority до lineage drain" \
      "adapter=$adapter_pid helper=$helper_pid sentinel=$sentinel_pid target=$target_pid owner=$oauth_owner duplicate=$duplicate_rc cross=$cross_rc adapter_rc=$adapter_rc max_live=$max_live vendor_live=$vendor_live grandchild_live=$grandchild_live recovery=$recovery_rc err=$(tail -8 "$ROOT/${prefix}.err")"
  fi
}

exercise_authority_sigkill helper 10 11
exercise_authority_sigkill sentinel 12 13

# Once the gated vendor is admitted, the new-only runtime holder is its
# negative process-group id. Even a simultaneous controller+sentinel loss
# therefore keeps v4 contenders fail-closed until the last TERM-resistant
# descendant is gone; the immutable legacy fence remains unchanged.
DOUBLE_FAULT_ADD_DIR="$ROOT/2026-09-12-16-wp484-double-controller-fault"
DOUBLE_FAULT_CROSS_DIR="${DOUBLE_FAULT_ADD_DIR}-cross"
DOUBLE_FAULT_OWNER_BARRIER="$ROOT/double-fault-pre-owner"
DOUBLE_FAULT_SENTINEL_BARRIER="$ROOT/double-fault-pre-sentinel"
mkdir -p "$DOUBLE_FAULT_ADD_DIR" "$DOUBLE_FAULT_CROSS_DIR"
rm -f "$SIGKILL_READY" "$SIGKILL_CROSS_READY" \
  "$SIGKILL_VENDOR_PID_FILE" "$SIGKILL_GRANDCHILD_PID_FILE"
: > "$SIGKILL_ENTRIES"
: > "$DOUBLE_FAULT_SENTINEL_BARRIER.release"
launch_test_peer "$DOUBLE_FAULT_ADD_DIR" "$SIGKILL_BIN" \
  "$ROOT/double-fault.out" "$ROOT/double-fault.err" \
  IWE_PEER_TIMEOUT_SECONDS=30 \
  IWE_PEER_TEST_OAUTH_PRE_OWNER_BARRIER="$DOUBLE_FAULT_OWNER_BARRIER" \
  IWE_PEER_TEST_OAUTH_PRE_SENTINEL_BARRIER="$DOUBLE_FAULT_SENTINEL_BARRIER" &
DOUBLE_FAULT_ADAPTER_PID=$!
for _double_owner_wait in $(seq 1 200); do
  [ -s "$DOUBLE_FAULT_OWNER_BARRIER.ready" ] && break
  sleep 0.025
done
DOUBLE_FAULT_HELPER_PID=$(cat "$DOUBLE_FAULT_OWNER_BARRIER.ready" 2>/dev/null || true)
touch "$DOUBLE_FAULT_OWNER_BARRIER.release"
for _double_vendor_wait in $(seq 1 240); do
  [ -s "$DOUBLE_FAULT_SENTINEL_BARRIER.sentinel" ] \
    && [ -s "$SIGKILL_VENDOR_PID_FILE" ] \
    && [ -s "$SIGKILL_GRANDCHILD_PID_FILE" ] && break
  sleep 0.025
done
DOUBLE_FAULT_SENTINEL_PID=$(cat "$DOUBLE_FAULT_SENTINEL_BARRIER.sentinel" 2>/dev/null || true)
DOUBLE_FAULT_VENDOR_PID=$(cat "$SIGKILL_VENDOR_PID_FILE" 2>/dev/null || true)
DOUBLE_FAULT_GRANDCHILD_PID=$(cat "$SIGKILL_GRANDCHILD_PID_FILE" 2>/dev/null || true)
DOUBLE_FAULT_HOLDER=$(cat "$PEER_OAUTH_LINEAGE/pid" 2>/dev/null || true)
DOUBLE_FAULT_HOLDER_WAS_LIVE=false
kill -0 "$DOUBLE_FAULT_HOLDER" 2>/dev/null \
  && DOUBLE_FAULT_HOLDER_WAS_LIVE=true
kill -9 "$DOUBLE_FAULT_HELPER_PID" "$DOUBLE_FAULT_SENTINEL_PID" 2>/dev/null || true
run_test_peer "$DOUBLE_FAULT_CROSS_DIR" "$SIGKILL_BIN" \
  "$ROOT/double-fault-blocked.out" "$ROOT/double-fault-blocked.err" \
  IWE_PEER_OAUTH_LOCK_TIMEOUT_SECONDS=1 PEER_CROSS_SESSION=1
DOUBLE_FAULT_BLOCKED_RC=$?
DOUBLE_FAULT_ENTRIES_WHILE_LIVE=$(wc -l < "$SIGKILL_ENTRIES" | tr -d ' ')
kill -9 "$DOUBLE_FAULT_HOLDER" 2>/dev/null || true
wait "$DOUBLE_FAULT_ADAPTER_PID" 2>/dev/null || true
wait_for_process_exit "$DOUBLE_FAULT_VENDOR_PID" || true
wait_for_process_exit "$DOUBLE_FAULT_GRANDCHILD_PID" || true
run_peer_recovery "$DOUBLE_FAULT_CROSS_DIR" "$SIGKILL_BIN" \
  "$ROOT/double-fault-recovery.out" "$ROOT/double-fault-recovery.err" \
  PEER_PROBE_RECOVERY=1 PEER_CROSS_SESSION=1
DOUBLE_FAULT_RECOVERY_RC="$PEER_RECOVERY_RC"
if [[ "$DOUBLE_FAULT_HELPER_PID" =~ ^[0-9]+$ ]] \
   && [[ "$DOUBLE_FAULT_SENTINEL_PID" =~ ^[0-9]+$ ]] \
   && [[ "$DOUBLE_FAULT_HOLDER" =~ ^-[0-9]+$ ]] \
   && [ "$DOUBLE_FAULT_HOLDER_WAS_LIVE" = true ] \
   && [ "$DOUBLE_FAULT_BLOCKED_RC" -eq 1 ] \
   && [ "$DOUBLE_FAULT_ENTRIES_WHILE_LIVE" -eq 1 ] \
   && [ "$DOUBLE_FAULT_RECOVERY_RC" -eq 0 ] \
   && ! process_is_non_zombie "$DOUBLE_FAULT_VENDOR_PID" \
   && ! process_is_non_zombie "$DOUBLE_FAULT_GRANDCHILD_PID"; then
  ok "double controller fault остаётся fail-closed по vendor PGID; после group death v4 lineage восстанавливается"
else
  bad "exec gate обязан передать v4 runtime authority живой vendor process group" \
    "helper=$DOUBLE_FAULT_HELPER_PID sentinel=$DOUBLE_FAULT_SENTINEL_PID holder=$DOUBLE_FAULT_HOLDER vendor=$DOUBLE_FAULT_VENDOR_PID blocked=$DOUBLE_FAULT_BLOCKED_RC entries=$DOUBLE_FAULT_ENTRIES_WHILE_LIVE recovery=$DOUBLE_FAULT_RECOVERY_RC err=$(tail -8 "$ROOT/double-fault-blocked.err")"
fi

# The capability probe runs before any PGID can be published. If it hangs and
# the top adapter is SIGKILLed, it must not inherit fd9 and pin the per-session
# lock forever. Recovery must succeed while that orphaned probe is still live.
HUNG_HELP_ADD_DIR="$ROOT/2026-09-12-07-wp484-hung-help"
HUNG_HELP_READY="$ROOT/hung-help.ready"
HUNG_HELP_PID_FILE="$ROOT/hung-help.pid"
HUNG_HELP_BIN="$FAKE_BIN_DIR/fake-kimi-hung-help"
mkdir -p "$HUNG_HELP_ADD_DIR"
cat > "$HUNG_HELP_BIN" <<'EOF'
#!/bin/bash
if [ "${1:-}" = "--help" ]; then
  if [ "${HUNG_HELP_RECOVERY:-0}" = "1" ]; then
    echo "--agent-file Load an agent definition from a Markdown file"
    exit 0
  fi
  echo "$$" > "$HUNG_HELP_PID_FILE"
  : > "$HUNG_HELP_READY"
  trap '' HUP INT TERM
  while :; do sleep 0.05; done
fi
printf '%s\n' '{"role":"assistant","content":"hung-help recovery complete"}'
EOF
chmod +x "$HUNG_HELP_BIN"
export HUNG_HELP_READY HUNG_HELP_PID_FILE
launch_test_peer "$HUNG_HELP_ADD_DIR" "$HUNG_HELP_BIN" \
  "$ROOT/hung-help.out" "$ROOT/hung-help.err" IWE_PEER_TIMEOUT_SECONDS=30 &
HUNG_HELP_ADAPTER_PID=$!
for _hung_help_wait in $(seq 1 200); do
  [ -s "$HUNG_HELP_PID_FILE" ] && [ -e "$HUNG_HELP_READY" ] && break
  sleep 0.025
done
HUNG_HELP_PID=$(cat "$HUNG_HELP_PID_FILE" 2>/dev/null || true)
kill -9 "$HUNG_HELP_ADAPTER_PID" 2>/dev/null || true
wait "$HUNG_HELP_ADAPTER_PID" 2>/dev/null || true
run_peer_recovery "$HUNG_HELP_ADD_DIR" "$HUNG_HELP_BIN" \
  "$ROOT/hung-help-recovery.out" "$ROOT/hung-help-recovery.err" \
  HUNG_HELP_RECOVERY=1
HUNG_HELP_RECOVERY_RC="$PEER_RECOVERY_RC"
HUNG_HELP_WAS_STARTED=false
[ -n "$HUNG_HELP_PID" ] && [ -e "$HUNG_HELP_READY" ] && HUNG_HELP_WAS_STARTED=true
HUNG_HELP_ORPHAN_LIVE=false
process_is_non_zombie "$HUNG_HELP_PID" && HUNG_HELP_ORPHAN_LIVE=true
kill -9 "$HUNG_HELP_PID" 2>/dev/null || true
wait_for_process_exit "$HUNG_HELP_PID" || true
if [ "$HUNG_HELP_WAS_STARTED" = true ] \
   && [ "$HUNG_HELP_RECOVERY_RC" -eq 0 ] \
   && grep -q '^hung-help recovery complete$' "$ROOT/hung-help-recovery.out"; then
  ok "зависший --help без fd9 не превращает SIGKILL top adapter в вечный session blocker"
else
  bad "capability probe не должен удерживать lifetime FIFO" \
    "probe=$HUNG_HELP_PID started=$HUNG_HELP_WAS_STARTED live=$HUNG_HELP_ORPHAN_LIVE recovery=$HUNG_HELP_RECOVERY_RC err=$(tail -8 "$ROOT/hung-help.err")"
fi

# The new-only runtime lineage must never expose its mkdir→pid or pid→owner
# partial states. They exist only in a nonce-private staging directory. Killing
# the exact helper may leave that inert directory, but the permanent legacy
# fence stays unchanged and another v4 session recovers immediately.
exercise_unpublished_bridge_sigkill() {
  local label="$1" sequence="$2" seam="$3" expected_pid_mode="$4"
  local add_dir="$ROOT/2026-09-12-${sequence}-wp484-oauth-${label}"
  local recovery_dir="${add_dir}-cross"
  local barrier="$ROOT/oauth-${label}"
  local adapter_pid helper_pid bridge_dir staged_pid staged_owner_absent
  local adapter_rc recovery_rc staged_pid_ok=false

  mkdir -p "$add_dir" "$recovery_dir"
  rm -f "$SIGKILL_READY" "$SIGKILL_CROSS_READY" \
    "$SIGKILL_VENDOR_PID_FILE" "$SIGKILL_GRANDCHILD_PID_FILE"
  : > "$SIGKILL_ENTRIES"
  launch_test_peer "$add_dir" "$SIGKILL_BIN" \
    "$ROOT/oauth-${label}.out" "$ROOT/oauth-${label}.err" \
    IWE_PEER_TIMEOUT_SECONDS=30 PEER_PROBE_RECOVERY=1 \
    "$seam=$barrier" &
  adapter_pid=$!
  for _oauth_boundary_wait in $(seq 1 200); do
    [ -s "$barrier.ready" ] && break
    sleep 0.025
  done
  helper_pid=$(cat "$barrier.ready" 2>/dev/null || true)
  bridge_dir=$(find "$PEER_LOCK_DIR" -maxdepth 1 -type d \
    -name 'kimi-oauth-refresh.lineage-v4.*' -print -quit)
  staged_pid=$(cat "$bridge_dir/pid" 2>/dev/null || true)
  staged_owner_absent=true
  [ -e "$bridge_dir/owner" ] && staged_owner_absent=false
  if { [ "$expected_pid_mode" = absent ] && [ -z "$staged_pid" ]; } \
     || { [ "$expected_pid_mode" = controller-group ] \
          && [ "$staged_pid" = "-$helper_pid" ]; }; then
    staged_pid_ok=true
  fi
  kill -9 "$helper_pid" 2>/dev/null || true
  wait "$adapter_pid" 2>/dev/null
  adapter_rc=$?
  run_peer_recovery "$recovery_dir" "$SIGKILL_BIN" \
    "$ROOT/oauth-${label}-recovery.out" \
    "$ROOT/oauth-${label}-recovery.err" \
    PEER_PROBE_RECOVERY=1 PEER_CROSS_SESSION=1
  recovery_rc="$PEER_RECOVERY_RC"

  if [[ "$helper_pid" =~ ^[0-9]+$ ]] \
     && [ -n "$bridge_dir" ] \
     && [ -L "$PEER_OAUTH_DIR" ] \
     && [ "$(readlink "$PEER_OAUTH_DIR")" = "$OAUTH_FENCE_TARGET" ] \
     && [ ! -e "$PEER_OAUTH_LINEAGE" ] && [ ! -L "$PEER_OAUTH_LINEAGE" ] \
     && [ "$staged_pid_ok" = true ] \
     && [ "$staged_owner_absent" = true ] \
     && [ "$adapter_rc" -eq 1 ] \
     && [ "$recovery_rc" -eq 0 ] \
     && [ "$(wc -l < "$SIGKILL_ENTRIES" | tr -d ' ')" -eq 1 ]; then
    ok "SIGKILL helper в $label оставляет только inert private staging; cross-id сразу восстанавливается"
  else
    bad "$label не должен публиковать partial runtime lineage" \
      "helper=$helper_pid bridge=$bridge_dir staged_pid=$staged_pid expected=$expected_pid_mode owner_absent=$staged_owner_absent adapter=$adapter_rc recovery=$recovery_rc fence=$(readlink "$PEER_OAUTH_DIR" 2>/dev/null || true) runtime=$(test -L "$PEER_OAUTH_LINEAGE" -o -e "$PEER_OAUTH_LINEAGE" && echo present || echo absent) entries=$(wc -l < "$SIGKILL_ENTRIES" | tr -d ' ') err=$(tail -8 "$ROOT/oauth-${label}.err")"
  fi
  [ -z "$bridge_dir" ] || rm -rf -- "$bridge_dir"
}

exercise_unpublished_bridge_sigkill \
  post-mkdir 08 IWE_PEER_TEST_OAUTH_POST_MKDIR_BARRIER absent
exercise_unpublished_bridge_sigkill \
  pre-owner 14 IWE_PEER_TEST_OAUTH_PRE_OWNER_BARRIER controller-group

# A pre-v4 contender may pause after its stale-PID decision. Ordinary v4
# admission and even an asserted cutover must preserve that real directory;
# only an external quiescence procedure may release the paused process. Once
# it is drained, explicit cutover publishes an immutable -1 fence, and a
# rollback implementation observes it as live instead of deleting it.
ABA_LOCK_DIR="$ROOT/oauth-aba-locks"
ABA_CANONICAL="$ABA_LOCK_DIR/kimi-oauth-refresh.lockdir"
ABA_ADD_DIR="$ROOT/2026-09-12-15-wp484-legacy-aba"
ABA_CHECKED="$ROOT/legacy-aba.checked"
ABA_RELEASE="$ROOT/legacy-aba.release"
ABA_ENTERED="$ROOT/legacy-aba.entered"
ABA_DONE="$ROOT/legacy-aba.done"
mkdir -p "$ABA_LOCK_DIR" "$ABA_CANONICAL" "$ABA_ADD_DIR"
printf '%s\n' 99999999 > "$ABA_CANONICAL/pid"
python3 - "$ABA_CANONICAL" "$ABA_CHECKED" "$ABA_RELEASE" \
  "$ABA_ENTERED" "$ABA_DONE" <<'PY' &
import os
import shutil
import sys
import time

canonical, checked, release, entered, done = sys.argv[1:]
holder = open(os.path.join(canonical, "pid"), encoding="ascii").read().strip()
try:
    os.kill(int(holder), 0)
    raise SystemExit("fixture holder unexpectedly alive")
except ProcessLookupError:
    pass
open(checked, "w", encoding="ascii").close()
while not os.path.exists(release):
    time.sleep(0.02)
shutil.rmtree(canonical)
os.mkdir(canonical, 0o700)
with open(os.path.join(canonical, "pid"), "w", encoding="ascii") as stream:
    stream.write(f"{os.getpid()}\n")
open(entered, "w", encoding="ascii").close()
while not os.path.exists(done):
    time.sleep(0.02)
shutil.rmtree(canonical)
PY
ABA_LEGACY_PID=$!
for _aba_wait in $(seq 1 200); do
  [ -e "$ABA_CHECKED" ] && break
  sleep 0.025
done
ABA_INODE=$(python3 -c 'import os,sys; s=os.lstat(sys.argv[1]); print("%s:%s" % (s.st_dev,s.st_ino))' "$ABA_CANONICAL")
rm -f "$SIGKILL_READY"
"${PEER_ADAPTER_ENV[@]}" IWE_PEER_LOCK_DIR="$ABA_LOCK_DIR" \
  KIMI_BIN="$SIGKILL_BIN" PEER_PROBE_RECOVERY=1 \
  IWE_PEER_OAUTH_LOCK_TIMEOUT_SECONDS=1 \
  bash "$KIMI_ADAPTER" --add-dir "$ABA_ADD_DIR" \
  < /dev/null > "$ROOT/legacy-aba-peer.out" 2> "$ROOT/legacy-aba-peer.err"
ABA_PEER_RC=$?
"${PEER_ADAPTER_ENV[@]}" IWE_PEER_LOCK_DIR="$ABA_LOCK_DIR" \
  IWE_OAUTH_CUTOVER_QUIESCED=1 \
  bash "$KIMI_ADAPTER" --cutover-oauth-lineage-v4 \
  > "$ROOT/legacy-aba-cutover-blocked.out" \
  2> "$ROOT/legacy-aba-cutover-blocked.err"
ABA_CUTOVER_BLOCKED_RC=$?
ABA_INODE_AFTER=$(python3 -c 'import os,sys; s=os.lstat(sys.argv[1]); print("%s:%s" % (s.st_dev,s.st_ino))' "$ABA_CANONICAL" 2>/dev/null || true)
touch "$ABA_RELEASE"
for _aba_enter_wait in $(seq 1 200); do
  [ -e "$ABA_ENTERED" ] && break
  sleep 0.025
done
ABA_LIVE_INODE=$(python3 -c 'import os,sys; s=os.lstat(sys.argv[1]); print("%s:%s" % (s.st_dev,s.st_ino))' "$ABA_CANONICAL" 2>/dev/null || true)
"${PEER_ADAPTER_ENV[@]}" IWE_PEER_LOCK_DIR="$ABA_LOCK_DIR" \
  IWE_OAUTH_CUTOVER_QUIESCED=1 \
  bash "$KIMI_ADAPTER" --cutover-oauth-lineage-v4 \
  > "$ROOT/legacy-aba-live-cutover.out" 2> "$ROOT/legacy-aba-live-cutover.err"
ABA_LIVE_CUTOVER_RC=$?
touch "$ABA_DONE"
wait "$ABA_LEGACY_PID" 2>/dev/null || true
"${PEER_ADAPTER_ENV[@]}" IWE_PEER_LOCK_DIR="$ABA_LOCK_DIR" \
  IWE_OAUTH_CUTOVER_QUIESCED=1 \
  bash "$KIMI_ADAPTER" --cutover-oauth-lineage-v4 \
  > "$ROOT/legacy-aba-cutover.out" 2> "$ROOT/legacy-aba-cutover.err"
ABA_CUTOVER_RC=$?
ABA_FENCE_INODE=$(python3 -c 'import os,sys; s=os.lstat(sys.argv[1]); print("%s:%s" % (s.st_dev,s.st_ino))' "$ABA_CANONICAL" 2>/dev/null || true)
ABA_ROLLBACK_BLOCKED=false
if ! mkdir "$ABA_CANONICAL" 2>/dev/null; then
  ABA_ROLLBACK_HOLDER=$(cat "$ABA_CANONICAL/pid" 2>/dev/null || true)
  if [ "$ABA_ROLLBACK_HOLDER" = -1 ] \
     && kill -0 "$ABA_ROLLBACK_HOLDER" 2>/dev/null; then
    ABA_ROLLBACK_BLOCKED=true
  fi
fi
ABA_FENCE_INODE_AFTER=$(python3 -c 'import os,sys; s=os.lstat(sys.argv[1]); print("%s:%s" % (s.st_dev,s.st_ino))' "$ABA_CANONICAL" 2>/dev/null || true)
"${PEER_ADAPTER_ENV[@]}" IWE_PEER_LOCK_DIR="$ABA_LOCK_DIR" \
  KIMI_BIN="$SIGKILL_BIN" PEER_PROBE_RECOVERY=1 \
  bash "$KIMI_ADAPTER" --add-dir "$ABA_ADD_DIR" \
  < /dev/null > "$ROOT/legacy-aba-recovery.out" 2> "$ROOT/legacy-aba-recovery.err"
ABA_RECOVERY_RC=$?
if [ -e "$ABA_CHECKED" ] \
   && [ "$ABA_PEER_RC" -eq 1 ] \
   && [ "$ABA_CUTOVER_BLOCKED_RC" -eq 1 ] \
   && [ "$ABA_INODE_AFTER" = "$ABA_INODE" ] \
   && [ -e "$ABA_ENTERED" ] \
   && [ "$ABA_LIVE_CUTOVER_RC" -eq 1 ] \
   && [ -n "$ABA_LIVE_INODE" ] \
   && [ "$ABA_CUTOVER_RC" -eq 0 ] \
   && [ "$ABA_ROLLBACK_BLOCKED" = true ] \
   && [ "$ABA_FENCE_INODE_AFTER" = "$ABA_FENCE_INODE" ] \
   && [ "$ABA_RECOVERY_RC" -eq 0 ] \
   && [ ! -e "$SIGKILL_READY" ]; then
  ok "paused legacy ABA блокирует admission/cutover; после drain permanent -1 fence блокирует rollback"
else
  bad "v4 cutover обязан иметь explicit quiescence boundary и immutable rollback fence" \
    "peer=$ABA_PEER_RC cutover_paused=$ABA_CUTOVER_BLOCKED_RC old_inode=$ABA_INODE after=$ABA_INODE_AFTER live_cutover=$ABA_LIVE_CUTOVER_RC live_inode=$ABA_LIVE_INODE cutover=$ABA_CUTOVER_RC rollback=$ABA_ROLLBACK_BLOCKED fence=$ABA_FENCE_INODE after_fence=$ABA_FENCE_INODE_AFTER recovery=$ABA_RECOVERY_RC vendor=$(test -e "$SIGKILL_READY" && echo entered || echo absent)"
fi

# Kill exactly after setsid+PGID publication but before exec. The vendor body
# must never run, and admission recovers only after the isolated group is gone.
PRE_EXEC_ADD_DIR="$ROOT/2026-09-12-03-wp484-pre-exec"
PRE_EXEC_BARRIER="$ROOT/pre-exec-barrier"
PRE_EXEC_BODY="$ROOT/pre-exec-body-entered"
BOUNDARY_BIN="$FAKE_BIN_DIR/fake-kimi-lineage-boundary"
mkdir -p "$PRE_EXEC_ADD_DIR"
cat > "$BOUNDARY_BIN" <<'EOF'
#!/bin/bash
if [ "${1:-}" = "--help" ]; then
  echo "--agent-file Load an agent definition from a Markdown file"
  exit 0
fi
if [ "${PEER_PROBE_RECOVERY:-0}" = "1" ]; then
  printf '%s\n' '{"role":"assistant","content":"boundary recovery complete"}'
  exit 0
fi
: > "$BOUNDARY_BODY"
printf '%s\n' '{"role":"assistant","content":"boundary body entered"}'
EOF
chmod +x "$BOUNDARY_BIN"
export BOUNDARY_BODY="$PRE_EXEC_BODY"
launch_test_peer "$PRE_EXEC_ADD_DIR" "$BOUNDARY_BIN" \
  "$ROOT/pre-exec.out" "$ROOT/pre-exec.err" IWE_PEER_TIMEOUT_SECONDS=30 \
  IWE_PEER_TEST_PRE_EXEC_BARRIER="$PRE_EXEC_BARRIER" &
PRE_EXEC_ADAPTER_PID=$!
for _pre_exec_wait in $(seq 1 200); do
  [ -s "$PRE_EXEC_BARRIER.ready" ] && break
  sleep 0.025
done
PRE_EXEC_GROUP_PID=$(cat "$PRE_EXEC_BARRIER.ready" 2>/dev/null || true)
kill -9 "$PRE_EXEC_ADAPTER_PID" 2>/dev/null || true
wait "$PRE_EXEC_ADAPTER_PID" 2>/dev/null || true
PRE_EXEC_GROUP_LIVE=false
wait_for_process_exit "$PRE_EXEC_GROUP_PID" || PRE_EXEC_GROUP_LIVE=true
PRE_EXEC_BODY_ABSENT=true
[ -e "$PRE_EXEC_BODY" ] && PRE_EXEC_BODY_ABSENT=false
run_peer_recovery "$PRE_EXEC_ADD_DIR" "$BOUNDARY_BIN" \
  "$ROOT/pre-exec-recovery.out" "$ROOT/pre-exec-recovery.err" PEER_PROBE_RECOVERY=1
PRE_EXEC_RECOVERY_RC="$PEER_RECOVERY_RC"
if [ -n "$PRE_EXEC_GROUP_PID" ] \
   && [ "$PRE_EXEC_GROUP_LIVE" = false ] \
   && [ "$PRE_EXEC_BODY_ABSENT" = true ] \
   && [ "$PRE_EXEC_RECOVERY_RC" -eq 0 ]; then
  ok "SIGKILL after-setsid/before-exec не запускает vendor body и освобождает lock только после гибели группы"
else
  bad "after-setsid/before-exec boundary должен быть fail-closed" \
    "group=$PRE_EXEC_GROUP_PID live=$PRE_EXEC_GROUP_LIVE body_absent=$PRE_EXEC_BODY_ABSENT recovery=$PRE_EXEC_RECOVERY_RC err=$(tail -8 "$ROOT/pre-exec.err")"
fi

# Kill before the child can setsid/publish a PGID. The inherited FIFO writer is
# sufficient authority to keep the lock closed; after release into a second
# pre-exec barrier the helper discovers and terminates the newly published group.
PRE_SETSID_ADD_DIR="$ROOT/2026-09-12-04-wp484-pre-setsid"
PRE_SETSID_BARRIER="$ROOT/pre-setsid-barrier"
PRE_SETSID_EXEC_BARRIER="$ROOT/pre-setsid-exec-barrier"
PRE_SETSID_BODY="$ROOT/pre-setsid-body-entered"
mkdir -p "$PRE_SETSID_ADD_DIR"
export BOUNDARY_BODY="$PRE_SETSID_BODY"
launch_test_peer "$PRE_SETSID_ADD_DIR" "$BOUNDARY_BIN" \
  "$ROOT/pre-setsid.out" "$ROOT/pre-setsid.err" IWE_PEER_TIMEOUT_SECONDS=30 \
  IWE_PEER_TEST_PRE_SETSID_BARRIER="$PRE_SETSID_BARRIER" \
  IWE_PEER_TEST_PRE_EXEC_BARRIER="$PRE_SETSID_EXEC_BARRIER" &
PRE_SETSID_ADAPTER_PID=$!
for _pre_setsid_wait in $(seq 1 200); do
  [ -s "$PRE_SETSID_BARRIER.ready" ] && break
  sleep 0.025
done
PRE_SETSID_CHILD_PID=$(cat "$PRE_SETSID_BARRIER.ready" 2>/dev/null || true)
kill -9 "$PRE_SETSID_ADAPTER_PID" 2>/dev/null || true
run_test_peer "$PRE_SETSID_ADD_DIR" "$BOUNDARY_BIN" \
  "$ROOT/pre-setsid-duplicate.out" "$ROOT/pre-setsid-duplicate.err" \
  PEER_PROBE_RECOVERY=1
PRE_SETSID_DUPLICATE_RC=$?
touch "$PRE_SETSID_BARRIER.release"
wait "$PRE_SETSID_ADAPTER_PID" 2>/dev/null || true
PRE_SETSID_CHILD_LIVE=false
wait_for_process_exit "$PRE_SETSID_CHILD_PID" || PRE_SETSID_CHILD_LIVE=true
PRE_SETSID_BODY_ABSENT=true
[ -e "$PRE_SETSID_BODY" ] && PRE_SETSID_BODY_ABSENT=false
run_peer_recovery "$PRE_SETSID_ADD_DIR" "$BOUNDARY_BIN" \
  "$ROOT/pre-setsid-recovery.out" "$ROOT/pre-setsid-recovery.err" PEER_PROBE_RECOVERY=1
PRE_SETSID_RECOVERY_RC="$PEER_RECOVERY_RC"
if [ "$PRE_SETSID_DUPLICATE_RC" -eq 5 ] \
   && [ "$PRE_SETSID_CHILD_LIVE" = false ] \
   && [ "$PRE_SETSID_BODY_ABSENT" = true ] \
   && [ "$PRE_SETSID_RECOVERY_RC" -eq 0 ]; then
  ok "fork-before-PGID держит admission закрытым по FIFO, затем уничтожает lineage и восстанавливается"
else
  bad "fork-before-PGID boundary не должен отпускать lock по тайм-ауту" \
    "duplicate=$PRE_SETSID_DUPLICATE_RC child=$PRE_SETSID_CHILD_PID live=$PRE_SETSID_CHILD_LIVE body_absent=$PRE_SETSID_BODY_ABSENT recovery=$PRE_SETSID_RECOVERY_RC err=$(tail -8 "$ROOT/pre-setsid.err")"
fi

# Rollout compatibility: a still-running old adapter owns only the historical
# <id>.pid flock. The new dual-lock implementation must respect it, then work
# normally once that legacy owner exits and removes the old path.
LEGACY_ADD_DIR="$ROOT/2026-09-12-05-wp484-legacy-live"
LEGACY_ID="$(basename "$LEGACY_ADD_DIR")"
LEGACY_PATH="$PEER_LOCK_DIR/$LEGACY_ID.pid"
LEGACY_READY="$ROOT/legacy-live.ready"
LEGACY_RELEASE="$ROOT/legacy-live.release"
mkdir -p "$LEGACY_ADD_DIR" "$PEER_LOCK_DIR"
python3 - "$LEGACY_PATH" "$LEGACY_READY" "$LEGACY_RELEASE" <<'PY' &
import fcntl
import os
import sys
import time

path, ready, release = sys.argv[1:]
fd = os.open(path, os.O_RDWR | os.O_CREAT, 0o600)
fcntl.flock(fd, fcntl.LOCK_EX)
os.ftruncate(fd, 0)
os.write(fd, f"{os.getpid()}\n".encode("ascii"))
os.fsync(fd)
open(ready, "w", encoding="ascii").close()
while not os.path.exists(release):
    time.sleep(0.02)
os.unlink(path)
os.close(fd)
PY
LEGACY_HOLDER_PID=$!
for _legacy_ready_wait in $(seq 1 200); do
  [ -e "$LEGACY_READY" ] && break
  sleep 0.025
done
run_test_peer "$LEGACY_ADD_DIR" "$BOUNDARY_BIN" \
  "$ROOT/legacy-live.out" "$ROOT/legacy-live.err" PEER_PROBE_RECOVERY=1
LEGACY_BLOCK_RC=$?
touch "$LEGACY_RELEASE"
wait "$LEGACY_HOLDER_PID" 2>/dev/null || true
run_test_peer "$LEGACY_ADD_DIR" "$BOUNDARY_BIN" \
  "$ROOT/legacy-recovery.out" "$ROOT/legacy-recovery.err" PEER_PROBE_RECOVERY=1
LEGACY_RECOVERY_RC=$?
if [ "$LEGACY_BLOCK_RC" -eq 5 ] \
   && [ "$LEGACY_RECOVERY_RC" -eq 0 ] \
   && [ -f "$PEER_LOCK_DIR/$LEGACY_ID.lock/lease" ] \
   && [ -f "$LEGACY_PATH" ]; then
  ok "live legacy .pid owner блокирует новый adapter; после миграционного hand-off новый stable lease работает"
else
  bad "rollout обязан сериализоваться с legacy .pid владельцем" \
    "blocked=$LEGACY_BLOCK_RC recovery=$LEGACY_RECOVERY_RC lease=$(test -f "$PEER_LOCK_DIR/$LEGACY_ID.lock/lease" && echo yes || echo no) err=$(tail -8 "$ROOT/legacy-live.err")"
fi

# Deterministic first-open boundary race: a Python shim makes exactly the
# lock helper's first invocation report retry-boundary/75, then delegates all
# later calls to the real interpreter. The adapter must retry and complete.
REAL_PYTHON3=$(command -v python3)
RETRY_PY_DIR="$ROOT/retry-python-bin"
RETRY_PY_COUNTER="$ROOT/retry-python.counter"
RETRY_PY_TMP="$ROOT/retry-python.stdin"
RETRY_KIMI_BIN="$FAKE_BIN_DIR/fake-kimi-retry-boundary"
mkdir -p "$RETRY_PY_DIR"
cat > "$RETRY_PY_DIR/python3" <<'EOF'
#!/bin/bash
if [ "${1:-}" = "-" ]; then
  input="$RETRY_PY_TMP.$$"
  cat > "$input"
  if grep -q 'publish_status("retry-boundary")' "$input" && [ ! -e "$RETRY_PY_COUNTER" ]; then
    : > "$RETRY_PY_COUNTER"
    printf 'retry-boundary\n' > "$6"
    rm -f "$input"
    exit 75
  fi
  if [ "${RETRY_PY_MODE:-}" = "lost-arm-ack" ] \
     && grep -q 'publish_exclusive(armed, nonce)' "$input"; then
    modified="$input.modified"
    sed 's/publish_exclusive(armed, nonce)/publish_exclusive(armed, "invalid-ack")/' \
      "$input" > "$modified"
    exec "$REAL_PYTHON3" "$@" < "$modified"
  fi
  # Keep the lock helper's exact-parent invariant: replace this shim process
  # instead of leaving it as an extra parent between adapter and Python.
  exec "$REAL_PYTHON3" "$@" < "$input"
fi
exec "$REAL_PYTHON3" "$@"
EOF
chmod +x "$RETRY_PY_DIR/python3"
cat > "$RETRY_KIMI_BIN" <<'EOF'
#!/bin/bash
if [ "${1:-}" = "--help" ]; then
  echo "--agent-file Load an agent definition from a Markdown file"
  exit 0
fi
printf '%s\n' '{"role":"assistant","content":"retry boundary recovered"}'
EOF
chmod +x "$RETRY_KIMI_BIN"
export REAL_PYTHON3 RETRY_PY_COUNTER RETRY_PY_TMP
printf '%s\n' 'retry boundary probe' | \
  PATH="$RETRY_PY_DIR:$PATH" HOME="$PEER_HOME" CODEX_SANDBOX='' IWE_PEER_PLAIN=1 \
  IWE_ROOT="$PEER_IWE" IWE_PEER_LOCK_DIR="$PEER_LOCK_DIR" \
  KIMI_BIN="$RETRY_KIMI_BIN" bash "$KIMI_ADAPTER" \
  > "$ROOT/retry-boundary.out" 2> "$ROOT/retry-boundary.err"
RETRY_BOUNDARY_RC=$?
if [ "$RETRY_BOUNDARY_RC" -eq 0 ] \
   && [ -e "$RETRY_PY_COUNTER" ] \
   && grep -q '^retry boundary recovered$' "$ROOT/retry-boundary.out" \
   && grep -q 'lock path changed during acquisition; retrying' "$ROOT/retry-boundary.err"; then
  ok "retry-boundary/75 повторяет exact-lock acquire и сохраняет peer-вызов"
else
  bad "retry-boundary должен быть bounded retry, не terminal failure" \
    "rc=$RETRY_BOUNDARY_RC counter=$(test -e "$RETRY_PY_COUNTER" && echo yes || echo no) out=$(cat "$ROOT/retry-boundary.out") err=$(tail -8 "$ROOT/retry-boundary.err")"
fi

# If the helper armed its FIFO lease but the shell cannot validate that
# acknowledgement, failed acquisition must close fd9 before signalling/waiting
# for the helper. The old order deadlocked: helper drained a writer held by the
# same shell that was blocked in wait.
# GNU timeout is not on stock macOS: fall back to gtimeout, then to the perl
# alarm wrapper the adapters themselves use; skip only when none exists.
DEADLOCK_GUARD=()
if command -v timeout >/dev/null 2>&1; then
  DEADLOCK_GUARD=(timeout 8)
elif command -v gtimeout >/dev/null 2>&1; then
  DEADLOCK_GUARD=(gtimeout 8)
elif command -v perl >/dev/null 2>&1; then
  DEADLOCK_GUARD=(perl -e 'alarm shift @ARGV; exec @ARGV' -- 8)
fi
if [ "${#DEADLOCK_GUARD[@]}" -eq 0 ]; then
  echo "  SKIP: lost arm acknowledgement — нет timeout, gtimeout или perl, зависание нечем ограничить"
else
  "${DEADLOCK_GUARD[@]}" "${PEER_ADAPTER_ENV[@]}" PATH="$RETRY_PY_DIR:$PATH" \
    RETRY_PY_MODE=lost-arm-ack KIMI_BIN="$RETRY_KIMI_BIN" \
    bash "$KIMI_ADAPTER" \
    < /dev/null > "$ROOT/lost-arm-ack.out" 2> "$ROOT/lost-arm-ack.err"
  LOST_ARM_ACK_RC=$?
  if [ "$LOST_ARM_ACK_RC" -eq 1 ] \
     && grep -q 'arm-failed' "$ROOT/lost-arm-ack.err"; then
    ok "lost arm acknowledgement закрывает fd9 до helper wait и не deadlock-ится"
  else
    bad "failed arm не должен ждать helper при открытом lifetime FIFO" \
      "rc=$LOST_ARM_ACK_RC err=$(tail -8 "$ROOT/lost-arm-ack.err")"
  fi
fi

# The canonical DS source must carry FMT issue #728, otherwise the next
# template-sync overwrites the already-fixed destination. Exercise the source
# itself with the exact trailing-slash pattern class.
FILTER_SRC="$ROOT/filter-src"
FILTER_DST="$ROOT/filter-dst"
FILTER_PATTERNS="$ROOT/filter.agentigore"
mkdir -p "$FILTER_SRC/nested/__pycache__" "$FILTER_SRC/keep"
printf 'drop\n' > "$FILTER_SRC/nested/__pycache__/compiled.pyc"
printf 'keep\n' > "$FILTER_SRC/keep/source.py"
printf '__pycache__/\n' > "$FILTER_PATTERNS"
SRC_DIR="$FILTER_SRC" DST_DIR="$FILTER_DST" AGENTIGORE_FILE="$FILTER_PATTERNS" \
  "$REAL_PYTHON3" "$REPO_ROOT/scripts/peer-adapter-filter.py" \
  > "$ROOT/filter.out" 2> "$ROOT/filter.err"
FILTER_RC=$?
if [ "$FILTER_RC" -eq 0 ] \
   && [ ! -e "$FILTER_DST/nested/__pycache__/compiled.pyc" ] \
   && [ -f "$FILTER_DST/keep/source.py" ]; then
  ok "канонический DS-фильтр сохраняет issue #728: directory/ исключает вложенное дерево"
else
  bad "DS source не должен быть слабее FMT issue #728" \
    "rc=$FILTER_RC leaked=$(test -e "$FILTER_DST/nested/__pycache__/compiled.pyc" && echo yes || echo no) err=$(tail -5 "$ROOT/filter.err")"
fi

# Exercise the frozen root watchdog's actual peer-heartbeat loop for exactly
# one iteration.  Sourcing is an explicit production seam; overriding the
# alert sink prevents notifications while preserving the detector's exact
# key/message/evidence/quiet arguments.  A failing sleep ends the set -e loop
# after its first scan, so this cannot leave a watchdog behind.
# The template ships a simpler watchdog (notify_pilot, no alert_once/evidence),
# so this contract applies only to the author's root watchdog: pass its path in
# IWE_KIMI_SESSION_WATCHDOG to check it.
ROOT_KIMI_WATCHDOG="${IWE_KIMI_SESSION_WATCHDOG:-}"
if [ -n "$ROOT_KIMI_WATCHDOG" ] && [ -f "$ROOT_KIMI_WATCHDOG" ]; then
  WATCHDOG_IWE="$ROOT/watchdog-iwe"
  WATCHDOG_CAPTURE="$ROOT/watchdog-peer.capture"
  WATCHDOG_HOME="$ROOT/watchdog-home"
  mkdir -p "$WATCHDOG_IWE/.iwe-runtime/peer-heartbeats" \
    "$WATCHDOG_IWE/.iwe-runtime/sessions" "$WATCHDOG_HOME/kimi" \
    "$WATCHDOG_HOME/claude"
  cat >"$WATCHDOG_IWE/.iwe-runtime/peer-heartbeats/kimi-peer-consumer-probe.heartbeat" <<'EOF'
opened_at: 2020-01-01T00:00:00Z
task: bounded consumer probe
agent: kimi-peer
heartbeat_at: 2020-01-01T00:00:00Z
wp: WP-7
EOF
  chmod 600 "$WATCHDOG_IWE/.iwe-runtime/peer-heartbeats/kimi-peer-consumer-probe.heartbeat"
  (
    export HOME="$WATCHDOG_HOME"
    export IWE_ROOT="$WATCHDOG_IWE"
    export KIMI_SESSIONS_ROOT="$WATCHDOG_HOME/kimi"
    export CLAUDE_PROJECTS_ROOT="$WATCHDOG_HOME/claude"
    export SILENCE_THRESHOLD_S=1
    export WATCHDOG_CAPTURE
    # shellcheck source=/dev/null
    source "$ROOT_KIMI_WATCHDOG"
    alert_once() {
      printf 'key=%s\nmessage=%s\nsubtitle=%s\nevidence=%s\nquiet=%s\n' \
        "$1" "$2" "$3" "$4" "${5:-0}" >"$WATCHDOG_CAPTURE"
    }
    clear_alert() { :; }
    sleep() { return 73; }
    run_forever
  ) >"$ROOT/watchdog-peer.out" 2>"$ROOT/watchdog-peer.err"
  WATCHDOG_RC=$?
  if [ "$WATCHDOG_RC" -eq 73 ] \
     && grep -q '^message=Kimi peer молчит .*WP:WP-7\.' "$WATCHDOG_CAPTURE" \
     && grep -q '^subtitle=bounded consumer probe$' "$WATCHDOG_CAPTURE" \
     && grep -q '"signal":"peer-heartbeat-only"' "$WATCHDOG_CAPTURE" \
     && grep -q '^quiet=1$' "$WATCHDOG_CAPTURE"; then
    ok "root watchdog читает новый peer namespace и выдаёт low-confidence evidence за один bounded scan"
  else
    bad "root watchdog peer-heartbeat consumer contract" \
      "exit=$WATCHDOG_RC capture=$(tr '\n' ';' <"$WATCHDOG_CAPTURE" 2>/dev/null) err=$(tail -5 "$ROOT/watchdog-peer.err")"
  fi
else
  echo "  SKIP: root watchdog не задан (IWE_KIMI_SESSION_WATCHDOG=${ROOT_KIMI_WATCHDOG}) — consumer-проверка пропущена"
fi

# The immutable fence is a migration boundary, not a recovery hint. Missing,
# legacy real-dir and obsolete v3 states are never auto-upgraded. Conversely,
# the separate new-only runtime symlink is recoverable after its holders and
# private target are gone because every compliant writer respects the lease.
OAUTH_NO_FENCE_ROOT="$ROOT/oauth-no-fence-locks"
OAUTH_NO_FENCE_ADD_DIR="$ROOT/2026-09-12-18-wp484-oauth-no-fence"
mkdir -p "$OAUTH_NO_FENCE_ROOT" "$OAUTH_NO_FENCE_ADD_DIR"
rm -f "$SIGKILL_READY"
"${PEER_ADAPTER_ENV[@]}" IWE_PEER_LOCK_DIR="$OAUTH_NO_FENCE_ROOT" \
  KIMI_BIN="$SIGKILL_BIN" PEER_PROBE_RECOVERY=1 \
  bash "$KIMI_ADAPTER" --add-dir "$OAUTH_NO_FENCE_ADD_DIR" \
  < /dev/null > "$ROOT/oauth-no-fence.out" 2> "$ROOT/oauth-no-fence.err"
OAUTH_NO_FENCE_RC=$?
if [ "$OAUTH_NO_FENCE_RC" -eq 1 ] \
   && [ ! -e "$OAUTH_NO_FENCE_ROOT/kimi-oauth-refresh.lockdir" ] \
   && [ ! -L "$OAUTH_NO_FENCE_ROOT/kimi-oauth-refresh.lockdir" ] \
   && [ ! -e "$OAUTH_NO_FENCE_ROOT/kimi-oauth-refresh.lineage-v4" ] \
   && [ ! -e "$SIGKILL_READY" ] \
   && grep -q 'OAuth lineage v4 cutover is required' "$ROOT/oauth-no-fence.err" \
   && grep '^HINT:' "$ROOT/oauth-no-fence.err" | grep -F 'IWE_OAUTH_CUTOVER_QUIESCED=1' \
        | grep -qF -- '--cutover-oauth-lineage-v4'; then
  ok "обычный запуск без v4 fence отказывает сразу, не выполняет auto-cutover/vendor и подсказывает команду перехода (HINT)"
else
  bad "no-fence состояние должно требовать явный quiescent cutover" \
    "rc=$OAUTH_NO_FENCE_RC fence=$(test -e "$OAUTH_NO_FENCE_ROOT/kimi-oauth-refresh.lockdir" -o -L "$OAUTH_NO_FENCE_ROOT/kimi-oauth-refresh.lockdir" && echo present || echo absent) lineage=$(test -e "$OAUTH_NO_FENCE_ROOT/kimi-oauth-refresh.lineage-v4" -o -L "$OAUTH_NO_FENCE_ROOT/kimi-oauth-refresh.lineage-v4" && echo present || echo absent) vendor=$(test -e "$SIGKILL_READY" && echo entered || echo absent) err=$(tail -8 "$ROOT/oauth-no-fence.err")"
fi

# Exact metadata means byte-exact: a non-ASCII byte must fault instead of
# disappearing during decoding and making a tampered payload look canonical.
OAUTH_NONASCII_ROOT="$ROOT/oauth-nonascii-locks"
OAUTH_NONASCII_ADD_DIR="$ROOT/2026-09-12-19-wp484-oauth-nonascii"
OAUTH_NONASCII_FENCE="$OAUTH_NONASCII_ROOT/kimi-oauth-refresh.lockdir"
mkdir -p "$OAUTH_NONASCII_ROOT" "$OAUTH_NONASCII_ADD_DIR"
"${PEER_ADAPTER_ENV[@]}" IWE_PEER_LOCK_DIR="$OAUTH_NONASCII_ROOT" \
  IWE_OAUTH_CUTOVER_QUIESCED=1 \
  bash "$KIMI_ADAPTER" --cutover-oauth-lineage-v4 \
  > "$ROOT/oauth-nonascii-cutover.out" 2> "$ROOT/oauth-nonascii-cutover.err"
OAUTH_NONASCII_CUTOVER_RC=$?
OAUTH_NONASCII_OWNER=$(cat "$OAUTH_NONASCII_FENCE/owner" 2>/dev/null || true)
printf '%s\377\n' "$OAUTH_NONASCII_OWNER" > "$OAUTH_NONASCII_FENCE/owner"
rm -f "$SIGKILL_READY"
"${PEER_ADAPTER_ENV[@]}" IWE_PEER_LOCK_DIR="$OAUTH_NONASCII_ROOT" \
  KIMI_BIN="$SIGKILL_BIN" PEER_PROBE_RECOVERY=1 \
  bash "$KIMI_ADAPTER" --add-dir "$OAUTH_NONASCII_ADD_DIR" \
  < /dev/null > "$ROOT/oauth-nonascii.out" 2> "$ROOT/oauth-nonascii.err"
OAUTH_NONASCII_RC=$?
if [ "$OAUTH_NONASCII_CUTOVER_RC" -eq 0 ] \
   && [ "$OAUTH_NONASCII_RC" -eq 1 ] \
   && [ -L "$OAUTH_NONASCII_FENCE" ] \
   && [ ! -e "$OAUTH_NONASCII_ROOT/kimi-oauth-refresh.lineage-v4" ] \
   && [ ! -L "$OAUTH_NONASCII_ROOT/kimi-oauth-refresh.lineage-v4" ] \
   && [ ! -e "$SIGKILL_READY" ]; then
  ok "non-ASCII OAuth metadata fault остаётся fail-closed и не запускает vendor"
else
  bad "OAuth metadata validation должна быть strict ASCII" \
    "cutover=$OAUTH_NONASCII_CUTOVER_RC peer=$OAUTH_NONASCII_RC lineage=$(test -e "$OAUTH_NONASCII_ROOT/kimi-oauth-refresh.lineage-v4" -o -L "$OAUTH_NONASCII_ROOT/kimi-oauth-refresh.lineage-v4" && echo present || echo absent) vendor=$(test -e "$SIGKILL_READY" && echo entered || echo absent) err=$(tail -8 "$ROOT/oauth-nonascii.err")"
fi

OAUTH_BOUNDARY_ROOT="$ROOT/oauth-boundary-locks"
OAUTH_BOUNDARY_DIR="$OAUTH_BOUNDARY_ROOT/kimi-oauth-refresh.lockdir"
OAUTH_BOUNDARY_ADD_DIR="$ROOT/2026-09-12-09-wp484-oauth-boundary"
mkdir -p "$OAUTH_BOUNDARY_ROOT" "$OAUTH_BOUNDARY_DIR" "$OAUTH_BOUNDARY_ADD_DIR"
printf '%s\n' 99999999 > "$OAUTH_BOUNDARY_DIR/pid"
printf '%s\n' 0123456789abcdef0123456789abcdef > "$OAUTH_BOUNDARY_DIR/owner"
OAUTH_BOUNDARY_INODE=$(python3 -c 'import os,sys; s=os.lstat(sys.argv[1]); print("%s:%s" % (s.st_dev,s.st_ino))' "$OAUTH_BOUNDARY_DIR")
"${PEER_ADAPTER_ENV[@]}" IWE_PEER_LOCK_DIR="$OAUTH_BOUNDARY_ROOT" \
  KIMI_BIN="$SIGKILL_BIN" PEER_PROBE_RECOVERY=1 \
  bash "$KIMI_ADAPTER" --add-dir "$OAUTH_BOUNDARY_ADD_DIR" \
  < /dev/null > "$ROOT/oauth-boundary.out" 2> "$ROOT/oauth-boundary.err"
OAUTH_BOUNDARY_RC=$?
"${PEER_ADAPTER_ENV[@]}" IWE_PEER_LOCK_DIR="$OAUTH_BOUNDARY_ROOT" \
  IWE_OAUTH_CUTOVER_QUIESCED=1 \
  bash "$KIMI_ADAPTER" --cutover-oauth-lineage-v4 \
  > "$ROOT/oauth-boundary-cutover.out" 2> "$ROOT/oauth-boundary-cutover.err"
OAUTH_BOUNDARY_CUTOVER_RC=$?
OAUTH_BOUNDARY_INODE_AFTER=$(python3 -c 'import os,sys; s=os.lstat(sys.argv[1]); print("%s:%s" % (s.st_dev,s.st_ino))' "$OAUTH_BOUNDARY_DIR" 2>/dev/null || true)
if [ "$OAUTH_BOUNDARY_RC" -eq 1 ] \
   && [ "$OAUTH_BOUNDARY_CUTOVER_RC" -eq 1 ] \
   && [ "$OAUTH_BOUNDARY_INODE_AFTER" = "$OAUTH_BOUNDARY_INODE" ] \
   && [ "$(cat "$OAUTH_BOUNDARY_DIR/pid")" = 99999999 ]; then
  ok "legacy/raw real-dir остаётся fail-closed: v4 никогда не auto-upgrade-ит migration boundary"
else
  bad "legacy state нельзя разрушать или автоматически объявлять quiescent" \
    "peer=$OAUTH_BOUNDARY_RC cutover=$OAUTH_BOUNDARY_CUTOVER_RC inode=$OAUTH_BOUNDARY_INODE after=$OAUTH_BOUNDARY_INODE_AFTER"
fi

OAUTH_MISSING_NONCE=0123456789abcdefabcdef0123456789
OAUTH_MISSING_TARGET="kimi-oauth-refresh.lineage-v4.$OAUTH_MISSING_NONCE"
ln -s "$OAUTH_MISSING_TARGET" "$PEER_OAUTH_LINEAGE"
run_test_peer "$OAUTH_BOUNDARY_ADD_DIR" "$SIGKILL_BIN" \
  "$ROOT/oauth-v4-missing-recovery.out" "$ROOT/oauth-v4-missing-recovery.err" \
  IWE_PEER_OAUTH_LOCK_TIMEOUT_SECONDS=2 PEER_PROBE_RECOVERY=1
OAUTH_MISSING_RECOVERY_RC=$?
if [ "$OAUTH_MISSING_RECOVERY_RC" -eq 0 ] \
   && [ ! -e "$PEER_OAUTH_LINEAGE" ] && [ ! -L "$PEER_OAUTH_LINEAGE" ] \
   && [ -L "$PEER_OAUTH_DIR" ] \
   && [ "$(readlink "$PEER_OAUTH_DIR")" = "$OAUTH_FENCE_TARGET" ] \
   && grep -q '^SIGKILL recovery complete$' "$ROOT/oauth-v4-missing-recovery.out"; then
  ok "exact new-only v4 lineage с missing target восстанавливается, permanent fence не меняется"
else
  bad "v4 runtime creation marker должен сохранять liveness без изменения legacy fence" \
    "rc=$OAUTH_MISSING_RECOVERY_RC runtime=$(test -L "$PEER_OAUTH_LINEAGE" -o -e "$PEER_OAUTH_LINEAGE" && echo present || echo absent) fence=$(readlink "$PEER_OAUTH_DIR" 2>/dev/null || true) err=$(tail -8 "$ROOT/oauth-v4-missing-recovery.err")"
fi

# --- kimi-wp-run-scheduled.sh: ported the same lock, must share the SAME resource —
# added after Codex's re-audit found the first pass of this test never looked at the
# scheduler at all (it can race a peer-adapter call on the same real OAuth token) ---

SCHEDULER="${SCHEDULER:-$REPO_ROOT/scripts/kimi-wp-run-scheduled.sh}"
if [ -f "$SCHEDULER" ]; then
  if grep -qE '\$(OAUTH_LOCK_FILE|LOCKF_BIN|LOCKF_PREFIX)\b|^\s*(OAUTH_LOCK_FILE|LOCKF_BIN|LOCKF_PREFIX)=' "$SCHEDULER"; then
    bad "старые переменные (lockf) должны отсутствовать в планировщике" "найдены в $SCHEDULER"
  else
    ok "нет остатков lockf-переменных в kimi-wp-run-scheduled.sh"
  fi

  if grep -q 'kimi-oauth-refresh\.lease' "$SCHEDULER" \
     && grep -q 'kimi-oauth-refresh\.lockdir' "$SCHEDULER" \
     && grep -q 'kimi-oauth-refresh\.lineage-v4' "$SCHEDULER"; then
    ok "планировщик и adapter используют общие stable lease, immutable fence и v4 lineage paths"
  else
    bad "v4 OAuth paths планировщика и adapter разошлись" "проверь $SCHEDULER"
  fi

  if grep -q 'iwe-oauth-fence-v4' "$SCHEDULER" \
     && grep -q 'iwe-oauth-lineage-v4' "$SCHEDULER" \
     && grep -q -- '--cutover-oauth-lineage-v4' "$SCHEDULER" \
     && grep -q 'IWE_OAUTH_CUTOVER_QUIESCED' "$SCHEDULER"; then
    ok "планировщик реализует тот же explicit-cutover/fence/lineage v4 протокол"
  else
    bad "планировщик не совпадает с v4 cutover contract" "проверь $SCHEDULER"
  fi
else
  echo "  ⚠️  планировщик не найден по пути \$SCHEDULER=$SCHEDULER — 3 проверки пропущены, не считаются ни PASS, ни FAIL"
fi

# --- Both independent synthesis paths (kimi-peer-writer/SKILL.md, peer-session-
# finalize.sh) must not pass --add-dir to claude-peer-adapter.sh and must not
# discard its stderr — Codex's re-audit found the first pass fixed only one of
# the two call sites and reported it as "the recurring failure is fixed" ---

check_synth_source() {  # check_synth_source <label> <file>
  local label="$1" file="$2"
  [ -f "$file" ] || { echo "  ⚠️  $label не найден по пути $file — проверки пропущены"; return; }
  if grep -qE "'--add-dir',\s*session_dir" "$file"; then
    bad "$label: --add-dir всё ещё передаётся адаптеру синтеза" "найдено в $file"
  else
    ok "$label: --add-dir убран из вызова адаптера синтеза"
  fi
  if grep -q 'stderr=subprocess\.DEVNULL' "$file"; then
    bad "$label: stderr синтеза всё ещё глушится (subprocess.DEVNULL)" "найдено в $file"
  else
    ok "$label: stderr синтеза больше не глушится молча"
  fi
}

check_synth_source "kimi-peer-writer/SKILL.md" "$REPO_ROOT/.claude/skills/kimi-peer-writer/SKILL.md"
check_synth_source "peer-session-finalize.sh" "$REPO_ROOT/scripts/peer-session-finalize.sh"

echo
echo "Итог: $PASS прошло, $FAIL не прошло"
[ "$FAIL" -eq 0 ]
