#!/usr/bin/env bash
# issue #1821: the Day Open "Update IWE" row ran `update.sh --check --fast` under
# the issue-sweep time box (ISSUE_SWEEP_TIMEOUT, 10 s). On slow networks (WSL2)
# the check takes 20-44 s, so the row was always "cannot determine status".
# Now the check has its own UPDATE_CHECK_TIMEOUT (default 60 s), and when the box
# is hit the row names the exceeded limit and the variable to raise it.
#
# The test runs the script's own run_bounded + update block against a fake
# workspace whose update.sh is slow (12 s), i.e. slower than the old 10 s box.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SCAFFOLD="$ROOT/scripts/day-open-scaffold.sh"
SEED="$ROOT/seed/strategy/scripts/day-open-scaffold.sh"

fail=0
pass() { echo "  PASS: $*"; }
fail_test() { echo "  FAIL: $*" >&2; fail=1; }

SANDBOX=$(mktemp -d)
trap 'rm -rf "$SANDBOX"' EXIT

OK_LINE='✓ Версия и состав манифеста совпадают (0.43.1)'
mkdir -p "$SANDBOX/ws/FMT-exocortex-template"
cat > "$SANDBOX/ws/FMT-exocortex-template/update.sh" <<EOF
#!/usr/bin/env bash
sleep 12
echo '$OK_LINE'
EOF

# The harness: run_bounded and the Update IWE block, wrapped in a function
# (the block uses `local`), executed with IWE pointing at the fake workspace.
{
  sed -n '/^run_bounded() {/,/^}/p' "$SCAFFOLD"
  echo 'update_row() {'
  awk '/local upd_output upd_emoji upd_status/ {on=1} on {print} on && /echo "\| Update IWE \|/ {exit}' "$SCAFFOLD"
  echo '}'
  echo 'update_row'
} > "$SANDBOX/harness.sh"

grep -q '^run_bounded() {' "$SANDBOX/harness.sh" || { echo "FAIL: run_bounded not found in $SCAFFOLD" >&2; exit 1; }
grep -q 'echo "| Update IWE |' "$SANDBOX/harness.sh" || { echo "FAIL: Update IWE block not found in $SCAFFOLD" >&2; exit 1; }

if cmp -s "$SCAFFOLD" "$SEED"; then
  pass "seed copy is identical to scripts/day-open-scaffold.sh"
else
  fail_test "seed/strategy/scripts/day-open-scaffold.sh differs from scripts/day-open-scaffold.sh"
fi

# (a) default limit: a 12 s check now completes and yields the real verdict.
row=$(env -u UPDATE_CHECK_TIMEOUT -u ISSUE_SWEEP_TIMEOUT IWE="$SANDBOX/ws" bash "$SANDBOX/harness.sh")
case "$row" in
  "| Update IWE | 🟢 | ${OK_LINE} |") pass "default limit waits for a 12 s check and shows its verdict" ;;
  *) fail_test "default limit: expected the green verdict, got: $row" ;;
esac

# (b) explicit 1 s limit: the row names the exceeded limit and how to raise it.
row=$(UPDATE_CHECK_TIMEOUT=1 IWE="$SANDBOX/ws" bash "$SANDBOX/harness.sh")
case "$row" in
  *"не удалось"*) fail_test "timeout must not be reported as 'cannot determine', got: $row" ;;
  *"предел 1 с"*UPDATE_CHECK_TIMEOUT*) pass "1 s limit: the row names the exceeded limit and UPDATE_CHECK_TIMEOUT" ;;
  *) fail_test "1 s limit: expected the exceeded-limit wording, got: $row" ;;
esac

exit $fail
