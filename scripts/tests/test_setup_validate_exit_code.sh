#!/usr/bin/env bash
# WP-529 (red-team v0.43.1): `setup.sh --validate` printed «Валидация пройдена»
# and exited 0 when the nested setup/validate-template.sh failed, because the
# exit status was taken from the `| sed` that indents its output. The nested
# validator is replaced here by a stub so both outcomes are deterministic.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

# make_install DIR RC — a minimal installed template whose nested validator exits RC.
make_install() {
    local dir=$1 rc=$2
    mkdir -p "$dir/tpl/memory" "$dir/tpl/setup" "$dir/tpl/extensions"
    cp "$ROOT/setup.sh" "$dir/tpl/setup.sh"
    for f in CLAUDE.md memory/MEMORY.md memory/protocol-open.md memory/protocol-close.md \
             memory/protocol-work.md memory/navigation.md memory/roles.md params.yaml.example; do
        : > "$dir/tpl/$f"
    done
    printf 'GITHUB_USER=validate-test\nWORKSPACE_DIR=%s\n' "$dir" > "$dir/.exocortex.env"
    printf '#!/bin/bash\necho "stub validator rc=%s"\nexit %s\n' "$rc" "$rc" \
        > "$dir/tpl/setup/validate-template.sh"
}

run_validate() {  # $1 = install dir; prints output, returns setup.sh exit code
    env -u IWE_ENV_PATH -u WORKSPACE_DIR bash "$1/tpl/setup.sh" --validate 2>&1
}

# 1. Nested validator fails -> non-zero exit, no success line, failure reported.
make_install "$TMP/bad" 1
rc=0
out=$(run_validate "$TMP/bad") || rc=$?
grep -q 'stub validator rc=1' <<<"$out" || fail "case 1: stub validator did not run: $out"
[ "$rc" -ne 0 ] || fail "case 1: expected non-zero exit, got 0: $out"
if grep -q 'Валидация пройдена' <<<"$out"; then fail "case 1: reported success: $out"; fi
grep -q 'Найдено ошибок: 1' <<<"$out" || fail "case 1: no error count: $out"

# 2. Nested validator passes -> exit 0 and the success line.
make_install "$TMP/good" 0
rc=0
out=$(run_validate "$TMP/good") || rc=$?
[ "$rc" -eq 0 ] || fail "case 2: expected exit 0, got $rc: $out"
grep -q 'Валидация пройдена' <<<"$out" || fail "case 2: no success line: $out"

echo "PASS: setup.sh --validate exit code follows the nested validator"
