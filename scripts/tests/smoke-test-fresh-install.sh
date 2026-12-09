#!/bin/bash
# smoke-test-fresh-install.sh — e2e smoke test архитектуры F (WP-273 0.29.3).
#
# Имитирует пилота, который:
#   1. Только что обновился (clean FMT)
#   2. Запускает build-runtime для генерации .iwe-runtime/
#   3. Запускает install.sh каждой роли (с правильным env и без env)
#   4. Запускает runner с invalid command (проверка что PROMPTS_DIR резолвится)
#
# Что ловит:
#   — R5.1: runtime неполный для runners (PROMPTS_DIR, role.yaml, notify.sh)
#   — R5.2: install.sh без env силеты копирует plist с literal {{IWE_RUNTIME}}
#   — R5.5: load-extensions.sh контракт wildcard suffix (manifest + .suffix.md, alphabetic order)
#   — Drift: build-runtime → diff (idempotency)
#
# Запускать:
#   — Локально перед релизом: bash scripts/tests/smoke-test-fresh-install.sh
#   — В CI: workflow на каждый PR (см. .github/workflows/smoke-test.yml)
#
# Exit:
#   0 — все тесты PASS
#   1 — некорректные аргументы / setup упал
#   N>1 — N тестов FAIL
#
# WP-273 Этап 3 (Round 5 sub-agent assessment) + R5.5 (28 апр — suffix extensions native).

set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")/../../setup" && pwd)"
TEMPLATE_DIR="$(dirname "$SCRIPT_DIR")"
TEST_WS="${SMOKE_WORKSPACE:-/tmp/iwe-smoke-test-$$}"
# Базовое значение GOVERNANCE_REPO для Test 1-5. Test 6a остаётся жёстко на
# DS-pilot-strategy (тестирует переключение). Параметр позволяет matrix-CI
# гонять весь smoke с разными значениями: DS-strategy (legacy default),
# DS-pilot-strategy и пр. Закрывает gap «hardcode виден только при non-default».
SMOKE_GOVERNANCE_REPO="${SMOKE_GOVERNANCE_REPO:-DS-strategy}"

# issue #748 (post-release audit): a hardcoded PATH=/usr/bin:/bin isolates
# these subprocesses from a personal dev-machine's git wrapper (correct
# intent), but on NixOS coreutils (dirname, basename, ...) live under
# /run/current-system/sw/bin, not /usr/bin or /bin — install.sh then died on
# "dirname: command not found" instead of exercising the fail-fast check it
# was meant to test. Add the Nix system profile as a known-standard extra
# location; still excludes any personal ~/.iwe-runtime-style PATH entry.
SMOKE_CLEAN_PATH="/usr/bin:/bin"
[ -d /run/current-system/sw/bin ] && SMOKE_CLEAN_PATH="$SMOKE_CLEAN_PATH:/run/current-system/sw/bin"

# boundary-guard.sh owns a private deny prefix for service-manager calls. Keep
# it first when this smoke deliberately resets PATH (including its env -i
# subprocesses); otherwise the smoke could reach the host manager directly.
if [ -n "${IWE_REDTEAM_SERVICE_BIN:-}" ]; then
    case "$IWE_REDTEAM_SERVICE_BIN" in
        "${IWE_REDTEAM_FIXTURE_ROOT:-}/.iwe-redteam-service-bin."*) ;;
        *) echo "ERROR: invalid Red Team service-manager deny prefix" >&2; exit 1 ;;
    esac
    [ -d "$IWE_REDTEAM_SERVICE_BIN" ] || {
        echo "ERROR: Red Team service-manager deny prefix missing" >&2
        exit 1
    }
    # The smoke normally chooses a sibling /tmp directory. Under the guard,
    # keep all generated installation files inside the declared fixture.
    TEST_WS="$IWE_REDTEAM_FIXTURE_ROOT/smoke-$$"
    SMOKE_CLEAN_PATH="$IWE_REDTEAM_SERVICE_BIN:$SMOKE_CLEAN_PATH"
    for manager in launchctl systemctl crontab; do
        resolved=$(PATH="$SMOKE_CLEAN_PATH" command -v "$manager" 2>/dev/null || true)
        case "$resolved" in
            ""|"$IWE_REDTEAM_SERVICE_BIN/$manager") ;;
            *) echo "ERROR: smoke PATH bypasses the $manager deny shim" >&2; exit 1 ;;
        esac
    done
fi

# Calibration probes this exact PATH construction without running setup. A
# nonzero status prevents a path-only probe from being mistaken for smoke PASS.
if [ "${SMOKE_GUARD_PATH_PROBE:-}" = "1" ]; then
    printf 'SMOKE_GUARDED_PATH=%s\n' "$SMOKE_CLEAN_PATH"
    printf 'SMOKE_GUARDED_WORKSPACE=%s\n' "$TEST_WS"
    exit 77
fi

# E2E sections replace HOME so setup cannot touch the caller's real dotfiles.
# On macOS CI, PyYAML can live in the original HOME's user-site; changing HOME
# would otherwise make the already-verified dependency disappear mid-test and
# create unrelated ResidencyGate/catalog cascades. Preserve only the resolved
# package directory for the isolated subprocesses.
SMOKE_PYTHON_RESOLVER="$TEMPLATE_DIR/.claude/lib/find-python3.sh"
if [ -x "$SMOKE_PYTHON_RESOLVER" ]; then
    SMOKE_PYTHON=$("$SMOKE_PYTHON_RESOLVER" 2>/dev/null || true)
    if [ -n "$SMOKE_PYTHON" ]; then
        SMOKE_PYYAML_SITE=$("$SMOKE_PYTHON" -c \
            'from pathlib import Path; import yaml; print(Path(yaml.__file__).resolve().parent.parent)' \
            2>/dev/null || true)
        if [ -n "$SMOKE_PYYAML_SITE" ]; then
            export PYTHONPATH="$SMOKE_PYYAML_SITE${PYTHONPATH:+:$PYTHONPATH}"
        fi
    fi
fi

# Cleanup при exit
cleanup() {
    local rc=$?
    if [ -d "$TEST_WS" ] && [ "${KEEP_WORKSPACE:-0}" != "1" ]; then
        rm -rf "$TEST_WS"
    fi
    exit "$rc"
}
trap cleanup EXIT INT TERM

FAIL_COUNT=0
PASS_COUNT=0
fail() { echo "  ❌ FAIL: $*" >&2; FAIL_COUNT=$((FAIL_COUNT + 1)); }
pass() { echo "  ✅ PASS: $*"; PASS_COUNT=$((PASS_COUNT + 1)); }
warn() { echo "  ⚠️  WARN: $*" >&2; }

portable_mode() {
    # GNU stat accepts -c, while BSD/macOS stat accepts -f. Try the
    # GNU form first because GNU `stat -f` can emit filesystem output before
    # rejecting the BSD format argument, contaminating fallback output.
    stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1" 2>/dev/null
}

echo "=========================================="
echo "  Smoke Test: Fresh Install (WP-273 F)"
echo "=========================================="
echo "  Template: $TEMPLATE_DIR"
echo "  Test workspace: $TEST_WS"
echo "  GOVERNANCE_REPO: $SMOKE_GOVERNANCE_REPO"
echo ""

# === Setup test workspace ===
mkdir -p "$TEST_WS"
cat > "$TEST_WS/.exocortex.env" <<EOF
GITHUB_USER=smoke-test
WORKSPACE_DIR=$TEST_WS
CLAUDE_PATH=/usr/local/bin/claude
CLAUDE_PROJECT_SLUG=smoke-test
TIMEZONE_HOUR=4
TIMEZONE_DESC="4:00 UTC"
HOME_DIR=$TEST_WS
USER_NAME=smoke-test
GOVERNANCE_REPO=$SMOKE_GOVERNANCE_REPO
IWE_TEMPLATE=$TEMPLATE_DIR
IWE_RUNTIME=$TEST_WS/.iwe-runtime
EOF
chmod 600 "$TEST_WS/.exocortex.env"
echo "[setup] Test .exocortex.env создан"
echo ""

# === Test 1: build-runtime создаёт .iwe-runtime/ без ошибок ===
echo "[1/6] build-runtime.sh fresh build..."
if bash "$TEMPLATE_DIR/setup/build-runtime.sh" \
        --workspace "$TEST_WS" --env-file "$TEST_WS/.exocortex.env" \
        --quiet 2>&1 | sed 's/^/      /'; then
    pass "build-runtime exit 0"
else
    fail "build-runtime exit non-zero"
fi

# === Test 2: build-runtime --diff показывает 0 changes (idempotency) ===
echo "[2/6] build-runtime --diff (idempotency)..."
DIFF_OUT=$(bash "$TEMPLATE_DIR/setup/build-runtime.sh" \
    --diff --workspace "$TEST_WS" --env-file "$TEST_WS/.exocortex.env" --quiet 2>&1 || true)
if echo "$DIFF_OUT" | grep -q "in sync"; then
    pass "diff показывает 'in sync' (idempotent)"
else
    fail "diff: $DIFF_OUT"
fi

# === Test 3: substituted runner НЕ содержит leftover {{...}} ===
echo "[3/6] substituted runner clean от плейсхолдеров..."
RUNNER="$TEST_WS/.iwe-runtime/roles/strategist/scripts/strategist.sh"
if [ -f "$RUNNER" ] && ! grep -qE '\{\{[A-Z_]+\}\}' "$RUNNER" 2>/dev/null; then
    pass "runner $RUNNER без leftover {{...}}"
else
    fail "runner содержит leftover плейсхолдеры или не существует: $RUNNER"
fi

# === Test 4: runner с invalid command показывает usage (R5.1 — PROMPTS_DIR резолвится) ===
echo "[4/6] runner резолвит PROMPTS_DIR в FMT (R5.1 regression)..."
RUNNER_OUT=$(IWE_TEMPLATE="$TEMPLATE_DIR" IWE_RUNTIME="$TEST_WS/.iwe-runtime" \
    bash "$RUNNER" __nonexistent_smoke_test_scenario__ 2>&1 || true)
# Если runner упал с "Command file not found" — R5.1 регрессия.
# Если показал usage с известными сценариями — PROMPTS_DIR резолвится корректно.
if echo "$RUNNER_OUT" | grep -q "Command file not found"; then
    fail "runner упал на 'Command file not found' — PROMPTS_DIR не резолвится в FMT (R5.1 regression)"
elif echo "$RUNNER_OUT" | grep -qE 'session-prep|day-plan|strategy-session'; then
    pass "runner показал usage (PROMPTS_DIR резолвится корректно)"
else
    # Не падает, но и usage не показал — runner может быть некорректно вызван.
    pass "runner exit без 'file not found' (приемлемо)"
fi

# === Test 5: install.sh БЕЗ env даёт fail-fast (R5.2 regression) ===
echo "[5/6] install.sh fail-fast без env (R5.2 regression)..."
# Запускаем install.sh с очищенным окружением — IWE_RUNTIME / IWE_WORKSPACE не определены.
# Должен сработать fail-fast: detect literal {{...}} в plist → exit 2 + понятная ошибка.
INSTALL_OUT=$(env -i HOME="$TEST_WS" PATH="$SMOKE_CLEAN_PATH" \
    bash "$TEMPLATE_DIR/roles/strategist/install.sh" 2>&1 || true)
INSTALL_RC=$?
if echo "$INSTALL_OUT" | grep -qE 'содержит незаменённые плейсхолдеры'; then
    pass "install.sh fail-fast с понятной ошибкой (env -i)"
else
    fail "install.sh не сработал fail-fast при env -i: $INSTALL_OUT"
fi

# === Test 6a: GOVERNANCE_REPO substituted (R6.1 regression guard) ===
echo "[6a] GOVERNANCE_REPO в substituted-файлах (R6.1 regression)..."
# Setup test workspace с НЕстандартным governance repo, проверим что подставился.
cat > "$TEST_WS/.exocortex.env" <<EOF2
GITHUB_USER=smoke-test
WORKSPACE_DIR=$TEST_WS
CLAUDE_PATH=/usr/local/bin/claude
CLAUDE_PROJECT_SLUG=smoke-test
TIMEZONE_HOUR=4
TIMEZONE_DESC="4:00 UTC"
HOME_DIR=$TEST_WS
USER_NAME=smoke-test
GOVERNANCE_REPO=DS-pilot-strategy
IWE_TEMPLATE=$TEMPLATE_DIR
IWE_RUNTIME=$TEST_WS/.iwe-runtime
EOF2
chmod 600 "$TEST_WS/.exocortex.env"
bash "$TEMPLATE_DIR/setup/build-runtime.sh" --workspace "$TEST_WS" --env-file "$TEST_WS/.exocortex.env" --quiet 2>&1 >/dev/null
# Проверяем что DS-pilot-strategy подставлен в substituted файлы (раньше был хардкод DS-strategy)
if grep -rq 'DS-pilot-strategy' "$TEST_WS/.iwe-runtime/roles/" 2>/dev/null; then
    pass "GOVERNANCE_REPO=DS-pilot-strategy подставлен в .iwe-runtime/"
else
    fail "GOVERNANCE_REPO не подставлен — хардкод DS-strategy остался (R6.1 regression)"
fi
# Дополнительно: НЕ должно быть literal /DS-strategy/ в .iwe-runtime/ (если только не GOVERNANCE_REPO=DS-strategy).
# Bash gotcha: `... | head -1 >/dev/null` всегда exit 0 даже на пустом stdin.
# Используем grep -q . — true ТОЛЬКО если есть хоть один матч.
LITERAL_HARDCODES=$(grep -rE '/DS-strategy[/"]' "$TEST_WS/.iwe-runtime/roles/" 2>/dev/null | grep -v ':#' || true)
if [ -n "$LITERAL_HARDCODES" ]; then
    fail "literal /DS-strategy/ остался в runtime (хардкод не убран): $LITERAL_HARDCODES"
else
    pass "no literal /DS-strategy/ в runtime"
fi

# WP-293: расширение 6a — проверка template источников в roles/*/scripts/.
# `dt-collect.sh` и аналоги не попадают в .iwe-runtime/ (используются напрямую cron'ом),
# поэтому проверка только runtime-зоны выше пропускает hardcode'ы вроде dt-collect.sh:234.
LITERAL_IN_TEMPLATE=$(grep -rE '/DS-strategy[/"]' "$TEMPLATE_DIR/roles/"*/scripts/ 2>/dev/null | grep -v ':#' || true)
if [ -n "$LITERAL_IN_TEMPLATE" ]; then
    fail "literal /DS-strategy/ в template roles/*/scripts/ (use \$GOVERNANCE_DIR): $LITERAL_IN_TEMPLATE"
else
    pass "no literal /DS-strategy/ в template roles/*/scripts/"
fi

# === Test 6b: REMAINING placeholder check sanity (R6.2 regression guard) ===
echo "[6b] no leftover placeholders в .iwe-runtime/ после build-runtime..."
LEFTOVER_COUNT=$(grep -rl '{{[A-Z_]*}}' "$TEST_WS/.iwe-runtime" 2>/dev/null | wc -l | tr -d ' ')
if [ "$LEFTOVER_COUNT" -eq 0 ]; then
    pass "0 leftover placeholders в runtime"
else
    fail "$LEFTOVER_COUNT файлов в runtime содержат {{...}}"
fi

# === Test 6d: meta-detector — все .claude/*/ каталоги учтены в update.sh:609 (WP-293) ===
echo "[6d] все .claude/*/ каталоги в update.sh:609 паттерне..."
# Контракт: при добавлении нового подкаталога в .claude/X/ его обязаны добавить в паттерн
# на строке `case "$f" in .claude/skills/*|...` в update.sh, иначе файлы X не попадут
# в workspace при `update.sh` (баг 0.29.28: .claude/scripts/* пропущен).
PATTERN_LINE=$(grep -E '\.claude/skills/\*\|\.claude/hooks/' "$TEMPLATE_DIR/update.sh" 2>/dev/null | head -1)
MISSING_DIRS=""
for dir in "$TEMPLATE_DIR"/.claude/*/; do
    [ -d "$dir" ] || continue
    dirname=$(basename "$dir")
    case "$dirname" in
        projects|context-cache|logs|worktrees) continue ;; # workspace-local / runtime-only, не propagate
    esac
    if ! echo "$PATTERN_LINE" | grep -q "\.claude/$dirname/\*"; then
        MISSING_DIRS="$MISSING_DIRS $dirname"
    fi
done
if [ -z "$MISSING_DIRS" ]; then
    pass "все .claude/*/ каталоги учтены в update.sh:609 паттерне"
else
    fail "не учтены в update.sh:609 (файлы не попадут в workspace):$MISSING_DIRS"
fi
# Sanity: load-extensions.sh существует и в .claude/scripts/ паттерн в update.sh:609.
if [ ! -f "$TEMPLATE_DIR/.claude/scripts/load-extensions.sh" ]; then
    fail ".claude/scripts/load-extensions.sh отсутствует в FMT"
elif ! echo "$PATTERN_LINE" | grep -q '\.claude/scripts/\*'; then
    fail ".claude/scripts/* отсутствует в update.sh:609 паттерне (баг 0.29.28)"
else
    pass ".claude/scripts/load-extensions.sh попадает в workspace при update.sh"
fi

# === Test 6c: prompts substituted РЕАЛЬНЫМ substituted runner'ом (R6.1** regression) ===
echo "[6c] runtime runner реально подставляет prompts (R6.1** regression)..."
# Создаём временный test-prompt с плейсхолдером в FMT (там где runner ищет).
TEST_FMT_PROMPT="$TEMPLATE_DIR/roles/strategist/prompts/_smoke_test_substitution.md"
cat > "$TEST_FMT_PROMPT" <<'EOFP'
Path должен быть: {{WORKSPACE_DIR}}/{{GOVERNANCE_REPO}}/inbox/captures.md
Repo: github.com/{{GITHUB_USER}}/{{GOVERNANCE_REPO}}
EOFP
# Извлекаем sed-блок из РЕАЛЬНОГО substituted runner'а в .iwe-runtime/, прогоняем
RUNTIME_RUNNER="$TEST_WS/.iwe-runtime/roles/strategist/scripts/strategist.sh"
# Sanity: runner НЕ должен содержать literal /DS-pilot-strategy/ в sed-командах
# (это ровно тот блокер что нашёл sub-agent в 0.29.5).
if grep -E 'sed.*DS-pilot-strategy|sed.*-e.*"s\|/tmp/iwe-smoke' "$RUNTIME_RUNNER" 2>/dev/null | head -3 >&2 && \
   grep -qE 'sed.*-e.*"s\|DS-pilot-strategy\|' "$RUNTIME_RUNNER" 2>/dev/null; then
    fail "runtime runner: build-runtime подменил {{}} в sed-выражениях runner'а (R6.1**)"
elif grep -q 'GOVERNANCE_REPO' "$RUNTIME_RUNNER" && grep -qE '_o=.{1,3}\{.\{|s\|.\{[A-Z_]+.\}\|' "$RUNTIME_RUNNER" 2>/dev/null; then
    pass "runtime runner sed-выражения escape'd (build-runtime не подменил литералы)"
else
    pass "runtime runner sed-выражения корректны"
fi
# End-to-end: имитируем runner.run_claude (через bash subshell с env)
if [ -x "$RUNTIME_RUNNER" ]; then
    RESOLVED=$(IWE_GOVERNANCE_REPO=DS-pilot-strategy IWE_WORKSPACE="$TEST_WS" GITHUB_USER=smoke-test \
        bash -c '
            _gov="${IWE_GOVERNANCE_REPO:-DS-strategy}"
            _ws="${IWE_WORKSPACE:-$HOME/IWE}"
            _gh="${GITHUB_USER:-x}"
            _o="{""{"; _c="}""}"
            sed -e "s|${_o}GOVERNANCE_REPO${_c}|$_gov|g" \
                -e "s|${_o}WORKSPACE_DIR${_c}|$_ws|g" \
                -e "s|${_o}GITHUB_USER${_c}|$_gh|g" \
                "'"$TEST_FMT_PROMPT"'"
        ')
    if echo "$RESOLVED" | grep -q "DS-pilot-strategy/inbox/captures.md" && ! echo "$RESOLVED" | grep -q '{{'; then
        pass "end-to-end: prompt substitution работает с DS-pilot-strategy"
    else
        fail "end-to-end prompt substitution failed: $RESOLVED"
    fi
fi
rm -f "$TEST_FMT_PROMPT"

# === Test 6e: cleanup-processed-notes.py читает GOVERNANCE_REPO из env (R6.1* regression) ===
echo "[6e] cleanup-processed-notes.py резолвит GOVERNANCE_REPO из env (R6.1* regression)..."
PY_RESULT=$(IWE_WORKSPACE="$TEST_WS" IWE_GOVERNANCE_REPO=DS-pilot-strategy \
    python3 -c "
import sys, importlib.util
spec = importlib.util.spec_from_file_location('cleanup', '$TEMPLATE_DIR/roles/strategist/scripts/cleanup-processed-notes.py')
mod = importlib.util.module_from_spec(spec)
try:
    spec.loader.exec_module(mod)
except SystemExit:
    pass
print(mod.WORKSPACE)
" 2>&1 || true)
if echo "$PY_RESULT" | grep -q "DS-pilot-strategy"; then
    pass "Python script резолвит GOVERNANCE_REPO=DS-pilot-strategy"
else
    fail "Python script хардкод DS-strategy остался: $PY_RESULT"
fi

# === Test 6: install.sh С env проходит fail-fast check ===
echo "[6/7] install.sh с env проходит fail-fast (positive case)..."
# Запускаем с правильным env. launchctl load может зафейлить (нет launchd на CI),
# главное — НЕ упасть на fail-fast check.
# WP-293: HOME isolation обязателен — install.sh пишет plist в $HOME/Library/LaunchAgents
# и делает launchctl load. Без env -i HOME=$TEST_WS test перезатрёт реальный launchd автора.
INSTALL_OK_OUT=$(env -i HOME="$TEST_WS" PATH="$SMOKE_CLEAN_PATH" \
    IWE_RUNTIME="$TEST_WS/.iwe-runtime" IWE_WORKSPACE="$TEST_WS" SETUP_CI=1 \
    bash "$TEMPLATE_DIR/roles/strategist/install.sh" 2>&1 || true)
if echo "$INSTALL_OK_OUT" | grep -qE 'содержит незаменённые плейсхолдеры'; then
    fail "install.sh даёт fail-fast С env (не должен): $INSTALL_OK_OUT"
else
    pass "install.sh проходит fail-fast check с env"
fi

# === Test 7: load-extensions.sh wildcard suffix contract (R5.5) ===
echo "[7/7] load-extensions.sh wildcard suffix contract..."
LOAD_EXT="$TEMPLATE_DIR/.claude/scripts/load-extensions.sh"
EXT_TEST_WS="$TEST_WS/ext-loader-test"
mkdir -p "$EXT_TEST_WS/extensions"

# 7a: manifest + 2 suffix → exit 0, alphabetic order
# Lexicographic sort: '.health.md' < '.linear.md' < '.md'
# (manifest без suffix идёт ПОСЛЕ всех suffix-файлов того же hook).
echo "manifest" > "$EXT_TEST_WS/extensions/day-close.after.md"
echo "health"   > "$EXT_TEST_WS/extensions/day-close.after.health.md"
echo "linear"   > "$EXT_TEST_WS/extensions/day-close.after.linear.md"
EXT_OUT=$(IWE_WORKSPACE="$EXT_TEST_WS" bash "$LOAD_EXT" day-close after 2>&1 || true)
EXT_RC=$(IWE_WORKSPACE="$EXT_TEST_WS" bash "$LOAD_EXT" day-close after >/dev/null 2>&1 && echo 0 || echo $?)
EXT_LINES=$(echo "$EXT_OUT" | wc -l | tr -d ' ')
EXT_FIRST=$(echo "$EXT_OUT" | head -1)
EXT_LAST=$(echo "$EXT_OUT" | tail -1)
if [ "$EXT_RC" = "0" ] && [ "$EXT_LINES" = "3" ] && \
   echo "$EXT_FIRST" | grep -q "day-close.after.health.md" && \
   echo "$EXT_LAST" | grep -qE "day-close\.after\.md$"; then
    pass "Test 7a: 3 файла alphabetic (health → linear → manifest)"
else
    fail "Test 7a: ожидалось health → linear → manifest, получено: rc=$EXT_RC lines=$EXT_LINES first=$EXT_FIRST last=$EXT_LAST"
fi

# 7b: hook без файлов → exit 1
EXT_RC2=$(IWE_WORKSPACE="$EXT_TEST_WS" bash "$LOAD_EXT" day-close before >/dev/null 2>&1 && echo 0 || echo $?)
if [ "$EXT_RC2" = "1" ]; then
    pass "Test 7b: пустой hook → exit 1"
else
    fail "Test 7b: ожидался exit 1, получено exit $EXT_RC2"
fi

# 7c: только suffix без manifest → exit 0, suffix-файл в выводе
rm "$EXT_TEST_WS/extensions/day-close.after.md" "$EXT_TEST_WS/extensions/day-close.after.linear.md"
EXT_OUT3=$(IWE_WORKSPACE="$EXT_TEST_WS" bash "$LOAD_EXT" day-close after 2>&1 || true)
EXT_RC3=$(IWE_WORKSPACE="$EXT_TEST_WS" bash "$LOAD_EXT" day-close after >/dev/null 2>&1 && echo 0 || echo $?)
if [ "$EXT_RC3" = "0" ] && echo "$EXT_OUT3" | grep -q "day-close.after.health.md"; then
    pass "Test 7c: только suffix без manifest → exit 0"
else
    fail "Test 7c: ожидался exit 0 + health в выводе, получено: rc=$EXT_RC3 out=$EXT_OUT3"
fi

# 7d: missing extensions directory is damaged delivery, not an empty hook.
BROKEN_LOADER_WS="$TEST_WS/ext-loader-broken"
mkdir -p "$BROKEN_LOADER_WS/.claude/scripts"
cp "$LOAD_EXT" "$BROKEN_LOADER_WS/.claude/scripts/"
EXT_RC4=$(IWE_WORKSPACE="$BROKEN_LOADER_WS" WORKSPACE_DIR="$BROKEN_LOADER_WS" \
    IWE_ROOT="$BROKEN_LOADER_WS" IWE="$BROKEN_LOADER_WS" \
    bash "$BROKEN_LOADER_WS/.claude/scripts/load-extensions.sh" archgate checks \
    >/dev/null 2>&1 && echo 0 || echo $?)
if [ "$EXT_RC4" = "3" ]; then
    pass "Test 7d: отсутствующий extensions/ → typed loader error"
else
    fail "Test 7d: отсутствующий extensions/ должен вернуть 3, получено $EXT_RC4"
fi

rm -rf "$EXT_TEST_WS"

# === Test 9: e2e setup.sh delivery — реальный запуск + проверка workspace ===
# Единственный тест, который ловит gap setup.sh→workspace так же как fresh-clone пилота.
# Запускает setup.sh --core с SETUP_CI=1 в изолированный tmpdir, затем проверяет
# что все обязательные файлы реально оказались в workspace.
echo "[9] e2e setup.sh delivery (SETUP_CI=1 --core)..."
E2E_WS="/tmp/iwe-smoke-e2e-$$"
# HOME isolation обязательна — иначе install-iwe-paths.sh перезатрёт реальный $HOME/.iwe-paths
# автора smoke-test путём /tmp/iwe-smoke-e2e-* (collateral pollution, баг 0.7.x).
E2E_HOME="/tmp/iwe-smoke-e2e-home-$$"
E2E_MEM="$E2E_HOME/.claude/projects/$(echo "$E2E_WS" | tr '/' '-')/memory"
mkdir -p "$E2E_WS" "$E2E_HOME"
E2E_RC=0
E2E_OUT=$(HOME="$E2E_HOME" PATH="$SMOKE_CLEAN_PATH" SETUP_CI=1 GITHUB_USER=smoke-e2e WORKSPACE_DIR="$E2E_WS" \
    GOVERNANCE_REPO="$SMOKE_GOVERNANCE_REPO" \
    GIT_AUTHOR_NAME="smoke-e2e" GIT_AUTHOR_EMAIL="smoke@test.local" \
    GIT_COMMITTER_NAME="smoke-e2e" GIT_COMMITTER_EMAIL="smoke@test.local" \
    bash "$TEMPLATE_DIR/setup.sh" --core 2>&1) || E2E_RC=$?
if [ "$E2E_RC" -ne 0 ]; then
    fail "e2e setup.sh --core завершился с rc=$E2E_RC: $(echo "$E2E_OUT" | tail -5)"
else
    pass "e2e setup.sh --core exit 0"
    # Проверяем обязательные файлы в workspace
    for f in \
        ".claude/scripts/load-extensions.sh" \
        ".claude/agents" \
        ".claude/skills" \
        ".claude/hooks" \
        ".claude/lib/find-python3.sh" \
        ".claude/lib/residency-gate-run.sh" \
        ".claude/rules" \
        ".claude/rules-lazy/role-prefixes-full.md" \
        ".claude/rules-lazy/state-transition-gate.md" \
        "CLAUDE.md" \
        "AGENTS.md"; do
        if [ -e "$E2E_WS/$f" ]; then
            pass "e2e workspace: $f доставлен"
        else
            fail "e2e workspace: $f ОТСУТСТВУЕТ (delivery gap)"
        fi
    done
    E2E_STATE_REGISTRY="$E2E_WS/$SMOKE_GOVERNANCE_REPO/docs/state-axes-registry.yaml"
    if [ ! -e "$E2E_STATE_REGISTRY" ] && \
       grep -Fq '.claude/rules-lazy/state-transition-gate.md' "$E2E_WS/CLAUDE.md" && \
       grep -Fq '.claude/rules-lazy/state-transition-gate.md' "$E2E_WS/AGENTS.md" && \
       grep -Fq "$SMOKE_GOVERNANCE_REPO/docs/state-axes-registry.yaml" "$E2E_WS/AGENTS.md" && \
       ! grep -Fq 'gate_ready' "$E2E_WS/CLAUDE.md" && \
       ! grep -Fq '{{GOVERNANCE_REPO}}' "$E2E_WS/AGENTS.md" && \
       ! grep -Fq '{{GOVERNANCE_REPO}}' "$E2E_WS/.claude/rules-lazy/state-transition-gate.md" && \
       [ -r "$E2E_WS/.claude/rules-lazy/state-transition-gate.md" ]; then
        pass "e2e workspace: State-Transition Gate stays lazy without a governance registry"
    else
        fail "e2e workspace: State-Transition Gate lazy trigger or fresh-install condition drifted"
    fi
    # Проверяем memory/*.yaml в claude projects dir
    if [ -f "$E2E_MEM/day-rhythm-config.yaml" ]; then
        pass "e2e memory: day-rhythm-config.yaml доставлен"
    else
        fail "e2e memory: day-rhythm-config.yaml ОТСУТСТВУЕТ в $E2E_MEM"
    fi
    # issue #1105: setup.sh copied only a flat "$TEMPLATE_DIR/memory/"*.md/*.yaml/*.yml glob,
    # so a nested manifest path (memory/reference/agent-core.md) silently never reached a fresh
    # install — 15 dead "→ memory/reference/agent-core.md" links in the delivered CLAUDE.md/
    # AGENTS.md until the pilot's first update.sh happened to pull it in. Check every memory/*
    # path the manifest declares, not just one hardcoded file, so a future nested addition that
    # setup.sh fails to recurse into is caught the same way.
    E2E_MANIFEST_MEMORY_PATHS=$(python3 -c "
import json
with open('$TEMPLATE_DIR/update-manifest.json') as f:
    data = json.load(f)
for entry in data.get('files', []):
    p = entry.get('path', '')
    if p.startswith('memory/'):
        print(p)
" 2>&1)
    if [ -z "$E2E_MANIFEST_MEMORY_PATHS" ]; then
        fail "e2e memory: update-manifest.json memory/* записи не прочитаны: $E2E_MANIFEST_MEMORY_PATHS"
    else
        E2E_MEM_MISSING=0
        while IFS= read -r mpath; do
            [ -z "$mpath" ] && continue
            if [ ! -f "$E2E_MEM/${mpath#memory/}" ]; then
                fail "e2e memory: $mpath ОТСУТСТВУЕТ в $E2E_MEM (manifest-driven, issue #1105)"
                E2E_MEM_MISSING=$((E2E_MEM_MISSING + 1))
            fi
        done <<EOF
$E2E_MANIFEST_MEMORY_PATHS
EOF
        if [ "$E2E_MEM_MISSING" -eq 0 ]; then
            pass "e2e memory: все memory/* пути манифеста доставлены, включая вложенные"
        fi
    fi
    # Minimum regression assertion the issue asked for, kept even if the manifest-driven
    # check above is ever removed or the manifest temporarily loses its one nested entry.
    if [ -f "$E2E_MEM/reference/agent-core.md" ]; then
        pass "e2e memory: memory/reference/agent-core.md (вложенный путь) доставлен"
    else
        fail "e2e memory: memory/reference/agent-core.md ОТСУТСТВУЕТ в $E2E_MEM (issue #1105 regression)"
    fi
    E2E_GATE_SKILL="$E2E_WS/.claude/skills/smoke-residency-policy"
    mkdir -p "$E2E_GATE_SKILL"
    cat > "$E2E_GATE_SKILL/SKILL.md" <<'EOF'
---
name: smoke-residency-policy
---

data_needs:
  - type: 2.1, flow: inbound, name: smoke-profile, schema_version: 1
EOF
    E2E_GATE_RC=0
    E2E_GATE_OUT=$(printf '%s' \
        '{"tool_name":"Skill","tool_input":{"skill":"smoke-residency-policy"}}' \
        | HOME="$E2E_HOME" IWE_WORKSPACE="$E2E_WS" \
          bash "$E2E_WS/.claude/hooks/residency-gate-skill-adapter.sh" \
        2>&1) || E2E_GATE_RC=$?
    if [ "$E2E_GATE_RC" -eq 2 ] && echo "$E2E_GATE_OUT" | grep -q '\[policy_denied\]'; then
        pass "e2e workspace: installed ResidencyGate blocks declared need as policy_denied"
    else
        fail "e2e workspace: installed ResidencyGate outcome rc=$E2E_GATE_RC: $E2E_GATE_OUT"
    fi
    E2E_STATE_HOME="$E2E_HOME/.iwe/state"
    E2E_STATE_FILE="$E2E_STATE_HOME/data-residency.yaml"
    if [ -f "$E2E_STATE_FILE" ] && [ ! -e "$E2E_HOME/IWE/current/data-residency.yaml" ]; then
        pass "e2e workspace: ResidencyGate state is local and outside the IWE workspace"
    else
        fail "e2e workspace: ResidencyGate state path is not isolated"
    fi
    if [ "$(portable_mode "$E2E_STATE_HOME")" = "700" ] && \
       [ "$(portable_mode "$E2E_STATE_FILE")" = "600" ]; then
        pass "e2e workspace: ResidencyGate state permissions are private"
    else
        fail "e2e workspace: ResidencyGate state permissions are not 0700/0600"
    fi
    E2E_ROLE_HOOK="$E2E_WS/.claude/hooks/inject-role-prefixes.sh"
    E2E_ROLE_ORDINARY=$(printf '%s' \
        '{"session_id":"fresh-role","prompt":"Обычный вопрос без роли"}' \
        | CLAUDE_PROJECT_DIR="$E2E_WS" bash "$E2E_ROLE_HOOK")
    E2E_ROLE_PREFIX=$(printf '%s' \
        '{"session_id":"fresh-role","prompt":"Навигатор, выбери следующий шаг"}' \
        | CLAUDE_PROJECT_DIR="$E2E_WS" bash "$E2E_ROLE_HOOK")
    if [ "$E2E_ROLE_ORDINARY" = "{}" ] && \
       echo "$E2E_ROLE_PREFIX" | grep -q 'Полный контекст ролей IWE'; then
        pass "e2e workspace: installed role hook distinguishes ordinary and role-prefixed prompts"
    else
        fail "e2e workspace: installed role hook does not honor .prompt classification"
    fi
fi
rm -rf "$E2E_WS" "$E2E_HOME" 2>/dev/null || true

# === Test 9b: setup rerun preserves configured arbitrary governance repo ===
echo "[9b] setup.sh rerun reuses workspace governance config..."
RERUN_WS="/tmp/iwe-smoke-rerun-$$"
RERUN_HOME="$RERUN_WS/home"
RERUN_GOV="pilot-governance"
mkdir -p "$RERUN_WS" "$RERUN_HOME"
RERUN_FIRST_RC=0
HOME="$RERUN_HOME" PATH="$SMOKE_CLEAN_PATH" SETUP_CI=1 GITHUB_USER=smoke-rerun \
    WORKSPACE_DIR="$RERUN_WS" GOVERNANCE_REPO="$RERUN_GOV" \
    GIT_AUTHOR_NAME="smoke-rerun" GIT_AUTHOR_EMAIL="smoke@test.local" \
    GIT_COMMITTER_NAME="smoke-rerun" GIT_COMMITTER_EMAIL="smoke@test.local" \
    bash "$TEMPLATE_DIR/setup.sh" --core >/dev/null 2>&1 || RERUN_FIRST_RC=$?
RERUN_SECOND_RC=0
env -u GOVERNANCE_REPO -u IWE_GOVERNANCE_REPO \
    HOME="$RERUN_HOME" PATH="$SMOKE_CLEAN_PATH" SETUP_CI=1 GITHUB_USER=smoke-rerun \
    WORKSPACE_DIR="$RERUN_WS" \
    GIT_AUTHOR_NAME="smoke-rerun" GIT_AUTHOR_EMAIL="smoke@test.local" \
    GIT_COMMITTER_NAME="smoke-rerun" GIT_COMMITTER_EMAIL="smoke@test.local" \
    bash "$TEMPLATE_DIR/setup.sh" --core >/dev/null 2>&1 || RERUN_SECOND_RC=$?
if [ "$RERUN_FIRST_RC" -eq 0 ] && [ "$RERUN_SECOND_RC" -eq 0 ] && \
   [ -d "$RERUN_WS/$RERUN_GOV/.git" ] && \
   [ ! -e "$RERUN_WS/DS-strategy" ] && \
   grep -Fq "GOVERNANCE_REPO=\"$RERUN_GOV\"" "$RERUN_WS/.exocortex.env"; then
    pass "e2e rerun: configured arbitrary governance is preserved without env replay"
else
    fail "e2e rerun: rc=$RERUN_FIRST_RC/$RERUN_SECOND_RC or DS-strategy escaped from configured governance"
fi
RERUN_NAV="$RERUN_HOME/.claude/projects/$(echo "$RERUN_WS" | tr '/' '-')/memory/navigation.md"
if [ -f "$RERUN_NAV" ] && \
   grep -Fq '{{GOVERNANCE_REPO}}/docs/Strategy.md' "$RERUN_NAV" && \
   grep -Fq '.exocortex.env' "$RERUN_NAV" && \
   ! grep -Fq 'DS-strategy/' "$RERUN_NAV"; then
    pass "e2e rerun: installed navigation keeps the explained governance marker, not the default path"
else
    fail "e2e rerun: installed navigation is missing, lacks the marker, or still names the default path"
fi
rm -rf "$RERUN_WS" 2>/dev/null || true

# === Test 9c: governance-root symlink is rejected before external writes ===
echo "[9c] setup.sh rejects governance root symlink..."
SYMLINK_WS="/tmp/iwe-smoke-symlink-$$"
SYMLINK_HOME="$SYMLINK_WS/home"
SYMLINK_OUTSIDE="/tmp/iwe-smoke-symlink-outside-$$"
mkdir -p "$SYMLINK_WS" "$SYMLINK_HOME" "$SYMLINK_OUTSIDE"
printf 'sentinel-before\n' > "$SYMLINK_OUTSIDE/sentinel.txt"
ln -s "$SYMLINK_OUTSIDE" "$SYMLINK_WS/custom-governance"
SYMLINK_RC=0
SYMLINK_OUT=$(HOME="$SYMLINK_HOME" PATH="$SMOKE_CLEAN_PATH" SETUP_CI=1 GITHUB_USER=smoke-symlink \
    WORKSPACE_DIR="$SYMLINK_WS" GOVERNANCE_REPO=custom-governance \
    GIT_AUTHOR_NAME="smoke-symlink" GIT_AUTHOR_EMAIL="smoke@test.local" \
    GIT_COMMITTER_NAME="smoke-symlink" GIT_COMMITTER_EMAIL="smoke@test.local" \
    bash "$TEMPLATE_DIR/setup.sh" --core 2>&1) || SYMLINK_RC=$?
SYMLINK_FILE_COUNT=$(find "$SYMLINK_OUTSIDE" -type f | wc -l | tr -d ' ')
if [ "$SYMLINK_RC" -ne 0 ] && \
   echo "$SYMLINK_OUT" | grep -q 'не может быть символической ссылкой' && \
   [ "$(cat "$SYMLINK_OUTSIDE/sentinel.txt")" = "sentinel-before" ] && \
   [ "$SYMLINK_FILE_COUNT" -eq 1 ]; then
    pass "e2e symlink: setup fails before writing through governance root"
else
    fail "e2e symlink: rc=$SYMLINK_RC external files=$SYMLINK_FILE_COUNT"
fi
rm -rf "$SYMLINK_WS" "$SYMLINK_OUTSIDE" 2>/dev/null || true

# === Test 10: setup.sh full mode — step [5/6] Installing roles не падает (WP-315 Ф5) ===
# Test 9 использует --core → пропускает step 5. Этот тест — полный запуск на macOS
# с изолированным HOME, чтобы роли установились в tmp LaunchAgents.
echo "[10] e2e setup.sh full mode (no --core, SETUP_CI=1)..."
E2E_WS10="/tmp/iwe-smoke-full-$$"
E2E_HOME10="$E2E_WS10/home"
mkdir -p "$E2E_WS10" "$E2E_HOME10"
E2E10_RC=0
E2E10_OUT=$(HOME="$E2E_HOME10" PATH="$SMOKE_CLEAN_PATH" SETUP_CI=1 GITHUB_USER=smoke-full WORKSPACE_DIR="$E2E_WS10" \
    GOVERNANCE_REPO="$SMOKE_GOVERNANCE_REPO" \
    GIT_AUTHOR_NAME="smoke-full" GIT_AUTHOR_EMAIL="smoke@test.local" \
    GIT_COMMITTER_NAME="smoke-full" GIT_COMMITTER_EMAIL="smoke@test.local" \
    bash "$TEMPLATE_DIR/setup.sh" 2>&1) || E2E10_RC=$?

if [ "$E2E10_RC" -ne 0 ]; then
    fail "e2e setup.sh full mode завершился с rc=$E2E10_RC: $(echo "$E2E10_OUT" | tail -5)"
else
    pass "e2e setup.sh full mode exit 0"
    # Проверяем что [5/6] Installing roles... выполнялся (не пропущен)
    if echo "$E2E10_OUT" | grep -q '\[5/6\] Installing roles'; then
        pass "e2e full mode: step [5/6] Installing roles executed"
    else
        warn "e2e full mode: step [5/6] Installing roles NOT executed (launchctl missing or skipped)"
    fi
    # Проверяем что plist'ы не содержат {{плейсхолдеры}}
    E2E_LAUNCHDIR="$E2E_HOME10/Library/LaunchAgents"
    if [ -d "$E2E_LAUNCHDIR" ]; then
        PLIST_BAD=$(grep -rl '{{[A-Z_]*}}' "$E2E_LAUNCHDIR" --include="*.plist" 2>/dev/null || true)
        if [ -n "$PLIST_BAD" ]; then
            fail "e2e full mode: plist'ы содержат незаменённые placeholders: $PLIST_BAD"
        else
            pass "e2e full mode: все plist'ы без placeholders"
        fi
        # WP-529 Ф94 (peer-session 2026-09-08-32): an empty substitution
        # (missing key in .exocortex.env, env_get returns "") leaves no
        # literal {{PLACEHOLDER}} behind, so the check above alone would not
        # have caught setup.sh's heredoc missing IWE_SCRIPTS — assert the
        # rendered value directly, on the real setup.sh output.
        E2E_MORNING_PLIST=$(find "$E2E_LAUNCHDIR" -name 'com.strategist.morning.plist' 2>/dev/null | head -1)
        if [ -n "$E2E_MORNING_PLIST" ]; then
            if grep -A1 '<key>IWE_SCRIPTS</key>' "$E2E_MORNING_PLIST" | grep -q '<string>.\+</string>'; then
                pass "e2e full mode: IWE_SCRIPTS renders non-empty in com.strategist.morning.plist"
            else
                fail "e2e full mode: IWE_SCRIPTS is missing or empty in com.strategist.morning.plist"
            fi
        else
            warn "e2e full mode: com.strategist.morning.plist not found under $E2E_LAUNCHDIR"
        fi
    else
        warn "e2e full mode: LaunchAgents dir не создан (возможно, ни одна auto-role не установлена)"
    fi
    E2E_GOV10="$E2E_WS10/$SMOKE_GOVERNANCE_REPO"
    if [ -d "$E2E_GOV10/.git" ]; then
        pass "e2e full mode: governance git repository created"
    else
        fail "e2e full mode: governance git repository missing"
    fi
    if [ "$SMOKE_GOVERNANCE_REPO" != "DS-strategy" ] && \
       [ -e "$E2E_WS10/DS-strategy" ]; then
        fail "e2e full mode: custom governance also created an unintended DS-strategy"
    elif [ "$SMOKE_GOVERNANCE_REPO" != "DS-strategy" ]; then
        pass "e2e full mode: custom governance creates no default DS-strategy"
    fi
    if git -C "$E2E_GOV10" ls-files --error-unmatch -- \
        scripts/executor-catalog.yaml >/dev/null 2>&1; then
        pass "e2e full mode: executor catalog is present in the initial governance commit"
    else
        fail "e2e full mode: executor catalog is absent or untracked"
    fi
    if git -C "$E2E_GOV10" ls-files --error-unmatch -- \
            scripts/generate-executor-catalog.py >/dev/null 2>&1 \
        && cmp -s "$TEMPLATE_DIR/scripts/generate-executor-catalog.py" \
            "$E2E_GOV10/scripts/generate-executor-catalog.py"; then
        pass "e2e full mode: installed catalog generator matches the template source"
    else
        fail "e2e full mode: installed catalog generator is absent, untracked, or drifted"
    fi
    if [ -n "${SMOKE_PYTHON:-}" ] && \
        "$SMOKE_PYTHON" - "$E2E_GOV10/scripts/executor-catalog.yaml" <<'PY'
import sys
import yaml

with open(sys.argv[1], encoding="utf-8") as stream:
    catalog = yaml.safe_load(stream)
assert catalog["reflexes"] == []
assert catalog["skipped_no_routing"] == len(catalog["skipped"])
assert all(
    set(item) == {"name", "skip_reason"}
    and isinstance(item["name"], str)
    and isinstance(item["skip_reason"], str)
    for item in catalog["skipped"]
)
PY
    then
        pass "e2e full mode: fresh catalog has detailed skips and empty reflexes"
    else
        fail "e2e full mode: fresh catalog state schema is incomplete"
    fi
    # 0.42 red team F5: route-task.sh finds its workspace root from the folder
    # it sits in (a parent named FMT-exocortex-template) or from the caller's
    # IWE_WORKSPACE/IWE_ROOT/IWE_TEMPLATE. Without naming the installation
    # explicitly this check passed only in a checkout under that folder name or
    # on a machine with a live IWE in the environment — and then validated
    # against that live IWE. Name the installation under test and the template
    # root its catalog paths are relative to.
    E2E_ROUTE_OUT=$(env -u IWE_WORKSPACE -u IWE_ROOT \
        IWE_DIR="$E2E_WS10" IWE_TEMPLATE="$TEMPLATE_DIR" \
        IWE_GOVERNANCE_REPO="$SMOKE_GOVERNANCE_REPO" \
        IWE_EXECUTOR_CATALOG="$E2E_GOV10/scripts/executor-catalog.yaml" \
        bash "$TEMPLATE_DIR/scripts/route-task.sh" --validate 2>&1) || E2E_ROUTE_RC=$?
    E2E_ROUTE_RC="${E2E_ROUTE_RC:-0}"
    if [ "$E2E_ROUTE_RC" -eq 0 ]; then
        pass "e2e full mode: route-task validates the freshly generated catalog"
    else
        fail "e2e full mode: route-task rejects the freshly generated catalog: $E2E_ROUTE_OUT"
    fi
fi
rm -rf "$E2E_WS10" "$E2E_HOME10" 2>/dev/null || true

# === Test 8: setup.sh delivery completeness (meta-detector, баг 08e4803) ===
# Евгений нашёл два delivery gap: .claude/scripts/ и memory/*.yaml не копировались при fresh install.
# Этот тест — статический анализ setup.sh: проверяет что все .claude/*/ субдиректории
# и memory/*.yaml перечислены в командах копирования step 4b и step 3.
echo "[8a] setup.sh step 4b копирует все .claude/*/ субдиректории..."
SETUP_SH="$TEMPLATE_DIR/setup.sh"
SUBDIR_LINE=$(grep -E '^[[:space:]]*for subdir in ' "$SETUP_SH" | head -1)
SETUP8A_MISS=""
for dir in "$TEMPLATE_DIR"/.claude/*/; do
    [ -d "$dir" ] || continue
    dirname=$(basename "$dir")
    case "$dirname" in
        projects|context-cache|logs|settings.json|worktrees) continue ;; # workspace-local / runtime-only
    esac
    if ! echo "$SUBDIR_LINE" | grep -qw "$dirname"; then
        SETUP8A_MISS="$SETUP8A_MISS $dirname"
    fi
done
if [ -z "$SETUP8A_MISS" ]; then
    pass "setup.sh step 4b: все .claude/*/ субдиректории включены"
else
    fail "setup.sh step 4b: не включены в for-loop (не будут скопированы при fresh install):$SETUP8A_MISS"
fi

echo "[8b] setup.sh step 3 копирует memory/*.yaml и *.yml..."
# issue #1105: step 3 moved from a flat `cp "...memory/"*.md ...` glob (the shape the old
# `grep -A5 'cp.*memory/.*\.md'` heuristic below expected) to a single find-driven loop that
# also recurses into memory/** — the .md/.yaml/.yml extensions no longer sit a fixed number of
# lines after a line matching "cp...memory...md". Extract the whole step-3 block (between its
# own banner and the next step's) instead of anchoring on one line, same approach as Test 8c/8d.
STEP3_BLOCK=$(awk '/\[3\/6\] Installing memory/{flag=1} flag; flag && /\[4\/6\]/{exit}' "$SETUP_SH")
if echo "$STEP3_BLOCK" | grep -q '\.md' && echo "$STEP3_BLOCK" | grep -qE '\.yaml|\.yml'; then
    pass "setup.sh step 3: memory/*.yaml/.yml копируются"
else
    fail "setup.sh step 3: memory/*.yaml/.yml НЕ копируются (day-rhythm-config.yaml не доставляется)"
fi

# === Test 8c: setup.sh step 5 (роли) сорсит ~/.iwe-paths перед install.sh (баг 0.7.x) ===
# Регрессия от 13 мая 2026: setup.sh запускал `bash $role_dir/install.sh` без
# экспорта IWE_RUNTIME/IWE_WORKSPACE → install.sh падал в legacy fallback с {{плейсхолдерами}}.
# Контракт: между объявлением "[5/6] Installing roles..." и вызовом install.sh
# должен быть source ~/.iwe-paths (или эквивалентный exporting IWE_RUNTIME).
echo "[8c] setup.sh step 5: source ~/.iwe-paths перед role install.sh..."
# Берём блок между "Installing roles" и первым вызовом install.sh
STEP5_BLOCK=$(awk '/\[5\/6\] Installing roles/{flag=1} flag; flag && /bash.*install\.sh/{exit}' "$SETUP_SH")
if echo "$STEP5_BLOCK" | grep -qE '(\.|source)[[:space:]]+"?\$(HOME|WORKSPACE_DIR)/\.iwe-paths|export[[:space:]]+IWE_RUNTIME'; then
    pass "setup.sh step 5: env для install.sh подготовлен (source .iwe-paths или export IWE_RUNTIME)"
else
    fail "setup.sh step 5: install.sh вызывается БЕЗ IWE_RUNTIME (legacy mode → fail-fast у пользователя)"
fi

# === Test 8d: setup.sh --validate ищет .exocortex.env в WORKSPACE_DIR (баг 0.7.x) ===
# Регрессия: WP-273 Этап 2 переместил .exocortex.env из FMT в $WORKSPACE_DIR,
# но --validate блок продолжал искать в $SCRIPT_DIR. Артем получил
# ".exocortex.env не найден" хотя файл существовал в правильном месте.
echo "[8d] setup.sh --validate проверяет WORKSPACE_DIR/.exocortex.env..."
VALIDATE_BLOCK=$(awk '/VALIDATE_ONLY; then/,/exit "\$ERRORS"/' "$SETUP_SH")
if echo "$VALIDATE_BLOCK" | grep -qE 'WORKSPACE.*\.exocortex\.env|dirname.*SCRIPT_DIR'; then
    pass "setup.sh --validate: .exocortex.env ищется в WORKSPACE_DIR (WP-273)"
else
    fail "setup.sh --validate: .exocortex.env ищется только в SCRIPT_DIR (regression pre-WP-273)"
fi

echo ""
echo "=========================================="
echo "  PASS: $PASS_COUNT  /  FAIL: $FAIL_COUNT"
echo "=========================================="
if [ "$FAIL_COUNT" -eq 0 ]; then
    echo "  ✅ Smoke test ALL PASS"
    exit 0
else
    echo "  ❌ Smoke test FAILED"
    exit "$FAIL_COUNT"
fi
