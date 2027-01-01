#!/usr/bin/env bash
# test_check_skill_method_duplicates.sh — the duplicate guard (WP-608 F38): one entry into each
# method. Fake skills against a fake snapshot exercise every error class; the real tree must pass;
# the pre-F38 discovery-session (a full copy of the method's leading) must fail; the snapshot
# check reports a stale snapshot against a local fake library and skips when offline; the pinned
# snapshot is compared with the live library (skipped with a message when offline).
# Wired into CI through scripts/tests/run-issue-tests.sh.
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
           {"method_id": "PD.METHOD.012", "source_id": "PD.METHOD.012"},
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

skill named other "" $'# Tool\n\nTwo equal candidates: build EC, then list the assumptions.'
expect named E6 "a skill that names a carded method without its id fails (E6)"
skill inflected other "" "# Tool: ведём человека по шагам Конфликтного облака."
expect inflected E6 "an inflected Russian name of a carded method fails (E6)"
skill lowercase other "" "# Tool: build an evaporating cloud first."
expect lowercase E6 "a lower-case English name of a carded method fails (E6)"
skill namedbound binding $'method_id: MIM.M.015\nmethod_relation: library-card\n' "# For EC lead by the card."
expect namedbound ok "a declared binding may use the method's name"
skill partname other "" "# SPEC, EC2, ECO and DEC are other words."
expect partname ok "a longer word that contains the name is not a mention"

skill relation odd $'method_id: DP.METHOD.053\nmethod_relation: copy\n' "# Odd"
expect relation E1 "an unknown method_relation fails (E1)"

skill nocard binding $'method_id: XX.METHOD.999\nmethod_relation: library-card\n' "# Binding to nothing"
expect nocard E3 "library-card for an id without a card in the snapshot fails (E3)"

PROTOCOL_FM=$'method_id: PD.METHOD.012\nmethod_relation: environment-protocol\n'
skill protocol day-open "$PROTOCOL_FM" $'# Protocol\n\nTo learn the method: card PD.METHOD.012 in `method-library`.\n\n## Шаг 1. Собрать план дня'
expect protocol ok "a listed environment protocol keeps its own steps and points to the card"
skill unlisted copycat "$PROTOCOL_FM" "# Copy. Card PD.METHOD.012 in method-library."
expect unlisted E7 "environment-protocol for a skill outside the list fails (E7)"
skill secondmethod day-open $'method_id: [PD.METHOD.012, DP.METHOD.053]\nmethod_relation: environment-protocol\n' \
    "# Protocol. Cards PD.METHOD.012 and DP.METHOD.053 in method-library."
expect secondmethod E7 "a listed protocol cannot carry in another carded method (E7)"
skill nopointer day-open "$PROTOCOL_FM" $'# Protocol by PD.METHOD.012\n\nSee method-library.'
expect nopointer E7 "an environment protocol that does not point to the card fails (E7)"
grep -v 'PD.METHOD.012' "$TMP/snapshot.json" > "$TMP/snapshot-nocard.json"
out=$("$PY" "$CHECK" --skills-dir "$TMP/protocol/skills" --snapshot "$TMP/snapshot-nocard.json" 2>&1); rc=$?
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'E7 '; then
    pass "an environment protocol for a method without a card fails (E7)"
else
    fail "an environment protocol for a method without a card: rc=$rc $out"
fi

out=$("$PY" "$CHECK" 2>&1) && pass "the template's own skills pass against the pinned snapshot" \
    || fail "the template's own skills fail: $out"

# The pre-F38 discovery-session held the whole leading of DP.METHOD.053 (fixture copy, so the
# case never depends on git history depth).
OLD_FIXTURE="$ROOT/scripts/tests/fixtures/discovery-session-pre-f38.SKILL.md"
mkdir -p "$TMP/old/skills/discovery-session"
cp "$OLD_FIXTURE" "$TMP/old/skills/discovery-session/SKILL.md"
expect old E5 "the pre-F38 discovery-session (full copy of the method) fails"
mkdir -p "$TMP/oldbound/skills/discovery-session"
# awk, not sed: "0,/re/" and "\n" in a replacement are GNU-only and fail on macOS.
awk '!bound && /^runs_on:/ { print "method_id: DP.METHOD.053"; print "method_relation: library-card"; bound = 1 } { print }' "$OLD_FIXTURE" \
    > "$TMP/oldbound/skills/discovery-session/SKILL.md"
expect oldbound E4 "the pre-F38 copy declared as a library-card binding still fails on its steps"

skill numbered binding "$BINDING_FM" $'# Binding\n\n1. Find the card.\n2. Read it.\n3. Write the form to the file.'
expect numbered ok "a numbered list of environment work without questions passes"
skill numq binding "$BINDING_FM" $'# Binding\n\n1. Ask «Что вас беспокоило?»\n2. Record.'
expect numq E4 "a numbered item with a quoted leading question fails (E4)"
skill sibling binding "$BINDING_FM" $'# Binding\n\nLead by the card.'
printf '%s\n' '# Notes' '' '## Step 1. Collect worries' > "$TMP/sibling/skills/binding/references.md"
expect sibling E4 "step headings in a sibling Markdown file of a binding fail (E4)"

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

# The pinned snapshot against the live library: a stale id set is an error; without network
# the script prints a message and the case passes (IWE_SKIP_LIVE_LIBRARY=1 skips it explicitly).
if [ "${IWE_SKIP_LIVE_LIBRARY:-0}" = 1 ]; then
    echo "  ○ live library check skipped (IWE_SKIP_LIVE_LIBRARY=1)"
else
    out=$("$PY" "$REFRESH" --check 2>&1); rc=$?
    if [ "$rc" -eq 0 ]; then
        pass "pinned snapshot vs live library: $(printf '%s' "$out" | head -1)"
    else
        fail "pinned snapshot lags behind the library: $out"
    fi
fi

exit "$FAILED"
