#!/bin/bash
# Regression for WP-484 Ф181 v5 (15.10, peer-session Claude+Kimi+Codex,
# 2026-10-15-23-wp484-f181-oauth-fence-v5): the Kimi peer adapter's OAuth
# fence used to key its identity off (st_dev, st_ino, nonce). st_dev is not
# stable across a macOS reboot even for the exact same file (same volume,
# same inode) -- that instability caused 4 recurrences in 3 months of every
# kimi-peer-adapter.sh call failing with "OAuth lineage v4 cutover is
# required" right after a reboot. v5 keys off volume UUID + inode + the
# lease file's own birthtime instead; migration from the old format
# deliberately ignores dev (the unstable field) and checks ino+nonce.
#
# Same-day hotfix: v5 (fgetattrlist) is macOS-only -- the first cut of this
# patch crashed every kimi-peer-adapter.sh invocation on Linux (live
# incident on the "Цех" host) because the ctypes binding ran unconditionally
# at module import time. T5 below locks in the fix: IS_MACOS gates the v5
# path, and everywhere else keeps the original v4 (dev+inode) scheme
# byte-for-byte. T5 forces the non-macOS branch via
# IWE_PEER_TEST_FORCE_NOT_MACOS=1 (works on any host, not just Linux).
#
# T1-T4 only work on macOS (fgetattrlist via ctypes) -- skipped elsewhere.
#
# Usage: bash scripts/tests/kimi-oauth-fence-v5-smoke.sh   (exit 0 = all green, 1 = failed)
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
ADAPTER="$ROOT/scripts/kimi-peer-adapter.sh"
FAILED=0
# Keep the adapter off the real home (no real lock state or runtime dirs).
TEST_HOME=$(mktemp -d "${TMPDIR:-/tmp}/kimi-oauth-v5-home.XXXXXX")
trap 'rm -rf "$TEST_HOME"' EXIT
export HOME="$TEST_HOME"

fail() {
  echo "FAIL: $*" >&2
  FAILED=1
}

cutover() {  # cutover <lock_dir>
  IWE_PEER_LOCK_DIR="$1" IWE_OAUTH_CUTOVER_QUIESCED=1 bash "$ADAPTER" --cutover-oauth-lineage-v4
}

if [ "$(uname -s)" != "Darwin" ]; then
  echo "SKIP: T1-T4 macOS-only (fgetattrlist)"
else

# --- T1: fresh cutover publishes v5 identity directly -----------------------
T1=$(mktemp -d "${TMPDIR:-/tmp}/kimi-oauth-v5-t1.XXXXXX")
trap 'rm -rf "$T1"' RETURN
OUT1=$(cutover "$T1" 2>&1); RC1=$?
[ "$RC1" -eq 0 ] || fail "T1: fresh cutover exited $RC1: $OUT1"
TARGET1=$(readlink "$T1/kimi-oauth-refresh.lockdir" 2>/dev/null || true)
[ -n "$TARGET1" ] || fail "T1: no fence symlink created"
OWNER1=$(cat "$T1/$TARGET1/owner" 2>/dev/null || true)
case "$OWNER1" in
  "iwe-oauth-fence-v5 "*) : ;;
  *) fail "T1: owner payload is not v5 format: $OWNER1" ;;
esac
# Exactly 4 space-separated fields after the tag: uuid, ino, crtime, nonce.
FIELD_COUNT=$(printf '%s' "$OWNER1" | awk '{print NF}')
[ "$FIELD_COUNT" -eq 5 ] || fail "T1: v5 owner payload has $FIELD_COUNT fields, expected 5: $OWNER1"
echo "ok: T1 fresh cutover publishes v5 identity"

# --- T2: re-running cutover on an already-v5 pledge is idempotent -----------
OUT2=$(cutover "$T1" 2>&1); RC2=$?
[ "$RC2" -eq 0 ] || fail "T2: idempotent re-run exited $RC2: $OUT2"
case "$OUT2" in
  *"already complete"*) : ;;
  *) fail "T2: re-run did not report already-complete: $OUT2" ;;
esac
echo "ok: T2 idempotent re-run"

# --- T3: legacy v4 payload with drifted dev (reboot simulation) migrates ----
T3=$(mktemp -d "${TMPDIR:-/tmp}/kimi-oauth-v5-t3.XXXXXX")
cutover "$T3" >/dev/null 2>&1
TARGET3=$(readlink "$T3/kimi-oauth-refresh.lockdir")
NONCE3="${TARGET3#kimi-oauth-refresh.fence-v4.}"
INO3=$(python3 -c "import os,sys; print(os.stat(sys.argv[1]).st_ino)" "$T3/kimi-oauth-refresh.lease")
# Simulate a pre-upgrade pledge that survived a reboot: same ino/nonce,
# deliberately wrong dev (the exact field a reboot changes).
printf 'iwe-oauth-fence-v4 999999 %s %s\n' "$INO3" "$NONCE3" > "$T3/$TARGET3/owner"
OUT3=$(cutover "$T3" 2>&1); RC3=$?
[ "$RC3" -eq 0 ] || fail "T3: migration cutover exited $RC3: $OUT3"
case "$OUT3" in
  *"migration complete"*) : ;;
  *) fail "T3: did not report migration complete: $OUT3" ;;
esac
OWNER3=$(cat "$T3/$TARGET3/owner")
case "$OWNER3" in
  "iwe-oauth-fence-v5 "*) : ;;
  *) fail "T3: owner after migration is not v5 format: $OWNER3" ;;
esac
rm -rf "$T3"
echo "ok: T3 legacy v4 with drifted dev migrates to v5 (ino+nonce match)"

# --- T4: legacy v4 payload with WRONG ino is refused, not migrated ----------
T4=$(mktemp -d "${TMPDIR:-/tmp}/kimi-oauth-v5-t4.XXXXXX")
cutover "$T4" >/dev/null 2>&1
TARGET4=$(readlink "$T4/kimi-oauth-refresh.lockdir")
NONCE4="${TARGET4#kimi-oauth-refresh.fence-v4.}"
printf 'iwe-oauth-fence-v4 999999 1 %s\n' "$NONCE4" > "$T4/$TARGET4/owner"
OUT4=$(cutover "$T4" 2>&1); RC4=$?
[ "$RC4" -ne 0 ] || fail "T4: cutover with wrong ino unexpectedly succeeded: $OUT4"
case "$OUT4" in
  *"not the exact v4 or v5 fence"*) : ;;
  *) fail "T4: unexpected refusal message: $OUT4" ;;
esac
rm -rf "$T4"
echo "ok: T4 legacy v4 with wrong ino is refused, not migrated"

fi  # Darwin-only T1-T4

# --- T5: non-macOS keeps the original v4 (dev+inode) scheme, no crash ------
# Regression for the same-day Linux incident: forces the non-macOS branch
# on ANY host (real Linux or this flag on macOS) via
# IWE_PEER_TEST_FORCE_NOT_MACOS=1 -- the exact env var the adapter checks.
T5=$(mktemp -d "${TMPDIR:-/tmp}/kimi-oauth-v5-t5.XXXXXX")
OUT5=$(IWE_PEER_LOCK_DIR="$T5" IWE_OAUTH_CUTOVER_QUIESCED=1 IWE_PEER_TEST_FORCE_NOT_MACOS=1 \
  bash "$ADAPTER" --cutover-oauth-lineage-v4 2>&1); RC5=$?
[ "$RC5" -eq 0 ] || fail "T5: non-macOS cutover exited $RC5 (should not crash): $OUT5"
TARGET5=$(readlink "$T5/kimi-oauth-refresh.lockdir" 2>/dev/null || true)
[ -n "$TARGET5" ] || fail "T5: no fence symlink created"
OWNER5=$(cat "$T5/$TARGET5/owner" 2>/dev/null || true)
case "$OWNER5" in
  "iwe-oauth-fence-v4 "*) : ;;
  *) fail "T5: non-macOS owner payload is not the original v4 format: $OWNER5" ;;
esac
# Exactly 3 space-separated fields after the tag: dev, ino, nonce (no UUID/crtime).
FIELD_COUNT5=$(printf '%s' "$OWNER5" | awk '{print NF}')
[ "$FIELD_COUNT5" -eq 4 ] || fail "T5: non-macOS owner payload has $FIELD_COUNT5 fields, expected 4: $OWNER5"
rm -rf "$T5"
echo "ok: T5 non-macOS keeps the original v4 scheme, no crash"

if [ "$FAILED" -eq 0 ]; then
  echo "PASS: kimi-oauth-fence-v5-smoke"
  exit 0
fi
echo "FAIL: one or more checks failed"
exit 1
