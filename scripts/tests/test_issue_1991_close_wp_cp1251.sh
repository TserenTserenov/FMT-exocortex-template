#!/usr/bin/env bash
# test_issue_1991_close_wp_cp1251.sh — issue #1991: on Windows (Git Bash, console cp1251) close-wp.sh died
# printing "✅" from its inline Python steps, named the archive file after a mis-encoded Cyrillic title and
# still ended with "закрыт". The console is simulated with PYTHONIOENCODING=cp1251 in the caller's environment.
# Contract: A) the close is complete under cp1251: exit 0, readable archive name, status ✅ in the registry;
# B) when a step fails, the script exits non-zero, names the step and does not report the WP as closed.
#
# Bash 3.2 compatible. Usage: bash scripts/tests/test_issue_1991_close_wp_cp1251.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
CLOSE="$ROOT/scripts/close-wp.sh"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/close-wp-1991.XXXXXX")"
trap 'chmod -R u+w "$TMP" 2>/dev/null; rm -rf -- "$TMP"' EXIT
mkdir -p "$TMP/home"
export HOME="$TMP/home"
unset IWE_ROOT IWE_WORKSPACE IWE_GOVERNANCE_REPO IWE_TEMPLATE IWE_SCRIPTS STRATEGY_DIR

GOV=DS-strategy
PASSES=0
FAILS=0
ok()  { echo "  ✅ PASS: $*"; PASSES=$((PASSES + 1)); }
bad() { echo "  ❌ FAIL: $*" >&2; FAILS=$((FAILS + 1)); }
expect_eq()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: expected [$2], got [$3]"; fi; }
expect_has() { case "$3" in *"$2"*) ok "$1" ;; *) bad "$1: [$2] not found in: $3" ;; esac; }
expect_not() { case "$3" in *"$2"*) bad "$1: [$2] found in: $3" ;; *) ok "$1" ;; esac; }

new_ws() {  # <status icon>
  local d
  d=$(mktemp -d "$TMP/ws.XXXXXX")
  mkdir -p "$d/$GOV/docs" "$d/$GOV/inbox/WP-031" "$d/$GOV/archive/wp-contexts"
  cat > "$d/$GOV/docs/WP-REGISTRY.md" <<REG
| # | P | Название | Ст | Репо | Бюджет |
|---|---|----------|----|------|--------|
| 30 | P2 | **Сосед** | ⏳ | DS-strategy | 1h |
| 31 | P2 | **Задания планировщика** | $1 | DS-strategy | 2h |
REG
  printf -- '---\nwp: 31\nstatus: in_progress\ncreated: 2026-12-01\n---\n\n# WP-31\n' > "$d/$GOV/inbox/WP-031/WP-031.md"
  printf '%s\n' "$d"
}

run_close() {  # <workspace> -> sets OUT and RC
  OUT=$(PYTHONIOENCODING=cp1251 IWE_ROOT="$1" IWE_GOVERNANCE_REPO="$GOV" \
    bash "$CLOSE" --wp 31 --summary "Итог проверки" --reason "Готово" 2>&1)
  RC=$?
}

for icon in "⏳" "🔄"; do
  echo "--- #1991 A: cp1251 console, Cyrillic title, status ${icon} ---"
  WS=$(new_ws "$icon")
  run_close "$WS"
  expect_eq "exit 0" 0 "$RC"
  expect_not "no Unicode error" "UnicodeEncodeError" "$OUT"
  expect_eq "readable archive name" "WP-031-задания-планировщика.md" "$(ls "$WS/$GOV/archive/wp-contexts")"
  expect_eq "row struck, status ✅" "| ~~31~~ | ~~P2~~ | ~~Задания планировщика~~ | ✅ | ~~DS-strategy~~ | ~~2h~~ |" \
    "$(grep '31' "$WS/$GOV/docs/WP-REGISTRY.md")"
  expect_has "the neighbour row is untouched" "| 30 | P2 | **Сосед** | ⏳ | DS-strategy | 1h |" "$(cat "$WS/$GOV/docs/WP-REGISTRY.md")"
  expect_eq "card status done" "status: done" "$(grep '^status:' "$WS/$GOV/inbox/WP-031/WP-031.md")"
done

echo "--- #1991 A2: a repeat with the same text changes nothing in the archive file ---"
run_close "$WS"
expect_eq "second run: exit 0" 0 "$RC"
expect_eq "second run: one archive file" 1 "$(find "$WS/$GOV/archive/wp-contexts" -type f | wc -l | tr -d ' ')"
expect_eq "second run: the result is not duplicated" 1 "$(grep -c 'Итог проверки' "$WS/$GOV/archive/wp-contexts/WP-031-задания-планировщика.md")"

echo "--- #1991 B: a failed step is an error, not a close ---"
if [ "$(id -u)" -eq 0 ]; then
  echo "  SKIP: root ignores read-only files"
else
  for step in "docs/WP-REGISTRY.md|REGISTRY" "archive/wp-contexts|archive" "inbox/WP-031/WP-031.md|inbox"; do
    path=${step%%|*}
    name=${step##*|}
    WS=$(new_ws "🔄")
    chmod a-w "$WS/$GOV/$path"
    run_close "$WS"
    if [ "$RC" -ne 0 ]; then ok "$path read-only: non-zero exit"; else bad "$path read-only: exit 0"; fi
    expect_not "$path read-only: not reported as closed" "✅ WP-031 закрыт" "$OUT"
    expect_has "$path read-only: the error names the step" "$name" "$(grep '❌' <<<"$OUT")"
    chmod u+w "$WS/$GOV/$path"
    run_close "$WS"
    expect_eq "$path writable again: the repeat closes the WP" 0 "$RC"
    expect_eq "$path writable again: archive name" "WP-031-задания-планировщика.md" "$(ls "$WS/$GOV/archive/wp-contexts")"
    expect_eq "$path writable again: card status done" "status: done" "$(grep '^status:' "$WS/$GOV/inbox/WP-031/WP-031.md")"
  done
fi

echo
echo "passed: $PASSES, failed: $FAILS"
[ "$FAILS" -eq 0 ]
