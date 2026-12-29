#!/usr/bin/env bash
# WP-616 Phase 30: `close` delivers only the session's isolated copy. A file edited by its
# absolute path in the main governance checkout stayed unsent without a word. Close now names
# such files and still succeeds. Real open/close, temp-only, no network.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
failed=0
MARK="остались неотправленные правки"
CARD="inbox/WP-1/WP-1.md"

check() { # $1 = description; rest = test command
    local d=$1; shift
    if "$@"; then echo "  ✅ PASS: $d"; else echo "  ❌ FAIL: $d (rc=$rc) $out" >&2; failed=1; fi
}
has() { [[ "$out" == *"$1"* ]]; }
silent() { [ "$rc" -eq 0 ] && ! has "$MARK" && ! has "не удалось проверить, остались ли"; }
warned_about() { [ "$rc" -eq 0 ] && has "$MARK" && has "$1"; }

guard() { # guard <arguments>: output in $out, code in $rc; FROM = folder of the caller
    out=$(cd "${FROM:-$WS}" && env -u IWE_WORKSPACE -u IWE_SCRIPTS -u IWE_FROZEN_CANONICAL_PATH -u IWE_SESSION_ID \
        -u IWE_SESSIONS_ROOT IWE_ROOT="$WS" IWE_GOVERNANCE_REPO=DS-strategy HOME="$CASE/home" \
        IWE_AGENT=claude-code CLAUDE_CODE_SESSION_ID="conv-${CASE##*/}" \
        bash "$WS/FMT-exocortex-template/scripts/session-guard.sh" "$@" 2>&1)
    rc=$?
}

open_case() { # open_case <name>: workspace, main governance folder $GOV, session copy $COPY
    CASE="$TMP/$1"; WS="$CASE/IWE"; GOV="$WS/DS-strategy"
    mkdir -p "$CASE/home" "$WS/FMT-exocortex-template" "$WS/MC-sessions"
    cp -R "$ROOT/scripts" "$ROOT/update-manifest.json" "$WS/FMT-exocortex-template/"
    git init -q -b main "$WS/MC-sessions"
    git init -q --bare -b main "$CASE/gov.git"
    git clone -q "$CASE/gov.git" "$GOV" 2>/dev/null
    mkdir -p "$GOV/inbox/WP-1"
    printf -- '---\nwp: 1\nhypothesis_relation: tests\n---\n# WP-1\n' > "$GOV/$CARD"
    echo report > "$GOV/report.md"
    git -C "$GOV" add inbox report.md && git -C "$GOV" commit -q -m seed
    git -C "$GOV" push -q origin main 2>/dev/null
    git -C "$GOV" remote set-head origin main
    guard open --wp WP-1 --agent claude-code --task t --slug "$1"
    COPY=$(printf '%s\n' "$out" | sed -n 's/.*"worktree_path": "\([^"]*\)".*/\1/p' | tail -1)
    [ "$rc" -eq 0 ] && [ -d "$COPY" ] || { echo "  ❌ FAIL: open $1 (rc=$rc) $out" >&2; exit 1; }
    sleep 1 # opened_at has whole seconds: an edit must be later than the open
}
note() { guard note-file "$1" --agent claude-code; }
close_case() { # as a session does: journal in the index, the open log committed in the copy
    git -C "$COPY" add inbox/open-sessions.log && git -C "$COPY" commit -q -m log -- inbox/open-sessions.log
    git -C "$WS/MC-sessions" add -- "$(cd "$WS/MC-sessions" && ls 20*/*.md)"
    guard close --wp WP-1 --agent claude-code --slug "${CASE##*/}"
}

open_case left
echo "edit in the main folder" >> "$GOV/$CARD"; note "$GOV/$CARD"
close_case
check "edit left in the main folder is named, close succeeds" warned_about "$CARD"
check "the edit itself is untouched" grep -q "edit in the main folder" "$GOV/$CARD"
check "the copy is still delivered and removed" [ ! -d "$COPY" ]

open_case newfile
echo new > "$GOV/новая заметка.md"; note "$GOV/новая заметка.md"
rm "$GOV/report.md"; note "$GOV/report.md"
close_case
check "a new file with a non-ASCII name is named" warned_about "новая заметка.md"
check "a deletion is named" warned_about "report.md"

open_case committed
echo "committed, never pushed" >> "$GOV/$CARD"; note "$GOV/$CARD"
git -C "$GOV" commit -q -m local -- "$CARD"
close_case
check "an edit committed in the main folder but not pushed is named" warned_about "$CARD"

open_case branch
git -C "$GOV" checkout -q -b neighbour
echo "another task" >> "$GOV/$CARD"; note "$GOV/$CARD"
git -C "$GOV" commit -q -m neighbour -- "$CARD" && git -C "$GOV" push -q origin neighbour 2>/dev/null
close_case
check "the main folder is on a branch that is already pushed: no warning" silent

open_case unrelated
note "$GOV/$CARD"
git -C "$GOV" checkout -q --orphan unrelated && git -C "$GOV" commit -q -m unrelated
close_case
check "a clean main folder without a common ancestor: no warning" silent

open_case noremote
git -C "$GOV" remote remove origin
echo "edit in the copy" > "$COPY/report.md"; note "$COPY/report.md"
git -C "$COPY" commit -q -m work -- report.md; touch "$GOV/report.md"
close_case
check "no server branches, a clean main folder with a touched file: no warning" silent

open_case claims
git init -q -b main "$WS" # the workspace itself may be a repository
rm "$GOV/report.md" "$GOV/$CARD"
note "$GOV/report.md"
FROM="$COPY" note "$GOV/$CARD"
close_case
check "a deletion claimed from the workspace repository is named" warned_about "report.md"
check "a deletion claimed from the session copy is named" warned_about "$CARD"

open_case earlier
sed -i.bak "s/^opened_at: .*/opened_at: 2099-01-01T00:00:00Z/" "$WS"/.iwe-runtime/sessions/claude-code-*.open
rm "$WS"/.iwe-runtime/sessions/*.bak
echo "older than the session" >> "$GOV/$CARD"; note "$GOV/$CARD"
close_case
check "an edit made before the session opened: no warning" silent

open_case behind
echo "published by another session" > "$COPY/report.md"
git -C "$COPY" commit -q -m v2 -- report.md && git -C "$COPY" push -q origin HEAD:main 2>/dev/null
echo "published later" > "$COPY/report.md"; git -C "$COPY" commit -q -m v3 -- report.md
echo "published by another session" > "$GOV/report.md"; note "$GOV/report.md"
close_case
check "the main folder holds a version that is already published: no warning" silent

open_case clean
close_case
check "clean main folder: no warning" silent

open_case foreign
echo "someone else" >> "$GOV/report.md"
close_case
check "a file the session did not claim: no warning" silent

open_case same
echo "same text" > "$COPY/report.md"; note "$COPY/report.md"
git -C "$COPY" commit -q -m work -- report.md
cp "$COPY/report.md" "$GOV/report.md"
close_case
check "the same text is delivered from the copy: no warning" silent
check "and it reached origin" [ "$(git -C "$CASE/gov.git" show main:report.md)" = "same text" ]

exit "$failed"
