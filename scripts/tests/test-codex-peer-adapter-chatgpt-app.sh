#!/bin/bash
# Behaviour test for the codex binary choice in codex-peer-adapter.sh (#1860):
# the ChatGPT desktop app's codex (IWE_CHATGPT_APP_CODEX) is used when CODEX_BIN
# is empty, an explicit CODEX_BIN wins over the app, and with neither the app
# nor codex in PATH the adapter refuses with "codex binary not found".
# Fake CLIs only: a clean HOME and a PATH without codex, no network.
#
# Usage: bash scripts/tests/test-codex-peer-adapter-chatgpt-app.sh
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CODEX_ADAPTER="${CODEX_ADAPTER:-$REPO_ROOT/scripts/codex-peer-adapter.sh}"
[ -f "$CODEX_ADAPTER" ] || { echo "не найден проверяемый адаптер: $CODEX_ADAPTER"; exit 1; }

ROOT=$(mktemp -d)
trap 'rm -rf "$ROOT"' EXIT
export HOME="$ROOT/home"
mkdir -p "$HOME"
PASS=0
FAIL=0
ok()  { echo "  ✅ $1"; PASS=$((PASS+1)); }
bad() { echo "  ❌ $1 — получили: ${2:-}"; FAIL=$((FAIL+1)); }

# PATH without any codex: only the tools the adapter needs, plus system dirs.
TOOLS="$ROOT/tools"
mkdir -p "$TOOLS"
for tool in python3 perl; do
  src=$(command -v "$tool" 2>/dev/null) && ln -s "$src" "$TOOLS/$tool"
done
CLEAN_PATH="$TOOLS:/usr/bin:/bin:/usr/sbin:/sbin"
if PATH="$CLEAN_PATH" command -v codex >/dev/null 2>&1; then
  echo "SKIP: codex найден в системном PATH ($(PATH="$CLEAN_PATH" command -v codex)) — проверка без codex в PATH невозможна"
  exit 0
fi

# make_fake_codex <path> <label>: records its label and arguments, then writes a reply.
make_fake_codex() {
  mkdir -p "$(dirname "$1")"
  cat > "$1" <<EOF
#!/bin/bash
printf '%s %s\n' "$2" "\$*" >> "$ROOT/calls.log"
out=""; prev=""
for a in "\$@"; do [ "\$prev" = "-o" ] && out="\$a"; prev="\$a"; done
[ -n "\$out" ] && printf 'reply from %s\n' "$2" > "\$out"
exit 0
EOF
  chmod +x "$1"
}
APP_CODEX="$ROOT/ChatGPT.app/codex"
EXPLICIT_CODEX="$ROOT/explicit/codex"
make_fake_codex "$APP_CODEX" app
make_fake_codex "$EXPLICIT_CODEX" explicit

run_adapter() {  # run_adapter <app path> <CODEX_BIN>
  rm -f "$ROOT/calls.log"
  OUT=$(printf '%s\n' 'prompt' | PATH="$CLEAN_PATH" IWE_CHATGPT_APP_CODEX="$1" CODEX_BIN="$2" \
    IWE_PEER_PLAIN=1 IWE_TEMPLATE="$REPO_ROOT" bash "$CODEX_ADAPTER" 2>"$ROOT/err")
  RC=$?
  CALLS=$(cat "$ROOT/calls.log" 2>/dev/null || true)
}

# 1. CODEX_BIN empty, codex not in PATH -> exactly the app's codex is called.
run_adapter "$APP_CODEX" ""
if [ "$RC" -eq 0 ] && [ "$(printf '%s\n' "$CALLS" | grep -c .)" -eq 1 ] \
   && [[ "$CALLS" == "app exec "*"read-only"* ]] && [[ "$OUT" == *"reply from app"* ]]; then
  ok "без CODEX_BIN вызывается codex из приложения ChatGPT, ровно один раз"
else
  bad "codex из приложения ChatGPT" "rc=$RC calls=$CALLS out=$OUT err=$(tail -2 "$ROOT/err")"
fi

# 2. An explicit CODEX_BIN wins over the app.
run_adapter "$APP_CODEX" "$EXPLICIT_CODEX"
if [ "$RC" -eq 0 ] && [[ "$CALLS" == "explicit "* ]] && [[ "$CALLS" != *"app "* ]] \
   && [[ "$OUT" == *"reply from explicit"* ]]; then
  ok "заданный CODEX_BIN важнее приложения ChatGPT"
else
  bad "CODEX_BIN важнее приложения" "rc=$RC calls=$CALLS out=$OUT"
fi

# 3. No app and nothing in PATH -> a clear refusal, no CLI call.
run_adapter "$ROOT/no-app/codex" ""
if [ "$RC" -eq 1 ] && [ -z "$CALLS" ] && [ -z "$OUT" ] \
   && grep -q 'codex binary not found' "$ROOT/err"; then
  ok "без приложения и без codex в PATH — отказ «codex binary not found», exit 1"
else
  bad "отказ без codex" "rc=$RC calls=$CALLS err=$(tail -2 "$ROOT/err")"
fi

echo
echo "Итог: $PASS прошло, $FAIL не прошло"
[ "$FAIL" -eq 0 ]
