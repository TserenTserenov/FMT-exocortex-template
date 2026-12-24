#!/usr/bin/env bash
# routing: helper  called-by=governance-repo .githooks/pre-commit,pre-push  deterministic=true
# wp-inbox-close-gate.sh — governance repo hook delegate (WP-503 Phase 110).
# Lives in the scripts folder next to wp-inbox.sh (the template's install-hooks.sh
# copies only pre-commit and pre-push into a governance repo, so a delegate kept
# beside them would never reach a template user).
#
# A WP is closed by moving inbox/WP-N/ to archive/wp-contexts/WP-N/. Its inbound
# mailbox (inbox/WP-N/INBOX.md, written by scripts/wp-inbox.sh) must hold no
# «новое» entries at that moment: the owner either moves each entry into
# «Осталось» of the card or marks it «учтено» with the pilot's consent. The
# archive copy keeps every entry, and an archived mailbox gains no new
# «новое» entries afterwards (a stale branch merged or rebased onto it).
#
#   wp-inbox-close-gate.sh pre-commit   index vs HEAD; catches a manual git mv
#   wp-inbox-close-gate.sh pre-push     stdin = git pre-push ref lines; catches
#                                       commits replayed by cherry-pick/rebase,
#                                       which never run pre-commit
#
# The mailbox format is parsed by `wp-inbox.sh check-text` only; this file
# finds the closings and reads the right blob. wp-inbox.sh missing is a refusal
# only when a closing is found: nothing else here needs it.
# Exit: 0 pass · 1 refused.
# Compatible: bash 3.2+

set -uo pipefail
# issue #1894: same workspace as session-guard.sh (scripts/lib/common.sh iwe_semaphore_root).
_SEM_ROOT="${IWE_ROOT:-}"
if [ -z "$_SEM_ROOT" ]; then
  _SEM_ROOT=$(_l="$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"; [ -f "$_l" ] && . "$_l" && iwe_semaphore_root) || _SEM_ROOT=""
  _SEM_ROOT="${_SEM_ROOT:-$HOME/IWE}"
fi

ZERO_SHA=0000000000000000000000000000000000000000
INBOX_RE='^inbox/WP-[0-9]+/INBOX\.md$'
ARCH_RE='^archive/wp-contexts/WP-[0-9]+/INBOX\.md$'

find_inbox_tool() {
  local dir
  for dir in "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" \
             "${IWE_SCRIPTS:-}" "${IWE_ROOT:-$HOME/IWE}/scripts" \
             "${IWE_TEMPLATE:+$IWE_TEMPLATE/scripts}" \
             "${IWE_WORKSPACE:-$HOME/IWE}/FMT-exocortex-template/scripts"; do
    if [ -n "$dir" ] && [ -f "$dir/wp-inbox.sh" ]; then
      printf '%s\n' "$dir/wp-inbox.sh"
      return 0
    fi
  done
  return 1
}

wp_num_of() {
  printf '%s\n' "$1" | sed -E 's#^(inbox|archive/wp-contexts)/WP-([0-9]+)/INBOX\.md$#\2#'
}

# fresh_headers <git object spec>: the «новое» headers of that mailbox on stdout.
# Exit 0 read (any number of headers), 1 unreadable blob or unparseable header.
fresh_headers() {
  local out rc
  out=$(git show "$1" | bash "$INBOX_TOOL" check-text)
  rc=$?
  [ "$rc" -le 1 ] || return 1
  printf '%s\n' "$out"
}

# entries_kept <mailbox before the closing> <archive copy> <WP number>: every
# entry that was «новое» before the closing is still in the archive copy, so
# deleting it by hand in the closing commit does not count as processing it.
entries_kept() {
  local before="$1" arch="$2" num="$3" fresh arch_text head id refused=0
  fresh=$(fresh_headers "$before") || { echo "❌ РП-$num: ящик до закрытия не прочитан ($before)" >&2; return 1; }
  [ -n "$fresh" ] || return 0
  arch_text=$(git show "$arch") || return 1
  while IFS= read -r head; do
    [ -n "$head" ] || continue
    id=$(printf '%s\n' "$head" | LC_ALL=C sed -E 's/^(## И-[0-9]+ · ).*/\1/')
    printf '%s\n' "$arch_text" | LC_ALL=C grep -q "^$id" && continue
    echo "❌ РП-$num: запись ${id% · } была «новое» и пропала из архивной копии ящика — запись удаляют не руками, а через wp-inbox.sh mark." >&2
    refused=1
  done <<EOF
$fresh
EOF
  return "$refused"
}

# check_archived <mailbox before the closing> <archive copy> <WP number>
check_archived() {
  check_box "$2" "$3" "$INBOX_TOOL" || return 1
  entries_kept "$1" "$2" "$3"
}

# check_archive_growth <archive copy before> <after> <WP number>: an already
# archived mailbox must not gain «новое» entries — a stale branch merged or
# rebased onto a closed WP carries its entry there, where nobody reads it.
check_archive_growth() {
  local before="$1" after="$2" num="$3" old new added
  new=$(fresh_headers "$after") || { echo "❌ РП-$num: архивная копия ящика не прочитана ($after)" >&2; return 1; }
  [ -n "$new" ] || return 0
  old=$(fresh_headers "$before" 2>/dev/null) || old=""
  added=$(printf '%s\n' "$new" | LC_ALL=C grep -vxF -f <(printf '%s\n' "$old") || true)
  [ -n "$added" ] || return 0
  echo "❌ РП-$num закрыт, а в архивную копию его ящика пришла запись «новое» (слияние или rebase устаревшей ветки):" >&2
  printf '%s\n' "$added" >&2
  echo "   Уберите её из архивной копии и подайте заново: в ящик действующего РП (wp-inbox.sh add --to WP-M) или в inbox/backlog-with-triggers.md (правило отправителя, protocol-work §2в)." >&2
  return 1
}

# check_box <git object spec> <WP number> <tool>: 0 clean, 1 refused.
check_box() {
  local obj="$1" num="$2" tool="$3" rc
  if ! git cat-file -e "$obj" 2>/dev/null; then
    echo "❌ РП-$num: ящик входящих не прочитан ($obj) — проверка закрытия невозможна" >&2
    return 1
  fi
  git show "$obj" | bash "$tool" check-text --wp "$num" >&2
  rc=$?
  [ "$rc" -eq 0 ] && return 0
  return 1
}

require_tool() {
  if ! INBOX_TOOL=$(find_inbox_tool); then
    echo "❌ Закрытие РП с ящиком входящих, но wp-inbox.sh не найден (IWE_SCRIPTS, IWE_ROOT/scripts, шаблон) — проверить ящик нельзя. Восстановите установку (/iwe-update)." >&2
    return 1
  fi
}

# Hint for the sender rule (protocol-work §2): this session's WP comes from its
# session semaphore, matched by the worktree path. No semaphore, no hint.
sender_hint() {
  local top sem own changed num
  top=$(git rev-parse --show-toplevel 2>/dev/null) || return 0
  sem=$(grep -lxE "(isolated_worktree|governance_worktree): ${top}" \
        "$_SEM_ROOT"/.iwe-runtime/sessions/*.open 2>/dev/null | head -1)
  [ -n "$sem" ] || return 0
  own=$(sed -nE 's/^wp: *WP-?([0-9]+).*/\1/p' "$sem" | head -1)
  [ -n "$own" ] || return 0
  changed=$(git diff --cached --name-only --diff-filter=M 2>/dev/null \
            | sed -nE 's|^inbox/WP-([0-9]+)/WP-[0-9]+\.md$|\1|p')
  for num in $changed; do
    [ "$num" = "$own" ] && continue
    echo "ℹ️  Сессия РП-$own меняет карточку РП-$num. Если это знание для РП-$num, а не правка владельца — запись в его ящик: wp-inbox.sh add --to WP-$num (правило отправителя, protocol-work §2)." >&2
  done
}


# git output captured with its own exit check: a failing git call must not
# read as "nothing was closed".
git_out() {
  local out
  if ! out=$(git "$@"); then
    echo "❌ git $* не выполнился — проверка ящиков входящих невозможна" >&2
    return 1
  fi
  printf '%s\n' "$out"
}

gate_pre_commit() {
  local deleted modified closed grown path num arch changed refused=0
  git rev-parse --verify -q HEAD >/dev/null || return 0
  deleted=$(git_out diff --cached --name-only --no-renames --diff-filter=D HEAD) || return 1
  modified=$(git_out diff --cached --name-only --no-renames --diff-filter=M HEAD -- archive/wp-contexts) || return 1
  closed=$(printf '%s\n' "$deleted" | grep -E "$INBOX_RE" || true)
  grown=$(printf '%s\n' "$modified" | grep -E "$ARCH_RE" || true)
  if [ -z "$closed" ] && [ -z "$grown" ]; then
    sender_hint
    return 0
  fi
  require_tool || return 1
  for path in $closed; do
    num=$(wp_num_of "$path")
    arch="archive/wp-contexts/WP-$num/INBOX.md"
    # The archive copy counts only when this commit adds or changes it: a stale
    # copy left by an earlier closing must not stand in for the mailbox deleted now.
    changed=$(git_out diff --cached --name-only HEAD -- "$arch") || return 1
    if [ -n "$changed" ] && git cat-file -e ":$arch" 2>/dev/null; then
      check_archived "HEAD:$path" ":$arch" "$num" || refused=1
    else
      check_box "HEAD:$path" "$num" "$INBOX_TOOL" || refused=1
    fi
  done
  for arch in $grown; do
    check_archive_growth "HEAD:$arch" ":$arch" "$(wp_num_of "$arch")" || refused=1
  done
  return "$refused"
}

# Base of the pushed range: the remote tip, or for a new branch its fork point
# from the remote's default branch. Prints nothing when a new branch has no such
# point (the first push to an empty remote). Return 1: the remote tip is unknown
# locally, nothing can be compared.
range_base() {
  local local_sha="$1" remote_sha="$2" ref base
  if [ "$remote_sha" != "$ZERO_SHA" ]; then
    git cat-file -e "${remote_sha}^{commit}" 2>/dev/null || return 1
    printf '%s\n' "$remote_sha"
    return 0
  fi
  for ref in origin/HEAD origin/main origin/master; do
    git rev-parse --verify -q "$ref" >/dev/null || continue
    if base=$(git merge-base "$ref" "$local_sha"); then
      printf '%s\n' "$base"
      return 0
    fi
  done
  return 0
}

# warn_unprocessed_archive <tip>: a push with no base has nothing on the server to
# compare with, and its history is not replayed (pre-commit guards a closing when
# it is committed). Name what the archived mailboxes still hold; never refuse.
warn_unprocessed_archive() {
  local tip="$1" paths path num fresh
  paths=$(git_out ls-tree -r --name-only "$tip" -- archive/wp-contexts) || return 0
  paths=$(printf '%s\n' "$paths" | grep -E "$ARCH_RE" || true)
  [ -n "$paths" ] || return 0
  if ! INBOX_TOOL=$(find_inbox_tool); then
    echo "⚠️  Отправка без базы: wp-inbox.sh не найден, ящики входящих в архиве не проверены." >&2
    return 0
  fi
  for path in $paths; do
    num=$(wp_num_of "$path")
    # The checker's own refusal text would contradict a push that goes through.
    if ! fresh=$(fresh_headers "$tip:$path" 2>/dev/null); then
      echo "⚠️  РП-$num: ящик в архиве не разобрать, возможно заголовок правили руками ($path)." >&2
    elif [ -n "$fresh" ]; then
      printf '⚠️  РП-%s: в архиве неразобранные входящие (отправка не отменяется):\n%s\n' "$num" "$fresh" >&2
    fi
  done
  return 0
}

# archive_written <before rev> <after rev> <archive path>: 0 when the archive
# copy exists at <after> and changed since <before>.
archive_written() {
  local changed
  changed=$(git_out diff --name-only "$1" "$2" -- "$3") || return 2
  [ -n "$changed" ] && git cat-file -e "$2:$3" 2>/dev/null
}

# check_closing <commit with the deletion> <its parent> <inbox path>: the
# mailbox as it stood when the closing happened.
check_closing() {
  local commit="$1" before="$2" path="$3" num arch rc
  require_tool || return 1
  num=$(wp_num_of "$path")
  arch="archive/wp-contexts/WP-$num/INBOX.md"
  archive_written "$before" "$commit" "$arch"
  rc=$?
  case "$rc" in
    0) check_archived "$before:$path" "$commit:$arch" "$num" ;;
    1) check_box "$before:$path" "$num" "$INBOX_TOOL" ;;
    *) return 1 ;;
  esac
}

# Three passes over base..tip.
# 1) Every commit that deletes inbox/WP-N/INBOX.md, read in that commit: catches
#    an entry added after base and a rebase carrying an entry into the archive copy.
#    --full-history: a WP opened and closed on a side branch leaves inbox/ as it
#    was, so git's default history simplification would drop that branch.
#    Merge commits show no diff in git log; each one is read against every
#    parent that still had the mailbox (a merge that itself drops it).
# 2) The net change base→tip for mailboxes open at base and archived at tip:
#    catches a merge commit (git log shows no diff for merges) carrying a new
#    entry into the archive copy. A deletion without an archive copy is left to
#    pass 1, which reads it in its own commit (an entry marked inside the range).
# 3) Archive copies added or changed base→tip: a WP already closed at base must
#    not gain «новое» entries from a stale branch merged or rebased onto it, and an
#    archive copy that appears in the range must hold none either.
check_range() {
  local base="$1" tip="$2" log line commit="" net path num arch rc refused=0
  log=$(git_out log --full-history --no-renames --diff-filter=D --name-only --format='C %H' \
        "$base..$tip" -- inbox) || return 1
  while IFS= read -r line; do
    case "$line" in
      "C "*) commit="${line#C }" ;;
      "") ;;
      *)
        printf '%s\n' "$line" | grep -qE "$INBOX_RE" || continue
        check_closing "$commit" "$commit^" "$line" || refused=1
        ;;
    esac
  done <<EOF
$log
EOF
  check_merges "$base" "$tip" || refused=1
  net=$(git_out diff --no-renames --diff-filter=D --name-only "$base" "$tip" -- inbox) || return 1
  for path in $(printf '%s\n' "$net" | grep -E "$INBOX_RE" || true); do
    num=$(wp_num_of "$path")
    arch="archive/wp-contexts/WP-$num/INBOX.md"
    archive_written "$base" "$tip" "$arch"
    rc=$?
    [ "$rc" -eq 1 ] && continue
    require_tool || return 1
    { [ "$rc" -eq 0 ] && check_archived "$base:$path" "$tip:$arch" "$num"; } || refused=1
  done
  net=$(git_out diff --no-renames --diff-filter=AM --name-only "$base" "$tip" -- archive/wp-contexts) || return 1
  for arch in $(printf '%s\n' "$net" | grep -E "$ARCH_RE" || true); do
    require_tool || return 1
    check_archive_growth "$base:$arch" "$tip:$arch" "$(wp_num_of "$arch")" || refused=1
  done
  return "$refused"
}

# entries_added_by_branch <parent> <other parent> <path>: the «новое» headers of the
# mailbox at <parent> that it did not have where the two lines forked — the entries
# that branch itself added. Exit 1 when a mailbox is unreadable.
entries_added_by_branch() {
  local parent="$1" other="$2" path="$3" fork new old
  new=$(fresh_headers "$parent:$path") || return 1
  [ -n "$new" ] || return 0
  old=""
  if fork=$(git merge-base "$parent" "$other" 2>/dev/null) && git cat-file -e "$fork:$path" 2>/dev/null; then
    old=$(fresh_headers "$fork:$path") || return 1
  fi
  printf '%s\n' "$new" | LC_ALL=C grep -vxF -f <(printf '%s\n' "$old") || true
}

# check_merges <base> <tip>: merge commits in base..tip that drop a mailbox one of
# their parents still had (git log shows no diff for merges). Only merges that
# differ from some parent under inbox/ are listed (--full-history -- inbox).
# - Every parent had the mailbox: the merge itself closed the WP — the closing is
#   read against each such parent, as any closing.
# - Another parent no longer had it: the WP was closed on that side, where its own
#   commits are checked (or it is already on the server). The merge loses only the
#   «новое» entries this branch added after the fork; those are refused.
check_merges() {
  local base="$1" tip="$2" merges commit parents parent other dels path seen gone added num refused=0
  merges=$(git_out rev-list --merges --full-history "$base..$tip" -- inbox) || return 1
  for commit in $merges; do
    parents=$(git_out rev-list --parents -n 1 "$commit") || return 1
    parents=${parents#* }
    seen=" "
    for parent in $parents; do
      dels=$(git_out diff --no-renames --diff-filter=D --name-only "$parent" "$commit" -- inbox) || return 1
      for path in $(printf '%s\n' "$dels" | grep -E "$INBOX_RE" || true); do
        case "$seen" in *" $path "*) continue ;; esac
        gone=""
        for other in $parents; do
          [ "$other" = "$parent" ] && continue
          git cat-file -e "$other:$path" 2>/dev/null || { gone="$other"; break; }
        done
        if [ -z "$gone" ]; then
          seen="$seen$path "
          check_closing "$commit" "$parent" "$path" || refused=1
          continue
        fi
        require_tool || return 1
        num=$(wp_num_of "$path")
        if ! added=$(entries_added_by_branch "$parent" "$gone" "$path"); then
          echo "❌ РП-$num: ящик ветки слияния ${commit:0:9} не прочитан" >&2
          refused=1
          continue
        fi
        [ -n "$added" ] || continue
        echo "❌ РП-$num закрыт на другой стороне слияния ${commit:0:9}, а вливаемая ветка добавила в его ящик записи «новое» — слияние их теряет:" >&2
        printf '%s\n' "$added" >&2
        echo "   Подайте их заново в ящик действующего РП (wp-inbox.sh add --to WP-M) или в inbox/backlog-with-triggers.md." >&2
        refused=1
      done
    done
  done
  return "$refused"
}

gate_pre_push() {
  local local_sha remote_ref remote_sha tip base refused=0 unknown_remote=0
  while read -r _ local_sha remote_ref remote_sha; do
    [ -n "${local_sha:-}" ] || continue
    [ "$local_sha" = "$ZERO_SHA" ] && continue
    # Branches and tags only, as the freeze and fast-forward checks: lease and
    # lock pushes go to refs/notes/* with root commits that share no history.
    case "$remote_ref" in
      refs/heads/*|refs/tags/*) ;;
      *) continue ;;
    esac
    tip=$(git rev-parse --verify -q "${local_sha}^{commit}") || continue
    if ! base=$(range_base "$tip" "$remote_sha"); then
      echo "❌ Push blocked ($remote_ref): коммит сервера неизвестен локально, сравнить не с чем — выполните git fetch и повторите." >&2
      unknown_remote=1
      continue
    fi
    if [ -n "$base" ]; then
      check_range "$base" "$tip" || refused=1
    else
      warn_unprocessed_archive "$tip"
    fi
  done
  if [ "$refused" -ne 0 ]; then
    echo "❌ Push blocked: отправляемые коммиты закрывают РП с неразобранным ящиком входящих (РП-503 Ф110)." >&2
  fi
  [ "$refused" -eq 0 ] && [ "$unknown_remote" -eq 0 ]
}

case "${1:-}" in
  pre-commit) gate_pre_commit ;;
  pre-push) gate_pre_push ;;
  *) echo "usage: $0 pre-commit|pre-push" >&2; exit 2 ;;
esac
