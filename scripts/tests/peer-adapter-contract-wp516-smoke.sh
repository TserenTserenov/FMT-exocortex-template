#!/usr/bin/env bash
# peer-adapter-contract-wp516-smoke.sh — проверки контракта §0в.1 после WP-516 Ф5
# (peer-session 2026-08-11-22-wp516-f5-contract-adapter).
#
# Слои проверки (честная сила — НЕ доказательство абсолютной изоляции):
#   1. whitelist: неизвестный флаг → exit 1 с диагностикой (kimi/codex/claude/hermes);
#      --permission-mode исключён из межвендорского набора (kimi/codex → exit 1,
#      claude → exit 64 как vendor-specific запрет).
#   2. hermes: сохранность промпта — >4000 символов → отказ ДО запуска (exit 1,
#      фактическая длина в stderr); ровно 4000 → вызов проходит (stub-CLI).
#   3. codex sandbox (конфигурационный тест, stub-CLI): всегда `-s read-only`;
#      без --add-dir корень sandbox = пустой temp-каталог, НЕ $PWD писателя.
#   4. claude: ненулевой CLI exit не пропускает правдоподобный ответ; отдельно
#      проверяются успешный ответ, auth failure и пустой ответ (всё stub-CLI).
#   (LIVE write-probe с реальным codex из авторской копии в шаблон не входит:
#    тесты шаблона не вызывают настоящие CLI и сеть.)
#
# Запуск: bash scripts/tests/peer-adapter-contract-wp516-smoke.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADAPTERS_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/wp516-contract-test-XXXXXX")
trap 'rm -rf "$TMP_ROOT"' EXIT INT TERM
# Keep the adapters off the real home: no real CLI config, status registry or
# lock state is read or written, and the ChatGPT app's codex is never picked.
export HOME="$TMP_ROOT/home" IWE_CHATGPT_APP_CODEX="$TMP_ROOT/no-chatgpt-app/codex"
mkdir -p "$HOME"

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); echo "PASS: $1"; }
bad()  { FAIL=$((FAIL+1)); echo "FAIL: $1"; }
check() { # <описание> <ожидаемый_exit> <фрагмент_stderr|"-"> <команда...>
  local desc="$1" want_rc="$2" want_err="$3"; shift 3
  local err_file="$TMP_ROOT/err.$PASS$FAIL"
  echo "test prompt" | "$@" >/dev/null 2>"$err_file"
  local rc=$?
  if [ "$rc" -ne "$want_rc" ]; then
    bad "$desc — exit $rc, ожидался $want_rc ($(tail -2 "$err_file"))"
  elif [ "$want_err" != "-" ] && ! grep -qF "$want_err" "$err_file"; then
    bad "$desc — в stderr нет '$want_err' ($(tail -2 "$err_file"))"
  else
    ok "$desc"
  fi
}

echo "=== 1. Whitelist флагов (§0в.1) ==="
# Adapters resolve the vendor CLI before parsing flags, so a machine without the
# CLIs would fail here for the wrong reason. Point every *_BIN at a stub that
# must never run: a flag refusal has to happen before any CLI call.
NEVER_CLI="$TMP_ROOT/never-cli"
NEVER_MARKER="$TMP_ROOT/never-cli.called"
printf '#!/bin/bash\necho "$0 $*" >> "%s"\nexit 99\n' "$NEVER_MARKER" > "$NEVER_CLI"
chmod +x "$NEVER_CLI"
STUB_BINS=(env KIMI_BIN="$NEVER_CLI" CODEX_BIN="$NEVER_CLI" CLAUDE_BIN="$NEVER_CLI" HERMES_BIN="$NEVER_CLI")
check "kimi: неизвестный флаг → exit 1"    1 "unknown flag '--bogus'"  "${STUB_BINS[@]}" bash "$ADAPTERS_DIR/kimi-peer-adapter.sh" --bogus
check "codex: неизвестный флаг → exit 1"   1 "unknown flag '--bogus'"  "${STUB_BINS[@]}" bash "$ADAPTERS_DIR/codex-peer-adapter.sh" --bogus
if [ "${RUN_CLAUDE_STUBS:-1}" = "1" ]; then
  check "claude: неизвестный флаг → exit 1"  1 "unknown flag '--bogus'"  "${STUB_BINS[@]}" bash "$ADAPTERS_DIR/claude-peer-adapter.sh" --bogus
fi
check "hermes: неизвестный флаг → exit 1"  1 "unknown flag '--bogus'"  "${STUB_BINS[@]}" bash "$ADAPTERS_DIR/hermes-peer-adapter.sh" --bogus
check "kimi: --permission-mode → exit 1"   1 "unknown flag '--permission-mode'" "${STUB_BINS[@]}" bash "$ADAPTERS_DIR/kimi-peer-adapter.sh" --permission-mode plan
check "codex: --permission-mode → exit 1"  1 "unknown flag '--permission-mode'" "${STUB_BINS[@]}" bash "$ADAPTERS_DIR/codex-peer-adapter.sh" --permission-mode plan
if [ "${RUN_CLAUDE_STUBS:-1}" = "1" ]; then
  check "claude: --permission-mode → exit 64 (vendor-запрет)" 64 "permission mode is fixed" "${STUB_BINS[@]}" bash "$ADAPTERS_DIR/claude-peer-adapter.sh" --permission-mode plan
fi
if [ -e "$NEVER_MARKER" ]; then
  bad "отказ по флагу должен наступать до вызова CLI ($(head -1 "$NEVER_MARKER"))"
else
  ok "отказ по флагу наступает до вызова CLI (заглушка не запускалась)"
fi

echo "=== 2. Hermes: сохранность промпта ==="
# Stub hermes CLI: оставляет маркер вызова (доказательство «CLI запускался»),
# печатает строку session_id (её адаптер срезает) + реплику.
STUB_HERMES="$TMP_ROOT/hermes-stub"
cat > "$STUB_HERMES" <<'EOF'
#!/bin/bash
touch "$STUB_MARKER"
echo "stub-session-id"
printf -- '---\nturn: 1\nrole: peer\n---\nstub reply\n'
EOF
chmod +x "$STUB_HERMES"

python3 -c "import sys; sys.stdout.write('a'*4001)" > "$TMP_ROOT/prompt-4001"
python3 -c "import sys; sys.stdout.write('a'*4000)" > "$TMP_ROOT/prompt-4000"

err="$TMP_ROOT/hermes-4001.err"
STUB_MARKER="$TMP_ROOT/hermes-marker-4001"
HERMES_BIN="$STUB_HERMES" STUB_MARKER="$STUB_MARKER" bash "$ADAPTERS_DIR/hermes-peer-adapter.sh" < "$TMP_ROOT/prompt-4001" >/dev/null 2>"$err"
rc=$?
if [ "$rc" -eq 1 ] && grep -q "exceeds hermes transport limit (4000)" "$err" && grep -q "4001" "$err" && [ ! -e "$STUB_MARKER" ]; then
  ok "hermes: 4001 символ → отказ ДО запуска CLI (маркер вызова отсутствует) с фактической длиной"
else
  bad "hermes: 4001 символ — exit $rc, marker=$([ -e "$STUB_MARKER" ] && echo present || echo absent) ($(tail -2 "$err"))"
fi

out="$TMP_ROOT/hermes-4000.out"
STUB_MARKER="$TMP_ROOT/hermes-marker-4000"
HERMES_BIN="$STUB_HERMES" STUB_MARKER="$STUB_MARKER" bash "$ADAPTERS_DIR/hermes-peer-adapter.sh" < "$TMP_ROOT/prompt-4000" > "$out" 2>/dev/null
rc=$?
if [ "$rc" -eq 0 ] && grep -q "stub reply" "$out"; then
  ok "hermes: ровно 4000 символов → вызов проходит, реплика цела"
else
  bad "hermes: 4000 символов — exit $rc ($(tail -2 "$out"))"
fi

# Override лимита только вниз: HERMES_PROMPT_LIMIT=99999 обязан клампиться к 4000.
err="$TMP_ROOT/hermes-clamp.err"
HERMES_PROMPT_LIMIT=99999 HERMES_BIN="$STUB_HERMES" STUB_MARKER="$TMP_ROOT/m3" bash "$ADAPTERS_DIR/hermes-peer-adapter.sh" < "$TMP_ROOT/prompt-4001" >/dev/null 2>"$err"
rc=$?
if [ "$rc" -eq 1 ] && grep -q "exceeds hermes transport limit (4000)" "$err"; then
  ok "hermes: override лимита выше 4000 клампится (отказ сохраняется)"
else
  bad "hermes: override лимита — exit $rc ($(tail -2 "$err"))"
fi

echo "=== 3. Codex sandbox: конфигурационный тест (stub-CLI) ==="
# Stub codex CLI: записывает свои аргументы в $STUB_ARGS_FILE, пишет реплику в -o файл.
# Дополнительно фиксирует состояние корня -C НА МОМЕНТ ВЫЗОВА (после выхода
# адаптера temp-каталог уже удалён trap'ом — проверять надо здесь).
STUB_CODEX="$TMP_ROOT/codex-stub"
cat > "$STUB_CODEX" <<'EOF'
#!/bin/bash
printf '%s\n' "$@" > "$STUB_ARGS_FILE"
[ -z "${STUB_PROMPT_FILE:-}" ] || cat > "$STUB_PROMPT_FILE"
out=""; prev=""; croot=""
for a in "$@"; do
  [ "$prev" = "-o" ] && out="$a"
  [ "$prev" = "-C" ] && croot="$a"
  prev="$a"
done
if [ -n "$croot" ] && [ -f "$croot/note.txt" ]; then
  echo "CROOT_HAS_NOTE=yes" >> "$STUB_ARGS_FILE"
else
  echo "CROOT_HAS_NOTE=no" >> "$STUB_ARGS_FILE"
fi
[ -n "$out" ] && printf -- '---\nturn: 1\nrole: peer\n---\nstub reply\n' > "$out"
exit 0
EOF
chmod +x "$STUB_CODEX"

STUB_ARGS_FILE="$TMP_ROOT/codex-args-no-adddir"
# Запускаем из каталога-жертвы: если корень sandbox = $PWD, увидим его в -C.
VICTIM_DIR="$TMP_ROOT/victim-tree"; mkdir -p "$VICTIM_DIR"
( cd "$VICTIM_DIR" && echo "test prompt" | STUB_ARGS_FILE="$STUB_ARGS_FILE" CODEX_BIN="$STUB_CODEX" \
    bash "$ADAPTERS_DIR/codex-peer-adapter.sh" >/dev/null 2>&1 )
rc=$?
if [ "$rc" -ne 0 ]; then
  bad "codex stub (без --add-dir) — exit $rc"
elif ! grep -qx "read-only" "$STUB_ARGS_FILE"; then
  bad "codex без --add-dir: нет '-s read-only' ($(tr '\n' ' ' < "$STUB_ARGS_FILE"))"
elif awk 'prev=="-C"{print; exit}{prev=$0}' "$STUB_ARGS_FILE" | grep -q "$VICTIM_DIR"; then
  bad "codex без --add-dir: корень sandbox = \$PWD писателя"
elif awk 'prev=="-C"{print; exit}{prev=$0}' "$STUB_ARGS_FILE" | grep -q "empty-root"; then
  ok "codex без --add-dir: read-only + пустой temp-корень (не \$PWD)"
else
  bad "codex без --add-dir: неожиданный корень sandbox ($(awk 'prev=="-C"{print; exit}{prev=$0}' "$STUB_ARGS_FILE"))"
fi

STUB_ARGS_FILE="$TMP_ROOT/codex-args-adddir"
ADD_DIR="$TMP_ROOT/context-dir"; mkdir -p "$ADD_DIR"; echo "context" > "$ADD_DIR/note.txt"
echo "test prompt" | STUB_ARGS_FILE="$STUB_ARGS_FILE" CODEX_BIN="$STUB_CODEX" \
  bash "$ADAPTERS_DIR/codex-peer-adapter.sh" --add-dir "$ADD_DIR" >/dev/null 2>&1
rc=$?
C_ROOT=$(awk 'prev=="-C"{print; exit}{prev=$0}' "$STUB_ARGS_FILE" 2>/dev/null)
if [ "$rc" -ne 0 ]; then
  bad "codex stub (с --add-dir) — exit $rc"
elif ! grep -qx "read-only" "$STUB_ARGS_FILE"; then
  bad "codex с --add-dir: нет '-s read-only'"
elif [ "$C_ROOT" = "$ADD_DIR" ]; then
  bad "codex с --add-dir: корень = НЕОТФИЛЬТРОВАННАЯ исходная директория"
elif ! grep -qx "CROOT_HAS_NOTE=yes" "$STUB_ARGS_FILE"; then
  bad "codex с --add-dir: на момент вызова корень без отфильтрованного контекста ($C_ROOT)"
else
  ok "codex с --add-dir: read-only + корень = отфильтрованная копия с контекстом"
fi

echo "=== 3б. Frontmatter-валидация ответа (§0в.1) ==="
# Stub codex БЕЗ frontmatter → адаптер обязан отклонить ответ (exit 1).
STUB_CODEX_NOFM="$TMP_ROOT/codex-stub-nofm"
cat > "$STUB_CODEX_NOFM" <<'EOF'
#!/bin/bash
out=""; prev=""
for a in "$@"; do [ "$prev" = "-o" ] && out="$a"; prev="$a"; done
[ -n "$out" ] && printf 'ответ без frontmatter\n' > "$out"
exit 0
EOF
chmod +x "$STUB_CODEX_NOFM"
err="$TMP_ROOT/codex-nofm.err"
echo "test prompt" | STUB_ARGS_FILE="$TMP_ROOT/args-nofm" CODEX_BIN="$STUB_CODEX_NOFM" \
  bash "$ADAPTERS_DIR/codex-peer-adapter.sh" >/dev/null 2>"$err"
rc=$?
if [ "$rc" -eq 1 ] && grep -q "missing frontmatter" "$err"; then
  ok "codex: ответ без frontmatter → exit 1 с диагностикой"
else
  bad "codex: ответ без frontmatter — exit $rc ($(tail -2 "$err"))"
fi

# Тот же stub + IWE_PEER_PLAIN=1 (служебный вызов review/verify/synth) → проходит.
out="$TMP_ROOT/codex-plain.out"
echo "test prompt" | STUB_ARGS_FILE="$TMP_ROOT/args-plain" CODEX_BIN="$STUB_CODEX_NOFM" \
  IWE_PEER_PLAIN=1 bash "$ADAPTERS_DIR/codex-peer-adapter.sh" > "$out" 2>/dev/null
rc=$?
if [ "$rc" -eq 0 ] && grep -q "ответ без frontmatter" "$out"; then
  ok "codex: IWE_PEER_PLAIN=1 отключает frontmatter-проверку (служебные вызовы)"
else
  bad "codex: IWE_PEER_PLAIN=1 — exit $rc ($(tail -2 "$out"))"
fi

# Одиночный маркер '---' без закрывающего — НЕ валидный frontmatter → exit 1.
STUB_CODEX_1FM="$TMP_ROOT/codex-stub-1fm"
cat > "$STUB_CODEX_1FM" <<'EOF'
#!/bin/bash
out=""; prev=""
for a in "$@"; do [ "$prev" = "-o" ] && out="$a"; prev="$a"; done
[ -n "$out" ] && printf -- '---\nтекст без закрывающего маркера\n' > "$out"
exit 0
EOF
chmod +x "$STUB_CODEX_1FM"
err="$TMP_ROOT/codex-1fm.err"
echo "test prompt" | STUB_ARGS_FILE="$TMP_ROOT/args-1fm" CODEX_BIN="$STUB_CODEX_1FM" \
  bash "$ADAPTERS_DIR/codex-peer-adapter.sh" >/dev/null 2>"$err"
rc=$?
if [ "$rc" -eq 1 ] && grep -q "missing frontmatter" "$err"; then
  ok "codex: одиночный '---' без закрывающего → exit 1"
else
  bad "codex: одиночный '---' — exit $rc ($(tail -2 "$err"))"
fi

echo "=== 3в. Локальные фильтры без FMT (stub-CLI) ==="
UNAVAILABLE_FMT="$TMP_ROOT/fmt-does-not-exist"
STUB_ARGS_FILE="$TMP_ROOT/codex-local-filter.args"
STUB_PROMPT_FILE="$TMP_ROOT/codex-local-filter.prompt"
printf 'Проверить private key в приложенном каталоге.\n' | \
  IWE_TEMPLATE="$UNAVAILABLE_FMT" IWE_HINDSIGHT_RETAIN=0 \
  STUB_ARGS_FILE="$STUB_ARGS_FILE" STUB_PROMPT_FILE="$STUB_PROMPT_FILE" \
  CODEX_BIN="$STUB_CODEX" bash "$ADAPTERS_DIR/codex-peer-adapter.sh" \
    --add-dir "$ADD_DIR" > "$TMP_ROOT/codex-local-filter.out" 2> "$TMP_ROOT/codex-local-filter.err"
rc=$?
if [ "$rc" -eq 0 ] && grep -q 'verification material' "$STUB_PROMPT_FILE" \
   && ! grep -q 'private key' "$STUB_PROMPT_FILE" \
   && grep -qx 'CROOT_HAS_NOTE=yes' "$STUB_ARGS_FILE"; then
  ok "codex: без FMT локальные фильтры очищают промпт и каталог до вызова CLI"
else
  bad "codex: локальная фильтрация без FMT — exit $rc ($(tail -2 "$TMP_ROOT/codex-local-filter.err"))"
fi

# Имитируем неполную доставку: все файлы рядом, кроме исполнителя фильтра.
MISSING_FILTER_DIR="$TMP_ROOT/missing-filter-scripts"
mkdir -p "$MISSING_FILTER_DIR"
cp "$ADAPTERS_DIR/codex-peer-adapter.sh" "$ADAPTERS_DIR/grok-peer-adapter.sh" \
   "$ADAPTERS_DIR/peer-adapter-filter.py" "$ADAPTERS_DIR/content-filter-map.txt" \
   "$MISSING_FILTER_DIR/"
STUB_ARGS_FILE="$TMP_ROOT/codex-missing-filter.args"
printf 'private key\n' | IWE_TEMPLATE="$UNAVAILABLE_FMT" \
  STUB_ARGS_FILE="$STUB_ARGS_FILE" CODEX_BIN="$STUB_CODEX" \
  bash "$MISSING_FILTER_DIR/codex-peer-adapter.sh" > "$TMP_ROOT/codex-missing-filter.out" \
  2> "$TMP_ROOT/codex-missing-filter.err"
rc=$?
if [ "$rc" -eq 2 ] && [ ! -e "$STUB_ARGS_FILE" ] \
   && [ ! -s "$TMP_ROOT/codex-missing-filter.out" ] \
   && grep -q 'required local peer filter missing' "$TMP_ROOT/codex-missing-filter.err"; then
  ok "codex: отсутствующий локальный фильтр → отказ до вызова CLI"
else
  bad "codex: отсутствующий фильтр — exit $rc или CLI вызван"
fi

cp "$ADAPTERS_DIR/content-filter-apply.py" "$MISSING_FILTER_DIR/"
printf 'raise SystemExit(7)\n' > "$MISSING_FILTER_DIR/content-filter-apply.py"
STUB_ARGS_FILE="$TMP_ROOT/codex-failed-filter.args"
printf 'private key\n' | IWE_TEMPLATE="$UNAVAILABLE_FMT" \
  STUB_ARGS_FILE="$STUB_ARGS_FILE" CODEX_BIN="$STUB_CODEX" \
  bash "$MISSING_FILTER_DIR/codex-peer-adapter.sh" > "$TMP_ROOT/codex-failed-filter.out" \
  2> "$TMP_ROOT/codex-failed-filter.err"
rc=$?
if [ "$rc" -eq 2 ] && [ ! -e "$STUB_ARGS_FILE" ] \
   && [ ! -s "$TMP_ROOT/codex-failed-filter.out" ] \
   && grep -q 'local peer content filter failed' "$TMP_ROOT/codex-failed-filter.err"; then
  ok "codex: сбой локального фильтра → отказ до вызова CLI"
else
  bad "codex: сбой локального фильтра — exit $rc или CLI вызван"
fi

INVALID_MAP_DIR="$TMP_ROOT/invalid-map-scripts"
mkdir -p "$INVALID_MAP_DIR"
cp "$ADAPTERS_DIR/codex-peer-adapter.sh" "$ADAPTERS_DIR/peer-adapter-filter.py" \
   "$ADAPTERS_DIR/content-filter-apply.py" "$INVALID_MAP_DIR/"
printf '\377' > "$INVALID_MAP_DIR/content-filter-map.txt"
STUB_ARGS_FILE="$TMP_ROOT/codex-invalid-map.args"
printf 'private key\n' | IWE_TEMPLATE="$UNAVAILABLE_FMT" \
  STUB_ARGS_FILE="$STUB_ARGS_FILE" CODEX_BIN="$STUB_CODEX" \
  bash "$INVALID_MAP_DIR/codex-peer-adapter.sh" > "$TMP_ROOT/codex-invalid-map.out" \
  2> "$TMP_ROOT/codex-invalid-map.err"
rc=$?
if [ "$rc" -eq 2 ] && [ ! -e "$STUB_ARGS_FILE" ] \
   && [ ! -s "$TMP_ROOT/codex-invalid-map.out" ] \
   && grep -q 'local peer content filter failed' "$TMP_ROOT/codex-invalid-map.err"; then
  ok "codex: повреждённая непустая карта → отказ до вызова CLI"
else
  bad "codex: повреждённая карта — exit $rc или CLI вызван"
fi

STUB_GROK="$TMP_ROOT/grok-stub"
cat > "$STUB_GROK" <<'EOF'
#!/bin/bash
touch "$STUB_MARKER"
prev=""
for arg in "$@"; do
  if [ "$prev" = "--prompt-file" ]; then cat "$arg" > "$STUB_PROMPT_FILE"; fi
  prev="$arg"
done
printf -- '---\nturn: 1\nrole: peer\n---\nstub reply\n'
EOF
chmod +x "$STUB_GROK"
STUB_MARKER="$TMP_ROOT/grok-local-filter.marker"
STUB_PROMPT_FILE="$TMP_ROOT/grok-local-filter.prompt"
printf 'Проверить private key.\n' | IWE_TEMPLATE="$UNAVAILABLE_FMT" \
  STUB_MARKER="$STUB_MARKER" STUB_PROMPT_FILE="$STUB_PROMPT_FILE" GROK_BIN="$STUB_GROK" \
  bash "$ADAPTERS_DIR/grok-peer-adapter.sh" > "$TMP_ROOT/grok-local-filter.out" \
  2> "$TMP_ROOT/grok-local-filter.err"
rc=$?
if [ "$rc" -eq 0 ] && [ -e "$STUB_MARKER" ] \
   && grep -q 'verification material' "$STUB_PROMPT_FILE" \
   && ! grep -q 'private key' "$STUB_PROMPT_FILE"; then
  ok "grok: без FMT локальный фильтр очищает промпт до вызова CLI-заглушки"
else
  bad "grok: локальная фильтрация без FMT — exit $rc ($(tail -2 "$TMP_ROOT/grok-local-filter.err"))"
fi

STUB_MARKER="$TMP_ROOT/grok-missing-filter.marker"
printf 'private key\n' | IWE_TEMPLATE="$UNAVAILABLE_FMT" \
  STUB_MARKER="$STUB_MARKER" GROK_BIN="$STUB_GROK" \
  bash "$MISSING_FILTER_DIR/grok-peer-adapter.sh" > "$TMP_ROOT/grok-missing-filter.out" \
  2> "$TMP_ROOT/grok-missing-filter.err"
rc=$?
if [ "$rc" -eq 2 ] && [ ! -e "$STUB_MARKER" ] \
   && [ ! -s "$TMP_ROOT/grok-missing-filter.out" ] \
   && grep -q 'local peer content filter failed' "$TMP_ROOT/grok-missing-filter.err"; then
  ok "grok: сбой локального фильтра → отказ до вызова CLI-заглушки"
else
  bad "grok: сбой локального фильтра — exit $rc или CLI вызван"
fi

echo "=== 4. Claude: коды результата (stub-CLI) ==="
if [ "${RUN_CLAUDE_STUBS:-1}" = "1" ]; then
CLAUDE_STUB_DIR="$TMP_ROOT/claude-stubs"
mkdir -p "$CLAUDE_STUB_DIR"
CLAUDE_REPLY_FILE="$TMP_ROOT/claude-reply"
printf '%s\n' '---' 'turn: 1' 'role: peer' '---' 'Содержательный ответ заглушки.' > "$CLAUDE_REPLY_FILE"
cat > "$CLAUDE_STUB_DIR/claude" <<'EOF'
#!/bin/bash
if [ "${1:-}" = "--version" ]; then
  echo 'claude-test-stub'
  exit 0
fi
case "$CLAUDE_STUB_SCENARIO" in
  reply) cat "$CLAUDE_REPLY_FILE" ;;
  auth) echo 'Not logged in · Please run /login' >&2 ;;
  empty) : ;;
  *) exit 99 ;;
esac
exit "$CLAUDE_STUB_EXIT"
EOF
# The adapter probes network availability on CLI failure. Keep this suite local:
# this stub serves only that diagnostic probe and never contacts a provider.
cat > "$CLAUDE_STUB_DIR/curl" <<'EOF'
#!/bin/bash
exit 0
EOF
chmod +x "$CLAUDE_STUB_DIR/claude" "$CLAUDE_STUB_DIR/curl"

check_claude_result() { # <scenario> <CLI exit> <adapter exit> <diagnostic fragment>
  local scenario="$1" cli_rc="$2" want_rc="$3" diagnostic="$4"
  local out="$TMP_ROOT/claude-$scenario-$cli_rc.out"
  local err="$TMP_ROOT/claude-$scenario-$cli_rc.err"
  local rc
  printf '%s\n' 'test prompt' | PATH="$CLAUDE_STUB_DIR:$PATH" \
    CLAUDE_BIN="$CLAUDE_STUB_DIR/claude" CLAUDE_STUB_SCENARIO="$scenario" \
    CLAUDE_STUB_EXIT="$cli_rc" CLAUDE_REPLY_FILE="$CLAUDE_REPLY_FILE" \
    IWE_PEER_PLAIN=0 bash "$ADAPTERS_DIR/claude-peer-adapter.sh" > "$out" 2> "$err"
  rc=$?
  if [ "$rc" -ne "$want_rc" ]; then
    bad "claude $scenario / CLI exit $cli_rc: exit $rc, ожидался $want_rc ($(tail -2 "$err"))"
  elif [ "$want_rc" -eq 0 ]; then
    if cmp -s "$CLAUDE_REPLY_FILE" "$out"; then
      ok "claude: успешный peer-ответ сохранён целиком"
    else
      bad "claude: успешный ответ потерян или изменён"
    fi
  elif [ -s "$out" ] || ! grep -qF "$diagnostic" "$err"; then
    bad "claude $scenario / CLI exit $cli_rc: вывод утёк или отсутствует диагностика ($(tail -2 "$err"))"
  else
    ok "claude $scenario / CLI exit $cli_rc → adapter exit $want_rc, stdout пуст"
  fi
}

check_claude_result reply 0 0 '-'
for cli_rc in 1 2 3 4 5 6 7 142; do
  check_claude_result reply "$cli_rc" 1 "cli_exit=$cli_rc "
done
check_claude_result auth 0 6 'looks unauthenticated'
check_claude_result empty 0 7 'no substantive response'
else
  echo "SKIP: Claude adapter checks (RUN_CLAUDE_STUBS=0)"
fi

echo "---"
echo "Итого: PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
