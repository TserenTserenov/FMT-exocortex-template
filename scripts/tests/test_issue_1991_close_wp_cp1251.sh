#!/usr/bin/env bash
# test_issue_1991_close_wp_cp1251.sh — issue #1991: on Windows (Git Bash, console cp1251) close-wp.sh died
# printing "✅" from its inline Python steps, named the archive file after a mis-encoded Cyrillic title and
# still ended with "закрыт". The console is simulated with PYTHONIOENCODING=cp1251 in the caller's environment.
# Contract: A) the close is complete under cp1251: exit 0, readable archive name, status ✅ in the registry;
# B) when a step fails, the script exits non-zero, names the step and does not report the WP as closed;
# C) an unknown number changes nothing; D) the status is found by its column, other rows stay as they were;
# E) CRLF files stay CRLF; F) an older closing section keeps its text.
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

drop_card() {  # <workspace>: without a card the closing section goes to a file in the archive
  rm -r "$1/$GOV/inbox/WP-031"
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
  expect_eq "no second context beside the card" "" "$(ls "$WS/$GOV/archive/wp-contexts")"
  expect_has "the result is in the card" "**Итог:** Итог проверки" "$(cat "$WS/$GOV/inbox/WP-031/WP-031.md")"
  expect_eq "row struck, status ✅" "| ~~31~~ | ~~P2~~ | ~~Задания планировщика~~ | ✅ | ~~DS-strategy~~ | ~~2h~~ |" \
    "$(grep '31' "$WS/$GOV/docs/WP-REGISTRY.md")"
  expect_has "the neighbour row is untouched" "| 30 | P2 | **Сосед** | ⏳ | DS-strategy | 1h |" "$(cat "$WS/$GOV/docs/WP-REGISTRY.md")"
  expect_eq "card status done" "status: done" "$(grep '^status:' "$WS/$GOV/inbox/WP-031/WP-031.md")"
done

echo "--- #1991 A2: a repeat with the same text changes nothing in the card ---"
before=$(cat "$WS/$GOV/inbox/WP-031/WP-031.md")
run_close "$WS"
expect_eq "second run: exit 0" 0 "$RC"
expect_eq "second run: the card is the same" "$before" "$(cat "$WS/$GOV/inbox/WP-031/WP-031.md")"
expect_eq "second run: the closing date in the card is intact" "closed_date: $(date +%Y-%m-%d)" \
  "$(grep -A1 '^created:' "$WS/$GOV/inbox/WP-031/WP-031.md" | tail -1)"
expect_eq "second run: the result is not duplicated" 1 "$(grep -c 'Итог проверки' "$WS/$GOV/inbox/WP-031/WP-031.md")"

echo "--- #1991 A3: cp1251 console, no card: readable name of the archive file ---"
WS=$(new_ws "🔄")
drop_card "$WS"
run_close "$WS"
run_close "$WS"
expect_eq "no card: exit 0" 0 "$RC"
expect_eq "no card: one file with a readable name" "WP-031-задания-планировщика.md" "$(ls "$WS/$GOV/archive/wp-contexts")"
expect_eq "no card: the result is written once" 1 "$(grep -c 'Итог проверки' "$WS/$GOV/archive/wp-contexts/WP-031-задания-планировщика.md")"

echo "--- #1991 B: a failed step is an error, not a close ---"
if [ "$(id -u)" -eq 0 ]; then
  echo "  SKIP: root ignores read-only files"
else
  for step in "docs/WP-REGISTRY.md|REGISTRY" "archive/wp-contexts|archive" "inbox/WP-031/WP-031.md|inbox"; do
    path=${step%%|*}
    name=${step##*|}
    WS=$(new_ws "🔄")
    if [ "$name" = archive ]; then drop_card "$WS"; fi
    chmod a-w "$WS/$GOV/$path"
    run_close "$WS"
    if [ "$RC" -ne 0 ]; then ok "$path read-only: non-zero exit"; else bad "$path read-only: exit 0"; fi
    expect_not "$path read-only: not reported as closed" "✅ WP-031 закрыт" "$OUT"
    expect_has "$path read-only: the error names the step" "$name" "$(grep '❌' <<<"$OUT")"
    chmod u+w "$WS/$GOV/$path"
    run_close "$WS"
    expect_eq "$path writable again: the repeat closes the WP" 0 "$RC"
    if [ "$name" = archive ]; then
      expect_eq "$path writable again: archive name" "WP-031-задания-планировщика.md" "$(ls "$WS/$GOV/archive/wp-contexts")"
    else
      expect_eq "$path writable again: card status done" "status: done" "$(grep '^status:' "$WS/$GOV/inbox/WP-031/WP-031.md")"
      expect_eq "$path writable again: the result is written once" 1 "$(grep -c 'Итог проверки' "$WS/$GOV/inbox/WP-031/WP-031.md")"
    fi
  done
fi

echo "--- #1991 B2: a failed append to the archive file is an error ---"
WS=$(new_ws "🔄")
drop_card "$WS"
printf '# WP-031\n\nСтарый текст\n' > "$WS/$GOV/archive/wp-contexts/WP-031-задания-планировщика.md"
mkdir -p "$TMP/bin"
REAL_AWK=$(command -v awk)
cat > "$TMP/bin/awk" <<STUB
#!/bin/bash
case "\$*" in *eol=*) exit 1 ;; esac
exec "$REAL_AWK" "\$@"
STUB
chmod +x "$TMP/bin/awk"
PATH="$TMP/bin:$PATH" run_close "$WS"
if [ "$RC" -ne 0 ]; then ok "awk fails: non-zero exit"; else bad "awk fails: exit 0"; fi
expect_not "awk fails: not reported as closed" "✅ WP-031 закрыт" "$OUT"

echo "--- #1991 B3: a final status mark in the row is kept ---"
for icon in "✅" "↗️" "📦"; do
  WS=$(new_ws "$icon")
  run_close "$WS"
  expect_has "the mark ${icon} stays" "| ~~Задания планировщика~~ | ${icon} |" "$(grep '31' "$WS/$GOV/docs/WP-REGISTRY.md")"
done

echo "--- #1991 C: a number missing from the registry changes nothing ---"
WS=$(new_ws "🔄")
sed -i.bak '/^| 31 /d' "$WS/$GOV/docs/WP-REGISTRY.md" && rm "$WS/$GOV/docs/WP-REGISTRY.md.bak"
run_close "$WS"
if [ "$RC" -ne 0 ]; then ok "unknown number: non-zero exit"; else bad "unknown number: exit 0"; fi
expect_not "unknown number: not reported as closed" "✅ WP-031 закрыт" "$OUT"
expect_eq "unknown number: no archive file" "" "$(ls "$WS/$GOV/archive/wp-contexts")"
expect_eq "unknown number: the card is untouched" "status: in_progress" "$(grep '^status:' "$WS/$GOV/inbox/WP-031/WP-031.md")"

echo "--- #1991 D: status by column; a struck row of the same number stays as it was ---"
WS=$(new_ws "🔄")
cat > "$WS/$GOV/docs/WP-REGISTRY.md" <<'REG'
| # | Название | Статус | Прогресс |
|---|----------|--------|----------|
| ~~31~~ | ~~Старое имя~~ | 📦 | ~~итог~~ |
| 31 | **Задания планировщика** | 🔄 в работе | ⏳ |
| 310 | **Сосед** | 🔄 | ⏳ |
REG
drop_card "$WS"
run_close "$WS"
expect_eq "column order: exit 0" 0 "$RC"
expect_eq "column order: only the row of the WP changed" "| ~~31~~ | ~~Старое имя~~ | 📦 | ~~итог~~ |
| ~~31~~ | ~~Задания планировщика~~ | ✅ | ⏳ |
| 310 | **Сосед** | 🔄 | ⏳ |" "$(sed -n '3,5p' "$WS/$GOV/docs/WP-REGISTRY.md")"
expect_eq "column order: archive name from the active row" "WP-031-задания-планировщика.md" "$(ls "$WS/$GOV/archive/wp-contexts")"

echo "--- #1991 E: CRLF files stay CRLF ---"
WS=$(new_ws "🔄")
for f in docs/WP-REGISTRY.md inbox/WP-031/WP-031.md; do
  awk '{printf "%s\r\n", $0}' "$WS/$GOV/$f" > "$TMP/crlf" && cat "$TMP/crlf" > "$WS/$GOV/$f"
done
run_close "$WS"
expect_eq "CRLF: exit 0" 0 "$RC"
for f in docs/WP-REGISTRY.md inbox/WP-031/WP-031.md; do
  expect_eq "CRLF: every line of $f" "$(wc -l < "$WS/$GOV/$f" | tr -d ' ')" "$(grep -c $'\r$' "$WS/$GOV/$f")"
done

echo "--- #1991 F: an older closing section followed by another one keeps its text ---"
WS=$(new_ws "🔄")
drop_card "$WS"
OLD="$WS/$GOV/archive/wp-contexts/WP-031-старое-имя.md"
printf '# WP-31\n\n## Закрытие\n\n**Дата:** 2026-01-01\n**Итог:** Прежний итог\n\n## Уроки\n\nУрок\n' > "$OLD"
OUT=$(IWE_ROOT="$WS" IWE_GOVERNANCE_REPO="$GOV" bash "$CLOSE" --wp 31 --summary 'Путь C:\new\1' 2>&1); RC=$?
expect_eq "older section: exit 0" 0 "$RC"
expect_eq "older section: old and new results in order" "# WP-31

## Закрытие

**Дата:** 2026-01-01
**Итог:** Прежний итог

**Дата:** $(date +%Y-%m-%d)
**Итог:** Путь C:\\new\\1

## Уроки

Урок" "$(cat "$OLD")"

echo "--- #1991 G: a result that starts a longer recorded one is still written ---"
OUT=$(IWE_ROOT="$WS" IWE_GOVERNANCE_REPO="$GOV" bash "$CLOSE" --wp 31 --summary 'Путь C:' 2>&1); RC=$?
expect_eq "shorter result: exit 0" 0 "$RC"
expect_eq "shorter result: written" 1 "$(grep -c '^\*\*Итог:\*\* Путь C:$' "$OLD")"

echo "--- #1991 H: no status column is reported; a CRLF archive without a closing section stays CRLF ---"
WS=$(new_ws "🔄")
cat > "$WS/$GOV/docs/WP-REGISTRY.md" <<'REG'
| # | Название | Состояние |
|---|----------|-----------|
| 31 | **Задания планировщика** | 🔄 |
REG
drop_card "$WS"
OLD="$WS/$GOV/archive/wp-contexts/WP-031-старое-имя.md"
printf '# WP-31\r\n\r\nТекст\r\n' > "$OLD"
run_close "$WS"
expect_eq "no status column: exit 0" 0 "$RC"
expect_has "no status column: reported" "Столбец статуса" "$OUT"
expect_has "CRLF archive: the section is written" "Итог проверки" "$(cat "$OLD")"
expect_eq "CRLF archive: every line" "$(wc -l < "$OLD" | tr -d ' ')" "$(grep -c $'\r$' "$OLD")"

echo
echo "passed: $PASSES, failed: $FAILS"
[ "$FAILS" -eq 0 ]
