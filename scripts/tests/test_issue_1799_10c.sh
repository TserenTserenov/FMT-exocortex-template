#!/usr/bin/env bash
# Issue #1799: the day-close step 10c block must pass the template destructive
# guard without a manual confirmation. The previous form put quoted words inside
# $(…) before a redirect into ~/.claude/state, and the guard answered "ask".
#   1. Control: that form still gets "ask" (the check can see the defect).
#   2. The 10c block as written in the skill gets no decision at all.
#   3. Run for real in bash (and zsh where installed), without errexit as an
#      agent runs it, the block writes the mark with the governance repo commit:
#      variable unset, empty, plain name and a path with a space.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SKILL="$ROOT/.claude/skills/day-close/SKILL.md"
GUARD="$ROOT/.claude/hooks/destructive-guard.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

# Feed a command file to the guard as a Claude Code Bash call; prints the guard's stdout.
guard_out() {
    jq -n --rawfile cmd "$1" \
        '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$cmd},cwd:"/tmp"}' \
        >"$TMP/call.json" || fail "jq could not build the call"
    (cd "$TMP" && bash "$GUARD") <"$TMP/call.json" 2>"$TMP/guard.err" \
        || fail "guard refused the command: $(cat "$TMP/guard.err")"
}

cat >"$TMP/old.sh" <<'OLD'
jq -n \
  --arg commit "$(git -C "${IWE_GOVERNANCE_REPO:-DS-strategy}" rev-parse HEAD)" \
  '{commit_hash: $commit}' \
  > ~/.claude/state/day-close-last-success.json
OLD
out="$(guard_out "$TMP/old.sh")" || exit 1
[ "$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision // empty')" = "ask" ] \
    || fail "control: the old form was expected to get ask, got: ${out}"

awk '/^### 10c\./{s=1} s&&/^```bash/{b=1;next} b&&/^```/{exit} b{print}' "$SKILL" >"$TMP/step10c.sh"
[ -s "$TMP/step10c.sh" ] || fail "could not extract the step 10c bash block"
out="$(guard_out "$TMP/step10c.sh")" || exit 1
[ -z "$out" ] || fail "step 10c still gets a guard decision: ${out}"

mkdir -p "$TMP/work"
for repo in "DS-strategy" "gov" "my gov"; do
    git init -q "$TMP/work/$repo"
    git -C "$TMP/work/$repo" -c user.name=t -c user.email=t@example.invalid \
        commit -q --allow-empty -m "init of $repo"
done

# run_block <shell> <expected repo folder> [env assignment]: run 10c and check the mark.
run_block() {
    local shell="$1" repo="$2" home mark
    shift 2
    home="$(mktemp -d "$TMP/home.XXXXXX")"
    (cd "$TMP/work" && env -u IWE_GOVERNANCE_REPO HOME="$home" "$@" "$shell" "$TMP/step10c.sh") \
        || fail "${shell}, ${repo}: the step 10c block failed to run"
    mark="$home/.claude/state/day-close-last-success.json"
    [ "$(jq -r .commit_hash "$mark")" = "$(git -C "$TMP/work/$repo" rev-parse HEAD)" ] \
        || fail "${shell}, ${repo}: the mark does not carry the governance repo commit"
    [ "$(jq -r .status "$mark")" = "success" ] || fail "${shell}, ${repo}: status is not success"
}

for shell in bash zsh; do
    command -v "$shell" >/dev/null 2>&1 || { echo "SKIP: ${shell} is not installed"; continue; }
    run_block "$shell" "DS-strategy"
    run_block "$shell" "DS-strategy" IWE_GOVERNANCE_REPO=
    run_block "$shell" "gov" IWE_GOVERNANCE_REPO=gov
    run_block "$shell" "my gov" "IWE_GOVERNANCE_REPO=my gov"

    # An unreadable repository must not leave a "success" mark behind.
    home="$(mktemp -d "$TMP/home.XXXXXX")"
    (cd "$TMP/work" && HOME="$home" IWE_GOVERNANCE_REPO=missing "$shell" "$TMP/step10c.sh" 2>/dev/null)
    mark="$home/.claude/state/day-close-last-success.json"
    [ -f "$mark" ] && [ ! -s "$mark" ] || fail "${shell}: a missing repository must leave an empty mark"
done

echo "PASS: day-close step 10c passes the guard and writes the mark"
