#!/usr/bin/env bash
# shellcheck disable=SC2034  # the subshell sets variables that the functions sourced from update.sh read
# test_issue_rollback_kimi.sh — 0.43 code audit, finding install-1 (0.43.1): after a rollback to a release
# without .codex/hooks/kimi_guard_adapter.py, the Kimi guard block that setup/install-kimi-guards.py put in
# the user's own Kimi config denied every Kimi action in the workspace, and the installer that removes it
# was gone too. Contract:
#   I  install-kimi-guards.py --check-any: 0 and the config path when a config holds a hook of this
#      workspace (any version), 1 when none does, 3 when a config cannot be read;
#   R  update.sh refuse_rollback_with_kimi_guards: with such a block and a target manifest without the
#      adapter the rollback stops (EXIT_USAGE) before any change and names the --remove command; the
#      Kimi config stays byte for byte; without a block, or with a target that ships the adapter, it goes
#      on; the call sits in the confirmed-rollback branch before the ROLLBACK prompt.
# The functions run from update.sh as defined; update.sh itself is not run. Python 3.11+ (tomllib).
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
UPDATE_SH="${UPDATE_SH:-$ROOT/update.sh}"
INSTALLER="$ROOT/setup/install-kimi-guards.py"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/iwe-rollback-kimi.XXXXXX") && TMP=$(cd "$TMP" && pwd -P)
trap 'rm -rf "${TMP:?}"' EXIT
PY=$(command -v python3)
"$PY" -c 'import tomllib' 2>/dev/null || { echo "SKIP: python3 without tomllib (3.11+)"; exit 0; }

FAILS=0
ok()   { echo "  ok: $1"; }
fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

WS="$TMP/IWE"
KIMI="$TMP/kimi"
mkdir -p "$WS/.codex/hooks" "$WS/.claude/hooks" "$KIMI"
: > "$WS/.codex/hooks/kimi_guard_adapter.py"
: > "$WS/.codex/hooks/guard_adapter.py"
: > "$WS/.codex/hooks/kimi_housekeeping.py"
: > "$WS/.codex/hooks/kimi_context_adapter.py"
: > "$WS/.claude/hooks/destructive-guard.sh"
printf 'default_model = "mine"\n' > "$KIMI/config.toml"
"$PY" "$INSTALLER" --workspace "$WS" --kimi-home "$KIMI" >/dev/null \
  || { echo "FATAL: the installer did not connect the guards" >&2; exit 2; }
cp "$KIMI/config.toml" "$TMP/config.connected"

check_any() { "$PY" "$INSTALLER" --workspace "$WS" --kimi-home "$KIMI" --check-any; }

echo "== I: --check-any =="
out=$(check_any 2>&1); rc=$?
if [ "$rc" -eq 0 ] && [ "$out" = "$KIMI/config.toml" ]; then ok "a connected block: 0 and the config path"
else fail "connected: rc=$rc out=$out"; fi
printf 'default_model = "mine"\n' > "$KIMI/config.toml"
out=$(check_any 2>&1); rc=$?
if [ "$rc" -eq 1 ] && [ -z "$out" ]; then ok "no block: 1, nothing printed"; else fail "no block: rc=$rc out=$out"; fi
printf 'not = [toml\n' > "$KIMI/config.toml"
check_any >/dev/null 2>&1; rc=$?
if [ "$rc" -eq 3 ]; then ok "an unreadable config: 3"; else fail "unreadable: rc=$rc"; fi
cp "$TMP/config.connected" "$KIMI/config.toml"

echo "== R: update.sh before the ROLLBACK prompt =="
FUNCS="$TMP/funcs.sh"
for fn in py_available manifest_sha256_of refuse_rollback_with_kimi_guards kimi_configs_naming_workspace \
  stop_rollback_for_kimi_guards; do
  awk -v signature="$fn() {" 'index($0, signature) == 1 { found = 1 } found { print } found && /^}$/ { exit }' \
    "$UPDATE_SH" >> "$FUNCS"
  grep -q "^$fn() {" "$FUNCS" || { echo "FATAL: $fn not found in update.sh" >&2; exit 2; }
done
manifest() {  # manifest FILE [PATH...] — a manifest listing PATHs
  "$PY" - "$@" <<'PYEOF'
import json, sys
json.dump({"version": "0.42.2", "files": [{"path": p, "sha256": "0" * 64} for p in sys.argv[2:]]},
          open(sys.argv[1], "w"))
PYEOF
}
manifest "$TMP/older.json" update.sh
manifest "$TMP/newer.json" update.sh .codex/hooks/kimi_guard_adapter.py
# refuse MANIFEST [PY] — run the function with this repository as the template and HOME's Kimi config;
# PY stands in for the Python update.sh picked.
refuse() (
  # shellcheck disable=SC1090
  . "$FUNCS"
  SCRIPT_DIR="$ROOT" WORKSPACE_DIR="$WS" PY_BIN="${2:-$PY}" MANIFEST="$1" UPSTREAM_VERSION=0.42.2 EXIT_USAGE=1
  export KIMI_SHARE_DIR="$KIMI"
  HOME="$TMP/home"
  refuse_rollback_with_kimi_guards
  echo "went on"
)
mkdir -p "$TMP/home"

out=$(refuse "$TMP/older.json" 2>&1); rc=$?
if [ "$rc" -eq 1 ] && ! grep -q 'went on' <<<"$out"; then ok "a block and a target without the adapter: stops"
else fail "rc=$rc: $out"; fi
if grep -qF -- "--workspace \"$WS\" --remove" <<<"$out" && grep -qF "$KIMI/config.toml" <<<"$out"; then
  ok "the message names the config and the --remove command"
else fail "message: $out"; fi
if cmp -s "$TMP/config.connected" "$KIMI/config.toml"; then ok "the Kimi config stays byte for byte"
else fail "the Kimi config changed"; fi

out=$(refuse "$TMP/newer.json" 2>&1); rc=$?
if [ "$rc" -eq 0 ] && grep -q 'went on' <<<"$out"; then ok "a target that ships the adapter: goes on"
else fail "newer target: rc=$rc: $out"; fi

printf 'default_model = "mine"\n' > "$KIMI/config.toml"
out=$(refuse "$TMP/older.json" 2>&1); rc=$?
if [ "$rc" -eq 0 ] && grep -q 'went on' <<<"$out" && ! grep -q 'Остановлено' <<<"$out"; then
  ok "no block: goes on quietly"
else fail "no block: rc=$rc: $out"; fi

echo "== R2: the installer cannot answer (a Python without tomllib), the configs are read as text =="
NO_TOML="$TMP/python-no-tomllib"
cat > "$NO_TOML" <<SH
#!/bin/sh
# A Python update.sh may pick: runs the manifest helper, but the installer cannot read TOML (exit 3).
case "\$1" in *install-kimi-guards.py) exit 3 ;; esac
exec "$PY" "\$@"
SH
chmod +x "$NO_TOML"
cp "$TMP/config.connected" "$KIMI/config.toml"
out=$(refuse "$TMP/older.json" "$NO_TOML" 2>&1); rc=$?
if [ "$rc" -eq 1 ] && grep -qF "$KIMI/config.toml" <<<"$out" && ! grep -q 'went on' <<<"$out"; then
  ok "a block found as text: stops and names the config"
else fail "text fallback with a block: rc=$rc: $out"; fi
chmod 000 "$KIMI/config.toml"
out=$(refuse "$TMP/older.json" "$NO_TOML" 2>&1); rc=$?
chmod 600 "$KIMI/config.toml"
if [ "$rc" -eq 1 ] && grep -q 'не читается' <<<"$out"; then ok "an unreadable config: stops"
else fail "unreadable config: rc=$rc: $out"; fi
printf 'default_model = "mine"\n' > "$KIMI/config.toml"
out=$(refuse "$TMP/older.json" "$NO_TOML" 2>&1); rc=$?
if [ "$rc" -eq 0 ] && grep -q 'went on' <<<"$out"; then ok "no block in the text: goes on"
else fail "text fallback without a block: rc=$rc: $out"; fi

prompt_line=$(grep -n 'Это ОТКАТ на более старый релиз. Чтобы продолжить' "$UPDATE_SH" | head -1 | cut -d: -f1)
call_line=$(grep -n '^    refuse_rollback_with_kimi_guards$' "$UPDATE_SH" | head -1 | cut -d: -f1)
if [ -n "$call_line" ] && [ -n "$prompt_line" ] && [ "$call_line" -lt "$prompt_line" ] \
   && [ $((prompt_line - call_line)) -le 2 ]; then
  ok "called right before the ROLLBACK prompt"
else fail "call at line ${call_line:-none}, prompt at line ${prompt_line:-none}"; fi

echo
if [ "$FAILS" -gt 0 ]; then
  echo "FAILED: $FAILS check(s)"
  exit 1
fi
echo "PASS"
