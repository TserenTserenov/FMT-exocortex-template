#!/usr/bin/env bash
# test_issue_1716_ke_cp1251.sh — issue #1716: on Windows (Git Bash, console cp1251)
# `ke-queue-stats.sh --dayplan-row` died with UnicodeEncodeError in ke-report-state.py
# printing the status signal ("🔴"), so Day Open lost the KE queue row. The console is
# simulated with PYTHONIOENCODING=cp1251 in the caller's environment.
# Contract: every output mode of the queue stats (--dayplan-row, --human, --list) exits 0,
# prints its row and has no Unicode error. Red before the fix (exit 1, «UnicodeEncodeError»).
#
# Bash 3.2 compatible. Usage: bash scripts/tests/test_issue_1716_ke_cp1251.sh
set -uo pipefail

TEMPLATE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
STATS="$TEMPLATE_ROOT/scripts/ke-queue-stats.sh"
TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT
export TMPDIR

if ! bash "$TEMPLATE_ROOT/scripts/lib/find-python3.sh" >/dev/null 2>&1; then
  echo "SKIP: no Python with PyYAML is available"
  exit 0
fi

FAIL_COUNT=0
fail() { echo "  ❌ FAIL: $*" >&2; FAIL_COUNT=$((FAIL_COUNT + 1)); }
pass() { echo "  ✅ PASS: $*"; }

# One report waiting for a decision for 8 days: the signal is "🔴", absent from cp1251.
QUEUE="$TMPDIR/extraction-reports"
mkdir -p "$QUEUE"
printf -- '---\ntype: extraction-report\nstatus: pending-review\ndate: 2026-12-01\n---\n\n## Кандидат #1\n\nЗнание «пример» → Pack.\n' \
  > "$QUEUE/2026-12-01-знание.md"

# check_mode <mode-flag> <expected-substring>
check_mode() {
  local mode="$1" expected="$2" out rc
  out=$(PYTHONIOENCODING=cp1251 bash "$STATS" "$mode" --reports-dir "$QUEUE" --today 2026-12-09 2>&1)
  rc=$?
  if [ "$rc" -eq 0 ]; then pass "$mode exits 0 under a cp1251 console"
  else fail "$mode: exit $rc; output: $(printf '%s' "$out" | tail -3)"; fi
  if grep -qE 'UnicodeEncodeError|UnicodeDecodeError|Traceback' <<<"$out"; then
    fail "$mode: a Unicode error in the output: $(grep -m1 -E 'Unicode|Traceback' <<<"$out")"
  else
    pass "$mode: no Unicode error in the output"
  fi
  if grep -qF -- "$expected" <<<"$out"; then pass "$mode prints its row"
  else fail "$mode: no «$expected» in the output: $out"; fi
}

check_mode --dayplan-row '| 🔴 | — | **apply-captures** — 1 незавершённых отчётов; решить: 1'
check_mode --human '| KE-очередь | 🔴 |'
check_mode --list '"report": "2026-12-01-знание.md"'

echo
if [ "$FAIL_COUNT" -gt 0 ]; then
  echo "FAILED: $FAIL_COUNT check(s)"
  exit 1
fi
echo "PASS"
