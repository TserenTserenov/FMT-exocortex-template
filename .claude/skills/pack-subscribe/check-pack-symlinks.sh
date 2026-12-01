#!/bin/bash
# check-pack-symlinks.sh — refuse a subscribed pack whose symbolic links lead outside it
# (WP-529 F1, red team of 0.43, finding 1).
#
# A foreign pack is cloned into the workspace and pulled at every session start; git keeps
# symbolic links on clone, so a file such as notes/tips.md -> ../../.env would expose the
# user's secrets under an innocent name. A pack has no reason to point outside its folder.
#
# Usage: check-pack-symlinks.sh <pack-folder>
# Exit:  0 - every link stays inside the folder;
#        1 - offending links, one line each on stdout: "<path in pack> -> <link text> (<reason>)";
#            a newline inside a name is printed as \n;
#        2 - usage error (no such folder).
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

[ "$#" -eq 1 ] && [ -d "$1" ] || {
  echo "usage: check-pack-symlinks.sh <pack-folder>" >&2
  exit 2
}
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

# printable <text>: sets SHOWN to the text with newlines spelled as \n.
printable() {
  SHOWN="${1//$'\n'/\\n}"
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
