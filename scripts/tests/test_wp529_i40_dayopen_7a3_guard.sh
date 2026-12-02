#!/usr/bin/env bash
# WP-529 И-40: the day-open step 7a3 block must pass the template destructive
# guard. The 0.43 version chose the program through a variable with two possible
# values (`PY=$(find-python3.sh) || PY=python3`, then `"$PY" …`); the guard
# refuses such a command as an ambiguous literal, so step 7a3 never ran.
#   1. Control: the old two-value form is refused with that exact reason, under the
#      Claude Code call and under the Codex adapter (the check can see the defect).
#   2. The 7a3 block as written in the skill passes both.
#   3. A python3 with PyYAML is found: both programs run, and the budget program
#      gets --hours-scope week when the week sync answers hours-scope=week.
#   4. No python3 with PyYAML: the block ends successfully, says the step was not
#      done with the resolver's reason, and runs neither program.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SKILL="$ROOT/.claude/skills/day-open/SKILL.md"
GUARD="$ROOT/.claude/hooks/destructive-guard.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

# Feed a command to the guard as a Claude Code Bash call; prints the guard's exit code.
claude_guard_rc() {
    jq -n --rawfile cmd "$1" \
        '{tool_name:"Bash",hook_event_name:"PreToolUse",tool_input:{command:$cmd},cwd:"/tmp"}' \
        >"$TMP/claude.json" || fail "jq could not build the Claude Code call"
    (cd "$TMP" && bash "$GUARD") <"$TMP/claude.json" >"$TMP/guard.out" 2>&1
    echo $?
}

# A workspace with the Codex adapter and the template guards, as setup.sh lays it out.
SITE="$TMP/site"
mkdir -p "$SITE/.codex/hooks"
cp "$ROOT/.codex/hooks/guard_adapter.py" "$SITE/.codex/hooks/"
cp -R "$ROOT/.claude" "$SITE/.claude"
cp "$ROOT/update-manifest.json" "$SITE/"
git init -q "$SITE"

# Feed a command to the destructive guard through the Codex adapter; prints its
# stdout (empty = allow, otherwise the deny JSON).
codex_guard_out() {
    jq -n --rawfile cmd "$1" --arg cwd "$SITE" \
        '{hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:{command:$cmd},cwd:$cwd,session_id:"019d-test"}' \
        >"$TMP/codex.json" || fail "jq could not build the Codex call"
    env -i PATH="/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin" HOME="$SITE" IWE_TEMPLATE="$SITE" \
        python3 -I "$SITE/.codex/hooks/guard_adapter.py" destructive-guard.sh <"$TMP/codex.json" 2>"$TMP/codex.err" \
        || fail "Codex adapter exited non-zero: $(cat "$TMP/codex.err")"
}

awk '/^\*\*7a3\.\*\*/{s=1} s&&/^```bash/{b=1;next} b&&/^```/{exit} b{print}' "$SKILL" > "$TMP/step7a3.sh"
[ -s "$TMP/step7a3.sh" ] || fail "could not extract the step 7a3 bash block"

# 1. Control.
cat > "$TMP/old.sh" <<'EOF'
PY=$("${IWE_SCRIPTS:-$HOME/IWE/scripts}/lib/find-python3.sh" 2>/dev/null) || PY=python3
"$PY" "${IWE_SCRIPTS:-$HOME/IWE/scripts}/day-open-budget-patch.py" --dayplan x
EOF
rc=$(claude_guard_rc "$TMP/old.sh") || fail "Claude Code guard check could not run"
if [ "$rc" -ne 2 ] || ! grep -q 'ambiguous literal command' "$TMP/guard.out"; then
    fail "control: Claude Code guard did not refuse the old form as ambiguous (rc=$rc): $(head -c 300 "$TMP/guard.out")"
fi
out=$(codex_guard_out "$TMP/old.sh") || fail "Codex adapter check failed"
if ! jq -e '.hookSpecificOutput.permissionDecision == "deny"' <<<"$out" >/dev/null \
    || ! grep -q 'ambiguous literal command' <<<"$out"; then
    fail "control: Codex adapter did not deny the old form as ambiguous: ${out:-<allow>}"
fi

# 2. The current block passes.
rc=$(claude_guard_rc "$TMP/step7a3.sh") || fail "Claude Code guard check could not run"
[ "$rc" -eq 0 ] || fail "Claude Code guard refused the step 7a3 block (rc=$rc): $(head -c 300 "$TMP/guard.out")"
out=$(codex_guard_out "$TMP/step7a3.sh") || fail "Codex adapter check failed"
[ -z "$out" ] || fail "Codex adapter refused the step 7a3 block: $out"

# Fake scripts folder: a resolver and two programs. The fake interpreter logs
# each call with its arguments; the week sync answers hours-scope=week.
fake_scripts() {
    rm -rf "$TMP/scripts" "$TMP/calls.log"
    mkdir -p "$TMP/scripts/lib"
    touch "$TMP/scripts/day-open-week-sync-patch.py" "$TMP/scripts/day-open-budget-patch.py"
    cat > "$TMP/fake-python" <<EOF
#!/bin/bash
printf '%s\n' "\$*" >> "$TMP/calls.log"
case "\$1" in *week-sync-patch.py) echo "hours-scope=week" ;; esac
EOF
    chmod +x "$TMP/fake-python"
}
run_block() {
    (cd "$TMP" && IWE_SCRIPTS="$TMP/scripts" IWE_ROOT="$TMP" DAYPLAN="$TMP/DayPlan.md" \
        bash "$TMP/step7a3.sh") >"$TMP/run.out" 2>&1
}

# 3. Python found.
fake_scripts
printf '#!/bin/bash\necho "%s"\n' "$TMP/fake-python" > "$TMP/scripts/lib/find-python3.sh"
run_block || fail "block failed with a python3 found: $(cat "$TMP/run.out")"
grep -q 'week-sync-patch.py .*--dayplan' "$TMP/calls.log" || fail "week sync did not run: $(cat "$TMP/calls.log" 2>/dev/null)"
grep -q 'budget-patch.py .*--hours-scope week' "$TMP/calls.log" \
    || fail "budget program did not get --hours-scope week: $(cat "$TMP/calls.log" 2>/dev/null)"

# 4. No python3 with PyYAML.
fake_scripts
printf '#!/bin/bash\necho "no python3 with PyYAML" >&2\nexit 1\n' > "$TMP/scripts/lib/find-python3.sh"
run_block || fail "block failed without python3 instead of reporting it: $(cat "$TMP/run.out")"
grep -q 'Шаг 7a3 не выполнен' "$TMP/run.out" || fail "no 'step not done' message when python3 is missing: $(cat "$TMP/run.out")"
grep -q 'no python3 with PyYAML' "$TMP/run.out" || fail "the resolver's reason was swallowed"
[ ! -e "$TMP/calls.log" ] || fail "a patch program ran although no suitable python3 was found: $(cat "$TMP/calls.log")"

echo "PASS: step 7a3 passes the destructive guard (Claude Code and Codex adapter), runs with python3 found and stops cleanly without it"
