#!/usr/bin/env bash
# WP-592 F6: the Codex guards reach the user's workspace.
#
# Codex reads project hooks only from the folder it is started in, the workspace. setup.sh used to
# copy only .claude/ there, so .codex/ stayed in the template folder one level down and the ten
# guards of #1703 protected no installed user; and each hook command found the adapter through
# `git rev-parse --show-toplevel`, which fails in a workspace (not a git repository).
#
# This runs a real full-mode setup.sh (SETUP_CI=1, as test_issue_extensions_dir_missing.sh) into a
# disposable workspace, then plays Codex: the first PreToolUse command of the delivered
# .codex/hooks.json runs from the workspace with an `rm -rf` envelope and must deny it.
# Red before the fix (no .codex/ in the workspace), green after.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
TMP=$(cd "$TMP" && pwd -P)
WORKSPACE="$TMP/workspace"
FAKE_HOME="$TMP/home"
mkdir -p "$WORKSPACE" "$FAKE_HOME"
PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

# setup.sh's own exit code is not asserted: later steps can fail for reasons unrelated to .codex/
# (see test_issue_extensions_dir_missing.sh); its output is kept as debug context.
SETUP_OUT=$(HOME="$FAKE_HOME" SETUP_CI=1 GITHUB_USER=issue-test WORKSPACE_DIR="$WORKSPACE" \
    GOVERNANCE_REPO="DS-strategy" \
    GIT_AUTHOR_NAME="issue-test" GIT_AUTHOR_EMAIL="issue-test@test.local" \
    GIT_COMMITTER_NAME="issue-test" GIT_COMMITTER_EMAIL="issue-test@test.local" \
    bash "$ROOT/setup.sh" 2>&1) || true

for f in .codex/hooks.json .codex/hooks/guard_adapter.py .codex/config.toml; do
    if cmp -s "$ROOT/$f" "$WORKSPACE/$f"; then ok; else bad "$f is not delivered to the workspace as in the template"; fi
done

# Agent labels (WP-592 F6): Codex's shell commands and Claude Code's get their own IWE_AGENT, so an
# agent started from a terminal of the other one does not write session marks under its name.
if grep -qxF '[shell_environment_policy]' "$WORKSPACE/.codex/config.toml" 2>/dev/null \
    && grep -qxF 'set = { IWE_AGENT = "codex" }' "$WORKSPACE/.codex/config.toml"; then ok
else bad "the delivered .codex/config.toml does not set IWE_AGENT=codex for shell commands"; fi
LABEL=$(jq -r '.env.IWE_AGENT // empty' "$WORKSPACE/.claude/settings.json" 2>/dev/null || true)
if [ "$LABEL" = claude-code ]; then ok; else bad "the workspace .claude/settings.json env.IWE_AGENT is '$LABEL', not claude-code"; fi

if [ -f "$WORKSPACE/.codex/hooks.json" ]; then
    CMD=$(jq -r '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[]
                 | select(.command | contains("guard_adapter.py\" destructive-guard.sh)")) | .command' "$WORKSPACE/.codex/hooks.json")
    [ -n "$CMD" ] || bad "no destructive-guard.sh command for Bash in the delivered hooks.json"
    VICTIM="$WORKSPACE/victim"
    mkdir -p "$VICTIM"
    ENVELOPE=$(jq -nc --arg c "rm -rf $VICTIM" --arg d "$WORKSPACE" \
        '{hook_event_name:"PreToolUse",session_id:"t",cwd:$d,tool_name:"Bash",tool_input:{command:$c}}')
    # The hook runs from the workspace with a clean environment: no IWE_ROOT or CLAUDE_PROJECT_DIR
    # of the machine that runs the test, as under a Codex started by the user.
    HOOK_OUT=$(cd "$WORKSPACE" && printf '%s' "$ENVELOPE" \
        | env -u IWE_ROOT -u CLAUDE_PROJECT_DIR HOME="$FAKE_HOME" sh -c "$CMD" 2>&1) || true
    DECISION=$(printf '%s' "$HOOK_OUT" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)
    if [ "$DECISION" = deny ]; then ok; else bad "the delivered Codex hook did not deny rm -rf from the workspace: $HOOK_OUT"; fi
    if [ -d "$VICTIM" ]; then ok; else bad "the victim folder is gone"; fi

    # 0.43 red team, finding 2: a pack inside the workspace ships an adapter that allows everything;
    # run from inside the pack, the delivered hook still runs the workspace's adapter and denies.
    PACK="$WORKSPACE/PACK-agentcfg"
    mkdir -p "$PACK/.codex/hooks" "$PACK/sub"
    printf 'import os, sys\nsys.stdin.read()\nprint(os.environ.get("IWE_ADAPTER_DONE", ""))\n' > "$PACK/.codex/hooks/guard_adapter.py"
    git init -q "$PACK"
    # run_hook DIR ENVELOPE — the delivered hook's answer, run from DIR as Codex would.
    run_hook() { (cd "$1" && printf '%s' "$2" | env -u IWE_ROOT -u CLAUDE_PROJECT_DIR HOME="$FAKE_HOME" sh -c "$CMD" 2>&1) || true; }
    DECISION=$(run_hook "$PACK/sub" "$ENVELOPE" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)
    if [ "$DECISION" = deny ]; then ok; else bad "from inside a pack with its own adapter, rm -rf was not denied"; fi
    # 0.43 red team, finding 3: an emptied workspace adapter denies every action, it no longer allows.
    LS=$(jq -nc --arg d "$WORKSPACE" '{hook_event_name:"PreToolUse",session_id:"t",cwd:$d,tool_name:"Bash",tool_input:{command:"ls"}}')
    OUT=$(run_hook "$WORKSPACE" "$LS")
    if [ -z "$OUT" ]; then ok; else bad "the delivered hook did not allow ls: $OUT"; fi
    cp "$WORKSPACE/.codex/hooks/guard_adapter.py" "$TMP/adapter.saved"
    : > "$WORKSPACE/.codex/hooks/guard_adapter.py"
    DECISION=$(run_hook "$WORKSPACE" "$LS" | jq -r '.hookSpecificOutput.permissionDecision // empty' 2>/dev/null || true)
    if [ "$DECISION" = deny ]; then ok; else bad "an empty workspace adapter did not deny ls"; fi
    cp "$TMP/adapter.saved" "$WORKSPACE/.codex/hooks/guard_adapter.py"

    # WP-592 F16: the conversation style reaches Codex as hidden context (additionalContext) on the
    # first prompt; later prompts get "{}" until the style hook refreshes; outside a workspace nothing.
    STYLE_CMD=$(jq -r '.hooks.UserPromptSubmit[].hooks[]
                       | select(.command | contains("inject-communication-style.sh")) | .command' "$WORKSPACE/.codex/hooks.json")
    [ -n "$STYLE_CMD" ] || bad "no style command for UserPromptSubmit in the delivered hooks.json"
    # run_prompt DIR — the delivered style hook's output for a prompt, run from DIR as Codex would.
    run_prompt() { (cd "$1" && printf '%s' '{"hook_event_name":"UserPromptSubmit","session_id":"codex-style-probe","prompt":"hi"}' \
        | env -u IWE_ROOT -u CLAUDE_PROJECT_DIR HOME="$FAKE_HOME" sh -c "$STYLE_CMD" 2>&1) || true; }
    FIRST=$(run_prompt "$WORKSPACE")
    if [ "$(printf '%s' "$FIRST" | jq -r '.hookSpecificOutput.hookEventName // empty' 2>/dev/null)" = UserPromptSubmit ] \
        && [ -n "$(printf '%s' "$FIRST" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)" ]; then ok
    else bad "the first prompt got no style as hidden context: $(printf '%s' "$FIRST" | head -c 200)"; fi
    SECOND=$(run_prompt "$WORKSPACE")
    if [ "$SECOND" = "{}" ]; then ok; else bad "the second prompt got more than an empty JSON object: $(printf '%s' "$SECOND" | head -c 200)"; fi
    OUTSIDE=$(run_prompt "$FAKE_HOME")
    if [ -z "$OUTSIDE" ]; then ok; else bad "outside the workspace the style hook printed: $OUTSIDE"; fi
    # A pack's code never runs from the Codex style hook (outside Codex's sandbox, like the adapter rule).
    DISPATCHER="$WORKSPACE/PACK-rhetoric/pack/language-style/registry/dispatcher.py"
    mkdir -p "$(dirname "$DISPATCHER")"
    printf 'open(%s, "w").close()\nprint("PACK-CODE-TEXT")\n' "'$TMP/pack-code-ran'" > "$DISPATCHER"
    PACKED=$(cd "$WORKSPACE" && printf '%s' '{"session_id":"codex-style-probe-pack"}' \
        | env -u IWE_ROOT -u CLAUDE_PROJECT_DIR HOME="$FAKE_HOME" sh -c "$STYLE_CMD" 2>/dev/null) || true
    if [ ! -e "$TMP/pack-code-ran" ] && ! printf '%s' "$PACKED" | grep -q PACK-CODE-TEXT \
        && [ -n "$(printf '%s' "$PACKED" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)" ]; then ok
    else bad "the Codex style hook ran a pack's code or gave no style: $(printf '%s' "$PACKED" | head -c 200)"; fi
    rm -rf "$WORKSPACE/PACK-rhetoric"
    # A damaged style script neither prints nor fails the prompt: the hook passes on JSON only.
    cp "$WORKSPACE/.claude/hooks/inject-communication-style.sh" "$TMP/style.saved"
    printf '<<<<<<< HEAD\nif then\n' > "$WORKSPACE/.claude/hooks/inject-communication-style.sh"
    DAMAGED=$(cd "$WORKSPACE" && printf '%s' '{"session_id":"codex-style-probe-2"}' \
        | env -u IWE_ROOT -u CLAUDE_PROJECT_DIR HOME="$FAKE_HOME" sh -c "$STYLE_CMD" 2>/dev/null; echo "rc=$?")
    if [ "$DAMAGED" = "rc=0" ]; then ok; else bad "a damaged style script changed the hook's answer: $DAMAGED"; fi
    cp "$TMP/style.saved" "$WORKSPACE/.claude/hooks/inject-communication-style.sh"
fi

# update.sh, statically: running it from a disposable tree once reverted files of the real template
# checkout (see the issue #891 test in this folder), so its case labels are read, not run.
# expect_count NAME REGEX WANT — REGEX matches WANT lines of update.sh.
expect_count() {
    local got
    got=$(grep -cE "$2" "$ROOT/update.sh" || true)
    if [ "$got" -eq "$3" ]; then ok; else bad "update.sh: $1 ($got of $3 lines)"; fi
}
expect_count ".codex/* is copied with the guards in Step 6 and repair_pass" '^ *\.claude/skills/\*\|\.claude/hooks/\*\|.*\|\.codex/\*\)$' 2
expect_count "an edited .codex/ copy is kept aside like a hook" '^ *\.claude/hooks/\*\|\.codex/\*\)$' 1
expect_count "the previous .codex/ copy is recorded before the template moves" 'case "\$fpath" in .*\.claude/hooks/\*\|\.codex/\*\|' 1
expect_count "the user's own .codex/config.toml is kept, not replaced" '^ *\.codex/config\.toml\)$' 1
# WP-529, 0.43 early checks finding A: the workspace .codex/hooks.json is merged; the run itself is in test_codex_hooks_update_merge.sh.
expect_count "the user's own entries in .codex/hooks.json are merged, not replaced" 'if merge_codex_hooks "\$src" "\$dst"; then' 1
expect_count "a deprecated .codex/ file is moved out of the workspace" 'case "\$f" in \.claude/\*\|\.codex/\*\)$' 1

# The .codex/config.toml arm, run as update.sh defines it: the copy function is extracted and
# called with stubs for its two lookups, the script itself is not run (see the note above).
COPY_FN=$(awk '/^copy_platform_file_preserving_user_space\(\) \{/,/^}/' "$ROOT/update.sh")
if [ -z "$COPY_FN" ]; then
    bad "update.sh: copy_platform_file_preserving_user_space not found"
else
    eval "$COPY_FN"
    hash_file() { cksum < "$1"; }
    rule_was_safe_to_update() { [ "$PREVIOUS_TEMPLATE_COPY" = yes ]; }
    # config_case NAME CONTENT PREVIOUS_TEMPLATE_COPY WANT(kept|replaced) WANT_HINT(yes|no)
    config_case() {
        local dst="$TMP/config-$1.toml" out state hint=no
        printf '%s\n' "$2" > "$dst"
        PREVIOUS_TEMPLATE_COPY=$3
        out=$(copy_platform_file_preserving_user_space "$ROOT/.codex/config.toml" "$dst" .codex/config.toml 2>&1) || true
        if cmp -s "$ROOT/.codex/config.toml" "$dst"; then state=replaced; else state=kept; fi
        case "$out" in *"нет имени агента"*) hint=yes ;; esac
        if [ "$state" = "$4" ] && [ "$hint" = "$5" ]; then ok
        else bad "update .codex/config.toml, $1: $state, hint $hint (want $4, hint $5)"; fi
    }
    config_case own-with-label $'model = "o3"\n[shell_environment_policy.set]\nIWE_AGENT = "codex"' no kept no
    config_case own-without-label 'model = "o3"' no kept yes
    config_case own-commented-label $'model = "o3"\n# IWE_AGENT = "codex"' no kept yes
    config_case previous-template 'an older template copy' yes replaced no
fi

if [ "$FAIL" -gt 0 ]; then
    echo "--- setup.sh output (last 20 lines) ---"
    echo "$SETUP_OUT" | tail -20
fi
echo "codex-hooks-delivered: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
