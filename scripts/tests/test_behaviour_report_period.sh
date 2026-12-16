#!/usr/bin/env bash
# Regression test for behaviour-report.sh period scoping (issue #1715, PR #1859):
#   (a) style-violations.log and style-checks-total.log lines from another month
#       are not counted when --period is given;
#   (b) text output contains both the style and the agent-fault sections;
#   (c) --json parses with jq and carries style_violations, style_checks_total
#       and agent_fault_escalation;
#   (d) with no patterns but style data present the script prints
#       "нет паттернов за <period>" and exits 0; it exits 1 only when every
#       section is empty.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT_DIR/.claude/lib/behaviour-report.sh"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

WS="$TMP_DIR/ws"          # synthetic workspace (IWE_ROOT)
HOME_DIR="$TMP_DIR/home"  # synthetic HOME for ~/.claude/logs
mkdir -p "$WS/.claude/logs" "$HOME_DIR/.claude/logs"

# gate_log: one fired pattern in the requested period.
printf '%s\n' \
  '{"ts":"2026-12-03T09:00:00Z","pattern":"P1_not_capturing","fired":"true"}' \
  > "$WS/.claude/logs/gate_log.jsonl"
# incident-log for the requested period.
printf 'pattern: P2\n' > "$WS/incident-log-2026-12.md"

# style-violations.log: one line inside the period, one outside.
printf '%s\n' \
  '2026-12-03 09:00 | kimi | A1 | desc | example' \
  '2026-11-03 09:00 | kimi | A9 | desc | example' \
  > "$HOME_DIR/.claude/logs/style-violations.log"

# style-checks-total.log: two lines inside the period, one outside.
printf '%s\n' \
  '2026-12-03 09:00 | x' \
  '2026-12-04 09:00 | x' \
  '2026-11-04 09:00 | x' \
  > "$HOME_DIR/.claude/logs/style-checks-total.log"

FAIL=0
assert() {  # <description> <actual> <expected>
    if [ "$2" != "$3" ]; then
        echo "FAIL: $1 (got: $2, expected: $3)"
        FAIL=1
    else
        echo "PASS: $1"
    fi
}

export WORKSPACE_DIR="$WS"
export HOME="$HOME_DIR"

JSON_OUT=$(bash "$SCRIPT" --period 2026-12 --json 2>/dev/null)

# (c) JSON carries the three section keys.
if echo "$JSON_OUT" | jq -e '.style_violations != null and .style_checks_total != null and .agent_fault_escalation != null' >/dev/null 2>&1; then
    assert "--json carries style/fault/checks keys" "0" "0"
else
    assert "--json carries style/fault/checks keys" "1" "0"
fi

# (a) other-month lines are excluded.
assert "style_violations counts only the period" \
    "$(echo "$JSON_OUT" | jq -r '.style_violations | to_entries | length')" "1"
assert "style_violations has A1 (in-period)" \
    "$(echo "$JSON_OUT" | jq -r '.style_violations.A1')" "1"
assert "style_checks_total counts only the period" \
    "$(echo "$JSON_OUT" | jq -r '.style_checks_total')" "2"

# (b) text output contains both sections.
TEXT_OUT=$(bash "$SCRIPT" --period 2026-12 2>/dev/null)
if printf '%s\n' "$TEXT_OUT" | grep -q "Стиль (style-violations.log)"; then
    assert "text has style section" "0" "0"
else
    assert "text has style section" "1" "0"
fi
if printf '%s\n' "$TEXT_OUT" | grep -q "Реестр ошибок агента"; then
    assert "text has agent-fault section" "0" "0"
else
    assert "text has agent-fault section" "1" "0"
fi

# (d1) log file exists but holds only another month -> exit 1 (the flag must
# not fire on mere file existence, only on lines for the period).
set +e
bash "$SCRIPT" --period 2026-13 >/dev/null 2>&1
OTHER_MONTH_RC=$?
set -e
assert "log exists but only other month exits 1" "$OTHER_MONTH_RC" "1"

# (d2) no patterns but style data FOR the period -> "нет паттернов" + exit 0.
set +e
NO_PAT_OUT=$(bash "$SCRIPT" --period 2026-11 2>/dev/null)
NO_PAT_RC=$?
set -e
if printf '%s\n' "$NO_PAT_OUT" | grep -q "нет паттернов за 2026-11"; then
    assert "no-pattern message" "0" "0"
else
    assert "no-pattern message" "1" "0"
fi
assert "no patterns but style data for period exits 0" "$NO_PAT_RC" "0"

# Truly empty (no style logs, no patterns) -> exit 1.
rm -f "$HOME_DIR/.claude/logs/style-violations.log" \
      "$HOME_DIR/.claude/logs/style-checks-total.log"
set +e
bash "$SCRIPT" --period 2026-13 >/dev/null 2>&1
EMPTY_RC=$?
set -e
assert "truly empty exits 1" "$EMPTY_RC" "1"

if [ "$FAIL" = "1" ]; then
    exit 1
fi
echo "PASS: test_behaviour_report_period.sh"
