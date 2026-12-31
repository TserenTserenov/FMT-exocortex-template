#!/usr/bin/env bash
# test-en-release-scripts.sh — find-en-release-commit.sh and check-en-distribution.py on a
# synthetic repository with a Russian branch, en-draft and the published history (WP-529 F288).
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT
fail=0
pass() { echo "PASS: $*"; }
bad() { echo "FAIL: $*" >&2; fail=1; }

R="$TMP/repo"
git init -q -b main "$R"
git -C "$R" config user.email t@test.local
git -C "$R" config user.name t
cd "$R"
commit() { git add -A . && git commit -q --allow-empty -m "$1" && git rev-parse HEAD; }

write_manifest() {
    python3 - <<'PY'
import hashlib, json, subprocess
from pathlib import Path
service = {"update-manifest.json", ".translation-state.yaml", "badge-data.json"}
subprocess.run(["git", "add", "-A", "."], check=True)
names = [n for n in subprocess.check_output(["git", "ls-files"], text=True).split() if n not in service and Path(n).exists()]
files = [{"path": n, "sha256": hashlib.sha256(Path(n).read_bytes()).hexdigest()} for n in names]
Path("update-manifest.json").write_text(json.dumps({"version": "1.0.0", "files": files}))
PY
}

long_text() { python3 -c "print('$1 ' * 80)"; }

# Russian tree: one document, one program with a copy.
mkdir -p docs scripts seed
long_text source > scripts/tool.sh; cp scripts/tool.sh seed/tool.sh
echo text > docs/guide.md
printf 'categories:\n  D:\n    files:\n      - docs/\n' > translation-manifest.yaml
RELEASE=$(commit release)
echo later >> docs/guide.md
LATER=$(commit later)

# en-draft: a snapshot of the release, then a snapshot of the later commit.
git checkout -q --orphan en-draft; git rm -rq --cached . ; rm -rf docs scripts seed translation-manifest.yaml
snapshot() {
    printf 'last_synced_sha: %s\n' "$1" > .translation-state.yaml
    echo '{}' > badge-data.json
    write_manifest
    commit "snapshot of $1"
}
mkdir -p docs scripts seed
long_text english > scripts/tool.sh; cp scripts/tool.sh seed/tool.sh
echo "text of the release" > docs/guide.md
DRAFT_RELEASE=$(snapshot "$RELEASE")
echo "later text" > docs/guide.md
DRAFT_LATER=$(snapshot "$LATER")
echo "corrected by hand" > docs/guide.md
DRAFT_CORRECTED=$(snapshot "$LATER")

publish() {
    git checkout -q --detach "$1"
    git rm -q --cached .translation-state.yaml badge-data.json
    local tree parent=()
    tree=$(git write-tree)
    git rev-parse -q --verify published > /dev/null && parent=(-p published)
    git update-ref refs/heads/published "$(git commit-tree "$tree" ${parent[@]+"${parent[@]}"} -m update)"
    git reset -q "$1"
}
find_commit() { bash "$DIR/find-en-release-commit.sh" "$1" en-draft published 2> "$TMP/err"; }

publish "$DRAFT_RELEASE"
EXPECTED=$(git rev-parse published)
if find_commit "$LATER" > "$TMP/out"; then bad "an unpublished snapshot was accepted"
elif [ ! -s "$TMP/out" ] && grep -q 'was not published' "$TMP/err"; then pass "an unpublished snapshot is refused"
else bad "an unpublished snapshot is refused for another reason: $(cat "$TMP/err")"; fi

publish "$DRAFT_LATER"
if [ "$(find_commit "$RELEASE")" = "$EXPECTED" ]; then pass "the commit of the release is found behind newer ones"
else bad "wrong commit for the release: $(cat "$TMP/err")"; fi
if find_commit "$LATER" > /dev/null; then bad "a correction left out of the publication went unnoticed"
elif grep -q "$DRAFT_CORRECTED.*was not published" "$TMP/err"; then pass "a correction left out of the publication is refused"
else bad "a correction is refused for another reason: $(cat "$TMP/err")"; fi
if find_commit 0000000000000000000000000000000000000000 > /dev/null; then bad "an unknown source was accepted"
elif grep -q 'has no snapshot' "$TMP/err"; then pass "an untranslated source is refused"
else bad "an untranslated source is refused for another reason"; fi

git worktree add -q --detach "$TMP/ru" "$RELEASE"
git worktree add -q --detach "$TMP/en" "$EXPECTED"
check() { python3 "$DIR/check-en-distribution.py" "$TMP/ru" "$TMP/en" > "$TMP/out" 2>&1; }
expect_problem() {
    if check; then bad "$2: accepted"
    elif [ "$(grep -c '^FAIL' "$TMP/out")" = 1 ] && grep -qF "$1" "$TMP/out"; then pass "$2"
    else bad "$2: $(cat "$TMP/out")"; fi
    git -C "$TMP/en" reset -q --hard
}
if check; then pass "a sound tree is accepted"; else bad "a sound tree: $(cat "$TMP/out")"; fi

echo changed >> "$TMP/en/docs/guide.md"
expect_problem "checksum differs from the manifest: docs/guide.md" "a file changed after the manifest is reported"
echo x > "$TMP/en/scripts/extra.sh"; git -C "$TMP/en" add scripts/extra.sh
expect_problem "file is not in the manifest: scripts/extra.sh" "a file outside the manifest is reported"
git -C "$TMP/en" rm -q docs/guide.md
expect_problem "manifest names a missing file: docs/guide.md" "a missing file is reported"
echo old > "$TMP/en/docs/old.md"; (cd "$TMP/en" && write_manifest)
expect_problem "no Russian source: docs/old.md" "a document without a source is reported"
long_text other > "$TMP/en/seed/tool.sh"; (cd "$TMP/en" && write_manifest)
expect_problem "copies of one file differ: scripts/tool.sh, seed/tool.sh" "copies that drifted apart are reported"

exit "$fail"
