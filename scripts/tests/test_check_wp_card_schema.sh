#!/bin/bash
# test_check_wp_card_schema.sh -- scripts/check-wp-card-schema.py reports WP card schema problems
# without blocking (WP-529 F281 part 2): required fields, WP status and phase status words from
# the convention, flat files, the card template and the mailbox; the convention is read from the
# repository, or from the template copy when the repository has none; the card create-wp.sh writes
# passes the required check.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)" || { echo "FAIL: cannot resolve template root from $0"; exit 1; }
CHECK="$ROOT/scripts/check-wp-card-schema.py"
PY=$(bash "$ROOT/scripts/lib/find-python3.sh") || { echo "FAIL: no python3 with PyYAML"; exit 1; }
[ -f "$CHECK" ] || { echo "FAIL: $CHECK not found"; exit 1; }

FAILURES=0
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

expect() {  # expect <name> <pattern> <file>
  if grep -qF -- "$2" "$3"; then
    echo "  ok: $1"
  else
    echo "  FAIL: $1 -- нет строки '$2' в отчёте:"; sed 's/^/      /' "$3"
    FAILURES=$((FAILURES + 1))
  fi
}

absent() {  # absent <name> <pattern> <file>
  if grep -qF -- "$2" "$3"; then
    echo "  FAIL: $1 -- лишняя строка '$2' в отчёте"
    FAILURES=$((FAILURES + 1))
  else
    echo "  ok: $1"
  fi
}

card() {  # card <repo> <N> <frontmatter body> [mailbox: yes|no]
  mkdir -p "$1/inbox/WP-$2"
  printf -- '---\n%s\n---\n\n# WP-%s\n' "$3" "$2" > "$1/inbox/WP-$2/WP-$2.md"
  [ "${4:-yes}" = yes ] && : > "$1/inbox/WP-$2/INBOX.md"
  return 0
}

FULL='artifact_kind: code
artifact_home: "repo/x"
inbox: INBOX.md
budget_spent: 0h'

REPO="$TMP/strategy"
mkdir -p "$REPO/docs"
cp "$ROOT/seed/strategy/docs/INBOX-CONVENTION.md" "$REPO/docs/"
card "$REPO" 1 "wp: 1
title: \"good\"
status: in_progress
created: 2026-12-10
phases:
  Ф1: pending
  Ф2: moved-to-wp-7
$FULL"
card "$REPO" 2 "wp: 2
title: \"bad status\"
status: waiting
created: 2026-12-10
phases:
  - id: Ф1
    status: diagnosed
$FULL"
card "$REPO" 3 "wp: 3
status: pending
created: 2026-12-10
artifact_kind: poem" no
printf -- '---\nwp: 4\n---\n' > "$REPO/inbox/WP-4-flat.md"

echo "--all: violations are named, exit code stays 0"
"$PY" "$CHECK" --repo "$REPO" --all --template-details > "$TMP/all.out" 2>&1
check_rc=$?
[ "$check_rc" -eq 0 ] && echo "  ok: код возврата 0" || { echo "  FAIL: код возврата $check_rc"; FAILURES=$((FAILURES + 1)); }
expect "статус вне перечня" "inbox/WP-2/WP-2.md: статус \`waiting\` не из перечня" "$TMP/all.out"
expect "нет обязательного поля" "inbox/WP-3/WP-3.md: нет поля \`title\`" "$TMP/all.out"
expect "плоский файл" "inbox/WP-4-flat.md: плоский файл вне папки" "$TMP/all.out"
expect "слово фазы вне перечня" "inbox/WP-2/WP-2.md: слова статуса фаз не из перечня (docs/INBOX-CONVENTION.md): Ф1=diagnosed" "$TMP/all.out"
absent "moved-to- принят как закрытое слово" "Ф2=moved-to-wp-7" "$TMP/all.out"
expect "значение вне перечня шаблона" "\`artifact_kind: poem\` не из перечня" "$TMP/all.out"
expect "нет почтового ящика" "inbox/WP-3/WP-3.md: шаблон карточки: \`artifact_kind: poem\` не из перечня; нет \`artifact_home\`; нет \`inbox\`; нет \`budget_spent\`; нет почтового ящика INBOX.md" "$TMP/all.out"
absent "полная карточка без пробелов шаблона" "inbox/WP-1/WP-1.md" "$TMP/all.out"
expect "итог" "1/3 карточек прошли (33.3%); плоских файлов: 1; правила — docs/INBOX-CONVENTION.md" "$TMP/all.out"

echo "--all without docs/INBOX-CONVENTION.md: the template copy is used"
rm "$REPO/docs/INBOX-CONVENTION.md"
"$PY" "$CHECK" --repo "$REPO" --all > "$TMP/fallback.out" 2>&1
expect "правила из копии шаблона" "(копия шаблона)" "$TMP/fallback.out"
expect "перечень статусов из копии шаблона работает" "статус \`waiting\` не из перечня" "$TMP/fallback.out"

echo "--staged: only staged cards, the repository's own convention from the index wins"
git -C "$REPO" init -q
git -C "$REPO" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
mkdir -p "$REPO/docs"
sed 's/active: \[in_progress, active\]/active: [in_progress, active, waiting]/' \
  "$ROOT/seed/strategy/docs/INBOX-CONVENTION.md" > "$REPO/docs/INBOX-CONVENTION.md"
git -C "$REPO" add docs/INBOX-CONVENTION.md inbox/WP-2/WP-2.md
"$PY" "$CHECK" --repo "$REPO" --staged > "$TMP/staged.out" 2>&1
absent "свой перечень репозитория принят" "статус \`waiting\`" "$TMP/staged.out"
absent "незастейдженная карточка не проверяется" "WP-3" "$TMP/staged.out"
expect "ящик найден в индексе как отсутствующий" "1 из 1 карточек неполны (нет почтового ящика INBOX.md — 1)" "$TMP/staged.out"

echo "--mode off and IWE_CARD_SCHEMA_CHECK=off print nothing"
"$PY" "$CHECK" --repo "$REPO" --all --mode off > "$TMP/off.out" 2>&1
IWE_CARD_SCHEMA_CHECK=off "$PY" "$CHECK" --repo "$REPO" --all >> "$TMP/off.out" 2>&1
[ -s "$TMP/off.out" ] && { echo "  FAIL: режим off что-то напечатал"; FAILURES=$((FAILURES + 1)); } || echo "  ok: режим off молчит"

echo "a card written by create-wp.sh passes the required check"
WS="$TMP/ws"
GOV="$WS/DS-new-strategy"
mkdir -p "$GOV/inbox" "$GOV/current" "$GOV/docs" "$GOV/.claude/state"
printf '| # | P | Название | Ст | Репо | Ставка | Бюджет | Комментарий |\n|---|---|---|---|---|---|---|---|\n' > "$GOV/docs/WP-REGISTRY.md"
if IWE_ROOT="$WS" IWE_GOVERNANCE_REPO="DS-new-strategy" IWE_SCRIPTS="$ROOT/scripts" \
     bash "$ROOT/scripts/create-wp.sh" --title "Проверка схемы" --budget 1h --priority P3 \
     --verification-class closed-loop --no-consent-check --no-artifactor-check > "$TMP/create.out" 2>&1; then
  "$PY" "$CHECK" --repo "$GOV" --all > "$TMP/created.out" 2>&1
  expect "новая карточка проходит обязательную проверку" "1/1 карточек прошли" "$TMP/created.out"
  expect "у новой карточки есть ящик, пусты только смысловые поля" "1 из 1 карточек неполны (нет \`artifact_kind\` — 1, нет \`artifact_home\` — 1)" "$TMP/created.out"
else
  echo "  FAIL: create-wp.sh не создал карточку:"; sed 's/^/      /' "$TMP/create.out" | tail -5
  FAILURES=$((FAILURES + 1))
fi

echo "an updated installation receives the template copy of the convention"
# 0.43.2-rc.1 red team finding 3: the fallback copy existed only in fresh installations.
if "$PY" -c 'import json, sys
paths = {e["path"] for e in json.load(open(sys.argv[1], encoding="utf-8"))["files"]}
sys.exit(0 if "seed/strategy/docs/INBOX-CONVENTION.md" in paths else 1)' "$ROOT/update-manifest.json"; then
  echo "  ok: копия перечней входит в сводку обновления"
else
  echo "  FAIL: seed/strategy/docs/INBOX-CONVENTION.md нет в update-manifest.json — обновление её не доставит"
  FAILURES=$((FAILURES + 1))
fi

if [ "$FAILURES" -eq 0 ]; then
  echo "PASS: test_check_wp_card_schema.sh"
  exit 0
fi
echo "FAIL: test_check_wp_card_schema.sh ($FAILURES)"
exit 1
