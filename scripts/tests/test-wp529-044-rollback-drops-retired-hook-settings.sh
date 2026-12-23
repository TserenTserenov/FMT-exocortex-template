#!/usr/bin/env bash
# shellcheck disable=SC1090,SC2034  # the subshells set variables that functions sourced from update.sh read
# WP-529, 0.44 (finding 3 of the v0.44.0-rc.1 red team): a confirmed ROLLBACK 0.44 -> 0.43.2 moved the
# 0.44 hook .claude/hooks/iwe-paths-env.sh to the backup, but the additive settings merge never removes
# an entry, so the workspace .claude/settings.json kept calling the missing file ("No such file or
# directory" at every session start). Contract: after the moves, an entry whose command calls exactly a
# retired .claude/hooks/ file that is gone from the workspace is removed, with a copy of the file before
# the change in the run's backup; the user's own entries, an entry wrapping the hook in another command
# and an entry of a hook still on disk stay. Drives the real functions extracted from update.sh.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
UPDATE_SH="${UPDATE_SH:-$ROOT/update.sh}"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/iwe-044-retired-hooks.XXXXXX")
trap 'rm -rf "${TMP:?}"' EXIT

FAILS=0
ok()   { echo "  ok: $1"; }
fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

FUNCS="$TMP/funcs.sh"
for fn in settings_without_retired_hooks drop_settings_hooks_of_retired_files; do
  awk -v signature="$fn() {" '$0 == signature { found=1 } found { print } found && /^}$/ { exit }' \
    "$UPDATE_SH" >> "$FUNCS"
  grep -q "^$fn() {" "$FUNCS" || { echo "FATAL: $fn not found in update.sh" >&2; exit 2; }
done
grep -q '^drop_settings_hooks_of_retired_files$' "$UPDATE_SH" || fail "update.sh never calls drop_settings_hooks_of_retired_files"

# workspace <dir>: settings.json with the retired platform hook, a hook still on disk, the user's own
# entry, a wrapper of the retired hook, an unrelated event and the user's own empty group.
workspace() {
  mkdir -p "$1/.claude/hooks"
  : > "$1/.claude/hooks/still-here.sh"
  cat > "$1/.claude/settings.json" <<'JSON'
{
  "permissions": {"allow": ["Read"]},
  "hooks": {
    "SessionStart": [
      {"hooks": [{"type": "command", "command": "$CLAUDE_PROJECT_DIR/.claude/hooks/iwe-paths-env.sh"}]},
      {"matcher": "x", "hooks": [
        {"type": "command", "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/iwe-paths-env.sh\""},
        {"type": "command", "command": "$CLAUDE_PROJECT_DIR/.claude/hooks/still-here.sh"},
        {"type": "command", "command": "my-wrapper $CLAUDE_PROJECT_DIR/.claude/hooks/iwe-paths-env.sh"}
      ]}
    ],
    "Stop": [{"hooks": [{"type": "command", "command": "echo own"}]}],
    "PreToolUse": [{"matcher": "mine", "hooks": []}]
  }
}
JSON
}

# run <dir> [python-available yes|no]: the function in a subshell; prints its output.
run() {
  (
    # shellcheck disable=SC1090
    . "$FUNCS"
    WORKSPACE_DIR="$1"
    DEPRECATED_BACKUP_DIR="$1/.backups/deprecated/run"
    DEPRECATED_FOUND=(.claude/hooks/iwe-paths-env.sh .claude/hooks/still-here.sh scripts/other.sh)
    DEPRECATED_TRACKED_KEPT=()
    PY_BIN=python3
    if [ "${2:-yes}" = yes ]; then py_available() { return 0; }; else py_available() { return 1; }; fi
    drop_settings_hooks_of_retired_files
  ) 2>&1
}

commands() { python3 -c '
import json, sys
d = json.load(open(sys.argv[1]))
print("|".join(h["command"] for e in d["hooks"].values() for g in e for h in g["hooks"]))
' "$1"; }

echo "1. the retired hook's entries go, the rest stays"
WS="$TMP/ws1"; workspace "$WS"
OUT=$(run "$WS")
GOT=$(commands "$WS/.claude/settings.json")
case "$GOT" in *'hooks/iwe-paths-env.sh"'*|'$CLAUDE_PROJECT_DIR/.claude/hooks/iwe-paths-env.sh|'*) fail "a platform entry of the retired hook stayed: $GOT" ;; *) ok "both platform forms of the retired hook removed" ;; esac
case "$GOT" in *"still-here.sh"*) ok "a hook still on disk keeps its entry" ;; *) fail "the entry of a hook on disk was removed: $GOT" ;; esac
case "$GOT" in *"my-wrapper"*) ok "the user's wrapper of the hook stays" ;; *) fail "the wrapper was removed: $GOT" ;; esac
case "$GOT" in *"echo own"*) ok "the user's own entry stays" ;; *) fail "the own entry was removed: $GOT" ;; esac
python3 -c '
import json, sys
d = json.load(open(sys.argv[1]))
assert d["permissions"] == {"allow": ["Read"]}
assert len(d["hooks"]["SessionStart"]) == 1, "the emptied group must go"
assert d["hooks"]["PreToolUse"] == [{"matcher": "mine", "hooks": []}], "an own empty group of the user must stay"
' "$WS/.claude/settings.json" && ok "other keys and the user's empty group kept, the emptied group dropped" || fail "settings.json shape changed"
[ -f "$WS/.backups/deprecated/run/settings.json.before-retired-hooks" ] \
  && grep -q 'iwe-paths-env.sh' "$WS/.backups/deprecated/run/settings.json.before-retired-hooks" \
  && ok "the file before the change is in the backup" || fail "no backup of settings.json"
case "$OUT" in *"убраны записи хуков"*"iwe-paths-env.sh"*) ok "the run names the removed entries" ;; *) fail "no line about the removal: $OUT" ;; esac

echo "2. a second run changes nothing and says nothing"
before=$(cat "$WS/.claude/settings.json")
OUT=$(run "$WS")
[ "$before" = "$(cat "$WS/.claude/settings.json")" ] && [ -z "$OUT" ] && ok "second run is quiet" || fail "second run: $OUT"

echo "3. without python3 the file stays and the hook is named"
WS="$TMP/ws3"; workspace "$WS"
before=$(cat "$WS/.claude/settings.json")
OUT=$(run "$WS" no)
[ "$before" = "$(cat "$WS/.claude/settings.json")" ] && ok "file unchanged" || fail "file changed without python3"
case "$OUT" in *"нет python3"*".claude/hooks/iwe-paths-env.sh"*) ok "the line names the hook" ;; *) fail "no line: $OUT" ;; esac

echo "4. a settings.json that is not JSON stays as it is"
WS="$TMP/ws4"; workspace "$WS"
printf '{ broken' > "$WS/.claude/settings.json"
OUT=$(run "$WS")
[ "$(cat "$WS/.claude/settings.json")" = "{ broken" ] && ok "broken file unchanged" || fail "broken file rewritten"
case "$OUT" in *"не прочитан"*) ok "the line says it was not read" ;; *) fail "no line: $OUT" ;; esac

echo "5. no retired hook: nothing happens"
WS="$TMP/ws5"; workspace "$WS"
before=$(cat "$WS/.claude/settings.json")
OUT=$( . "$FUNCS"; WORKSPACE_DIR="$WS"; DEPRECATED_BACKUP_DIR="$WS/b"; DEPRECATED_FOUND=(scripts/other.sh); DEPRECATED_TRACKED_KEPT=(); PY_BIN=python3; py_available() { return 0; }; drop_settings_hooks_of_retired_files 2>&1)
[ "$before" = "$(cat "$WS/.claude/settings.json")" ] && [ -z "$OUT" ] && [ ! -e "$WS/b" ] && ok "untouched, quiet, no backup folder" || fail "changed without a retired hook: $OUT"

echo "6. a settings.json that is a link stays, the line says why"
WS="$TMP/ws6"; workspace "$WS"
mv "$WS/.claude/settings.json" "$WS/real-settings.json"
ln -s ../real-settings.json "$WS/.claude/settings.json"
before=$(cat "$WS/real-settings.json")
OUT=$(run "$WS")
[ "$before" = "$(cat "$WS/real-settings.json")" ] && [ -L "$WS/.claude/settings.json" ] && ok "linked file unchanged" || fail "linked file changed"
case "$OUT" in *"это ссылка"*".claude/hooks/iwe-paths-env.sh"*) ok "the line says it is a link and names the hook" ;; *) fail "no line: $OUT" ;; esac

echo "7. the backup folder cannot be made: the file stays, the line says why"
WS="$TMP/ws7"; workspace "$WS"
: > "$WS/.backups"
before=$(cat "$WS/.claude/settings.json")
OUT=$(run "$WS")
[ "$before" = "$(cat "$WS/.claude/settings.json")" ] && ok "file unchanged without a backup folder" || fail "file changed without a backup"
case "$OUT" in *"не создана папка резервной копии"*) ok "the line names the backup folder" ;; *) fail "no line: $OUT" ;; esac

echo "retired hook settings ($BASH_VERSION): $FAILS failed"
[ "$FAILS" -eq 0 ]
