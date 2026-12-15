#!/bin/bash
# Regression test for codex-peer-adapter.sh: the process-group watchdog added
# WP-530 (2026-08-20, peer-session with Codex). Covers the three properties
# that peer-session requested for a follow-up: internal deadline shorter than
# the documented caller-side timeout, explicit reasoning effort, and
# prompt-free diagnostics on timeout.
#
# The old `perl -e 'alarm 300; exec @ARGV'` only ever killed the perl-exec'd
# process itself — `codex exec` spawns node, which spawns the actual CLI
# binary, and neither grandchild was in perl's kill path. A fake codex whose
# grandchild outlives the internal deadline reproduces that orphan live; this
# test asserts the fixed watchdog leaves no such orphan behind.
#
# Usage: bash scripts/tests/test-codex-peer-adapter-orphan-smoke.sh
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CODEX_ADAPTER="${CODEX_ADAPTER:-$REPO_ROOT/scripts/codex-peer-adapter.sh}"
[ -f "$CODEX_ADAPTER" ] || { echo "не найден проверяемый адаптер: $CODEX_ADAPTER"; exit 1; }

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

FAKE_BIN_DIR="$ROOT/fakebins"
mkdir -p "$FAKE_BIN_DIR"
ORPHAN_MARKER="$ROOT/orphan-alive"

# Fake codex CLI: spawns a grandchild that outlives the test's internal
# timeout, mirroring the real node -> codex-darwin-arm64 process chain.
cat > "$FAKE_BIN_DIR/fake-codex-orphan" <<EOF
#!/bin/bash
ARGS_SEEN="\$*"
echo "\$ARGS_SEEN" > "$ROOT/last-args.txt"
( while true; do touch "$ORPHAN_MARKER"; sleep 1; done ) &
wait
EOF
chmod +x "$FAKE_BIN_DIR/fake-codex-orphan"

run_orphan_case() {
  local err="$ROOT/timeout-err.txt"
  rm -f "$ORPHAN_MARKER" "$ROOT/last-args.txt"
  printf '%s\n' 'this text must never appear in stderr diagnostics' | \
    IWE_PEER_PLAIN=1 IWE_TEMPLATE="$REPO_ROOT" \
    CODEX_BIN="$FAKE_BIN_DIR/fake-codex-orphan" \
    CODEX_PEER_TIMEOUT_SEC=2 CODEX_PEER_REASONING_EFFORT=low \
    bash "$CODEX_ADAPTER" 2>"$err"
  RC=$?
  ERR=$(cat "$err" 2>/dev/null || true)
}

run_orphan_case

# 1. Внутренний watchdog обязан сработать и вернуть fail-closed exit 1, не 0.
if [ "$RC" -eq 1 ]; then
  ok "внутренний watchdog (2с) сработал раньше CLI — exit 1"
else
  bad "watchdog должен был прервать зависший fake CLI" "exit=$RC"
fi

# 2. Диагностика в stderr должна содержать метаданные вызова, но НИКОГДА
#    текст самого промпта (S-33 secrets discipline).
if [[ "$ERR" == *"CODEX_TIMEOUT:"* ]] && [[ "$ERR" == *"reasoning_effort=low"* ]] && [[ "$ERR" == *"elapsed_s="* ]]; then
  ok "диагностика содержит reasoning_effort/prompt_bytes/elapsed без текста промпта"
else
  bad "диагностика таймаута должна включать effort/bytes/elapsed" "err=${ERR:0:200}"
fi
if [[ "$ERR" == *"this text must never appear"* ]]; then
  bad "текст промпта утёк в stderr-диагностику (S-33 нарушение)" "err=${ERR:0:200}"
else
  ok "текст промпта не утёк в диагностику таймаута"
fi

# 3. Явный reasoning effort должен реально дойти до аргументов CLI.
LAST_ARGS=$(cat "$ROOT/last-args.txt" 2>/dev/null || true)
if [[ "$LAST_ARGS" == *"model_reasoning_effort=low"* ]]; then
  ok "CODEX_PEER_REASONING_EFFORT=low передан в -c model_reasoning_effort"
else
  bad "reasoning effort должен явно попадать в аргументы codex exec" "args=$LAST_ARGS"
fi

# 4. Ключевая регрессия: после watchdog-kill дочерний процесс (grandchild)
#    должен stop writing its liveness marker within a couple seconds — a
#    stale marker (no further writes) is the real signal, not raw file age
#    (a fresh mtime from the LAST write before kill is expected and fine).
# GNU form first: on Linux `stat -f` is the filesystem query and succeeds with
# multi-line output, which made this comparison fail falsely (WP-524, 12.12).
if [ -f "$ORPHAN_MARKER" ]; then
  MARKER_MTIME_BEFORE=$(stat -c %Y "$ORPHAN_MARKER" 2>/dev/null || stat -f %m "$ORPHAN_MARKER" 2>/dev/null || echo 0)
  sleep 2
  MARKER_MTIME_AFTER=$(stat -c %Y "$ORPHAN_MARKER" 2>/dev/null || stat -f %m "$ORPHAN_MARKER" 2>/dev/null || echo 0)
  if [ "$MARKER_MTIME_AFTER" -eq "$MARKER_MTIME_BEFORE" ]; then
    ok "grandchild-процесс перестал писать маркер — дерево убито"
  else
    bad "grandchild-процесс всё ещё пишет маркер после возврата адаптера (сирота)" "before=$MARKER_MTIME_BEFORE after=$MARKER_MTIME_AFTER"
  fi
else
  ok "grandchild-маркер не создан после kill — дерево убито"
fi
pgrep -f "fake-codex-orphan" >/dev/null 2>&1 && \
  bad "процесс fake-codex-orphan остался в ps после watchdog-kill" "$(pgrep -fl fake-codex-orphan)" || \
  ok "ни одного fake-codex-orphan процесса не осталось в ps"

echo
echo "Итог: $PASS прошло, $FAIL не прошло"
[ "$FAIL" -eq 0 ]
