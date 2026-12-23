#!/usr/bin/env bash
# shellcheck disable=SC2034  # the subshells set variables that functions sourced from update.sh read
# shellcheck disable=SC2015  # ok/fail always return 0, so A && ok || fail is an if-then-else here
# WP-529, 0.43 early checks of 01.12.2026, finding B: a confirmed ROLLBACK to 0.42.2 (a release
# without .codex/) moved the user's own .codex/config.toml and .codex/hooks.json into
# .backups/deprecated/ with the other files only the newer release delivered. An update never
# replaces the user's config.toml, the rollback took it away.
# Contract:
#   - .codex/config.toml that differs from the template's own copy stays in place, and is named;
#     the template's own copy goes to the backup as before;
#   - .codex/hooks.json goes to the backup whole (its platform lines call the adapter that leaves
#     with the rollback and would deny every Codex action), and a file of the user's own entries
#     alone is put back, named; an own entry that calls the adapter is dropped and named;
#     a file of platform entries alone, or one that is not JSON, just goes to the backup.
# Drives the real functions and the real move loop extracted from update.sh against a throwaway
# workspace (no network), as test-wp529-f270-rollback-cleanup.sh does.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
UPDATE_SH="${UPDATE_SH:-$ROOT/update.sh}"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/iwe-043-rollback-codex.XXXXXX")
trap 'rm -rf "${TMP:?}"' EXIT

FAILS=0
PASSES=0
ok()   { echo "  ok: $1"; PASSES=$((PASSES + 1)); }
fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

# python-resolver contract: resolve the interpreter like the delivered scripts do.
PY=$("$ROOT/scripts/lib/find-python3.sh" --stdlib-only) || { echo "python3 not found (find-python3.sh)"; exit 1; }

FUNCS="$TMP/funcs.sh"
extract() {
  awk -v signature="$1() {" '$0 == signature { found=1 } found { print } found && /^}$/ { exit }' "$UPDATE_SH"
}
for fn in physical_dir move_deprecated_to_backup remove_propagated_copies; do
  extract "$fn" >> "$FUNCS"
  grep -q "^$fn() {" "$FUNCS" || { echo "FATAL: $fn not found in update.sh" >&2; exit 2; }
done
# codex_hooks_merge_entries: in update.sh up to 0.43, in setup/lib/codex-hooks-report.sh next to it
# since WP-5 F81.6 part D (update.sh loads the library after Step 2).
extract codex_hooks_merge_entries >> "$FUNCS"
if ! grep -q "^codex_hooks_merge_entries() {" "$FUNCS"; then
  CODEX_REPORT_LIB="$(dirname "$UPDATE_SH")/setup/lib/codex-hooks-report.sh"
  [ -f "$CODEX_REPORT_LIB" ] || { echo "FATAL: codex_hooks_merge_entries not found in update.sh or $CODEX_REPORT_LIB" >&2; exit 2; }
  cat "$CODEX_REPORT_LIB" >> "$FUNCS"
fi
# Helpers of the finding-B fix; an older update.sh has none of them, and the test then shows its result.
for fn in retired_template_copy prepare_retired_codex_hooks restore_own_codex_hooks keep_own_codex_config \
  settings_without_retired_hooks drop_settings_hooks_of_retired_files; do
  extract "$fn" >> "$FUNCS"
done
# The top-level move loop of Step 5, as written in update.sh.
awk '/^# Move deprecated files into the run.s backup directory$/ { on=1 } /^# Clean up empty deprecated directories$/ { on=0 } on' \
  "$UPDATE_SH" > "$TMP/move-loop.sh"
grep -q 'remove_propagated_copies "\$f"' "$TMP/move-loop.sh" || { echo "FATAL: move loop not found in update.sh" >&2; exit 2; }

TEMPLATE_HOOKS="$ROOT/.codex/hooks.json"

# make_case NAME CONFIG(own|template) HOOKS(own|platform|broken) — a workspace after an install of
# the newer release, its template clone and the user's files.
make_case() {
  local ws="$TMP/$1" tpl="$TMP/$1/FMT-exocortex-template"
  mkdir -p "$tpl/.codex/hooks" "$tpl/.claude/scripts" "$ws/.codex/hooks"
  cp "$ROOT/.codex/config.toml" "$tpl/.codex/config.toml"
  cp "$TEMPLATE_HOOKS" "$tpl/.codex/hooks.json"
  cp "$ROOT/.codex/hooks/guard_adapter.py" "$tpl/.codex/hooks/guard_adapter.py"
  cp "$ROOT/.claude/scripts/codex-hooks-merge.py" "$ROOT/.claude/scripts/settings-merge-preview.py" "$tpl/.claude/scripts/"
  cp "$tpl/.codex/hooks/guard_adapter.py" "$ws/.codex/hooks/guard_adapter.py"
  case "$2" in
    own) printf 'model = "user-model"\n[mcp_servers.mine]\ncommand = "true"\n' > "$ws/.codex/config.toml" ;;
    template) cp "$tpl/.codex/config.toml" "$ws/.codex/config.toml" ;;
  esac
  case "$3" in
    own)
      "$PY" - "$TEMPLATE_HOOKS" "$ws/.codex/hooks.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
pre = data["hooks"]["PreToolUse"]
pre[0]["hooks"].insert(1, {"type": "command", "command": "echo OWN-INSIDE"})
own_guard = dict(pre[0]["hooks"][0])
own_guard["command"] = own_guard["command"].replace("destructive-guard.sh", "my-guard.sh")
pre.append({"matcher": "Bash", "hooks": [own_guard]})
# Review F1: adapter calls in spellings the platform marker does not parse.
pre.append({"matcher": "Bash", "hooks": [{"type": "command", "command": "python3 .codex/hooks/guard_adapter.py rel-guard.sh"}]})
pre.append({"matcher": "Bash", "hooks": [{"type": "command", "command": 'A="$PWD/.codex/hooks"; python3 "$A/guard_adapter.py" var-guard.sh'}]})
data["hooks"]["Stop"] = [{"hooks": [{"type": "command", "command": "echo OWN-STOP"}]}]
json.dump(data, open(sys.argv[2], "w", encoding="utf-8"), indent=2)
PY
      ;;
    platform) cp "$TEMPLATE_HOOKS" "$ws/.codex/hooks.json" ;;
    broken) printf '{ "hooks": { broken\n' > "$ws/.codex/hooks.json" ;;
  esac
  chmod 0644 "$ws/.codex/hooks.json"
  cp "$ws/.codex/config.toml" "$TMP/$1.config-before"
  cp "$ws/.codex/hooks.json" "$TMP/$1.hooks-before"
}

# run_rollback NAME [tracked] — the files a confirmed rollback queued, moved by the real loop under
# set -e like update.sh; "tracked": the template clone's git keeps them (DEPRECATED_TRACKED_KEPT).
run_rollback() (
  set -euo pipefail
  # shellcheck disable=SC1090
  . "$FUNCS"
  WORKSPACE_DIR="$TMP/$1"
  SCRIPT_DIR="$TMP/$1/FMT-exocortex-template"
  DEPRECATED_BACKUP_DIR="$WORKSPACE_DIR/.backups/deprecated/run"
  TMPDIR_UPDATE="$TMP/$1.tmp"; mkdir -p "$TMPDIR_UPDATE"
  PY_BIN="$PY"
  py_available() { return 0; }
  CLAUDE_MEMORY_DIR=""
  REMOVED=0
  local_queue=(.claude/scripts/codex-hooks-merge.py .codex/config.toml .codex/hooks.json .codex/hooks/guard_adapter.py)
  DEPRECATED_FOUND=("${local_queue[@]}")
  DEPRECATED_TRACKED_KEPT=()
  if [ "${2:-}" = tracked ]; then
    DEPRECATED_FOUND=()
    DEPRECATED_TRACKED_KEPT=("${local_queue[@]}")
  fi
  # shellcheck disable=SC1090
  . "$TMP/move-loop.sh"
  echo "LOOP-DONE"
)

backup_of() { printf '%s\n' "$TMP/$1/.backups/deprecated/run/workspace/$2"; }

echo "== own config.toml, own entries in hooks.json =="
make_case own own own
out=$(run_rollback own 2>&1)
ws="$TMP/own"
cmp -s "$TMP/own.config-before" "$ws/.codex/config.toml" && ok "own config.toml stays in place, byte for byte" \
  || fail "own config.toml not in place ($(ls "$ws/.codex"))"
[ ! -e "$(backup_of own .codex/config.toml)" ] && ok "own config.toml not moved to the backup" || fail "own config.toml copied into the backup"
grep -q 'ваши настройки Codex оставлены на месте' <<<"$out" && ok "kept config.toml is named" || fail "no line about config.toml: $out"
cmp -s "$TMP/own.hooks-before" "$(backup_of own .codex/hooks.json)" && ok "the whole previous hooks.json is in the backup" \
  || fail "no full copy of hooks.json in the backup"
if "$PY" - "$ws/.codex/hooks.json" <<'PY'
import json, sys
hooks = json.load(open(sys.argv[1], encoding="utf-8"))["hooks"]
want = {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "echo OWN-INSIDE"}]}],
        "Stop": [{"hooks": [{"type": "command", "command": "echo OWN-STOP"}]}]}
sys.exit(0 if hooks == want else 1)
PY
then ok "hooks.json holds the user's own entries alone, no adapter call"
else fail "hooks.json after rollback: $(cat "$ws/.codex/hooks.json" 2>/dev/null || echo missing)"; fi
grep -q 'оставлены только ваши записи (2: PreToolUse \[Bash\]: echo OWN-INSIDE; Stop \[\*\]: echo OWN-STOP)' <<<"$out" \
  && ok "the kept entries are named with the path of the full copy" || fail "no line about the kept entries: $out"
dropped=$(grep 'убраны ваши записи, которые вызывают переходник платформы.*(3: ' <<<"$out")
grep -qF 'guard_adapter.py my-guard.sh' <<<"$dropped" && grep -qF 'python3 .codex/hooks/guard_adapter.py rel-guard.sh' <<<"$dropped" \
  && grep -qF 'python3 "$A/guard_adapter.py" var-guard.sh' <<<"$dropped" \
  && ok "own adapter calls in every spelling (path, relative, through a variable) are named as dropped" \
  || fail "no line about the own adapter calls: $out"
grep -q 'LOOP-DONE' <<<"$out" && ok "the move loop finishes under set -e" || fail "the move loop stopped under set -e: $out"
[ "$("$PY" -c 'import os, stat, sys; print(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode)))' "$ws/.codex/hooks.json")" = 0o644 ] \
  && ok "the kept hooks.json keeps the mode of the user's file (0644)" || fail "mode: $(ls -l "$ws/.codex/hooks.json")"
# Round trip: an update back to the newer release merges the template into the kept file.
if "$PY" "$ROOT/.claude/scripts/codex-hooks-merge.py" "$TEMPLATE_HOOKS" "$ws/.codex/hooks.json" "$TMP/own.reupdate" >/dev/null \
   && "$PY" - "$TEMPLATE_HOOKS" "$TMP/own.reupdate" <<'PY'
import json, sys
template, merged = (json.load(open(p, encoding="utf-8"))["hooks"] for p in sys.argv[1:])
platform = lambda h: "guard_adapter.py" in h.get("command", "")
for event, groups in template.items():
    got = [[h for h in g["hooks"] if platform(h)] for g in merged.get(event, [])]
    assert [hs for hs in got if hs] == [g["hooks"] for g in groups], event
own = [h["command"] for gs in merged.values() for g in gs for h in g["hooks"] if not platform(h)]
assert sorted(own) == ["echo OWN-INSIDE", "echo OWN-STOP"], own
PY
then ok "re-update after the rollback: platform entries back, both own entries kept"
else fail "re-update after the rollback: $(cat "$TMP/own.reupdate" 2>/dev/null | head -c 300)"; fi
[ ! -e "$ws/.codex/hooks/guard_adapter.py" ] && [ -e "$(backup_of own .codex/hooks/guard_adapter.py)" ] \
  && ok "the adapter goes to the backup as before" || fail "adapter: $(ls "$ws/.codex/hooks" 2>&1)"

echo "== the template clone's git keeps the files (DEPRECATED_TRACKED_KEPT) =="
make_case tracked own own
out=$(run_rollback tracked tracked 2>&1)
ws="$TMP/tracked"
cmp -s "$TMP/tracked.config-before" "$ws/.codex/config.toml" && ok "tracked: own config.toml stays" || fail "tracked: config.toml moved"
grep -q 'оставлены только ваши записи (2: ' <<<"$out" && cmp -s "$TMP/tracked.hooks-before" "$(backup_of tracked .codex/hooks.json)" \
  && ok "tracked: hooks.json split the same way, full copy in the backup" || fail "tracked: $out"

echo "== template's own config.toml, platform entries alone =="
make_case plain template platform
out=$(run_rollback plain 2>&1)
ws="$TMP/plain"
[ ! -e "$ws/.codex/config.toml" ] && cmp -s "$TMP/plain.config-before" "$(backup_of plain .codex/config.toml)" \
  && ok "template's config.toml goes to the backup as before" || fail "template config.toml: $(ls "$ws/.codex")"
[ ! -e "$ws/.codex/hooks.json" ] && cmp -s "$TMP/plain.hooks-before" "$(backup_of plain .codex/hooks.json)" \
  && ok "platform-only hooks.json goes to the backup whole, nothing put back" || fail "platform hooks.json: $(ls "$ws/.codex")"
grep -q 'оставлены только ваши записи\|оставлены на месте' <<<"$out" && fail "a keep line for template files: $out" \
  || ok "no keep line for the template's own files"

echo "== hooks.json not JSON =="
make_case broken own broken
out=$(run_rollback broken 2>&1)
ws="$TMP/broken"
[ ! -e "$ws/.codex/hooks.json" ] && cmp -s "$TMP/broken.hooks-before" "$(backup_of broken .codex/hooks.json)" \
  && ok "unreadable hooks.json goes to the backup whole" || fail "broken hooks.json: $(ls "$ws/.codex")"
grep -q 'ваши записи не отделить от записей платформы' <<<"$out" && ok "the reason is named" || fail "no warning: $out"
cmp -s "$TMP/broken.config-before" "$ws/.codex/config.toml" && ok "own config.toml stays here too" || fail "config.toml moved"

echo
if [ "$FAILS" -gt 0 ]; then
  echo "rollback-keeps-codex-settings: $PASSES passed, $FAILS failed"
  exit 1
fi
echo "rollback-keeps-codex-settings: $PASSES passed, 0 failed"
