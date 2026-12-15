#!/usr/bin/env bash
# wp-inbox.sh — inbound context mailbox of a WP (WP-5 Phase 69, DRR-f69-wp-inbound-mailbox).
#
# The WP owner writes the card inbox/WP-N/WP-N.md; other sessions write here:
# inbox/WP-N/INBOX.md (append-only). The owner folds entries into its phases
# on session open (wp-sync-bundle.sh signal) or on the phrase «актуализируй РП-N».
#
# Usage:
#   wp-inbox.sh add    --to WP-N --from "<WP or session>" --pointer "<path/link to full text>" --summary "<summary>"
#                      [--delivery-id ID]   Postman delivery id (WP-418 F10): an entry with the same id
#                      already in the box is not written again; the dedup check and the append run under
#                      one lock (kept in the checkout's git dir), so within one checkout the id is
#                      atomic with the effect; copies on different hosts may repeat it until they sync.
#                      stdout: «И-N записана в …» (new) or «И-N уже записана (доставка ID) в …» (duplicate).
#                      [--critical "<why it matters for the work going on now>"]   urgent entry (WP-561
#                      F103, pilot decision 06.12): header «## И-N · date · из … · срочно · новое» and a line
#                      «Срочно: <why>». An ordinary entry that arrives while a session of the WP works waits
#                      for the next session or the pilot's request; an urgent one stops that session
#                      (inbox-admission-gate.sh) until it is triaged. When marking an urgent entry, say in
#                      --by whether the urgency held: «…; срочность: подтверждена» or «…; срочность: нет».
#   wp-inbox.sh list   --wp WP-N [--all]       «новое» entries (with --all also «учтено»)
#   wp-inbox.sh count  --wp WP-N               number of «новое» entries
#   wp-inbox.sh digest --wp WP-N [--max-id K]  fingerprint of «новое» entries (empty if none);
#                                              with --max-id only entries numbered ≤ K (the inbox
#                                              gate: a deferral survives entries that arrive later)
#                      [--ask "<what the receiving WP has to do>"]   a request (WP-503 F117, peer session
#                      2026-12-08-11): header «## И-N · date · из … · просьба · новое» and a line
#                      «Просьба: <text>». A request is not a reference: `mark` refuses it (see below).
#                      An entry without --ask is a reference; if its text looks like a request
#                      («ваша часть», «добавьте», «поставьте», «просим»), add only warns on stderr.
#   wp-inbox.sh mark   --wp WP-N --id K --by "<who/what processed it>"   «новое» → «учтено», idempotent
#                      A request («· просьба ·» in the header) is marked only with a decision
#                      that has an address: --by "session=…; consent=…; place=Осталось|Ф<N>;
#                      outcome=accepted|done|forwarded|dropped[; commit=…|forward=…]"; mark asks
#                      wp-inbox-decision.py check-ask to verify it against the card (exit 1 if not).
#   wp-inbox.sh resolve --wp WP-N --id K --by "result=done|forwarded|dropped; commit=…|forward=…|…"
#                      closes a request already «учтено» with outcome=accepted: appends the final
#                      result to its «Учтено:» line (verified by check-ask --resolve, like `mark`).
#                      Archive of the WP stays refused (check-text exit 1) while a request is «учтено»
#                      without a final outcome=|result= done|forwarded|dropped.
#   wp-inbox.sh pending                        every WP with «новое» entries, oldest first: «WP-N<TAB>count<TAB>oldest date»
#   wp-inbox.sh check-text [--wp WP-N]         mailbox text on stdin; prints the «новое» headers
#                                              (with --wp also the refusal text on stderr)
#                                              (WP-503 Phase 110: archive scripts and git hooks refuse to
#                                              archive a WP while this finds any). Exit 0 none · 1 found ·
#                                              2 unreadable input or an entry header it cannot parse.
# Common flag: --repo DIR (default $IWE_WORKSPACE/$IWE_GOVERNANCE_REPO).
# Read commands (list, count, digest, pending) also take --rev REF: read the
# mailbox as committed at REF (e.g. origin/main after a fetch) instead of the
# working tree, which lags behind origin while the canonical checkout is frozen.
#
# Exit codes: 0 success · 1 refused by condition (no card, no entry) · 2 usage error.
# Compatible: bash 3.2+

set -euo pipefail
# BSD grep (macOS) still honours GREP_OPTIONS: `GREP_OPTIONS=-v` would invert every match
# below, including the archive gate's header checks.
unset GREP_OPTIONS

die() { echo "wp-inbox: $*" >&2; exit "${2:-2}"; }

# wp-num.sh is optional here (issue #1852): without it the folder spellings are built locally.
_WPN_ROOT_UP=".."
_WPN_OPTIONAL=1
# >>> wp-num locate
# Find scripts/lib/wp-num.sh (issue #954) from THIS file's own location with symlinks
# resolved, never from IWE_WORKSPACE / IWE_ROOT / STRATEGY_DIR: callers point those at
# fixtures. Candidates, in order: lib/ next to the file, <root>/scripts/lib, the template
# clone next to a delivered workspace (<root>/FMT-exocortex-template), the explicit
# IWE_TEMPLATE. <root> is _WPN_ROOT_UP above the file's directory (set by each consumer
# just above this block: the only per-file difference, checked by test_issue_954_locate.sh).
# The library is mandatory: not finding it is an installation error, not "WP not found",
# hence exit 4 and not 1 (memory/protocol-open.md reads exit 1 as "WP not found").
# A consumer that must keep working without the library (session-guard: its hypothesis gate
# warns and checks the exact card names, it never blocks a session over a missing library)
# sets _WPN_OPTIONAL=1 next to _WPN_ROOT_UP: WP_NUM_LIB then stays empty and nothing is sourced.
_wpn_src="${BASH_SOURCE[0]}"
_wpn_hops=0
while [ -L "$_wpn_src" ] && [ "$_wpn_hops" -lt 40 ]; do
  _wpn_link="$(readlink "$_wpn_src")"
  case "$_wpn_link" in
    /*) _wpn_src="$_wpn_link" ;;
    *) _wpn_src="$(dirname "$_wpn_src")/$_wpn_link" ;;
  esac
  _wpn_hops=$((_wpn_hops + 1))
done
_wpn_dir="$(cd -P "$(dirname "$_wpn_src")" && pwd)"
_wpn_root="$(cd -P "$_wpn_dir/$_WPN_ROOT_UP" && pwd)"
WP_NUM_LIB=""
for _wpn_cand in "$_wpn_dir/lib/wp-num.sh" \
                 "$_wpn_root/scripts/lib/wp-num.sh" \
                 "$_wpn_root/FMT-exocortex-template/scripts/lib/wp-num.sh" \
                 ${IWE_TEMPLATE:+"$IWE_TEMPLATE/scripts/lib/wp-num.sh"}; do
  if [ -r "$_wpn_cand" ]; then
    WP_NUM_LIB="$_wpn_cand"
    break
  fi
done
if [ -z "$WP_NUM_LIB" ] && [ -z "${_WPN_OPTIONAL:-}" ]; then
  echo "❌ wp-num.sh не найден (ошибка установки, это не «РП не найден»): нужен scripts/lib/wp-num.sh. Искал: ${_wpn_dir}/lib, ${_wpn_root}/scripts/lib, ${_wpn_root}/FMT-exocortex-template/scripts/lib, IWE_TEMPLATE=${IWE_TEMPLATE:-не задана}. Обновите шаблон: bash update.sh" >&2
  exit 4
fi
if [ -n "$WP_NUM_LIB" ]; then
  # shellcheck source=/dev/null
  . "$WP_NUM_LIB"
fi
# <<< wp-num locate

# normalize_wp: the number as given, prefix stripped (kept as spelled: messages name «012»
# when the caller said «012»). bare_wp: the same without leading zeros (30 for «030»).
normalize_wp() {
  local n="${1#WP-}"
  n="${n#РП-}"
  [[ "$n" =~ ^[0-9]+$ ]] || die "номер РП не распознан: '$1'"
  echo "$n"
}
bare_wp() {
  local n
  n=$(normalize_wp "$1")
  n="${n#"${n%%[!0]*}"}"
  echo "${n:-0}"
}

# resolve_inbox_folder <number, any spelling> -> folder name inside inbox/ on stdout (issue #1852).
# create-wp.sh names the folder zero-padded (WP-030); older installs keep it unpadded (WP-30).
# Candidates: padded first, then unpadded; the first one holding the card or the mailbox wins
# (a bare folder is the second choice); none exists -> the padded name, as create-wp.sh would
# write it. Without --rev the working tree is read; with --rev the files committed at that
# revision (git ls-tree / cat-file), because the spelling may differ between the two.
resolve_inbox_folder() {
  local n pad sp name bare=""
  n=$(bare_wp "$1")
  pad=$(printf '%03d' "$n")
  for sp in "$pad" "$n"; do
    name="WP-$sp"
    if [[ -n "$rev" ]]; then
      if git -C "$repo" cat-file -e "$rev:inbox/$name/INBOX.md" 2>/dev/null \
         || git -C "$repo" cat-file -e "$rev:inbox/$name/$name.md" 2>/dev/null; then
        echo "$name"; return 0
      fi
      [[ -n "$bare" ]] || { [[ -n "$(git -C "$repo" ls-tree --name-only "$rev" "inbox/$name/" 2>/dev/null)" ]] && bare="$name"; }
    else
      if [[ -f "$repo/inbox/$name/INBOX.md" || -f "$repo/inbox/$name/$name.md" ]]; then
        echo "$name"; return 0
      fi
      [[ -n "$bare" || ! -d "$repo/inbox/$name" ]] || bare="$name"
    fi
  done
  echo "${bare:-WP-$pad}"
}

sha256_stdin() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum | cut -d' ' -f1
  else shasum -a 256 | cut -d' ' -f1
  fi
}

# Single line, no newlines and no entry headers: otherwise summary text
# could forge an entry boundary (a «## И-…» line inside the body).
one_line() {
  printf '%s' "$1" | tr '\r\n\t' '   ' | sed -E 's/  +/ /g; s/^ +//; s/ +$//; s/^## /# /'
}

cmd="${1:-}"
[[ -n "$cmd" ]] || die "команда не указана (add|list|count|digest|mark|pending)"
shift

to="" wp="" from="" pointer="" summary="" id="" by="" rev="" all=0 delivery_id="" max_id="" max_id_set=0
critical="" critical_set=0
ask="" ask_set=0
repo="${IWE_WORKSPACE:-$HOME/IWE}/${IWE_GOVERNANCE_REPO:-DS-strategy}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --to) to="${2:-}"; shift 2 ;;
    --wp) wp="${2:-}"; shift 2 ;;
    --from) from="${2:-}"; shift 2 ;;
    --pointer) pointer="${2:-}"; shift 2 ;;
    --summary) summary="${2:-}"; shift 2 ;;
    --id) id="${2:-}"; shift 2 ;;
    --by) by="${2:-}"; shift 2 ;;
    --delivery-id) delivery_id="${2:-}"; shift 2 ;;
    --critical) critical="${2:-}"; critical_set=1; shift 2 ;;
    --ask) ask="${2:-}"; ask_set=1; shift 2 ;;
    --repo) repo="${2:-}"; shift 2 ;;
    --rev) rev="${2:-}"; shift 2 ;;
    --all) all=1; shift ;;
    --max-id) max_id="${2:-}"; max_id_set=1; shift 2 ;;
    *) die "неизвестный флаг: $1" ;;
  esac
done

if [[ -n "$rev" ]]; then
  case "$cmd" in
    add|mark|resolve) die "--rev только для чтения (list|count|digest|pending): $cmd пишет в рабочую копию" ;;
  esac
  git -C "$repo" rev-parse --verify --quiet "$rev^{commit}" >/dev/null \
    || die "ревизия '$rev' не найдена в $repo (для origin/main сначала git fetch)" 1
fi

# CRLF line ends (a checkout with core.autocrlf=true): drop the CR right before each line
# end and nothing else, so every reader sees the same headers as check-text. Byte mode.
strip_cr() {
  LC_ALL=C sed $'s/\r$//'
}

# Mailbox text of WP number $1: from the working tree, or as committed at --rev; CRLF read as LF.
box_text() {
  local rel
  rel="inbox/$(resolve_inbox_folder "$1")/INBOX.md"
  if [[ -n "$rev" ]]; then
    git -C "$repo" cat-file -e "$rev:$rel" 2>/dev/null || return 0
    git -C "$repo" show "$rev:$rel" | strip_cr
  elif [[ -f "$repo/$rel" ]]; then
    strip_cr < "$repo/$rel"
  fi
}

# The one place that knows the entry header format. Reads mailbox text on stdin
# and prints the entries with status $1: header plus body up to the next header.
# Byte matching (LC_ALL=C): under a UTF-8 locale macOS awk aborts on an invalid
# byte and drops every entry after it; the patterns are literal UTF-8 bytes.
filter_status() {
  LC_ALL=C awk -v want="$1" '/^## И-[0-9]+ · / { p = ($0 ~ (" · " want "$")) } p'
}

# Keep only entries numbered ≤ $1 (whole entries: header and body).
filter_max_id() {
  LC_ALL=C awk -v max="$1" '/^## И-[0-9]+ · / { n = $0; sub(/^## И-/, "", n); sub(/ .*/, "", n); p = (n + 0 <= max + 0) } p'
}

# Verify the decision on a request against the card: `check_ask <wp> <id> <by> [--resolve]`.
# The helper is wp-inbox-decision.py of the same governance repo; without it nothing is verified,
# so the request is not marked (fail closed). Its message goes to stderr.
check_ask() {
  local helper="$repo/scripts/wp-inbox-decision.py"
  [[ -f "$helper" ]] || { echo "wp-inbox: нет $helper: проверить адрес просьбы нечем" >&2; return 1; }
  python3 "$helper" check-ask --repo "$repo" --wp "$1" --id "$2" --by "$3" ${4:+"$4"}
}

# Headers of requests («· просьба ·») that are «учтено» but whose «Учтено:» line has no final
# outcome=|result= done|forwarded|dropped. Mailbox text on stdin. A request without the service
# line counts as open too: nothing proves that anyone decided on it.
open_ask_headers() {
  LC_ALL=C awk '
    function flush() { if (hdr != "" && !final) print hdr; hdr = "" }
    /^## И-[0-9]+ · / {
      flush()
      final = 0
      if ($0 ~ / · просьба · / && $0 ~ / · учтено$/) hdr = $0
      next
    }
    hdr != "" && /^Учтено: / && ($0 ~ /^Учтено: ([^;]*; )*(outcome|result)=(done|forwarded|dropped)(;|$)/) { final = 1 }
    END { flush() }
  '
}

# Entries with status $2 of WP number $1 as one stream.
entries_with_status() {
  box_text "$1" | filter_status "$2"
}

# check-text: mailbox text on stdin. A header that ends in neither status is
# reported as unparseable (exit 2): an unknown status must not pass as "no new entries".
# With --wp N the refusal to archive is explained on stderr; every caller
# (archive scripts, git hooks) relays this one text.
check_text() {
  local who="${wp:+РП-$(normalize_wp "$wp")}"
  who="${who:-РП}"
  local text bad entries fresh
  text=$(cat) || die "не удалось прочитать текст ящика из stdin" 2
  # A processed CRLF mailbox must not read as a hand-edited one; a «новое» header stays «новое».
  text=$(printf '%s\n' "$text" | strip_cr) || die "не удалось разобрать концы строк ящика" 2
  bad=$(printf '%s\n' "$text" | LC_ALL=C grep -E '^## И-' | LC_ALL=C grep -vE '^## И-[0-9]+ · [0-9]{4}-[0-9]{2}-[0-9]{2} · .* · (новое|учтено)$' || true)
  if [[ -n "$bad" ]]; then
    printf 'wp-inbox: %s нельзя переносить в архив: в ящике заголовок записи без статуса «новое» или «учтено»:\n%s\n' "$who" "$bad" >&2
    printf '   Статус записи меняет только wp-inbox.sh mark; заголовок правили руками. Верните заголовок к виду «## И-K · дата · из … · новое» и разберите запись.\n' >&2
    exit 2
  fi
  entries=$(printf '%s\n' "$text" | filter_status "новое") || die "разбор текста ящика не удался" 2
  fresh=$(printf '%s\n' "$entries" | LC_ALL=C grep -E '^## И-[0-9]+ · ' || true)
  # WP-503 F117: a request already «учтено» (outcome=accepted, the task is written in the card)
  # keeps the archive closed until it has a final outcome=|result= done|forwarded|dropped.
  open_asks=$(printf '%s\n' "$text" | open_ask_headers) || die "разбор просьб в ящике не удался" 2
  if [[ -z "$fresh" && -n "$open_asks" ]]; then
    printf '%s\n' "$open_asks" >&2
    {
      printf 'wp-inbox: %s нельзя переносить в архив: в ящике просьбы без итога (заголовки выше): задача принята, но не выполнена, не переслана и не снята.\n' "$who"
      printf '   Закройте итог: wp-inbox-decision.py resolve --outcome done --commit <sha> | --outcome forwarded --forward "И-<N> РП-<M>" | --outcome dropped --quote "<слова пилота>" (нужны --repo, --wp, --id, --session).\n'
    } >&2
    exit 1
  fi
  [[ -z "$fresh" ]] && exit 0
  printf '%s\n' "$fresh"
  if [[ -n "$wp" ]]; then
    {
      printf 'wp-inbox: %s нельзя переносить в архив: в ящике входящих %s записей «новое» (заголовки выше).\n' "$who" "$(printf '%s\n' "$fresh" | grep -c .)"
      printf '   Пройти проверку можно только двумя способами (решение пилота, РП-503 Ф110):\n'
      printf '   1) перенести выжимку и указатель записи в «Осталось» карточки;\n'
      printf '   2) получить согласие пилота на «учтено».\n'
      printf '   Затем: wp-inbox.sh mark --wp %s --id K --by "<перенесено в «Осталось» | учтено с согласия пилота: как>".\n' "$(normalize_wp "$wp")"
      printf '   Пока решения нет, РП остаётся в работе: закрывается сессия, а не РП.\n'
    } >&2
  fi
  exit 1
}

if [[ "$cmd" == "check-text" ]]; then
  check_text
fi

if [[ "$cmd" == "pending" ]]; then
  if [[ -n "$rev" ]]; then
    boxes=$(git -C "$repo" ls-tree -r --name-only "$rev" -- inbox | grep -E '^inbox/WP-[0-9]+/INBOX\.md$' || true)
  else
    boxes=$(cd "$repo" && find inbox -mindepth 2 -maxdepth 2 -path 'inbox/WP-*/INBOX.md' 2>/dev/null || true)
  fi
  while IFS= read -r rel; do
    [[ -n "$rel" ]] || continue
    num=$(printf '%s' "$rel" | sed -E 's|^inbox/WP-([0-9]+)/INBOX\.md$|\1|')
    [[ "$num" =~ ^[0-9]+$ ]] || continue
    num=$(bare_wp "$num")   # report «WP-30» for both inbox/WP-030 and inbox/WP-30
    headers=$(entries_with_status "$num" "новое" | grep -E '^## И-[0-9]+ · ' || true)
    [[ -n "$headers" ]] || continue
    oldest=$(printf '%s\n' "$headers" | sed -E 's/^## И-[0-9]+ · ([0-9-]+) · .*/\1/' | sort | head -1)
    printf '%s\t%s\t%s\n' "$oldest" "$num" "$(printf '%s\n' "$headers" | wc -l | tr -d ' ')"
  done <<< "$boxes" | sort -k1,1 -k2,2n | uniq | awk -F '\t' '{ printf "WP-%s\t%s\t%s\n", $2, $3, $1 }'
  exit 0
fi

target="${to:-$wp}"
[[ -n "$target" ]] || die "укажите --to (add) или --wp (остальные команды)"
n=$(normalize_wp "$target")
folder=$(resolve_inbox_folder "$n")
dir="$repo/inbox/$folder"
card="$dir/$folder.md"
box="$dir/INBOX.md"

case "$cmd" in
  add)
    [[ -n "$from" && -n "$pointer" && -n "$summary" ]] || die "add требует --from, --pointer и --summary"
    # Urgency is the sender's claim and must say why (WP-561 F103): an empty reason is refused.
    if [[ "$critical_set" == 1 && -z "$(one_line "$critical")" ]]; then
      die "--critical требует причину: почему запись срочная для идущей работы по РП"
    fi
    # The urgency mark is the field before the status; a sender name ending in it would forge one.
    [[ "$(one_line "$from")" != *" · срочно" ]] || die "--from не может оканчиваться на « · срочно»: срочность задаётся флагом --critical"
    # A request is the sender's declaration and says what the receiver has to do (WP-503 F117).
    if [[ "$ask_set" == 1 && -z "$(one_line "$ask")" ]]; then
      die "--ask требует текст: что именно должен сделать получатель РП"
    fi
    [[ "$(one_line "$from")" != *" · просьба" ]] || die "--from не может оканчиваться на « · просьба»: просьба задаётся флагом --ask"
    if [[ "$ask_set" == 0 ]] && printf '%s' "$summary" | LC_ALL=C grep -qE '[Вв]аша часть|[Вв]ашу часть|[Дд]обавьте|[Пп]оставьте|[Пп]росим|[Пп]росьба'; then
      echo "wp-inbox: предупреждение: текст похож на просьбу к получателю; если это просьба, повторите запись с --ask \"<что сделать>\" (тип не меняется сам)" >&2
    fi
    if [[ -n "$delivery_id" ]]; then
      [[ "$delivery_id" =~ ^[A-Za-z0-9._:-]{1,80}$ ]] || die "идентификатор доставки: только латиница, цифры и . _ : -, до 80 знаков"
    fi
    if [[ ! -f "$card" ]]; then
      echo "wp-inbox: у РП-$n нет карточки $card (закрыт или не заведён) — запись не создана; для закрытого РП используйте $repo/inbox/backlog-with-triggers.md" >&2
      exit 1
    fi
    # The lock belongs to the checkout, not to TMPDIR (WP-418 F10): writers with
    # different TMPDIR over one checkout must exclude each other. Inside the git
    # dir it is never committed; outside git it sits next to the mailbox. The
    # holder's PID is kept inside: a lock whose holder is gone (killed past its
    # EXIT trap) is removed, a lock without a PID is removed after 60 s.
    lock=$(git -C "$repo" rev-parse --git-path "wp-inbox-$n.lock" 2>/dev/null) || lock="$dir/.INBOX.lock"
    [[ "$lock" = /* ]] || lock="$repo/$lock"
    tries=0
    until mkdir "$lock" 2>/dev/null; do
      holder=$(cat "$lock/pid" 2>/dev/null || true)
      if [[ -n "$holder" ]] && ! kill -0 "$holder" 2>/dev/null \
         || [[ -z "$holder" && -n "$(find "$lock" -maxdepth 0 -mmin +1 2>/dev/null)" ]]; then
        # Re-read just before removing: never drop a lock a new holder took meanwhile.
        if [[ "$(cat "$lock/pid" 2>/dev/null || true)" == "$holder" ]]; then
          echo "wp-inbox: снимаю брошенную блокировку ящика РП-$n${holder:+ (процесс ${holder} завершён)}" >&2
          rm -f "$lock/pid"
          rmdir "$lock" 2>/dev/null || true
          continue
        fi
      fi
      tries=$((tries + 1))
      [[ $tries -le 50 ]] || die "ящик РП-$n занят другой записью более 5 с" 1
      sleep 0.1
    done
    echo "$$" > "$lock/pid"
    trap 'rm -f "$lock/pid"; rmdir "$lock" 2>/dev/null || true' EXIT
    last=0
    if [[ -f "$box" ]]; then
      last=$(grep -E '^## И-[0-9]+ · ' "$box" | sed -E 's/^## И-([0-9]+) · .*/\1/' | sort -n | tail -1 || true)
      last="${last:-0}"
    else
      printf '# Входящие РП-%s\n\n> Только дописывание. Статус записи меняет скрипт wp-inbox.sh (mark), не правка текста.\n' "$n" > "$box"
    fi
    if [[ -n "$delivery_id" && -f "$box" ]]; then
      # A «Доставка:» line above the first header (hand edit) has no entry number and is ignored.
      dup=$(LC_ALL=C awk -v want="Доставка: $delivery_id" '
        { sub(/\r$/, "") }
        /^## И-[0-9]+ · / { n = $2; sub(/^И-/, "", n) }
        $0 == want { print n; exit }' "$box")
      if [[ -n "$dup" ]]; then
        echo "И-$dup уже записана (доставка $delivery_id) в $box"
        exit 0
      fi
    fi
    next=$((last + 1))
    {
      urgent_mark=""
      [[ "$critical_set" == 1 ]] && urgent_mark=" · срочно"
      # The request mark goes before the urgency mark: readers of urgency look for « · срочно · новое».
      ask_mark=""
      [[ "$ask_set" == 1 ]] && ask_mark=" · просьба"
      printf '\n## И-%s · %s · из %s%s%s · новое\n' "$next" "$(date +%Y-%m-%d)" "$(one_line "$from")" "$ask_mark" "$urgent_mark"
      [[ "$critical_set" == 1 ]] && printf 'Срочно: %s\n' "$(one_line "$critical")"
      [[ "$ask_set" == 1 ]] && printf 'Просьба: %s\n' "$(one_line "$ask")"
      printf 'Указатель: %s\n' "$(one_line "$pointer")"
      printf 'Выжимка: %s\n' "$(one_line "$summary")"
      [[ -z "$delivery_id" ]] || printf 'Доставка: %s\n' "$delivery_id"
    } >> "$box"
    echo "И-$next записана в $box"
    ;;
  list)
    if [[ "$all" -eq 1 ]]; then
      box_text "$n" | LC_ALL=C awk '/^## И-[0-9]+ · /{p=1} p'
    else
      entries_with_status "$n" "новое"
    fi
    ;;
  count)
    entries_with_status "$n" "новое" | grep -c -E '^## И-[0-9]+ · ' || true
    ;;
  digest)
    out=$(entries_with_status "$n" "новое")
    if [[ "$max_id_set" == 1 ]]; then
      [[ "$max_id" =~ ^[0-9]+$ ]] || die "--max-id требует число"
      out=$(printf '%s\n' "$out" | filter_max_id "$max_id")
    fi
    [[ -z "$out" ]] || printf '%s\n' "$out" | sha256_stdin
    ;;
  mark)
    [[ "$id" =~ ^[0-9]+$ && -n "$by" ]] || die "mark требует числовой --id и --by"
    [[ -f "$box" ]] || die "у РП-$n нет ящика входящих" 1
    header=$(LC_ALL=C grep -E "^## И-$id · " "$box" || true)
    [[ -n "$header" ]] || die "в ящике РП-$n нет записи И-$id" 1
    header="${header%$'\r'}"
    if [[ "$header" == *" · учтено" ]]; then
      echo "И-$id уже учтена"
      exit 0
    fi
    # A request is not a reference (WP-503 F117): its decision carries an outcome and an address in
    # the card, checked here by wp-inbox-decision.py check-ask (fail closed: no helper, no mark).
    if [[ "$header" == *" · просьба · "* ]]; then
      check_ask "$n" "$id" "$by" || die "И-$id в ящике РП-$n — просьба: пометка «учтено» отклонена (адрес в карточке и исход не подтверждены, см. выше)" 1
    fi
    tmp="$box.tmp.$$"
    # A CRLF header keeps its CR, and the «Учтено:» line gets one too: the file keeps its
    # line ends. A header that does not end in « · новое» (hand-edited) is not rewritten:
    # awk exits 3, the mailbox stays as it was, and mark refuses instead of reporting success.
    rc=0
    LC_ALL=C awk -v id="$id" -v by="$(one_line "$by")" '
      $0 ~ ("^## И-" id " · ") {
        cr = sub(/\r$/, "") ? "\r" : ""
        if (!sub(/ · новое$/, " · учтено")) { bad = 1; exit 3 }
        print $0 cr; print "Учтено: " by cr; next
      }
      { print }
      END { if (bad) exit 3 }
    ' "$box" > "$tmp" || rc=$?
    if [[ "$rc" -ne 0 ]]; then
      rm -f "$tmp"
      [[ "$rc" -eq 3 ]] && die "заголовок И-$id в ящике РП-$n не оканчивается на « · новое» (правили руками?) — не меняю; верните вид «## И-$id · дата · из … · новое»" 1
      die "не удалось переписать ящик РП-$n (awk, код $rc) — ящик не изменён" 1
    fi
    mv "$tmp" "$box"
    echo "И-$id помечена «учтено»"
    ;;
  resolve)
    # Final outcome of a request that is already «учтено» (outcome=accepted): the fields are
    # appended to its «Учтено:» line, so the identity hash of the entry does not change.
    [[ "$id" =~ ^[0-9]+$ && -n "$by" ]] || die "resolve требует числовой --id и --by"
    [[ -f "$box" ]] || die "у РП-$n нет ящика входящих" 1
    header=$(LC_ALL=C grep -E "^## И-$id · " "$box" || true)
    [[ -n "$header" ]] || die "в ящике РП-$n нет записи И-$id" 1
    header="${header%$'\r'}"
    [[ "$header" == *" · просьба · "* && "$header" == *" · учтено" ]] || die "И-$id — не просьба со статусом «учтено»: resolve применим только к ней" 1
    check_ask "$n" "$id" "$by" --resolve || die "И-$id: итог отклонён (нет outcome=accepted, итог уже есть или доказательства не подтверждены, см. выше)" 1
    tmp="$box.tmp.$$"
    rc=0
    LC_ALL=C awk -v id="$id" -v by="$(one_line "$by")" '
      $0 ~ ("^## И-" id " · ") { inside = 1; print; next }
      /^## И-[0-9]+ · / { inside = 0 }
      inside && /^Учтено: / && !done {
        cr = sub(/\r$/, "") ? "\r" : ""
        if ($0 ~ /^Учтено: ([^;]*; )*(outcome|result)=(done|forwarded|dropped)(;|$)/) { final = 1; print $0 cr; done = 1; next }
        print $0 "; " by cr; done = 1; next
      }
      { print }
      END { if (!done) exit 3; if (final) exit 4 }
    ' "$box" > "$tmp" || rc=$?
    if [[ "$rc" -ne 0 ]]; then
      rm -f "$tmp"
      [[ "$rc" -eq 3 ]] && die "у И-$id нет строки «Учтено:» — исход дописать некуда" 1
      [[ "$rc" -eq 4 ]] && die "у И-$id уже есть итог (done|forwarded|dropped) — не меняю" 1
      die "не удалось переписать ящик РП-$n (awk, код $rc) — ящик не изменён" 1
    fi
    mv "$tmp" "$box"
    echo "И-$id: итог записан"
    ;;
  *) die "неизвестная команда: $cmd" ;;
esac
