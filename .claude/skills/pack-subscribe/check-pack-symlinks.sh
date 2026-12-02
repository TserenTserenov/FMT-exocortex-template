#!/bin/bash
# check-pack-symlinks.sh — refuse a subscribed pack whose symbolic links lead outside it
# (WP-529 F1, red team of 0.43, finding 1).
#
# A foreign pack is cloned into the workspace and pulled at every session start; git keeps
# symbolic links on clone, so a file such as notes/tips.md -> ../../.env would expose the
# user's secrets under an innocent name. A pack has no reason to point outside its folder.
#
# Usage: check-pack-symlinks.sh <pack-folder>
#        check-pack-symlinks.sh --rev <pack-folder> <revision>
# The second form judges a commit before it reaches the working tree (WP-529 F3: the pull-on-touch
# hook checks the fetched commit of a subscribed pack before fast-forwarding to it). The tree of the
# revision is rebuilt in a temporary folder named like the pack: folders, empty files and the links
# with their exact text, read with git ls-tree and git cat-file; then the same rules below judge
# it. Nothing is ever written outside that temporary folder (see rebuild). The folder sits alone in
# its own parent (tree/), so a pack of any name fits (a pack named "work" once collided with the
# listing's folder and was never judged), and it is removed also when a caller's time limit stops
# the check (SIGTERM, SIGINT, SIGHUP).
# Exit:  0 - every link stays inside the folder;
#        1 - offending links, one line each on stdout: "<path in pack> -> <link text> (<reason>)";
#            a newline inside a name is printed as \n;
#        2 - usage error (no such folder);
#        3 - --rev only: the revision cannot be judged (git error, a link text with a NUL byte, an
#            entry name git itself would refuse to check out — "/" inside, "", ".", "..", ".git" —,
#            a duplicate name, an entry that cannot be rebuilt); the reason is on stderr. Callers
#            treat it as a refusal.
# A link is refused when its text is absolute, when the text leads outside the folder, or when
# following it on disk hop by hop (links inside the path included) ends outside the folder,
# takes more than HOP_LIMIT hops (a loop), or cannot be judged: a ".." below a missing part
# or below a dangling link would mean something else once the folder is moved (the connect
# step checks in a temporary folder), so it is refused. Nothing is changed or deleted.
# Portable: bash 3.2 (macOS) and Linux; links are read one hop at a time with plain
# readlink and cd -P, no realpath and no python. The script changes its own working folder
# while resolving (cheaper than a subshell per hop); every path it handles is absolute.

set -uo pipefail
CDPATH=''

HOP_LIMIT=64

usage() {
  echo "usage: check-pack-symlinks.sh <pack-folder> | --rev <pack-folder> <revision>" >&2
  exit 2
}

# cannot <reason>: the revision cannot be judged.
cannot() {
  echo "check-pack-symlinks.sh: cannot judge the revision: $1" >&2
  exit 3
}

# rebuild <repo> <tree>: recreates the tree inside $MIRROR_ROOT from one recursive listing.
# git ls-tree -r -t prints a folder right before its content, so a stack of the folders this
# function created tells each entry's parent and its own name. An entry whose own name holds "/"
# (git fsck: fullPathname; fetch accepts it by default) would otherwise pass for a deeper path and
# could lead below a rebuilt link and outside the rebuild (red team of #1738); it stops the check,
# as do "", ".", ".." and ".git". The one exception cannot escape: a name like "x/y" that follows
# the still open folder "x" is placed into that folder, inside the rebuild. Writes go only to
# "<folder made here>/<one name>" where nothing exists yet, after the folder's real location
# (cd -P) is checked to be exactly its place in the rebuild; files are created with noclobber, so
# a link at that name is never written through.
rebuild() {
  local repo="$1" tree="$2" entry meta path parent name hash text size n=0 top
  local open=()
  git -C "$repo" ls-tree -r -t -z "$tree" >| "$LIST" 2>/dev/null || cannot "git ls-tree failed for $tree"
  while IFS= read -r -d '' entry; do
    meta="${entry%%$'\t'*}"
    path="${entry#*$'\t'}"
    [ "$meta" != "$entry" ] || cannot "unreadable tree entry"
    printable "$path"
    parent=""
    while [ "$n" -gt 0 ]; do
      top="${open[$((n - 1))]}"
      case "$path" in
        "$top"/*) parent="$top"; break ;;
      esac
      n=$((n - 1))
    done
    name="${path#"$parent"/}"
    [ -n "$parent" ] || name="$path"
    case "$name" in
      '' | . | .. | */* | [.][gG][iI][tT]) cannot "entry name git refuses to check out: $SHOWN" ;;
    esac
    { cd -P -- "$MIRROR_ROOT${parent:+/$parent}" 2>/dev/null && [ "$PWD" = "$MIRROR_ROOT${parent:+/$parent}" ]; } \
      || cannot "folder outside the rebuild: $SHOWN"
    path="$MIRROR_ROOT/$path"
    { [ ! -e "$path" ] && [ ! -L "$path" ]; } || cannot "duplicate entry: $SHOWN"
    hash="${meta##* }"
    case "$meta" in
      "040000 tree "*)
        mkdir -- "$path" || cannot "mkdir failed: $SHOWN"
        open[n]="${path#"$MIRROR_ROOT"/}"
        n=$((n + 1))
        ;;
      "160000 commit "*) mkdir -- "$path" || cannot "mkdir failed: $SHOWN" ;;
      "120000 blob "*)
        size=$(git -C "$repo" cat-file -s "$hash" 2>/dev/null) || cannot "git cat-file failed"
        # The trailing x keeps trailing newlines of the link text.
        text=$(git -C "$repo" cat-file blob "$hash" 2>/dev/null && printf x) || cannot "git cat-file failed"
        text="${text%x}"
        # Bash drops NUL bytes while git would cut the link at the first one: refuse to guess.
        [ "$(printf '%s' "$text" | wc -c | tr -d ' ')" = "$size" ] || cannot "link text with a NUL byte: $SHOWN"
        ln -s -- "$text" "$path" 2>/dev/null || cannot "link cannot be rebuilt: $SHOWN"
        ;;
      "100"???" blob "*) { : > "$path"; } 2>/dev/null || cannot "file cannot be created: $SHOWN" ;;
      *) cannot "unknown entry type ($meta): $SHOWN" ;;
    esac
  done < "$LIST"
}

# printable <text>: sets SHOWN to the text with newlines spelled as \n.
printable() {
  SHOWN="${1//$'\n'/\\n}"
}

if [ "${1:-}" = --rev ]; then
  [ "$#" -eq 3 ] && [ -d "$2" ] && [ -n "$3" ] || usage
  case "$3" in -*) usage ;; esac
  repo_dir=$(cd -P -- "$2" && pwd) || usage
  MIRROR_BASE=""
  # rm -rf does not follow the rebuilt links, so cleanup never touches their targets. A signal
  # (a caller's `timeout`) exits through the EXIT trap, so the folder goes then as well. GNU timeout
  # signals this shell and then its whole process group: the cleanup ignores those signals (and
  # rm inherits that), or the second one stops it half way and the folder stays (red team of #1738).
  # shellcheck disable=SC2329 # invoked by the EXIT trap below
  remove_mirror() {
    trap '' HUP INT TERM
    [ -z "$MIRROR_BASE" ] || rm -rf -- "$MIRROR_BASE"
  }
  trap remove_mirror EXIT
  # The first stop signal ignores the next ones at once: one arriving between this `exit` and the
  # first line of remove_mirror would otherwise run `exit 3` again inside the cleanup.
  trap 'trap "" HUP INT TERM; exit 3' HUP INT TERM
  MIRROR_BASE=$(mktemp -d "${TMPDIR:-/tmp}/pack-rev.XXXXXX") || cannot "no temporary folder"
  # The folder carries the pack's name: a link that leaves the pack and comes back by name
  # ("../PACK-x/a.md") is judged exactly as in the real folder.
  mkdir -- "$MIRROR_BASE/tree" "$MIRROR_BASE/tree/${repo_dir##*/}" || cannot "no temporary folder"
  MIRROR_ROOT=$(cd -P -- "$MIRROR_BASE/tree/${repo_dir##*/}" && pwd) || cannot "no temporary folder"
  # The listing file lives beside the rebuild's parent, never inside it.
  LIST="$MIRROR_BASE/entries"
  root_tree=$(git -C "$repo_dir" rev-parse --verify --quiet "$3^{tree}" 2>/dev/null) \
    || cannot "unknown revision $3"
  set -C
  rebuild "$repo_dir" "$root_tree"
  set +C
  set -- "$MIRROR_ROOT"
fi
[ "$#" -eq 1 ] && [ -d "$1" ] || usage
cd -P -- "$1" || exit 2
ROOT=$PWD

# normalize <absolute path>: sets NORM to the path without ".", ".." and repeated "/" (text only).
normalize() {
  local rest="$1/" part
  NORM=""
  while [ -n "$rest" ]; do
    part="${rest%%/*}"
    rest="${rest#*/}"
    case "$part" in
      '' | .) ;;
      ..) NORM="${NORM%/*}" ;;
      *) NORM="$NORM/$part" ;;
    esac
  done
  [ -n "$NORM" ] || NORM=/
}

# inside <absolute path>: the path is the pack folder or lies under it.
inside() {
  case "$1/" in
    "$ROOT"/*) return 0 ;;
  esac
  return 1
}

# on_disk <absolute path>: sets ONDISK to the path with its longest existing part resolved on
# disk; the missing rest is kept as text. Returns 1 when the path cannot be judged: the rest
# holds "..", or it hangs below a dangling link or a file.
on_disk() {
  local prefix="$1" rest=""
  while [ "$prefix" != / ] && [ ! -e "$prefix" ] && [ ! -L "$prefix" ]; do
    rest="/${prefix##*/}$rest"
    prefix="${prefix%/*}"
    [ -n "$prefix" ] || prefix=/
  done
  case "$rest/" in
    */../*) return 1 ;;
  esac
  if [ -d "$prefix" ] && { [ -n "$rest" ] || [ ! -L "$prefix" ]; }; then
    cd -P -- "$prefix" 2>/dev/null || return 1
    ONDISK="${PWD%/}$rest"
  else
    [ -z "$rest" ] || return 1
    cd -P -- "${prefix%/*}/" 2>/dev/null || return 1
    ONDISK="${PWD%/}/${prefix##*/}"
  fi
}

# physical_end <absolute link path> <its text>: follows the link on disk hop by hop; returns 1
# when a hop leaves the folder, cannot be judged, or the hop limit is exceeded.
physical_end() {
  local path="$1" text="$2" hops=0
  while :; do
    hops=$((hops + 1))
    [ "$hops" -le "$HOP_LIMIT" ] || return 1
    case "$text" in
      /*) path="$text" ;;
      *) path="${path%/*}/$text" ;;
    esac
    on_disk "$path" || return 1
    path=$ONDISK
    inside "$path" || return 1
    [ -L "$path" ] || return 0
    text=$(readlink -- "$path") || return 1
  done
}

bad=0
while IFS= read -r -d '' link; do
  text=$(readlink -- "$link") || text="?"
  reason=""
  case "$text" in
    /*) reason="absolute target" ;;
    *)
      normalize "${link%/*}/$text"
      if ! inside "$NORM"; then
        reason="target outside the pack"
      elif ! physical_end "$link" "$text"; then
        reason="leads outside the pack or loops"
      fi
      ;;
  esac
  if [ -n "$reason" ]; then
    printable "${link#"$ROOT"/}"
    name=$SHOWN
    printable "$text"
    printf '%s -> %s (%s)\n' "$name" "$SHOWN" "$reason"
    bad=1
  fi
done < <(find "$ROOT" -path "$ROOT/.git" -prune -o -type l -print0)

exit "$bad"
