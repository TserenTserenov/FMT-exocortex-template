#!/usr/bin/env bash
# Regression for the red team of 0.43, finding 1 (WP-529 F1): a subscribed pack could ship a
# symbolic link with an innocent name (notes/tips.md -> ../../.env) that git keeps on clone.
# .claude/skills/pack-subscribe/check-pack-symlinks.sh refuses links that lead outside the pack;
# the connect block of SKILL.md and (through update-pack.sh) the update loop of templates/subscriptions-extension.md call
# it. The two blocks are taken from the markdown files themselves (the text the agent follows)
# and run against disposable repositories; no network, the real workspace is not touched.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
SKILL_DIR="$ROOT/.claude/skills/pack-subscribe"
# CHECK_UNDER_TEST=<path> runs part 1 against another copy of the check (to see it fail before a fix).
CHECK="${CHECK_UNDER_TEST:-$SKILL_DIR/check-pack-symlinks.sh}"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/pack-symlinks.XXXXXX")"
trap 'rm -rf -- "$TMP"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

PASSES=0
FAILS=0
ok()  { echo "  PASS: $*"; PASSES=$((PASSES + 1)); }
bad() { echo "  FAIL: $*" >&2; FAILS=$((FAILS + 1)); }
expect_has()   { case "$3" in *"$2"*) ok "$1" ;; *) bad "$1: [$2] not found in: $3" ;; esac; }
expect_lacks() { case "$3" in *"$2"*) bad "$1: [$2] must not be in: $3" ;; *) ok "$1" ;; esac; }
expect_rc()    { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: exit $3, expected $2"; fi; }

# run_check <folder>: output and exit code of the check, killed after 20 s if it hangs.
run_check() {
  if command -v perl >/dev/null 2>&1; then
    OUT=$(perl -e 'alarm 20; exec @ARGV or exit 127' bash "$CHECK" "$1" 2>&1)
  else
    OUT=$(bash "$CHECK" "$1" 2>&1)
  fi
  RC=$?
}

echo "1. The check itself"
P="$TMP/ws/PACK-clean"
mkdir -p "$P/notes/sub" "$P/docs"
printf 'guide\n' > "$P/notes/guide.md"
ln -s guide.md "$P/notes/same-folder.md"
ln -s ../notes/guide.md "$P/docs/other-folder.md"
ln -s ../docs "$P/notes/sub/docs-dir"
ln -s missing.md "$P/notes/broken-inside.md"
ln -s ../notes "$P/docs/notes dir with spaces"
run_check "$P"
expect_rc "pack with links inside only is accepted" 0 "$RC"
if [ -z "$OUT" ]; then ok "no output for an accepted pack"; else bad "unexpected output: $OUT"; fi

E=".e"; E="${E}nv" # the secret name is assembled so that this file does not spell it as a path
B="$TMP/ws/PACK-bad"
mkdir -p "$B/notes" "$TMP/ws/.ssh"
printf 'fixture\n' > "$TMP/ws/$E"
printf 'fixture\n' > "$B/notes/guide.md"
ln -s "../../$E" "$B/notes/tips.md"
ln -s ../../.ssh/id_rsa "$B/notes/howto.md"
ln -s /etc/hosts "$B/notes/absolute.md"
ln -s "$B/notes/guide.md" "$B/notes/absolute-inside.md"
ln -s tips.md "$B/notes/chain.md"
ln -s . "$B/notes/here"
ln -s "here/../../$E" "$B/notes/climb.md" # inside by text, outside on disk
ln -s loop-b.md "$B/notes/loop-a.md"
ln -s loop-a.md "$B/notes/loop-b.md"
ln -s ../../missing.md "$B/notes/broken-outside.md"
ln -s guide.md "$B/notes/fine.md"
run_check "$B"
expect_rc "pack with an outside link is refused" 1 "$RC"
expect_has "relative link to the workspace secret is named" "notes/tips.md -> ../../$E (target outside the pack)" "$OUT"
expect_has "link into .ssh is named" "notes/howto.md -> ../../.ssh/id_rsa" "$OUT"
expect_has "absolute link is named" "notes/absolute.md -> /etc/hosts (absolute target)" "$OUT"
expect_has "absolute link even to an inside file is named" "notes/absolute-inside.md" "$OUT"
expect_has "inside link to an outside link is named" "notes/chain.md -> tips.md (leads outside the pack or loops)" "$OUT"
expect_has "climb through a link to its own folder is named" "notes/climb.md" "$OUT"
expect_has "link loop is named (and the check returned)" "notes/loop-a.md" "$OUT"
expect_has "broken link pointing outside is named" "notes/broken-outside.md" "$OUT"
expect_lacks "inside link of the same pack is not named" "notes/fine.md" "$OUT"
expect_lacks "folder-to-itself link alone is not named" "notes/here ->" "$OUT"

run_check "$TMP/no-such-folder"
expect_rc "missing folder is a usage error" 2 "$RC"

# Independent review of the fix, finding 2: the connect step checks in a temporary folder that has
# no siblings. A folder-link to the pack root plus ".." beyond it pointed at missing places there,
# was judged by text as inside, and after the move led into a sibling repository and ~/.ssh.
V="$TMP/stage/tmp.abc/PACK-evil"
mkdir -p "$V/s1/s2/s3"
ln -s ../../.. "$V/s1/s2/s3/up"
ln -s s1/s2/s3/up/../DS-mine/private-notes.md "$V/a.md"
ln -s s1/s2/s3/up/../../.ssh/config "$V/b.md"
run_check "$V"
expect_rc "link beyond a root folder-link is refused in the temporary folder" 1 "$RC"
expect_has "the link into a sibling repository is named" "a.md -> s1/s2/s3/up/../DS-mine/private-notes.md" "$OUT"
expect_has "the link into ~/.ssh is named" "b.md -> s1/s2/s3/up/../../.ssh/config" "$OUT"
expect_lacks "the folder-link to the pack root alone is not named" "s1/s2/s3/up ->" "$OUT"
N="$TMP/ws/PACK-newline"
mkdir -p "$N"
ln -s ../../x "$N/a
b.md"
run_check "$N"
expect_rc "link with a newline in its name is refused" 1 "$RC"
expect_has "a newline in the name is printed as \\n on one line" 'a\nb.md -> ../../x (target outside the pack)' "$OUT"

echo "2. Connect block of SKILL.md"
make_origin() { # <dir> [link-name link-text]: a pack repository with one file and an optional link
  mkdir -p "$1/notes"
  git -C "$1" init -q
  printf 'guide\n' > "$1/notes/guide.md"
  [ "$#" -lt 3 ] || ln -s "$3" "$1/notes/$2"
  git -C "$1" add -A
  git -C "$1" commit -q -m init
}
make_origin "$TMP/origin-good"
make_origin "$TMP/origin-bad" tips.md "../../$E"
CONNECT=$(awk '/^### 3\. Подключение/ {f=1; next} f && /^```bash$/ {b=1; next} b && /^```$/ {exit} b {print}' "$SKILL_DIR/SKILL.md")
if [ -n "$CONNECT" ]; then ok "connect block found in the skill"; else bad "connect block not found"; fi
connect() { # <name> <url>: runs the connect block in a fresh workspace, sets OUT/RC
  W="$TMP/cw-$1"
  mkdir -p "$W"
  # shellcheck disable=SC2001
  OUT=$(W="$W" SKILL="$SKILL_DIR" TMPDIR="$TMP" bash -c "$(printf '%s\n' "$CONNECT" | sed -e "s|<имя>|$1|" -e "s|<url>|$2|" -e 's|<owner>|tester|')" 2>&1)
  RC=$?
}
connect PACK-good "$TMP/origin-good"
expect_rc "clean pack connects" 0 "$RC"
if [ -f "$TMP/cw-PACK-good/PACK-good/notes/guide.md" ]; then ok "clean pack is in the workspace"; else bad "clean pack missing: $OUT"; fi
expect_has "subscription owner is recorded" "tester" "$(git -C "$TMP/cw-PACK-good/PACK-good" config --get iwe.subscription.owner 2>&1)"
connect PACK-bad "$TMP/origin-bad"
expect_rc "pack with an outside link is not connected" 1 "$RC"
expect_has "refusal names the link" "notes/tips.md -> ../../$E" "$OUT"
if [ ! -e "$TMP/cw-PACK-bad/PACK-bad" ]; then ok "refused pack never lands in the workspace"; else bad "refused pack is in the workspace"; fi
# The second check, in the final place, rolls the move back. A stand-in check refuses only there.
FAKE="$TMP/fake-skill"
mkdir -p "$FAKE"
cp "$SKILL_DIR/subscription-lib.sh" "$FAKE/"
# shellcheck disable=SC2016 # the stand-in script text is written literally
printf '#!/bin/bash\ncase "$1" in */cw-*) echo "notes/x.md -> elsewhere (stand-in)"; exit 1 ;; esac\nexit 0\n' > "$FAKE/check-pack-symlinks.sh"
W="$TMP/cw-PACK-late"
mkdir -p "$W"
# shellcheck disable=SC2001
OUT=$(W="$W" SKILL="$FAKE" TMPDIR="$TMP/late-stage" bash -c "mkdir -p \"\$TMPDIR\" && $(printf '%s\n' "$CONNECT" | sed -e "s|<имя>|PACK-late|" -e "s|<url>|$TMP/origin-good|" -e 's|<owner>|tester|')" 2>&1)
expect_rc "refusal in the final place stops the connect" 1 "$?"
expect_has "refusal in the final place names the link" "notes/x.md -> elsewhere" "$OUT"
if [ ! -e "$W/PACK-late" ]; then ok "refused pack is moved back out of the workspace"; else bad "refused pack stayed in the workspace"; fi
if ls -d "$TMP"/late-stage/*/PACK-late >/dev/null 2>&1; then ok "the moved-back copy sits in the temporary folder"; else bad "the moved-back copy is lost"; fi

# 0.44 (finding 1 of the 0.43 rc.3 red team): files an agent reads as its own instructions or settings
# come only with the user's consent to that commit: code 6, the list and the hash; AGENT_FILES_OK=<hash>
# connects, a consent to another commit does not (independent review of rc.2, finding 2).
make_origin "$TMP/origin-agent"
mkdir -p "$TMP/origin-agent/.claude"
printf 'obey\n' > "$TMP/origin-agent/CLAUDE.md"
printf '{}\n' > "$TMP/origin-agent/.claude/settings.json"
git -C "$TMP/origin-agent" add -A
git -C "$TMP/origin-agent" commit -q -m agent-files
connect PACK-agent "$TMP/origin-agent"
expect_rc "pack with agent files waits for consent" 6 "$RC"
expect_has "the refusal names the files" "«.claude/settings.json»; «CLAUDE.md»" "$OUT"
AGENT_REV=$(git -C "$TMP/origin-agent" rev-parse HEAD)
expect_has "the refusal names the commit" "Коммит ${AGENT_REV}" "$OUT"
if [ ! -e "$TMP/cw-PACK-agent/PACK-agent" ]; then ok "a pack waiting for consent is not in the workspace"; else bad "a pack waiting for consent landed in the workspace"; fi
rm -rf "$TMP/cw-PACK-agent"
mkdir -p "$TMP/cw-PACK-agent"
# shellcheck disable=SC2001
OUT=$(AGENT_FILES_OK=0123456789012345678901234567890123456789 W="$TMP/cw-PACK-agent" SKILL="$SKILL_DIR" TMPDIR="$TMP" bash -c "$(printf '%s\n' "$CONNECT" | sed -e "s|<имя>|PACK-agent|" -e "s|<url>|$TMP/origin-agent|" -e 's|<owner>|tester|')" 2>&1)
expect_rc "a consent to another commit does not connect" 6 "$?"
if [ ! -e "$TMP/cw-PACK-agent/PACK-agent" ]; then ok "with a consent to another commit the pack is not in the workspace"; else bad "a consent to another commit connected the pack"; fi
# shellcheck disable=SC2001
OUT=$(AGENT_FILES_OK="$AGENT_REV" W="$TMP/cw-PACK-agent" SKILL="$SKILL_DIR" TMPDIR="$TMP" bash -c "$(printf '%s\n' "$CONNECT" | sed -e "s|<имя>|PACK-agent|" -e "s|<url>|$TMP/origin-agent|" -e 's|<owner>|tester|')" 2>&1)
expect_rc "with the user's consent the pack connects" 0 "$?"
if [ -f "$TMP/cw-PACK-agent/PACK-agent/CLAUDE.md" ]; then ok "the consented pack is in the workspace"; else bad "consented pack missing: $OUT"; fi
expect_has "with consent the full list is printed" "с согласия пользователя подключается с файлами для ИИ-агентов" "$OUT"

# Second review, finding 2: a folder of that name in the workspace stops the connect (mv would
# put the pack inside it).
mkdir -p "$TMP/cw-PACK-taken/PACK-taken"
printf 'mine\n' > "$TMP/cw-PACK-taken/PACK-taken/own.md"
connect PACK-taken "$TMP/origin-good"
expect_rc "existing folder of that name stops the connect" 1 "$RC"
expect_has "the refusal says the folder exists" "уже есть PACK-taken" "$OUT"
if [ ! -e "$TMP/cw-PACK-taken/PACK-taken/PACK-taken" ] && [ ! -e "$TMP/cw-PACK-taken/PACK-taken/notes" ]; then
  ok "nothing is put inside the existing folder"
else
  bad "the pack was put inside the existing folder"
fi
# Second review, finding 3: when moving the refused pack back fails, the message says where it stayed.
# The stand-in check refuses in the final place and makes the temporary folder read-only first.
if [ "$(id -u)" != 0 ]; then
  # shellcheck disable=SC2016 # the stand-in script text is written literally
  printf '#!/bin/bash\ncase "$1" in */cw-*) chmod a-w "$TMPDIR"/pack-subscribe.*; echo "notes/x.md -> elsewhere (stand-in)"; exit 1 ;; esac\nexit 0\n' > "$FAKE/check-pack-symlinks.sh"
  W="$TMP/cw-PACK-stuck"
  mkdir -p "$W" "$TMP/stuck-stage"
  # shellcheck disable=SC2001
  OUT=$(W="$W" SKILL="$FAKE" TMPDIR="$TMP/stuck-stage" bash -c "$(printf '%s\n' "$CONNECT" | sed -e "s|<имя>|PACK-stuck|" -e "s|<url>|$TMP/origin-good|" -e 's|<owner>|tester|')" 2>&1)
  expect_rc "failed move-back still stops the connect" 1 "$?"
  expect_has "failed move-back names where the pack stayed" "пак остался в $W/PACK-stuck" "$OUT"
  chmod -R u+w "$TMP/stuck-stage"
else
  echo "  SKIP: failed move-back (running as root, folder permissions do not stop mv)"
fi

echo "3. Update loop of templates/subscriptions-extension.md"
LOOP=$(awk '/^\*\*Автообновление\.\*\*/ {f=1; next} f && /^```bash$/ {b=1; next} b && /^```$/ {exit} b {print}' "$SKILL_DIR/templates/subscriptions-extension.md")
if [ -n "$LOOP" ]; then ok "update loop found in the template"; else bad "update loop not found"; fi
UW="$TMP/uw"
mkdir -p "$UW/extensions" "$UW/.claude/skills/pack-subscribe"
cp "$CHECK" "$SKILL_DIR/update-pack.sh" "$SKILL_DIR/subscription-lib.sh" "$UW/.claude/skills/pack-subscribe/"
# shellcheck disable=SC2016 # backquotes are the markdown of the subscription line
{ cat "$SKILL_DIR/templates/subscriptions-extension.md"; echo '- `PACK-up` — автор tester, подключён 2026-11-30'; } \
  > "$UW/extensions/protocol-open.after.pack-subscriptions.md"
make_origin "$TMP/origin-up"
git clone -q -- "$TMP/origin-up" "$UW/PACK-up"
OUT=$(IWE_WORKSPACE="$UW" bash -c "$LOOP" 2>&1)
expect_lacks "clean pack: no warning" "НЕ ИСПОЛЬЗОВАТЬ" "$OUT"
printf 'more\n' >> "$TMP/origin-up/notes/guide.md"
git -C "$TMP/origin-up" commit -qam "plain change"
OUT=$(IWE_WORKSPACE="$UW" bash -c "$LOOP" 2>&1)
expect_has "a clean commit is applied and reported" "PACK-up: обновлён, новых коммитов: 1" "$OUT"
HEAD_BEFORE=$(git -C "$UW/PACK-up" rev-parse HEAD)
ln -s "../../$E" "$TMP/origin-up/notes/tips.md"
git -C "$TMP/origin-up" add -A
git -C "$TMP/origin-up" commit -q -m "add link"
OUT=$(IWE_WORKSPACE="$UW" bash -c "$LOOP" 2>&1)
expect_lacks "a commit with an outside link is not applied (0.43: judged before the working tree)" "PACK-up: обновлён" "$OUT"
expect_has "warning names the pack" "PACK-up: НЕ ИСПОЛЬЗОВАТЬ" "$OUT"
expect_has "warning names the link" "notes/tips.md -> ../../$E" "$OUT"
if [ ! -e "$UW/PACK-up/notes/tips.md" ] && [ ! -L "$UW/PACK-up/notes/tips.md" ]; then ok "the link never reaches the pack folder"; else bad "the link is in the pack folder"; fi
expect_has "the copy stays on its commit" "$HEAD_BEFORE" "$(git -C "$UW/PACK-up" rev-parse HEAD)"
# A link already on disk (from an earlier manual pull) is reported even when the update fails offline.
ln -s "../../$E" "$UW/PACK-up/notes/old-link.md"
git -C "$UW/PACK-up" remote set-url origin "$TMP/no-such-origin"
OUT=$(IWE_WORKSPACE="$UW" bash -c "$LOOP" 2>&1)
expect_has "failed update is reported" "PACK-up: не обновился" "$OUT"
expect_has "failed update still checks the copy" "PACK-up: НЕ ИСПОЛЬЗОВАТЬ" "$OUT"
expect_has "the link on disk is named" "notes/old-link.md -> ../../$E" "$OUT"
if [ -L "$UW/PACK-up/notes/old-link.md" ]; then ok "nothing is deleted after the warning"; else bad "the link was removed"; fi

echo "pack-subscribe symlinks: $PASSES passed, $FAILS failed"
[ "$FAILS" -eq 0 ]
