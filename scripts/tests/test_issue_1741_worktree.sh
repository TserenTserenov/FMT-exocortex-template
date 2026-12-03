#!/usr/bin/env bash
# test_issue_1741_worktree.sh — regression for issue #1741.
#
# protocol-artifact-validate.sh always validated the DayPlan of the main
# governance checkout ($IWE_WORKSPACE/$IWE_GOVERNANCE_REPO). A session that
# works in an isolated worktree of that repo (session-guard.sh open --isolate;
# the default for the strategy session since #1700) commits there, while the
# main checkout keeps an older plan, so a correct commit was blocked by a file
# it did not touch. The hook now validates the checkout the command commits in
# when it is a worktree of the same repository.
#
# The hook is run for real against throwaway repos; the assertions look at the
# multiplier error, which the "bad" plan triggers and the "good" plan does not.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
HOOK="$ROOT/.claude/hooks/protocol-artifact-validate.sh"

fail=0
ok()  { echo "PASS: $1"; }
bad() { echo "FAIL: $1"; fail=$((fail + 1)); }

if ! command -v jq >/dev/null 2>&1; then
    echo "SKIP: jq not installed — the hook itself needs it"
    exit 0
fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

DATE=2026-12-01
PLAN="current/DayPlan $DATE.md"
GOOD='**Бюджет дня:** ~6h РП / ~8h физ / мультипликатор ~1.2x'
BAD='**Бюджет дня:** ~6h РП / ~8h физ'
MULT_ERR='Мультипликатор не найден'

write_plan() {  # <checkout> <budget-line>
    printf '# DayPlan %s\n\n## План на сегодня\n%s\n' "$DATE" "$2" > "$1/$PLAN"
}

# make_case <name> <main-budget> <worktree-budget>: governance repo whose main
# checkout holds one plan and an isolated worktree holds another.
make_case() {
    local ws="$TMP/$1" gov wt
    gov="$ws/DS-strategy"
    wt="$ws/.iwe-runtime/isolated-worktrees/s1"
    mkdir -p "$gov/current"
    git -C "$gov" init -q
    git -C "$gov" config user.email t@example.invalid
    git -C "$gov" config user.name t
    write_plan "$gov" "$2"
    git -C "$gov" add -- "$PLAN"
    git -C "$gov" commit -q -m base
    git -C "$gov" worktree add -q -b session "$wt"
    write_plan "$wt" "$3"
    echo "$ws"
}

run_hook() {  # <ws> <command> [cwd]
    jq -n --arg c "$2" --arg d "${3:-$1}" '{tool_name: "Bash", cwd: $d, tool_input: {command: $c}}' \
        | IWE_WORKSPACE="$1" IWE_GOVERNANCE_REPO=DS-strategy bash "$HOOK"
}

WT_REL=".iwe-runtime/isolated-worktrees/s1"

# --- 1. the reported case: good plan in the worktree, bad one in the main checkout ---
WS=$(make_case reported "$BAD" "$GOOD")
OUT=$(run_hook "$WS" "(cd \"$WS/$WT_REL\" && git add -- \"$PLAN\" && git commit -m 'day plan')")
if grep -q "$MULT_ERR" <<<"$OUT"; then
    bad "worktree commit is validated against the main checkout"
else
    ok "worktree commit validates the worktree's plan"
fi

# --- 2. negative control: bad plan in the worktree must still be blocked ---
WS=$(make_case negative "$GOOD" "$BAD")
OUT=$(run_hook "$WS" "(cd \"$WS/$WT_REL\" && git add -- \"$PLAN\" && git commit -m x)")
if grep -q "$MULT_ERR" <<<"$OUT"; then
    ok "bad plan in the worktree is still rejected"
else
    bad "validator lost the worktree's own defect"
fi

# --- 3. relative cd from the hook's cwd, message with an unbalanced quote ---
WS=$(make_case relative "$BAD" "$GOOD")
OUT=$(run_hook "$WS" "cd $WT_REL && git add -- \"$PLAN\" && git commit -m \"don't block\"")
if grep -q "$MULT_ERR" <<<"$OUT"; then
    bad "relative cd into the worktree is not followed"
else
    ok "relative cd into the worktree is followed"
fi

# --- 4. no cd, hook cwd inside the worktree ---
WS=$(make_case cwd "$BAD" "$GOOD")
OUT=$(run_hook "$WS" "git add -- \"$PLAN\" && git commit -m x" "$WS/$WT_REL")
if grep -q "$MULT_ERR" <<<"$OUT"; then
    bad "hook cwd inside the worktree is ignored"
else
    ok "hook cwd inside the worktree is used"
fi

# --- 5. main checkout unchanged: committing there still validates it ---
WS=$(make_case main "$BAD" "$GOOD")
OUT=$(run_hook "$WS" "cd \"$WS/DS-strategy\" && git add -- \"$PLAN\" && git commit -m x")
if grep -q "$MULT_ERR" <<<"$OUT"; then
    ok "main checkout commit still validates the main checkout"
else
    bad "main checkout commit is no longer validated"
fi

# --- 6. an unrelated repository is not mistaken for the governance repo ---
WS=$(make_case unrelated "$BAD" "$GOOD")
OTHER="$TMP/other"
mkdir -p "$OTHER/current"
git -C "$OTHER" init -q
write_plan "$OTHER" "$GOOD"
OUT=$(run_hook "$WS" "cd \"$OTHER\" && git add -- \"$PLAN\" && git commit -m x")
if grep -q "$MULT_ERR" <<<"$OUT"; then
    ok "unrelated repo keeps the previous behaviour (main checkout validated)"
else
    bad "unrelated repo was treated as a governance worktree"
fi

# --- 7. `cd a || cd b`: the directory is unknown, the main checkout is validated ---
WS=$(make_case alternative "$BAD" "$GOOD")
OUT=$(run_hook "$WS" "cd \"$WS/DS-strategy\" || cd \"$WS/$WT_REL\"; git add -- \"$PLAN\" && git commit -m x")
if grep -q "$MULT_ERR" <<<"$OUT"; then
    ok "'cd a || cd b' does not switch to the second directory"
else
    bad "'cd a || cd b' let the main checkout's bad plan through"
fi

if [ "$fail" -eq 0 ]; then
    echo "test_issue_1741: ALL PASS"
else
    echo "test_issue_1741: $fail FAILURE(S)"
fi
exit "$fail"
