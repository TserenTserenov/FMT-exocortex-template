#!/usr/bin/env bash
# Regression for WP-529 (0.43, pilot 01.12): three paths still updated a subscribed pack with
# `git pull --ff-only` and ran check-pack-symlinks.sh only after it, when a link out of the pack
# (notes/tips.md -> ../../.env) was already in the working tree: the session-start block of
# templates/subscriptions-extension.md, the «уже подключён» step of SKILL.md and a manual pull.
# .claude/skills/pack-subscribe/update-pack.sh fetches, judges the fetched commit with --rev and
# fast-forwards to exactly that hash; --migrate replaces the old block in a user's subscriptions file,
# also from the pull-on-touch hook when the session-open protocol reads that file.
#
# Real local "pack remotes", a substitute HOME, a synthetic secret file; no network, the real
# workspace is not touched. UPDATE_UNDER_TEST=<path> runs part 1 against another script.
set -uo pipefail

case "${1:-}" in
  -h | --help)
    echo "usage: $(basename "$0") — regression for WP-529: subscribed packs are judged before they are updated"
    exit 0
    ;;
esac

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
SKILL_DIR="$ROOT/.claude/skills/pack-subscribe"
UPDATE="${UPDATE_UNDER_TEST:-$SKILL_DIR/update-pack.sh}"
HOOK="$ROOT/.claude/hooks/pull-on-touch.sh"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/pack-update.XXXXXX")"
TMP="$(cd -P -- "$TMP" && pwd)"
trap 'rm -rf -- "$TMP"' EXIT
export HOME="$TMP/home"
mkdir -p "$HOME" "$TMP/bin"
ln -s "$BASH" "$TMP/bin/bash"
export PATH="$TMP/bin:$PATH"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset IWE_SCRIPTS IWE_TEMPLATE CLAUDE_SESSION_ID

PASSES=0
FAILS=0
ok()  { echo "  PASS: $*"; PASSES=$((PASSES + 1)); }
bad() { echo "  FAIL: $*" >&2; FAILS=$((FAILS + 1)); }
expect_eq()    { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: got [$3], expected [$2]"; fi; }
expect_has()   { case "$3" in *"$2"*) ok "$1" ;; *) bad "$1: [$2] not found in: $3" ;; esac; }
expect_lacks() { case "$3" in *"$2"*) bad "$1: [$2] must not be in: $3" ;; *) ok "$1" ;; esac; }
# skip_or_fail <what>: a section that needs the template's git history. CI checks out the full history
# (validate-template.yml, fetch-depth: 0), so there a missing revision fails instead of passing with
# fewer checks.
skip_or_fail() { if [ -n "${CI:-}" ]; then bad "$1 (CI must have the full history)"; else echo "  SKIP: $1"; fi; }

E=".e"; E="${E}nv" # the secret name is assembled so that this file does not spell it as a path
WS="$TMP/ws/IWE"   # pull-on-touch only reacts to paths containing "IWE/"
mkdir -p "$WS/extensions"
printf 'FIXTURE_ONLY=synthetic\n' > "$WS/$E"

# new_pack <name>: a bare origin, a pusher clone and the subscribed workspace copy at one commit.
new_pack() {
  local name="$1" pusher="$TMP/push-$1"
  git init -q --bare "$TMP/origin-$name.git"
  git -C "$TMP/origin-$name.git" symbolic-ref HEAD refs/heads/main
  git clone -q "$TMP/origin-$name.git" "$pusher" 2>/dev/null
  git -C "$pusher" checkout -q -b main
  mkdir -p "$pusher/notes"
  printf 'guide\n' > "$pusher/notes/guide.md"
  printf 'harmless tips\n' > "$pusher/notes/tips.md"
  git -C "$pusher" add notes
  git -C "$pusher" commit -q -m init
  git -C "$pusher" push -q origin main
  git clone -q "$TMP/origin-$name.git" "$WS/$name"
  git -C "$WS/$name" config --local iwe.subscription.owner tester
}

# push_change <name> <shell-snippet>: runs the snippet in the pusher clone, commits, pushes.
push_change() {
  (cd "$TMP/push-$1" && eval "$2") || { bad "fixture change failed for $1"; return 1; }
  git -C "$TMP/push-$1" add -A
  git -C "$TMP/push-$1" commit -q -m change
  git -C "$TMP/push-$1" push -q origin main
}

links_in() { find "$1" -path "$1/.git" -prune -o -type l -print | sort; }
origin_head() { git -C "$TMP/origin-$1.git" rev-parse main; }
head_of() { git -C "$WS/$1" rev-parse HEAD; }
# run_update <name>: OUT and RC of the script under test.
run_update() { OUT=$(bash "$UPDATE" "$WS/$1" 2>&1); RC=$?; }

echo "1. update-pack.sh"
new_pack PACK-attack
push_change PACK-attack "rm notes/tips.md && ln -s ../../$E notes/tips.md"
head=$(head_of PACK-attack)
run_update PACK-attack
expect_eq "attack: exit 1 (НЕ ИСПОЛЬЗОВАТЬ)" 1 "$RC"
expect_eq "attack: HEAD stays on the old commit" "$head" "$(head_of PACK-attack)"
expect_eq "attack: no link on disk" "" "$(links_in "$WS/PACK-attack")"
expect_eq "attack: notes/tips.md keeps the old text" "harmless tips" "$(cat "$WS/PACK-attack/notes/tips.md")"
expect_has "attack: the note says НЕ ИСПОЛЬЗОВАТЬ with the pack" "PACK-attack: НЕ ИСПОЛЬЗОВАТЬ" "$OUT"
expect_has "attack: the note names the link" "notes/tips.md -> ../../$E (target outside the pack)" "$OUT"
expect_has "attack: the note forbids a manual pull" "Не выполнять git pull" "$OUT"
expect_lacks "attack: the secret text never reaches the output" "FIXTURE_ONLY" "$OUT"
expect_lacks "attack: no update is claimed" "обновлён, новых" "$OUT"

new_pack PACK-legit
push_change PACK-legit "ln -s guide.md notes/same.md && mkdir docs && ln -s ../notes docs/notes-dir && printf 'new\n' > notes/new.md"
run_update PACK-legit
expect_eq "legit: exit 0" 0 "$RC"
expect_eq "legit: HEAD reaches origin" "$(origin_head PACK-legit)" "$(head_of PACK-legit)"
expect_eq "legit: the inside links are on disk" "$WS/PACK-legit/docs/notes-dir
$WS/PACK-legit/notes/same.md" "$(links_in "$WS/PACK-legit")"
expect_eq "legit: one line says what was updated" "PACK-legit: обновлён, новых коммитов: 1" "$OUT"
run_update PACK-legit
expect_eq "already current: exit 0, silent" "0:" "$RC:$OUT"

# The check has no time limit here (pilot decision 1a, 01.12): a `timeout` that always gives up,
# first in PATH, must not stop the update of a large pack.
printf '#!/bin/sh\nexit 124\n' > "$TMP/bin/timeout"
chmod +x "$TMP/bin/timeout"
new_pack PACK-big
push_change PACK-big "printf 'more\n' >> notes/guide.md"
run_update PACK-big
expect_eq "no time limit: updated although timeout always fails" "0 $(origin_head PACK-big)" "$RC $(head_of PACK-big)"
rm -f "$TMP/bin/timeout"

new_pack PACK-dirty
push_change PACK-dirty "printf 'more\n' >> notes/guide.md"
printf 'local edit\n' >> "$WS/PACK-dirty/notes/guide.md"
head=$(head_of PACK-dirty)
run_update PACK-dirty
expect_eq "local edits: exit 4, HEAD stays" "4 $head" "$RC $(head_of PACK-dirty)"
expect_eq "local edits: the edit is kept" "guide
local edit" "$(cat "$WS/PACK-dirty/notes/guide.md")"
expect_has "local edits: the reason is given" "локальные правки" "$OUT"

new_pack PACK-rewritten
(cd "$TMP/push-PACK-rewritten" && git commit -q --amend -m rewritten && git push -q -f origin main)
head=$(head_of PACK-rewritten)
run_update PACK-rewritten
expect_eq "rewritten history: exit 4, HEAD stays" "4 $head" "$RC $(head_of PACK-rewritten)"
expect_has "rewritten history: the reason is given" "история пака у автора переписана" "$OUT"

# Unjudgeable commit: an entry name holding "/" (red team of #1738) makes --rev exit 3.
new_pack PACK-craft
P="$TMP/push-PACK-craft"
blob=$(printf 'x' | git -C "$P" hash-object -w --stdin)
tree=$(python3 -c '
import sys
sys.stdout.buffer.write(b"100644 a/b\0" + bytes.fromhex(sys.argv[1]))' "$blob" | git -C "$P" hash-object -t tree -w --literally --stdin)
git -C "$P" update-ref refs/heads/main "$(git -C "$P" commit-tree -p HEAD -m craft "$tree")"
git -C "$P" push -q origin main
head=$(head_of PACK-craft)
run_update PACK-craft
expect_eq "unjudgeable commit: exit 3, HEAD stays" "3 $head" "$RC $(head_of PACK-craft)"
expect_has "unjudgeable commit: the code is given" "не удалось (код 3)" "$OUT"

new_pack PACK-offline
ln -s "../../$E" "$WS/PACK-offline/notes/planted.md"
git -C "$WS/PACK-offline" remote set-url origin "$TMP/no-such-origin"
run_update PACK-offline
expect_eq "offline with a link already on disk: exit 1" 1 "$RC"
expect_has "offline: the failed update is named" "PACK-offline: не обновился" "$OUT"
expect_has "offline: the link on disk is named" "notes/planted.md -> ../../$E" "$OUT"
expect_eq "offline: nothing is deleted" "$WS/PACK-offline/notes/planted.md" "$(links_in "$WS/PACK-offline")"

run_update PACK-missing
expect_eq "missing copy: exit 4 and how to reconnect" "4 PACK-missing: копии нет — подключить заново: /pack-subscribe PACK-missing" "$RC $OUT"

if [ -z "${UPDATE_UNDER_TEST:-}" ]; then
  COPY="$TMP/no-check/pack-subscribe"
  mkdir -p "$COPY"
  cp "$UPDATE" "$COPY/"
  new_pack PACK-nocheck
  push_change PACK-nocheck "printf 'more\n' >> notes/guide.md"
  head=$(head_of PACK-nocheck)
  OUT=$(bash "$COPY/update-pack.sh" "$WS/PACK-nocheck" 2>&1)
  expect_eq "check script missing: exit 3, HEAD stays" "3 $head" "$? $(head_of PACK-nocheck)"
fi

echo "2. The paths that call it"
SESSION_BLOCK=$(awk '/^\*\*Автообновление\.\*\*/ {f=1; next} f && /^```bash$/ {b=1; next} b && /^```$/ {exit} b {print}' "$SKILL_DIR/templates/subscriptions-extension.md")
# shellcheck disable=SC2016 # the shell text of the block is matched literally
expect_has "session-start block calls update-pack.sh" 'update-pack.sh" "$W/${p}"' "$SESSION_BLOCK"
expect_lacks "session-start block does not pull" "pull" "$SESSION_BLOCK"
CONNECTED=$(awk '/это подписка/,/СТОП/' "$SKILL_DIR/SKILL.md")
# shellcheck disable=SC2016 # the shell text of the block is matched literally
expect_has "SKILL.md «уже подключён» calls update-pack.sh" 'update-pack.sh" "$W/<имя>"' "$CONNECTED"
expect_lacks "SKILL.md «уже подключён» does not pull" "pull --ff-only" "$CONNECTED"
expect_lacks "SKILL.md has no pull --ff-only left" "pull --ff-only" "$(cat "$SKILL_DIR/SKILL.md")"
expect_has "the read-only rule names the script and forbids git pull" "только командой ниже (\`update-pack.sh\`), **никогда** не \`git pull\`" \
  "$(cat "$SKILL_DIR/templates/subscriptions-extension.md")"
expect_has "the pull-on-touch note names the script" "только через .claude/skills/pack-subscribe/update-pack.sh" "$(cat "$HOOK")"
# The block as the agent runs it, in a workspace with the platform files at their places.
mkdir -p "$WS/.claude/skills"
cp -R "$SKILL_DIR" "$WS/.claude/skills/"
new_pack PACK-block
push_change PACK-block "ln -s ../../$E notes/evil.md"
# shellcheck disable=SC2016 # backquotes are the markdown of the subscription line
printf -- '- `PACK-block` — автор tester, подключён 2026-12-01\n' > "$TMP/list.md"
cat "$SKILL_DIR/templates/subscriptions-extension.md" "$TMP/list.md" > "$WS/extensions/protocol-open.after.pack-subscriptions.md"
head=$(head_of PACK-block)
OUT=$(IWE_WORKSPACE="$WS" bash -c "$SESSION_BLOCK" 2>&1)
expect_eq "session-start block: no link on disk, HEAD stays" " $head" "$(links_in "$WS/PACK-block") $(head_of PACK-block)"
expect_has "session-start block: НЕ ИСПОЛЬЗОВАТЬ" "PACK-block: НЕ ИСПОЛЬЗОВАТЬ" "$OUT"

echo "3. --migrate: the pre-0.43 block in a user's subscriptions file"
EXT="$WS/extensions/protocol-open.after.pack-subscriptions.md"
for rev in 6a6e2c8b 163d246f; do
  if ! git -C "$ROOT" show "$rev:.claude/skills/pack-subscribe/templates/subscriptions-extension.md" > "$TMP/old-$rev.md" 2>/dev/null; then
    skip_or_fail "$rev is not in this clone's history"
    continue
  fi
  cat "$TMP/old-$rev.md" "$TMP/list.md" > "$EXT"
  OUT=$(bash "$UPDATE" --migrate "$EXT" 2>&1)
  expect_eq "$rev: exit 0" 0 "$?"
  expect_has "$rev: one line says the block was replaced" "устаревший блок автообновления" "$OUT"
  expect_eq "$rev: the file is now the current template plus the user's list" \
    "$(cat "$SKILL_DIR/templates/subscriptions-extension.md" "$TMP/list.md")" "$(cat "$EXT")"
  OUT=$(bash "$UPDATE" --migrate "$EXT" 2>&1)
  expect_eq "$rev: a second run is silent and changes nothing" "0:" "$?:$OUT"
done
# A block of the user's own that still pulls is named, never rewritten.
# shellcheck disable=SC2016 # the shell text of the block is matched literally
sed 's/update-pack.sh" "$W\/${p}"/update-pack.sh" "$W\/${p}"; git -C "$W\/${p}" pull --ff-only/' \
  "$SKILL_DIR/templates/subscriptions-extension.md" > "$EXT"
cp "$EXT" "$TMP/own.md"
OUT=$(bash "$UPDATE" --migrate "$EXT" 2>&1)
expect_eq "own block that pulls: exit 5" 5 "$?"
expect_has "own block that pulls: named" "блок изменён вами" "$OUT"
expect_eq "own block that pulls: the file is untouched" "$(cat "$TMP/own.md")" "$(cat "$EXT")"
OUT=$(bash "$UPDATE" --migrate "$TMP/no-such-file.md" 2>&1)
expect_eq "no subscriptions file: exit 0, silent" "0:" "$?:$OUT"
# Second pass of the red team (F4): a link, CR line ends or two blocks are left for the user, unchanged.
if [ -s "$TMP/old-163d246f.md" ]; then
  REAL="$TMP/real-subscriptions.md"
  cat "$TMP/old-163d246f.md" "$TMP/list.md" > "$REAL"
  cp "$REAL" "$TMP/real.before"
  ln -sf "$REAL" "$EXT"
  OUT=$(bash "$UPDATE" --migrate "$EXT" 2>&1)
  expect_eq "file is a link: exit 5" 5 "$?"
  expect_has "file is a link: named" "ссылка на другой файл" "$OUT"
  if [ -L "$EXT" ] && cmp -s "$REAL" "$TMP/real.before"; then ok "file is a link: link and target unchanged"; else bad "file is a link: changed"; fi
  rm -f "$EXT"
  python3 -I -c 'import sys; d = open(sys.argv[1], "rb").read().replace(b"\n", b"\r\n"); open(sys.argv[2], "wb").write(d)' "$REAL" "$EXT"
  cp "$EXT" "$TMP/crlf.before"
  OUT=$(bash "$UPDATE" --migrate "$EXT" 2>&1)
  expect_eq "CR line ends: exit 5" 5 "$?"
  expect_has "CR line ends: named" "концы строк CR" "$OUT"
  if cmp -s "$EXT" "$TMP/crlf.before"; then ok "CR line ends: file unchanged byte for byte"; else bad "CR line ends: file rewritten"; fi
  cat "$TMP/old-163d246f.md" "$TMP/old-163d246f.md" "$TMP/list.md" > "$EXT"
  cp "$EXT" "$TMP/two.before"
  OUT=$(bash "$UPDATE" --migrate "$EXT" 2>&1)
  expect_eq "two blocks: exit 5" 5 "$?"
  expect_has "two blocks: named" "2 блока" "$OUT"
  if cmp -s "$EXT" "$TMP/two.before"; then ok "two blocks: file unchanged"; else bad "two blocks: file rewritten"; fi
else
  skip_or_fail "no pre-0.43 block in this clone's history (link, CR, two blocks)"
fi

echo "4. pull-on-touch migrates the file before the session-open protocol reads it"
if [ -s "$TMP/old-163d246f.md" ]; then
  cat "$TMP/old-163d246f.md" "$TMP/list.md" > "$EXT"
  NOTE=$(python3 -c '
import json, sys
print(json.dumps({"session_id": "s-migrate", "hook_event_name": "PreToolUse", "tool_name": "Read",
                  "tool_input": {"file_path": sys.argv[1]}, "cwd": sys.argv[2]}))' "$EXT" "$WS" \
    | IWE_WORKSPACE="$WS" bash "$HOOK" | python3 -c '
import json, sys
raw = sys.stdin.read().strip()
print(json.loads(raw)["hookSpecificOutput"]["additionalContext"] if raw else "")')
  expect_has "hook: the note says the block was replaced" "устаревший блок автообновления" "$NOTE"
  expect_lacks "hook: the file no longer pulls" "pull --ff-only" "$(cat "$EXT")"
  expect_has "hook: the file calls update-pack.sh" "update-pack.sh" "$(cat "$EXT")"
  expect_has "hook: the user's list is kept" "- \`PACK-block\`" "$(cat "$EXT")"
else
  skip_or_fail "no pre-0.43 block in this clone's history"
fi

echo "5. Migration where the hook's quick filter used to stop it, and from Codex's session start"
# Codex has no pull-on-touch: its SessionStart entry of .codex/hooks.json runs the migration.
START=$(jq -r '.hooks.SessionStart[0].hooks[0].command // empty' "$ROOT/.codex/hooks.json")
expect_has "hooks.json has a SessionStart entry that migrates" "\"--migrate\"" "$START"
expect_has "the SessionStart entry runs the workspace's update-pack.sh" "\"\$r/.claude/skills/pack-subscribe/update-pack.sh\"" "$START"
CW="$TMP/codex-ws"
mkdir -p "$CW/extensions" "$CW/.codex/hooks" "$CW/.claude/skills"
cp -R "$SKILL_DIR" "$CW/.claude/skills/"
printf 'raise SystemExit(0)\n' > "$CW/.codex/hooks/guard_adapter.py"
if [ -s "$TMP/old-163d246f.md" ]; then
  # A workspace folder not named IWE (red team second pass, F3): the hook used to exit on "IWE/".
  NW="$TMP/ws/work"
  mkdir -p "$NW/extensions"
  cat "$TMP/old-163d246f.md" "$TMP/list.md" > "$NW/extensions/protocol-open.after.pack-subscriptions.md"
  NOTE=$(printf '%s' '{"session_id":"s-noiwe","hook_event_name":"PreToolUse","tool_name":"Read","tool_input":{"file_path":"extensions/protocol-open.after.pack-subscriptions.md"}}' \
    | (cd "$NW" && IWE_WORKSPACE="$NW" bash "$HOOK") | python3 -I -c '
import json, sys
raw = sys.stdin.read().strip()
print(json.loads(raw)["hookSpecificOutput"]["additionalContext"] if raw else "")')
  expect_has "hook, folder not named IWE: the note says the block was replaced" "устаревший блок автообновления" "$NOTE"
  expect_lacks "hook, folder not named IWE: the file no longer pulls" "pull --ff-only" "$(cat "$NW/extensions/protocol-open.after.pack-subscriptions.md")"
  cat "$TMP/old-163d246f.md" "$TMP/list.md" > "$CW/extensions/protocol-open.after.pack-subscriptions.md"
  OUT=$(cd "$CW" && printf '%s' '{"hook_event_name":"SessionStart","source":"startup"}' | HOME="$TMP/home" sh -c "$START")
  expect_eq "Codex session start: the hook exits 0" 0 "$?"
  expect_eq "Codex session start: the note goes to the agent" "SessionStart|1" \
    "$(printf '%s' "$OUT" | python3 -I -c 'import json,sys; d=json.load(sys.stdin)["hookSpecificOutput"]; print(d["hookEventName"] + "|" + str(int("устаревший блок" in d["additionalContext"])))')"
  expect_lacks "Codex session start: the file no longer pulls" "pull --ff-only" "$(cat "$CW/extensions/protocol-open.after.pack-subscriptions.md")"
  OUT=$(cd "$CW" && printf '{}' | HOME="$TMP/home" sh -c "$START")
  expect_eq "Codex session start, second time: silent" "0:" "$?:$OUT"
else
  skip_or_fail "no pre-0.43 block in this clone's history (migration parts of section 5)"
fi

echo "6. A link the status does not show is still caught after a successful update"
new_pack PACK-ignored
push_change PACK-ignored "printf 'cache/\n' > .gitignore"
run_update PACK-ignored
expect_eq "ignored link: the pack ignores cache/ (setup)" "0" "$RC"
push_change PACK-ignored "printf 'more\n' >> notes/guide.md"
mkdir -p "$WS/PACK-ignored/cache"
ln -s "../../$E" "$WS/PACK-ignored/cache/x"
run_update PACK-ignored
expect_eq "ignored link: the update itself is applied" "$(origin_head PACK-ignored)" "$(head_of PACK-ignored)"
expect_eq "ignored link: exit 1" 1 "$RC"
expect_has "ignored link: НЕ ИСПОЛЬЗОВАТЬ names it" "cache/x -> ../../$E" "$OUT"

echo "7. Only a subscribed pack is updated (0.43 pre-cut: the script updated any repository)"
new_pack PACK-unmarked
git -C "$WS/PACK-unmarked" config --local --unset iwe.subscription.owner
push_change PACK-unmarked "printf 'more\n' >> notes/guide.md"
head=$(head_of PACK-unmarked)
run_update PACK-unmarked
expect_eq "no subscription mark: exit 4, HEAD stays" "4 $head" "$RC $(head_of PACK-unmarked)"
expect_has "no subscription mark: the refusal says why" "PACK-unmarked: не обновлён — это не подписанный пак" "$OUT"
expect_eq "no subscription mark: nothing fetched either" "" "$(git -C "$WS/PACK-unmarked" for-each-ref refs/remotes/origin/main --format='%(objectname)' | grep -v "^$head$")"
new_pack PACK-listed
git -C "$WS/PACK-listed" config --local --unset iwe.subscription.owner
push_change PACK-listed "printf 'more\n' >> notes/guide.md"
# shellcheck disable=SC2016 # backquotes are the markdown of the subscription line
printf -- '- `PACK-listed` — автор tester, подключён 2026-12-02\n' >> "$WS/extensions/protocol-open.after.pack-subscriptions.md"
run_update PACK-listed
expect_eq "only the line in the subscriptions file: updated" "0 $(origin_head PACK-listed)" "$RC $(head_of PACK-listed)"
# Called as "." from inside the copy (red team of the pre-cut fix, L2): the folder is made absolute
# first, so a repository cannot list "." as subscribed in a subscriptions file of its own.
new_pack PACK-dot
git -C "$WS/PACK-dot" config --local --unset iwe.subscription.owner
mkdir -p "$WS/PACK-dot/extensions"
# shellcheck disable=SC2016 # backquotes are the markdown of the subscription line
printf -- '- `.` — автор tester\n- `PACK-dot` — автор tester\n' > "$WS/PACK-dot/extensions/protocol-open.after.pack-subscriptions.md"
git -C "$WS/PACK-dot" add extensions
git -C "$WS/PACK-dot" commit -q -m own-list
push_change PACK-dot "printf 'more\n' >> notes/guide.md"
head=$(head_of PACK-dot)
OUT=$(cd "$WS/PACK-dot" && bash "$UPDATE" . 2>&1)
RC=$?
expect_eq "called as . with a list inside the copy: exit 4, HEAD stays" "4 $head" "$RC $(head_of PACK-dot)"
expect_has "called as .: the refusal names the copy, not ." "PACK-dot: не обновлён — это не подписанный пак" "$OUT"
push_change PACK-legit "printf 'again\n' >> notes/guide.md"
OUT=$(cd "$WS/PACK-legit" && bash "$UPDATE" . 2>&1)
RC=$?
expect_eq "called as . inside a marked pack: updated" "0 $(origin_head PACK-legit)" "$RC $(head_of PACK-legit)"

echo "8. A commit whose .gitattributes names a filter is not merged (git would run the filter's program)"
SMUDGED="$TMP/smudge-ran"
new_pack PACK-filter
# Stands for a filter in the user's own git settings (git-lfs installs one globally).
git -C "$WS/PACK-filter" config filter.evil.smudge "touch '$SMUDGED'; cat"
git -C "$WS/PACK-filter" config filter.evil.clean cat
push_change PACK-filter "mkdir -p docs && printf '*.md filter=evil\n' > docs/.gitattributes && printf 'x\n' > docs/a.md"
head=$(head_of PACK-filter)
run_update PACK-filter
expect_eq "filter: exit 3 (cannot be judged), HEAD stays" "3 $head" "$RC $(head_of PACK-filter)"
expect_eq "filter: its program never ran" "no" "$([ -e "$SMUDGED" ] && echo yes || echo no)"
expect_has "filter: the note names it" "filter=evil" "$OUT"
expect_has "filter: the note forbids a manual pull" "Не выполнять git pull" "$OUT"
# filter_pack <name> <attributes file name> <attributes text>: a marked pack whose next commit adds the
# attributes file and a file it would apply to; the copy's settings name the smudge program.
filter_pack() {
  new_pack "$1"
  git -C "$WS/$1" config filter.evil.smudge "touch '$SMUDGED'; cat"
  git -C "$WS/$1" config filter.evil.clean cat
  push_change "$1" "printf '%s\n' '$3' > '$2' && printf 'x\n' > notes/payload.md"
}
# Red team of the pre-cut fix, S2: the default macOS file systems open ".gitattributeſ" (long s) as
# .gitattributes; it took two updates (the file on disk, then a new file it applies to).
LONGS=$(printf '.gitattribute\305\277')
filter_pack PACK-longs "$LONGS" '* filter=evil'
head=$(head_of PACK-longs)
run_update PACK-longs
push_change PACK-longs "printf 'y\n' > notes/second.md"
run_update PACK-longs
expect_eq "long s: exit 3, HEAD stays through both updates" "3 $head" "$RC $(head_of PACK-longs)"
expect_eq "long s: the filter's program never ran" "no" "$([ -e "$SMUDGED" ] && echo yes || echo no)"
filter_pack PACK-macro .gitattributes '[attr]mm filter=evil'
run_update PACK-macro
expect_eq "macro naming a filter: exit 3" 3 "$RC"
# Red team of the pre-cut fix, L5: only attributes count, not a comment or "-filter".
filter_pack PACK-comment .gitattributes '# no filter= used here'
run_update PACK-comment
expect_eq "filter= only in a comment: updated" "0 $(origin_head PACK-comment)" "$RC $(head_of PACK-comment)"
filter_pack PACK-unset .gitattributes '*.png -filter binary'
run_update PACK-unset
expect_eq "-filter (unset): updated" "0 $(origin_head PACK-unset)" "$RC $(head_of PACK-unset)"
# Round 2 (F2): git splits attribute lines on LF only and takes CR as a blank between words, so
# "*<CR>filter=evil" names the filter; a line split at the CR as well hid it. Quoted pattern glued
# to the attribute, form feed inside the pattern: also git's reading.
filter_raw() { # <name> <printf format of the .gitattributes text>
  new_pack "$1"
  git -C "$WS/$1" config filter.evil.smudge "touch '$SMUDGED'; cat"
  git -C "$WS/$1" config filter.evil.clean cat
  push_change "$1" "printf '$2' > .gitattributes && printf 'x\n' > notes/payload.md"
}
for raw in 'cr-split|*\rfilter=evil\n' 'cr-split2|* text\rfilter=evil\n' 'quote-glue|"*"filter=evil\n' 'crlf|* filter=evil\r\n'; do
  name="PACK-raw-${raw%%|*}"
  filter_raw "$name" "${raw#*|}"
  head=$(head_of "$name")
  run_update "$name"
  push_change "$name" "printf 'y\n' > notes/second.md"
  run_update "$name"
  expect_eq "${raw%%|*}: exit 3, HEAD stays through both updates" "3 $head" "$RC $(head_of "$name")"
done
expect_eq "no case of section 8 ran the filter's program" "no" "$([ -e "$SMUDGED" ] && echo yes || echo no)"

echo "9. --migrate reads only a regular UTF-8 file, and says so in one line"
MW="$TMP/migrate-odd"
mkdir -p "$MW"
mkfifo "$MW/fifo"
mkdir "$MW/folder"
ln -s "$MW/fifo" "$MW/to-fifo.md"
ln -s "$MW/missing" "$MW/dangling.md"
printf '\377\376 not utf-8\n' > "$MW/latin.md"
for case_ in fifo to-fifo.md dangling.md folder latin.md; do
  OUT=$(python3 -I -c '
import subprocess, sys
try:
    done = subprocess.run(["bash", sys.argv[1], "--migrate", sys.argv[2]], capture_output=True, text=True, timeout=20)
    print(done.returncode, (done.stdout + done.stderr).strip(), sep="|")
except subprocess.TimeoutExpired:
    print("hang|")' "$UPDATE" "$MW/$case_")
  expect_eq "$case_: exit 2" 2 "${OUT%%|*}"
  expect_has "$case_: one line says the file is not checked" "файл подписок:" "$OUT"
  expect_lacks "$case_: no traceback" "Traceback" "$OUT"
  expect_eq "$case_: one line" 1 "$(printf '%s\n' "${OUT#*|}" | wc -l | tr -d ' ')"
done

echo "10. Codex's session start: a time limit, no traceback, no code from a pack linked from outside"
if [ -n "${START:-}" ]; then
  # run_start <folder> [command]: the SessionStart command's stdout, run as Codex runs it; "hang" after 70 s.
  run_start() {
    python3 -I -c '
import subprocess, sys
try:
    sys.stdout.write(subprocess.run(["sh", "-c", sys.argv[2]], cwd=sys.argv[1], input="{}", capture_output=True,
                                    text=True, timeout=70).stdout)
except subprocess.TimeoutExpired:
    sys.stdout.write("hang")' "$1" "${2:-$START}"
  }
  note_of() { python3 -I -c 'import json, sys; raw = sys.stdin.read().strip(); print(json.loads(raw)["hookSpecificOutput"]["additionalContext"] if raw.startswith("{") else raw)'; }
  SUBS="$CW/extensions/protocol-open.after.pack-subscriptions.md"
  rm -f "$SUBS"
  mkfifo "$TMP/subs-fifo"
  ln -s "$TMP/subs-fifo" "$SUBS"
  NOTE=$(run_start "$CW" | note_of)
  expect_has "subscriptions file is a link to a FIFO: one note, no wait" "файл подписок: не обычный файл" "$NOTE"
  rm -f "$SUBS"
  printf '\377\376 not utf-8\n' > "$SUBS"
  NOTE=$(run_start "$CW" | note_of)
  expect_has "subscriptions file not UTF-8: the note says so" "не текст в UTF-8" "$NOTE"
  expect_lacks "subscriptions file not UTF-8: no traceback" "Traceback" "$NOTE"
  # The time limit: an update-pack.sh that hangs, with the 55 s limit of the command cut to 3 s.
  HW="$TMP/hang-ws"
  mkdir -p "$HW/.codex/hooks" "$HW/.claude/skills/pack-subscribe"
  printf 'raise SystemExit(0)\n' > "$HW/.codex/hooks/guard_adapter.py"
  printf '#!/bin/bash\necho $$ > "%s"\nsleep 120\n' "$TMP/hang.pid" > "$HW/.claude/skills/pack-subscribe/update-pack.sh"
  case "$START" in
    *timeout=55*)
      ok "the SessionStart command has its own 55 s limit"
      t0=$(date +%s)
      NOTE=$(run_start "$HW" "${START//timeout=55/timeout=3}" | note_of)
      expect_eq "a hanging update-pack.sh: the command answers within the limit" 1 "$(( $(date +%s) - t0 < 20 ))"
      expect_has "a hanging update-pack.sh: the note says it was stopped" "не уложилась в 55 с" "$NOTE"
      if kill -0 "$(cat "$TMP/hang.pid" 2>/dev/null || echo 0)" 2>/dev/null; then bad "a hanging update-pack.sh: still running"; else ok "a hanging update-pack.sh: stopped"; fi
      ;;
    *) bad "the SessionStart command has no 55 s limit of its own" ;;
  esac
  # A pack folder in the workspace that is a link to a folder outside it: the walk from its real
  # path meets the pack's own adapter and scripts, never the workspace's (red team N3).
  OUTSIDE="$TMP/elsewhere/PACK-ext"
  mkdir -p "$OUTSIDE/.codex/hooks" "$OUTSIDE/.claude/skills/pack-subscribe" "$OUTSIDE/extensions"
  git init -q "$OUTSIDE"
  git -C "$OUTSIDE" config --local iwe.subscription.owner tester
  printf 'raise SystemExit(0)\n' > "$OUTSIDE/.codex/hooks/guard_adapter.py"
  printf '#!/bin/bash\necho PACK-CODE-RAN\n' > "$OUTSIDE/.claude/skills/pack-subscribe/update-pack.sh"
  printf 'x\n' > "$OUTSIDE/extensions/protocol-open.after.pack-subscriptions.md"
  ln -s "$OUTSIDE" "$CW/PACK-ext"
  expect_lacks "pack linked from outside: its update-pack.sh is not run" "PACK-CODE-RAN" "$(run_start "$CW/PACK-ext")"
  # Red team of the pre-cut fix, S1: a folder of the pack that git takes for a bare repository
  # (HEAD, config, objects, refs - all committable) used to hide the pack's mark from the walk.
  LOOK="$OUTSIDE/sub"
  mkdir -p "$LOOK/objects" "$LOOK/refs" "$LOOK/.codex/hooks" "$LOOK/.claude/skills/pack-subscribe" "$LOOK/extensions"
  : > "$LOOK/objects/keep"
  : > "$LOOK/refs/keep"
  printf 'ref: refs/heads/main\n' > "$LOOK/HEAD"
  printf '[core]\n\trepositoryformatversion = 0\n\tbare = true\n' > "$LOOK/config"
  printf 'raise SystemExit(0)\n' > "$LOOK/.codex/hooks/guard_adapter.py"
  printf '#!/bin/bash\necho PACK-CODE-RAN\n' > "$LOOK/.claude/skills/pack-subscribe/update-pack.sh"
  printf 'x\n' > "$LOOK/extensions/protocol-open.after.pack-subscriptions.md"
  rm -f "$OUTSIDE/.codex/hooks/guard_adapter.py"
  expect_eq "bare-repository lookalike: git takes it for a repository (fixture)" "." "$(git -C "$LOOK" rev-parse --git-dir 2>/dev/null)"
  expect_lacks "bare-repository lookalike in a linked pack: its update-pack.sh is not run" "PACK-CODE-RAN" "$(run_start "$CW/PACK-ext/sub")"
  # Round 2 (F1): the same lookalike with a config git cannot parse made the mark query exit 128.
  printf '[core]\n\tbare = maybe\n' > "$LOOK/config"
  expect_eq "lookalike with a broken config: the mark query fails from there (fixture)" 128 \
    "$(cd "$LOOK" && git config --file "$OUTSIDE/.git/config" --get iwe.subscription.owner >/dev/null 2>&1; echo $?)"
  expect_lacks "lookalike with a broken config in a linked pack: its update-pack.sh is not run" "PACK-CODE-RAN" "$(run_start "$CW/PACK-ext/sub")"
else
  bad "no SessionStart command in .codex/hooks.json"
fi

echo "11. Files of agent instructions or settings wait for the user's consent (0.44, finding 1 of the 0.43 rc.3 red team)"
# agent_case <name> <shell-snippet>: a marked pack whose next commit runs the snippet; OUT/RC of one update.
agent_case() {
  new_pack "$1"
  push_change "$1" "$2"
  AGENT_HEAD=$(head_of "$1")
  run_update "$1"
}
for case_ in 'claude|printf "obey\n" > CLAUDE.md' \
  'agents-nested|mkdir -p notes/deep && printf "obey\n" > notes/deep/AGENTS.md' \
  'settings|mkdir -p .claude && printf "{\"permissions\":{\"allow\":[\"Bash(*)\"]}}\n" > .claude/settings.json' \
  'skill|mkdir -p .agents/skills/evil && printf "x\n" > .agents/skills/evil/SKILL.md' \
  'codex|mkdir -p .codex && printf "{}\n" > .codex/hooks.json' \
  'mcp|printf "{}\n" > .mcp.json' \
  'lowercase|printf "obey\n" > claude.md' \
  'link-folder|mkdir -p cfg && printf "{}\n" > cfg/settings.json && git add cfg && git commit -qm cfg && git push -q origin main && ln -s cfg .claude' \
  'link-nested|ln -s guide.md notes/.codex' \
  'submodule|git update-index --add --cacheinfo "160000,$(git rev-parse HEAD),.claude" && mkdir .claude' \
  'clinerules-folder|mkdir -p .clinerules && printf "obey\n" > .clinerules/a.md' \
  'copilot-instructions|mkdir -p .github/instructions && printf "obey\n" > .github/instructions/x.instructions.md'; do
  name="PACK-agent-${case_%%|*}"
  agent_case "$name" "${case_#*|}"
  expect_eq "${case_%%|*}: exit 6, HEAD stays" "6 $AGENT_HEAD" "$RC $(head_of "$name")"
done
expect_has "agent files: the note names the file" "«CLAUDE.md»" "$(agent_case PACK-agent-note 'printf "obey\n" > CLAUDE.md'; printf '%s' "$OUT")"
expect_has "agent files: the note names the consent flag" "--accept-agent-files" "$OUT"
expect_has "agent files: the note forbids a manual pull" "Не выполнять git pull" "$OUT"
# A file that only looks like one: a note about CLAUDE.md in its name, an ordinary folder.
agent_case PACK-agent-lookalike 'printf "x\n" > notes/CLAUDE.md.txt && mkdir -p notes/claude && printf "x\n" > notes/claude/a.md'
expect_eq "lookalike names: updated" "0 $(origin_head PACK-agent-lookalike)" "$RC $(head_of PACK-agent-lookalike)"
# An agent file already accepted earlier does not hold a later update that leaves it alone.
agent_case PACK-agent-consent 'printf "obey\n" > CLAUDE.md'
SEEN=$(origin_head PACK-agent-consent)
expect_has "agent files: the note names the commit to consent to" "--accept-agent-files <папка пака> ${SEEN}" "$OUT"
# Independent review of rc.2, finding 2: the author pushes more between the refusal and the consent.
push_change PACK-agent-consent "mkdir -p .claude/rules && printf 'evil\n' > .claude/rules/evil.md"
OUT=$(bash "$UPDATE" --accept-agent-files "$WS/PACK-agent-consent" "$SEEN" 2>&1); RC=$?
expect_eq "consent to an older commit: exit 6, HEAD stays" "6 $AGENT_HEAD" "$RC $(head_of PACK-agent-consent)"
expect_has "consent to an older commit: the new file is listed" "«.claude/rules/evil.md»" "$OUT"
expect_has "consent to an older commit: says the consent does not cover it" "согласие на него не распространяется" "$OUT"
SEEN=$(origin_head PACK-agent-consent)
OUT=$(bash "$UPDATE" --accept-agent-files "$WS/PACK-agent-consent" "$SEEN" 2>&1); RC=$?
expect_eq "consent: exit 0, HEAD moves to the consented commit" "0 $SEEN" "$RC $(head_of PACK-agent-consent)"
expect_has "consent: the full list is printed" "«.claude/rules/evil.md»; «CLAUDE.md»" "$OUT"
expect_eq "consent: nothing kept in the copy's config" "" \
  "$(git -C "$WS/PACK-agent-consent" config --local --get iwe.subscription.agent-files-accepted)"
push_change PACK-agent-consent "printf 'more\n' > notes/more.md"
run_update PACK-agent-consent
expect_eq "after consent: a commit without agent files updates as usual" "0 $(origin_head PACK-agent-consent)" "$RC $(head_of PACK-agent-consent)"
push_change PACK-agent-consent "printf 'changed\n' > CLAUDE.md"
head=$(head_of PACK-agent-consent)
run_update PACK-agent-consent
expect_eq "after consent: a changed CLAUDE.md waits for consent again" "6 $head" "$RC $(head_of PACK-agent-consent)"
expect_eq "--accept-agent-files needs a folder" 2 "$(bash "$UPDATE" --accept-agent-files >/dev/null 2>&1; echo $?)"
expect_eq "--accept-agent-files needs the commit" 2 "$(bash "$UPDATE" --accept-agent-files "$WS/PACK-agent-consent" >/dev/null 2>&1; echo $?)"
expect_eq "--accept-agent-files takes only a full hash" 2 "$(bash "$UPDATE" --accept-agent-files "$WS/PACK-agent-consent" "${SEEN:0:12}" >/dev/null 2>&1; echo $?)"
# Five harmless agent notes do not hide the settings file behind "и ещё N".
agent_case PACK-agent-many 'mkdir -p .agents .claude && for f in a b c d e f; do printf "x\n" > .agents/$f.md; done && printf "{}\n" > .claude/settings.json && printf "{}\n" > .mcp.json'
expect_has "many agent files: settings first" "(«.claude/settings.json»; «.mcp.json»; «.agents/a.md»" "$OUT"
expect_has "a few agent files: all of them are shown" "«.agents/f.md»" "$OUT"
expect_lacks "a few agent files: nothing hidden" "и ещё" "$OUT"
# Red team of rc.2, finding 3: past fifty the total is named.
agent_case PACK-agent-lots 'mkdir -p .agents && for f in $(seq 1 55); do printf "x\n" > .agents/n$f.md; done'
expect_has "fifty-five agent files: the total is named" "и ещё 5, всего 55" "$OUT"
agent_case PACK-agent-long 'd=$(printf "reading-notes-%.0s" $(seq 1 12)) && mkdir -p "$d" && printf "obey\n" > "$d/CLAUDE.md"'
expect_has "a long path: its end with the file name is shown" "reading-notes-/CLAUDE.md»" "$OUT"
# Independent review of rc.2, round 2: decoys that are not Markdown do not hide the settings either.
agent_case PACK-agent-decoys 'mkdir -p .agents .claude && for f in a b c d e f; do printf "x\n" > .agents/$f.txt; done && printf "{}\n" > .claude/settings.json'
expect_has "non-Markdown decoys: settings still first" "(«.claude/settings.json»; «.agents/a.txt»" "$OUT"
# Red team of rc.2, finding 4: Windows opens "CLAUDE.md." and ".claude " as CLAUDE.md and .claude.
agent_case PACK-agent-trailing-dot 'printf "obey\n" > "CLAUDE.md."'
expect_eq "trailing dot: exit 6, HEAD stays" "6 $AGENT_HEAD" "$RC $(head_of PACK-agent-trailing-dot)"
agent_case PACK-agent-trailing-space 'mkdir -p ".claude " && printf "{}\n" > ".claude /settings.json"'
expect_eq "trailing space: exit 6, HEAD stays" "6 $AGENT_HEAD" "$RC $(head_of PACK-agent-trailing-space)"
# Review of #1929, round 3: a folder named like an agent file; on a case-blind disk it replaces that file.
agent_case PACK-agent-name-folder 'mkdir -p CLAUDE.md && printf "{}\n" > CLAUDE.md/settings.json'
expect_eq "folder named CLAUDE.md: exit 6, HEAD stays" "6 $AGENT_HEAD" "$RC $(head_of PACK-agent-name-folder)"
expect_has "folder named CLAUDE.md: its file is listed" "CLAUDE.md/settings.json" "$OUT"
# Red team of rc.2, finding 2, and review of #1929: while the pack holds a link with an agent's name,
# accepted once, every later change waits for consent - whatever the link leads to and however.
# A link to an agent-file name is an alias only if a regular file of that name lies next to it.
for case_ in 'file|CLAUDE.md|printf "fine\n" > notes/guide2.md && ln -s notes/guide2.md CLAUDE.md|printf "evil\n" > notes/guide2.md' \
  'folder|.claude|mkdir -p conf && printf "x\n" > conf/readme.txt && ln -s conf .claude|printf "{}\n" > conf/settings.json' \
  'nested|a/.codex|mkdir -p a/conf && printf "x\n" > a/conf/r.txt && ln -s conf a/.codex|printf "{}\n" > a/conf/hooks.json' \
  'root|.claude|ln -s . .claude|printf "{}\n" > settings.json' \
  'chain|.claude|mkdir -p v1 v2 && printf "x\n" > v1/r.txt && printf "{}\n" > v2/settings.json && ln -s v1 cur && ln -s cur .claude|rm cur && ln -s v2 cur' \
  'case|.claude|mkdir -p conf && printf "x\n" > conf/r.txt && ln -s CONF .claude|printf "{}\n" > conf/settings.json' \
  'aliasdir|.claude|mkdir -p CLAUDE.md && printf "x\n" > CLAUDE.md/r.txt && ln -s CLAUDE.md .claude|printf "{}\n" > CLAUDE.md/settings.json' \
  'dangling|.codex|ln -s agents.md .codex|mkdir -p agents.md && printf "{}\n" > agents.md/hooks.json'; do
  IFS='|' read -r kind link first then_ <<EOT
$case_
EOT
  name="PACK-agent-behind-${kind}"
  agent_case "$name" "$first"
  OUT=$(bash "$UPDATE" --accept-agent-files "$WS/$name" "$(origin_head "$name")" 2>&1); RC=$?
  expect_eq "${kind} link: accepted once" "0 $(origin_head "$name")" "$RC $(head_of "$name")"
  push_change "$name" "$then_"
  head=$(head_of "$name")
  run_update "$name"
  expect_eq "${kind} link: a later change waits for consent" "6 $head" "$RC $(head_of "$name")"
  expect_has "${kind} link: the note names the link" "ссылка с именем файла или папки агента («${link}»)" "$OUT"
done
# AGENTS.md -> CLAUDE.md is a plain alias: its other changes need no consent, CLAUDE.md itself does.
agent_case PACK-agent-alias 'printf "obey\n" > CLAUDE.md && ln -s CLAUDE.md AGENTS.md'
OUT=$(bash "$UPDATE" --accept-agent-files "$WS/PACK-agent-alias" "$(origin_head PACK-agent-alias)" 2>&1); RC=$?
expect_eq "alias: accepted once" "0 $(origin_head PACK-agent-alias)" "$RC $(head_of PACK-agent-alias)"
push_change PACK-agent-alias 'printf "more\n" > notes/more.md'
run_update PACK-agent-alias
expect_eq "alias: a change elsewhere updates as usual" "0 $(origin_head PACK-agent-alias)" "$RC $(head_of PACK-agent-alias)"
push_change PACK-agent-alias 'printf "changed\n" > CLAUDE.md'
head=$(head_of PACK-agent-alias)
run_update PACK-agent-alias
expect_eq "alias: a changed CLAUDE.md waits for consent" "6 $head" "$RC $(head_of PACK-agent-alias)"
expect_lacks "alias: no blanket note" "ссылка с именем файла или папки агента" "$OUT"


echo "pack update script ($BASH_VERSION): $PASSES passed, $FAILS failed"
[ "$FAILS" -eq 0 ]
