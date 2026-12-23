#!/usr/bin/env bash
# Regression for issue #1855 item 4: `artifactor.py --check-registry` without a result
# JSON fell through to the classifier and answered INSUFFICIENT_INPUT (exit 1).
# Without a JSON it is a status query: no-pack (exit 0) when the Pack is absent,
# ready (exit 0) when the registry loads, REGISTRY_BLOCK (exit 4) when the Pack
# is present but the registry does not load.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
SCRIPT="$ROOT/scripts/artifactor.py"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# The same Python finder as create-wp.sh uses: the ready case needs PyYAML.
PY=$(bash "$ROOT/scripts/lib/find-python3.sh" 2>/dev/null) || PY=""

fail=0
pass() { echo "  ✅ PASS: $*"; }
fail_test() { echo "  ❌ FAIL: $*" >&2; fail=1; }

run() { # $1 = IWE_ROOT; extra arguments follow
    local root=$1; shift
    out=$(env -u CONCEPT_KINDS_REGISTRY IWE_ROOT="$root" "${PY:-python3}" "$SCRIPT" --check-registry "$@" 2>/dev/null)
    rc=$?
}

# --- 1. No Pack: no-pack, exit 0 (the same verdict create-wp.sh relies on).
run "$TMP/no-pack-here"
if [ "$rc" -eq 0 ]; then pass "no JSON, Pack absent: exit 0"; else fail_test "no JSON, Pack absent: expected exit 0, got $rc ($out)"; fi
case "$out" in
    "REGISTRY_OK no-pack "*) pass "no JSON, Pack absent: REGISTRY_OK no-pack" ;;
    *) fail_test "no JSON, Pack absent: expected 'REGISTRY_OK no-pack', got: $out" ;;
esac

# --- 2. Only flags, no JSON: still a status query, not a classifier input.
run "$TMP/no-pack-here" --title "Реестр понятий"
case "$rc:$out" in
    "0:REGISTRY_OK no-pack "*) pass "flags without JSON: REGISTRY_OK no-pack" ;;
    *) fail_test "flags without JSON: expected 0/no-pack, got $rc: $out" ;;
esac

# --- 3. Pack present, registry missing: fail-closed, as the real check does.
mkdir -p "$TMP/pack-no-registry/PACK-digital-platform/pack/digital-platform"
run "$TMP/pack-no-registry"
case "$rc:$out" in
    "4:REGISTRY_BLOCK"*) pass "no JSON, registry missing: REGISTRY_BLOCK exit 4" ;;
    *) fail_test "no JSON, registry missing: expected 4/REGISTRY_BLOCK, got $rc: $out" ;;
esac
# issue #1898: the refusal names the cause and the way out, not a bare FileNotFoundError.
case "$out" in
    *"копия PACK-digital-platform устарела или неполная"*"--registry-waiver"*) pass "registry missing: refusal names stale Pack copy and the waiver" ;;
    *) fail_test "registry missing: expected stale-copy explanation, got: $out" ;;
esac
case "$out" in
    *FileNotFoundError*) fail_test "registry missing: bare FileNotFoundError leaked: $out" ;;
    *) pass "registry missing: no bare FileNotFoundError" ;;
esac
# The same refusal on the real check with a result JSON (create-wp.sh path).
printf '%s\n' '{"artifact": "Платформа обучения", "result_type": "system"}' > "$TMP/result-1898.json"
run "$TMP/pack-no-registry" "$TMP/result-1898.json"
case "$rc:$out" in
    "4:"*"устарела или неполная"*) pass "with JSON, registry missing: exit 4 with stale-copy explanation" ;;
    *) fail_test "with JSON, registry missing: expected 4 with explanation, got $rc: $out" ;;
esac

# --- 4. Pack with a loadable registry stub: ready, exit 0 (needs PyYAML).
if [ -n "$PY" ]; then
    REG="$TMP/pack-ok/PACK-digital-platform/pack/digital-platform/concept-kinds-registry.yaml"
    mkdir -p "$(dirname "$REG")"
    printf '%s\n' 'kinds:' '  - id: system' '    name: система' 'terms: []' > "$REG"
    run "$TMP/pack-ok"
    case "$rc:$out" in
        "0:REGISTRY_OK ready "*) pass "no JSON, registry loads: REGISTRY_OK ready" ;;
        *) fail_test "no JSON, registry loads: expected 0/ready, got $rc: $out" ;;
    esac
else
    echo "  SKIP: ready case needs PyYAML"
fi

# --- 5. The JSON path is unchanged.
RESULT="$TMP/result.json"
printf '%s\n' '{"artifact": "Платформа обучения", "result_type": "system"}' > "$RESULT"
run "$TMP/no-pack-here" "$RESULT"
case "$rc:$out" in
    "0:REGISTRY_OK no-pack "*) pass "with JSON, Pack absent: unchanged no-pack" ;;
    *) fail_test "with JSON, Pack absent: expected 0/no-pack, got $rc: $out" ;;
esac

exit "$fail"
