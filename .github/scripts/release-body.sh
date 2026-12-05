#!/usr/bin/env bash
# release-body.sh VERSION OUT [REPO_SLUG] — write the GitHub release page text for VERSION to OUT.
#
# Source, first found:
#   1. docs/releases/<VERSION>/README.md — the description for people, when the release has one;
#   2. docs/releases/<X.Y>/README.md — the same for an X.Y.0 release;
#   3. the "## [VERSION]" section of CHANGELOG.md;
#   4. a one-line pointer to CHANGELOG.md.
# GitHub refuses a release body longer than 125000 characters (0.43.0: 145717, the tag was already
# pushed and the page had to be made by hand). A longer text is cut at the last line that fits in
# RELEASE_BODY_LIMIT characters (default 120000) and ends with a link to the full section at the tag.
# Run it before the tag is created, so a failure here leaves no tag without a page.
set -euo pipefail

VERSION="${1:?usage: release-body.sh VERSION OUT [REPO_SLUG]}"
OUT="${2:?usage: release-body.sh VERSION OUT [REPO_SLUG]}"
REPO_SLUG="${3:-${GITHUB_REPOSITORY:-TserenTserenov/FMT-exocortex-template}}"
LIMIT="${RELEASE_BODY_LIMIT:-120000}"
MINOR="${VERSION%.*}"

source_file=""
if [ -s "docs/releases/$VERSION/README.md" ]; then
    source_file="docs/releases/$VERSION/README.md"
elif [ "${VERSION##*.}" = 0 ] && [ -s "docs/releases/$MINOR/README.md" ]; then
    source_file="docs/releases/$MINOR/README.md"
fi

if [ -n "$source_file" ]; then
    cp "$source_file" "$OUT"
    echo "release body: $source_file"
else
    awk -v v="$VERSION" '
        index($0, "## [" v "]") == 1 { found = 1; next }
        found && /^## \[/ { exit }
        found { print }
    ' CHANGELOG.md > "$OUT"
    if grep -q '[^[:space:]]' "$OUT"; then
        echo "release body: CHANGELOG.md section [$VERSION]"
    else
        printf 'Release %s — see CHANGELOG.md for details.\n' "$VERSION" > "$OUT"
        echo "release body: no CHANGELOG.md section [$VERSION], pointer only"
    fi
fi

python3 - "$OUT" "$LIMIT" "$VERSION" "$REPO_SLUG" <<'PY'
import sys

path, limit, version, slug = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4]
text = open(path, encoding="utf-8").read()
if len(text) <= limit:
    sys.exit(0)
note = (f"\n\n---\n\nСписок изменений длиннее, чем помещается на странице выпуска. Полный раздел "
        f"[{version}] — в CHANGELOG.md по метке: "
        f"https://github.com/{slug}/blob/v{version}/CHANGELOG.md\n")
room = limit - len(note)
cut = text.rfind("\n", 0, room)
kept = text[: cut if cut > 0 else room].rstrip("\n")
with open(path, "w", encoding="utf-8") as fh:
    fh.write(kept + note)
print(f"release body: {len(text)} characters, cut to {len(kept) + len(note)} (limit {limit})")
PY
