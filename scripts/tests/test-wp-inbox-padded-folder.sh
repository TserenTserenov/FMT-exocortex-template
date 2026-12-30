#!/usr/bin/env bash
# Regression for issue #1852: wp-inbox.sh must find the inbox folder of a WP whatever the
# spelling of the number (30, 030, WP-030) and whatever the folder spelling (create-wp.sh
# writes the zero-padded inbox/WP-030/, older installs keep inbox/WP-44/); --rev reads the
# spelling committed at the revision. Run: bash scripts/tests/test-wp-inbox-padded-folder.sh
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SH="${WP_INBOX_SH:-$ROOT/scripts/wp-inbox.sh}"
REPO=$(mktemp -d "${TMPDIR:-/tmp}/wp-inbox-padded.XXXXXX")
trap 'rm -rf "$REPO"' EXIT
fail=0
check() { if [[ "$2" == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1: expected '$2', got '$3'"; fail=1; fi; }
G() { git -C "$REPO" -c user.email=t@example.invalid -c user.name=t "$@"; }
W() { bash "$SH" "$@" --repo "$REPO" 2>&1; }

mkdir -p "$REPO/inbox/WP-030" "$REPO/inbox/WP-44"
printf -- '---\nwp: 30\n---\n' > "$REPO/inbox/WP-030/WP-030.md"
printf -- '---\nwp: 44\n---\n' > "$REPO/inbox/WP-44/WP-44.md"
printf '# Входящие\n\n## И-1 · 2026-12-01 · из РП-9 · новое\nВыжимка: a\n' > "$REPO/inbox/WP-030/INBOX.md"
printf '# Входящие\n\n## И-1 · 2026-12-01 · из РП-9 · новое\nВыжимка: b\n' > "$REPO/inbox/WP-44/INBOX.md"
G init -q && G add -A && G commit -qm fixture

for spelling in 30 030 WP-030 WP-30 РП-030; do
  check "count $spelling" 1 "$(W count --wp "$spelling")"
  d=$(W digest --wp "$spelling" --rev HEAD)
  check "digest --rev $spelling non-empty" 64 "${#d}"
  check "digest working tree = --rev ($spelling)" "$d" "$(W digest --wp "$spelling")"
done
for spelling in 44 044 WP-044; do
  check "legacy count $spelling" 1 "$(W count --wp "$spelling")"
  d=$(W digest --wp "$spelling" --rev HEAD)
  check "legacy digest --rev $spelling non-empty" 64 "${#d}"
done

# add: the existing spelling is used, no duplicate folder is created
W add --to 30 --from "РП-9" --pointer p --summary s >/dev/null
W add --to WP-044 --from "РП-9" --pointer p --summary s >/dev/null
check "add 30 appends to WP-030" 2 "$(W list --wp 30 --all | grep -c "^## И-")"
check "add 044 appends to WP-44" 2 "$(grep -c '^## И-' "$REPO/inbox/WP-44/INBOX.md")"
check "no duplicate folders" "WP-030 WP-44" "$(cd "$REPO/inbox" && ls | tr '\n' ' ' | sed 's/ $//')"

# add without a card: refused, nothing created
W add --to 77 --from x --pointer p --summary s >/dev/null
check "add without card creates nothing" "WP-030 WP-44" "$(cd "$REPO/inbox" && ls | tr '\n' ' ' | sed 's/ $//')"

# mark
out=$(W mark --wp 30 --id 1 --by test)
check "mark 30" "И-1 помечена «учтено»" "$out"
check "count after mark" 1 "$(W count --wp 030)"
W mark --wp 044 --id 1 --by test >/dev/null
check "mark 044 (legacy folder)" 1 "$(grep -c '· учтено$' "$REPO/inbox/WP-44/INBOX.md")"

# list mode of `pending` reports the normalized number
printf '\n## И-3 · 2026-12-02 · из РП-9 · новое\nВыжимка: c\n' >> "$REPO/inbox/WP-030/INBOX.md"
G add -A && G commit -qm more
check "pending reports normalized number" "$(printf 'WP-30\t2\t2026-12-02\nWP-44\t1\t%s' "$(date +%F)")" "$(W pending)"
check "pending --rev reports normalized number" "$(printf 'WP-30\t2\t2026-12-02\nWP-44\t1\t%s' "$(date +%F)")" "$(W pending --rev HEAD)"

# --rev picks the spelling committed at the revision, not the one in the working tree
git -C "$REPO" mv inbox/WP-030 inbox/WP-30 2>/dev/null && git -C "$REPO" mv inbox/WP-30/WP-030.md inbox/WP-30/WP-30.md
check "rev keeps old spelling after rename in worktree" 2 "$(W count --wp 30 --rev HEAD)"
check "worktree sees new spelling" 2 "$(W count --wp 030)"

# two folders of one WP: the card in WP-055, the mailbox in WP-55 -> the unread mailbox is named
mkdir -p "$REPO/inbox/WP-055" "$REPO/inbox/WP-55"
printf -- '---\nwp: 55\n---\n' > "$REPO/inbox/WP-055/WP-055.md"
printf '# Входящие\n\n## И-1 · 2026-12-03 · из РП-9 · новое\nВыжимка: d\n' > "$REPO/inbox/WP-55/INBOX.md"
for command in "list --wp 55" "count --wp 055" "pending"; do
  # shellcheck disable=SC2086
  check "two folders: $command names the unread mailbox" 1 "$(W $command | grep -c 'записи из inbox/WP-55/INBOX.md не видны')"
done
G add inbox/WP-055 inbox/WP-55 && G commit -qm two-folders -- inbox/WP-055 inbox/WP-55
rm -rf "$REPO/inbox/WP-055" "$REPO/inbox/WP-55"
check "two folders at --rev" 1 "$(W pending --rev HEAD | grep -c 'записи из inbox/WP-55/INBOX.md не видны')"
check "one folder: no warning" 0 "$(W pending | grep -c 'не видны')"

# one lock per WP whatever the spelling: a live holder of the lock for the bare number
# (wp-inbox-30.lock) must stop `add --to 030` and `add --to WP-30` exactly like `add --to 30`
# (otherwise two writers take the same entry number in WP-030/INBOX.md)
sleep 30 & holder=$!
LOCK=$(git -C "$REPO" rev-parse --absolute-git-dir)/wp-inbox-30.lock
mkdir "$LOCK" && echo "$holder" > "$LOCK/pid"
before=$(W list --wp 30 --all | grep -c "^## И-")
for spelling in 30 030 WP-030; do
  ( bash "$SH" add --to "$spelling" --from x --pointer p --summary s --repo "$REPO" > "$REPO/lock-$spelling.out" 2>&1; echo $? > "$REPO/lock-$spelling.rc" ) &
done
wait_pids=$(jobs -p | grep -vx "$holder" | tr '\n' ' ')
# shellcheck disable=SC2086
wait $wait_pids
for spelling in 30 030 WP-030; do
  check "lock held: add --to $spelling refused" 1 "$(cat "$REPO/lock-$spelling.rc")"
  check "lock held: add --to $spelling says busy" yes "$(grep -q 'занят' "$REPO/lock-$spelling.out" && echo yes || echo no)"
done
check "lock held: no entry written" "$before" "$(W list --wp 30 --all | grep -c "^## И-")"
kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null; rm -rf "$LOCK"

[[ $fail -eq 0 ]] && echo "ALL PASSED" || { echo "FAILED"; exit 1; }
