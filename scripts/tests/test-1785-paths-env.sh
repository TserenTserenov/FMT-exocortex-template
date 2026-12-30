#!/usr/bin/env bash
# Regression coverage for issue #1785: in a non-interactive shell (Windows Git Bash under an
# agent) IWE_SCRIPTS was empty, because .iwe-paths is sourced only from ~/.bashrc / ~/.zshenv,
# and every `${IWE_SCRIPTS:-$HOME/IWE/scripts}` pointed at a folder without the template's
# scripts. The SessionStart hook .claude/hooks/iwe-paths-env.sh copies the IWE_* paths into
# Claude Code's session environment file. The test uses the real generator of .iwe-paths, a
# workspace path with a space, and a shell started with an empty environment (env -i).
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
HOOK="${PATHS_ENV_HOOK:-$ROOT/.claude/hooks/iwe-paths-env.sh}"
GENERATOR="$ROOT/setup/install-iwe-paths.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

fail=0
pass() { echo "  ✅ PASS: $*"; }
fail_test() { echo "  ❌ FAIL: $*" >&2; fail=1; }

# run_hook WORKSPACE ENV_FILE [VAR=value ...] — the hook as Claude Code starts it, nothing else inherited.
run_hook() {
    local ws="$1" env_file="$2"
    shift 2
    env -i PATH="$PATH" HOME="$TMP/home" CLAUDE_PROJECT_DIR="$ws" CLAUDE_ENV_FILE="$env_file" "$@" \
        bash "$HOOK" 2>"$TMP/hook.err"
}

# value_after_env WORKSPACE ENV_FILE NAME — NAME as a later Bash command of the session sees it.
value_after_env() {
    env -i PATH="$PATH" HOME="$TMP/home" ENV_FILE="$2" NAME="$3" bash -c '. "$ENV_FILE"; printf "%s" "${!NAME-<unset>}"'
}

mkdir -p "$TMP/home"
WS="$TMP/my workspace"
mkdir -p "$WS"
bash "$GENERATOR" --workspace "$WS" --governance DS-strategy --skip-zshenv --quiet >/dev/null 2>&1
if [ ! -f "$WS/.iwe-paths" ]; then
    fail_test "the generator did not write .iwe-paths"
fi

# 1. The real .iwe-paths reaches a later non-interactive command.
ENV1="$TMP/env1.sh"
run_hook "$WS" "$ENV1"
got=$(value_after_env "$WS" "$ENV1" IWE_SCRIPTS)
if [ "$got" = "$WS/FMT-exocortex-template/scripts" ]; then
    pass "IWE_SCRIPTS reaches a non-interactive command: $got"
else
    fail_test "IWE_SCRIPTS after the hook: expected '$WS/FMT-exocortex-template/scripts', got '$got'"
fi
got=$(value_after_env "$WS" "$ENV1" IWE_GOVERNANCE_REPO)
if [ "$got" = "DS-strategy" ]; then
    pass "IWE_GOVERNANCE_REPO reaches it too"
else
    fail_test "IWE_GOVERNANCE_REPO after the hook: got '$got'"
fi

# 2. A second SessionStart (resume, clear, compact) does not append the block again.
run_hook "$WS" "$ENV1"
blocks=$(grep -c '^# iwe-paths-env (#1785)' "$ENV1")
if [ "$blocks" = 1 ]; then
    pass "a repeated SessionStart leaves one block"
else
    fail_test "a repeated SessionStart wrote $blocks blocks"
fi

# 2a. Another hook left the shared file without a final newline: its last variable stays intact.
ENV2="$TMP/env2.sh"
printf 'export FOREIGN=one' > "$ENV2"
run_hook "$WS" "$ENV2"
if [ "$(value_after_env "$WS" "$ENV2" FOREIGN)" = "one" ] \
    && [ "$(value_after_env "$WS" "$ENV2" IWE_SCRIPTS)" = "$WS/FMT-exocortex-template/scripts" ]; then
    pass "a file without a final newline: both the foreign variable and the paths are readable"
else
    fail_test "a file without a final newline was glued: $(tr '\n' '|' < "$ENV2")"
fi
before=$(cksum < "$ENV2")
run_hook "$WS" "$ENV2"
if [ "$(cksum < "$ENV2")" = "$before" ]; then
    pass "a repeated SessionStart leaves that file unchanged"
else
    fail_test "a repeated SessionStart changed that file: $(tr '\n' '|' < "$ENV2")"
fi
# A file that already ends with a newline gets no empty line in front of the block.
ENV2N="$TMP/env2n.sh"
printf 'export FOREIGN=one\n' > "$ENV2N"
run_hook "$WS" "$ENV2N"
if ! grep -q '^$' "$ENV2N"; then
    pass "a file with a final newline gets no extra empty line"
else
    fail_test "an extra empty line was written: $(tr '\n' '|' < "$ENV2N")"
fi

# 3. A value the user already set is kept, and later references use it.
ENV3="$TMP/env3.sh"
run_hook "$WS" "$ENV3" IWE_TEMPLATE="/custom/template"
if ! grep -q '^export IWE_TEMPLATE=' "$ENV3" \
    && [ "$(value_after_env "$WS" "$ENV3" IWE_SCRIPTS)" = "/custom/template/scripts" ]; then
    pass "a variable set by the user is not overwritten and later paths follow it"
else
    fail_test "the user's IWE_TEMPLATE was overwritten or not followed: $(tr '\n' '|' < "$ENV3")"
fi

# 4. Lines that are not plain IWE_* paths are never carried over nor executed.
WS4="$TMP/hostile"
mkdir -p "$WS4"
# shellcheck disable=SC2016  # the lines are written literally on purpose
{
    printf '%s\n' 'export IWE_WORKSPACE="/ws"'
    printf '%s\n' 'export IWE_A="$(touch '"$TMP"'/pwned-a)"'
    printf '%s\n' 'export IWE_B="`touch '"$TMP"'/pwned-b`"'
    printf '%s\n' 'export IWE_C="$HOME/outside"'
    printf '%s\n' 'export IWE_D="/x"; touch '"$TMP"'/pwned-d'
    printf '%s\n' 'export PATH="/evil"'
    printf '%s\n' 'IWE_E="/no-export"'
    printf '%s\n' 'export IWE_F="${IWE_WORKSPACE:-$(touch '"$TMP"'/pwned-f)}"'
    printf '%s\n' 'export IWE_H="$IWE_WORKSPACEfoo/x"'
    printf '%s\n' 'export IWE_G="$IWE_WORKSPACE/ok"'
} > "$WS4/.iwe-paths"
ENV4="$TMP/env4.sh"
run_hook "$WS4" "$ENV4"
value_after_env "$WS4" "$ENV4" IWE_G >/dev/null
carried=$(grep '^export ' "$ENV4" | sed 's/=.*//' | tr '\n' ' ')
if [ "$carried" = "export IWE_WORKSPACE export IWE_G " ]; then
    pass "only the plain IWE_* paths are carried over"
else
    fail_test "unexpected lines carried over: '$carried'"
fi
if [ "$(value_after_env "$WS4" "$ENV4" IWE_G)" = "/ws/ok" ] && ! ls "$TMP"/pwned-* >/dev/null 2>&1; then
    pass "a reference to an earlier IWE_* path is resolved, and nothing from the file ran"
else
    fail_test "IWE_G='$(value_after_env "$WS4" "$ENV4" IWE_G)' or a hostile line ran: $(ls "$TMP"/pwned-* 2>/dev/null | tr '\n' ' ')"
fi
if [ "$(grep -c 'пропущена' "$TMP/hook.err")" = 8 ]; then
    pass "each skipped line is reported on stderr"
else
    fail_test "expected 8 skipped-line notes, got: $(tr '\n' '|' < "$TMP/hook.err")"
fi

# 5. Without CLAUDE_ENV_FILE (another agent, an older client) the hook does nothing and succeeds.
if env -i PATH="$PATH" CLAUDE_PROJECT_DIR="$WS" bash "$HOOK" && [ ! -e "$TMP/env5.sh" ]; then
    pass "no session environment file: exit 0, nothing written"
else
    fail_test "the hook failed without CLAUDE_ENV_FILE"
fi

# 6. The hook is registered for SessionStart in the shipped settings.
if python3 -I - "$ROOT/.claude/settings.json" <<'PY'
import json, sys
hooks = json.load(open(sys.argv[1], encoding="utf-8"))["hooks"]["SessionStart"]
commands = [h["command"] for group in hooks if not group.get("matcher") for h in group["hooks"]]
sys.exit(0 if "$CLAUDE_PROJECT_DIR/.claude/hooks/iwe-paths-env.sh" in commands else 1)
PY
then
    pass "settings.json runs the hook on every SessionStart"
else
    fail_test "settings.json does not register the hook for SessionStart without a matcher"
fi

if [ "$fail" -eq 0 ]; then
    echo "test-1785-paths-env: all passed"
else
    echo "test-1785-paths-env: FAILED" >&2
fi
exit "$fail"
