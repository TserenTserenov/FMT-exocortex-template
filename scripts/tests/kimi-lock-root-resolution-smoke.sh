#!/usr/bin/env bash
# The Kimi peer lock root holds the immutable OAuth v4 fence. It used to be a
# fixed /tmp path, which macOS wipes at reboot: every wipe brought back
# "OAuth lineage v4 cutover is required" for all Kimi calls (bug 2026-09-17,
# recurrences 23.09, 24.09, 29.09). kimi_lock_root() must prefer a durable
# location, keep hosts that already ran the cutover in /tmp working, and give
# the adapter and the scheduler the same answer.
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
ADAPTER="$HERE/kimi-peer-adapter.sh"
SCHEDULER="${KIMI_WP_RUN_SCHEDULED:-$HERE/kimi-wp-run-scheduled.sh}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

extract() {  # $1 = file
    awk '/^kimi_lock_root\(\)/{c=1} c{print} c&&/^}/{exit}' "$1"
}
fail() { echo "FAIL: $*" >&2; exit 1; }

adapter_fn=$(extract "$ADAPTER")
[ -n "$adapter_fn" ] || fail "kimi_lock_root() missing in the adapter"
scheduler_fn=""
if [ -f "$SCHEDULER" ]; then scheduler_fn=$(extract "$SCHEDULER"); fi

# The adapter must actually USE the function for every lock path; a fixed /tmp
# default left anywhere would silently split the fence from the session locks.
if grep -n 'kimi-peer-locks' "$ADAPTER" | grep -v -e 'kimi_lock_root' -e '^[0-9]*:#' \
        | grep -v -e 'legacy=' -e 'kimi-peer-locks"$' >/dev/null; then
    grep -n 'kimi-peer-locks' "$ADAPTER" | grep -v -e '^[0-9]*:#' -e 'legacy=' -e 'durable=' >&2 || true
    fail "adapter still hard-codes a lock path outside kimi_lock_root()"
fi
grep -q '^KIMI_LOCK_ROOT=\$(kimi_lock_root)$' "$ADAPTER" || fail "adapter does not resolve KIMI_LOCK_ROOT"
grep -q '^LOCK_DIR="\$KIMI_LOCK_ROOT"$' "$ADAPTER" || fail "session locks do not follow KIMI_LOCK_ROOT"

resolve() {  # $1 = function text; env is taken from the caller
    ( eval "$1"; kimi_lock_root )
}

STATE="$TMP/home/.iwe"
DURABLE="$STATE/kimi-peer-locks"
LEGACY="$TMP/legacy"
export IWE_STATE_DIR="$STATE" IWE_PEER_LEGACY_LOCK_DIR="$LEGACY"
# A different workspace/runtime must not change the answer (the lock guards the
# user's shared OAuth data).
export IWE_RUNTIME="$TMP/other-ws/.iwe-runtime" IWE_WORKSPACE="$TMP/other-ws"
unset IWE_PEER_LOCK_DIR

check_both() {  # $1 = expected, $2 = label
    local got
    got=$(resolve "$adapter_fn")
    [ "$got" = "$1" ] || fail "$2: adapter resolved '$got', expected '$1'"
    if [ -n "$scheduler_fn" ]; then
        got=$(resolve "$scheduler_fn")
        [ "$got" = "$1" ] || fail "$2: scheduler resolved '$got', expected '$1'"
    fi
}

# 1. Explicit override wins over everything.
mkdir -p "$LEGACY/kimi-oauth-refresh.lockdir" "$DURABLE/kimi-oauth-refresh.lockdir"
IWE_PEER_LOCK_DIR="$TMP/explicit" check_both "$TMP/explicit" "case 1 override"

# 2. Nothing anywhere (new install, or after a wipe) -> the durable dir.
rm -rf "$LEGACY" "$DURABLE"
check_both "$DURABLE" "case 2 empty"

# 3. Only the legacy dir carries the fence (host that ran the cutover before
#    this change) -> keep using it, do not force a second cutover.
mkdir -p "$LEGACY/kimi-oauth-refresh.lockdir"
check_both "$LEGACY" "case 3 legacy only"

# 4. Both carry a fence -> the durable one wins.
mkdir -p "$DURABLE/kimi-oauth-refresh.lockdir"
check_both "$DURABLE" "case 4 both"

# 5. The wipe: legacy disappears, durable stays -> durable, fence intact.
rm -rf "$LEGACY"
check_both "$DURABLE" "case 5 after wipe"
[ -e "$DURABLE/kimi-oauth-refresh.lockdir" ] || fail "case 5: durable fence lost"

# 6. A dangling legacy symlink (the 12.09 leftover) is not a fence.
rm -rf "$DURABLE"; mkdir -p "$LEGACY"
ln -s "kimi-oauth-refresh.fence-v4.gone" "$LEGACY/kimi-oauth-refresh.lockdir"
check_both "$DURABLE" "case 6 dangling legacy"

if [ -n "$scheduler_fn" ]; then
    # Same wiring rule as the adapter: the scheduler must take its lock root
    # from the function, and keep no fixed /tmp default of its own.
    grep -q '^  lock_root=\$(kimi_lock_root)$' "$SCHEDULER" \
        || fail "scheduler does not resolve its lock root through kimi_lock_root()"
    if grep -n 'IWE_PEER_LOCK_DIR:-/tmp/kimi-peer-locks' "$SCHEDULER" >/dev/null; then
        fail "scheduler still hard-codes the /tmp lock root"
    fi
fi

if [ -z "$scheduler_fn" ]; then
    echo "NOTE: scheduler copy of kimi_lock_root() not found in $SCHEDULER (parity not checked)" >&2
fi
echo "PASS: 6 cases$( [ -n "$scheduler_fn" ] && echo ' (adapter and scheduler agree)' )"
