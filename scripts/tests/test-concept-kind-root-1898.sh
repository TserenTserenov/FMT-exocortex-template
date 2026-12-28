#!/usr/bin/env bash
# Regression for issue #1898: concept-kind.py looked for the concept-kinds registry
# inside the template clone (parent of scripts/) and ignored IWE_ROOT, so a workspace
# whose Pack sits next to the clone was never found. It now resolves the workspace like
# artifactor.resolve_iwe_root(): IWE_ROOT, IWE_WORKSPACE, then the clone's layout.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
PY=$(bash "$ROOT/scripts/lib/find-python3.sh" 2>/dev/null) || PY=""
if [ -z "$PY" ] || ! "$PY" -c 'import yaml' 2>/dev/null; then
    echo "  SKIP: needs Python with PyYAML"
    exit 0
fi

fail=0
pass() { echo "  ✅ PASS: $*"; }
fail_test() { echo "  ❌ FAIL: $*" >&2; fail=1; }

# Workspace with a template clone and a Pack next to it, as setup.sh lays them out.
WS="$TMP/ws"
mkdir -p "$WS/FMT-exocortex-template/scripts" "$WS/PACK-digital-platform/pack/digital-platform"
cp "$ROOT/scripts/concept-kind.py" "$WS/FMT-exocortex-template/scripts/"
printf '{}\n' > "$WS/FMT-exocortex-template/update-manifest.json"
printf '%s\n' 'kinds:' '  - id: system' '    name: система' '    test: можно отключить от питания' \
    'terms:' '  - {term: сервер, kind: system, stems: [сервер], status: pilot, basis: "test"}' \
    > "$WS/PACK-digital-platform/pack/digital-platform/concept-kinds-registry.yaml"

lookup() { # extra env assignments as arguments
    out=$(env -u CONCEPT_KINDS_REGISTRY -u IWE_ROOT -u IWE_WORKSPACE "$@" \
        CONCEPT_KIND_LOG="$TMP/log" "$PY" "$WS/FMT-exocortex-template/scripts/concept-kind.py" \
        --agent test lookup сервер 2>&1)
    rc=$?
}

# 1. No variables: the clone is recognised by update-manifest.json, the Pack found one level up.
lookup
case "$rc:$out" in
    0:*система*|0:*system*) pass "clone layout: registry found next to the clone" ;;
    *) fail_test "clone layout: expected the word to resolve, got $rc: $out" ;;
esac

# 2. IWE_ROOT wins over the layout: an empty workspace has no registry.
mkdir -p "$TMP/empty"
lookup IWE_ROOT="$TMP/empty"
case "$rc:$out" in
    0:*система*|0:*system*) fail_test "IWE_ROOT ignored: registry still read next to the clone ($out)" ;;
    *) pass "IWE_ROOT wins over the clone layout (rc $rc)" ;;
esac

# 3. IWE_WORKSPACE is used when IWE_ROOT is unset.
lookup IWE_WORKSPACE="$WS"
case "$rc:$out" in
    0:*система*|0:*system*) pass "IWE_WORKSPACE: registry found" ;;
    *) fail_test "IWE_WORKSPACE: expected the word to resolve, got $rc: $out" ;;
esac

exit "$fail"
