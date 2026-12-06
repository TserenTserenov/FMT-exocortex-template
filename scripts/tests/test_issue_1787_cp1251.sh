#!/usr/bin/env bash
# test_issue_1787_cp1251.sh — issue #1787: on Windows (Git Bash, console cp1251) create-wp.sh died at
# step 2/5 with UnicodeEncodeError when an inline Python step printed "✅", rolled back the new WP and
# burnt its number. The console is simulated with PYTHONIOENCODING=cp1251 in the caller's environment.
# Contract: the WP is created (exit 0, one card, one new row in WP-REGISTRY.md) and the output has no
# Unicode error. Red before the fix (exit 1, «UnicodeEncodeError»), green after.
#
# Bash 3.2 compatible. Usage: bash scripts/tests/test_issue_1787_cp1251.sh
set -uo pipefail

TEMPLATE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CREATE_WP="$TEMPLATE_ROOT/scripts/create-wp.sh"
TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT
export TMPDIR
export HOME="$TMPDIR/home"
mkdir -p "$HOME"
export IWE_GOVERNANCE_REPO="strategy"
export IWE_ROOT="$TMPDIR/iwe"
unset CONCEPT_KINDS_REGISTRY IWE_AGENT STYLE_AGENT

if ! bash "$TEMPLATE_ROOT/scripts/lib/find-python3.sh" >/dev/null 2>&1; then
  echo "SKIP: no Python with PyYAML is available"
  exit 0
fi

FAIL_COUNT=0
fail() { echo "  ❌ FAIL: $*" >&2; FAIL_COUNT=$((FAIL_COUNT + 1)); }
pass() { echo "  ✅ PASS: $*"; }

mkdir -p "$IWE_ROOT"
cp -R "$TEMPLATE_ROOT/seed/strategy" "$IWE_ROOT/strategy"
REGISTRY="$IWE_ROOT/strategy/docs/WP-REGISTRY.md"
rows_before=$(grep -c '^|' "$REGISTRY")
printf '{"schema_version":3,"artifact":"Сервер заказов","resolution_path":"keyword","result_type":"system"}' \
  > "$IWE_ROOT/result.json"

OUT=$(PYTHONIOENCODING=cp1251 bash "$CREATE_WP" --budget 1h --priority P4 --verification-class closed-loop \
  --no-consent-check --artifactor-result "$IWE_ROOT/result.json" 2>&1)
RC=$?

if [ "$RC" -eq 0 ]; then pass "create-wp.sh exits 0 under a cp1251 console"
else fail "exit $RC; output: $(printf '%s' "$OUT" | tail -5)"; fi
if grep -qE 'UnicodeEncodeError|UnicodeDecodeError|Traceback' <<<"$OUT"; then
  fail "a Unicode error in the output: $(grep -m1 -E 'Unicode|Traceback' <<<"$OUT")"
else
  pass "no Unicode error in the output"
fi
cards=$(find "$IWE_ROOT/strategy/inbox" -type f -name 'WP-*.md' | wc -l | tr -d ' ')
if [ "$cards" -eq 1 ]; then pass "one card created"; else fail "cards: $cards"; fi
rows_after=$(grep -c '^|' "$REGISTRY")
if [ "$rows_after" -eq $((rows_before + 1)) ]; then pass "one new row in WP-REGISTRY.md"
else fail "registry rows: $rows_before before, $rows_after after"; fi

echo
if [ "$FAIL_COUNT" -gt 0 ]; then
  echo "FAILED: $FAIL_COUNT check(s)"
  exit 1
fi
echo "PASS"
