#!/usr/bin/env bash
# setup.sh step 4c: without a previously issued ict_ token every tier gets the
# browser sign-in; an already issued token is still honoured for T3/T4 (WP-262).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
command -v jq >/dev/null 2>&1 || { echo "SKIP: jq not installed"; exit 0; }

sed -n '/^# === 4c\. /,/^# === 4d\. /p' "$ROOT/setup.sh" > "$TMP/step4c.sh"
grep -q 'install_workspace_instruction' "$TMP/step4c.sh" || { echo "FAIL: step 4c not found"; exit 1; }

printf '%s\n' '{"mcpServers":{"iwe-knowledge":{"type":"http","url":"https://mcp.aisystant.com/mcp","headers":{"X-IWE-Method-Library":"direct"}},"method-library":{"type":"http","url":"https://open.aisystant.com/mcp"},"other":{"type":"http","url":"https://example.invalid"}}}' > "$TMP/template.mcp.json"

FAILED=0
check() { if eval "$2"; then echo "PASS: $1"; else echo "FAIL: $1"; FAILED=1; fi; }

# run <case> <tier> <token>
run() {
    local ws="$TMP/$1"
    mkdir -p "$ws/template/scripts/lib" "$ws/workspace" "$ws/home"
    cp "$TMP/template.mcp.json" "$ws/template/.mcp.json"
    # WP-608 F38: the method library decision is applied by the real helper.
    cp "$ROOT/scripts/method-library-connection.py" "$ws/template/scripts/"
    cp "$ROOT/scripts/lib/find-python3.sh" "$ROOT/scripts/lib/method-library-nopython.sh" "$ws/template/scripts/lib/"
    # NOPY=1: no python resolver in the template — the jq fallback path.
    [ "${NOPY:-0}" = 1 ] && rm -f "$ws/template/scripts/lib/find-python3.sh"
    env -u IWE_CONFIG HOME="$ws/home" IWE_TIER="$2" IWE_ICT_TOKEN="$3" STEP="$TMP/step4c.sh" \
    TEMPLATE_DIR="$ws/template" WORKSPACE_DIR="$ws/workspace" bash -c '
        set -euo pipefail
        DRY_RUN=false
        _MCP_AUTH_INCOMPLETE=false
        check_user_tier() { echo "$IWE_TIER"; }
        install_workspace_instruction() { cp "$TEMPLATE_DIR/$1" "$WORKSPACE_DIR/$1"; }
        . "$STEP"
        echo "incomplete=$_MCP_AUTH_INCOMPLETE"
    ' > "$ws/out.txt" 2>&1 || { echo "FAIL: step 4c exited non-zero ($1)"; cat "$ws/out.txt"; FAILED=1; }
}

auth_header() { jq -r '.mcpServers["iwe-knowledge"].headers.Authorization // "none"' "$TMP/$1/workspace/.mcp.json"; }
has_library() { jq -e '.mcpServers["method-library"]' "$TMP/$1/workspace/.mcp.json" >/dev/null; }
lib_header() { jq -r '.mcpServers["iwe-knowledge"].headers["X-IWE-Method-Library"] // "none"' "$TMP/$1/workspace/.mcp.json"; }
decision() { jq -r '.decision' "$TMP/$1/workspace/.claude/state/method-library.json" 2>/dev/null || echo none; }

run t3-no-token T3 ""
check "T3 without token: browser sign-in" '[ "$(auth_header t3-no-token)" = none ] && grep -q "mode=browser" "$TMP/t3-no-token/workspace/logs/mcp-auth.log"'
check "T3 without token: setup is complete" 'grep -q "^incomplete=false" "$TMP/t3-no-token/out.txt"'
check "T3 without token: no pointer to the closed bot command" '! grep -q "connect_external" "$TMP/t3-no-token/out.txt"'

run t3-token T3 ict_sample
check "T3 with an issued token: header kept" '[ "$(auth_header t3-token)" = "Bearer ict_sample" ]'
check "T3 with an issued token: other servers kept" 'jq -e ".mcpServers.other" "$TMP/t3-token/workspace/.mcp.json" >/dev/null'
check "T3 with an issued token: library header survives the rewrite of iwe-knowledge" '[ "$(lib_header t3-token)" = direct ] && has_library t3-token'

run t1-token T1 ict_sample
check "T1: token ignored, browser sign-in" '[ "$(auth_header t1-token)" = none ]'

mkdir -p "$TMP/t4-config/home/.iwe"
printf 'ict_token: "ict_from_file"\n' > "$TMP/t4-config/home/.iwe/config.yaml"
run t4-config T4 ""
check "T4: token from config.yaml is used" '[ "$(auth_header t4-config)" = "Bearer ict_from_file" ]'

mkdir -p "$TMP/t3-config-no-line/home/.iwe"
printf 'tier: T3\n' > "$TMP/t3-config-no-line/home/.iwe/config.yaml"
run t3-config-no-line T3 ""
check "T3: config.yaml without a token line still installs" '[ "$(auth_header t3-config-no-line)" = none ]'

mkdir -p "$TMP/t3-rerun/workspace"
printf '%s\n' '{"mcpServers":{"iwe-knowledge":{"headers":{"Authorization":"Bearer ict_old"}},"mine":{}}}' > "$TMP/t3-rerun/workspace/.mcp.json"
run t3-rerun T3 ""
check "T3 re-run without a configured token: existing file kept" \
    '[ "$(auth_header t3-rerun)" = "Bearer ict_old" ] && jq -e ".mcpServers.mine" "$TMP/t3-rerun/workspace/.mcp.json" >/dev/null && grep -q "mode=kept" "$TMP/t3-rerun/workspace/logs/mcp-auth.log"'

# WP-608 F38: method library on install and re-run.
check "browser install: library kept, header on iwe-knowledge, decision accepted" \
    'has_library t3-no-token && [ "$(lib_header t3-no-token)" = direct ] && [ "$(decision t3-no-token)" = accepted ]'
check "browser install: one-time notice says where search text goes and how to decline" \
    'grep -q "OpenAI" "$TMP/t3-no-token/out.txt" && grep -q "decline --workspace" "$TMP/t3-no-token/out.txt"'

mkdir -p "$TMP/rerun-declined/workspace/.claude/state"
printf '%s\n' '{"version": 1, "decision": "declined"}' > "$TMP/rerun-declined/workspace/.claude/state/method-library.json"
printf '%s\n' '{"mcpServers":{"iwe-knowledge":{"type":"http","url":"https://mcp.aisystant.com/mcp"}}}' > "$TMP/rerun-declined/workspace/.mcp.json"
run rerun-declined T1 ""
check "re-run from the template: stored decline removes library and header, other servers kept" \
    '! has_library rerun-declined && [ "$(lib_header rerun-declined)" = none ] && jq -e ".mcpServers.other" "$TMP/rerun-declined/workspace/.mcp.json" >/dev/null'

mkdir -p "$TMP/rerun-removed/workspace/.claude/state"
printf '%s\n' '{"version": 1, "decision": "accepted"}' > "$TMP/rerun-removed/workspace/.claude/state/method-library.json"
printf '%s\n' '{"mcpServers":{"iwe-knowledge":{"type":"http","url":"https://mcp.aisystant.com/mcp"}}}' > "$TMP/rerun-removed/workspace/.mcp.json"
run rerun-removed T2 ""
check "re-run from the template: library removed after acceptance is not brought back" \
    '! has_library rerun-removed && [ "$(decision rerun-removed)" = declined ]'

mkdir -p "$TMP/rerun-not-asked/workspace"
printf '%s\n' '{"mcpServers":{"iwe-knowledge":{"type":"http","url":"https://mcp.aisystant.com/mcp"}}}' > "$TMP/rerun-not-asked/workspace/.mcp.json"
run rerun-not-asked T1 ""
check "re-run over an existing file without a decision: no automatic acceptance, library not added" \
    '! has_library rerun-not-asked && [ "$(lib_header rerun-not-asked)" = none ] && [ "$(decision rerun-not-asked)" != accepted ]'

mkdir -p "$TMP/nopy-declined/workspace/.claude/state"
printf '%s\n' '{"version": 1, "decision": "declined"}' > "$TMP/nopy-declined/workspace/.claude/state/method-library.json"
printf '%s\n' '{"mcpServers":{"iwe-knowledge":{"type":"http","url":"https://mcp.aisystant.com/mcp"}}}' > "$TMP/nopy-declined/workspace/.mcp.json"
NOPY=1 run nopy-declined T1 ""
check "no python: stored decline still removes the template library and header (jq)" \
    '! has_library nopy-declined && [ "$(lib_header nopy-declined)" = none ] && jq -e ".mcpServers.other" "$TMP/nopy-declined/workspace/.mcp.json" >/dev/null'

NOPY=1 run nopy-fresh T1 ""
check "no python, first install: library kept with the one-time notice, no false claims" \
    'has_library nopy-fresh && grep -q "OpenAI" "$TMP/nopy-fresh/out.txt" && ! grep -q "Подключить вручную" "$TMP/nopy-fresh/out.txt"'

check "T3 kept file: library not added without a decision" '! has_library t3-rerun && [ "$(decision t3-rerun)" = not_asked -o "$(decision t3-rerun)" = none ]'

exit "$FAILED"
