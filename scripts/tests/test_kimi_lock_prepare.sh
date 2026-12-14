#!/usr/bin/env bash
# test_kimi_lock_prepare.sh - tests for scripts/kimi-lock-prepare.sh (WP-529, 14.12.2026).
#
# Runs the real adapter with a fake `kimi` and temporary homes. Checks: no fence without an
# explicit confirmation (no terminal, SETUP_CI, answers other than "y" in a real terminal);
# a "y" or the flag sets the fence; a second run is silent; the lock folder is the one the
# adapter picks (durable, legacy /tmp, explicit override); a Kimi installed only as a VS Code
# extension is found; a dangling link is not taken for a fence; the Kimi program places
# match the adapter's list; an unknown argument is refused.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT/scripts/kimi-lock-prepare.sh"
ADAPTER="$ROOT/scripts/kimi-peer-adapter.sh"

pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1" >&2; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/nobin"
printf '#!/bin/sh\nexit 0\n' > "$TMP/bin/kimi"
chmod +x "$TMP/bin/kimi"
BASE_PATH="/usr/bin:/bin:/usr/sbin:/sbin"

# run <home> <path-prefix> <extra env as NAME=VALUE...> -- <args...>; stdin is not a terminal
run() {
  local home="$1" prefix="$2"; shift 2
  local envs=()
  while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do envs+=("$1"); shift; done
  [ "$#" -gt 0 ] && shift
  mkdir -p "$home"
  env -i PATH="$prefix:$BASE_PATH" HOME="$home" IWE_PEER_LEGACY_LOCK_DIR="$TMP/legacy-none" \
    ${envs[@]+"${envs[@]}"} bash "$SCRIPT" "$@" </dev/null 2>&1
}
fence_in() { [ -L "$1/kimi-oauth-refresh.lockdir" ] && [ -e "$1/kimi-oauth-refresh.lockdir" ]; }

# 1. No terminal, no flag: nothing is prepared, the command is printed
H="$TMP/h1"; out=$(run "$H" "$TMP/bin" --); rc=$?
[ "$rc" -eq 0 ] && ok || bad "no-tty run exit $rc"
fence_in "$H/.iwe/kimi-peer-locks" && bad "no-tty run created the fence" || ok
case "$out" in *"--cutover-oauth-lineage-v4"*) ok ;; *) bad "no-tty run did not print the command: $out" ;; esac

# 2. Flag: the fence lands in the durable folder the adapter uses by default
out=$(run "$H" "$TMP/bin" -- --confirm-no-legacy-kimi); rc=$?
[ "$rc" -eq 0 ] && fence_in "$H/.iwe/kimi-peer-locks" && ok || bad "flag run did not set the durable fence (exit $rc): $out"

# 3. Second run is silent
out=$(run "$H" "$TMP/bin" -- --confirm-no-legacy-kimi); rc=$?
[ "$rc" -eq 0 ] && [ -z "$out" ] && ok || bad "second run not silent (exit $rc): $out"

# 4. Fence only in the legacy folder: the adapter keeps using it, so nothing to do
H="$TMP/h4"; L4="$TMP/legacy4"
run "$H" "$TMP/bin" IWE_PEER_LOCK_DIR="$L4" -- --confirm-no-legacy-kimi >/dev/null
out=$(run "$H" "$TMP/bin" IWE_PEER_LEGACY_LOCK_DIR="$L4" --); rc=$?
[ "$rc" -eq 0 ] && [ -z "$out" ] && ok || bad "legacy fence not recognised (exit $rc): $out"

# 5. Something other than a fence at the durable path: the adapter picks the durable
#    folder, so the legacy fence must not silence the question
mkdir -p "$H/.iwe/kimi-peer-locks/kimi-oauth-refresh.lockdir"
out=$(run "$H" "$TMP/bin" IWE_PEER_LEGACY_LOCK_DIR="$L4" --); rc=$?
case "$out" in *"не подготовлена"*) ok ;; *) bad "durable non-fence silenced by legacy fence (exit $rc): $out" ;; esac

# 6. Dangling link is not a fence
H="$TMP/h6"; mkdir -p "$H/.iwe/kimi-peer-locks"
ln -s missing-target "$H/.iwe/kimi-peer-locks/kimi-oauth-refresh.lockdir"
out=$(run "$H" "$TMP/bin" --)
case "$out" in *"не подготовлена"*) ok ;; *) bad "dangling link taken for a fence: $out" ;; esac

# 7. SETUP_CI: no question, command printed, nothing created
H="$TMP/h7"; out=$(run "$H" "$TMP/bin" SETUP_CI=1 --)
case "$out" in *"--cutover-oauth-lineage-v4"*) ok ;; *) bad "SETUP_CI run did not print the command: $out" ;; esac
fence_in "$H/.iwe/kimi-peer-locks" && bad "SETUP_CI run created the fence" || ok

# 8. Kimi only as a VS Code extension (not in PATH) is found, as in the adapter
H="$TMP/h8"; EXT="$H/.config/Code/User/globalStorage/moonshot-ai.kimi-code/bin/kimi"
mkdir -p "$EXT"; cp "$TMP/bin/kimi" "$EXT/kimi"
out=$(run "$H" "$TMP/nobin" --)
case "$out" in *"не подготовлена"*) ok ;; *) bad "extension-only Kimi not found: $out" ;; esac

# 9. No Kimi program anywhere: silent, nothing created
H="$TMP/h9"; out=$(run "$H" "$TMP/nobin" -- --confirm-no-legacy-kimi); rc=$?
[ "$rc" -eq 0 ] && [ -z "$out" ] && [ ! -e "$H/.iwe" ] && ok || bad "run without Kimi acted (exit $rc): $out"

# 10. Every Kimi program place of this script is in the adapter's auto-detect list
while IFS= read -r place; do
  grep -qF "$place" "$ADAPTER" && ok || bad "Kimi place not in the adapter: $place"
done < <(grep -oE '"\$HOME/[^"]*moonshot-ai\.kimi-code[^"]*"' "$SCRIPT")

# 11. Unknown argument is refused
run "$TMP/h11" "$TMP/bin" -- --yes >/dev/null; rc=$?
[ "$rc" -eq 2 ] && ok || bad "unknown argument exit $rc"

# 12. Real terminal: only "y" prepares the lock
for answer in n x y; do
  H="$TMP/h12-$answer"; mkdir -p "$H"
  python3 - "$SCRIPT" "$H" "$TMP/bin:$BASE_PATH" "$answer" "$TMP/legacy-none" <<'PY' >/dev/null 2>&1
import os, pty, sys, time
script, home, path, answer, legacy = sys.argv[1:]
pid, fd = pty.fork()
if pid == 0:
    os.execve("/bin/bash", ["bash", script],
              {"HOME": home, "PATH": path, "IWE_PEER_LEGACY_LOCK_DIR": legacy})
buf = b""
deadline = time.time() + 30
while b"(y/n)" not in buf and time.time() < deadline:
    try:
        buf += os.read(fd, 1024)
    except OSError:
        break
os.write(fd, answer.encode())
while True:
    try:
        if not os.read(fd, 1024):
            break
    except OSError:
        break
os.waitpid(pid, 0)
PY
  if [ "$answer" = y ]; then
    fence_in "$H/.iwe/kimi-peer-locks" && ok || bad "terminal answer y did not set the fence"
  else
    fence_in "$H/.iwe/kimi-peer-locks" && bad "terminal answer $answer set the fence" || ok
  fi
done

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
