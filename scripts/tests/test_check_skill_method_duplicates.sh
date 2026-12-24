#!/usr/bin/env bash
# test_check_skill_method_duplicates.sh — the duplicate guard (WP-608 F38): one entry into each
# method. Fake skills against a fake snapshot exercise every error class; the real tree must pass;
# the pre-F38 discovery-session (a full copy of the method's leading) must fail; the snapshot
# check reports a stale snapshot against a local fake library and skips when offline.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
CHECK="$ROOT/scripts/check-skill-method-duplicates.py"
REFRESH="$ROOT/scripts/refresh-method-library-snapshot.py"
PY=$("$ROOT/scripts/lib/find-python3.sh" --stdlib-only) || { echo "FAIL: no python3"; exit 1; }
TMP=$(mktemp -d)
SERVER_PID=""
cleanup() { [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null; rm -rf "$TMP"; }
trap cleanup EXIT

FAILED=0
pass() { echo "  ✓ $1"; }
fail() { echo "  ✗ $1"; FAILED=1; }

cat > "$TMP/snapshot.json" <<'JSON'
{"library_release": "0000000000000000000000000000000000000001",
 "cards": [{"method_id": "iwe:DP.METHOD.053", "source_id": "DP.METHOD.053"},
           {"method_id": "mim:MIM.M.015", "source_id": "MIM.M.015"},
           {"method_id": "fpf:FPF", "source_id": "FPF"}]}
JSON

# skill <case> <name> <frontmatter-extra> <body> — one fake skill in its own skills dir
skill() {
    local dir="$TMP/$1/skills/$2"
    mkdir -p "$dir"
    printf -- '---\nname: %s\ndescription: fake\n%s---\n\n%s\n' "$2" "$3" "$4" > "$dir/SKILL.md"
}
# expect <case> <error-code|ok> <label>
expect() {
    local out rc
    out=$("$PY" "$CHECK" --skills-dir "$TMP/$1/skills" --snapshot "$TMP/snapshot.json" 2>&1); rc=$?
    if [ "$2" = ok ]; then
        if [ "$rc" -eq 0 ]; then pass "$3"; else fail "$3 — $out"; fi
    elif [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q "$2 "; then
        pass "$3"
    else
        fail "$3 — rc=$rc: $out"
    fi
}

BINDING_FM=$'method_id: DP.METHOD.053\nmethod_relation: library-card\n'
skill clean binding "$BINDING_FM" $'# Binding\n\nLead by the card DP.METHOD.053; write the form to the file. FPF is mentioned freely.'
skill clean plain "" "# Unrelated skill without methods"
expect clean ok "a binding to a library card and an unrelated skill pass"

skill env own $'method_id: DP.METHOD.053\nmethod_relation: environment-method\n' "# Own copy of DP.METHOD.053"
expect env E2 "a method with a library card declared as environment-method fails (E2)"

skill steps binding "$BINDING_FM" $'# Binding\n\n## Шаг 1. Собрать беспокойства\n\nAsk.'
expect steps E4 "a library-card binding with numbered step headings fails (E4)"

skill questions binding "$BINDING_FM" $'# Binding\n\n«Что беспокоило?» then «Что ожидали?» then «Что вышло вместо?»'
expect questions E4 "a library-card binding with three quoted leading questions fails (E4)"

skill mention other "" "# Other skill. For a conflict use MIM.M.015."
expect mention E5 "a skill that mentions a library card id without declaring it fails (E5)"

skill decimal other "" "# Pattern MIM.M.015.2 is another id, and DP.METHOD.0531 too"
expect decimal ok "a longer id that only starts with a card id is not a mention"

skill relation odd $'method_id: DP.METHOD.053\nmethod_relation: copy\n' "# Odd"
expect relation E1 "an unknown method_relation fails (E1)"

skill nocard binding $'method_id: XX.METHOD.999\nmethod_relation: library-card\n' "# Binding to nothing"
expect nocard E3 "library-card for an id without a card in the snapshot fails (E3)"

out=$("$PY" "$CHECK" 2>&1) && pass "the template's own skills pass against the pinned snapshot" \
    || fail "the template's own skills fail: $out"

# The pre-F38 discovery-session held the whole leading of DP.METHOD.053.
OLD_SKILL=$(git -C "$ROOT" show fec38676:.claude/skills/discovery-session/SKILL.md 2>/dev/null || true)
if [ -n "$OLD_SKILL" ]; then
    mkdir -p "$TMP/old/skills/discovery-session"
    printf '%s\n' "$OLD_SKILL" > "$TMP/old/skills/discovery-session/SKILL.md"
    expect old E5 "the pre-F38 discovery-session (full copy of the method) fails"
else
    echo "  ○ pre-F38 discovery-session not in history (shallow clone) — case skipped"
fi

# Snapshot check: offline skips with a message, a stale snapshot is an error.
out=$("$PY" "$REFRESH" --check --snapshot "$TMP/snapshot.json" --url http://127.0.0.1:9/mcp 2>&1); rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q 'пропущена'; then
    pass "snapshot check without network skips with a message"
else
    fail "snapshot check without network: rc=$rc $out"
fi

cat > "$TMP/fake_library.py" <<'PY'
import http.server, json, sys
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        self.rfile.read(int(self.headers["Content-Length"]))
        results = [{"method_id": m} for m in ("iwe:DP.METHOD.053", "mim:MIM.M.015", "fpf:FPF", "pd:PD.METHOD.999")]
        body = json.dumps({"jsonrpc": "2.0", "id": 1, "result": {"structuredContent": {
            "release_id": "0000000000000000000000000000000000000002", "results": results, "next_offset": None}}})
        self.send_response(200); self.send_header("Content-Type", "application/json"); self.end_headers()
        self.wfile.write(body.encode())
    def log_message(self, *a): pass
server = http.server.HTTPServer(("127.0.0.1", 0), H)
print(server.server_address[1], flush=True)
server.serve_forever()
PY
"$PY" "$TMP/fake_library.py" > "$TMP/port" &
SERVER_PID=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$TMP/port" ] && break; sleep 0.3; done
PORT=$(cat "$TMP/port")
out=$("$PY" "$REFRESH" --check --snapshot "$TMP/snapshot.json" --url "http://127.0.0.1:$PORT/mcp" 2>&1); rc=$?
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'PD.METHOD.999'; then
    pass "a snapshot missing a live card is an error that names the card"
else
    fail "stale snapshot not reported: rc=$rc $out"
fi
cp "$TMP/snapshot.json" "$TMP/refreshed.json"
"$PY" "$REFRESH" --snapshot "$TMP/refreshed.json" --url "http://127.0.0.1:$PORT/mcp" >/dev/null 2>&1
out=$("$PY" "$REFRESH" --check --snapshot "$TMP/refreshed.json" --url "http://127.0.0.1:$PORT/mcp" 2>&1); rc=$?
if [ "$rc" -eq 0 ] && grep -q '"source_id": "PD.METHOD.999"' "$TMP/refreshed.json"; then
    pass "refresh writes the live card ids and the check then passes"
else
    fail "refresh did not write the live ids: rc=$rc $out"
fi

exit "$FAILED"
