#!/usr/bin/env bash
# find-en-release-commit.sh SOURCE_SHA EN_DRAFT_REF PUBLISHED_REF — print the commit of the
# published English repository that was built from the Russian commit SOURCE_SHA (WP-529 F288).
#
# translate-sync.yml records the full source commit in .translation-state.yaml of every en-draft
# commit and publishes the same tree without its two service files. The answer is therefore the
# commit in the history of PUBLISHED_REF whose tree equals such an en-draft tree. Both refs must
# be fetched into the current repository. Only the newest snapshot of SOURCE_SHA counts: an older one
# would silently leave out a correction made by hand. No match: exit 1 and nothing on stdout.
set -euo pipefail

SOURCE_SHA="${1:?usage: find-en-release-commit.sh SOURCE_SHA EN_DRAFT_REF PUBLISHED_REF}"
EN_DRAFT_REF="${2:?EN_DRAFT_REF is required}"
PUBLISHED_REF="${3:?PUBLISHED_REF is required}"
[[ "$SOURCE_SHA" =~ ^[0-9a-f]{40}$ ]] || { echo "SOURCE_SHA must be a full commit SHA: $SOURCE_SHA" >&2; exit 2; }

INDEX_DIR=$(mktemp -d)
trap 'rm -rf -- "$INDEX_DIR"' EXIT

published_tree() {
    local index="$INDEX_DIR/index"
    rm -f "$index"
    GIT_INDEX_FILE="$index" git read-tree "$1"
    GIT_INDEX_FILE="$index" git rm -q --cached -f --ignore-unmatch .translation-state.yaml badge-data.json
    GIT_INDEX_FILE="$index" git write-tree
}

while read -r commit; do
    state=$(git show "$commit:.translation-state.yaml" 2>/dev/null) || continue
    grep -qxE "last_synced_sha: ['\"]?${SOURCE_SHA}['\"]?" <<< "$state" || continue
    tree=$(published_tree "$commit")
    match=$(git log --first-parent --format='%T %H' "$PUBLISHED_REF" | awk -v tree="$tree" '$1 == tree && !found { found = $2 } END { print found }')
    if [ -z "$match" ]; then
        echo "en-draft $commit, the newest snapshot of $SOURCE_SHA, was not published: run translate-sync.yml on the release tag again" >&2
        exit 1
    fi
    echo "en-draft $commit, tree $tree, published $match" >&2
    printf '%s\n' "$match"
    exit 0
done < <(git log --first-parent --format=%H "$EN_DRAFT_REF")

echo "en-draft has no snapshot of $SOURCE_SHA: run translate-sync.yml on the release tag first" >&2
exit 1
