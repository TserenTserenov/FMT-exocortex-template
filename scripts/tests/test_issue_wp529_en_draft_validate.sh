#!/usr/bin/env bash
# WP-529 F288: validate-template.sh must judge the English edition by the same rules as the
# Russian one. That edition is built by replacing the template name with "IWE" in every file,
# the validator included, and it does not ship ONTOLOGY.md.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP_ROOT=$(mktemp -d)
trap 'rm -rf -- "$TMP_ROOT"' EXIT
# Split so that the replacement does not touch this test in the English edition.
RU_NAME="FMT-exocortex-""template"

pass_count=0
pass() { echo "  ✅ PASS: $*"; pass_count=$((pass_count + 1)); }
fail() { echo "  ❌ FAIL: $*" >&2; exit 1; }

# A small tree is enough: the checks under test print their own result lines.
new_tree() {
    local tree="$TMP_ROOT/$1"
    mkdir -p "$tree/setup" "$tree/memory" "$tree/.claude/skills/probe"
    cp "$ROOT/setup/validate-template.sh" "$tree/setup/"
    printf '%s\n' '{"files": [{"path": "README.md"}]}' > "$tree/update-manifest.json"
    printf '%s\n' '{{WORKSPACE_DIR}}' > "$tree/CLAUDE.md"
    printf '%s\n' "$tree"
}

make_english() {
    sed "s/$RU_NAME/IWE/g" "$1/setup/validate-template.sh" > "$1/setup/v.tmp"
    mv "$1/setup/v.tmp" "$1/setup/validate-template.sh"
}

validate() { bash "$1/setup/validate-template.sh" "$1" 2>&1 || true; }

paths_verdict() {
    local out
    out=$(validate "$1")
    printf '%s\n' "$out" | sed -n 's/^\[6\/6\].*\.\.\. *//p'
}

expect_paths() {
    local tree="$1" expected="$2" what="$3" got
    got=$(paths_verdict "$tree")
    [ "$got" = "$expected" ] || fail "$what: expected $expected, got '${got:-no result}'"
    pass "$what"
}

# shellcheck disable=SC2016  # the literal text of a skill, not to be expanded here
ALLOWED='bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/probe.sh"'

for edition in russian english; do
    tree=$(new_tree "$edition-allowed")
    printf '%s\n' "$ALLOWED" > "$tree/.claude/skills/probe/SKILL.md"
    [ "$edition" = russian ] || make_english "$tree"
    expect_paths "$tree" PASS "$edition: allowed path with \$IWE_SCRIPTS passes"

    tree=$(new_tree "$edition-bare")
    printf '%s\n' 'bash ~/IWE/scripts/probe.sh' > "$tree/.claude/skills/probe/SKILL.md"
    [ "$edition" = russian ] || make_english "$tree"
    expect_paths "$tree" FAIL "$edition: hardcoded path is rejected"

    # In the English edition this is a leftover the replacement missed.
    tree=$(new_tree "$edition-template")
    printf '%s\n' "cat ~/IWE/$RU_NAME/scripts/probe.sh" > "$tree/.claude/skills/probe/SKILL.md"
    [ "$edition" = russian ] || make_english "$tree"
    expect_paths "$tree" FAIL "$edition: path into the template folder is rejected"
done

demands_ontology() { validate "$1" | grep -q 'MISSING: ONTOLOGY.md'; }

tree=$(new_tree ontology-english)
printf '%s\n' '{' '  "description": "Manifest of files in the standalone English IWE distribution. Used by update.sh.",' \
    '  "files": []' '}' > "$tree/update-manifest.json"
if demands_ontology "$tree"; then fail "the English edition is asked for ONTOLOGY.md"; fi
pass "the English edition is not asked for ONTOLOGY.md"

# The manifest of new_tree does not list the file: deleting it there must not hide the loss.
tree=$(new_tree ontology-russian)
demands_ontology "$tree" || fail "a Russian tree without ONTOLOGY.md went unnoticed"
pass "a Russian tree without ONTOLOGY.md is reported"

tree=$(new_tree no-manifest)
rm "$tree/update-manifest.json"
demands_ontology "$tree" || fail "without a manifest ONTOLOGY.md must stay required"
pass "without a manifest ONTOLOGY.md stays required"

echo "WP-529 English edition validation: $pass_count checks passed"
