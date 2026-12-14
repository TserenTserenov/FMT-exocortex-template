#!/usr/bin/env bash
# kimi-lock-prepare.sh - one-time preparation of the Kimi peer OAuth lock (WP-529, 14.12.2026).
#
# The Kimi peer adapter refuses every call until its OAuth lock fence exists. The fence is
# set by `kimi-peer-adapter.sh --cutover-oauth-lineage-v4`, and only after a human confirms
# that no Kimi launcher of an IWE older than September 2026 is running (such a launcher can
# remove a new fence it takes for stale). Automatic cutover was rejected in the peer session
# with Kimi on 14.12.2026: a missing lock folder does not prove there is no such launcher.
#
# So this script never decides for the human. It does nothing when the adapter would not
# find a Kimi program or the fence already exists. Otherwise it prepares the lock only on an
# explicit confirmation: the answer "y" typed in a terminal, or the flag
# --confirm-no-legacy-kimi. Without a terminal and without the flag it prints the command
# and exits 0. A failure never stops the caller (setup.sh): the exit code is 0 except for
# an unknown argument (2).
#
# Usage: kimi-lock-prepare.sh [--confirm-no-legacy-kimi]
# Env:   KIMI_PEER_ADAPTER  adapter path (default: scripts/kimi-peer-adapter.sh next to this file)
#        KIMI_BIN, IWE_PEER_LOCK_DIR, IWE_STATE_DIR, IWE_PEER_LEGACY_LOCK_DIR  as in the adapter
set -euo pipefail

CONFIRMED=false
case "${1:-}" in
  "") ;;
  --confirm-no-legacy-kimi) CONFIRMED=true ;;
  *) echo "kimi-lock-prepare: unknown argument '$1'" >&2; exit 2 ;;
esac

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADAPTER="${KIMI_PEER_ADAPTER:-$HERE/kimi-peer-adapter.sh}"
[ -f "$ADAPTER" ] || { echo "kimi-lock-prepare: adapter not found: $ADAPTER" >&2; exit 0; }

# The same places, in the same order, as the adapter's KIMI_BIN auto-detect.
kimi_program_found() {
  local candidate
  [ -n "${KIMI_BIN:-}" ] && [ -x "$KIMI_BIN" ] && return 0
  command -v kimi >/dev/null 2>&1 && return 0
  for candidate in \
    "$HOME/Library/Application Support/Code/User/globalStorage/moonshot-ai.kimi-code/bin/kimi/kimi" \
    "$HOME/.config/Code/User/globalStorage/moonshot-ai.kimi-code/bin/kimi/kimi" \
    "$HOME/.local/share/code-server/User/globalStorage/moonshot-ai.kimi-code/bin/kimi/kimi" \
    "$HOME/AppData/Roaming/Code/User/globalStorage/moonshot-ai.kimi-code/bin/kimi/kimi"; do
    [ -x "$candidate" ] && return 0
  done
  return 1
}
kimi_program_found || exit 0

# The lock folder comes from the adapter's own kimi_lock_root, not from a copy of it.
LOCK_ROOT_FN=$(awk '/^kimi_lock_root\(\) \{/{c=1} c{print} c&&/^\}/{exit}' "$ADAPTER")
if [ -z "$LOCK_ROOT_FN" ]; then
  echo "kimi-lock-prepare: kimi_lock_root not found in $ADAPTER" >&2
  exit 0
fi
eval "$LOCK_ROOT_FN"
FENCE="$(kimi_lock_root)/kimi-oauth-refresh.lockdir"

# A fence is a symlink to an existing private folder; a dangling link is not a fence.
if [ -L "$FENCE" ] && [ -e "$FENCE" ]; then
  exit 0
fi

COMMAND="IWE_OAUTH_CUTOVER_QUIESCED=1 bash \"$ADAPTER\" --cutover-oauth-lineage-v4"

if ! $CONFIRMED; then
  if [ -n "${SETUP_CI:-}" ] || [ ! -t 0 ]; then
    echo "Kimi: блокировка для пир-сессий не подготовлена. Когда на компьютере не запущен Kimi"
    echo "  из IWE старше сентября 2026, выполните один раз: $COMMAND"
    exit 0
  fi
  echo "Kimi: перед первой пир-сессией нужно один раз подготовить блокировку входа Kimi."
  echo "  Отвечайте «y», только если на этом компьютере не запущен Kimi из IWE старше"
  echo "  сентября 2026 (при новой установке его нет)."
  REPLY=""
  read -p "Подготовить сейчас? (y/n) " -n 1 -r || true
  echo ""
  if [[ ! ${REPLY:-} =~ ^[Yy]$ ]]; then
    echo "Пропущено. Позже: $COMMAND"
    exit 0
  fi
fi

if IWE_OAUTH_CUTOVER_QUIESCED=1 bash "$ADAPTER" --cutover-oauth-lineage-v4; then
  echo "Kimi: блокировка подготовлена."
else
  echo "Kimi: подготовить блокировку не удалось (причина выше). Повторить: $COMMAND" >&2
fi
