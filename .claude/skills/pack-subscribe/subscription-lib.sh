#!/bin/bash
# subscription-lib.sh — what makes a repository a subscribed pack, and whether a pack commit can be
# merged without running a program git takes from the user's settings (WP-529, 0.43 pre-cut).
#
# Sourced by .claude/hooks/pull-on-touch.sh and .claude/skills/pack-subscribe/update-pack.sh, so
# both paths that move a pack's working tree share one definition. Defines functions only.
# Portable: bash 3.2 (macOS) and Linux.

# is_subscribed_pack <repo-name> <dir> <subscriptions-file>: true for a pack connected by /pack-subscribe.
# Both marks live outside the pack's tracked files, so its author cannot remove them: the local git
# config key the skill has set on connect since its first version, or the pack's line in the user's
# subscriptions file (covers a copy whose local config was lost, e.g. a manual re-clone). An
# unreadable config counts as a pack: the checks then run, they are never skipped.
is_subscribed_pack() {
    local owner rc line
    owner=$(git -C "$2" config --local --get iwe.subscription.owner 2>/dev/null)
    rc=$?
    [ "$rc" -eq 0 ] && [ -n "$owner" ] && return 0
    [ "$rc" -le 1 ] || return 0
    [ -f "$3" ] || return 1
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            "- \`$1\`"*) return 0 ;;
        esac
    done < "$3"
    return 1
}

# pack_filters_refusal <dir> <commit>: silent and true when no attributes file of the commit (in any
# folder) gives a filter. Otherwise prints why the commit cannot be merged and returns 1.
#
# A fast-forward checks the new files out, and git runs the "smudge" program of every filter= the
# pack's attributes name, taken from the user's own git settings (git-lfs installs one globally).
# What that program writes into the folder is not what check-pack-symlinks.sh judged, so such a
# commit cannot be checked. An attributes file is any blob whose name, with format characters
# (zero-width marks, which HFS+ ignores) removed, NFKC-normalised and case-folded, is .gitattributes:
# the default macOS file systems open ".GITATTRIBUTES" and ".gitattributeſ" (long s) as that file.
# Only attributes count: comment lines and the pattern (first word) are skipped; a macro line
# ([attr]name filter=x) counts. The filter names are the pack author's text: letters, digits and ._-
# only, at most five. No python3, or git cannot list the commit: refused as well (cannot check).
pack_filters_refusal() {
    local names rc
    names=$(pack_filter_names "$1" "$2")
    rc=$?
    [ "$rc" -eq 0 ] && return 0
    if [ "$rc" -eq 1 ] && [ -n "$names" ]; then
        printf '%s' "файл атрибутов git (.gitattributes) в новом коммите называет фильтр (filter=${names}): при обновлении git запустил бы программу этого фильтра из ваших настроек git (например git-lfs), и то, что она запишет в папку, проверка ссылок не видит — такой коммит не проверить"
    else
        printf '%s' "прочитать файлы атрибутов git (.gitattributes) нового коммита не удалось (код ${rc}) — такой коммит не проверить"
    fi
    return 1
}

# pack_filter_names <dir> <commit>: exit 0 - no filter; 1 - the names on stdout; other - cannot read.
# (A function of its own: bash 3.2 misparses a here-document inside $(...).)
pack_filter_names() {
    python3 -I - "$1" "$2" 2>/dev/null <<'PY'
import subprocess, sys, unicodedata

repo, rev = sys.argv[1:]


def is_attributes_name(name):
    name = "".join(c for c in name if unicodedata.category(c) != "Cf")
    return unicodedata.normalize("NFKC", name).casefold() == ".gitattributes"


def git(*args):
    return subprocess.run(["git", "-C", repo, *args], capture_output=True, check=True).stdout


found = []
for entry in git("ls-tree", "-r", "-z", rev).split(b"\0"):
    if not entry:
        continue
    meta, _, path = entry.partition(b"\t")
    _mode, kind, oid = meta.split(b" ")
    if kind != b"blob" or not is_attributes_name(path.rsplit(b"/", 1)[-1].decode("utf-8", "replace")):
        continue
    for line in git("cat-file", "blob", oid.decode()).decode("utf-8", "replace").splitlines():
        words = line.split()
        if not words or words[0].startswith("#"):
            continue
        found += [w[len("filter="):] for w in words[1:] if w.startswith("filter=")]
if not found:
    sys.exit(0)
shown = sorted({"".join(c if c.isascii() and (c.isalnum() or c in "._-") else "?" for c in n) or "?" for n in found})
print(",".join(shown[:5]))
sys.exit(1)
PY
}
