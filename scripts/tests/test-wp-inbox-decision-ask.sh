#!/usr/bin/env bash
# test-wp-inbox-decision-ask.sh -- requests (header « · просьба · ») in scripts/wp-inbox-decision.py
# (WP-503 F117, peer session 2026-12-08-11): `wp-inbox.sh mark` / `resolve` of a request ask
# `check-ask` (here with the real helper) to verify the outcome and the address in the card;
# `record` only builds the decision line; the archive stays refused until a final outcome.
# wp-inbox.sh is taken from $IWE_SCRIPTS (the version with --ask / resolve / check-ask), else scripts/ of this checkout.
# Run: bash scripts/tests/test-wp-inbox-decision-ask.sh -> exit 0 = all checks passed.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HELPER="$ROOT/seed/strategy/scripts/wp-inbox-decision.py"   # in the template the helper is a seed copy (installed into the strategy repo)
SCRIPTS="${IWE_SCRIPTS:-$ROOT/scripts}"
# the helper needs only the standard library: resolve the interpreter through the shared resolver (WP-529 F6)
PY=$(bash "$ROOT/scripts/lib/find-python3.sh" --stdlib-only) || { echo "нет python3 для помощника"; exit 1; }
INBOX_SH="$SCRIPTS/wp-inbox.sh"
grep -q -- 'check_ask' "$INBOX_SH" || { echo "SKIP: $INBOX_SH без check-ask (старая версия wp-inbox.sh)"; exit 0; }

REPO=$(mktemp -d "${TMPDIR:-/tmp}/wp-inbox-ask-test.XXXXXX")
trap 'rm -rf "$REPO"' EXIT
export IWE_SCRIPTS="$SCRIPTS"
mkdir -p "$REPO/scripts" "$REPO/inbox/WP-20" "$REPO/inbox/WP-21"
cp "$HELPER" "$REPO/scripts/wp-inbox-decision.py"   # `mark` looks for the helper next to the mailbox repo
git -C "$REPO" init -q
G() { git -C "$REPO" -c user.email=t@example.invalid -c user.name=t "$@"; }
BOX="$REPO/inbox/WP-20/INBOX.md"
CARD="$REPO/inbox/WP-20/WP-20.md"
cat > "$CARD" <<'EOF'
---
wp: 20
phases:
  Ф5: completed
  Ф7: in_progress
  Ф9: blocked   # waits for the pilot
---

# WP-20

## Осталось

- Ничего лишнего.

## Фазы

### Ф5 — закрытая

Работа сделана.

### Ф7 — открытая

Описание фазы.

### Ф9. Заблокированная

Описание блокированной фазы.
EOF
printf -- '---\nwp: 21\n---\n' > "$REPO/inbox/WP-21/WP-21.md"
fail=0
check() { if [[ "$2" == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1: ожидалось '$2', получено '$3'"; fail=1; fi; }
add() { bash "$INBOX_SH" add --repo "$REPO" "$@" >/dev/null; }
rec() { "$PY" "$HELPER" record --repo "$REPO" --wp 20 --rev HEAD --session s1 --consent "пилот 08.12" "$@" >/dev/null 2>&1; }
snap() { G add -A && G commit -qm snap; }
# Insert a line after the first line equal to $2 in the card (portable: no sed -i, no \n in sed).
after() { python3 -I - "$CARD" "$1" "$2" <<'PY'
import sys
path, anchor, line = sys.argv[1:4]
text = open(path, encoding="utf-8").read().split("\n")
text.insert(text.index(anchor) + 1, line)
open(path, "w", encoding="utf-8").write("\n".join(text))
PY
}
headers() { grep -c '^## И-' "$BOX"; }

add --to WP-20 --from "РП-530" --pointer p --summary "s1" --ask "поставить флаг"
add --to WP-20 --from "РП-530" --pointer p --summary "s2" --ask "вторая просьба"
add --to WP-20 --from "РП-530" --pointer p --summary "s3" --ask "третья просьба"
add --to WP-20 --from "РП-530" --pointer p --summary "справка"
add --to WP-20 --from "РП-530" --pointer p --summary "s5" --ask "пятая просьба"
snap
BEFORE=$(cksum < "$BOX")

rc=0; rec --id 1 --place "Осталось" --outcome accepted || rc=$?
check "accepted без строки задачи в карточке: отказ" "1" "$rc"
rc=0; rec --id 1 --place "где-то в карточке" --outcome accepted || rc=$?
check "accepted со свободным текстом в place: отказ" "1" "$rc"
rc=0; rec --id 1 --place "Осталось" || rc=$?
check "просьба без --outcome: отказ" "1" "$rc"
rc=0; bash "$INBOX_SH" mark --repo "$REPO" --wp 20 --id 1 --by "я" >/dev/null 2>&1 || rc=$?
check "простой mark просьбы с любым --by: отказ" "1" "$rc"
rc=0; WP_INBOX_VIA_RECORD=1 bash "$INBOX_SH" mark --repo "$REPO" --wp 20 --id 1 --by "я" >/dev/null 2>&1 || rc=$?
check "переменная окружения обход не открывает: отказ" "1" "$rc"
rc=0; bash "$INBOX_SH" mark --repo "$REPO" --wp 20 --id 1 --by "session=x; consent=y; place=Осталось; outcome=done" >/dev/null 2>&1 || rc=$?
check "mark напрямую с outcome=done без коммита: отказ" "1" "$rc"
check "отказы ничего не записали" "$BEFORE" "$(cksum < "$BOX")"

after "- Ничего лишнего." "- И-1: поставить флаг; исполнитель: РП-503"
rc=0; rec --id 1 --place "Осталось" --outcome accepted || rc=$?
check "строка задачи без «срок:|условие:»: отказ" "1" "$rc"
python3 -I - "$CARD" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
open(p, "w", encoding="utf-8").write(s.replace("- И-1: поставить флаг; исполнитель: РП-503\n", "- И-1: поставить флаг; Исполнитель: РП-503; срок: 09.12\n"))
PY
rc=0; rec --id 1 --place "Осталось" --outcome accepted || rc=$?
check "строка задачи полная (поле с заглавной буквы допустимо): принято" "0" "$rc"
check "статус «учтено», исход accepted записан, заголовок на месте" "1" "$(grep -c -E '^## И-1 · .* · просьба · учтено$' "$BOX")"
check "в «Учтено:» есть outcome=accepted" "1" "$(grep -c -E '^Учтено: .*outcome=accepted$' "$BOX")"
rc=0; bash "$INBOX_SH" check-text --wp 20 < "$BOX" >/dev/null 2>&1 || rc=$?
check "принятая просьба держит архив: код 1" "1" "$rc"

# Phase place: closed phase is refused; open and blocked (with a comment in the header line) are accepted.
after "Работа сделана." "- И-2: вторая просьба; исполнитель: РП-503; условие: тесты зелёные"
rc=0; rec --id 2 --place "Ф5" --outcome accepted || rc=$?
check "закрытая фаза в place: отказ" "1" "$rc"
rc=0; rec --id 2 --place "Ф7" --outcome accepted || rc=$?
check "открытая фаза без строки в своём разделе: отказ" "1" "$rc"
after "Описание фазы." "- И-2: вторая просьба; исполнитель: РП-503; условие: тесты зелёные"
rc=0; rec --id 2 --place "Ф7" --outcome accepted || rc=$?
check "открытая фаза со строкой задачи: принято" "0" "$rc"
after "Описание блокированной фазы." "- И-5: пятая просьба; исполнитель: РП-503; срок: 10.12"
rc=0; rec --id 5 --place "Ф9" --outcome accepted || rc=$?
check "фаза «Ф9. Название» со статусом и комментарием в шапке: принято" "0" "$rc"
rc=0; rec --id 3 --place "Ф7" --outcome accepted || rc=$?
check "в открытой фазе нет строки именно этого письма: отказ" "1" "$rc"

# Final outcomes at once: the proof is checked.
rc=0; rec --id 3 --place "коммит" --outcome done || rc=$?
check "done без --commit: отказ" "1" "$rc"
rc=0; rec --id 3 --place "коммит" --outcome done --commit deadbeef1 || rc=$?
check "done с несуществующим коммитом: отказ" "1" "$rc"
rc=0; rec --id 3 --place "РП-21" --outcome forwarded --forward "И-5 РП-21" || rc=$?
check "forwarded на несуществующее письмо: отказ" "1" "$rc"
rc=0; rec --id 3 --place "РП-20" --outcome forwarded --forward "И-3 РП-20" || rc=$?
check "forwarded самому себе: отказ" "1" "$rc"
add --to WP-21 --from "РП-20" --pointer p --summary "справка, не просьба"
rc=0; rec --id 3 --place "РП-21" --outcome forwarded --forward "И-1 РП-21" || rc=$?
check "forwarded на справку (не новую просьбу): отказ" "1" "$rc"
add --to WP-21 --from "РП-20" --pointer p --summary "переслано" --ask "принять задачу"
rc=0; rec --id 3 --place "РП-21" --outcome forwarded --forward "И-2 РП-21" || rc=$?
check "forwarded на новую просьбу другого РП: принято" "0" "$rc"
rc=0; bash "$INBOX_SH" check-text --wp 20 < "$BOX" >/dev/null 2>&1 || rc=$?
check "принятые, но не выполненные просьбы (И-1, И-2, И-5): архив закрыт" "1" "$rc"

# resolve: a later session closes И-1 with a real commit; the header and the neighbours stay.
snap
HEAD_SHA=$(G rev-parse --short HEAD)
N=$(headers)
rc=0; "$PY" "$HELPER" resolve --repo "$REPO" --wp 20 --id 1 --rev HEAD --session s2 --outcome done --commit deadbeef1 >/dev/null 2>&1 || rc=$?
check "resolve с несуществующим коммитом: отказ" "1" "$rc"
"$PY" "$HELPER" resolve --repo "$REPO" --wp 20 --id 1 --rev HEAD --session s2 --outcome done --commit "$HEAD_SHA" >/dev/null
check "resolve: итог дописан в строку «Учтено:»" "1" "$(grep -c -E "^Учтено: .*outcome=accepted; result=done; closer=s2; commit=$HEAD_SHA$" "$BOX")"
check "resolve: все заголовки на месте" "$N" "$(headers)"
check "resolve: заголовок И-1 остался" "1" "$(grep -c -E '^## И-1 · .* · просьба · учтено$' "$BOX")"
check "resolve: у каждого письма своя строка «Указатель:» (ничего не склеилось)" "$N" "$(grep -c '^Указатель: ' "$BOX")"
rc=0; "$PY" "$HELPER" resolve --repo "$REPO" --wp 20 --id 1 --rev HEAD --session s3 --outcome dropped --quote "пилот" >/dev/null 2>&1 || rc=$?
check "повторный resolve того же письма: отказ" "1" "$rc"
rc=0; "$PY" "$HELPER" resolve --repo "$REPO" --wp 20 --id 4 --rev HEAD --session s2 --outcome done --commit "$HEAD_SHA" >/dev/null 2>&1 || rc=$?
check "resolve справки (не просьбы): отказ" "1" "$rc"
snap
rc=0; "$PY" "$HELPER" resolve --repo "$REPO" --wp 20 --id 2 --rev HEAD --session s2 --outcome dropped >/dev/null 2>&1 || rc=$?
check "dropped без цитаты пилота: отказ" "1" "$rc"
"$PY" "$HELPER" resolve --repo "$REPO" --wp 20 --id 2 --rev HEAD --session s2 --outcome dropped --quote "пилот 09.12: снять" >/dev/null
rc=0; bash "$INBOX_SH" check-text --wp 20 < "$BOX" >/dev/null 2>&1 || rc=$?
check "остаётся принятая И-5 и «новое» справки: архив закрыт" "1" "$rc"
rc=0; rec --id 4 --place "Осталось" --outcome accepted || rc=$?
check "справка (без « · просьба · ») с --outcome: отказ, код 2" "2" "$rc"
rc=0; rec --id 4 --place "Осталось" || rc=$?
check "справка учитывается как раньше" "0" "$rc"
rc=0; bash "$INBOX_SH" check-text --wp 20 < "$BOX" >/dev/null 2>&1 || rc=$?
check "И-5 без итога держит архив: код 1" "1" "$rc"
snap
"$PY" "$HELPER" resolve --repo "$REPO" --wp 20 --id 5 --rev HEAD --session s2 --outcome done --commit "$HEAD_SHA" >/dev/null
rc=0; bash "$INBOX_SH" check-text --wp 20 < "$BOX" >/dev/null 2>&1 || rc=$?
check "у всех просьб итог, «новых» нет: архив разрешён, код 0" "0" "$rc"
check "в конце все письма на месте" "$N" "$(headers)"

# A request marked by hand-edited «Учтено:» without outcome=accepted cannot be resolved.
add --to WP-20 --from "РП-530" --pointer p --summary "s6" --ask "шестая просьба"
L6=$(grep -n '^## И-6 · ' "$BOX" | cut -d: -f1)
python3 -I - "$BOX" "$L6" <<'PY'
import sys
p, n = sys.argv[1], int(sys.argv[2])
lines = open(p, encoding="utf-8").read().split("\n")
lines[n - 1] = lines[n - 1].replace(" · новое", " · учтено")
lines.insert(n, "Учтено: я")
open(p, "w", encoding="utf-8").write("\n".join(lines))
PY
snap
rc=0; "$PY" "$HELPER" resolve --repo "$REPO" --wp 20 --id 6 --rev HEAD --session s2 --outcome done --commit "$HEAD_SHA" >/dev/null 2>&1 || rc=$?
check "просьба «учтено» без outcome=accepted: resolve отказ" "1" "$rc"

# Real card shapes: list-style phases header, an example inside a code block, a heading «Осталось по Ф1».
mkdir -p "$REPO/inbox/WP-22"
cat > "$REPO/inbox/WP-22/WP-22.md" <<'EOC'
---
wp: 22
phases:
  - id: Ф1
    status: done
  - id: Ф2
    status: in_progress
---

# WP-22

## Осталось

```
- И-1: пример в блоке кода; исполнитель: никто; срок: никогда
```

### Ф2 — работа

- И-2: сделать; исполнитель: РП-22; срок: 10.12

## Осталось по Ф1 (история)

- И-3: старое; исполнитель: РП-22; срок: 01.12
EOC
for n in 1 2 3 4; do bash "$INBOX_SH" add --repo "$REPO" --to WP-22 --from "РП-1" --pointer p --summary "s$n" --ask "задача $n" >/dev/null; done
snap
rec22() { "$PY" "$HELPER" record --repo "$REPO" --wp 22 --rev HEAD --session s1 --consent "пилот" "$@" >/dev/null 2>&1; }
rc=0; rec22 --id 1 --place "Осталось" --outcome accepted || rc=$?
check "строка задачи только внутри блока кода: отказ" "1" "$rc"
rc=0; rec22 --id 3 --place "Осталось" --outcome accepted || rc=$?
check "строка в разделе «Осталось по Ф1 (история)» не считается: отказ" "1" "$rc"
rc=0; rec22 --id 2 --place "Ф1" --outcome accepted || rc=$?
check "списочная шапка: фаза Ф1 закрыта: отказ" "1" "$rc"
rc=0; rec22 --id 2 --place "Ф2" --outcome accepted || rc=$?
check "списочная шапка: открытая фаза Ф2 со строкой: принято" "0" "$rc"
rc=0; bash "$INBOX_SH" mark --repo "$REPO" --wp 22 --id 4 --by "session=s; consent=да; place=Осталось; outcome=accepted; result=done" >/dev/null 2>&1 || rc=$?
check "mark с result= (итог мимо resolve): отказ" "1" "$rc"
bash "$INBOX_SH" mark --repo "$REPO" --wp 22 --id 4 --by "outcome=dropped; session=s; consent=пилот 10.12: снять; place=нет" >/dev/null
check "итог первым полем распознан: «Учтено: outcome=dropped…»" "1" "$(grep -c -E '^Учтено: outcome=dropped; ' "$REPO/inbox/WP-22/INBOX.md")"
rc=0; bash "$INBOX_SH" check-text --wp 22 < "$REPO/inbox/WP-22/INBOX.md" >/dev/null 2>&1 || rc=$?
check "WP-22: И-4 с итогом не держит, И-1 и И-3 «новое» держат: код 1" "1" "$rc"

# WP-484 И-105: a zero-padded folder (WP-030) is found by --wp 30, on disk and in a commit.
mkdir -p "$REPO/inbox/WP-030"
printf -- '---\nwp: 30\nphases:\n  Ф1: in_progress\n---\n\n# WP-30\n\n### Ф1 — работа\n\n- И-1: сделать; исполнитель: РП-30; срок: 20.12\n' > "$REPO/inbox/WP-030/WP-030.md"
bash "$INBOX_SH" add --repo "$REPO" --to WP-30 --from "РП-1" --pointer p --summary s --ask "задача" >/dev/null
snap
rc=0; "$PY" "$HELPER" hash --repo "$REPO" --wp 30 --id 1 --rev HEAD >/dev/null 2>&1 || rc=$?
check "папка WP-030: письмо читается из снимка" "0" "$rc"
rc=0; "$PY" "$HELPER" record --repo "$REPO" --wp 30 --rev HEAD --session s1 --consent "пилот" --id 1 --place "Ф1" --outcome accepted >/dev/null 2>&1 || rc=$?
check "папка WP-030: решение по письму записывается" "0" "$rc"
mkdir -p "$REPO/inbox/WP-30"
rc=0; "$PY" "$HELPER" hash --repo "$REPO" --wp 030 --id 1 >/dev/null 2>&1 || rc=$?
check "пустая папка WP-30 рядом не перехватывает ящик" "0" "$rc"

rm -r "$REPO/inbox/WP-30"
bash "$INBOX_SH" add --repo "$REPO" --to WP-30 --from "РП-1" --pointer p --summary s2 --ask "задача 2" >/dev/null
snap
for pair in "30 030" "030 30"; do
  read -r own other <<<"$pair"
  rc=0; ERR=$("$PY" "$HELPER" resolve --repo "$REPO" --wp "$own" --id 1 --rev HEAD --session s2 --outcome forwarded --forward "И-2 РП-$other" 2>&1) || rc=$?
  check "пересылка из РП-$own в РП-$other: тот же ящик, отказ" "1 1" "$rc $(grep -c 'в ящик другого РП' <<<"$ERR")"
done
mkdir -p "$REPO/inbox/WP-31"
ERR=$("$PY" "$HELPER" hash --repo "$REPO" --wp 31 --id 1 2>&1) || true
check "голая папка WP-31 без WP-031: путь в отказе указывает на неё" "1" "$(grep -c 'inbox/WP-31/INBOX.md' <<<"$ERR")"

exit "$fail"
