#!/usr/bin/env bash
# test_issue_wp560_close_archive.sh — closing and archiving a WP leave one consistent result.
# A user closed an imported card (`registered` instead of `created`) and got: no closed_date although
# the script reported it, two contexts of one WP after archiving, a registry link to the emptied inbox
# folder. The registry header of the English edition was not recognized by the registry readers.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PYTHON3=$("$ROOT/scripts/lib/find-python3.sh" --stdlib-only) || exit 1
TMP="$(mktemp -d "${TMPDIR:-/tmp}/close-archive.XXXXXX")"
trap 'rm -rf -- "$TMP"' EXIT
mkdir -p "$TMP/home"
export HOME="$TMP/home"
unset IWE_ROOT IWE_WORKSPACE IWE_GOVERNANCE_REPO IWE_GOVERNANCE_REPO_PATH IWE_TEMPLATE IWE_SCRIPTS STRATEGY_DIR

GOV=DS-strategy
TODAY=$(date +%Y-%m-%d)
PASSES=0
FAILS=0
ok()  { echo "  ✅ PASS: $*"; PASSES=$((PASSES + 1)); }
bad() { echo "  ❌ FAIL: $*" >&2; FAILS=$((FAILS + 1)); }
expect_eq()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: expected [$2], got [$3]"; fi; }
expect_has() { case "$3" in *"$2"*) ok "$1" ;; *) bad "$1: [$2] not found in: $3" ;; esac; }

new_ws() {  # reads the card of WP-005 from stdin
  local d
  d=$(mktemp -d "$TMP/ws.XXXXXX")
  mkdir -p "$d/$GOV/docs" "$d/$GOV/current" "$d/$GOV/inbox/WP-005" "$d/$GOV/archive/wp-contexts"
  cat > "$d/$GOV/docs/WP-REGISTRY.md" <<'REG'
| # | Priority | Title | Status | Repositories | Budget | Progress |
|---|----------|-------|--------|--------------|--------|----------|
| 50 | P2 | **Neighbour** | 🔄 | [card](../inbox/WP-50/WP-50.md) after inbox/WP-005 | 1h | — |
| 5 | P1 | **Client guide** | 🔄 | [card](../inbox/WP-005/WP-005.md) | 3h | half |
REG
  echo 'See inbox/WP-005/WP-005.md' > "$d/$GOV/current/WeekPlan W53.md"
  cat > "$d/$GOV/inbox/WP-005/WP-005.md"
  echo 'notes' > "$d/$GOV/inbox/WP-005/notes.md"
  git -C "$d/$GOV" init -q
  git -C "$d/$GOV" add docs current inbox
  git -C "$d/$GOV" -c user.name=t -c user.email=t@example.com commit -qm start
  printf '%s\n' "$d"
}
close_wp()   { OUT=$(IWE_ROOT="$1" IWE_GOVERNANCE_REPO="$GOV" bash "$ROOT/scripts/close-wp.sh" --wp WP-005 --summary "Accepted" --reason "Criteria met" 2>&1); RC=$?; }
archive_wp() { OUT=$(IWE_GOVERNANCE_REPO="$GOV" bash "$ROOT/scripts/archive-done-wp.sh" WP-005 "$1" 2>&1); RC=$?; }

echo "--- an imported card without 'created': close, repeat, archive ---"
WS=$(new_ws <<'CARD'
---
wp: 5
status: in_progress
registered: 2026-12-27
---

# WP-5

status: a line of the text

## Closure phases

plan of the closing phases

## Remaining

- [x] all
CARD
)
CARD="$WS/$GOV/inbox/WP-005/WP-005.md"
close_wp "$WS"
expect_eq "close: exit 0" 0 "$RC"
close_wp "$WS"
expect_eq "repeated close: exit 0" 0 "$RC"
expect_eq "the card has the date and one closing section" "---
wp: 5
status: done
registered: 2026-12-27
closed_date: $TODAY
---

# WP-5

status: a line of the text

## Closure phases

plan of the closing phases

## Remaining

- [x] all

## Closure

**Дата:** $TODAY
**Итог:** Accepted
**Причина закрытия:** Criteria met" "$(cat "$CARD")"
archive_wp "$WS"
expect_eq "archive: exit 0" 0 "$RC"
expect_eq "one context of the WP in the archive" "WP-005" "$(ls "$WS/$GOV/archive/wp-contexts")"
expect_eq "nothing is left in inbox" "" "$(ls "$WS/$GOV/inbox")"
expect_eq "the folder moved whole" "WP-005.md
notes.md" "$(ls "$WS/$GOV/archive/wp-contexts/WP-005")"
expect_eq "the link of the row leads to the archive" \
  "| ~~5~~ | ~~P1~~ | ~~Client guide~~ | ✅ | ~~[card](../archive/wp-contexts/WP-005/WP-005.md)~~ | ~~3h~~ | ~~half~~ |" \
  "$(sed -n 4p "$WS/$GOV/docs/WP-REGISTRY.md")"
expect_eq "the neighbour row is untouched" "| 50 | P2 | **Neighbour** | 🔄 | [card](../inbox/WP-50/WP-50.md) after inbox/WP-005 | 1h | — |" \
  "$(sed -n 3p "$WS/$GOV/docs/WP-REGISTRY.md")"
expect_has "other documents with the old path are listed" "current/WeekPlan W53.md" "$OUT"
expect_eq "other documents are not changed" "See inbox/WP-005/WP-005.md" "$(cat "$WS/$GOV/current/WeekPlan W53.md")"

echo "--- the registry readers accept the same header ---"
OUT=$("$PYTHON3" "$ROOT/scripts/check-wp-format.py" --registry "$WS/$GOV/docs/WP-REGISTRY.md" 2>&1)
case "$OUT" in *fallback*) bad "check-wp-format falls back to fixed positions: $OUT" ;; *) ok "check-wp-format reads the header" ;; esac
OUT=$("$PYTHON3" - "$ROOT/scripts/build-active-wp.py" "$WS/$GOV/docs/WP-REGISTRY.md" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("active", sys.argv[1])
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
rows, problems = module.parse_registry(open(sys.argv[2], encoding="utf-8").read())
print(problems, [(r["wp"], r["status"], r["name"], r["project"], r["budget"]) for r in rows])
PY
)
expect_eq "build-active-wp reads the header" \
  "[] [(50, '🔄', '**Neighbour**', 'P2', '1h'), (5, '✅', '~~Client guide~~', 'P1', '~~3h~~')]" "$OUT"

echo "--- a card closed by the previous version: a separate file in the archive, a Windows console ---"
WS=$(new_ws <<'CARD'
---
wp: 5
created: 2026-12-01
status: in_progress
---

# РП-5

## Закрытие фаз

порядок

## Закрытие

**Дата:** 2026-12-20
**Итог:** прежний

## Осталось

ничего
CARD
)
printf '# WP-5\n\n## Закрытие\n\n**Итог:** прежний\n' > "$WS/$GOV/archive/wp-contexts/WP-005-client-guide.md"
echo 'inbox/WP-5/WP-5.md' > "$WS/$GOV/current/План.md"
export PYTHONIOENCODING=cp1251
close_wp "$WS"
NEXT=$(printf '%s\n' "$OUT" | sed -n 's/^ *\(IWE_GOVERNANCE_REPO=.*\)$/\1/p')
expect_eq "the result goes to the existing closing section" "## Закрытие фаз

порядок

## Закрытие

**Дата:** 2026-12-20
**Итог:** прежний

**Дата:** $TODAY
**Итог:** Accepted
**Причина закрытия:** Criteria met

## Осталось

ничего" "$(sed -n '/^## Закрытие фаз/,$p' "$WS/$GOV/inbox/WP-005/WP-005.md")"
OUT=$(bash -c "$NEXT" 2>&1); RC=$?
unset PYTHONIOENCODING
expect_eq "the printed command archives in the same workspace: exit 0" 0 "$RC"
expect_eq "the printed command moved the card" "WP-005.md
notes.md" "$(ls "$WS/$GOV/archive/wp-contexts/WP-005")"
expect_has "the link is reported as replaced" "Ссылка в WP-REGISTRY.md ведёт в архив" "$OUT"
case "$OUT" in *"не удалось"*|*Error*) bad "a false failure on the Windows console: $OUT" ;; *) ok "no false failure on the Windows console" ;; esac
expect_has "the second context is reported" "archive/wp-contexts/WP-005-client-guide.md" "$OUT"
expect_has "the other spelling of the number, an untracked file, a Cyrillic name" "current/План.md" "$OUT"

echo "--- a card without frontmatter still gets the status and the date ---"
WS=$(new_ws <<'CARD'
# WP-5

Text
CARD
)
close_wp "$WS"
expect_eq "no frontmatter: exit 0" 0 "$RC"
expect_eq "no frontmatter: added" "---
wp: 5
status: done
closed_date: $TODAY
---

# WP-5" "$(head -7 "$WS/$GOV/inbox/WP-005/WP-005.md")"

echo "--- 'created' keeps its place, an older date is replaced ---"
WS=$(new_ws <<'CARD'
---
wp: 5
created: 2026-12-01
status: in_progress
priority: P1
---
CARD
)
close_wp "$WS"
expect_eq "closed_date follows created" "created: 2026-12-01 closed_date: $TODAY status: done priority: P1" \
  "$(sed -n 3,6p "$WS/$GOV/inbox/WP-005/WP-005.md" | xargs)"

echo
echo "passed: $PASSES, failed: $FAILS"
[ "$FAILS" -eq 0 ]
