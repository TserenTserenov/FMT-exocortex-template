#!/usr/bin/env bash
# The extractor appends extensions/extractor-<scenario>.before*.md to its prompt,
# changes nothing without them, and refuses to run when a rule cannot be read.
# Runs the real runtime script with a fake CLI that saves the prompt. No network.
set -uo pipefail
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TEST_ROOT="$(mktemp -d)"
trap 'rm -rf "$TEST_ROOT"' EXIT
BASH_DIR="$(dirname "$(command -v bash)")"
FAILS=0
check() {  # <name> <condition exit code>
    if [ "$2" -eq 0 ]; then echo "  ✅ PASS: $1"; else echo "  ❌ FAIL: $1" >&2; FAILS=$((FAILS + 1)); fi
}

new_home() {
    local h fmt
    h=$(mktemp -d "$TEST_ROOT/case.XXXXXX")
    fmt="$h/IWE/FMT-exocortex-template"
    mkdir -p "$h/bin" "$h/logs/extractor" "$h/IWE/extensions" "$h/runtime/roles/extractor/scripts" \
        "$fmt/roles/extractor/prompts" "$fmt/.claude/scripts"
    echo "base prompt" > "$fmt/roles/extractor/prompts/on-demand.md"
    cp "$REPO_ROOT/.claude/scripts/load-extensions.sh" "$fmt/.claude/scripts/"
    cp "$REPO_ROOT/roles/extractor/scripts/extractor.sh" "$h/runtime/roles/extractor/scripts/"
    cat > "$h/bin/claude" <<'EOF'
#!/usr/bin/env bash
[ "${1:-}" = "auth" ] && exit 0
printf '%s\n' "$@" > "$FAKE_DUMP"
EOF
    printf '#!/usr/bin/env bash\nexit 0\n' > "$h/bin/notify-stub"
    chmod +x "$h/bin/"*
    echo "$h"
}
run_runtime() {
    env -i HOME="$1" PATH="$1/bin:$BASH_DIR:/usr/bin:/bin" FAKE_DUMP="$1/dump" IWE_WORKSPACE="$1/IWE" \
        IWE_TEMPLATE="$1/IWE/FMT-exocortex-template" NOTIFY_SH_PATH="$1/bin/notify-stub" \
        bash "$1/runtime/roles/extractor/scripts/extractor.sh" on-demand > "$1/out.log" 2>&1
}

h=$(new_home); run_runtime "$h"
grep -q "base prompt" "$h/dump"; check "without a rule the base prompt is sent" $?
! grep -q "Личные правила" "$h/dump"; check "without a rule nothing is added" $?

h=$(new_home)
echo "RULE-ONE" > "$h/IWE/extensions/extractor-on-demand.before.md"
echo "RULE-TWO" > "$h/IWE/extensions/extractor-on-demand.before.more.md"
echo "RULE-OTHER" > "$h/IWE/extensions/extractor-inbox-check.before.md"
run_runtime "$h"
[ "$(grep -nE 'base prompt|Личные правила|RULE-ONE' "$h/dump" | cut -d: -f2 | wc -l)" -eq 3 ] && grep -q "RULE-TWO" "$h/dump"
check "own rules are appended, including suffix files" $?
! grep -q "RULE-OTHER" "$h/dump"; check "a rule of another scenario is not added" $?

h=$(new_home); mkdir "$h/IWE/extensions/extractor-on-demand.before.md"; run_runtime "$h"; rc=$?
[ "$rc" -ne 0 ] && [ ! -e "$h/dump" ]; check "an unreadable rule stops the run before the model is called" $?

h=$(new_home); rm "$h/IWE/FMT-exocortex-template/.claude/scripts/load-extensions.sh"; run_runtime "$h"
grep -q "base prompt" "$h/dump"; check "no loader and no rule: the run goes on" $?

h=$(new_home); rm "$h/IWE/FMT-exocortex-template/.claude/scripts/load-extensions.sh"
echo "RULE-ONE" > "$h/IWE/extensions/extractor-on-demand.before.md"; run_runtime "$h"; rc=$?
[ "$rc" -ne 0 ] && [ ! -e "$h/dump" ] && grep -rq "load-extensions.sh not found" "$h/logs"
check "a rule without the loader stops the run and is logged" $?

h=$(new_home); mkdir -p "$h/IWE/.claude/scripts"
mv "$h/IWE/FMT-exocortex-template/.claude/scripts/load-extensions.sh" "$h/IWE/.claude/scripts/"
echo "RULE-ONE" > "$h/IWE/extensions/extractor-on-demand.before.md"; run_runtime "$h"
grep -q "RULE-ONE" "$h/dump"; check "the workspace copy of the loader is used as a fallback" $?

[ "$FAILS" -eq 0 ] || exit 1
