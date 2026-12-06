#!/usr/bin/env bash
# Regression coverage (WP-529, 0.43.1): a 0.42.2 git-clone install updated to 0.43.0 kept the
# old setup/test-*.{sh,py} copies (moved to scripts/tests/ in 0.43, repo-only in 0.42.2), and
# `setup.sh --validate` failed check [1/5] on the author names inside them. A deprecated path
# is a leftover the update names with the command to remove it; check [1/5] skips it the same
# way it skips excluded_paths. A file that is not deprecated is still scanned.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TEST_ROOT=$(mktemp -d)
trap 'rm -rf -- "$TEST_ROOT"' EXIT
REPO="$TEST_ROOT/repo"
TOKEN="DS-ai""-systems"
LEFTOVER="setup/test-scheduler-interval-slack.sh"

fail=0
pass() { echo "  ✅ PASS: $*"; }
fail_test() { echo "  ❌ FAIL: $*" >&2; fail=1; }

git clone --quiet --no-hardlinks "$ROOT" "$REPO"
cp "$ROOT/setup/validate-template.sh" "$REPO/setup/validate-template.sh"
cp "$ROOT/update-manifest.json" "$REPO/update-manifest.json"

if ! jq -e --arg p "$LEFTOVER" '.deprecated_files[] | select(.path == $p)' "$REPO/update-manifest.json" >/dev/null; then
    fail_test "$LEFTOVER is not in deprecated_files of update-manifest.json"
fi

run_installed() { (cd "$REPO" && bash setup/validate-template.sh --mode=installed . 2>&1); }

# 1. a deprecated leftover with an author name does not fail check [1/5]
printf '#!/bin/bash\n# old copy: %s/strategist\n' "$TOKEN" > "$REPO/$LEFTOVER"
git -C "$REPO" add -- "$LEFTOVER"
out=$(run_installed)
if grep -qF '[1/5] Author-specific content... PASS' <<<"$out"; then
    pass "author name inside a deprecated leftover is not reported"
else
    fail_test "check [1/5] failed on a deprecated leftover: $(grep -F -A2 '[1/5]' <<<"$out")"
fi

# 2. the same text in a file that is not deprecated still fails
printf '#!/bin/bash\n# %s/strategist\n' "$TOKEN" > "$REPO/setup/leftover-probe-not-deprecated.sh"
git -C "$REPO" add -- setup/leftover-probe-not-deprecated.sh
out=$(run_installed)
if grep -qF '[1/5] Author-specific content... FAIL' <<<"$out"; then
    pass "the same text in a file that is not deprecated is still reported"
else
    fail_test "author content outside deprecated paths was not reported: $(grep -F '[1/5]' <<<"$out")"
fi

exit $fail
