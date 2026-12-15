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
#      The block sets the day plan path itself (step 7a variables do not carry over
#      to a separate command run).
#   4. The week sync fails: the block still ends successfully and the budget program
#      gets --hours-scope day.
#   5. No python3 with PyYAML: the block ends successfully, says the step was not
#      done with the resolver's reason, and runs neither program by any interpreter.
#   6. The peer-conversation capability-check block (same defect type: a command name
#      taken from a variable, `$ok && …`) passes the guard under both agents.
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
DAY="2026-12-02"
GOV="$TMP/gov"
mkdir -p "$GOV/current"
# The plan of the week containing $DAY (ISO W49 starts 2026-11-30), chosen by
# resolve_week_plan_file; a seed-like "WeekPlan W1.md" must not be taken (WP-529 N9).
printf '# План недели\n' > "$GOV/current/WeekPlan W49 2026-11-30.md"
printf '# План недели\n' > "$GOV/current/WeekPlan W1.md"
sed -e "s#<governance-repo>#$GOV#g" -e "s#YYYY-MM-DD#$DAY#g" "$TMP/step7a3.sh" > "$TMP/step7a3.run.sh"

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

# Fake scripts folder: a resolver and two programs. The fake interpreter logs each
# call with its arguments; the week sync answers hours-scope=week, or fails with
# code 3 when SYNC_FAILS=1. The programs themselves write a marker, so a run by
# any other interpreter (a literal python3) is seen too.
fake_scripts() {
    rm -rf "$TMP/scripts" "$TMP/calls.log" "$TMP/direct.log"
    mkdir -p "$TMP/scripts/lib"
    cp "$ROOT/scripts/lib/week-label.sh" "$TMP/scripts/lib/"
    for prog in day-open-week-sync-patch.py day-open-budget-patch.py; do
        printf 'open(%s, "a").write("%s\\n")\n' "'$TMP/direct.log'" "$prog" > "$TMP/scripts/$prog"
    done
    cat > "$TMP/fake-python" <<EOF
#!/bin/bash
printf '%s\n' "\$*" >> "$TMP/calls.log"
case "\$1" in
    *week-sync-patch.py) [ "\${SYNC_FAILS:-0}" = 1 ] && exit 3; echo "hours-scope=week" ;;
esac
EOF
    chmod +x "$TMP/fake-python"
}
# Strict mode (-e): a failing program must not stop the block; that is what its
# `|| true` guards are for.
run_block() {
    (cd "$TMP" && env -u DAYPLAN IWE_SCRIPTS="$TMP/scripts" IWE_ROOT="$TMP" \
        bash -e "$TMP/step7a3.run.sh") >"$TMP/run.out" 2>&1
}
found_python() { printf '#!/bin/bash\necho "%s"\n' "$TMP/fake-python" > "$TMP/scripts/lib/find-python3.sh"; }

# 3. Python found.
fake_scripts; found_python
run_block || fail "block failed with a python3 found: $(cat "$TMP/run.out")"
grep -qF "week-sync-patch.py --dayplan $GOV/current/DayPlan $DAY.md" "$TMP/calls.log" \
    || fail "week sync did not run on the day plan: $(cat "$TMP/calls.log" 2>/dev/null)"
grep -qF -- "--weekplan $GOV/current/WeekPlan W49 2026-11-30.md" "$TMP/calls.log" \
    || fail "week sync did not get the plan of the day's week: $(cat "$TMP/calls.log" 2>/dev/null)"
grep -q 'budget-patch.py .*--hours-scope week' "$TMP/calls.log" \
    || fail "budget program did not get --hours-scope week: $(cat "$TMP/calls.log" 2>/dev/null)"

# 3z. The agent's shell may be zsh (macOS default): the block must find the plan
# there too, not report "no week plan" (WP-529 N9, independent review 15.12).
if command -v zsh >/dev/null 2>&1; then
    fake_scripts; found_python
    (cd "$TMP" && env -u DAYPLAN IWE_SCRIPTS="$TMP/scripts" IWE_ROOT="$TMP" \
        zsh -f "$TMP/step7a3.run.sh") >"$TMP/run.out" 2>&1 || fail "block failed under zsh: $(cat "$TMP/run.out")"
    grep -qF -- "--weekplan $GOV/current/WeekPlan W49 2026-11-30.md" "$TMP/calls.log" \
        || fail "under zsh the week sync did not get the plan of the day's week: $(cat "$TMP/run.out")"
fi

# 4. Week sync fails.
fake_scripts; found_python
SYNC_FAILS=1 run_block || fail "block failed when the week sync failed: $(cat "$TMP/run.out")"
grep -q 'budget-patch.py .*--hours-scope day' "$TMP/calls.log" \
    || fail "budget program did not fall back to --hours-scope day: $(cat "$TMP/calls.log" 2>/dev/null)"

# 4a. No plan for the day's week (new installation: only the seed W1): the week
# sync is skipped with a line, the budget program still runs on day hours.
mv "$GOV/current/WeekPlan W49 2026-11-30.md" "$TMP/W49.keep"
fake_scripts; found_python
run_block || fail "block failed without a week plan: $(cat "$TMP/run.out")"
grep -q 'week-sync-patch.py' "$TMP/calls.log" \
    && fail "week sync ran without a plan for the week: $(cat "$TMP/calls.log")"
grep -q 'budget-patch.py .*--hours-scope day' "$TMP/calls.log" \
    || fail "budget program did not run on day hours without a week plan: $(cat "$TMP/calls.log" 2>/dev/null)"
grep -qF 'Сверка с планом недели пропущена' "$TMP/run.out" \
    || fail "no skip line without a week plan: $(cat "$TMP/run.out")"
mv "$TMP/W49.keep" "$GOV/current/WeekPlan W49 2026-11-30.md"

# 5. No python3 with PyYAML.
fake_scripts
printf '#!/bin/bash\necho "no python3 with PyYAML" >&2\nexit 1\n' > "$TMP/scripts/lib/find-python3.sh"
run_block || fail "block failed without python3 instead of reporting it: $(cat "$TMP/run.out")"
grep -q 'Шаг 7a3 не выполнен' "$TMP/run.out" || fail "no 'step not done' message when python3 is missing: $(cat "$TMP/run.out")"
grep -q 'no python3 with PyYAML' "$TMP/run.out" || fail "the resolver's reason was swallowed"
[ ! -e "$TMP/calls.log" ] || fail "a patch program ran although no suitable python3 was found: $(cat "$TMP/calls.log")"
[ ! -e "$TMP/direct.log" ] || fail "a patch program ran by another interpreter: $(cat "$TMP/direct.log")"

# 6. peer-conversation capability check.
awk '/^\*\*§0в\.2/{s=1} s&&/^ *```bash/{b=1;next} b&&/^ *```/{exit} b{print}' \
    "$ROOT/.claude/skills/peer-conversation/SKILL.md" > "$TMP/peer-check.sh"
grep -q 'remaining+=' "$TMP/peer-check.sh" || fail "could not extract the peer-conversation capability-check block"
rc=$(claude_guard_rc "$TMP/peer-check.sh") || fail "Claude Code guard check could not run"
[ "$rc" -eq 0 ] || fail "Claude Code guard refused the peer-conversation check block (rc=$rc): $(head -c 300 "$TMP/guard.out")"
out=$(codex_guard_out "$TMP/peer-check.sh") || fail "Codex adapter check failed"
[ -z "$out" ] || fail "Codex adapter refused the peer-conversation check block: $out"

echo "PASS: step 7a3 and the peer-conversation check pass the destructive guard (Claude Code and Codex adapter); 7a3 runs on its own day plan path, falls back to day hours, stops cleanly without python3"
