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

# pack_filters_refusal <dir> <commit>: silent and true when no .gitattributes file of the commit (in
# any folder) names a filter. Otherwise prints why the commit cannot be merged and returns 1.
#
# A fast-forward checks the new files out, and git runs the "smudge" program of every filter= the
# pack's .gitattributes names, taken from the user's own git settings (git-lfs installs one
# globally). What that program writes into the folder is not what check-pack-symlinks.sh judged, so
# such a commit cannot be checked. The names are the pack author's text: letters, digits and ._-
# only, at most five.
pack_filters_refusal() {
    local listing entry hash text found="" names
    if ! listing=$(git -C "$1" ls-tree -r "$2" 2>/dev/null); then
        printf '%s' "прочитать файлы .gitattributes нового коммита не удалось"
        return 1
    fi
    # Lower case: a case-insensitive file system checks out .GITATTRIBUTES as .gitattributes. The
    # object ids are lower-case hex already; a quoted path ends with a double quote.
    listing=$(printf '%s\n' "$listing" | tr '[:upper:]' '[:lower:]' | grep -E '(	|/)\.gitattributes"?$')
    while IFS= read -r entry; do
        case "$entry" in
            *" blob "*) ;;
            *) continue ;;
        esac
        hash="${entry#* blob }"
        hash="${hash%%	*}"
        if ! text=$(git -C "$1" cat-file blob "$hash" 2>/dev/null); then
            printf '%s' "прочитать файл .gitattributes нового коммита не удалось"
            return 1
        fi
        case "$text" in
            *filter=*) found="${found}${text}
" ;;
        esac
    done <<EOF
$listing
EOF
    [ -n "$found" ] || return 0
    names=$(printf '%s' "$found" | grep -o 'filter=[^[:space:]]*' | sed 's/^filter=//' \
        | LC_ALL=C tr -c 'A-Za-z0-9._\n-' '?' | sort -u | head -5 | paste -sd, -)
    printf '%s' "файл .gitattributes в новом коммите называет фильтр (filter=${names:-?}): при обновлении git запустил бы программу этого фильтра из ваших настроек git (например git-lfs), и то, что она запишет в папку, проверка ссылок не видит — такой коммит не проверить"
    return 1
}
