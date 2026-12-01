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
# with their exact text, read with git ls-tree and git cat-file; then the same rules below judge it.
# Exit:  0 - every link stays inside the folder;
#        1 - offending links, one line each on stdout: "<path in pack> -> <link text> (<reason>)";
#            a newline inside a name is printed as \n;
#        2 - usage error (no such folder);
#        3 - --rev only: the revision cannot be judged (git error, a link text with a NUL byte, a
#            path git itself would refuse to check out, an entry that cannot be rebuilt); the
#            reason is on stderr. Callers treat it as a refusal.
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

# rebuild <repo> <revision> <folder>: recreates the tree of the revision inside the empty folder.
# Every entry is created only under a real folder this function made and only where nothing exists
# yet, so a crafted tree (".." in a path, a duplicate name, a path below a link) cannot write
# outside the folder; any such entry stops the check instead.
rebuild() {
  local repo="$1" rev="$2" dest="$3" list entry meta path parent hash text size
  list="$dest.list"
  git -C "$repo" ls-tree -r -t -z --full-tree "$rev^{commit}" > "$list" 2>/dev/null \
    || cannot "git ls-tree failed for $rev"
  while IFS= read -r -d '' entry; do
    meta="${entry%%$'\t'*}"
    path="${entry#*$'\t'}"
    [ "$meta" != "$entry" ] || cannot "unreadable tree entry"
    hash="${meta##* }"
    case "/$path/" in
      *//* | */./* | */../* | */[.][gG][iI][tT]/*) printable "$path"; cannot "path git refuses to check out: $SHOWN" ;;
    esac
    parent="$dest"
    case "$path" in
      */*) parent="$dest/${path%/*}" ;;
    esac
    { [ -d "$parent" ] && [ ! -L "$parent" ]; } || { printable "$path"; cannot "entry outside a folder: $SHOWN"; }
    { [ ! -e "$dest/$path" ] && [ ! -L "$dest/$path" ]; } || { printable "$path"; cannot "duplicate entry: $SHOWN"; }
    case "$meta" in
      "040000 tree "* | "160000 commit "*) mkdir -- "$dest/$path" || cannot "mkdir failed" ;;
      "120000 blob "*)
        size=$(git -C "$repo" cat-file -s "$hash" 2>/dev/null) || cannot "git cat-file failed"
        # The trailing x keeps trailing newlines of the link text.
        text=$(git -C "$repo" cat-file blob "$hash" 2>/dev/null && printf x) || cannot "git cat-file failed"
        text="${text%x}"
        # Bash drops NUL bytes while git would cut the link at the first one: refuse to guess.
        [ "$(printf '%s' "$text" | wc -c | tr -d ' ')" = "$size" ] || { printable "$path"; cannot "link text with a NUL byte: $SHOWN"; }
        ln -s -- "$text" "$dest/$path" 2>/dev/null || { printable "$path"; cannot "link cannot be rebuilt: $SHOWN"; }
        ;;
      "100"???" blob "*) : > "$dest/$path" || cannot "file cannot be created" ;;
      *) printable "$path"; cannot "unknown entry type ($meta): $SHOWN" ;;
    esac
  done < "$list"
  rm -f -- "$list"
}

# printable <text>: sets SHOWN to the text with newlines spelled as \n.
printable() {
  SHOWN="${1//$'\n'/\\n}"
}

if [ "${1:-}" = --rev ]; then
  [ "$#" -eq 3 ] && [ -d "$2" ] && [ -n "$3" ] || usage
  case "$3" in -*) usage ;; esac
  repo_dir=$(cd -P -- "$2" && pwd) || usage
  MIRROR_BASE=$(mktemp -d "${TMPDIR:-/tmp}/pack-rev.XXXXXX") || cannot "no temporary folder"
  # rm -rf does not follow the rebuilt links, so cleanup never touches their targets.
  trap 'rm -rf -- "$MIRROR_BASE"' EXIT
  # The folder carries the pack's name: a link that leaves the pack and comes back by name
  # ("../PACK-x/a.md") is judged exactly as in the real folder.
  mkdir -- "$MIRROR_BASE/${repo_dir##*/}" || cannot "no temporary folder"
  rebuild "$repo_dir" "$3" "$MIRROR_BASE/${repo_dir##*/}"
  set -- "$MIRROR_BASE/${repo_dir##*/}"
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
