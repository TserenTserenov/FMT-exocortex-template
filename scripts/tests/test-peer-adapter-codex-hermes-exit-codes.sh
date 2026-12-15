#!/bin/bash
# Regression test for codex-peer-adapter.sh and hermes-peer-adapter.sh:
# a CLI that exits with a non-zero code (or a fake timeout 142) must NOT be
# treated as a successful peer response, even when it writes something to the
# output file/stdout. This catches the bug fixed in WP-516 Ф5 (WP-502 cycle):
# the adapter only checked for timeout (142) and empty output, so a dropped
# CLI with a non-empty output was forwarded to the writer as if Codex/Hermes
# had answered.
#
# Usage: bash scripts/tests/test-peer-adapter-codex-hermes-exit-codes.sh
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CODEX_ADAPTER="${CODEX_ADAPTER:-$REPO_ROOT/scripts/codex-peer-adapter.sh}"
HERMES_ADAPTER="${HERMES_ADAPTER:-$REPO_ROOT/scripts/hermes-peer-adapter.sh}"
[ -f "$CODEX_ADAPTER" ] || { echo "не найден проверяемый адаптер: $CODEX_ADAPTER"; exit 1; }
[ -f "$HERMES_ADAPTER" ] || { echo "не найден проверяемый адаптер: $HERMES_ADAPTER"; exit 1; }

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

# === codex-peer-adapter.sh: non-zero CLI exit must always fail-closed ===

make_fake_codex() {
  local exit_code=$1
  cat > "$FAKE_BIN_DIR/fake-codex" <<EOF
#!/bin/bash
OUT_FILE=""
while [ \$# -gt 0 ]; do
  case "\$1" in
    -o) OUT_FILE="\$2"; shift 2 ;;
    -)  shift ;;
    *)  shift ;;
  esac
done
if [ -n "\$OUT_FILE" ]; then
  cat > "\$OUT_FILE" <<'INNER'
---
turn: 1
role: peer
---
FAKE CLI WROTE THIS WHILE EXITING $exit_code
INNER
fi
exit $exit_code
EOF
  chmod +x "$FAKE_BIN_DIR/fake-codex"
}

run_codex() {
  local code=$1
  make_fake_codex "$code"
  local err="$ROOT/codex-err-$code.txt"
  OUT=$(printf '%s\n' 'prompt' | IWE_PEER_PLAIN=1 IWE_TEMPLATE="$REPO_ROOT" \
    CODEX_BIN="$FAKE_BIN_DIR/fake-codex" bash "$CODEX_ADAPTER" 2>"$err")
  RC=$?
  ERR=$(cat "$err" 2>/dev/null || true)
}

run_codex 0
if [ "$RC" -eq 0 ] && [[ "$OUT" == *"FAKE CLI WROTE"* ]]; then
  ok "codex exit 0 с валидным output — проходит"
else
  bad "codex exit 0 с валидным output должен проходить" "exit=$RC out=${OUT:0:80}"
fi

for code in 2 3 4 5 6 7; do
  run_codex "$code"
  if [ "$RC" -eq 1 ] && [ -z "$OUT" ] && [[ "$ERR" == *"failed with exit code $code"* ]]; then
    ok "codex exit $code (non-empty output) → адаптер exit 1, вывод не прокидывается"
  else
    bad "codex exit $code должен гейтоваться в 1, а не маскироваться под ответ" "exit=$RC out=${#OUT} err=${ERR:0:120}"
  fi
done

# WP-530 (2026-08-20): codex-peer-adapter.sh no longer relies on the CLI
# self-reporting exit 142 for timeout — the adapter now runs its own
# process-group watchdog (test-codex-peer-adapter-orphan-smoke.sh covers
# that path directly). A fake CLI exiting 142 today is just an ordinary
# non-zero exit, same as codes 2-7 above — gated to 1, not specially
# recognized as "timeout" anymore.
run_codex 142
if [ "$RC" -eq 1 ] && [ -z "$OUT" ] && [[ "$ERR" == *"failed with exit code 142"* ]]; then
  ok "codex exit 142 → gated to adapter exit 1 like any other non-zero CLI exit (timeout is watchdog-owned now)"
else
  bad "codex exit 142 должен гейтоваться в 1 как обычный non-zero exit" "exit=$RC out=${#OUT} err=${ERR:0:120}"
fi

# === hermes-peer-adapter.sh: same fail-closed contract for exit codes ===

make_fake_hermes() {
  local exit_code=$1
  cat > "$FAKE_BIN_DIR/fake-hermes" <<EOF
#!/bin/bash
# first line is treated as Hermes session id and stripped by the adapter
echo "session-uuid-${exit_code}"
cat <<'BODY'
---
turn: 1
role: peer
---
FAKE HERMES WROTE THIS WHILE EXITING ${exit_code}
BODY
exit $exit_code
EOF
  chmod +x "$FAKE_BIN_DIR/fake-hermes"
}

run_hermes() {
  local code=$1
  make_fake_hermes "$code"
  local err="$ROOT/hermes-err-$code.txt"
  OUT=$(printf '%s\n' 'prompt' | IWE_PEER_PLAIN=1 \
    HERMES_BIN="$FAKE_BIN_DIR/fake-hermes" bash "$HERMES_ADAPTER" 2>"$err")
  RC=$?
  ERR=$(cat "$err" 2>/dev/null || true)
}

run_hermes 0
if [ "$RC" -eq 0 ] && [[ "$OUT" == *"FAKE HERMES WROTE"* ]]; then
  ok "hermes exit 0 с валидным output — проходит"
else
  bad "hermes exit 0 с валидным output должен проходить" "exit=$RC out=${OUT:0:80}"
fi

for code in 2 3 4 5 6 7; do
  run_hermes "$code"
  if [ "$RC" -eq 1 ] && [ -z "$OUT" ] && [[ "$ERR" == *"failed with exit code $code"* ]]; then
    ok "hermes exit $code (non-empty output) → адаптер exit 1, вывод не прокидывается"
  else
    bad "hermes exit $code должен гейтоваться в 1, а не маскироваться под ответ" "exit=$RC out=${#OUT} err=${ERR:0:120}"
  fi
done

run_hermes 142
if [ "$RC" -eq 1 ] && [ -z "$OUT" ] && [[ "$ERR" == *"timed out"* ]]; then
  ok "hermes exit 142 → адаптер диагностирует таймаут, не пускает вывод дальше"
else
  bad "hermes exit 142 должен быть обработан как таймаут" "exit=$RC out=${#OUT} err=${ERR:0:120}"
fi

echo
echo "Итог: $PASS прошло, $FAIL не прошло"
[ "$FAIL" -eq 0 ]
