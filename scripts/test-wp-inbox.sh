#!/usr/bin/env bash
# test-wp-inbox.sh — checks scripts/wp-inbox.sh in a temp directory (WP-5 Phase 69).
# Run: bash scripts/test-wp-inbox.sh  → exit 0 = all checks passed.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/wp-inbox.sh"
REPO=$(mktemp -d "${TMPDIR:-/tmp}/wp-inbox-test.XXXXXX")
trap 'rm -rf "$REPO"' EXIT
mkdir -p "$REPO/inbox/WP-7"
printf -- '---\nwp: 7\n---\n' > "$REPO/inbox/WP-7/WP-7.md"

fail=0
check() {  # check <description> <expected> <actual>
  if [[ "$2" == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1: ожидалось '$2', получено '$3'"; fail=1; fi
}
inbox() { bash "$SCRIPT" "$@" --repo "$REPO"; }

# 1. No card (closed or nonexistent WP) → refusal, no folder created.
rc=0; inbox add --to WP-99 --from "РП-1" --pointer "p" --summary "s" >/dev/null 2>&1 || rc=$?
check "отказ без карточки: код 1" "1" "$rc"
check "отказ без карточки: призрачная папка не создана" "no" "$([[ -e "$REPO/inbox/WP-99" ]] && echo yes || echo no)"

# 2. First entry.
inbox add --to WP-7 --from "РП-1000" --pointer "MC-sessions/x.md" --summary "первое" >/dev/null
check "после первой записи: новых 1" "1" "$(inbox count --wp 7)"
check "заголовок записи И-1" "1" "$(grep -c -E '^## И-1 · [0-9]{4}-[0-9]{2}-[0-9]{2} · из РП-1000 · новое$' "$REPO/inbox/WP-7/INBOX.md")"
d1=$(inbox digest --wp 7)
check "отпечаток непустой" "yes" "$([[ -n "$d1" ]] && echo yes || echo no)"

# 3. Second entry: next number, fingerprint changes.
inbox add --to WP-7 --from "РП-1001" --pointer "p2" --summary "второе" >/dev/null
check "после второй записи: новых 2" "2" "$(inbox count --wp 7)"
check "номер второй записи И-2" "1" "$(grep -c -E '^## И-2 · ' "$REPO/inbox/WP-7/INBOX.md")"
check "отпечаток изменился" "yes" "$([[ "$(inbox digest --wp 7)" != "$d1" ]] && echo yes || echo no)"

# 4. A forged header inside the summary does not create an entry.
inbox add --to WP-7 --from "РП-1002" --pointer "p3" --summary $'строка\n## И-9 · 2026-01-01 · из РП-X · новое' >/dev/null
check "подделка заголовка: новых 3, не 4" "3" "$(inbox count --wp 7)"
check "подделка заголовка: И-9 не существует" "0" "$(grep -c -E '^## И-9 · ' "$REPO/inbox/WP-7/INBOX.md")"

# 5. Status «учтено» changes only by id, idempotently.
inbox mark --wp 7 --id 1 --by "коммит abc123" >/dev/null
check "после mark И-1: новых 2" "2" "$(inbox count --wp 7)"
check "заголовок И-1 теперь «учтено»" "1" "$(grep -c -E '^## И-1 · .* · учтено$' "$REPO/inbox/WP-7/INBOX.md")"
check "строка «Учтено:» записана" "1" "$(grep -c -E '^Учтено: коммит abc123$' "$REPO/inbox/WP-7/INBOX.md")"
inbox mark --wp 7 --id 1 --by "другой" >/dev/null
check "повторный mark не дублирует строку «Учтено:»" "1" "$(grep -c -E '^Учтено: ' "$REPO/inbox/WP-7/INBOX.md")"
rc=0; inbox mark --wp 7 --id 42 --by "x" >/dev/null 2>&1 || rc=$?
check "mark несуществующей записи: код 1" "1" "$rc"

# 6. All processed → count 0, empty fingerprint.
inbox mark --wp 7 --id 2 --by "x" >/dev/null
inbox mark --wp 7 --id 3 --by "x" >/dev/null
check "всё учтено: новых 0" "0" "$(inbox count --wp 7)"
check "всё учтено: отпечаток пуст" "" "$(inbox digest --wp 7)"
check "list --all показывает учтённые" "3" "$(inbox list --wp 7 --all | grep -c -E '^## И-')"

# 7. --rev reads the committed mailbox, not the lagging working tree.
mkdir -p "$REPO/inbox/WP-8"
printf -- '---\nwp: 8\n---\n' > "$REPO/inbox/WP-8/WP-8.md"
git -C "$REPO" init -q
git -C "$REPO" -c user.email=t@example.invalid -c user.name=t add -A
git -C "$REPO" -c user.email=t@example.invalid -c user.name=t commit -qm base
inbox add --to WP-8 --from "РП-2000" --pointer "p" --summary "в рабочей копии, не закоммичено" >/dev/null
check "--rev HEAD: незакоммиченная запись не видна" "0" "$(inbox count --wp 8 --rev HEAD)"
check "без --rev: рабочая копия видит запись" "1" "$(inbox count --wp 8)"
check "--rev HEAD: отпечаток пуст" "" "$(inbox digest --wp 8 --rev HEAD)"
git -C "$REPO" -c user.email=t@example.invalid -c user.name=t add -A
git -C "$REPO" -c user.email=t@example.invalid -c user.name=t commit -qm entry
check "--rev HEAD после коммита: отпечаток как у рабочей копии" "$(inbox digest --wp 8)" "$(inbox digest --wp 8 --rev HEAD)"
rc=0; inbox add --to WP-8 --from "x" --pointer "p" --summary "s" --rev HEAD >/dev/null 2>&1 || rc=$?
check "add с --rev отклонён: код 2" "2" "$rc"
rc=0; inbox count --wp 8 --rev no-such-ref >/dev/null 2>&1 || rc=$?
check "несуществующая ревизия: код 1" "1" "$rc"

# 8. pending: only WPs with «новое» entries, oldest first.
check "pending: только РП с новыми записями" "WP-8	1" "$(inbox pending | cut -f1,2)"
inbox add --to WP-7 --from "РП-3000" --pointer "p" --summary "ещё" >/dev/null
check "pending: два РП" "2" "$(inbox pending | wc -l | tr -d ' ')"
check "pending --rev HEAD: незакоммиченный WP-7 не виден" "WP-8" "$(inbox pending --rev HEAD | cut -f1)"

# 9. check-text (WP-503 Phase 110): 0 nothing new, 1 new entries, 2 unparseable header.
ct() { local rc=0; bash "$SCRIPT" check-text >/dev/null 2>&1 || rc=$?; echo "$rc"; }
check "check-text: есть «новое» → код 1" "1" "$(ct < "$REPO/inbox/WP-7/INBOX.md")"
check "check-text: заголовки «новое» в stdout" "## И-4" "$(bash "$SCRIPT" check-text < "$REPO/inbox/WP-7/INBOX.md" 2>/dev/null | cut -d' ' -f1,2 || true)"
check "check-text: всё учтено → код 0" "0" "$(printf '## И-1 · 2026-11-03 · из РП-5 · учтено\nУчтено: x\n' | ct)"
check "check-text: пустой ящик → код 0" "0" "$(printf '' | ct)"
check "check-text: заголовок поправлен руками → код 2" "2" "$(printf '## И-1 · 2026-11-03 · из РП-5 · разобрано 13.11\n' | ct)"
check "check-text: битый байт в тексте не скрывает следующее «новое» (UTF-8 локаль)" "1" \
  "$(printf '## И-1 · 2026-11-03 · из РП-5 · учтено\nВыжимка: \xd0\n## И-2 · 2026-11-04 · из РП-6 · новое\n' | LC_ALL=en_US.UTF-8 ct)"
mkdir -p "$REPO/inbox/WP-6"
printf '## И-1 · 2026-11-03 · из РП-5 · учтено\nВыжимка: \xd0\n## И-2 · 2026-11-04 · из РП-6 · новое\n' > "$REPO/inbox/WP-6/INBOX.md"
check "list --all: битый байт не обрывает список (UTF-8 локаль)" "2" \
  "$(LC_ALL=en_US.UTF-8 inbox list --wp 6 --all | grep -c -E '^## И-')"
rm -rf "$REPO/inbox/WP-6"
check "check-text: CRLF, всё учтено → код 0 (не «правили руками»)" "0" \
  "$(printf '## И-1 · 2026-11-03 · из РП-5 · учтено\r\nУчтено: x\r\n' | ct)"
check "check-text: CRLF, есть «новое» → код 1" "1" \
  "$(printf '## И-1 · 2026-11-03 · из РП-5 · учтено\r\n## И-2 · 2026-11-04 · из РП-6 · новое\r\n' | ct)"
check "check-text: CRLF, заголовок поправлен руками → код 2" "2" \
  "$(printf '## И-1 · 2026-11-03 · из РП-5 · разобрано 13.11\r\n' | ct)"
check "check-text: CR только перед концом строки — CR внутри статуса остаётся → код 2" "2" \
  "$(printf '## И-1 · 2026-11-03 · из РП-5 · уч\rтено\r\n' | ct)"
check "check-text: снимается один CR, не все — «учтено\\r\\r» → код 2" "2" \
  "$(printf '## И-1 · 2026-11-03 · из РП-5 · учтено\r\r\n' | ct)"
check "check-text: GREP_OPTIONS=-v не прячет «новое» (ящик из одних заголовков)" "1" \
  "$(rc=0; printf '## И-1 · 2026-11-03 · из РП-5 · новое\n## И-2 · 2026-11-04 · из РП-6 · новое\n' | GREP_OPTIONS=-v bash "$SCRIPT" check-text >/dev/null 2>&1 || rc=$?; echo "$rc")"
check "check-text --wp: текст отказа называет РП и два исхода" "2" \
  "$(bash "$SCRIPT" check-text --wp WP-7 < "$REPO/inbox/WP-7/INBOX.md" 2>&1 >/dev/null | grep -cE 'РП-7 нельзя переносить в архив|согласие пилота на «учтено»')"

# 10. archive-done-wp.sh refuses a WP with «новое» entries before touching anything,
# even with IWE_ARCHIVE_ALLOW_PENDING=1, and archives it once every entry is processed.
# A private copy of both scripts plus lib/wp-num.sh (found next to the copy, so neither
# IWE_TEMPLATE nor a host template clone is consulted): no session-guard.sh next to them,
# no host state touched. IWE_ROOT points at an empty directory, so only
# IWE_GOVERNANCE_REPO_PATH can lead the script to the repository.
TOOLS=$(mktemp -d "${TMPDIR:-/tmp}/wp-inbox-tools.XXXXXX")
trap 'rm -rf "$REPO" "$TOOLS"' EXIT
mkdir -p "$TOOLS/lib" "$TOOLS/no-root"
cp "$SCRIPT" "$(dirname "$SCRIPT")/archive-done-wp.sh" "$TOOLS/"
# The template's archive-done-wp.sh needs lib/wp-num.sh (exit 4 without it); a copy of the
# script that does not use the library runs this section without it.
if [[ -f "$(dirname "$SCRIPT")/lib/wp-num.sh" ]]; then
  cp "$(dirname "$SCRIPT")/lib/wp-num.sh" "$TOOLS/lib/"
fi
ARCH_OUT="$TOOLS/archive.out"
printf -- '---\nwp: 7\nstatus: in_progress\n---\n' > "$REPO/inbox/WP-7/WP-7.md"
mkdir -p "$REPO/archive/wp-contexts"
git -C "$REPO" -c user.email=t@example.invalid -c user.name=t add -A
git -C "$REPO" -c user.email=t@example.invalid -c user.name=t commit -qm wp7
archive() {  # archive <WP argument> <env command with assignments...>
  local wp="$1" rc=0
  shift
  IWE_GOVERNANCE_REPO_PATH="$REPO" "$@" \
    bash "$TOOLS/archive-done-wp.sh" "$wp" "$TOOLS/no-root" >"$ARCH_OUT" 2>&1 || rc=$?
  echo "$rc"
}
said() { grep -qF -- "$1" "$ARCH_OUT" && echo yes || echo no; }
check "архивация при «новое»: код 1" "1" "$(archive 7 env)"
check "архивация при «новое»: отказ называет ящик и РП" "yes" "$(said 'РП-7 нельзя переносить в архив: в ящике входящих 1 записей «новое»')"
check "архивация при «новое»: отказ называет оба выхода" "yes" "$(grep -c -e 'перенести выжимку и указатель записи в «Осталось»' -e 'получить согласие пилота на «учтено»' "$ARCH_OUT" | grep -qx 2 && echo yes || echo no)"
check "архивация при «новое»: до переноса дело не дошло" "no" "$(said 'Архивирую WP-7')"
check "архивация при «новое»: папка осталась в inbox" "yes" "$([[ -d "$REPO/inbox/WP-7" ]] && echo yes || echo no)"
check "архивация при «новое»: карточка не тронута" "status: in_progress" "$(grep '^status:' "$REPO/inbox/WP-7/WP-7.md")"
check "IWE_ARCHIVE_ALLOW_PENDING=1 не обходит ящик: код 1" "1" "$(archive 7 env IWE_ARCHIVE_ALLOW_PENDING=1)"
check "IWE_ARCHIVE_ALLOW_PENDING=1: отказ по ящику" "yes" "$(said 'РП-7 нельзя переносить в архив: в ящике входящих')"
cp "$REPO/inbox/WP-7/INBOX.md" "$TOOLS/INBOX.keep"
printf '## И-5 · 2026-11-03 · из РП-5 · разобрано 13.11\n' >> "$REPO/inbox/WP-7/INBOX.md"
check "заголовок поправлен руками: код 1" "1" "$(archive 7 env)"
check "заголовок поправлен руками: отказ называет статус" "yes" "$(said 'заголовок записи без статуса «новое» или «учтено»')"
cp "$TOOLS/INBOX.keep" "$REPO/inbox/WP-7/INBOX.md"
mv "$TOOLS/wp-inbox.sh" "$TOOLS/wp-inbox.sh.off"
check "ящик есть, wp-inbox.sh рядом нет: код 1" "1" "$(archive 7 env)"
check "ящик есть, wp-inbox.sh рядом нет: отказ это говорит" "yes" "$(said 'проверить ящик нельзя, не архивирую')"
mv "$TOOLS/wp-inbox.sh.off" "$TOOLS/wp-inbox.sh"
inbox mark --wp 7 --id 4 --by "перенесено в «Осталось» (тест)" >/dev/null
check "после разбора: архивация прошла" "0" "$(archive 7 env)"
check "после разбора: папка в архиве" "yes" "$([[ -f "$REPO/archive/wp-contexts/WP-7/INBOX.md" ]] && echo yes || echo no)"
check "после разбора: карточка помечена done" "status: done" "$(grep '^status:' "$REPO/archive/wp-contexts/WP-7/WP-7.md" 2>/dev/null)"

# 10b. A folder spelled the way create-wp.sh makes it (inbox/WP-012/): the refusal names a
# `mark --wp` that works on that folder, and archiving succeeds once it is run; a processed
# mailbox with CRLF line ends does not block archiving.
mkdir -p "$REPO/inbox/WP-012"
printf -- '---\nwp: 12\nstatus: in_progress\n---\n' > "$REPO/inbox/WP-012/WP-012.md"
inbox add --to WP-012 --from "РП-4000" --pointer "p" --summary "для папки с нулями" >/dev/null
git -C "$REPO" -c user.email=t@example.invalid -c user.name=t add -A
git -C "$REPO" -c user.email=t@example.invalid -c user.name=t commit -qm wp012
printed_wp() { sed -n 's/.*Затем: wp-inbox\.sh mark --wp \([^ ]*\) --id K .*/\1/p' "$ARCH_OUT"; }
# The bare number is the common spelling, but only a script that looks the card up through
# lib/wp-num.sh (the template's) maps it to a zero-padded folder; a script without that
# lookup (the author's) is checked with the WP-012 spelling below only.
if grep -q 'wp_num_card_path' "$TOOLS/archive-done-wp.sh"; then
  check "папка WP-012, аргумент 12: код 1" "1" "$(archive 12 env)"
  check "папка WP-012, аргумент 12: отказ называет mark --wp 012" "012" "$(printed_wp)"
fi
check "папка WP-012: код 1" "1" "$(archive WP-012 env)"
check "папка WP-012: отказ называет РП-012" "yes" "$(said 'РП-012 нельзя переносить в архив: в ящике входящих 1 записей «новое»')"
check "папка WP-012: отказ называет mark --wp 012" "012" "$(printed_wp)"
wp_from_refusal=$(printed_wp)
rc=0; inbox mark --wp "$wp_from_refusal" --id 1 --by "перенесено в «Осталось» (тест)" >/dev/null 2>&1 || rc=$?
check "папка WP-012: команда из отказа сработала" "0" "$rc"
check "папка WP-012: после mark новых 0" "0" "$(inbox count --wp "$wp_from_refusal")"
LC_ALL=C sed $'s/$/\r/' "$REPO/inbox/WP-012/INBOX.md" > "$TOOLS/INBOX.crlf"
cp "$TOOLS/INBOX.crlf" "$REPO/inbox/WP-012/INBOX.md"
check "папка WP-012: ящик действительно в CRLF" "yes" "$(LC_ALL=C grep -q $'\r$' "$REPO/inbox/WP-012/INBOX.md" && echo yes || echo no)"
check "папка WP-012, ящик CRLF разобран: архивация прошла" "0" "$(archive WP-012 env)"
check "папка WP-012: папка в архиве" "yes" "$([[ -f "$REPO/archive/wp-contexts/WP-012/INBOX.md" ]] && echo yes || echo no)"

# 10c. GREP_OPTIONS=-v (honoured by BSD grep on macOS) must not invert archive-done-wp.sh's
# own checks: a filled archive copy at the target is never taken for a pending stub and removed.
mkdir -p "$REPO/inbox/WP-14" "$REPO/archive/wp-contexts/WP-14"
printf -- '---\nwp: 14\nstatus: in_progress\n---\n' > "$REPO/inbox/WP-14/WP-14.md"
printf -- '---\nwp: 14\nstatus: done\n---\n## Закрытие\nзаполнено\n' > "$REPO/archive/wp-contexts/WP-14/WP-14.md"
check "GREP_OPTIONS=-v: заполненный архив не перезаписан, код 1" "1" "$(archive WP-14 env GREP_OPTIONS=-v)"
check "GREP_OPTIONS=-v: архивная копия цела" "yes" "$(grep -q '^заполнено$' "$REPO/archive/wp-contexts/WP-14/WP-14.md" 2>/dev/null && echo yes || echo no)"

# 11. Delivery id (WP-418 F10): the same id is written once; the entry carries it.
mkdir -p "$REPO/inbox/WP-9"; printf -- '---\nwp: 9\n---\n' > "$REPO/inbox/WP-9/WP-9.md"
out1=$(inbox add --to WP-9 --from "РП-418" --pointer "p" --summary "s" --delivery-id "d-abc")
out2=$(inbox add --to WP-9 --from "РП-418" --pointer "p" --summary "s" --delivery-id "d-abc")
check "доставка: первая запись И-1" "yes" "$([[ "$out1" == "И-1 записана в"* ]] && echo yes || echo no)"
check "доставка: повтор не пишет вторую запись" "yes" "$([[ "$out2" == "И-1 уже записана (доставка d-abc) в"* ]] && echo yes || echo no)"
check "доставка: в ящике одна запись" "1" "$(grep -c -E '^## И-' "$REPO/inbox/WP-9/INBOX.md")"
check "доставка: запись несёт идентификатор" "1" "$(grep -c -x 'Доставка: d-abc' "$REPO/inbox/WP-9/INBOX.md")"
inbox add --to WP-9 --from "РП-418" --pointer "p" --summary "s" --delivery-id "d-xyz" >/dev/null
check "доставка: другой идентификатор — новая запись" "2" "$(grep -c -E '^## И-' "$REPO/inbox/WP-9/INBOX.md")"
rc=0; inbox add --to WP-9 --from "x" --pointer "p" --summary "s" --delivery-id 'bad id;rm' >/dev/null 2>&1 || rc=$?
check "доставка: недопустимый идентификатор — код 2" "2" "$rc"
check "доставка: ящик с идентификаторами проходит check-text" "1" "$(rc=0; bash "$SCRIPT" check-text < "$REPO/inbox/WP-9/INBOX.md" >/dev/null 2>&1 || rc=$?; echo $rc)"

# 12. A CRLF mailbox (checkout with core.autocrlf=true): every command reads it like
# check-text does, and mark really marks, keeping the file's CRLF line ends.
mkdir -p "$REPO/inbox/WP-13"; printf -- '---\nwp: 13\n---\n' > "$REPO/inbox/WP-13/WP-13.md"
inbox add --to WP-13 --from "РП-5000" --pointer "p" --summary "первая" >/dev/null
inbox add --to WP-13 --from "РП-5001" --pointer "p" --summary "вторая" --delivery-id "d-crlf" >/dev/null
BOX13="$REPO/inbox/WP-13/INBOX.md"
LC_ALL=C sed $'s/$/\r/' "$BOX13" > "$REPO/crlf.tmp"; cp "$REPO/crlf.tmp" "$BOX13"; rm -f "$REPO/crlf.tmp"
all_crlf() { [[ "$(LC_ALL=C grep -c $'\r$' "$BOX13")" == "$(LC_ALL=C grep -c '' "$BOX13")" ]] && echo yes || echo no; }
check "CRLF: ящик в CRLF целиком" "yes" "$(all_crlf)"
check "CRLF: count видит 2 «новое»" "2" "$(inbox count --wp 13)"
check "CRLF: pending видит РП" "WP-13	2" "$(inbox pending | grep '^WP-13	' | cut -f1,2)"
check "CRLF: list показывает обе записи" "2" "$(inbox list --wp 13 | grep -c -E '^## И-[0-9]+ · .* · новое$')"
check "CRLF: повтор доставки узнан" "yes" "$([[ "$(inbox add --to WP-13 --from x --pointer p --summary s --delivery-id d-crlf)" == "И-2 уже записана (доставка d-crlf) в"* ]] && echo yes || echo no)"
rc=0; inbox mark --wp 13 --id 1 --by "тест CRLF" >/dev/null 2>&1 || rc=$?
check "CRLF: mark прошёл" "0" "$rc"
check "CRLF: заголовок И-1 стал «учтено»" "1" "$(LC_ALL=C grep -c $'^## И-1 · .* · учтено\r$' "$BOX13")"
check "CRLF: строка «Учтено:» записана с CR" "1" "$(LC_ALL=C grep -c $'^Учтено: тест CRLF\r$' "$BOX13")"
check "CRLF: концы строк сохранены" "yes" "$(all_crlf)"
check "CRLF: count после mark 1" "1" "$(inbox count --wp 13)"
check "CRLF: повторный mark говорит «уже учтена»" "И-1 уже учтена" "$(inbox mark --wp 13 --id 1 --by "ещё раз")"
check "CRLF: повторный mark не дописал строку" "1" "$(LC_ALL=C grep -c '^Учтено: ' "$BOX13")"
check "CRLF: check-text согласен с count (1 «новое»)" "1" "$(ct < "$BOX13")"
inbox mark --wp 13 --id 2 --by "тест CRLF" >/dev/null
check "CRLF: всё учтено — count 0" "0" "$(inbox count --wp 13)"
check "CRLF: всё учтено — check-text 0" "0" "$(ct < "$BOX13")"
check "CRLF: всё учтено — pending без РП" "" "$(inbox pending | grep '^WP-13	' || true)"
# mark never reports success on a header it cannot rewrite.
printf '\n## И-3 · 2026-11-05 · из РП-5 · разобрано 13.11\n' >> "$BOX13"
cp "$BOX13" "$REPO/box13.keep"
rc=0; inbox mark --wp 13 --id 3 --by "x" >/dev/null 2>&1 || rc=$?
check "mark заголовка, поправленного руками: код 1" "1" "$rc"
check "mark заголовка, поправленного руками: ящик не тронут" "yes" "$(cmp -s "$REPO/box13.keep" "$BOX13" && echo yes || echo no)"

# WP-561 F103 (pilot decision 06.12): the sender marks an urgent entry; the mark
# sits before the status, so every reader still sees «новое» / «учтено».
mkdir -p "$REPO/inbox/WP-14"; echo card > "$REPO/inbox/WP-14/WP-14.md"
BOX14="$REPO/inbox/WP-14/INBOX.md"
inbox add --to WP-14 --from "РП-1" --pointer p --summary "срочное" --critical "останови выкладку" >/dev/null
check "срочная: заголовок с пометкой перед статусом" "1" "$(LC_ALL=C grep -c '^## И-1 · [0-9-]* · из РП-1 · срочно · новое$' "$BOX14")"
check "срочная: причина записана строкой «Срочно:»" "1" "$(grep -c '^Срочно: останови выкладку$' "$BOX14")"
check "срочная: count видит её как «новое»" "1" "$(inbox count --wp 14)"
rc=0; inbox add --to WP-14 --from "РП-2" --pointer p --summary x --critical "   " >/dev/null 2>&1 || rc=$?
check "срочная без причины: отказ, код 2" "2" "$rc"
rc=0; inbox add --to WP-14 --from "РП-2 · срочно" --pointer p --summary x >/dev/null 2>&1 || rc=$?
check "пометка срочности через имя отправителя: отказ, код 2" "2" "$rc"
check "отказы ничего не дописали" "1" "$(grep -c '^## И-' "$BOX14")"
inbox mark --wp 14 --id 1 --by "тест; срочность: подтверждена" >/dev/null
check "срочная после mark: пометка сохранена, статус «учтено»" "1" "$(LC_ALL=C grep -c '^## И-1 · .* · срочно · учтено$' "$BOX14")"

# WP-503 F117 (peer session 2026-12-08-11): a request is declared by the sender (--ask); `mark` and
# `resolve` of a request ask wp-inbox-decision.py check-ask (here a stub: it accepts a --by that
# holds STUB-OK; the real checks are in scripts/tests/test-wp-inbox-decision-ask.sh);
# the archive stays refused until the request has a final outcome.
mkdir -p "$REPO/inbox/WP-15" "$REPO/scripts"; echo card > "$REPO/inbox/WP-15/WP-15.md"
cat > "$REPO/scripts/wp-inbox-decision.py" <<'PY'
import sys
by = sys.argv[sys.argv.index("--by") + 1]
sys.exit(0 if "STUB-OK" in by else 1)
PY
BOX15="$REPO/inbox/WP-15/INBOX.md"
inbox add --to WP-15 --from "РП-530" --pointer p --summary "поставьте флаг" --ask "поставить флаг полосы" >/dev/null
check "просьба: заголовок с пометкой перед статусом" "1" "$(LC_ALL=C grep -c '^## И-1 · [0-9-]* · из РП-530 · просьба · новое$' "$BOX15")"
check "просьба: текст записан строкой «Просьба:»" "1" "$(grep -c '^Просьба: поставить флаг полосы$' "$BOX15")"
check "просьба: count видит её как «новое»" "1" "$(inbox count --wp 15)"
rc=0; inbox add --to WP-15 --from "РП-2" --pointer p --summary x --ask "   " >/dev/null 2>&1 || rc=$?
check "просьба без текста: отказ, код 2" "2" "$rc"
rc=0; inbox add --to WP-15 --from "РП-2 · просьба" --pointer p --summary x >/dev/null 2>&1 || rc=$?
check "пометка просьбы через имя отправителя: отказ, код 2" "2" "$rc"
warn=$(inbox add --to WP-15 --from "РП-3" --pointer p --summary "Ваша часть: Добавьте строку" 2>&1 >/dev/null || true)
check "справка похожа на просьбу (с заглавной): предупреждение, тип не меняется" "yes" "$([[ "$warn" == *"похож"* && "$(grep -c -E '^## И-2 · .* · новое$' "$BOX15")" == 1 ]] && echo yes || echo no)"
inbox add --to WP-15 --from "РП-1" --pointer p --summary "срочная просьба" --ask "остановить выкладку" --critical "ломает работу" >/dev/null
check "срочная просьба: «просьба» стоит перед «срочно», статус в конце" "1" "$(LC_ALL=C grep -c '^## И-3 · [0-9-]* · из РП-1 · просьба · срочно · новое$' "$BOX15")"
cp "$BOX15" "$REPO/box15.keep"
rc=0; inbox mark --wp 15 --id 1 --by "тест" >/dev/null 2>&1 || rc=$?
check "mark просьбы без подтверждённого адреса: отказ, код 1" "1" "$rc"
check "mark просьбы без подтверждённого адреса: ящик не тронут" "yes" "$(cmp -s "$REPO/box15.keep" "$BOX15" && echo yes || echo no)"
inbox mark --wp 15 --id 2 --by "справка прочитана" >/dev/null
check "mark справки без --ask работает как раньше" "1" "$(grep -c -E '^## И-2 · .* · учтено$' "$BOX15")"
inbox mark --wp 15 --id 1 --by "session=s1; consent=пилот; place=Осталось; outcome=accepted; STUB-OK" >/dev/null
check "mark просьбы с подтверждённым адресом: статус «учтено»" "1" "$(grep -c -E '^## И-1 · .* · просьба · учтено$' "$BOX15")"
rc=0; inbox check-text --wp 15 < "$BOX15" >/dev/null 2>&1 || rc=$?
check "принятая, но не выполненная просьба держит архив: код 1" "1" "$rc"
HEADERS_BEFORE=$(grep -c '^## И-' "$BOX15")
rc=0; inbox resolve --wp 15 --id 1 --by "result=done; commit=abc1234" >/dev/null 2>&1 || rc=$?
check "resolve без подтверждения проверяющим: отказ, код 1" "1" "$rc"
rc=0; inbox resolve --wp 15 --id 2 --by "result=done; STUB-OK" >/dev/null 2>&1 || rc=$?
check "resolve справки (не просьбы): отказ, код 1" "1" "$rc"
inbox resolve --wp 15 --id 1 --by "result=done; commit=abc1234; STUB-OK" >/dev/null
check "resolve: все заголовки на месте" "$HEADERS_BEFORE" "$(grep -c '^## И-' "$BOX15")"
check "resolve: заголовок И-1 остался со статусом «просьба · учтено»" "1" "$(grep -c -E '^## И-1 · .* · просьба · учтено$' "$BOX15")"
check "resolve: итог дописан в строку «Учтено:» после решения" "1" "$(grep -c -E '^Учтено: session=s1; .*outcome=accepted; STUB-OK; result=done; commit=abc1234; STUB-OK$' "$BOX15")"
check "resolve: тело письма на месте" "1" "$(awk '/^## И-1 · /{p=1} p && /^Просьба: поставить флаг полосы$/{c++} /^## И-2 · /{p=0} END{print c+0}' "$BOX15")"
check "resolve: хеш соседа И-2 не изменился (строки не склеились)" "1" "$(awk '/^## И-2 · /{p=1;next} /^## И-3 · /{p=0} p && /^Указатель: /{c++} END{print c+0}' "$BOX15")"
rc=0; inbox check-text --wp 15 < "$BOX15" >/dev/null 2>&1 || rc=$?
check "после итога И-1 остаётся «новое» И-3: архив закрыт, код 1" "1" "$rc"
err=$(inbox resolve --wp 15 --id 1 --by "result=dropped; STUB-OK" 2>&1 >/dev/null || true)
check "повторный resolve: отказ именно из-за уже записанного итога" "yes" "$([[ "$err" == *"уже есть итог"* ]] && echo yes || echo no)"
# The urgent request is processed and finished at once; then the archive is allowed.
inbox mark --wp 15 --id 3 --by "session=s1; consent=пилот; place=РП-9; outcome=forwarded; forward=И-4 РП-9; STUB-OK" >/dev/null
check "срочная просьба сразу с итогом: заголовок остался, статус «учтено»" "1" "$(grep -c -E '^## И-3 · .* · просьба · срочно · учтено$' "$BOX15")"
rc=0; inbox check-text --wp 15 < "$BOX15" >/dev/null 2>&1 || rc=$?
check "все просьбы с итогом, «новых» нет: архив разрешён, код 0" "0" "$rc"
rc=0; inbox resolve --wp 15 --id 1 --by "result=done; STUB-OK" --rev HEAD >/dev/null 2>&1 || rc=$?
check "resolve с --rev: отказ (пишет в рабочую копию)" "2" "$rc"
rm -rf "$REPO/scripts"
inbox add --to WP-15 --from "РП-5" --pointer p --summary "s" --ask "ещё" >/dev/null
rc=0; err=$(inbox mark --wp 15 --id 4 --by "session=s; consent=c; place=Осталось; outcome=accepted" 2>&1 >/dev/null) || rc=$?
check "нет проверяющего скрипта: просьба не помечается (закрыто по умолчанию)" "1" "$rc"
# 0.43.2 rc.1 finding N11: the exit code argument of die() leaked into the message ("…см. выше) 1").
check "текст отказа не кончается кодом возврата" "no" "$([[ "$(printf '%s\n' "$err" | tail -1)" == *") 1" ]] && echo yes || echo no)"

exit "$fail"
