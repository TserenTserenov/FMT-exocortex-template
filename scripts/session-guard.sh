#!/usr/bin/env bash
# session-guard.sh — unified gate open/close/audit for all agents (Claude, Kimi, Hermes)
# see WP-398 Phase 5, AGENTS.md (WP Gate — CRITICAL), protocol-open.md
#
# Invariant: any session with file changes must go through open → ORZ → commit → close.
# Mechanical enforcement: the git pre-commit hook checks for an active semaphore.
#
# Commands:
#   open --wp WP-N [--task "..."] [--files "a,b"] [--slug "..."] [--agent claude-code|kimi|hermes|grok] [--personality <unassigned|UUID>] [--isolate]
#   open --housekeeping <reason> [--agent ...]        # background housekeeping session without ORZ
#   open --housekeeping strategy-session --isolate [--base-sha <sha>]  # isolated governance copy without a WP (#1659)
#   open-log-path                                      # print the session-open log path (for readers such as dt-collect.sh)
#   close [--wp WP-N] [--slug "..."] [--agent ...]
#   close ... --force-no-reflection "<reason>"       # close without answering the reflection —
#                                                      # only if the runner is stopped exactly on
#                                                      # blocked-witness-unavailable AND the push is already
#                                                      # confirmed (all_pushed: true)
#   close --housekeeping <reason> [--agent ...]       # close a housekeeping session
#   close --housekeeping <reason> --only-own-harness  # close it only if this conversation
#                                                      # (its own CLAUDE_CODE_SESSION_ID or CODEX_THREAD_ID) opened it; else exit 3
#   whoami [--field agent|harness|resolution]       # read-only: caller agent, own conversation id, how it was resolved
#   audit [--since YYYY-MM-DD] [--cleanup-orphans]
#   renew [--wp WP-N] [--slug "..."] [--agent ...]    # extend the right to commit
#   heartbeat --agent <agent> --session-id <id> --owner-pid <pid>
#   pre-commit-check
#   note-file <path> [--agent ...] [--session-id <id>]
#   lock-hot-file <path> [--agent ...]    # WP-7 SessionGitRaceIsolation: a short
#   unlock-hot-file <path>                # mkdir lock on a file that often
#                                          # collides between parallel sessions
#                                          # (DayPlan, the active WP card, hypotheses-log,
#                                          # MEMORY.md) — not on the whole working tree
#   freeze-canonical <path> [--force]     # WP-485 Phase 14 / WP-520: chflags -R uchg
#   unfreeze-canonical <path>             # fail-closed: does not remove chflags
#   request-unfreeze-canonical <path> --reason "..."  # request log + nonce
#
# Lease (WP-484 Phase 49): a session's existence and its right to allow commits are different
# things. Age revokes only the right (4h by default, `IWE_SESSION_LEASE_SEC`);
# existence is removed only by close or proven death of the owner process.
#
# Exit codes:
#   0 — OK
#   1 — general error
#   2 — open without wp
#   3 — close without a preceding open
#   4 — git pre-commit block (semaphore not found)
#   5 — ORZ failed validation
#   6 — scope gate block (staged file outside active sessions)

set -euo pipefail

# WP-530 F160: locale- and time-zone-independent owner identity, written as an
# extra `pid_start_id:` line next to every existing `pid:` line this file
# writes (scripts/lib/process-identity.sh). Optional and additive only: a
# template install without the library keeps writing semaphores exactly as
# before (no pid_start_id line) — this never changes which pid is treated as
# the owner. Defined here, before the Git Bash degraded path below (_gb_main,
# reached directly from the MINGW/MSYS branch further down) and before the
# isolate helpers, because both call it and bash resolves a function call at
# the time it runs, not at file-parse time (session-guard-top-level-flow
# lesson: a function defined further down in the file is "command not found"
# on whichever path reaches its call site first).
_SG_PROCESS_IDENTITY_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/process-identity.sh"
_owner_pid_start_id() {  # <pid>
  [ -r "$_SG_PROCESS_IDENTITY_LIB" ] || return 0
  ( . "$_SG_PROCESS_IDENTITY_LIB" && process_identity "$1" ) 2>/dev/null || true
}

# Caller identity (WP-592 F7). IWE_AGENT, when set, names the agent. A child
# agent inherits the parent's variables, IWE_AGENT included (Codex applies its
# project settings only in a trusted project), so ownership never rests on
# IWE_AGENT: a caller that sees both conversation ids (one agent started from
# another) owns no mark, and an id of the other family is never borrowed.
# Defined before _gb_main, which calls it.
# resolution: ambiguous (both ids) | explicit (IWE_AGENT, at most one id) |
# inferred (no IWE_AGENT, one id) | none (no IWE_AGENT, no id).
_caller_resolution() {
  if [ -n "${CLAUDE_CODE_SESSION_ID:-}" ] && [ -n "${CODEX_THREAD_ID:-}" ]; then echo ambiguous
  elif [ -n "${IWE_AGENT:-}" ]; then echo explicit
  elif [ -n "${CLAUDE_CODE_SESSION_ID:-}" ] || [ -n "${CODEX_THREAD_ID:-}" ]; then echo inferred
  else echo none
  fi
}

# Kimi Code gives its shell no id of its own, so it is recognised by the process
# that started this one (#2005). Only the program itself counts: its own name, or
# the script an interpreter runs. A folder named kimi-cli, `su kimi` or a file
# opened in an editor is not Kimi. Where ps has no -o (Git Bash) the answer is "no".
# IWE_NO_PROCESS_PROBE=1 turns the probe off (tests must not depend on who runs them).
_is_kimi_command() {  # <program> <command line>
  local first script
  # The program comes separately: its path may hold spaces (the VS Code extension on
  # macOS lives in "Application Support"), and the words of the line are then cut short.
  read -r first script _ <<<"$2"
  first="${first##*/}"
  case "${1##*/}" in kimi|kimi-code|kimi-cli) return 0 ;; esac
  case "${first#-}" in
    kimi|kimi-code|kimi-cli) return 0 ;;
    node|nodejs|bun|[Pp]ython|[Pp]ython[0-9]*|bash|sh|zsh) ;;
    *) return 1 ;;
  esac
  case "$script" in */node_modules/*kimi-code/*) return 0 ;; esac
  case "${script##*/}" in kimi|kimi-code|kimi-cli) return 0 ;; esac
  return 1
}

_started_by_kimi() {
  [ "${IWE_NO_PROCESS_PROBE:-}" != 1 ] || return 1
  local pid=$PPID line parent program args depth=0
  while [ "${pid:-0}" -gt 1 ] 2>/dev/null && [ "$depth" -lt 12 ]; do
    line=$(ps -o ppid= -o comm= -p "$pid" 2>/dev/null) || return 1
    read -r parent program <<<"$line"
    args=$(ps -o args= -p "$pid" 2>/dev/null) || return 1
    if _is_kimi_command "$program" "$args"; then return 0; fi
    pid=$parent
    depth=$((depth + 1))
  done
  return 1
}

_caller_agent() {  # default agent name for this caller
  if [ -n "${IWE_AGENT:-}" ]; then echo "$IWE_AGENT"
  elif [ -n "${CODEX_THREAD_ID:-}" ] && [ -z "${CLAUDE_CODE_SESSION_ID:-}" ]; then echo codex
  elif [ -z "${CLAUDE_CODE_SESSION_ID:-}${CODEX_THREAD_ID:-}" ] && _started_by_kimi; then echo kimi
  else echo claude-code
  fi
}

_agent_family_of() {  # <agent> -> claude | codex | other
  case "$1" in
    claude*) echo claude ;;
    codex*) echo codex ;;
    *) echo other ;;
  esac
}

# Own conversation id of the caller acting as <agent>; prints nothing when the
# caller has none: ambiguous environment, an agent family without a native id
# (Kimi, Hermes, Grok), or IWE_AGENT naming another family than <agent>.
_caller_harness_id() {  # <agent>
  local family native=""
  if [ "$1" = kimi ]; then
    printf '%s' "${KIMI_GUARD_SESSION_ID:-}"
    return 0
  fi
  [ "$(_caller_resolution)" != ambiguous ] || return 0
  family=$(_agent_family_of "$1")
  if [ -n "${IWE_AGENT:-}" ] && [ "$(_agent_family_of "$IWE_AGENT")" != "$family" ]; then
    return 0
  fi
  case "$family" in
    claude) native="${CLAUDE_CODE_SESSION_ID:-}" ;;
    codex) native="${CODEX_THREAD_ID:-}" ;;
  esac
  [[ "$native" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]{0,255}$ ]] || return 0
  printf '%s\n' "$native"
}

# A record is the caller's own only when both ids are non-empty and equal.
_caller_owns_record() {  # <file> <agent>
  local own
  own=$(_caller_harness_id "$2")
  [ -n "$own" ] && grep -qxF "harness_session_id: $own" "$1"
}

# Why an --only-own-harness close is refused, in words for the person.
_not_own_reason() {  # <agent>
  if [ -n "$(_caller_harness_id "$1")" ]; then
    echo "отметку открыл другой разговор"
  elif [ "$(_caller_resolution)" = ambiguous ]; then
    echo "этот агент запущен из другого агента (видны оба номера разговора), такой вызов отметками не владеет"
  else
    echo "у этого вызова нет своего номера разговора"
  fi
}

_print_harness_line() {  # <agent>; one semaphore line on stdout, or nothing
  local own
  own=$(_caller_harness_id "$1")
  [ -z "$own" ] || echo "harness_session_id: $own"
  [ "$(_caller_resolution)" = ambiguous ] || return 0
  echo "agent_resolution: ambiguous"
  echo "session-guard: ВНИМАНИЕ: номер разговора не записан: видны номера и Claude, и Codex, то есть агент запущен изнутри другого агента. Эта сессия не привязана к разговору: свою служебную отметку она не снимет, а коммит из Claude проверка открытой сессии не пропустит. Запустите агента отдельно." >&2
}

# The transition lock below uses Unix fcntl, directory fsync through Python and
# /bin/bash re-exec. Git Bash with native Windows Python cannot uphold that
# contract (issue #1359). Everything except the three commands the nightly
# loop needs is refused before creating the session directory or touching the
# canonical repo; those three run in a separate degraded implementation that
# needs no Python, no fcntl and no fsync, and says so on every call.
_gb_refuse() { # <command text>
  echo "session-guard: на Git Bash (Windows) доступен только упрощённый режим: open --housekeeping, close --housekeeping, note-file для служебной сессии. Команде '$1' нужны Unix-замок (fcntl) и сброс каталога на диск (fsync); запустите её в WSL2." >&2
  exit 1
}

_GB_LOCK_HELD=""
_gb_lock_release() {
  if [ -n "$_GB_LOCK_HELD" ]; then
    rm -rf "$_GB_LOCK_HELD"
    _GB_LOCK_HELD=""
  fi
}

# mkdir is atomic, so one holder at a time. A held lock is never taken over
# automatically: a PID alone cannot tell a dead owner from a reused PID or a
# live child, so the operator removes a stale lock by hand (the message says how).
_gb_lock_acquire() { # <lock dir>
  local lock="$1" tries=0 max="${IWE_SG_GITBASH_LOCK_TRIES:-30}"
  # Handlers first: a signal between mkdir and the trap must not strand the lock.
  trap '_gb_lock_release' EXIT
  trap '_gb_lock_release; exit 130' INT TERM
  until mkdir "$lock" 2>/dev/null; do
    tries=$((tries + 1))
    if [ "$tries" -ge "$max" ]; then
      echo "session-guard: замок '$lock' занят (владелец: $(cat "$lock/owner" 2>/dev/null || echo неизвестен)). Если уверены, что владелец завершён, удалите каталог вручную: rm -rf '$lock'" >&2
      return 1
    fi
    sleep 1
  done
  _GB_LOCK_HELD="$lock"
  printf 'pid=%s host=%s since=%s\n' "$$" "$(hostname)" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$lock/owner"
}

# A semaphore we may touch: regular file, not a symlink, ours, carrying exactly
# the expected agent and session id. File mode is not checked: NTFS does not
# keep Unix mode bits reliably.
_gb_semaphore_trusted() { # <path> <agent> <session id>
  [ -f "$1" ] && [ ! -L "$1" ] && [ -O "$1" ] || return 1
  [ "$(grep -c '^agent: ' "$1")" = 1 ] && [ "$(grep '^agent: ' "$1")" = "agent: $2" ] || return 1
  [ "$(grep -c '^session_id: ' "$1")" = 1 ] && [ "$(grep '^session_id: ' "$1")" = "session_id: $3" ] || return 1
}

# Issue #1419, degraded counterpart of _archive_previous_terminal: move an
# earlier run's .closed/.stale to a unique name. Weaker than the full version
# (no inode/mode check, no directory fsync): mv -n refuses to overwrite, and a
# source still present afterwards means the name was taken — refuse.
_gb_archive_previous() { # <terminal path> <its .open path>
  local terminal="$1" open="$2" archive
  [ -e "$terminal" ] || [ -L "$terminal" ] || return 0
  [ -f "$terminal" ] && [ ! -L "$terminal" ] && [ -O "$terminal" ] \
    || { echo "session-guard: прошлый '$terminal' не прошёл проверку; оставлен на месте" >&2; return 1; }
  [ -e "$open" ] && [ "$terminal" -ef "$open" ] && return 0
  archive="${terminal}.$(date -u +%Y%m%dT%H%M%SZ).$$.${RANDOM}${RANDOM}"
  mv -n "$terminal" "$archive"
  [ ! -e "$terminal" ] && [ -e "$archive" ] \
    || { echo "session-guard: прошлый '$terminal' не удалось перенести в архив" >&2; return 1; }
  echo "housekeeping: previous $(basename "$terminal") archived as $(basename "$archive")" >&2
}

_gb_main() {
  local cmd="${1:-}" agent="${IWE_AGENT:-}" housekeeping="" slug="" path="" personality="" owner_pid="" only_own_harness=0
  shift || true
  case "$cmd" in
    open|close|note-file) ;;
    *) _gb_refuse "$cmd" ;;
  esac
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --agent) agent="${2:-}"; shift 2 || _gb_refuse "$cmd" ;;
      --housekeeping) housekeeping="${2:-}"; shift 2 || _gb_refuse "$cmd" ;;
      --slug) slug="${2:-}"; shift 2 || _gb_refuse "$cmd" ;;
      --personality) personality="${2:-}"; shift 2 || _gb_refuse "$cmd" ;;
      --owner-pid) owner_pid="${2:-}"; shift 2 || _gb_refuse "$cmd" ;;
      --only-own-harness) [ "$cmd" = close ] || _gb_refuse "$cmd $1"; only_own_harness=1; shift ;;
      --*) _gb_refuse "$cmd $1" ;;
      *) [ -z "$path" ] || _gb_refuse "$cmd"; path="$1"; shift ;;
    esac
  done
  case "$cmd" in
    open|close) [ -n "$housekeeping" ] && [ -z "$path" ] && [ -z "$slug" ] || _gb_refuse "$cmd" ;;
    note-file) [ -z "$housekeeping" ] && [ -n "$slug" ] && [ -n "$path" ] || _gb_refuse "$cmd" ;;
  esac

  local token='^[a-zA-Z0-9][a-zA-Z0-9._-]{0,255}$'
  [[ "$agent" =~ $token ]] || { echo "session-guard: небезопасный или пустой --agent '$agent'" >&2; exit 1; }
  local reason="${housekeeping:-$slug}"
  [[ "$reason" =~ $token ]] || { echo "session-guard: причина должна быть безопасным slug" >&2; exit 1; }
  local session_id="housekeeping-$reason"
  [[ "$session_id" =~ $token ]] || { echo "session-guard: идентификатор слишком длинный" >&2; exit 1; }
  # Same input checks as the full implementation: both values go into the
  # semaphore file verbatim, so a newline would forge extra lines.
  [[ -z "$personality" || "$personality" =~ ^(unassigned|[0-9a-fA-F-]{36})$ ]] \
    || { echo "session-guard: --personality должен быть 'unassigned' или UUID" >&2; exit 1; }
  [[ -z "$owner_pid" || "$owner_pid" =~ ^[1-9][0-9]*$ ]] \
    || { echo "session-guard: --owner-pid должен быть положительным PID" >&2; exit 1; }

  local root="$IWE_ROOT" dir file
  dir="$root/.iwe-runtime/sessions"
  mkdir -p "$dir"
  file="$dir/${agent}-housekeeping-${reason}.open"
  echo "session-guard: упрощённый режим Git Bash (без fcntl и без сброса каталога на диск): взаимное исключение есть, долговечность после сбоя питания не гарантируется; полная защита — в WSL2" >&2
  _gb_lock_acquire "$dir/.gb-lock-${agent}-${session_id}" || exit 1

  local now epoch created created_epoch age tmp
  now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  case "$cmd" in
    open)
      if [ -e "$file" ]; then
        created="$(grep '^created_at: ' "$file" | cut -d' ' -f2- || true)"
        created_epoch=""
        # GNU date -d "" means today's midnight, so an empty value must not reach it.
        [ -z "$created" ] || created_epoch="$(date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "$created" +%s 2>/dev/null || date -d "$created" +%s 2>/dev/null || true)"
        [ -n "$created_epoch" ] || { echo "session-guard: open --housekeeping: возраст семафора '$file' определить нельзя; существующий файл сохранён" >&2; exit 1; }
        age=$(( $(date +%s) - created_epoch ))
        if [ "$age" -le 1800 ]; then
          echo "session-guard: open --housekeeping: уже есть активная housekeeping-сессия '$reason' (возраст ${age}s). Закрой её или дождись TTL 1800s" >&2
          exit 1
        fi
        _gb_archive_previous "${file}.stale" "$file" || exit 1
        [ ! -e "${file}.stale" ] || { echo "session-guard: open --housekeeping: .stale destination collision; существующий open сохранён" >&2; exit 1; }
        mv "$file" "${file}.stale"
        echo "WARNING: housekeeping semaphore '$reason' stale (${age}s), renamed to .stale" >&2
      fi
      _gb_archive_previous "${file}.closed" "$file" || exit 1
      tmp="$(mktemp "$dir/.session-open.XXXXXX")"
      {
        echo "---"
        echo "agent: $agent"
        echo "personality: $personality"
        echo "housekeeping: $reason"
        echo "slug: $reason"
        echo "session_id: $session_id"
        echo "created_at: $now"
        _print_harness_line "$agent"
        _hk_open_pid="${owner_pid:-${CLAUDE_PID:-$$}}"
        echo "pid: $_hk_open_pid"
        _hk_open_pid_start_id=$(_owner_pid_start_id "$_hk_open_pid")
        [ -n "$_hk_open_pid_start_id" ] && echo "pid_start_id: $_hk_open_pid_start_id"
        echo "---"
      } > "$tmp"
      # No-clobber: the full implementation uses another lock, so under WSL2 and
      # Git Bash on one disk a semaphore may appear after the check above.
      mv -n "$tmp" "$file"
      if [ -e "$tmp" ]; then
        rm -f "$tmp"
        echo "session-guard: open --housekeeping: семафор появился параллельно; существующий файл не изменён" >&2
        exit 1
      fi
      echo "Housekeeping OPEN: $file (reason: $reason)"
      ;;
    close)
      [ -f "$file" ] || { echo "session-guard: close --housekeeping: нет активной housekeeping-сессии '$reason' для $agent" >&2; exit 3; }
      _gb_semaphore_trusted "$file" "$agent" "$session_id" || { echo "session-guard: close --housekeeping: семафор не прошёл проверку подлинности" >&2; exit 1; }
      # issue #1506: checked under the lock, so a marker swapped in after the caller's check is not closed.
      if [ "$only_own_harness" = 1 ] && ! _caller_owns_record "$file" "$agent"; then
        echo "session-guard: close --housekeeping: '$reason': $(_not_own_reason "$agent"); не трогаю" >&2; exit 3
      fi
      _gb_archive_previous "${file}.closed" "$file" || exit 1
      [ ! -e "${file}.closed" ] || { echo "session-guard: close --housekeeping: terminal destination занят; open сохранён" >&2; exit 1; }
      grep -q '^close_protocol: ' "$file" && { echo "session-guard: close --housekeeping: закрытие уже начато другой реализацией; завершите его там (WSL2)" >&2; exit 1; }
      { echo "close_protocol: degraded-gitbash-v1"; echo "closed_at: $now"; } >> "$file"
      mv "$file" "${file}.closed"
      rm -f "${file}.lease"
      echo "Housekeeping CLOSE: ${reason} ✅"
      ;;
    note-file)
      [ -f "$file" ] || { echo "session-guard: note-file: нет открытой housekeeping-сессии '$reason' для $agent. Откройте её: session-guard.sh open --housekeeping $reason --agent $agent" >&2; exit 1; }
      _gb_semaphore_trusted "$file" "$agent" "$session_id" || { echo "session-guard: note-file: семафор не прошёл проверку подлинности" >&2; exit 1; }
      grep -q '^close_protocol: ' "$file" && { echo "session-guard: note-file: сессия уже начала закрытие" >&2; exit 1; }
      local parent base prefix rel
      if [ -d "$path" ]; then parent="$path"; base=""; else parent="$(dirname "$path")"; base="$(basename "$path")"; fi
      # A future file may sit in a directory that does not exist yet (the day
      # close notes archive destinations in advance): resolve against the
      # nearest existing ancestor and keep the missing tail as written.
      local anchor="$parent" tail=""
      while [ ! -d "$anchor" ] && [ "$anchor" != "." ] && [ "$anchor" != "/" ]; do
        tail="$(basename "$anchor")/$tail"
        anchor="$(dirname "$anchor")"
      done
      # --show-prefix gives the path relative to the repo root without the
      # drive-letter form of the root, which differs between Git Bash and git.
      prefix="$(git -C "$anchor" rev-parse --show-prefix 2>/dev/null || true)"
      if git -C "$anchor" rev-parse --git-dir >/dev/null 2>&1; then rel="${prefix}${tail}${base}"; else rel="$path"; fi
      [ -n "$rel" ] || rel="./"
      [ -n "$rel" ] || { echo "session-guard: note-file: не удалось определить путь '$path'" >&2; exit 1; }
      case "$rel" in *$'\n'*|*$'\r'*) echo "session-guard: note-file: путь с переводом строки запрещён" >&2; exit 1 ;; esac
      printf 'file: %s\n' "$rel" >> "$file"
      echo "Noted in scope: $rel"
      ;;
  esac
  exit 0
}

# Read-only: who the guard takes the caller for (WP-592 F7). Skills ask here
# for the name of their own housekeeping mark instead of guessing the agent;
# commands that change a mark resolve the identity themselves, never from this
# output. Answered before the Git Bash path, so it works there too.
if [ "${1:-}" = whoami ]; then
  _wa_agent=$(_caller_agent)
  [[ "$_wa_agent" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]{0,255}$ ]] \
    || { echo "session-guard: whoami: небезопасный IWE_AGENT '$_wa_agent'" >&2; exit 1; }
  _wa_harness=$(_caller_harness_id "$_wa_agent")
  _wa_resolution=$(_caller_resolution)
  case "$#:${2:-}:${3:-}" in
    1::) printf 'agent: %s\nharness: %s\nresolution: %s\n' "$_wa_agent" "$_wa_harness" "$_wa_resolution" ;;
    3:--field:agent) printf '%s\n' "$_wa_agent" ;;
    3:--field:harness) printf '%s\n' "$_wa_harness" ;;
    3:--field:resolution) printf '%s\n' "$_wa_resolution" ;;
    *) echo "session-guard: whoami [--field agent|harness|resolution]" >&2; exit 1 ;;
  esac
  exit 0
fi

# issue #1894: an unset IWE_ROOT fell back to $HOME/IWE, so on a machine whose workspace
# lives elsewhere (and another install sits in $HOME/IWE) marks landed in the other tree.
# One rule for the guard and every reader of its marks: scripts/lib/common.sh
# iwe_semaphore_root (IWE_ROOT, IWE_WORKSPACE, .exocortex.env, the layout of this
# install; $HOME/IWE last). Resolved before the Git Bash branch, which writes marks too.
if [ -z "${IWE_ROOT:-}" ]; then
  IWE_ROOT=$(_l="$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"; [ -f "$_l" ] && . "$_l" && iwe_semaphore_root) || IWE_ROOT=""
  IWE_ROOT="${IWE_ROOT:-$HOME/IWE}"
  # Children (isolate-push, canon-reconcile-published, hooks of nested git) read
  # IWE_WORKSPACE first: give them the same workspace instead of their $HOME/IWE default.
  [ -n "${IWE_WORKSPACE:-}" ] || export IWE_WORKSPACE="$IWE_ROOT"
fi
export IWE_ROOT

case "$(uname -s)" in
  MINGW*|MSYS*) _gb_main "$@" ;;
esac

SESSION_GUARD_SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/$(basename "${BASH_SOURCE[0]}")"
# issue #266: hardcoded "DS-strategy" broke every template user whose
# governance repo is named "DS-strategy" (the shipped default — see create-wp.sh).
GOV_REPO="${IWE_GOVERNANCE_REPO:-DS-strategy}"
SESSION_DIR="$IWE_ROOT/.iwe-runtime/sessions"
# WP-485 Phase 14 / WP-520: logical freeze paths (default-on). Empty override disables.
if [ -z "${IWE_FROZEN_CANONICAL_PATH+x}" ]; then
  FROZEN_CANONICAL_PATHS=("$IWE_ROOT/$GOV_REPO" "$IWE_ROOT")
elif [ -n "$IWE_FROZEN_CANONICAL_PATH" ]; then
  FROZEN_CANONICAL_PATHS=("$IWE_FROZEN_CANONICAL_PATH")
else
  FROZEN_CANONICAL_PATHS=()
fi
OPEN_LOG="$IWE_ROOT/$GOV_REPO/inbox/open-sessions.log"
AGENT_STATUS_SCRIPT="$IWE_ROOT/scripts/agent-status-report.sh"
# ORZ_DIR resolved further down by resolve_orz_sessions_dir(), once fail()
# exists -- not created here, see that function's docstring for why.
mkdir -p "$SESSION_DIR" "$(dirname "$OPEN_LOG")"

CMD="${1:-}"
shift || true
SESSION_GUARD_ARGS=("$@")

# --- helpers ---
now_iso() { date -u +"%Y-%m-%dT%H:%M:%SZ"; }
now_date() { date +"%Y-%m-%d"; }
now_month() { date +"%Y-%m"; }
fail() { echo "session-guard: $1" >&2; exit "${2:-1}"; }

# Read-only: where this guard appends the history of session opens. Readers
# such as dt-collect.sh ask here instead of hardcoding a path, so they stay
# correct whichever guard they run next to (WP-529 F248).
if [ "$CMD" = "open-log-path" ]; then
  [ $# -eq 0 ] || fail "open-log-path: no arguments accepted" 1
  printf '%s\n' "$OPEN_LOG"
  exit 0
fi

# WP-485 Phase 14 (a∩g): thin isolate helpers
ISOLATE_LOCK_DIR="$IWE_ROOT/.iwe-runtime/isolate-locks"
ISOLATE_LOCK_TTL_SEC="${IWE_ISOLATE_LOCK_TTL_SEC:-120}"
_ISOLATE_LOCKS_HELD=()
_SG_ISOLATE_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/session-guard-isolate-lib.sh"
if [ -f "$_SG_ISOLATE_LIB" ]; then
  # shellcheck source=lib/session-guard-isolate-lib.sh
  . "$_SG_ISOLATE_LIB"
fi

# issue #954: shared reader of WP numbers; the hypothesis gate in `open` finds the card by
# the normalised number. The same lookup block as in the other consumers, but OPTIONAL here
# (_WPN_OPTIONAL=1): a session must still open on an installation without the library, the
# gate then warns and checks only the exact card names (see wp_card_candidates).
_WPN_ROOT_UP=".."
_WPN_OPTIONAL=1
# >>> wp-num locate
# Find scripts/lib/wp-num.sh (issue #954) from THIS file's own location with symlinks
# resolved, never from IWE_WORKSPACE / IWE_ROOT / STRATEGY_DIR: callers point those at
# fixtures. Candidates, in order: lib/ next to the file, <root>/scripts/lib, the template
# clone next to a delivered workspace (<root>/FMT-exocortex-template), the explicit
# IWE_TEMPLATE. <root> is _WPN_ROOT_UP above the file's directory (set by each consumer
# just above this block: the only per-file difference, checked by test_issue_954_locate.sh).
# The library is mandatory: not finding it is an installation error, not "WP not found",
# hence exit 4 and not 1 (memory/protocol-open.md reads exit 1 as "WP not found").
# A consumer that must keep working without the library (session-guard: its hypothesis gate
# warns and checks the exact card names, it never blocks a session over a missing library)
# sets _WPN_OPTIONAL=1 next to _WPN_ROOT_UP: WP_NUM_LIB then stays empty and nothing is sourced.
_wpn_src="${BASH_SOURCE[0]}"
_wpn_hops=0
while [ -L "$_wpn_src" ] && [ "$_wpn_hops" -lt 40 ]; do
  _wpn_link="$(readlink "$_wpn_src")"
  case "$_wpn_link" in
    /*) _wpn_src="$_wpn_link" ;;
    *) _wpn_src="$(dirname "$_wpn_src")/$_wpn_link" ;;
  esac
  _wpn_hops=$((_wpn_hops + 1))
done
_wpn_dir="$(cd -P "$(dirname "$_wpn_src")" && pwd)"
_wpn_root="$(cd -P "$_wpn_dir/$_WPN_ROOT_UP" && pwd)"
WP_NUM_LIB=""
for _wpn_cand in "$_wpn_dir/lib/wp-num.sh" \
                 "$_wpn_root/scripts/lib/wp-num.sh" \
                 "$_wpn_root/FMT-exocortex-template/scripts/lib/wp-num.sh" \
                 ${IWE_TEMPLATE:+"$IWE_TEMPLATE/scripts/lib/wp-num.sh"}; do
  if [ -r "$_wpn_cand" ]; then
    WP_NUM_LIB="$_wpn_cand"
    break
  fi
done
if [ -z "$WP_NUM_LIB" ] && [ -z "${_WPN_OPTIONAL:-}" ]; then
  echo "❌ wp-num.sh не найден (ошибка установки, это не «РП не найден»): нужен scripts/lib/wp-num.sh. Искал: ${_wpn_dir}/lib, ${_wpn_root}/scripts/lib, ${_wpn_root}/FMT-exocortex-template/scripts/lib, IWE_TEMPLATE=${IWE_TEMPLATE:-не задана}. Обновите шаблон: bash update.sh" >&2
  exit 4
fi
if [ -n "$WP_NUM_LIB" ]; then
  # shellcheck source=/dev/null
  . "$WP_NUM_LIB"
fi
# <<< wp-num locate

# Every path where the card of `--wp <id>` may be written, one per line: the id as typed
# (inbox/<id>/<id>.md and inbox/<id>.md -- what the hypothesis gate always read) and, when
# the id is a WP number and the shared reader is loaded, the folder card in both spellings
# (WP-044/, legacy WP-44/) and every flat card of the number, with or without a slug
# (WP-044.md, WP-44-task.md: wp_num_flat_cards, the lookup wp-list.py and the bundle use).
# Without the reader only the typed paths are listed. Notes are not listed.
wp_card_candidates() {
  local inbox="$1" id="$2" n pad
  printf '%s\n' "$inbox/$id/$id.md" "$inbox/$id.md"
  if type wp_num_normalize >/dev/null 2>&1 && n=$(wp_num_normalize "$id"); then
    pad=$(printf '%03d' "$n")
    printf '%s\n' "$inbox/WP-$pad/WP-$pad.md" "$inbox/WP-$n/WP-$n.md"
    wp_num_flat_cards "$inbox" "$id" || true
  fi
}

# Succeeds when the top-level `hypothesis_relation` of the card is `unclassified`.
#
# Where the field is looked for: one rule, decided by the first NON-EMPTY line of the file
# (leading blank lines, a UTF-8 BOM and CRLF are ignored).
#   * It is `---`: the card has a frontmatter, up to the next `---` line, and only the first
#     such field in it counts. The body is never read, so a YAML example in it (a fenced block
#     included) is not the card's field.
#   * It is anything else: the card has no frontmatter, and only its initial block of metadata
#     is read, the run of `key: value` lines at the top of the file, up to the first blank line,
#     Markdown heading, fence or any other line; any `hypothesis_relation` in that block counts.
#     This keeps the one-line fixtures of the WP-518 test (and cards that are bare `key: value`
#     lines) working without reading the rest of the document: a field after a heading, after
#     a blank line or inside a ``` / ~~~ fence is an example, not metadata.
#
# What the value is: a SUBSET of YAML, on purpose. Supported: single-line plain and quoted
# values. Not supported: escape sequences and multi-line scalars. A quoted value is taken whole
# (a `#` inside the quotes belongs to it, so "unclassified # example" is not `unclassified`) and
# only whitespace and a `# comment` may follow the closing quote; a plain value ends at a ` #`
# comment. No quote is stripped on its own: an unterminated "unclassified is not `unclassified`
# either. Where this differs from a YAML parser: an escape is read literally ("unclassifi\x65d"
# is not `unclassified`, although YAML decodes it to that), and a plain `unclassified` continued
# on the next line is judged by its first line only (so it still blocks, although YAML reads
# the two lines as one value).
card_is_unclassified() {
  local bom
  bom=$'\xEF\xBB\xBF'
  awk -v bom="$bom" -v sq="'" -v dq='"' '
    function scalar(text,   q, i, n, c, out, closed, tail) {
      sub(/^[[:space:]]+/, "", text)
      sub(/[[:space:]]+$/, "", text)
      q = substr(text, 1, 1)
      if (q == dq || q == sq) {
        n = length(text); out = ""; closed = 0
        for (i = 2; i <= n; i++) {
          c = substr(text, i, 1)
          if (q == dq && c == "\\") { out = out substr(text, i, 2); i++; continue }
          if (c == q) {
            if (q == sq && substr(text, i + 1, 1) == sq) { out = out sq; i++; continue }
            closed = 1
            break
          }
          out = out c
        }
        if (closed) {
          tail = substr(text, i + 1)
          if (tail == "" || tail ~ /^[[:space:]]+#/) return out
        }
        return text
      }
      sub(/[[:space:]]+#.*$/, "", text)
      return text
    }
    NR == 1 && index($0, bom) == 1 { $0 = substr($0, length(bom) + 1) }
    state == "" {
      if ($0 ~ /^[[:space:]]*$/) next
      first = $0
      sub(/[[:space:]]+$/, "", first)
      if (first == "---") { state = "frontmatter"; next }
      state = "head"
    }
    state == "frontmatter" && /^---[[:space:]]*$/ { exit }
    state == "head" && $0 !~ /^[A-Za-z_][A-Za-z0-9_-]*:/ { exit }
    /^hypothesis_relation:/ {
      v = $0
      sub(/^hypothesis_relation:/, "", v)
      if (scalar(v) == "unclassified") found = 1
      if (found || state == "frontmatter") exit
    }
    END { exit found ? 0 : 1 }
  ' "$1" 2>/dev/null
}

# Prints frozen checkout cwd sits in, or empty. FMT has no gov_repo_dir();
# check git toplevel only (sufficient for open freeze + tests).
frozen_checkout_match() {
  [ "${#FROZEN_CANONICAL_PATHS[@]}" -gt 0 ] || return 0
  local cwd_toplevel real frozen frozen_real
  cwd_toplevel="$(git rev-parse --show-toplevel 2>/dev/null || true)"
  [ -n "$cwd_toplevel" ] || return 0
  real=$(realpath "$cwd_toplevel" 2>/dev/null || echo "$cwd_toplevel")
  for frozen in "${FROZEN_CANONICAL_PATHS[@]}"; do
    frozen_real=$(realpath "$frozen" 2>/dev/null || echo "$frozen")
    if [ "$real" = "$frozen_real" ]; then
      printf '%s\n' "$cwd_toplevel"
      return 0
    fi
  done
  return 0
}

# issue #1896: canonical governance checkout to auto-isolate for a WP open, or nothing.
# Prints the governance repo path when the governance repo is a separate git repository
# under the freeze and the caller stands in the workspace root (git repository or not),
# under it outside the isolated-copy store, or in the canonical governance checkout itself.
# Prints nothing in every other case: another repository, an isolated copy, no freeze on
# the governance repo, a relative IWE_ROOT (the caller is about to cd).
auto_isolate_governance_target() {
  [ "${#FROZEN_CANONICAL_PATHS[@]}" -gt 0 ] || return 0
  case "$IWE_ROOT" in /*) ;; *) return 0 ;; esac
  local here top top_real root_real gov gov_real gov_top gov_top_real store_real frozen frozen_real gov_frozen=false
  root_real=$(realpath "$IWE_ROOT" 2>/dev/null) || return 0
  gov="$IWE_ROOT/$GOV_REPO"
  gov_real=$(realpath "$gov" 2>/dev/null) || return 0
  gov_top="$(git -C "$gov" rev-parse --show-toplevel 2>/dev/null || true)"
  [ -n "$gov_top" ] || return 0
  gov_top_real=$(realpath "$gov_top" 2>/dev/null) || return 0
  # Separate repository: its own top level, not a folder of the root checkout.
  [ "$gov_top_real" = "$gov_real" ] || return 0
  for frozen in "${FROZEN_CANONICAL_PATHS[@]}"; do
    frozen_real=$(realpath "$frozen" 2>/dev/null || echo "$frozen")
    [ "$frozen_real" = "$gov_real" ] && gov_frozen=true
  done
  $gov_frozen || return 0
  top="$(git rev-parse --show-toplevel 2>/dev/null || true)"
  if [ -n "$top" ]; then
    top_real=$(realpath "$top" 2>/dev/null) || return 0
    if [ "$top_real" = "$gov_real" ] || [ "$top_real" = "$root_real" ]; then
      printf '%s\n' "$gov"
    fi
    return 0
  fi
  # The workspace root is not a git repository: decide by the real working directory.
  here=$(pwd -P)
  store_real=$(realpath "$IWE_ROOT/.iwe-runtime/isolated-worktrees" 2>/dev/null \
    || echo "$root_real/.iwe-runtime/isolated-worktrees")
  case "$here/" in
    "$store_real"/*) ;;
    "$root_real"/*) printf '%s\n' "$gov" ;;
  esac
}

resolve_isolate_push_script() {
  # issue #1578: the template ships isolate-push.sh next to this script
  # (FMT-exocortex-template/scripts/), which neither of the first two
  # locations covers on a stock install, so close left every isolated copy behind.
  local candidates=(
    "$IWE_ROOT/$GOV_REPO/scripts/isolate-push.sh"
    "$IWE_ROOT/scripts/isolate-push.sh"
    "$(dirname "$SESSION_GUARD_SELF")/isolate-push.sh"
  )
  local c
  for c in "${candidates[@]}"; do
    [ -x "$c" ] && { printf '%s\n' "$c"; return 0; }
  done
  return 1
}


# Session mutations share one permanent lock inode derived from the canonical
# `.open` path.  Python's fcntl is available on the same POSIX platforms this
# Bash script supports, unlike the external `flock` utility (absent on stock
# macOS).  The lock file is never removed or reclaimed: kernel lock lifetime is
# the authority, while a stable inode prevents unlink/recreate split-brain.
# This FMT layer is deliberately single-host: advisory locks and inode/fsync
# proofs coordinate processes sharing one local filesystem namespace.  It does
# not claim cross-host consensus or the root workspace's delivery/isolation
# guarantees; installed workspaces need an external coordinator for those.
_safe_session_token() {
  [[ "$1" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]{0,255}$ ]]
}

_canonical_session_path() { # <path>
  python3 - "$1" "$SESSION_DIR" <<'PY'
import os
import sys

path, session_dir = sys.argv[1:]
session_dir = os.path.realpath(session_dir)
parent = os.path.realpath(os.path.dirname(os.path.abspath(path)))
name = os.path.basename(path)
if parent != session_dir or name in {"", ".", ".."} or not name.endswith(".open"):
    raise SystemExit("session path is outside the canonical session directory")
print(os.path.join(session_dir, name))
PY
}

_validate_inherited_session_lock() { # <canonical .open path>
  python3 - "$1" "$SESSION_DIR" <<'PY'
import fcntl
import hashlib
import os
import stat
import sys

target, session_dir = sys.argv[1:]
fd_text = os.environ.get("IWE_SESSION_TRANSITION_FD", "")
lock_path = os.environ.get("IWE_SESSION_TRANSITION_LOCK_PATH", "")
locked_target = os.environ.get("IWE_SESSION_TRANSITION_TARGET", "")
token = os.environ.get("IWE_SESSION_TRANSITION_TOKEN", "")
if not fd_text.isdigit() or locked_target != target:
    raise SystemExit(1)
fd = int(fd_text)
session_dir = os.path.realpath(session_dir)
expected_dir = os.path.join(os.path.dirname(session_dir), "session-transition-locks")
expected_name = hashlib.sha256(target.encode("utf-8")).hexdigest() + ".lock"
expected_path = os.path.join(expected_dir, expected_name)
if lock_path != expected_path:
    raise SystemExit(1)
info = os.fstat(fd)
named = os.lstat(lock_path)
if (
    not stat.S_ISREG(info.st_mode)
    or (info.st_dev, info.st_ino) != (named.st_dev, named.st_ino)
    or info.st_uid != os.getuid()
    or info.st_nlink != 1
    or stat.S_IMODE(info.st_mode) != 0o600
    or token != "%d:%d" % (info.st_dev, info.st_ino)
):
    raise SystemExit(1)
# Acquires the lock if a caller forged only the environment/descriptor; on a
# legitimately inherited open-file description this is an idempotent check.
fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
PY
}

_ensure_session_transition_lock() { # <original .open path> [session-id]
  local semaphore="$1" session_id="${2:-}" canonical
  canonical=$(_canonical_session_path "$semaphore") \
    || fail "session-transition: небезопасный путь семафора '$semaphore'" 1

  if [ -n "${IWE_SESSION_TRANSITION_FD:-}" ] || \
     [ -n "${IWE_SESSION_TRANSITION_TARGET:-}" ]; then
    _validate_inherited_session_lock "$canonical" \
      || fail "session-transition: унаследованный lock не прошёл проверку" 1
    return 0
  fi

  python3 - "$canonical" "$SESSION_DIR" "$0" "$CMD" "$session_id" "${SESSION_GUARD_ARGS[@]}" <<'PY'
import errno
import fcntl
import hashlib
import os
import stat
import sys
import time

target, session_dir, script, command, session_id, *original = sys.argv[1:]
session_dir = os.path.realpath(session_dir)
if os.path.realpath(os.path.dirname(target)) != session_dir:
    raise SystemExit("session-transition target escaped session directory")

lock_dir = os.path.join(os.path.dirname(session_dir), "session-transition-locks")
os.makedirs(lock_dir, mode=0o700, exist_ok=True)
directory = os.lstat(lock_dir)
if (
    not stat.S_ISDIR(directory.st_mode)
    or directory.st_uid != os.getuid()
    or stat.S_IMODE(directory.st_mode) & 0o077
):
    raise SystemExit("session-transition lock directory is not private")

lock_name = hashlib.sha256(target.encode("utf-8")).hexdigest() + ".lock"
lock_path = os.path.join(lock_dir, lock_name)
flags = os.O_RDWR | os.O_CREAT
if hasattr(os, "O_NOFOLLOW"):
    flags |= os.O_NOFOLLOW
fd = os.open(lock_path, flags, 0o600)
try:
    info = os.fstat(fd)
    named = os.lstat(lock_path)
    if (
        not stat.S_ISREG(info.st_mode)
        or (info.st_dev, info.st_ino) != (named.st_dev, named.st_ino)
        or info.st_uid != os.getuid()
        or info.st_nlink != 1
        or stat.S_IMODE(info.st_mode) != 0o600
    ):
        raise SystemExit("session-transition lock inode is not trusted")

    deadline = time.monotonic() + 30.0
    while True:
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            break
        except BlockingIOError:
            if time.monotonic() >= deadline:
                raise SystemExit("session-transition lock busy for more than 30 seconds")
            time.sleep(0.05)

    # Revalidate the permanent name after acquisition; an unlink/recreate by
    # an untrusted peer cannot silently create a second lock domain.
    info = os.fstat(fd)
    named = os.lstat(lock_path)
    if (info.st_dev, info.st_ino) != (named.st_dev, named.st_ino):
        raise SystemExit("session-transition lock name changed during acquire")

    fixed_fd = 196
    if fd != fixed_fd:
        os.dup2(fd, fixed_fd, inheritable=True)
        os.close(fd)
        fd = fixed_fd
    else:
        os.set_inheritable(fd, True)

    env = os.environ.copy()
    env["IWE_SESSION_TRANSITION_FD"] = str(fd)
    env["IWE_SESSION_TRANSITION_LOCK_PATH"] = lock_path
    env["IWE_SESSION_TRANSITION_TARGET"] = target
    env["IWE_SESSION_TRANSITION_TOKEN"] = "%d:%d" % (info.st_dev, info.st_ino)
    if session_id:
        env["IWE_SESSION_LOCKED_SESSION_ID"] = session_id
    script = os.path.realpath(script)
    os.execve("/bin/bash", ["/bin/bash", script, command, *original], env)
finally:
    try:
        os.close(fd)
    except OSError:
        pass
PY
  exit $?
}

_locked_open_identity() { # <path> <agent> <session-id> [allow-staged-close]
  python3 - "$1" "$2" "$3" "${4:-0}" <<'PY'
import os
import stat
import sys

path, expected_agent, expected_session, allow_staged = sys.argv[1:]
flags = os.O_RDONLY
if hasattr(os, "O_NOFOLLOW"):
    flags |= os.O_NOFOLLOW
fd = os.open(path, flags)
try:
    info = os.fstat(fd)
    named = os.lstat(path)
    closed = path + ".closed"
    try:
        closed_info = os.lstat(closed)
    except FileNotFoundError:
        closed_info = None
    terminal_pair = (
        closed_info is not None
        and stat.S_ISREG(closed_info.st_mode)
        and (info.st_dev, info.st_ino) == (closed_info.st_dev, closed_info.st_ino)
    )
    allowed_links = (1, 2) if allow_staged == "1" and terminal_pair else (1,)
    if (
        not stat.S_ISREG(info.st_mode)
        or (info.st_dev, info.st_ino) != (named.st_dev, named.st_ino)
        or info.st_uid != os.getuid()
        or info.st_nlink not in allowed_links
        or stat.S_IMODE(info.st_mode) & 0o022
        or (closed_info is not None and not terminal_pair)
    ):
        raise SystemExit(1)
    content = os.read(fd, max(info.st_size + 1, 1)).decode("utf-8")
finally:
    os.close(fd)

lines = content.splitlines()
agents = [line[7:] for line in lines if line.startswith("agent: ")]
sessions = [line[12:] for line in lines if line.startswith("session_id: ")]
if agents != [expected_agent] or sessions != [expected_session]:
    raise SystemExit(1)
closing = [
    line
    for line in lines
    if line.startswith((
        "close_protocol: ",
        "close_attempt_id: ",
        "close_destination: ",
        "close_terminal_inode: ",
        "closed_at: ",
    ))
]
if closing and allow_staged != "1":
    raise SystemExit(1)
PY
}

_atomic_append_open() { # <path> <agent> <session-id> <heartbeat|note|close-stage> <line...>
  python3 - "$@" <<'PY'
import os
import re
import stat
import sys
import tempfile
import uuid

path, expected_agent, expected_session, mode, *records = sys.argv[1:]
if any("\n" in record or "\0" in record for record in records):
    raise SystemExit("session record contains a line break")
flags = os.O_RDONLY
if hasattr(os, "O_NOFOLLOW"):
    flags |= os.O_NOFOLLOW
source = os.open(path, flags)
temp_path = ""
try:
    before = os.fstat(source)
    named = os.lstat(path)
    terminal_pair = False
    if mode == "close-stage":
        try:
            terminal = os.lstat(path + ".closed")
            terminal_pair = (
                stat.S_ISREG(terminal.st_mode)
                and (before.st_dev, before.st_ino) == (terminal.st_dev, terminal.st_ino)
            )
        except FileNotFoundError:
            terminal_pair = False
    allowed_links = (1, 2) if mode == "close-stage" and terminal_pair else (1,)
    if (
        not stat.S_ISREG(before.st_mode)
        or (before.st_dev, before.st_ino) != (named.st_dev, named.st_ino)
        or before.st_uid != os.getuid()
        or before.st_nlink not in allowed_links
        or stat.S_IMODE(before.st_mode) & 0o022
    ):
        raise SystemExit("open semaphore inode is not trusted")
    data = b""
    while True:
        chunk = os.read(source, 1024 * 1024)
        if not chunk:
            break
        data += chunk
    text = data.decode("utf-8")
    lines = text.splitlines()
    if [line[7:] for line in lines if line.startswith("agent: ")] != [expected_agent]:
        raise SystemExit("semaphore agent identity changed")
    if [line[12:] for line in lines if line.startswith("session_id: ")] != [expected_session]:
        raise SystemExit("semaphore session identity changed")

    close_keys = (
        "close_protocol",
        "close_attempt_id",
        "close_destination",
        "close_terminal_inode",
        "closed_at",
    )

    def values(key):
        prefix = key + ": "
        return [line[len(prefix):] for line in lines if line.startswith(prefix)]

    close_present = any(values(key) for key in close_keys)
    expected_destination = os.path.join(
        os.path.realpath(os.path.dirname(path)),
        os.path.basename(path) + ".closed",
    )

    def validate_staged_receipt():
        fields = {}
        for key in close_keys:
            found = values(key)
            if len(found) != 1 or not found[0]:
                raise SystemExit("malformed staged close receipt")
            fields[key] = found[0]
        if fields["close_protocol"] != "durable-v2":
            raise SystemExit("unsupported staged close receipt")
        try:
            attempt = uuid.UUID(fields["close_attempt_id"])
        except (AttributeError, ValueError):
            raise SystemExit("malformed close attempt id")
        if attempt.version != 4 or str(attempt) != fields["close_attempt_id"]:
            raise SystemExit("non-canonical close attempt id")
        if fields["close_destination"] != expected_destination:
            raise SystemExit("close receipt destination does not match its exact name")
        inode = "%d:%d" % (before.st_dev, before.st_ino)
        if not re.fullmatch(r"[0-9]+:[0-9]+", fields["close_terminal_inode"]):
            raise SystemExit("malformed close terminal inode")
        if fields["close_terminal_inode"] != inode:
            raise SystemExit("close receipt was replayed onto another inode")
        return fields["close_attempt_id"]

    close_attempt_id = ""
    if mode == "close-stage":
        if close_present:
            close_attempt_id = validate_staged_receipt()
            print(close_attempt_id)
            raise SystemExit(0)
        if terminal_pair:
            raise SystemExit("terminal hardlink exists without a staged close receipt")
        if len(records) != 1 or not records[0]:
            raise SystemExit("close-stage requires one closed_at value")
        close_attempt_id = str(uuid.uuid4())
    elif close_present:
        raise SystemExit("session is already closing")

    if mode == "note" and records and records[0] in lines:
        raise SystemExit(0)

    temp_fd, temp_path = tempfile.mkstemp(prefix=".session-mutate-", dir=os.path.dirname(path))
    try:
        os.fchmod(temp_fd, stat.S_IMODE(before.st_mode))
        if mode == "close-stage":
            temp_info = os.fstat(temp_fd)
            records = [
                "close_protocol: durable-v2",
                "close_attempt_id: " + close_attempt_id,
                "close_destination: " + expected_destination,
                "close_terminal_inode: %d:%d" % (temp_info.st_dev, temp_info.st_ino),
                "closed_at: " + records[0],
            ]
        suffix = "" if not records else "\n".join(records) + "\n"
        if suffix and text and not text.endswith("\n"):
            text += "\n"
        updated = (text + suffix).encode("utf-8")
        with os.fdopen(temp_fd, "wb", closefd=True) as out:
            out.write(updated)
            out.flush()
            os.fsync(out.fileno())
        current = os.lstat(path)
        immutable = ("st_dev", "st_ino", "st_size", "st_mtime_ns", "st_ctime_ns", "st_nlink")
        if any(getattr(current, key) != getattr(before, key) for key in immutable):
            raise SystemExit("open semaphore changed outside transition lock")
        os.replace(temp_path, path)
        temp_path = ""
        directory = os.open(os.path.dirname(path), os.O_RDONLY)
        try:
            os.fsync(directory)
        finally:
            os.close(directory)
        if mode == "close-stage":
            print(close_attempt_id)
    finally:
        if temp_path:
            try:
                os.unlink(temp_path)
            except FileNotFoundError:
                pass
finally:
    os.close(source)
PY
}

_publish_open_no_clobber() { # <prepared temp file> <new .open path>
  python3 - "$1" "$2" <<'PY'
import os
import stat
import sys

prepared, target = sys.argv[1:]
source = os.open(prepared, os.O_RDONLY)
try:
    info = os.fstat(source)
    named = os.lstat(prepared)
    if (
        not stat.S_ISREG(info.st_mode)
        or (info.st_dev, info.st_ino) != (named.st_dev, named.st_ino)
        or info.st_uid != os.getuid()
        or info.st_nlink != 1
        or stat.S_IMODE(info.st_mode) != 0o600
        or os.path.dirname(prepared) != os.path.dirname(target)
    ):
        raise SystemExit("prepared semaphore is not trusted")
    os.fsync(source)
    os.link(prepared, target, follow_symlinks=False)
    directory = os.open(os.path.dirname(target), os.O_RDONLY)
    try:
        os.fsync(directory)
    finally:
        os.close(directory)
    os.unlink(prepared)
    directory = os.open(os.path.dirname(target), os.O_RDONLY)
    try:
        os.fsync(directory)
    finally:
        os.close(directory)
finally:
    os.close(source)
PY
}

_terminal_close_no_clobber() { # <open path> <agent> <session-id> <close-attempt-id>
  python3 - "$1" "$2" "$3" "$4" <<'PY'
import os
import re
import stat
import sys
import uuid

source_path, expected_agent, expected_session, expected_attempt = sys.argv[1:]
target_path = source_path + ".closed"
flags = os.O_RDONLY
if hasattr(os, "O_NOFOLLOW"):
    flags |= os.O_NOFOLLOW
source = os.open(source_path, flags)
try:
    info = os.fstat(source)
    named = os.lstat(source_path)
    if (
        not stat.S_ISREG(info.st_mode)
        or (info.st_dev, info.st_ino) != (named.st_dev, named.st_ino)
        or info.st_uid != os.getuid()
        or info.st_nlink not in (1, 2)
        or stat.S_IMODE(info.st_mode) & 0o022
    ):
        raise SystemExit("close source inode is not trusted")
    content = b""
    while True:
        chunk = os.read(source, 1024 * 1024)
        if not chunk:
            break
        content += chunk
    lines = content.decode("utf-8").splitlines()
    if [line[7:] for line in lines if line.startswith("agent: ")] != [expected_agent]:
        raise SystemExit("close source agent identity changed")
    if [line[12:] for line in lines if line.startswith("session_id: ")] != [expected_session]:
        raise SystemExit("close source session identity changed")
    close_keys = (
        "close_protocol",
        "close_attempt_id",
        "close_destination",
        "close_terminal_inode",
        "closed_at",
    )
    fields = {}
    for key in close_keys:
        prefix = key + ": "
        found = [line[len(prefix):] for line in lines if line.startswith(prefix)]
        if len(found) != 1 or not found[0]:
            raise SystemExit("close source has an incomplete durable receipt")
        fields[key] = found[0]
    if fields["close_protocol"] != "durable-v2":
        raise SystemExit("close source has no durable-v2 staged receipt")
    try:
        attempt = uuid.UUID(fields["close_attempt_id"])
    except (AttributeError, ValueError):
        raise SystemExit("close source has a malformed attempt id")
    if (
        attempt.version != 4
        or str(attempt) != fields["close_attempt_id"]
        or fields["close_attempt_id"] != expected_attempt
    ):
        raise SystemExit("close attempt does not match the staged receipt")
    expected_destination = os.path.join(
        os.path.realpath(os.path.dirname(source_path)),
        os.path.basename(target_path),
    )
    if fields["close_destination"] != expected_destination:
        raise SystemExit("close destination does not match the staged receipt")
    expected_inode = "%d:%d" % (info.st_dev, info.st_ino)
    if (
        not re.fullmatch(r"[0-9]+:[0-9]+", fields["close_terminal_inode"])
        or fields["close_terminal_inode"] != expected_inode
    ):
        raise SystemExit("close source inode does not match the staged receipt")

    try:
        terminal = os.lstat(target_path)
    except FileNotFoundError:
        os.link(source_path, target_path, follow_symlinks=False)
        directory = os.open(os.path.dirname(source_path), os.O_RDONLY)
        try:
            os.fsync(directory)
        finally:
            os.close(directory)
        terminal = os.lstat(target_path)
    if (
        not stat.S_ISREG(terminal.st_mode)
        or (terminal.st_dev, terminal.st_ino) != (info.st_dev, info.st_ino)
    ):
        raise SystemExit("close destination already exists with different content")
    current = os.lstat(source_path)
    if (current.st_dev, current.st_ino) != (info.st_dev, info.st_ino):
        raise SystemExit("close source name changed before unlink")
    os.unlink(source_path)
    directory = os.open(os.path.dirname(source_path), os.O_RDONLY)
    try:
        os.fsync(directory)
    finally:
        os.close(directory)
finally:
    os.close(source)
PY
}

_terminal_move_no_clobber() { # <source> <terminal destination>
  python3 - "$1" "$2" <<'PY'
import os
import stat
import sys

source_path, target_path = sys.argv[1:]
if os.path.dirname(source_path) != os.path.dirname(target_path):
    raise SystemExit("terminal destination escaped semaphore directory")
flags = os.O_RDONLY
if hasattr(os, "O_NOFOLLOW"):
    flags |= os.O_NOFOLLOW
source = os.open(source_path, flags)
try:
    info = os.fstat(source)
    named = os.lstat(source_path)
    if (
        not stat.S_ISREG(info.st_mode)
        or (info.st_dev, info.st_ino) != (named.st_dev, named.st_ino)
        or info.st_uid != os.getuid()
        or info.st_nlink not in (1, 2)
        or stat.S_IMODE(info.st_mode) & 0o022
    ):
        raise SystemExit("terminal source inode is not trusted")
    try:
        terminal = os.lstat(target_path)
    except FileNotFoundError:
        os.link(source_path, target_path, follow_symlinks=False)
        directory = os.open(os.path.dirname(source_path), os.O_RDONLY)
        try:
            os.fsync(directory)
        finally:
            os.close(directory)
        terminal = os.lstat(target_path)
    if (
        not stat.S_ISREG(terminal.st_mode)
        or (terminal.st_dev, terminal.st_ino) != (info.st_dev, info.st_ino)
    ):
        raise SystemExit("terminal destination already belongs to another inode")
    current = os.lstat(source_path)
    if (current.st_dev, current.st_ino) != (info.st_dev, info.st_ino):
        raise SystemExit("terminal source name changed before unlink")
    os.unlink(source_path)
    directory = os.open(os.path.dirname(source_path), os.O_RDONLY)
    try:
        os.fsync(directory)
    finally:
        os.close(directory)
finally:
    os.close(source)
PY
}

_archive_previous_terminal() { # <terminal path> <its .open path>
  # Issue #1419: a housekeeping semaphore keeps the same name on every open, so
  # the .closed/.stale left by an earlier run blocks this run's close and stale
  # rename. Move such a leftover to a unique archive name. A terminal file that
  # shares the inode with the live .open is this run's own staged close: kept.
  # Runs under the caller's transition lock.
  python3 - "$1" "$2" <<'PY'
import datetime
import os
import stat
import sys
import uuid

terminal_path, open_path = sys.argv[1:]
try:
    terminal = os.lstat(terminal_path)
except FileNotFoundError:
    raise SystemExit(0)
if (
    not stat.S_ISREG(terminal.st_mode)
    or terminal.st_uid != os.getuid()
    or stat.S_IMODE(terminal.st_mode) & 0o022
):
    raise SystemExit("previous terminal file is not trusted")
try:
    live = os.lstat(open_path)
except FileNotFoundError:
    live = None
if live is not None and (live.st_dev, live.st_ino) == (terminal.st_dev, terminal.st_ino):
    raise SystemExit(0)

dirname = os.path.dirname(terminal_path)
terminal_name = os.path.basename(terminal_path)
family = os.path.basename(open_path) + "."
# Extra links are trusted only when every name of the inode belongs to this
# semaphore: an interrupted archive (<terminal>.<stamp>.<id>) or a half-done
# close later renamed to .stale (.closed and .stale share the inode).
siblings = []
for name in os.listdir(dirname):
    if name == terminal_name or not name.startswith(family):
        continue
    try:
        other = os.lstat(os.path.join(dirname, name))
    except FileNotFoundError:
        continue
    if (other.st_dev, other.st_ino) == (terminal.st_dev, terminal.st_ino):
        siblings.append(name)
if terminal.st_nlink != 1 + len(siblings):
    raise SystemExit("previous terminal file has links outside this semaphore")


def fsync_dir():
    directory = os.open(dirname, os.O_RDONLY)
    try:
        os.fsync(directory)
    finally:
        os.close(directory)


if any(name.startswith(terminal_name + ".") for name in siblings):
    # A previous archive of this very file stopped before the unlink: finish it.
    os.unlink(terminal_path)
    fsync_dir()
    raise SystemExit(0)
stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
archive_path = f"{terminal_path}.{stamp}.{uuid.uuid4().hex[:12]}"
# os.link refuses an existing name: the archive name is never overwritten.
os.link(terminal_path, archive_path, follow_symlinks=False)
fsync_dir()
current = os.lstat(terminal_path)
if (current.st_dev, current.st_ino) != (terminal.st_dev, terminal.st_ino):
    os.unlink(archive_path)
    raise SystemExit("previous terminal name changed during archive")
os.unlink(terminal_path)
fsync_dir()
print(f"housekeeping: previous {terminal_name} archived as {os.path.basename(archive_path)}", file=sys.stderr)
PY
}

_closed_receipt_identity() { # <closed path> <agent> <session-id>
  python3 - "$1" "$2" "$3" <<'PY'
import os
import re
import stat
import sys
import uuid

path, expected_agent, expected_session = sys.argv[1:]
flags = os.O_RDONLY
if hasattr(os, "O_NOFOLLOW"):
    flags |= os.O_NOFOLLOW
fd = os.open(path, flags)
try:
    info = os.fstat(fd)
    named = os.lstat(path)
    if (
        not stat.S_ISREG(info.st_mode)
        or (info.st_dev, info.st_ino) != (named.st_dev, named.st_ino)
        or info.st_uid != os.getuid()
        or info.st_nlink != 1
        or stat.S_IMODE(info.st_mode) & 0o022
    ):
        raise SystemExit(1)
    content = b""
    while True:
        chunk = os.read(fd, 1024 * 1024)
        if not chunk:
            break
        content += chunk
finally:
    os.close(fd)
lines = content.decode("utf-8").splitlines()
if [line[7:] for line in lines if line.startswith("agent: ")] != [expected_agent]:
    raise SystemExit(1)
if [line[12:] for line in lines if line.startswith("session_id: ")] != [expected_session]:
    raise SystemExit(1)
close_keys = (
    "close_protocol",
    "close_attempt_id",
    "close_destination",
    "close_terminal_inode",
    "closed_at",
)
fields = {}
for key in close_keys:
    prefix = key + ": "
    found = [line[len(prefix):] for line in lines if line.startswith(prefix)]
    if len(found) != 1 or not found[0]:
        raise SystemExit(1)
    fields[key] = found[0]
if fields["close_protocol"] != "durable-v2":
    raise SystemExit(1)
try:
    attempt = uuid.UUID(fields["close_attempt_id"])
except (AttributeError, ValueError):
    raise SystemExit(1)
if attempt.version != 4 or str(attempt) != fields["close_attempt_id"]:
    raise SystemExit(1)
expected_destination = os.path.join(
    os.path.realpath(os.path.dirname(path)),
    os.path.basename(path),
)
if fields["close_destination"] != expected_destination:
    raise SystemExit(1)
expected_inode = "%d:%d" % (info.st_dev, info.st_ino)
if (
    not re.fullmatch(r"[0-9]+:[0-9]+", fields["close_terminal_inode"])
    or fields["close_terminal_inode"] != expected_inode
):
    raise SystemExit(1)
PY
}

# yaml_task_line <value> -- render a "task: <value>" YAML line, quoting the
# value only when PyYAML's own writer decides it needs quoting. session-guard
# used to write this field with a bare `echo "task: $TASK"`: a value
# containing a literal ": " (a real one arrived 2026-09-09, "РП170: R15-триаж
# ...") produced a line no strict YAML parser can read back as a mapping,
# leaving the semaphore ambiguous to any such reader -- see
# bug-2026-09-09-git-wrapper-blocked-by-corrupt-semaphore.md. Delegates to
# PyYAML rather than reimplementing the plain-scalar grammar in bash, and
# falls back to the old bare form if PyYAML is unavailable -- a missing
# dependency degrades to previous behaviour instead of failing `open`. Not
# reused for other semaphore fields (e.g. `housekeeping:`/`slug:`, see the
# comment at their write site) -- those are matched elsewhere by exact
# raw-string equality and doubling as filename components, so quoting them
# would trade this bug for a different one, not just extend the same fix.
# width=10**7 disables PyYAML's default 80-column wrapping (cold review of
# this same fix, 2026-09-10): ordinary prose long enough to exceed 80
# columns -- not an edge case -- was folded onto a continuation line that
# every raw `grep '^task: ' | cut` reader then silently truncated away,
# reintroducing the same corruption class by length instead of by ": ".
# Embedded newlines fold the scalar the same way regardless of width, so
# they are collapsed to spaces first -- this field is documented as
# single-line, not free-form multi-line text.
yaml_task_line() {
  python3 -c '
import sys
value = " ".join(sys.argv[1].splitlines())
try:
    import yaml
except ImportError:
    # #1006: the bare fallback used to print the raw value unescaped,
    # reintroducing the exact ": "-in-value corruption this function exists
    # to fix (bug-2026-09-09-...), just only when PyYAML happens to be
    # missing. A double-quoted YAML scalar accepts the same range of values
    # that PyYAML would reach for quoting on, without needing the full
    # plain-scalar grammar.
    escaped = value.replace("\\", "\\\\").replace("\"", "\\\"")
    print("task: \"%s\"" % escaped)
    raise SystemExit(0)
sys.stdout.write(yaml.safe_dump({"task": value}, allow_unicode=True, default_flow_style=False, width=10**7).rstrip("\n"))
' "$1"
}

# resolve_orz_sessions_dir -- forward-port from ~/IWE/scripts/session-guard.sh
# (WP-526 Phase 2, 29.08; this FMT copy stays on the reduced/freeze-canonical
# variant per WP-546, so only this one function is ported, not the file).
# Three-way resolver for the sessions-content root: MC-sessions is created
# "on demand", not by setup.sh (pilot decision 18.08), so an install that
# never adopted it must keep working exactly as before this function existed.
#   1. IWE_SESSIONS_ROOT set explicitly -- always fail-closed if broken,
#      never falls back: an explicit override is a deliberate choice, a
#      silent bypass of it would hide a real misconfiguration.
#   2. Default path ($IWE_ROOT/MC-sessions) exists and is a valid git repo
#      -- the normal case for an already-migrated checkout.
#   3. Default path exists but ISN'T a valid git repo -- looks like a
#      broken migration, not a fresh install. Fail-closed: falling back
#      here would create a second, undetected source of truth for an
#      already-migrated user.
#   4. Default path doesn't exist at all -- genuinely unmigrated. Legacy
#      fallback to "$GOV_REPO/sessions" with a visible WARN, same
#      behaviour as before this function existed.
# governance_checkout_for_cwd -- the governance checkout this session works in.
# Without --isolate the semaphore always recorded the canonical path, even
# when open ran from a manual `git worktree add` of the governance repo, so
# close never looked at that worktree's unpushed commits (issue #823). A
# linked worktree is recognised by sharing the canonical repo's git common
# dir; anything else keeps the canonical path.
# git_common_dir DIR -- physical path of DIR's shared git dir (same for the
# main checkout and every linked worktree of one repository).
git_common_dir() {
  (cd "$1" 2>/dev/null && cd "$(git rev-parse --git-common-dir 2>/dev/null)" 2>/dev/null && pwd -P) || true
}
# same_git_repo A B -- A and B are checkouts (main or linked) of one repository.
same_git_repo() {
  local a b
  a=$(git_common_dir "$1"); b=$(git_common_dir "$2")
  [ -n "$a" ] && [ "$a" = "$b" ]
}
governance_checkout_for_cwd() {
  local canon="$IWE_ROOT/$GOV_REPO" top
  top=$(git rev-parse --show-toplevel 2>/dev/null || true)
  if [ -n "$top" ] && [ "$(realpath "$top" 2>/dev/null)" != "$(realpath "$canon" 2>/dev/null)" ] \
     && same_git_repo "$top" "$canon"; then
    realpath "$top"
    return 0
  fi
  echo "$canon"
}

# --no-create: report the legacy path without creating it (open under
# --isolate decides where the scaffold goes only after the worktree exists).
resolve_orz_sessions_dir() {
  if [ -n "${IWE_SESSIONS_ROOT:-}" ]; then
    if [ -d "$IWE_SESSIONS_ROOT" ] && git -C "$IWE_SESSIONS_ROOT" rev-parse --git-dir >/dev/null 2>&1; then
      echo "$IWE_SESSIONS_ROOT"
      return 0
    fi
    fail "IWE_SESSIONS_ROOT=$IWE_SESSIONS_ROOT задан явно, но недоступен или не git-репозиторий"
  fi

  local default_mc="$IWE_ROOT/MC-sessions"
  if [ -d "$default_mc" ]; then
    if git -C "$default_mc" rev-parse --git-dir >/dev/null 2>&1; then
      echo "$default_mc"
      return 0
    fi
    fail "MC-sessions существует ($default_mc), но не похож на git-репозиторий -- похоже на сломанную мигрированную установку, не откатываюсь на legacy-путь молча"
  fi

  echo "WARN: MC-sessions не найден ($default_mc) -- использую legacy-путь \$GOV_REPO/sessions (обычное поведение немигрированной установки шаблона)" >&2
  local legacy="$IWE_ROOT/$GOV_REPO/sessions"
  [ "${1:-}" = "--no-create" ] || mkdir -p "$legacy"
  echo "$legacy"
}
# Passive default here (no resolver call, no side effect) -- this line runs
# for EVERY subcommand, including ones unrelated to sessions storage
# (pre-commit-check fires on every git commit as a hook; note-file,
# lock-hot-file don't touch ORZ_DIR at all). Calling the strict resolver
# unconditionally would print its WARN on every commit for an unmigrated
# install, and hard-fail unrelated git operations for a broken migration.
# `open` (the only writer) calls resolve_orz_sessions_dir() itself, below.
ORZ_DIR="$IWE_ROOT/$GOV_REPO/sessions"

semaphore_epoch() {
  local semaphore="$1" timestamp=""
  timestamp=$(grep -E '^(opened_at|created_at): ' "$semaphore" | head -1 | cut -d' ' -f2- || true)
  [ -n "$timestamp" ] || return 1
  date -u -j -f "%Y-%m-%dT%H:%M:%SZ" "$timestamp" +%s 2>/dev/null \
    || date -u -d "$timestamp" +%s 2>/dev/null
}

# --- Lease: the semaphore's right to allow commits (WP-484 Phase 49, 04.08, peer session with Codex) ---
#
# The semaphore carries two DIFFERENT functions that until now were glued together in a single
# `.open` state:
#   A — "the session exists, do not touch it";
#   B — "this session's files are allowed to be committed" (scope gate below).
# WP-507 (30.07) — an abandoned 4.5h semaphore handed out function B to foreign files.
# This was treated with an age-based auto-quarantine in `open`, but that takes away function A:
# any session older than the TTL went to `.orphaned-*` as soon as the same agent
# opened a second one, and afterwards could not finish Quick Close (`close`
# picks only `*.open`). On disk there are 155 such files against 293 closed
# normally. Separating the functions removes the conflict: age revokes only B.
#
# The lease lives in a SEPARATE file `<semaphore>.lease`, not as a line in the semaphore:
#   1. an append to the semaphore moves its mtime, and the scope gate compares the files' mtime
#      with the semaphore's mtime — extending the lease would silently revoke the right from files
#      edited before the extension;
#   2. repeated appends make "first or last entry" ambiguous
#      (sweep_orphaned_semaphores above reads `head -1`);
#   3. the lease file name is derived from the semaphore name — the binding to a specific
#      session is structural, so someone else's lease cannot be extended "while at it".
# Default 24h, not the author's 4h: WP-484 Phase 49 protected against an orphaned
# semaphore handing commit rights to a DIFFERENT concurrent agent on the same
# checkout (author runs Kimi+Codex+Claude in parallel). A solo install has no
# second agent to race against, so the original 4h just blocked a normal
# single-session workday without protecting anything — set IWE_SESSION_LEASE_SEC
# explicitly if you do run concurrent agents against one checkout.
LEASE_SEC="${IWE_SESSION_LEASE_SEC:-86400}"  # 24h; extension — `renew`

lease_deadline_epoch() {
  local semaphore="$1" base_epoch renewed_at renewed_epoch=""
  base_epoch=$(semaphore_epoch "$semaphore") || return 1
  if [ -f "${semaphore}.lease" ]; then
    renewed_at=$(grep '^renewed_at: ' "${semaphore}.lease" | tail -1 | cut -d' ' -f2- || true)
    if [ -n "$renewed_at" ]; then
      renewed_epoch=$(date -u -j -f "%Y-%m-%dT%H:%M:%SZ" "$renewed_at" +%s 2>/dev/null \
        || date -u -d "$renewed_at" +%s 2>/dev/null || echo "")
    fi
  fi
  if [ -n "$renewed_epoch" ] && [ "$renewed_epoch" -gt "$base_epoch" ]; then
    base_epoch="$renewed_epoch"
  fi
  echo $(( base_epoch + LEASE_SEC ))
}

# A semaphore without a parseable timestamp (pre-WP-484 or corrupt) does NOT get
# authority: this is exactly the case the independent review of 01.08 flagged as a risk of
# weakening the scope gate, and the auto-quarantine does not cover it by design.
lease_valid() {
  local semaphore="$1" deadline
  deadline=$(lease_deadline_epoch "$semaphore") || return 1
  [ "$(date +%s)" -lt "$deadline" ]
}

sweep_orphaned_semaphores() {
  local semaphore pid age epoch quarantined=0 ambiguous=0
  while IFS= read -r semaphore; do
    [ -f "$semaphore" ] || continue
    pid=$(grep '^pid: ' "$semaphore" | head -1 | cut -d' ' -f2- || true)
    if [[ "$pid" =~ ^[0-9]+$ ]]; then
      if ! kill -0 "$pid" 2>/dev/null; then
        if bash "$SESSION_GUARD_SELF" __quarantine-dead "$semaphore" "$pid" >/dev/null; then
          echo "WARNING: orphaned semaphore $(basename "$semaphore") quarantined: pid $pid is dead" >&2
          quarantined=$((quarantined + 1))
        else
          echo "WARNING: dead-pid semaphore $(basename "$semaphore") changed or could not be locked; kept for review" >&2
          ambiguous=$((ambiguous + 1))
        fi
      fi
      continue
    fi

    epoch=$(semaphore_epoch "$semaphore" || true)
    [ -n "$epoch" ] || {
      echo "WARNING: semaphore $(basename "$semaphore") has no live pid or parseable timestamp; manual review required" >&2
      ambiguous=$((ambiguous + 1))
      continue
    }
    age=$(( $(date +%s) - epoch ))
    if [ "$age" -gt 1800 ]; then
      echo "WARNING: semaphore $(basename "$semaphore") is ${age}s old without pid proof; kept for manual review" >&2
      ambiguous=$((ambiguous + 1))
    fi
  done < <(find "$SESSION_DIR" -name '*.open' -type f 2>/dev/null)
  echo "Semaphore sweep: quarantined=$quarantined ambiguous=$ambiguous"
}
orz_agent_name() {
  case "$1" in
    kimi) echo "kimi-headless" ;;
    *)    echo "$1" ;;
  esac
}

# WP-464: pick the semaphore matching --wp/--slug among an agent's open
# semaphores. Ambiguous only when 2+ are open and none match — fails loudly
# with the candidate list instead of guessing "newest" (bug-2026-06-23,
# bug-2026-07-03-close-ignores-wp-arg, bug-2026-07-04-ptr-collision).
#
# Return codes (caller must check — this function never calls `exit`: inside
# a `$(...)` substitution `exit` only kills the subshell, not the script,
# code review a8fe9ded caught this):
#   0 — printed the selected semaphore path to stdout
#   1 — no open semaphore at all for this agent
#   2 — ambiguous or requested --wp/--slug matched nothing; candidate list
#       already printed to stderr, caller should just propagate a failure
# WP-484 Ф301 (И-11), adapted from the author's source 11.11: a second live semaphore
# for the same work in the same conversation is how a session ends up with a mark
# nobody closes. Opening stays allowed (the peer skill legitimately opens its own
# after the WP Gate); the sibling is named at open, not discovered later. Only the
# harness conversation id can tell "same conversation", so without it nothing is said.
_wp_key() { # <wp> — comparable form: WP-44, 044 and 44 name one card
  local n
  if type wp_num_normalize >/dev/null 2>&1 && n=$(wp_num_normalize "$1" 2>/dev/null) && [ -n "$n" ]; then
    printf '%s\n' "$n"
  else
    printf '%s\n' "$1"
  fi
}

warn_sibling_semaphores() { # <agent> <wp> <slug> <own .open path>
  local agent="$1" wp_key slug="$3" own="$4" file other_wp other_slug
  local own_harness
  own_harness=$(_caller_harness_id "$agent")
  [ -n "$own_harness" ] || return 0
  wp_key=$(_wp_key "$2")
  # Same agent only: `close --slug` selects among this agent's semaphores, so the
  # printed exit must address one of them.
  for file in "$SESSION_DIR/$agent"-*.open; do
    [ -f "$file" ] && [ "$file" != "$own" ] || continue
    grep -qxF "harness_session_id: $own_harness" "$file" || continue
    # Housekeeping semaphores carry no wp: line; a file may vanish between reads.
    # Under `set -euo pipefail` a failed read must skip the file, not abort open.
    other_wp=$(grep -m1 '^wp: ' "$file" | cut -d' ' -f2-) || continue
    [ -n "$other_wp" ] && [ "$(_wp_key "$other_wp")" = "$wp_key" ] || continue
    other_slug=$(grep -m1 '^slug: ' "$file" | cut -d' ' -f2-) || continue
    [ -n "$other_slug" ] && [ "$other_slug" != "$slug" ] || continue
    printf "open: ПРЕДУПРЕЖДЕНИЕ: в этой беседе на тот же РП уже есть живая отметка '%s' (%s). Когда её работа закончена, закрой её: session-guard.sh close --agent %q --slug %q\n" \
      "$other_slug" "$(basename "$file")" "$agent" "$other_slug" >&2
  done
}

list_candidates() { # list_candidates <agent> — one path per line, newest first
  ls -t "$SESSION_DIR/${1}"-*.open 2>/dev/null || true
}

print_candidates() { # print_candidates <candidates> — human-readable list to stderr
  local cand
  while IFS= read -r cand; do
    [ -z "$cand" ] && continue
    echo "  $(basename "$cand")  wp=$(grep "^wp: " "$cand" | cut -d' ' -f2-)  slug=$(grep "^slug: " "$cand" | cut -d' ' -f2-)" >&2
  done <<< "$1"
}

select_semaphore() {
  local agent="$1" want_wp="$2" want_slug="$3"
  local candidates cand cand_wp cand_slug count
  local matches=()

  candidates=$(list_candidates "$agent")
  [ -z "$candidates" ] && return 1

  if [ -n "$want_wp" ] || [ -n "$want_slug" ]; then
    while IFS= read -r cand; do
      [ -z "$cand" ] && continue
      cand_wp=$(grep "^wp: " "$cand" | cut -d' ' -f2- || true)
      cand_slug=$(grep "^slug: " "$cand" | cut -d' ' -f2- || true)
      # WP-530 Phase 12 (20.08, peer session with Codex): with both selectors given, this
      # must be an intersection -- a plain OR (as this copy had until now)
      # matches a stale sibling session sharing only the wp, causing false
      # ambiguity. Synced from the canonical ~/IWE/scripts/session-guard.sh
      # (WP-484 Phase 49, 04.08) -- same fix, this copy just hadn't received it.
      if { [ -n "$want_wp" ] && [ -n "$want_slug" ] &&
           [ "$cand_wp" = "$want_wp" ] && [ "$cand_slug" = "$want_slug" ]; } || \
         { [ -z "$want_slug" ] && [ -n "$want_wp" ] && [ "$cand_wp" = "$want_wp" ]; } || \
         { [ -z "$want_wp" ] && [ -n "$want_slug" ] && [ "$cand_slug" = "$want_slug" ]; }; then
        matches+=("$cand")
      fi
    done <<< "$candidates"

    if [ "${#matches[@]}" -eq 1 ]; then
      echo "${matches[0]}"
      return 0
    fi

    # WP-484 Phase 49 (04.08, Codex): previously there was a `break` on the first match here,
    # meaning that with two open sessions of the same WP the newest by
    # mtime was simply chosen — and `close` closed the wrong session, while `note-file` gave the right to
    # commit to someone else's work. Several matches are a refusal, not a guess: specify
    # --slug or --session-id.
    if [ "${#matches[@]}" -gt 1 ]; then
      echo "session-guard: под wp='$want_wp' slug='$want_slug' подходит несколько сессий агента '$agent' — уточни:" >&2
      print_candidates "$(printf '%s\n' "${matches[@]}")"
      return 2
    fi

    # Explicit --wp/--slug was given and matched nothing — never silently
    # fall back to "the only open one", even when there's exactly one.
    # Falling back here would close/note-file the WRONG session under the
    # operator's own explicit (but mistyped/stale) --wp, defeating the
    # entire point of this fix.
    echo "session-guard: ни один открытый семафор агента '$agent' не совпал с wp='$want_wp' slug='$want_slug':" >&2
    print_candidates "$candidates"
    return 2
  fi

  count=$(echo "$candidates" | grep -c . || true)
  if [ "$count" -eq 1 ]; then
    echo "$candidates"
    return 0
  fi

  echo "session-guard: несколько открытых семафоров для агента '$agent' — укажи --wp/--slug:" >&2
  while IFS= read -r cand; do
    [ -z "$cand" ] && continue
    cand_wp=$(grep "^wp: " "$cand" | cut -d' ' -f2- || true)
    cand_slug=$(grep "^slug: " "$cand" | cut -d' ' -f2- || true)
    echo "  $(basename "$cand")  wp=$cand_wp  slug=$cand_slug" >&2
  done <<< "$candidates"
  return 2
}

resolve_semaphore_by_session_id() { # <agent> <session-id> [wp] [slug]
  local agent="$1" session_id="$2" want_wp="${3:-}" want_slug="${4:-}"
  local semaphore sem_wp sem_slug
  _safe_session_token "$agent" || {
    echo "небезопасный agent '$agent'" >&2
    return 2
  }
  _safe_session_token "$session_id" || {
    echo "небезопасный --session-id '$session_id'" >&2
    return 2
  }
  semaphore="$SESSION_DIR/${agent}-${session_id}.open"
  [ -f "$semaphore" ] || return 1
  sem_wp=$(grep '^wp: ' "$semaphore" | cut -d' ' -f2- || true)
  sem_slug=$(grep '^slug: ' "$semaphore" | cut -d' ' -f2- || true)
  if [ -n "$want_wp" ] && [ "$sem_wp" != "$want_wp" ]; then
    echo "--session-id $session_id указывает на wp='$sem_wp', а передан --wp='$want_wp'" >&2
    return 2
  fi
  if [ -n "$want_slug" ] && [ "$sem_slug" != "$want_slug" ]; then
    echo "--session-id $session_id указывает на slug='$sem_slug', а передан --slug='$want_slug'" >&2
    return 2
  fi
  echo "$semaphore"
}

_owner_pid_is_live_ancestor() { # <pid>; call-shape guard, not authentication
  local owner_pid="$1" current="$PPID" hops=0
  [[ "$owner_pid" =~ ^[1-9][0-9]*$ ]] || return 1
  kill -0 "$owner_pid" 2>/dev/null || return 1
  # Bash may tail-exec the final `bash session-guard.sh ...` in a wrapper; in
  # that legitimate shape the wrapper's $$ becomes this process's $$ rather
  # than appearing in the PPID chain.
  [ "$owner_pid" = "$$" ] && return 0
  while [[ "$current" =~ ^[1-9][0-9]*$ ]] && [ "$hops" -lt 16 ]; do
    [ "$current" = "$owner_pid" ] && return 0
    [ "$current" = "1" ] && break
    current=$(ps -o ppid= -p "$current" 2>/dev/null | tr -d '[:space:]')
    hops=$((hops + 1))
  done
  return 1
}

# --- parse args ---
WP=""
TASK=""
FILES=""
SLUG=""
AGENT="${IWE_AGENT:-}"
HOUSEKEEPING=""
PERSONALITY=""
SESSION_ID_ARG=""
OWNER_PID=""
CLEANUP_ORPHANS=0
FORCE_NO_REFLECTION=""
CLOSE_PATH=""
ISOLATE_FLAG=0
BASE_SHA=""
ISOLATED_WORKTREE_PATH=""
ISOLATED_WORKTREE_BRANCH=""
FORCE_FLAG=0
UNFREEZE_REASON=""
CANONICAL_OWNER=""
ONLY_OWN_HARNESS=0
KIMI_CALL=""
KIMI_GUARD_SESSION_ID=""
POSITIONAL=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --wp)     WP="$2"; shift 2 ;;
    --task)   TASK="$2"; shift 2 ;;
    --files)  FILES="$2"; shift 2 ;;
    --slug|--topic) SLUG="$2"; shift 2 ;;
    --agent)  AGENT="$2"; shift 2 ;;
    --isolate) ISOLATE_FLAG=1; shift ;;
    --base-sha) BASE_SHA="$2"; shift 2 ;;
    --force) FORCE_FLAG=1; shift ;;
    --reason) UNFREEZE_REASON="$2"; shift 2 ;;
    --canonical-owner) CANONICAL_OWNER="$2"; shift 2 ;;
    --housekeeping) HOUSEKEEPING="$2"; shift 2 ;;
    --only-own-harness) ONLY_OWN_HARNESS=1; shift ;;
    --kimi-call) KIMI_CALL="${2:?--kimi-call требует номер запроса}"; shift 2 ;;
    --personality) PERSONALITY="$2"; shift 2 ;;
    --session-id) SESSION_ID_ARG="$2"; shift 2 ;;
    --owner-pid) OWNER_PID="$2"; shift 2 ;;
    --since)  SINCE="$2"; shift 2 ;;
    --cleanup-orphans) CLEANUP_ORPHANS=1; shift ;;
    --force-no-reflection) FORCE_NO_REFLECTION="$2"; shift 2 ;;
    --close-path) CLOSE_PATH="$2"; shift 2 ;;
    --)       shift; POSITIONAL+=("$@"); break ;;
    # WP-7 Phase 83: was a silent `shift` -- unrecognized flags vanished with no diagnostic.
    -*)       fail "неизвестный флаг: $1" 1 ;;
    *)        POSITIONAL+=("$1"); shift ;;
  esac
done

if [ -z "$AGENT" ] && { [ "$CMD" = "open" ] || [ "$CMD" = "close" ]; }; then
  fail "--agent обязателен для open/close (или переменная IWE_AGENT)" 1
fi

if [ -n "$KIMI_CALL" ]; then
  case "$AGENT:$CMD:$HOUSEKEEPING:$ONLY_OWN_HARNESS" in
    kimi:open:day-open:0|kimi:open:day-close:0|kimi:close:day-open:1|kimi:close:day-close:1) ;;
    *) fail "--kimi-call применяется к открытию и снятию своей отметки дня в Кими" 1 ;;
  esac
fi

# An update never edits the user's Kimi config, and its reminder is often read by Claude only: a Kimi whose
# connection is outdated says so itself when it opens a session (WP-592 F6). Any other answer stays quiet.
_warn_outdated_kimi_connection() {
  [ "$AGENT" = kimi ] || return 0
  local installer="${SESSION_GUARD_SELF%/*}/../setup/install-kimi-guards.py" python answer rc=0
  [ -f "$installer" ] || installer="$IWE_ROOT/FMT-exocortex-template/setup/install-kimi-guards.py"
  [ -f "$installer" ] || return 0
  python=$(bash "${SESSION_GUARD_SELF%/*}/lib/find-python3.sh" --stdlib-only 2>/dev/null) || return 0
  answer=$("$python" "$installer" --workspace "$IWE_ROOT" --check 2>/dev/null) || rc=$?
  if [ "$rc" -eq 5 ]; then
    { echo "⚠️  Скажи об этом пилоту:"; printf '%s\n' "$answer" | sed -n '/^Kimi /,$p'; } >&2
    return 0
  fi
  [ "$rc" -eq 4 ] || return 0
  echo "⚠️  Подключение Kimi к IWE устарело, часть возможностей не работает. Скажи об этом пилоту: пусть выполнит в терминале python3 \"$installer\" --workspace \"$IWE_ROOT\" и начнёт новую беседу." >&2
}

_consume_kimi_call() {
  [ -n "$KIMI_CALL" ] || return 0
  local kimi_python
  kimi_python=$(bash "${SESSION_GUARD_SELF%/*}/lib/find-python3.sh" --stdlib-only) || fail "не найден Python для отметки Кими" 3
  KIMI_GUARD_SESSION_ID=$("$kimi_python" "$IWE_ROOT/.codex/hooks/kimi_housekeeping.py" "$IWE_ROOT" \
    "$KIMI_CALL" "$CMD" "$HOUSEKEEPING") || fail "не подтверждён номер текущего разговора Кими" 3
}

# Internal one-semaphore sweep worker.  Running it as a child lets every
# candidate use the same exec-held per-session lock without nesting locks for
# unrelated sessions in the parent audit process.
if [ "$CMD" = "__quarantine-dead" ]; then
  [ "${#POSITIONAL[@]}" -eq 2 ] || fail "internal quarantine: expected semaphore and pid" 1
  QUARANTINE_SEM=$(_canonical_session_path "${POSITIONAL[0]}") \
    || fail "internal quarantine: path outside session directory" 1
  QUARANTINE_PID="${POSITIONAL[1]}"
  [[ "$QUARANTINE_PID" =~ ^[1-9][0-9]*$ ]] || fail "internal quarantine: invalid pid" 1
  [ -f "$QUARANTINE_SEM" ] || fail "internal quarantine: open semaphore disappeared" 1
  QUARANTINE_AGENT=$(grep '^agent: ' "$QUARANTINE_SEM" | cut -d' ' -f2- || true)
  QUARANTINE_SESSION=$(grep '^session_id: ' "$QUARANTINE_SEM" | cut -d' ' -f2- || true)
  _safe_session_token "$QUARANTINE_AGENT" || fail "internal quarantine: invalid agent identity" 1
  _safe_session_token "$QUARANTINE_SESSION" || fail "internal quarantine: no exact session identity" 1
  _ensure_session_transition_lock "$QUARANTINE_SEM" "$QUARANTINE_SESSION"
  # Issue #1461: a housekeeping open made before the #1419 fix can sit next to
  # an earlier run's .closed, which makes the identity check below refuse
  # forever. Archive that leftover first, but only for a housekeeping
  # semaphore whose file name (already confined to SESSION_DIR above) is
  # exactly the one open --housekeeping builds for this agent and session:
  # no other session's terminal file is moved.
  if [[ "$QUARANTINE_SESSION" == housekeeping-* ]] \
    && [ "$(basename "$QUARANTINE_SEM")" = "${QUARANTINE_AGENT}-${QUARANTINE_SESSION}.open" ]; then
    _archive_previous_terminal "${QUARANTINE_SEM}.closed" "$QUARANTINE_SEM" \
      || fail "internal quarantine: previous .closed could not be archived" 1
  fi
  _locked_open_identity "$QUARANTINE_SEM" "$QUARANTINE_AGENT" "$QUARANTINE_SESSION" 0 \
    || fail "internal quarantine: identity changed or close already staged" 1
  [ "$(grep '^pid: ' "$QUARANTINE_SEM" | head -1 | cut -d' ' -f2- || true)" = "$QUARANTINE_PID" ] \
    || fail "internal quarantine: owner pid changed" 1
  ! kill -0 "$QUARANTINE_PID" 2>/dev/null \
    || fail "internal quarantine: owner pid is alive again" 1
  _terminal_move_no_clobber "$QUARANTINE_SEM" "${QUARANTINE_SEM}.orphaned-dead-pid" \
    || fail "internal quarantine: terminal destination collision" 1
  rm -f "${QUARANTINE_SEM}.lease"
  exit 0
fi

# --- isolate helpers shared by WP-bound and housekeeping opens ---
# _isolate_fetch_reason <git-fetch-stderr> <branch>: a classified cause only.
# Git may echo credentials embedded in a remote URL, so the raw error is never printed.
_isolate_fetch_reason() {
  case "$1" in
    *"Could not resolve host"*|*"Name or service not known"*) echo "имя сервера не разрешается" ;;
    *"Failed to connect"*|*"Connection refused"*|*"Network is unreachable"*|*"Could not connect"*) echo "нет соединения с origin" ;;
    *"Authentication failed"*|*"Permission denied (publickey)"*|*"could not read Username"*) echo "ошибка авторизации origin" ;;
    *"couldn't find remote ref"*) echo "на origin нет ветки $2" ;;
    *) echo "причина не классифицирована; проверь git fetch origin $2 локально" ;;
  esac
}

# _isolate_add_worktree <base> <path> <branch> <start-ref> <store-real> [offline]
# Creates the worktree on a new branch and removes it again if it resolved outside
# the isolated-worktrees store. `offline` = start from a verified local commit
# without any remote query (no lazy fetch of partial-clone objects).
_isolate_add_worktree() {
  local base="$1" path="$2" branch="$3" start="$4" store_real="$5" mode="${6:-}" real
  if [ "$mode" = offline ]; then
    GIT_NO_LAZY_FETCH=1 git -C "$base" worktree add -b "$branch" "$path" "$start" \
      || fail "--isolate: git worktree add от --base-sha не удался" 1
  else
    git -C "$base" worktree add -b "$branch" "$path" "$start" \
      || fail "--isolate: git worktree add не удался" 1
  fi
  real=$(realpath "$path" 2>/dev/null || echo "$path")
  case "$real" in
    "$store_real"/*) : ;;
    *)
      git -C "$base" worktree remove --force "$path" 2>/dev/null || rm -rf "$path"
      fail "--isolate: worktree вне store — удалён" 1
      ;;
  esac
}

# _publish_isolated_worktree <semaphore>: on close, deliver the commits of the
# session's isolated worktree (isolate-push) and remove it; a failed push keeps it.
_publish_isolated_worktree() {
  local sem="$1" wt push_bin target
  wt=$(grep "^isolated_worktree: " "$sem" 2>/dev/null | head -1 | cut -d" " -f2- || true)
  [ -n "$wt" ] && [ -d "$wt" ] || return 0
  # The helper file is optional above, so an installation without it keeps closing as before.
  if type warn_edits_left_in_main_checkout >/dev/null 2>&1; then
    warn_edits_left_in_main_checkout "$sem" "$wt"
  fi
  if ! push_bin=$(resolve_isolate_push_script); then
    echo "⚠️  isolate-push.sh не найден ($GOV_REPO/scripts, $IWE_ROOT/scripts или $(dirname "$SESSION_GUARD_SELF")) — worktree оставлен: $wt" >&2
    return 0
  fi
  echo "session-guard: close: isolate-push через $push_bin" >&2
  # The same target open isolated from: origin's default branch, `main`
  # only when origin/HEAD is unknown. A hard-coded `main` never delivered
  # a repo whose default branch is named otherwise.
  target="$(git -C "$wt" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's#^refs/remotes/origin/##' || true)"
  target="${target:-main}"
  if ! IWE_GOVERNANCE_REPO="$GOV_REPO" bash "$push_bin" "$wt" "$target"; then
    echo "⚠️  isolate-push не завершился успешно — worktree оставлен: $wt" >&2
    return 0
  fi
  git -C "$(git -C "$wt" rev-parse --git-common-dir 2>/dev/null | sed "s|/.git$||;s|/$||" || true)" worktree remove --force "$wt" 2>/dev/null \
    || git worktree remove --force "$wt" 2>/dev/null \
    || echo "⚠️  не удалось удалить isolate worktree $wt" >&2
}

# Housekeeping reasons whose protocol writes the governance documents and may
# therefore work in an isolated copy without a WP (issue #1659: the weekly and
# monthly strategy session edits the week documents, which are no work product).
ISOLATABLE_HOUSEKEEPING_REASONS='^strategy-session$'

# _open_housekeeping_isolate: create the isolated copy of the governance repository
# for `open --housekeeping <reason> --isolate`; sets ISOLATED_WORKTREE_PATH/_BRANCH.
# Run from the governance repository only: the reason exists for its documents.
_open_housekeeping_isolate() {
  local base default_branch store store_real name fetch_error fetch_rc local_sha offline_command
  type with_isolate_lock >/dev/null 2>&1 || fail "--isolate: session-guard-isolate-lib.sh не подключён" 1
  base="$(git rev-parse --show-toplevel 2>/dev/null || true)"
  [ -n "$base" ] || fail "--isolate: текущий каталог не git-репозиторий" 1
  same_git_repo "$base" "$IWE_ROOT/$GOV_REPO" \
    || fail "open --housekeeping ${HOUSEKEEPING} --isolate: запусти из репозитория управления ($IWE_ROOT/$GOV_REPO), а не из $base" 1
  default_branch="$(git -C "$base" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's#^refs/remotes/origin/##' || true)"
  default_branch="${default_branch:-main}"
  store="$IWE_ROOT/.iwe-runtime/isolated-worktrees"
  mkdir -p "$store"
  store_real="$(realpath "$store")"
  # A timestamp and entropy keep every run on its own branch: the semaphore name is
  # fixed per reason, but a published copy's branch must not be reused.
  name="${AGENT}-${HK_SESSION_ID}-$(date +%s)-$(isolate_entropy_suffix)"
  ISOLATED_WORKTREE_PATH="$store/$name"
  ISOLATED_WORKTREE_BRANCH="session-isolate/$name"
  printf 'session-guard: --isolate: изолирую %q (remote: origin)\n' "$base" >&2
  if [ -n "${BASE_SHA:-}" ]; then
    GIT_NO_LAZY_FETCH=1 git -C "$base" cat-file -e "${BASE_SHA}^{commit}" 2>/dev/null \
      || fail "--isolate: --base-sha '$BASE_SHA' не является коммитом в ($base)" 1
    with_isolate_lock "$name" _isolate_add_worktree "$base" "$ISOLATED_WORKTREE_PATH" \
      "$ISOLATED_WORKTREE_BRANCH" "$BASE_SHA" "$store_real" offline
  else
    if ! fetch_error=$(LC_ALL=C GIT_TERMINAL_PROMPT=0 git -C "$base" fetch origin "$default_branch" 2>&1); then
      fetch_rc=$?
      echo "session-guard: --isolate: origin/$default_branch недоступен: $(_isolate_fetch_reason "$fetch_error" "$default_branch") (git fetch, код $fetch_rc)." >&2
      local_sha=$(git -C "$base" rev-parse --verify 'HEAD^{commit}' 2>/dev/null || true)
      if [ -n "$local_sha" ]; then
        printf -v offline_command '%q ' bash "$SESSION_GUARD_SELF" open --housekeeping "$HOUSEKEEPING" --isolate --agent "$AGENT" --base-sha "$local_sha"
        printf 'session-guard: Офлайн после проверки ревизии: (cd -- %q && %s)\n' "$base" "$offline_command" >&2
      fi
      fail "--isolate: отдельная копия не создана; канон не изменён" 1
    fi
    with_isolate_lock "$name" _isolate_add_worktree "$base" "$ISOLATED_WORKTREE_PATH" \
      "$ISOLATED_WORKTREE_BRANCH" "origin/$default_branch" "$store_real"
  fi
  ISOLATED_WORKTREE_PATH=$(realpath "$ISOLATED_WORKTREE_PATH" 2>/dev/null) \
    || fail "--isolate: не удалось канонизировать путь worktree" 1
}

# --- OPEN ---
if [ "$CMD" = "open" ]; then
  [ "${#POSITIONAL[@]}" -eq 0 ] || fail "open не принимает позиционные аргументы" 1
  if [ -n "${BASE_SHA:-}" ] && [ "${ISOLATE_FLAG:-0}" != "1" ]; then
    fail "--base-sha допустим только вместе с --isolate" 1
  fi
  _safe_session_token "$AGENT" || fail "open: небезопасный --agent '$AGENT'" 1
  if [ -n "$SESSION_ID_ARG" ]; then
    _safe_session_token "$SESSION_ID_ARG" || fail "open: небезопасный --session-id '$SESSION_ID_ARG'" 1
  fi
  if [ -n "$OWNER_PID" ]; then
    [[ "$OWNER_PID" =~ ^[1-9][0-9]*$ ]] || fail "open: --owner-pid должен быть положительным PID" 1
    kill -0 "$OWNER_PID" 2>/dev/null || fail "open: --owner-pid $OWNER_PID не существует" 1
  fi
  # WP-510 Patch 4: personality — a routing label "which AI personality led the
  # session", not a memory access permit (PIPE-14 decides the transfer separately). An empty flag =
  # unassigned — the same outcome as an explicit `--personality unassigned`; the
  # explicit/default difference is not stored (consensus 2026-08-04-11-codex-wp510-patch4-proposed).
  PERSONALITY="${PERSONALITY:-unassigned}"
  if [ "$PERSONALITY" != "unassigned" ] && ! [[ "$PERSONALITY" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]; then
    fail "--personality: ожидается 'unassigned' либо UUID вида 8-4-4-4-12 (получено: '$PERSONALITY')" 1
  fi

  if [ -n "$HOUSEKEEPING" ]; then
    # Housekeeping session: no ORZ, no WP, one semaphore per (agent, reason).
    _safe_session_token "$HOUSEKEEPING" || fail "open --housekeeping: причина должна быть безопасным slug" 1
    HK_FILE="$SESSION_DIR/${AGENT}-housekeeping-${HOUSEKEEPING}.open"
    HK_SESSION_ID="housekeeping-${HOUSEKEEPING}"
    _safe_session_token "$HK_SESSION_ID" || fail "open --housekeeping: идентификатор слишком длинный" 1
    if [ "${ISOLATE_FLAG:-0}" = "1" ] && ! printf '%s' "$HOUSEKEEPING" | grep -qE "$ISOLATABLE_HOUSEKEEPING_REASONS"; then
      fail "open --housekeeping ${HOUSEKEEPING} --isolate: отдельная копия без РП есть только у сессии стратегирования (strategy-session); остальным служебным сессиям она не нужна" 1
    fi
    _ensure_session_transition_lock "$HK_FILE" "$HK_SESSION_ID"
    _consume_kimi_call
    if [ -n "$KIMI_GUARD_SESSION_ID" ] && [ -e "$HK_FILE" ]; then
      fail "отметка Кими уже открыта; возраст не подтверждает право снять её. Если другого разговора Кими с этим протоколом сейчас нет, человек снимает её в терминале: bash \"${SESSION_GUARD_SELF}\" close --housekeeping ${HOUSEKEEPING} --agent kimi" 3
    fi
    HK_MAX_AGE=1800  # 30 minutes default TTL for housekeeping semaphores
    NOW_EPOCH=$(date +%s)
    # issue #1659: a housekeeping session with an isolated copy may hold unpublished
    # commits, so it is never renamed to .stale by age. The same conversation re-enters
    # its copy; any other open is refused until `close` publishes the copy.
    HK_EXISTING_WT=""
    [ -f "$HK_FILE" ] && HK_EXISTING_WT=$(grep "^isolated_worktree: " "$HK_FILE" | head -1 | cut -d' ' -f2- || true)
    if [ -n "$HK_EXISTING_WT" ] && [ -d "$HK_EXISTING_WT" ]; then
      if [ "${ISOLATE_FLAG:-0}" = "1" ] && _caller_owns_record "$HK_FILE" "$AGENT"; then
        HK_EXISTING_BRANCH=$(grep "^isolated_branch: " "$HK_FILE" | head -1 | cut -d' ' -f2- || true)
        echo "Housekeeping OPEN (re-entry): $HK_FILE (reason: $HOUSEKEEPING)"
        printf '{"worktree_path": "%s", "branch": "%s", "session_id": "%s"}\n' \
          "$HK_EXISTING_WT" "$HK_EXISTING_BRANCH" "$HK_SESSION_ID"
        exit 0
      fi
      fail "open --housekeeping: сессия '${HOUSEKEEPING}' уже открыта с отдельной копией $HK_EXISTING_WT (другой беседой или без --isolate). Закрой её — close --housekeeping ${HOUSEKEEPING} --agent $AGENT опубликует копию — и открой заново" 1
    fi
    if [ -f "$HK_FILE" ]; then
      HK_CREATED=$(grep "^created_at: " "$HK_FILE" | cut -d' ' -f2- || echo "")
      if [ -n "$HK_CREATED" ]; then
        HK_CREATED_EPOCH=$(date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "$HK_CREATED" +%s 2>/dev/null || date -d "$HK_CREATED" +%s 2>/dev/null || echo "")
        if [ -n "$HK_CREATED_EPOCH" ]; then
          HK_AGE=$(( NOW_EPOCH - HK_CREATED_EPOCH ))
          if [ "$HK_AGE" -gt "$HK_MAX_AGE" ]; then
            _archive_previous_terminal "${HK_FILE}.stale" "$HK_FILE" \
              || fail "open --housekeeping: прошлый .stale не удалось перенести в архив; существующий open сохранён" 1
            _terminal_move_no_clobber "$HK_FILE" "${HK_FILE}.stale" \
              || fail "open --housekeeping: .stale destination collision; существующий open сохранён" 1
            rm -f "${HK_FILE}.lease"
            echo "WARNING: housekeeping semaphore '${HOUSEKEEPING}' stale (${HK_AGE}s), renamed to .stale" >&2
          else
            fail "open --housekeeping: уже есть активная housekeeping-сессия '${HOUSEKEEPING}' (возраст ${HK_AGE}s). Закрой её или дождись TTL ${HK_MAX_AGE}s" 1
          fi
        fi
      fi
    fi
    _archive_previous_terminal "${HK_FILE}.closed" "$HK_FILE" \
      || fail "open --housekeeping: прошлый .closed не удалось перенести в архив" 1
    if [ "${ISOLATE_FLAG:-0}" = "1" ]; then
      _open_housekeeping_isolate
    fi
    HK_TMP=$(mktemp "$SESSION_DIR/.session-open.XXXXXX")
    chmod 600 "$HK_TMP"
    {
      echo "---"
      echo "agent: $AGENT"
      echo "personality: $PERSONALITY"
      # NOT run through yaml_task_line, unlike `task:` in the main open path
      # below: $HOUSEKEEPING is also interpolated straight into a filename
      # (HK_FILE, above) and matched elsewhere by exact raw-string equality
      # (select_semaphore, close, note-file, orphan audit all grep
      # '^slug: ' | cut and compare to the CLI argument verbatim) -- it is a
      # path-safe slug token by convention, not free-form prose like `task`.
      # Quoting only this line would not even close the YAML-parseability
      # gap it shares with `slug:` below (same raw value, same document)
      # without also quoting `slug:` -- and quoting `slug:` breaks every
      # exact-match consumer. A colon here already produces an unparseable
      # document for a strict reader regardless; the real fix is
      # validating/restricting `--housekeeping` to a path-safe token, a
      # separate, larger decision than this bug's scope (bug-2026-09-09-
      # git-wrapper-blocked-by-corrupt-semaphore.md, "Resolution", 2026-09-10).
      echo "housekeeping: $HOUSEKEEPING"
      # bug-2026-07-10 (Day Close): select_semaphore() only matches on `wp:`/`slug:`
      # lines. Without this, 2+ open housekeeping semaphores are permanently
      # ambiguous for note-file/close — --slug has nothing to match against.
      echo "slug: $HOUSEKEEPING"
      echo "session_id: $HK_SESSION_ID"
      echo "created_at: $(now_iso)"
      # WP-561, cold-review (peer-session 2026-10-22-17): session-open-gate.sh
      # only ever selects semaphores carrying a literal `harness_session_id:
      # $SESSION_ID` line -- without it ALL housekeeping reasons (day-open,
      # day-close, week-close, month-close, update-delivery) are invisible to
      # that gate's whitelist check, same gap as the plain open path already
      # closes below (this fix mirrors that, scoped to housekeeping).
      _print_harness_line "$AGENT"
      # $$ here is session-guard.sh's own transient process — already dead by
      # the time anyone checks it (verified live 08.08: recorded pid was dead
      # within the same second). $CLAUDE_PID is the actual long-lived Claude
      # Code process that stays alive for the whole session; other agents keep
      # today's behavior (transient $$, harmless — dead-pid check just never
      # fires for them, same as before this fix).
      _hk2_open_pid="${OWNER_PID:-${CLAUDE_PID:-$$}}"
      echo "pid: $_hk2_open_pid"
      _hk2_open_pid_start_id=$(_owner_pid_start_id "$_hk2_open_pid")
      [ -n "$_hk2_open_pid_start_id" ] && echo "pid_start_id: $_hk2_open_pid_start_id"
      if [ -n "${ISOLATED_WORKTREE_PATH:-}" ]; then
        echo "governance_worktree: $ISOLATED_WORKTREE_PATH"
        echo "isolated_worktree: $ISOLATED_WORKTREE_PATH"
        echo "isolated_branch: $ISOLATED_WORKTREE_BRANCH"
      fi
      echo "---"
    } > "$HK_TMP"
    _publish_open_no_clobber "$HK_TMP" "$HK_FILE" \
      || { rm -f "$HK_TMP"; fail "open --housekeeping: семафор появился параллельно; существующий файл не изменён" 1; }
    echo "Housekeeping OPEN: $HK_FILE (reason: $HOUSEKEEPING)"
    _warn_outdated_kimi_connection
    if [ -n "${ISOLATED_WORKTREE_PATH:-}" ]; then
      printf '{"worktree_path": "%s", "branch": "%s", "session_id": "%s"}\n' \
        "$ISOLATED_WORKTREE_PATH" "$ISOLATED_WORKTREE_BRANCH" "$HK_SESSION_ID"
      echo "⚠️  cd \"$ISOLATED_WORKTREE_PATH\" перед следующим действием -- рабочий каталог не переключается автоматически." >&2
    fi
    exit 0
  fi

  [ -z "$WP" ] && fail "--wp обязателен для open" 2

  # issue #1896: with the default freeze (the governance repo and the workspace root) a
  # session opened from the workspace root had no way to commit to the governance repo:
  # plain open was refused, and --isolate isolated the root, whose checkout does not
  # contain the separate governance repository. A WP session writes its card into the
  # governance repo, so open goes there and isolates it itself, the way the author's guard
  # does since WP-561 F103. Only for a WP open without --isolate / --canonical-owner / --force, only
  # from the workspace root or the frozen canonical governance checkout (real paths); any other
  # repository keeps the old behaviour. Runs before SESSION_ID, the freeze gate and the
  # isolate block; an unreachable origin is refused there with an offline hint.
  # --force keeps the plain freeze behaviour (the caller isolates the current repository
  # on purpose with --isolate). Re-entry: this conversation's own live session with the same
  # WP and slug that already has an isolated copy reuses its session id, so the isolate
  # block's re-entry path returns that copy. A semaphore without an isolated copy, or one
  # opened by another conversation, is not re-entry: a fresh copy is opened, never a
  # direct session on the frozen canonical checkout.
  if [ "${ISOLATE_FLAG:-0}" != "1" ] && [ -z "${CANONICAL_OWNER:-}" ] && [ "${FORCE_FLAG:-0}" != "1" ]; then
    _ai_target=$(auto_isolate_governance_target)
    if [ -n "$_ai_target" ]; then
      cd "$_ai_target" || fail "open: не удалось перейти в хранилище стратегии $_ai_target" 1
      _ai_reuse=""
      if [ -n "${SLUG:-}" ] && [ -z "$SESSION_ID_ARG" ]; then
        while IFS= read -r _ai_sem; do
          [ -f "$_ai_sem" ] || continue
          [ "$(grep "^wp: " "$_ai_sem" | cut -d' ' -f2-)" = "$WP" ] || continue
          [ "$(grep "^slug: " "$_ai_sem" | cut -d' ' -f2-)" = "$SLUG" ] || continue
          grep -q '^isolated_worktree: ' "$_ai_sem" || continue
          lease_valid "$_ai_sem" || continue
          _caller_owns_record "$_ai_sem" "$AGENT" || continue
          _ai_reuse=$(sed -n 's/^session_id: //p' "$_ai_sem" | head -1)
          [ -n "$_ai_reuse" ] && break
        done < <(find "$SESSION_DIR" -name "${AGENT}-*.open" -type f 2>/dev/null)
      fi
      ISOLATE_FLAG=1
      if [ -n "$_ai_reuse" ]; then
        SESSION_ID_ARG="$_ai_reuse"
      elif [ -z "${IWE_SESSION_TRANSITION_FD:-}" ] && [ -z "${IWE_SESSION_TRANSITION_TARGET:-}" ]; then
        printf 'session-guard: хранилище стратегии под заморозкой — открываю для него отдельную копию сам (как --isolate): %s\n' "$_ai_target" >&2
      fi
    fi
  fi

  # WP-518: creating a WP and starting work are different decisions. The new card
  # creator writes `hypothesis_relation: unclassified` until the pilot has chosen the
  # meaning of the work within the bets loop. Such a WP can be registered and
  # discussed, but cannot be opened for file changes: otherwise the value of the
  # required field turns into an optional note.
  #
  # A missing field is intentionally not blocked: this is a card created before the
  # contract was introduced, and mass back-filling of historical WPs is not a
  # safe side effect of opening a single session.
  # issue #954: --wp 44, 044, WP-44 and WP-044 name one card (folder WP-044/), so every
  # place the card can be written is checked and ANY of them still marked unclassified
  # blocks the open (see wp_card_candidates). A note that merely carries `wp: N` is not a card.
  # The field is read by card_is_unclassified (where it is looked for -- the frontmatter, or
  # the initial block of metadata of a card without one -- and which values it understands
  # are described there), not grepped from the whole file: a trailing `# comment` does not
  # hide it and an example in the body does not fake it. A session is never refused for the
  # lack of the shared reader (the gate degrades instead), but checking less than it promises
  # must not be silent: one warning, and the exact card names are still checked. `open`
  # re-executes itself under the transition lock (_ensure_session_transition_lock), which runs
  # this gate a second time: warn on the first pass only.
  if ! type wp_num_normalize >/dev/null 2>&1 \
     && [ -z "${IWE_SESSION_TRANSITION_FD:-}" ] && [ -z "${IWE_SESSION_TRANSITION_TARGET:-}" ]; then
    echo "session-guard: wp-num.sh не найдена: гейт гипотезы проверяет только точные имена карточек" >&2
  fi
  WP_CARD=""
  while IFS= read -r _sg_card; do
    if [ -f "$_sg_card" ] && card_is_unclassified "$_sg_card"; then
      WP_CARD="$_sg_card"
      break
    fi
  done < <(wp_card_candidates "$IWE_ROOT/$GOV_REPO/inbox" "$WP")
  if [ -n "$WP_CARD" ]; then
    fail "РП $WP не классифицирована по гипотезе. До открытия выберите tests, enables, responds, researches или operational в $WP_CARD" 1
  fi

  # Report stale semaphores of the same agent — WITHOUT quarantining them.
  #
  # WP-484 Phase 49 (04.08): this loop used to `mv` every semaphore older than the
  # TTL into `.orphaned-*`. Age alone proves nothing about liveness, so it kept
  # killing sessions that were actively working — live case that triggered the
  # fix: a WP-7 session whose semaphore had been written to one minute earlier
  # was quarantined because `opened_at` was 43 minutes old. Once renamed, the
  # session can no longer close (`close` only selects `*.open`) — that is the
  # mechanism behind Phase 49's "delivered work, no formal Quick Close".
  # Liveness is now decided where it matters (scope gate, via `lease_valid`),
  # and quarantine stays only where a real death signal exists: a dead pid in
  # `sweep_orphaned_semaphores` above.
  # WP-464: check EVERY open semaphore of this agent, not only the newest —
  # `head -1` used to leave older-but-still-stale siblings undetected whenever
  # a younger one existed for the same agent_id.
  while IFS= read -r STALE; do
    [ -z "$STALE" ] && continue
    [ -f "$STALE" ] || continue
    # Age by `opened_at:` (when the session actually started), not mtime —
    # WP-484 Thread 1 (peer-session 2026-07-31-14-wp484-session-close-discipline):
    # any unrelated append (note-file, a stray write into the wrong semaphore)
    # bumps mtime and resets the TTL clock, which is exactly how a truly
    # abandoned semaphore (WP-507, 30.07) survived auto-orphan for 4.5h while
    # collecting other sessions' files. Falls back to created_at, then to a
    # loud WARN (no more silent mtime fallback — see WP-484 Phase 31 below).
    STALE_OPENED_AT=$(grep "^opened_at: " "$STALE" | cut -d' ' -f2- || true)
    STALE_EPOCH=""
    if [ -n "$STALE_OPENED_AT" ]; then
      STALE_EPOCH=$(date -u -j -f "%Y-%m-%dT%H:%M:%SZ" "$STALE_OPENED_AT" +%s 2>/dev/null \
        || date -u -d "$STALE_OPENED_AT" +%s 2>/dev/null || echo "")
    fi
    # Fallback to mtime is REMOVED to prevent WP-507-style orphan resurrection
    # (append-operations updating mtime restart the TTL clock).
    # If opened_at failed, try created_at (immutable backup added in WP-484 Phase 31).
    if [ -z "$STALE_EPOCH" ]; then
      STALE_CREATED_AT=$(grep "^created_at: " "$STALE" | cut -d' ' -f2- || true)
      if [ -n "$STALE_CREATED_AT" ]; then
        STALE_EPOCH=$(date -u -j -f "%Y-%m-%dT%H:%M:%SZ" "$STALE_CREATED_AT" +%s 2>/dev/null \
          || date -u -d "$STALE_CREATED_AT" +%s 2>/dev/null || echo "")
      fi
    fi
    # Neither timestamp present/parseable (pre-WP-484 semaphore, or corrupt
    # file): this semaphore can NEVER be auto-orphaned now that mtime fallback
    # is gone. Independent code review (01.08) flagged the silent version of
    # this as a scope-gate weakening risk — loud WARN so it surfaces in `audit`
    # and in whatever log captures open's stderr, instead of vanishing.
    if [ -z "$STALE_EPOCH" ]; then
      echo "WARNING: semaphore ($(basename "$STALE")) has no opened_at/created_at — cannot auto-orphan, needs manual cleanup or 'audit' review" >&2
      continue
    fi
    STALE_AGE=$(( $(date +%s) - STALE_EPOCH ))
    if [ "$STALE_AGE" -gt 1800 ]; then
      STALE_WP=$(grep "^wp: " "$STALE" | cut -d' ' -f2- || echo "unknown")
      if lease_valid "$STALE"; then
        echo "NOTE: у агента открыта долгая сессия $(basename "$STALE") (WP: $STALE_WP, возраст ${STALE_AGE}s) — права на коммит действуют, не трогаю" >&2
      else
        STALE_HK=$(grep "^housekeeping: " "$STALE" | cut -d' ' -f2- || true)
        echo "WARNING: сессия $(basename "$STALE") (WP: $STALE_WP, возраст ${STALE_AGE}s) потеряла права на коммит." >&2
        if [ -n "$STALE_HK" ]; then
          # issue #1506: a housekeeping semaphore has no wp, so "close --wp unknown"
          # cannot close it; point at the command that does.
          echo "         Закрой её: close --housekeeping $STALE_HK --agent $AGENT" >&2
        else
          echo "         Закрой её (close --wp $STALE_WP) или продли: renew --wp $STALE_WP" >&2
        fi
      fi
    fi
  done < <(ls -t "$SESSION_DIR/${AGENT}"-*.open 2>/dev/null || true)

  if [ "${ISOLATE_FLAG:-0}" = "1" ] && type isolate_entropy_suffix >/dev/null 2>&1; then
    SESSION_ID="${SESSION_ID_ARG:-${IWE_SESSION_LOCKED_SESSION_ID:-${IWE_SESSION_ID:-$(date +%s)-$(isolate_entropy_suffix)}}}"
  else
    SESSION_ID="${SESSION_ID_ARG:-${IWE_SESSION_LOCKED_SESSION_ID:-${IWE_SESSION_ID:-$(date +%s)-$$-$RANDOM}}}"
  fi
  _safe_session_token "$SESSION_ID" || fail "open: небезопасный session_id '$SESSION_ID'" 1
  SEM_FILE="$SESSION_DIR/${AGENT}-${SESSION_ID}.open"
  _ensure_session_transition_lock "$SEM_FILE" "$SESSION_ID"
  if [ -e "$SEM_FILE" ] || [ -L "$SEM_FILE" ]; then
    if [ "${ISOLATE_FLAG:-0}" = "1" ]; then
      # re-entry: isolate block verifies worktree identity and allowlist. A stable session
      # id must not turn an open for another WP or slug into "re-entry" (issue #1896 review).
      [ "$(grep "^wp: " "$SEM_FILE" | cut -d' ' -f2-)" = "$WP" ] \
        && [ "$(grep "^slug: " "$SEM_FILE" | cut -d' ' -f2-)" = "${SLUG:-$WP}" ] \
        || fail "open: session_id '$SESSION_ID' уже открыт для другого РП или slug; повтори с тем же --wp и --slug или с новым идентификатором" 1
    else
      fail "open: exact session_id '$SESSION_ID' уже открыт; существующий семафор не изменён" 1
    fi
  fi
  if find "$SESSION_DIR" -maxdepth 1 \( -type f -o -type l \) \
      -name "$(basename "$SEM_FILE").*" -print -quit 2>/dev/null | grep -q .; then
    fail "open: для exact session_id '$SESSION_ID' уже есть terminal/lease state; выбери новый идентификатор" 1
  fi
  warn_sibling_semaphores "$AGENT" "$WP" "${SLUG:-$WP}" "$SEM_FILE"
  # WP-484 (31.07, data-pipeline-audit-2026-07-30.md §3.3): a caller-supplied slug
  # sometimes already carries today's date (Kimi free-text `--slug`, human habit) —
  # confirmed live on real files, e.g. sessions/2026-07/2026-07-31-2026-07-31-wp510-*.md.
  # This is the ONE place that assembles the path, so it's the one place that can
  # enforce "date appears exactly once" regardless of what any caller passes.
  CLEAN_SLUG="${SLUG:-$WP}"
  CLEAN_SLUG="${CLEAN_SLUG#"$(now_date)"-}"
  ORZ_BASENAME="$(now_month)/$(now_date)-${CLEAN_SLUG}.md"
  # WP-526 Phase 2 (29.08): `open` is the only writer, so it's the only place that
  # needs the strict (fail-closed-if-broken) resolution -- overrides the
  # passive default set at the top of the script for read-only commands.
  ORZ_DIR="$(resolve_orz_sessions_dir --no-create)"
  ORZ_FILE="$ORZ_DIR/$ORZ_BASENAME"
  # --- WP-485 Phase 14: logical freeze on open (carve-outs: --isolate, --canonical-owner, exact-slug re-entry) ---
  if [ "${#FROZEN_CANONICAL_PATHS[@]}" -gt 0 ] && [ -z "${CANONICAL_OWNER:-}" ] && [ "${ISOLATE_FLAG:-0}" != "1" ]; then
    ACTUAL_CWD_TOPLEVEL=$(frozen_checkout_match)
    if [ -n "$ACTUAL_CWD_TOPLEVEL" ]; then
      REENTRY_OK=false
      if [ -n "${SLUG:-}" ]; then
        while IFS= read -r EXISTING_SEM; do
          [ -z "$EXISTING_SEM" ] && continue
          [ -f "$EXISTING_SEM" ] || continue
          [ "$(grep "^wp: " "$EXISTING_SEM" | cut -d' ' -f2-)" = "$WP" ] || continue
          [ "$(grep "^slug: " "$EXISTING_SEM" | cut -d' ' -f2-)" = "$SLUG" ] || continue
          # A session that works in an isolated copy is not a licence to write into the
          # frozen canon (issue #1896 review: --force from another conversation).
          grep -q '^isolated_worktree: ' "$EXISTING_SEM" && continue
          lease_valid "$EXISTING_SEM" || continue
          REENTRY_OK=true
          break
        done < <(find "$SESSION_DIR" -name "${AGENT}-*.open" -type f 2>/dev/null)
      fi
      if ! $REENTRY_OK; then
        fail "этот checkout ($ACTUAL_CWD_TOPLEVEL) под freeze — прямая запись не разрешена. Используй --isolate (для отдельной копии хранилища стратегии запускай из $IWE_ROOT/$GOV_REPO) или --canonical-owner <reason>." 1
      fi
    fi
  fi

  # --- WP-485 Phase 14: open --isolate (happy-path + re-entry) ---
  if [ "${ISOLATE_FLAG:-0}" = "1" ]; then
    type with_isolate_lock >/dev/null 2>&1 || fail "--isolate: session-guard-isolate-lib.sh не подключён" 1
    [ -z "${CANONICAL_OWNER:-}" ] || fail "--isolate и --canonical-owner взаимоисключающи" 1
    [ -n "$SLUG" ] && validate_isolate_slug "$SLUG"
    ISOLATE_BASE_DIR="$(git rev-parse --show-toplevel 2>/dev/null || true)"
    [ -n "$ISOLATE_BASE_DIR" ] || fail "--isolate: текущий каталог не git-репозиторий" 1
    # issue #1209: fetch/worktree add below used to target the literal "origin/main",
    # so an install whose governance repo defaults to e.g. "master" could never open
    # an isolated worktree. Same resolution as strategist.sh resolve_default_branch()
    # (issue #1097/#1195): read the already-cloned repo's remote HEAD symref, no
    # network call; "main" only as fallback when that symref is missing.
    ISOLATE_DEFAULT_BRANCH="$(git -C "$ISOLATE_BASE_DIR" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's#^refs/remotes/origin/##' || true)"
    ISOLATE_DEFAULT_BRANCH="${ISOLATE_DEFAULT_BRANCH:-main}"
    if [ -n "${BASE_SHA:-}" ]; then
      GIT_NO_LAZY_FETCH=1 git -C "$ISOLATE_BASE_DIR" cat-file -e "${BASE_SHA}^{commit}" 2>/dev/null \
        || fail "--isolate: --base-sha '$BASE_SHA' не является коммитом в ($ISOLATE_BASE_DIR)" 1
      # A partial clone can have the commit but not its blobs. worktree add
      # otherwise fetches them implicitly from the promisor remote. Probe all
      # reachable objects without lazy fetch before creating a branch.
      if ! ISOLATE_LOCAL_OBJECTS=$(GIT_NO_LAZY_FETCH=1 git -C "$ISOLATE_BASE_DIR" rev-list --objects --missing=print "$BASE_SHA" 2>/dev/null); then
        fail "--isolate: не удалось проверить локальные объекты --base-sha '$BASE_SHA'; канон не изменён" 1
      fi
      if printf '%s\n' "$ISOLATE_LOCAL_OBJECTS" | grep -q '^?'; then
        fail "--isolate: --base-sha '$BASE_SHA' неполон локально (отсутствуют объекты partial clone); подключись к origin и догрузи объекты либо выбери полный локальный коммит. Канон не изменён" 1
      fi
    fi
    # A remote URL can carry credentials in userinfo, path, query or fragment.
    printf 'session-guard: --isolate: изолирую %q (remote: origin)\n' "$ISOLATE_BASE_DIR" >&2
    ISOLATE_STORE_DIR="$IWE_ROOT/.iwe-runtime/isolated-worktrees"
    mkdir -p "$ISOLATE_STORE_DIR"
    ISOLATE_STORE_DIR_REAL="$(realpath "$ISOLATE_STORE_DIR")"
    ISOLATED_WORKTREE_PATH="$ISOLATE_STORE_DIR/${AGENT}-${SESSION_ID}"
    ISOLATED_WORKTREE_BRANCH="session-isolate/${AGENT}-${SESSION_ID}"
    ISOLATE_EXISTING_SEM="$SEM_FILE"
    [ -f "$ISOLATE_EXISTING_SEM" ] && ISOLATE_SEM_EXISTS=1 || ISOLATE_SEM_EXISTS=0

    # Dirty policy: first open on frozen path = advisory; re-entry = allowlist only
    # issue #1572: update.sh/setup.sh keep their own records in the workspace root
    # (.claude.md.base, .claude.md.delivered, .memory-deployed.tsv). They must stay
    # there (the next update reads them) and the platform does not own the root's
    # .gitignore, so an untracked copy of exactly these files in the workspace root
    # is not "uncommitted work" and must not block --isolate.
    ISOLATE_ON_WORKSPACE_ROOT=0
    if [ "$(realpath "$ISOLATE_BASE_DIR" 2>/dev/null || echo "$ISOLATE_BASE_DIR")" = "$(realpath "$IWE_ROOT" 2>/dev/null || echo "$IWE_ROOT")" ]; then
      ISOLATE_ON_WORKSPACE_ROOT=1
    fi
    ISOLATE_DIRTY_ENTRIES=()
    while IFS= read -r -d '' isolate_status_entry; do
      [ -n "$isolate_status_entry" ] || continue
      if [ "$ISOLATE_ON_WORKSPACE_ROOT" = "1" ]; then
        case "$isolate_status_entry" in
          '?? .claude.md.base'|'?? .claude.md.delivered'|'?? .memory-deployed.tsv') continue ;;
        esac
      fi
      ISOLATE_DIRTY_ENTRIES+=("$isolate_status_entry")
    done < <(git -C "$ISOLATE_BASE_DIR" status --porcelain -z --untracked-files=all 2>/dev/null)
    if [ "${#ISOLATE_DIRTY_ENTRIES[@]}" -gt 0 ]; then
      ISOLATE_BASE_REAL="$(realpath "$ISOLATE_BASE_DIR" 2>/dev/null || echo "$ISOLATE_BASE_DIR")"
      ISOLATE_ON_FROZEN_PATH=0
      for isolate_frozen_path in "${FROZEN_CANONICAL_PATHS[@]+"${FROZEN_CANONICAL_PATHS[@]}"}"; do
        if [ "$ISOLATE_BASE_REAL" = "$(realpath "$isolate_frozen_path" 2>/dev/null || echo "$isolate_frozen_path")" ]; then
          ISOLATE_ON_FROZEN_PATH=1
          break
        fi
      done
      if [ "$ISOLATE_ON_FROZEN_PATH" -eq 1 ]; then
        # A frozen canonical checkout is never this session's workspace: its uncommitted
        # changes belong to nobody in this session and do not flow into the copy, on the
        # first open and on re-entry alike (issue #1896 review: re-entry from a dirty canon).
        echo "⚠️  --isolate: канонический чекаут грязный (${#ISOLATE_DIRTY_ENTRIES[@]} путей) — отдельная копия их не наследует (ожидаемо)." >&2
      elif [ "$ISOLATE_SEM_EXISTS" = "1" ]; then
        ISOLATE_ALLOWLIST=$(grep '^file: ' "$ISOLATE_EXISTING_SEM" | sed 's/^file: //' | sort -u)
        ISOLATE_UNEXPECTED_DIRTY=""
        for isolate_status_entry in "${ISOLATE_DIRTY_ENTRIES[@]}"; do
          isolate_path="${isolate_status_entry:3}"
          isolate_path="${isolate_path# }"
          if ! printf '%s\n' "$ISOLATE_ALLOWLIST" | grep -Fxq -- "$isolate_path"; then
            ISOLATE_UNEXPECTED_DIRTY="$ISOLATE_UNEXPECTED_DIRTY"$'\n'"  $isolate_status_entry"
          fi
        done
        if [ -n "$ISOLATE_UNEXPECTED_DIRTY" ]; then
          fail "--isolate: re-entry сессии $SESSION_ID — грязные пути вне allowlist этой сессии:$ISOLATE_UNEXPECTED_DIRTY" 1
        fi
      else
        fail "--isolate: в ($ISOLATE_BASE_DIR) есть незакоммиченные изменения — это уже не канон под freeze; закоммить/застэшь до вложенного isolate" 1
      fi
    fi

    _fmt_isolate_create() {
      if [ -d "$ISOLATED_WORKTREE_PATH" ]; then
        if [ "$ISOLATE_SEM_EXISTS" != "1" ]; then
          fail "COLLISION_RETRY: --isolate: worktree $ISOLATED_WORKTREE_PATH есть, семафора нет — fail closed" 1
        fi
        wt_path_real=$(realpath "$ISOLATED_WORKTREE_PATH" 2>/dev/null || echo "$ISOLATED_WORKTREE_PATH")
        registered_branch=$(git -C "$ISOLATE_BASE_DIR" worktree list --porcelain \
          | awk -v p="$wt_path_real" '$1=="worktree" && $2==p {found=1} found && /^branch / {print $2; exit}')
        registered_branch="${registered_branch#refs/heads/}"
        if [ "$registered_branch" != "$ISOLATED_WORKTREE_BRANCH" ]; then
          fail "--isolate: путь $ISOLATED_WORKTREE_PATH привязан к '$registered_branch', ожидалась '$ISOLATED_WORKTREE_BRANCH'" 1
        fi
        return 0
      fi
      if [ -z "${BASE_SHA:-}" ]; then
        local fetch_error fetch_reason fetch_rc local_sha offline_command
        local offline_args
        if fetch_error=$(LC_ALL=C GIT_TERMINAL_PROMPT=0 git -C "$ISOLATE_BASE_DIR" fetch origin "$ISOLATE_DEFAULT_BRANCH" 2>&1); then
          :
        else
          fetch_rc=$?
          fetch_reason=$(_isolate_fetch_reason "$fetch_error" "$ISOLATE_DEFAULT_BRANCH")
          echo "session-guard: --isolate: origin/$ISOLATE_DEFAULT_BRANCH недоступен: $fetch_reason (git fetch, код $fetch_rc)." >&2
          local_sha=$(git -C "$ISOLATE_BASE_DIR" rev-parse --verify 'HEAD^{commit}' 2>/dev/null || true)
          if [ -n "$local_sha" ]; then
            printf 'session-guard: Проверь локальную ревизию: git -C %q show -s --format=%%H\\ %%s %q\n' "$ISOLATE_BASE_DIR" "$local_sha" >&2
            offline_args=(bash "$SESSION_GUARD_SELF" open --isolate --wp "$WP" --task "$TASK" --slug "$SLUG" --agent "$AGENT" --base-sha "$local_sha")
            [ -n "$SESSION_ID_ARG" ] && offline_args+=(--session-id "$SESSION_ID_ARG")
            printf -v offline_command '%q ' "${offline_args[@]}"
            printf 'session-guard: Офлайн после проверки ревизии: (cd -- %q && %s)\n' "$ISOLATE_BASE_DIR" "$offline_command" >&2
          fi
          return 1
        fi
        _isolate_add_worktree "$ISOLATE_BASE_DIR" "$ISOLATED_WORKTREE_PATH" "$ISOLATED_WORKTREE_BRANCH" \
          "origin/$ISOLATE_DEFAULT_BRANCH" "$ISOLATE_STORE_DIR_REAL"
      else
        _isolate_add_worktree "$ISOLATE_BASE_DIR" "$ISOLATED_WORKTREE_PATH" "$ISOLATED_WORKTREE_BRANCH" \
          "$BASE_SHA" "$ISOLATE_STORE_DIR_REAL" offline
      fi
    }
    with_isolate_lock "$SESSION_ID" _fmt_isolate_create
    ISOLATED_WORKTREE_PATH=$(realpath "$ISOLATED_WORKTREE_PATH" 2>/dev/null) \
      || fail "--isolate: не удалось канонизировать путь worktree" 1
  fi

  # issue #1279: OPEN_LOG defaulted to the canonical governance repo
  # ($IWE_ROOT/$GOV_REPO) at module scope, before --isolate was even parsed,
  # so `open` under isolate still appended to the frozen canonical checkout —
  # the same drift resolve_orz_sessions_dir() already avoids for the ORZ
  # scaffold. Redirect it into the isolated worktree so the allowlist
  # registration below (which keys off this same variable) and the actual
  # append target agree.
  # issue #1577: only when the isolated worktree IS the governance repo. An
  # isolate of another repo (the IWE root started from ~/IWE) has no inbox/:
  # the line landed in an untracked file of that copy, never reached the
  # governance log, and later blocked `git worktree remove`.
  if [ "${ISOLATE_FLAG:-0}" = "1" ] && [ -n "${ISOLATED_WORKTREE_PATH:-}" ] \
     && same_git_repo "$ISOLATE_BASE_DIR" "$IWE_ROOT/$GOV_REPO"; then
    OPEN_LOG="$ISOLATED_WORKTREE_PATH/inbox/open-sessions.log"
    mkdir -p "$(dirname "$OPEN_LOG")"
  fi
  # issue #1279: without MC-sessions the ORZ scaffold falls back to
  # $GOV_REPO/sessions -- inside the frozen canon. When the isolated worktree
  # is the governance repo itself, put the scaffold there; the semaphore's
  # orz_sessions_dir tells close where to find it.
  if [ "${ISOLATE_FLAG:-0}" = "1" ] && [ -n "${ISOLATED_WORKTREE_PATH:-}" ] \
     && [ "$ORZ_DIR" = "$IWE_ROOT/$GOV_REPO/sessions" ] \
     && same_git_repo "$ISOLATE_BASE_DIR" "$IWE_ROOT/$GOV_REPO"; then
    ORZ_DIR="$ISOLATED_WORKTREE_PATH/sessions"
    ORZ_FILE="$ORZ_DIR/$ORZ_BASENAME"
  fi
  mkdir -p "$(dirname "$ORZ_FILE")"

  if [ "${ISOLATE_FLAG:-0}" = "1" ] && [ -f "$SEM_FILE" ]; then
    echo "Session OPEN (re-entry): $SEM_FILE (WP: $WP, agent: $AGENT, slug: ${SLUG:-$WP})"
    printf '{"worktree_path": "%s", "branch": "%s", "session_id": "%s"}\n' \
      "$ISOLATED_WORKTREE_PATH" "$ISOLATED_WORKTREE_BRANCH" "$SESSION_ID"
    echo "⚠️  cd \"$ISOLATED_WORKTREE_PATH\" перед следующим действием -- рабочий каталог не переключается автоматически." >&2
    exit 0
  fi

  SEM_TMP=$(mktemp "$SESSION_DIR/.session-open.XXXXXX")
  chmod 600 "$SEM_TMP"
  {
    echo "---"
    echo "agent: $AGENT"
    echo "personality: $PERSONALITY"
    echo "wp: $WP"
    echo "$(yaml_task_line "${TASK:-}")"
    echo "slug: ${SLUG:-$WP}"
    echo "opened_at: $(now_iso)"
    echo "created_at: $(now_iso)"
    echo "session_id: $SESSION_ID"
    _print_harness_line "$AGENT"
    echo "close_path: ${CLOSE_PATH:-unknown}"
    # WP-484 point-patch + WP-485 Phase 14: without isolate, governance_worktree is
    # the canonical $IWE_ROOT/$GOV_REPO (helps root readers on close). With
    # --isolate, fields above already point at the isolated worktree.
    if [ "${ISOLATE_FLAG:-0}" = "1" ] && [ -n "${ISOLATED_WORKTREE_PATH:-}" ]; then
      echo "governance_worktree: $ISOLATED_WORKTREE_PATH"
      echo "isolated_worktree: $ISOLATED_WORKTREE_PATH"
      echo "isolated_branch: $ISOLATED_WORKTREE_BRANCH"
    else
      echo "governance_worktree: $(governance_checkout_for_cwd)"
    fi
    echo "orz_sessions_dir: $ORZ_DIR"
    echo "orz_file: $ORZ_BASENAME"
    # WP-484 (08.08, Kimi diagnosis + pilot report): regular sessions never
    # recorded a pid at all, so sweep_orphaned_semaphores()'s dead-pid check —
    # the only auto-detection left since age-based quarantine was retired
    # 04.08 — had nothing to grab onto; abandoned semaphores just hung open
    # forever (48 found live 08.08). $CLAUDE_PID is the long-lived Claude Code
    # process (stable for the whole session, verified live) — NOT $$, which
    # is session-guard.sh's own transient subprocess, already dead the moment
    # this script returns (verified live: recorded pid was dead within the
    # same second). Other agents get no pid line, same as before this fix —
    # strictly not worse, dead-pid check simply still can't fire for them.
    _open_pid=""
    if [ -n "$OWNER_PID" ]; then
      echo "pid: $OWNER_PID"
      _open_pid="$OWNER_PID"
    elif [ -n "${CLAUDE_PID:-}" ]; then
      echo "pid: $CLAUDE_PID"
      _open_pid="$CLAUDE_PID"
    fi
    if [ -n "$_open_pid" ]; then
      _open_pid_start_id=$(_owner_pid_start_id "$_open_pid")
      [ -n "$_open_pid_start_id" ] && echo "pid_start_id: $_open_pid_start_id"
    fi
    echo "---"
    # initial --files CSV → append-log entries (git-root-relative expected from caller)
    if [ -n "${FILES:-}" ]; then
      IFS=',' read -ra INITIAL_FILES <<< "$FILES"
      for init_file in "${INITIAL_FILES[@]}"; do
        init_file="$(echo "$init_file" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
        [ -n "$init_file" ] && echo "file: $init_file"
      done
    fi
    # Phase 32 item 5 (WP-484, 31.07): `open` creates the ORZ scaffold itself below — its
    # first commit is a brand-new git path (status A), which the scope gate never
    # mtime-bypasses. Without this line every session's OWN report needed a
    # separate `note-file` call just to survive the gate it forgot about — live-
    # reproduced (mktemp sandbox: open → edit ORZ → git add → pre-commit-check
    # → BLOCK) and matches orphaned untracked ORZ files found sitting in this
    # session's own `git status` from a prior, unrelated WP. Path is relative to
    # $ORZ_DIR's PARENT (governance-repo root — sessions/<...>), same convention
    # every other `file:` line already uses.
    echo "file: $(basename "$ORZ_DIR")/$ORZ_BASENAME"
    # WP-485 Phase 14: open appends OPEN_LOG under governance inbox — register for re-entry allowlist
    if [ -n "${OPEN_LOG:-}" ]; then
      case "$OPEN_LOG" in
        "$IWE_ROOT/$GOV_REPO"/*)
          echo "file: ${OPEN_LOG#"$IWE_ROOT/$GOV_REPO/"}"
          ;;
      esac
    fi
  } > "$SEM_TMP"
  _publish_open_no_clobber "$SEM_TMP" "$SEM_FILE" \
    || { rm -f "$SEM_TMP"; fail "open: exact session_id '$SESSION_ID' появился параллельно; существующий файл не изменён" 1; }
  # Pointer to active semaphore for PostToolUse hooks
  PTR_FILE="$SESSION_DIR/current-${AGENT}.ptr"
  echo "$SEM_FILE" > "$PTR_FILE"
  # ORZ scaffold (paths already computed above for the semaphore)
  if [ ! -f "$ORZ_FILE" ]; then
    cat > "$ORZ_FILE" <<EOF
---
date: $(now_date)
type: work
wp: ${WP}
duration_h: ~
agent: $(orz_agent_name "$AGENT")
personality: ${PERSONALITY}
artifacts: []
---

# Сессия $(now_date) — ${TASK:-$WP}

## Главный инсайт

## Контекст

## Достигнуто

| Артефакт | Описание |
|----------|----------|

## Ключевые решения

## Следующий шаг

EOF
    echo "ORZ scaffold создан: $ORZ_FILE"
  fi
  # open-sessions.log
  printf "%s | %s | %s | %s\n" "$(date '+%Y-%m-%d %H:%M')" "$WP" "$AGENT" "${TASK:-standalone}" >> "$OPEN_LOG"
  # agent status (fail-safe)
  if [ -x "$AGENT_STATUS_SCRIPT" ]; then
    "$AGENT_STATUS_SCRIPT" --session-id "$SESSION_ID" --personality "$PERSONALITY" \
      "$AGENT" working "${WP}: ${TASK:-standalone}" "${FILES:-}" 2>/dev/null || true
  fi
  echo "Session OPEN: $SEM_FILE (WP: $WP, agent: $AGENT, slug: ${SLUG:-$WP})"
  _warn_outdated_kimi_connection
  if [ "${ISOLATE_FLAG:-0}" = "1" ] && [ -n "${ISOLATED_WORKTREE_PATH:-}" ]; then
    printf '{"worktree_path": "%s", "branch": "%s", "session_id": "%s"}\n' \
      "$ISOLATED_WORKTREE_PATH" "$ISOLATED_WORKTREE_BRANCH" "$SESSION_ID"
    echo "⚠️  cd \"$ISOLATED_WORKTREE_PATH\" перед следующим действием -- рабочий каталог не переключается автоматически." >&2
  fi
  exit 0
fi

# --- HEARTBEAT ---
# Exact-id only and no shell redirection: a delayed heartbeat can neither jump
# to a newer pointer nor recreate `.open` after close.  The caller PID must be
# a live ancestor of this guard process, which catches stale/replayed command
# shapes without pretending that a PID is an authentication credential.
if [ "$CMD" = "heartbeat" ]; then
  [ -n "$AGENT" ] || fail "heartbeat требует --agent" 1
  _safe_session_token "$AGENT" || fail "heartbeat: небезопасный --agent '$AGENT'" 1
  [ -n "$SESSION_ID_ARG" ] || fail "heartbeat требует --session-id" 1
  _safe_session_token "$SESSION_ID_ARG" || fail "heartbeat: небезопасный --session-id '$SESSION_ID_ARG'" 1
  if [ -n "${IWE_SESSION_TRANSITION_FD:-}" ]; then
    [ "${IWE_HEARTBEAT_OWNER_VALIDATED:-}" = "$OWNER_PID" ] \
      || fail "heartbeat: owner proof не пережил lock re-entry" 1
  else
    _owner_pid_is_live_ancestor "$OWNER_PID" \
      || fail "heartbeat: --owner-pid должен быть живым процессом-предком" 1
    # The Python lock wrapper adds one process hop before exec. Preserve the
    # already-checked call shape across that re-entry rather than depending on
    # `ps`, which is unavailable in some sandboxed installations.
    export IWE_HEARTBEAT_OWNER_VALIDATED="$OWNER_PID"
  fi
  [ "${#POSITIONAL[@]}" -eq 0 ] || fail "heartbeat не принимает позиционные аргументы" 1
  [ -z "$WP$TASK$FILES$SLUG$HOUSEKEEPING$PERSONALITY$FORCE_NO_REFLECTION$CLOSE_PATH" ] \
    || fail "heartbeat принимает только --agent/--session-id/--owner-pid" 1

  SEM_FILE="$SESSION_DIR/${AGENT}-${SESSION_ID_ARG}.open"
  [ -f "$SEM_FILE" ] || fail "heartbeat: exact сессия ${AGENT}-${SESSION_ID_ARG} не открыта" 3
  _ensure_session_transition_lock "$SEM_FILE" "$SESSION_ID_ARG"
  _locked_open_identity "$SEM_FILE" "$AGENT" "$SESSION_ID_ARG" 0 \
    || fail "heartbeat: open-семафор не прошёл exact identity/no-terminal проверку" 1
  _atomic_append_open "$SEM_FILE" "$AGENT" "$SESSION_ID_ARG" heartbeat \
    "heartbeat_at: $(now_iso)" "heartbeat_pid: $OWNER_PID" \
    || fail "heartbeat: атомарная запись отклонена; сессия могла начать close" 1
  echo "Heartbeat: ${AGENT}-${SESSION_ID_ARG}"
  exit 0
fi

# --- helpers for ORZ validation ---
# Ported from ~/IWE/scripts/session-guard.sh (root commit 2779845553, WP-484
# line AC, 31.08): batches the git-tracked lookup for `audit` (one
# `git ls-files` instead of one per file) and reads each file once with
# bash builtin pattern matching instead of ~13 grep/sed/head subprocesses.
# Root's function already carried the WP-520 case-8 remote-refs fallback
# below (published-but-unstaged ORZ files) before this batching commit --
# ported together since it is the same function body, not a separate
# addition to this session's scope.
validate_orz() { # <orz-path> <agent> [orz-base-dir, default $ORZ_DIR] [tracked-set-file, optional]
  local orz="$1"
  local agent="$2"
  local orz_base_dir="${3:-$ORZ_DIR}"
  orz_base_dir="${orz_base_dir%/}"
  local tracked_set_file="${4:-}"
  local errors=0

  # 1. file exists
  if [ ! -f "$orz" ]; then
    echo "  ❌ ORZ-файл не найден: $orz" >&2
    return 1
  fi

  # Checks 2-4 read the file once into a bash variable and use builtin
  # pattern matching instead of one grep/sed/head subprocess per check.
  # `$'\n'` is prepended so "key at the very start of the file" and "key
  # after a newline" are the same substring match, matching what the old
  # `grep -qE "^key:"` anchor covered without needing multiline `^`.
  local nl=$'\n'
  local content
  content="$(<"$orz")" 2>/dev/null || content=""
  local content_nl="${nl}${content}"

  # 2. frontmatter keys
  local keys=("date:" "type:" "wp:" "duration_h:" "artifacts:" "agent:")
  for key in "${keys[@]}"; do
    case "$content_nl" in
      *"${nl}${key}"*) : ;;
      *)
        echo "  ❌ в frontmatter отсутствует ключ '$key'" >&2
        errors=$((errors + 1))
        ;;
    esac
  done

  # 3. agent value
  # `[ -n "$agent" ]` guard: a caller that doesn't care about agent identity
  # (the archival `audit` scan) passes "" and skips this comparison outright,
  # instead of re-deriving the file's own value and comparing it to itself
  # (a self-match that could never fail -- the bug this port also fixes).
  local orz_agent="" agent_re="${nl}agent:[[:space:]]*([^${nl}]*)"
  if [[ "$content_nl" =~ $agent_re ]]; then
    orz_agent="${BASH_REMATCH[1]}"
  fi
  if [ -n "$agent" ] && [ -n "$orz_agent" ]; then
    if [ "$orz_agent" != "$agent" ] && \
       ! { [ "$agent" = "kimi" ] && [ "$orz_agent" = "kimi-headless" ]; }; then
      echo "  ❌ agent в ORZ ('$orz_agent') не совпадает с агентом сессии ('$agent')" >&2
      errors=$((errors + 1))
    fi
  fi

  # 4. required sections
  local sections=("## Главный инсайт" "## Контекст" "## Достигнуто" "## Ключевые решения")
  for sec in "${sections[@]}"; do
    case "$content" in
      *"$sec"*) : ;;
      *)
        echo "  ❌ отсутствует секция '$sec'" >&2
        errors=$((errors + 1))
        ;;
    esac
  done

  # 5. git tracked
  local rel
  local is_tracked=1
  if [ -n "$tracked_set_file" ] && [ -s "$tracked_set_file" ]; then
    # Batch path (audit call site): one `git ls-files` snapshot up front
    # instead of one `git ls-files --error-unmatch` + python3 relpath per
    # file. Safe to inline the relpath here because this call site's `orz`
    # always comes from `find "$ORZ_DIR" ...`, so it is always a literal
    # `$orz_base_dir/...` path; the fallback below (other callers) keeps
    # os.path.relpath for the non-prefixed cases it covers.
    rel="${orz#"$orz_base_dir"/}"
    grep -qxF "$rel" "$tracked_set_file" && is_tracked=0
  else
    rel="$(python3 -c "import os,sys; print(os.path.relpath(sys.argv[2], sys.argv[3]))" -- "$orz" "$orz_base_dir")"
    git -C "$orz_base_dir" ls-files --error-unmatch "$rel" >/dev/null 2>&1 && is_tracked=0
  fi
  if [ "$is_tracked" -ne 0 ]; then
    # A file whose commit went to main through an isolated worktree cannot
    # be staged in the live checkout (busy on a foreign branch). A file
    # present in ANY published remote-tracking ref is a strictly stronger
    # proof than a staged-only file: accept it as the index-equivalent.
    local published_ref=""
    local remote_ref
    while IFS= read -r remote_ref; do
      [ -z "$remote_ref" ] && continue
      # Content must match too -- path-only acceptance would let a locally
      # edited copy pass on legacy semaphores with no registered `file:`
      # line for the scope gate's cmp to catch.
      if git -C "$orz_base_dir" cat-file -e "$remote_ref:./$rel" 2>/dev/null &&
         git -C "$orz_base_dir" cat-file blob "$remote_ref:./$rel" 2>/dev/null | cmp -s - "$orz"; then
        published_ref="$remote_ref"
        break
      fi
    done <<< "$(git -C "$orz_base_dir" for-each-ref --format='%(refname)' refs/remotes 2>/dev/null)"
    if [ -n "$published_ref" ]; then
      echo "  ✓ ORZ-файл не в git index, но побайтно совпадает с опубликованным blob в '$published_ref' — принят как эквивалент" >&2
    else
      echo "  ❌ ORZ-файл не добавлен в git index (git add $rel) и не совпадает ни с одним blob в refs/remotes/*" >&2
      errors=$((errors + 1))
    fi
  fi

  return $errors
}

_append_direct_close_ledger() { # <validated terminal receipt>
  local receipt="$1" writer="$IWE_ROOT/$GOV_REPO/scripts/ledger-append.sh"
  local metadata period payload
  if [ ! -f "$writer" ]; then
    echo "  ⚠️  ledger session_closed_direct не записан: ledger-append.sh отсутствует" >&2
    return 0
  fi
  # Only receipt fields are projected: a retry has no live close variables,
  # and its date must stay in the original close's ledger partition.
  if ! metadata=$(python3 - "$receipt" <<'PY'
from datetime import datetime
import json
from pathlib import Path
import sys

keys = {"wp", "slug", "agent", "close_path", "session_id", "close_attempt_id", "closed_at"}
fields = {}
for line in Path(sys.argv[1]).read_text(encoding="utf-8").splitlines():
    key, separator, value = line.partition(": ")
    if separator and key in keys:
        if key in fields:
            raise ValueError(f"duplicate receipt field: {key}")
        fields[key] = value
closed_at = datetime.fromisoformat(fields.pop("closed_at").replace("Z", "+00:00"))
print(closed_at.astimezone().date().isoformat())
print(json.dumps(fields))
PY
  ); then
    echo "  ⚠️  ledger session_closed_direct не записан: повреждены метаданные закрытия" >&2
    return 0
  fi
  period="${metadata%%$'\n'*}"
  payload="${metadata#*$'\n'}"
  IWE_LEDGER_DIR="${IWE_LEDGER_DIR:-$IWE_ROOT/$GOV_REPO/machine/ledger}" \
    bash "$writer" day "$period" session_closed_direct "$payload" session-guard \
    >/dev/null 2>&1 \
    || echo "  ⚠️  ledger session_closed_direct не записан (best-effort, не блокирует close)" >&2
}

# --- CLOSE ---
if [ "$CMD" = "close" ]; then
  [ "${#POSITIONAL[@]}" -eq 0 ] || fail "close не принимает позиционные аргументы" 1
  _safe_session_token "$AGENT" || fail "close: небезопасный --agent '$AGENT'" 1
  if [ -n "$HOUSEKEEPING" ]; then
    _safe_session_token "$HOUSEKEEPING" || fail "close --housekeeping: причина должна быть безопасным slug" 1
    HK_FILE="$SESSION_DIR/${AGENT}-housekeeping-${HOUSEKEEPING}.open"
    HK_SESSION_ID="housekeeping-${HOUSEKEEPING}"
    if [ ! -f "$HK_FILE" ]; then
      fail "close --housekeeping: нет активной housekeeping-сессии '${HOUSEKEEPING}' для $AGENT" 3
    fi
    _ensure_session_transition_lock "$HK_FILE" "$HK_SESSION_ID"
    _consume_kimi_call
    # Installations opened before the #1419 fix still hold an earlier run's
    # .closed next to today's open; the helper keeps this run's own staged one.
    # Identity first, so a foreign .open changes nothing.
    grep -qx "agent: $AGENT" "$HK_FILE" && grep -qx "session_id: $HK_SESSION_ID" "$HK_FILE" \
      || fail "close --housekeeping: exact identity/terminal state не прошли проверку" 1
    # issue #1506: checked under the transition lock, so a marker swapped in
    # after the caller's own check is not closed.
    if [ "$ONLY_OWN_HARNESS" = 1 ] && ! _caller_owns_record "$HK_FILE" "$AGENT"; then
      fail "close --housekeeping: '${HOUSEKEEPING}': $(_not_own_reason "$AGENT"); не трогаю" 3
    fi
    _archive_previous_terminal "${HK_FILE}.closed" "$HK_FILE" \
      || fail "close --housekeeping: прошлый .closed не удалось перенести в архив; open сохранён" 1
    _locked_open_identity "$HK_FILE" "$AGENT" "$HK_SESSION_ID" 1 \
      || fail "close --housekeeping: exact identity/terminal state не прошли проверку" 1
    HK_CLOSE_ATTEMPT=$(_atomic_append_open "$HK_FILE" "$AGENT" "$HK_SESSION_ID" \
      close-stage "$(now_iso)") \
      || fail "close --housekeeping: не удалось подготовить durable receipt" 1
    [ -n "$HK_CLOSE_ATTEMPT" ] \
      || fail "close --housekeeping: durable receipt не вернул attempt id" 1
    # issue #1659: a strategy session opened with --isolate delivers its copy here,
    # the same step a WP close runs.
    _publish_isolated_worktree "$HK_FILE"
    _terminal_close_no_clobber "$HK_FILE" "$AGENT" "$HK_SESSION_ID" "$HK_CLOSE_ATTEMPT" \
      || fail "close --housekeeping: terminal destination занят другим inode; open сохранён" 1
    rm -f "${HK_FILE}.lease"
    echo "Housekeeping CLOSE: ${HOUSEKEEPING} ✅"
    exit 0
  fi

  if [ -n "$SESSION_ID_ARG" ]; then
    _safe_session_token "$SESSION_ID_ARG" || fail "close: небезопасный --session-id '$SESSION_ID_ARG'" 1
    EXACT_OPEN="$SESSION_DIR/${AGENT}-${SESSION_ID_ARG}.open"
    EXACT_CLOSED="$EXACT_OPEN.closed"
    if [ ! -e "$EXACT_OPEN" ] && [ -f "$EXACT_CLOSED" ]; then
      _ensure_session_transition_lock "$EXACT_OPEN" "$SESSION_ID_ARG"
      _closed_receipt_identity "$EXACT_CLOSED" "$AGENT" "$SESSION_ID_ARG" \
        || fail "close: existing .closed не является доверенным durable receipt этой exact сессии" 1
      CLOSED_WP=$(grep '^wp: ' "$EXACT_CLOSED" | cut -d' ' -f2- || true)
      CLOSED_SLUG=$(grep '^slug: ' "$EXACT_CLOSED" | cut -d' ' -f2- || true)
      [ -z "$WP" ] || [ "$WP" = "$CLOSED_WP" ] \
        || fail "close: durable receipt относится к wp='$CLOSED_WP', а передан --wp='$WP'" 1
      [ -z "$SLUG" ] || [ "$SLUG" = "$CLOSED_SLUG" ] \
        || fail "close: durable receipt относится к slug='$CLOSED_SLUG', а передан --slug='$SLUG'" 1
      rm -f "$EXACT_OPEN.lease"
      PTR_FILE="$SESSION_DIR/current-${AGENT}.ptr"
      if [ -f "$PTR_FILE" ] && [ "$(cat "$PTR_FILE" 2>/dev/null || true)" = "$EXACT_OPEN" ]; then
        rm -f "$PTR_FILE"
      fi
      CLOSED_PERSONALITY=$(grep '^personality: ' "$EXACT_CLOSED" | cut -d' ' -f2- || true)
      CLOSED_PERSONALITY="${CLOSED_PERSONALITY:-unassigned}"
      if [ -x "$AGENT_STATUS_SCRIPT" ]; then
        "$AGENT_STATUS_SCRIPT" --session-id "$SESSION_ID_ARG" --personality "$CLOSED_PERSONALITY" \
          "$AGENT" idle "" "" 2>/dev/null || true
      fi
      if grep -q '^close_path: peer-session$' "$EXACT_CLOSED"; then
        _append_direct_close_ledger "$EXACT_CLOSED"
      fi
      echo "Session CLOSE: ${CLOSED_WP:-unknown} — закрытие подтверждено существующей квитанцией ✅"
      exit 0
    fi
  fi

  if [ -n "$SESSION_ID_ARG" ]; then
    SEM_FILE=$(resolve_semaphore_by_session_id "$AGENT" "$SESSION_ID_ARG" "${WP:-}" "${SLUG:-}") && SG_RC=0 || SG_RC=$?
  else
    SEM_FILE=$(select_semaphore "$AGENT" "${WP:-}" "${SLUG:-}") && SG_RC=0 || SG_RC=$?
  fi
  [ "$SG_RC" -eq 2 ] && exit 3
  if [ "$SG_RC" -ne 0 ] || [ -z "$SEM_FILE" ] || [ ! -f "$SEM_FILE" ]; then
    fail "close без open: семафор не найден для $AGENT. Сначала session-guard.sh open --wp WP-N" 3
  fi
  SESSION_ID_FROM_NAME="${SEM_FILE#"$SESSION_DIR/${AGENT}-"}"
  SESSION_ID_FROM_NAME="${SESSION_ID_FROM_NAME%.open}"
  _safe_session_token "$SESSION_ID_FROM_NAME" \
    || fail "close: имя семафора не содержит безопасный exact session_id" 1
  _ensure_session_transition_lock "$SEM_FILE" "$SESSION_ID_FROM_NAME"
  _locked_open_identity "$SEM_FILE" "$AGENT" "$SESSION_ID_FROM_NAME" 1 \
    || fail "close: open-семафор не прошёл exact identity/no-clobber проверку" 1

  WP_FROM_SEM=$(grep "^wp: " "$SEM_FILE" | cut -d' ' -f2- || true)
  WP="${WP:-$WP_FROM_SEM}"
  SLUG_FROM_SEM=$(grep "^slug: " "$SEM_FILE" | cut -d' ' -f2- || true)
  SLUG="${SLUG:-$SLUG_FROM_SEM}"
  TASK_FROM_SEM=$(grep "^task: " "$SEM_FILE" | cut -d' ' -f2- || true)
  TASK="${TASK:-$TASK_FROM_SEM}"
  SESSION_ID=$(grep "^session_id: " "$SEM_FILE" | cut -d' ' -f2- || echo "unknown")
  [ "$SESSION_ID" = "$SESSION_ID_FROM_NAME" ] \
    || fail "close: session_id внутри семафора не совпадает с exact именем" 1
  PERSONALITY_FROM_SEM=$(grep "^personality: " "$SEM_FILE" | cut -d' ' -f2- || true)
  PERSONALITY_FROM_SEM="${PERSONALITY_FROM_SEM:-unassigned}"

  ORZ_BASENAME=$(grep "^orz_file: " "$SEM_FILE" | cut -d' ' -f2- || true)
  if [ -z "$ORZ_BASENAME" ]; then
    # Fallback for old semaphores without the orz_file field
    OPENED_DATE=$(grep "^opened_at: " "$SEM_FILE" | cut -d' ' -f2- | cut -dT -f1 || true)
    OPENED_DATE="${OPENED_DATE:-$(now_date)}"
    ORZ_BASENAME="${OPENED_DATE:0:7}/${OPENED_DATE}-${SLUG:-$WP}.md"
  fi
  # WP-526 Phase 2 (29.08): must resolve the same way `open` did, or `close` looks
  # for the ORZ file at the passive legacy default while `open` actually
  # wrote it under MC-sessions -- validate_orz below would then fail on an
  # existing, correctly-written file. The semaphore records the directory
  # open actually used (orz_sessions_dir); under --isolate on an install
  # without MC-sessions that is the isolated worktree, which the resolver
  # cannot recompute (issue #1279). Older semaphores fall back to it.
  ORZ_DIR=$(grep "^orz_sessions_dir: " "$SEM_FILE" | cut -d' ' -f2- || true)
  if [ -z "$ORZ_DIR" ] || [ ! -d "$ORZ_DIR" ]; then
    # --no-create: close only reads; recreating $GOV_REPO/sessions here would
    # write into a frozen canon just before validation fails.
    ORZ_DIR="$(resolve_orz_sessions_dir --no-create)"
  fi
  ORZ_FILE="$ORZ_DIR/$ORZ_BASENAME"

  echo "Session CLOSE: проверяю ORZ $ORZ_FILE ..."
  if ! validate_orz "$ORZ_FILE" "$AGENT"; then
    fail "ORZ не прошёл валидацию. Исправь замечания выше и повтори close. Семафор остаётся активным." 5
  fi

  # issue #356: the runner map is a capability-aware gate. A fresh user
  # installation of the template may have no process-runner.py/quick-close.yaml at all —
  # in that case Quick Close continues manually (runner_check=not_applicable), visibly
  # to the pilot, instead of being blocked forever by a nonexistent runner. The check
  # was lost when the author's copy was delivered on 09-11.08 (the author always has the runner)
  # — restored in WP-7 Phase 71, guarded by test T22.
  RUNNER_BIN="$IWE_ROOT/$GOV_REPO/scripts/process-runner.py"
  RUNNER_GRAPH="$IWE_ROOT/$GOV_REPO/scripts/processes/quick-close.yaml"
  if [ ! -f "$RUNNER_BIN" ] || [ ! -f "$RUNNER_GRAPH" ]; then
    echo "Session CLOSE: runner_check=not_applicable — process-runner не установлен, ручной Quick Close"
    # Peer-close still needs its ledger projection on a fresh installation.
    if grep -q '^close_path: peer-session$' "${SEM_FILE:-}" 2>/dev/null; then
      FORCED_CARD="declared-peer-session:$SLUG"
    fi
  else
  # Quick Close is not a text declaration: it is the runner's terminal card
  # that proves this session went through the mandatory process. Matching by slug
  # prevents someone else's parallel card from closing the current session.
  RUNNER_CARD="$IWE_ROOT/$GOV_REPO/inbox/agent/tasks/RUN-quick-close-${SLUG}"'*.md'
  RUNNER_OK=""
  for card in $RUNNER_CARD; do
    [ -f "$card" ] || continue
    grep -q '^process_id: quick-close$' "$card" || continue
    grep -q '^status: completed$' "$card" || continue
    RUNNER_OK="$card"
    break
  done

  # WP-484 Phase 118 / WP-530 Phase 18 (ported from the author's source, 30.08.2026): a session
  # opened with "open --close-path peer-session" by definition never
  # creates RUN-quick-close-*.md — its closing protocol (DP.SC.154 Step
  # 4.5.1/4.5.2) is a direct git commit, not the runner. Without this bypass close demanded
  # a card of someone else's ritual from a peer session (live refusal 30.08). close_path
  # is written by this same script at open — sufficient evidence.
  # ${SEM_FILE:-}: T22 sources this window standalone under set -u with no
  # semaphore stub; empty path -> grep fails -> bypass correctly not taken.
  if [ -z "$RUNNER_OK" ] && grep -q '^close_path: peer-session$' "${SEM_FILE:-}" 2>/dev/null; then
    RUNNER_OK="declared-peer-session:$SLUG"
    # WP-484 Phase 133 (ported from the author's source, found 04.09.2026, peer session
    # 2026-09-04-23-wp561-peer-session-closed-ledger-gap): without FORCED_CARD
    # the session_closed_direct ledger block below does not fire for this branch —
    # peer sessions silently remained without a closing record in the daily journal.
    FORCED_CARD="declared-peer-session:$SLUG"
    echo "Session CLOSE: close_path=peer-session объявлен при open — раннер не требуется (WP-484 Ф118)." >&2
  fi

  # --force-no-reflection (WP-484, 08.08, pilot): the reflection about the mood of the day
  # blocks close even when the substantive work (commit+push) has already been
  # confirmed by the runner card — a live analysis showed that the reflection question is
  # often rendered AFTER the "close" command, so the pilot physically does not see it.
  # The bypass is narrow and specific, not a general "skip the runner card": it requires
  # EXACTLY a block at this step and a confirmed push — another runner failure
  # (a failed push, a run cancelled before commit-push) cannot be hidden with this flag.
  if [ -z "$RUNNER_OK" ] && [ -n "${FORCE_NO_REFLECTION:-}" ]; then
    for card in $RUNNER_CARD; do
      [ -f "$card" ] || continue
      grep -q '^process_id: quick-close$' "$card" || continue
      grep -q '^current_step: blocked-witness-unavailable$' "$card" || continue
      grep -qE '^[[:space:]]*all_pushed: true$' "$card" || continue
      RUNNER_OK="$card"
      FORCED_CARD="$card"
      break
    done
    if [ -z "$RUNNER_OK" ]; then
      fail "force-no-reflection: не нашёл RUN-quick-close-${SLUG}*.md с current_step=blocked-witness-unavailable и all_pushed=true — этот флаг обходит только эту конкретную блокировку, не любой сбой раннера." 7
    fi
    FORCE_EVENT=$(python3 -c '
import json, sys
print(json.dumps({"wp": sys.argv[1], "slug": sys.argv[2], "agent": sys.argv[3], "card": sys.argv[4], "reason": sys.argv[5]}))
' "$WP" "$SLUG" "$AGENT" "$FORCED_CARD" "$FORCE_NO_REFLECTION")
    echo "force-no-reflection: доказательство принято ($FORCED_CARD); ledger будет обновлён после terminal transition" >&2
  fi

  if [ -z "$RUNNER_OK" ]; then
    fail "Quick Close не завершён для slug '$SLUG': нет terminal RUN-quick-close-${SLUG}*.md. Сначала запусти process-runner.py start quick-close с тем же --slug." 7
  fi
  fi

  # agent status idle boundary for T22; the projection remains after the terminal receipt below.
  # Authoritative transition first.  A complete, fsync'd `.closed` receipt is
  # published with hard-link no-clobber semantics before status, pointer,
  # lease, warnings or ledger projections.  If the process dies between link
  # and unlink, retry recognizes the same inode and completes the unlink.
  CLOSE_ATTEMPT=$(_atomic_append_open "$SEM_FILE" "$AGENT" "$SESSION_ID" \
    close-stage "$(now_iso)") \
    || fail "close: не удалось подготовить durable receipt; open сохранён" 1
  [ -n "$CLOSE_ATTEMPT" ] \
    || fail "close: durable receipt не вернул attempt id; open сохранён" 1

  # WP-485 Phase 14: happy-path isolate publish (full isolate-push/v2 journal deferred)
  _publish_isolated_worktree "$SEM_FILE"

  _terminal_close_no_clobber "$SEM_FILE" "$AGENT" "$SESSION_ID" "$CLOSE_ATTEMPT" \
    || fail "close: terminal destination занят другим inode; open не удалён" 1
  _sem_read="$SEM_FILE.closed"

  rm -f "$SEM_FILE.lease"
  # Remove only this session's pointer. A newer same-agent open must not lose
  # its pointer merely because an older close reached its projection phase.
  PTR_FILE="$SESSION_DIR/current-${AGENT}.ptr"
  if [ -f "$PTR_FILE" ] && [ "$(cat "$PTR_FILE" 2>/dev/null || true)" = "$SEM_FILE" ]; then
    rm -f "$PTR_FILE"
  fi

  # agent status idle (projection, deliberately after terminal receipt)
  if [ -x "$AGENT_STATUS_SCRIPT" ]; then
    "$AGENT_STATUS_SCRIPT" --session-id "$SESSION_ID" --personality "$PERSONALITY_FROM_SEM" \
      "$AGENT" idle "" "" 2>/dev/null || true
  fi
  echo "Session CLOSE: $WP → $ORZ_FILE ✅"

  if [ -n "${FORCE_EVENT:-}" ]; then
    if [ -f "$IWE_ROOT/$GOV_REPO/scripts/ledger-append.sh" ]; then
      bash "$IWE_ROOT/$GOV_REPO/scripts/ledger-append.sh" day "$(now_date)" \
        session_closed_no_reflection "$FORCE_EVENT" session-guard >/dev/null 2>&1 \
        || echo "  ⚠️  ledger session_closed_no_reflection не записан (terminal receipt уже durable)" >&2
    else
      echo "  ⚠️  ledger-append.sh отсутствует; причина force-close сохранена только вызывающей стороной" >&2
    fi
  fi

  # Warn if local commits are not pushed in repos touched by this session
  _warn_unpushed() {
    local repo="$1"
    local ahead default_branch
    # issue #1209: same class as the --isolate fetch/worktree-add fix above — a
    # repo whose default branch isn't "main" always compared against a
    # nonexistent origin/main here (silently empty $ahead, no warning ever
    # fired, but the comparison itself was still wrong for such installs).
    default_branch="$(git -C "$repo" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's#^refs/remotes/origin/##' || true)"
    default_branch="${default_branch:-main}"
    ahead=$(git -C "$repo" rev-list --left-only --count "HEAD...origin/$default_branch" 2>/dev/null || echo "")
    if [ -n "$ahead" ] && [ "$ahead" -gt 0 ]; then
      echo "⚠️  $ahead незапушенных коммита в $(basename "$repo"). Выполни: git -C $repo push" >&2
    fi
  }
  # Always check the ORZ repo (governance repo, $GOV_REPO)
  _warn_unpushed "$ORZ_DIR"
  # Also check repos inferred from file: entries in the semaphore
  # By this point the semaphore is already published as a durable .closed receipt.
  # Dedupe by repository root, not by path: ORZ_DIR is a sessions/ subdirectory
  # of its repo, so a path comparison never matched and warned twice.
  _seen_repos=$(git -C "$ORZ_DIR" rev-parse --show-toplevel 2>/dev/null || echo "$ORZ_DIR")
  # issue #823: the governance checkout open actually ran in (a manual linked
  # worktree is recorded there, see governance_checkout_for_cwd).
  _gov_wt=$(grep "^governance_worktree: " "$_sem_read" 2>/dev/null | head -1 | cut -d' ' -f2- || true)
  _gov_top=""
  [ -n "$_gov_wt" ] && [ -d "$_gov_wt" ] && _gov_top=$(git -C "$_gov_wt" rev-parse --show-toplevel 2>/dev/null || true)
  if [ -n "$_gov_top" ] && ! printf '%s\n' "$_seen_repos" | grep -qxF "$_gov_top"; then
    _seen_repos="$_seen_repos
$_gov_top"
    _warn_unpushed "$_gov_top"
  fi
  while IFS= read -r _line; do
    [[ "$_line" =~ ^file:\ (.*) ]] || continue
    _repo=$(git -C "$IWE_ROOT/$(dirname "${BASH_REMATCH[1]}")" rev-parse --show-toplevel 2>/dev/null || true)
    [ -z "$_repo" ] && continue
    echo "$_seen_repos" | grep -qxF "$_repo" && continue
    _seen_repos="$_seen_repos
$_repo"
    _warn_unpushed "$_repo"
  done < <(cat "$_sem_read" 2>/dev/null || true)

  # Best-effort attribution ONLY for closes that bypassed process-runner.py
  # (ported from the author's source, WP-484 Phase 133 — found 04.09.2026, peer session
  # 2026-09-04-23-wp561-peer-session-closed-ledger-gap: this block was entirely
  # absent from the FMT copy, so peer sessions silently did not make it into the daily
  # journal). FORCED_CARD is non-empty on the bypass paths above (peer-session,
  # force-no-reflection). The condition is mandatory: without it the event would be written
  # for a normally completed runner as well, doubling r23_verdict with the same
  # meaning under a different name. Never fails close.
  if [ -n "${FORCED_CARD:-}" ]; then
    _append_direct_close_ledger "$_sem_read"
  fi

  exit 0
fi

# --- NOTE-FILE (manual scope registration for Bash-created/deleted files) ---
if [ "$CMD" = "note-file" ]; then
  FILE_PATH="${POSITIONAL[0]:-}"
  [ -z "$FILE_PATH" ] && fail "note-file: missing path argument" 1
  [ "${#POSITIONAL[@]}" -eq 1 ] || fail "note-file: ожидается ровно один path argument" 1
  NOTE_AGENT="${AGENT:-${IWE_AGENT:-claude-code}}"
  _safe_session_token "$NOTE_AGENT" || fail "note-file: небезопасный --agent '$NOTE_AGENT'" 1
  # WP-464: resolve via select_semaphore, not the singleton current-<agent>.ptr —
  # the ptr gets clobbered by a second concurrent `open` of the same agent
  # (bug-2026-07-04-ptr-collision), silently writing scope into the wrong session.
  if [ -n "$SESSION_ID_ARG" ]; then
    SEM_FILE=$(resolve_semaphore_by_session_id "$NOTE_AGENT" "$SESSION_ID_ARG" "${WP:-}" "${SLUG:-}") && SG_RC=0 || SG_RC=$?
  else
    SEM_FILE=$(select_semaphore "$NOTE_AGENT" "${WP:-}" "${SLUG:-}") && SG_RC=0 || SG_RC=$?
  fi
  [ "$SG_RC" -eq 2 ] && exit 1
  if [ "$SG_RC" -ne 0 ] || [ -z "$SEM_FILE" ] || [ ! -f "$SEM_FILE" ]; then
    fail "note-file: нет открытой сессии для агента '$NOTE_AGENT'. Для разовой операции открой housekeeping-сессию:\n  session-guard.sh open --housekeeping note-file --agent $NOTE_AGENT\n  session-guard.sh note-file <path> --agent $NOTE_AGENT\n  session-guard.sh close --housekeeping note-file --agent $NOTE_AGENT" 1
  fi
  NOTE_SESSION_ID="${SEM_FILE#"$SESSION_DIR/${NOTE_AGENT}-"}"
  NOTE_SESSION_ID="${NOTE_SESSION_ID%.open}"
  _safe_session_token "$NOTE_SESSION_ID" \
    || fail "note-file: имя семафора не содержит безопасный exact session_id" 1
  _ensure_session_transition_lock "$SEM_FILE" "$NOTE_SESSION_ID"
  _locked_open_identity "$SEM_FILE" "$NOTE_AGENT" "$NOTE_SESSION_ID" 0 \
    || fail "note-file: open-семафор не прошёл exact identity/no-terminal проверку" 1
  # Normalize to git-root-relative (resolve symlinks/macOS /tmp vs /private/tmp)
  if [ -f "$FILE_PATH" ] || [ -d "$FILE_PATH" ]; then
    REPO_ROOT=$(git -C "$(dirname "$FILE_PATH")" rev-parse --show-toplevel 2>/dev/null || true)
  else
    REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || true)
  fi
  if [ -n "$REPO_ROOT" ]; then
    REL_PATH=$(python3 -c "
import os,sys
f = os.path.realpath(sys.argv[2])
r = os.path.realpath(sys.argv[3])
print(os.path.relpath(f, r))
" -- "$FILE_PATH" "$REPO_ROOT")
  else
    REL_PATH="$FILE_PATH"
  fi
  [ -n "$REL_PATH" ] || fail "note-file: cannot determine relative path for '$FILE_PATH'" 1
  case "$REL_PATH" in
    *$'\n'*|*$'\r'*) fail "note-file: путь с переводом строки запрещён" 1 ;;
  esac
  # A noted path only protects a commit if it byte-matches what `git diff --cached`
  # reports later (repo-relative, no repo-name prefix). A repo-name-prefixed path
  # silently recorded here is bug-2026-07-31-runner-commit-push-stale-retry (gate
  # keeps blocking after an honest-looking registration). Future files (noted
  # BEFORE creation — day-close-mechanical pre-notes archive dest, sessions note
  # files they are about to Write) are legitimate: record verbatim, warn loudly.
  path_known_to_repo() {
    [ -e "$1/$2" ] && return 0
    git -C "$1" ls-files --cached --error-unmatch -- "$2" >/dev/null 2>&1 && return 0
    git -C "$1" cat-file -e "HEAD:$2" 2>/dev/null && return 0
    return 1
  }
  if [ -n "$REPO_ROOT" ] && ! path_known_to_repo "$REPO_ROOT" "$REL_PATH"; then
    REPO_NAME=$(basename "$REPO_ROOT")
    STRIPPED="${REL_PATH#"$REPO_NAME"/}"
    if [ "$STRIPPED" != "$REL_PATH" ] && path_known_to_repo "$REPO_ROOT" "$STRIPPED"; then
      echo "note-file: путь '$REL_PATH' нормализован до репо-относительного '$STRIPPED' (префикс имени репозитория отброшен)" >&2
      REL_PATH="$STRIPPED"
    elif [ "$STRIPPED" != "$REL_PATH" ]; then
      # Prefix textually matches the repo name but neither form exists yet —
      # overwhelmingly the prefix mistake, not a self-named future subdir.
      echo "note-file: WARNING — '$REL_PATH' начинается с имени репозитория '$REPO_NAME/'; записываю без префикса как '$STRIPPED' (scope gate сравнивает репо-относительные пути)" >&2
      REL_PATH="$STRIPPED"
    else
      echo "note-file: WARNING — '$REL_PATH' пока не существует в репо '$REPO_NAME' (ни на диске, ни в индексе, ни в HEAD); записан как будущий файл. Если это опечатка — scope gate не пропустит staged-файл." >&2
    fi
  fi
  # A directory is registered as a directory (QUICKCLOSE-GAPS1 item 2): the trailing
  # slash is what tells the scope gate to cover everything underneath, including
  # files this session has not written yet. Without it a peer session had to
  # re-register each of its own files by hand right before committing.
  if [ -d "$FILE_PATH" ]; then
    case "$REL_PATH" in
      */) ;;
      *) REL_PATH="${REL_PATH}/" ;;
    esac
  fi
  _atomic_append_open "$SEM_FILE" "$NOTE_AGENT" "$NOTE_SESSION_ID" note "file: $REL_PATH" \
    || fail "note-file: атомарная запись отклонена; сессия могла начать close" 1
  echo "Noted in scope: $REL_PATH"
  exit 0
fi

# --- HOT-FILE LOCK (WP-7 SessionGitRaceIsolation, 09.08) ---
#
# ArchGate verdict (09.08.2026): a git worktree per session was proposed to stop
# the repeated collisions on the SAME small set of files (DayPlan, an active WP
# card, hypotheses-log.md, MEMORY.md — 18+ documented cases in July, 5 more in
# this single session today, including this very WP-7 card getting clobbered
# mid-edit). Measured live: worktree creation on this repo (21000+ files) costs
# several seconds of "Updating files" AND requires updating every script that
# hardcodes a single $IWE_ROOT/$GOV_REPO path — too much cost for a class of
# collision confined to ~4 files, not the whole tree. This is the cheaper fix
# the ArchGate recommended instead: lock only the files that actually keep
# colliding, not the working tree they live in.
#
# Deliberately a session-guard.sh command, not a Claude-Code-only hook: Kimi and
# Codex peer sessions call this same script for open/close/note-file already
# (its own header: "unified gate ... for all agents"), so a lock here is the
# one place that can actually be cross-agent. A PreToolUse:Edit hook would only
# ever see Claude Code's own edits -- today's collisions came from a mix of
# agent types, so a Claude-only mechanism would have caught a fraction of them.
# Enforcement is cognitive for Kimi/Codex until their own instructions call it
# (same class as several findings in GateEnforcement-Audit) -- the FMT hook
# below is defense-in-depth for the one agent type that supports it, not the
# whole fix.
HOT_LOCK_DIR="$IWE_ROOT/.iwe-runtime/hot-file-locks"
HOT_LOCK_TTL_SEC="${IWE_HOT_LOCK_TTL_SEC:-600}"  # 10 min -- long enough for a real edit+commit, short enough that a crashed holder doesn't block the file for a whole session

_hot_lock_slug() {  # _hot_lock_slug <repo-relative-path> -- filesystem-safe lock dirname
  echo "$1" | tr '/' '_'
}

if [ "$CMD" = "lock-hot-file" ]; then
  HOT_PATH="${POSITIONAL[0]:-}"
  [ -z "$HOT_PATH" ] && fail "lock-hot-file: missing path argument" 1
  LOCK_HOLDER_AGENT="${AGENT:-${IWE_AGENT:-claude-code}}"
  mkdir -p "$HOT_LOCK_DIR"
  LOCK_PATH="$HOT_LOCK_DIR/$(_hot_lock_slug "$HOT_PATH").lockdir"
  ATTEMPT=0
  while ! mkdir "$LOCK_PATH" 2>/dev/null; do
    if [ -f "$LOCK_PATH/meta" ]; then
      HELD_AT=$(grep '^locked_at: ' "$LOCK_PATH/meta" 2>/dev/null | cut -d' ' -f2-)
      HELD_EPOCH=$(date -u -j -f "%Y-%m-%dT%H:%M:%SZ" "$HELD_AT" +%s 2>/dev/null \
        || date -u -d "$HELD_AT" +%s 2>/dev/null || echo 0)
      AGE=$(( $(date +%s) - HELD_EPOCH ))
      if [ "$AGE" -gt "$HOT_LOCK_TTL_SEC" ]; then
        echo "lock-hot-file: stale lock on '$HOT_PATH' (age ${AGE}s > ttl ${HOT_LOCK_TTL_SEC}s) — reclaiming" >&2
        rm -rf "$LOCK_PATH"
        continue
      fi
    fi
    ATTEMPT=$((ATTEMPT + 1))
    if [ "$ATTEMPT" -gt 30 ]; then
      HOLDER=$(cat "$LOCK_PATH/agent" 2>/dev/null || echo "unknown")
      fail "lock-hot-file: '$HOT_PATH' held by '$HOLDER' for >30s, giving up — retry shortly" 1
    fi
    sleep 1
  done
  {
    echo "locked_at: $(now_iso)"
    echo "agent: $LOCK_HOLDER_AGENT"
  } > "$LOCK_PATH/meta"
  echo "$LOCK_HOLDER_AGENT" > "$LOCK_PATH/agent"
  echo "Locked: $HOT_PATH"
  exit 0
fi

if [ "$CMD" = "unlock-hot-file" ]; then
  HOT_PATH="${POSITIONAL[0]:-}"
  [ -z "$HOT_PATH" ] && fail "unlock-hot-file: missing path argument" 1
  LOCK_PATH="$HOT_LOCK_DIR/$(_hot_lock_slug "$HOT_PATH").lockdir"
  rm -rf "$LOCK_PATH"
  echo "Unlocked: $HOT_PATH"
  exit 0
fi

# --- AUDIT ---
# --- RENEW (WP-484 Phase 49) ---
# Extends the semaphore's right to allow commits. A separate command, not a side
# effect of note-file: extension is a deliberate "session is alive" signal, and it is tied
# to a specific semaphore through the lease file name, so that one session's activity
# does not extend a neighboring one.
if [ "$CMD" = "renew" ]; then
  [ "${#POSITIONAL[@]}" -eq 0 ] || fail "renew не принимает позиционные аргументы" 1
  RENEW_AGENT="${AGENT:-${IWE_AGENT:-claude-code}}"
  _safe_session_token "$RENEW_AGENT" || fail "renew: небезопасный --agent '$RENEW_AGENT'" 1
  if [ -n "$SESSION_ID_ARG" ]; then
    SEM_FILE=$(resolve_semaphore_by_session_id "$RENEW_AGENT" "$SESSION_ID_ARG" "${WP:-}" "${SLUG:-}") && SG_RC=0 || SG_RC=$?
    [ "$SG_RC" -eq 2 ] && exit 1
    [ "$SG_RC" -eq 0 ] || fail "renew: нет открытой сессии ${RENEW_AGENT}-${SESSION_ID_ARG}" 3
  else
    # The refusal on ambiguity now lives in select_semaphore itself (the same
    # Codex finding applied to close/note-file too), so renew does not keep its own
    # copy of the enumeration — it is enough to pass the return code through.
    SEM_FILE=$(select_semaphore "$RENEW_AGENT" "${WP:-}" "${SLUG:-}") && SG_RC=0 || SG_RC=$?
    [ "$SG_RC" -eq 2 ] && exit 1
    if [ "$SG_RC" -ne 0 ] || [ -z "$SEM_FILE" ] || [ ! -f "$SEM_FILE" ]; then
      fail "renew: нет открытой сессии для агента '$RENEW_AGENT' (уточни --wp/--slug/--session-id)" 3
    fi
  fi
  RENEW_SESSION_ID="${SEM_FILE#"$SESSION_DIR/${RENEW_AGENT}-"}"
  RENEW_SESSION_ID="${RENEW_SESSION_ID%.open}"
  _safe_session_token "$RENEW_SESSION_ID" \
    || fail "renew: имя семафора не содержит безопасный exact session_id" 1
  _ensure_session_transition_lock "$SEM_FILE" "$RENEW_SESSION_ID"
  _locked_open_identity "$SEM_FILE" "$RENEW_AGENT" "$RENEW_SESSION_ID" 0 \
    || fail "renew: open-семафор не прошёл exact identity/no-terminal проверку" 1
  LEASE_TMP="${SEM_FILE}.lease.tmp.$$"
  {
    echo "renewed_at: $(now_iso)"
    echo "session_id: $RENEW_SESSION_ID"
  } > "$LEASE_TMP"
  chmod 600 "$LEASE_TMP"
  # A parallel close could have renamed the semaphore while we were assembling the lease —
  # then publishing would have created an orphaned .lease and reported the extension of
  # an already closed session (Codex, cold review 04.08).
  if [ ! -f "$SEM_FILE" ]; then
    rm -f "$LEASE_TMP"
    fail "renew: сессия $(basename "$SEM_FILE") закрылась во время продления — продлевать нечего" 3
  fi
  # Replace as a whole, not append: the lease file always holds one value,
  # so the reader has no "first or last entry" choice.
  mv "$LEASE_TMP" "${SEM_FILE}.lease"
  echo "Lease RENEW: $(basename "$SEM_FILE") — права на коммит продлены на $((LEASE_SEC / 60)) мин"
  exit 0
fi

if [ "$CMD" = "audit" ]; then
  # WP-526 Phase 2 fix (29.08, peer-session 2026-08-29-06-wp526-worktree-guard-continue):
  # open (line ~482) and close (line ~668) already re-resolve ORZ_DIR through
  # resolve_orz_sessions_dir() before using it -- audit never did, so it kept
  # reading the top-level legacy default (line 110) even on an install that
  # already migrated to MC-sessions. Same one-line fix, same place in the
  # command, as the other two commands.
  ORZ_DIR="$(resolve_orz_sessions_dir)"
  if [ "$CLEANUP_ORPHANS" -eq 1 ]; then
    sweep_orphaned_semaphores
    echo
  fi
  SINCE="${SINCE:-$(date -v-7d +%Y-%m-%d 2>/dev/null || date -d '7 days ago' +%Y-%m-%d)}"
  echo "=== Session Guard Audit (since $SINCE) ==="
  echo

  # 1. Active semaphores (open without close)
  ACTIVE=$(find "$SESSION_DIR" -name "*.open" -type f 2>/dev/null)
  if [ -n "$ACTIVE" ]; then
    echo "⚠️ Активные сессии без close:"
    for f in $ACTIVE; do
      if lease_valid "$f"; then
        echo "  $(basename "$f")"
      else
        # WP-484 Phase 49: an expired lease is not the death of the session but the loss of the right
        # to allow commits. Shown separately so that the debt is visible to a human
        # in the regular rhythm (Day Open reads this same output), and does not surface as
        # a sudden block at commit.
        echo "  $(basename "$f")  ⏳ права на коммит истекли (renew или close)"
      fi
      sed 's/^/    /' "$f"
    done
    echo
    # WP-592: "open" says nothing about whether the session is still running.
    echo "Работают ли процессы этих сессий:"
    python3 "$(dirname "$SESSION_GUARD_SELF")/day_facts.py" sessions --workspace "$IWE_ROOT" 2>/dev/null | sed 's/^/  /' \
      || echo "  (проверить не удалось: day_facts.py не найдена или завершилась с ошибкой)"
    echo
  fi

  # 2. Sessions in open-sessions.log without an ORZ file
  if [ -f "$OPEN_LOG" ]; then
    echo "Сессии в open-sessions.log без ORZ (после $SINCE):"
    awk -v since="$SINCE" '
      $1 >= since {
        wp=$3; gsub(/\|/,"",wp); print $1, wp
      }
    ' "$OPEN_LOG" | sort -u | while read -r dt wp; do
      ORZ=$(ls "$ORZ_DIR/${dt:0:7}/$dt"-*"$wp"*.md 2>/dev/null | head -1 || true)
      if [ -z "$ORZ" ]; then
        echo "  $dt | $wp | ORZ отсутствует"
      fi
    done
    echo
  fi

  # 3. ORZ files with invalid frontmatter/sections
  echo "ORZ-файлы с дефектами (после $SINCE):"
  # Ported alongside validate_orz() (root commit 2779845553): one `git
  # ls-files` snapshot for the whole tree instead of one per file inside
  # validate_orz. No agent extraction here either -- validate_orz's own
  # "agent value" check always re-derived the value from this same file
  # and compared it against whatever was passed, so a self-fed value could
  # never fail; passing "" skips that no-op comparison instead of redoing
  # the extraction to feed it.
  AUDIT_TRACKED_SET=$(mktemp)
  git -C "$ORZ_DIR" ls-files > "$AUDIT_TRACKED_SET" 2>/dev/null
  find "$ORZ_DIR" -maxdepth 2 -mindepth 2 -name '*.md' -type f ! -name '00-index.md' -newermt "$SINCE" 2>/dev/null | while read -r orz; do
    tmp_errors=$(mktemp)
    if ! validate_orz "$orz" "" "$ORZ_DIR" "$AUDIT_TRACKED_SET" >"$tmp_errors" 2>&1 && [ -s "$tmp_errors" ]; then
      echo "  $(basename "$orz"):"
      sed 's/^/    /' "$tmp_errors"
    fi
    rm -f "$tmp_errors"
  done
  rm -f "$AUDIT_TRACKED_SET"
  echo

  # 4. Untracked ORZ files
  echo "Незакоммиченные ORZ-файлы:"
  git -C "$ORZ_DIR" status --short . 2>/dev/null | grep '^??' || echo "  (нет)"
  echo

  # 5. Stale semaphores older than 7 days
  echo "Stale-семафоры старше 7 дней:"
  find "$SESSION_DIR" -name "*.open" -type f -mtime +7 2>/dev/null | while read -r f; do
    echo "  $(basename "$f")"
  done

  echo "=== Audit done ==="
  exit 0
fi

# --- RECOVER-ORPHANED (WP-484 Phase 49, contract designed 04.08 peer-session
# 2026-08-04-13-session-ttl-f47-draft, turn 1: Codex B4) ---
# The quarantine file is already an honest terminal record of where the session
# got stuck; renaming it back to `.open` would imitate a normal
# close that did not happen (explicitly forbidden in the Phase 49 record). recover-orphaned
# instead writes a separate ledger event and marks the file — the quarantine file itself
# stays on disk as is, we do not rewrite history.
if [ "$CMD" = "recover-orphaned" ]; then
  ORPHAN_ARG="${POSITIONAL[0]:-}"
  [ -z "$ORPHAN_ARG" ] && fail "recover-orphaned: missing path argument" 1
  case "$ORPHAN_ARG" in
    /*) ORPHAN_FILE="$ORPHAN_ARG" ;;
    *)  ORPHAN_FILE="$SESSION_DIR/$ORPHAN_ARG" ;;
  esac
  [ -f "$ORPHAN_FILE" ] || fail "recover-orphaned: файл не найден: $ORPHAN_FILE" 1
  # Post-consensus review (a one-off Codex verification request, 04.08): the command
  # accepted any path on disk with a suitable name — this does not weaken the Scope gate
  # (.recovered gives no commit rights), but it is an extra ability to rename files
  # outside the semaphore directory. We canonicalize and confine to $SESSION_DIR, reject
  # symlinks and a repeated call on an already recovered file.
  CANON_FILE=$(python3 -c "import os,sys; print(os.path.realpath(sys.argv[1]))" "$ORPHAN_FILE")
  CANON_DIR=$(python3 -c "import os,sys; print(os.path.realpath(sys.argv[1]))" "$SESSION_DIR")
  case "$CANON_FILE" in
    "$CANON_DIR"/*) : ;;
    *) fail "recover-orphaned: '$ORPHAN_FILE' вне каталога семафоров ($SESSION_DIR)" 1 ;;
  esac
  [ -L "$ORPHAN_FILE" ] && fail "recover-orphaned: '$ORPHAN_FILE' — символическая ссылка, не карантинный файл" 1
  case "$(basename "$CANON_FILE")" in
    *.recovered) fail "recover-orphaned: '$(basename "$CANON_FILE")' уже восстановлен" 1 ;;
    *.orphaned-*) : ;;
    *) fail "recover-orphaned: '$(basename "$CANON_FILE")' не похож на карантинный семафор (ожидается суффикс .orphaned-*)" 1 ;;
  esac
  REC_OPEN_KEY="${CANON_FILE%%.orphaned-*}"
  case "$REC_OPEN_KEY" in
    *.open) : ;;
    *) fail "recover-orphaned: не удалось восстановить canonical .open key" 1 ;;
  esac
  _ensure_session_transition_lock "$REC_OPEN_KEY" ""
  [ -f "$CANON_FILE" ] || fail "recover-orphaned: карантинный файл исчез под lock" 1
  ORPHAN_FILE="$CANON_FILE"
  grep -qE '^(agent|opened_at|session_id): ' "$ORPHAN_FILE" || \
    fail "recover-orphaned: '$(basename "$CANON_FILE")' не похож на семафор session-guard (нет полей agent:/opened_at:/session_id:)" 1

  REASON=$(basename "$ORPHAN_FILE" | sed -n 's/.*\.orphaned-//p')
  REC_WP=$(grep "^wp: " "$ORPHAN_FILE" | cut -d' ' -f2- || true)
  REC_SLUG=$(grep "^slug: " "$ORPHAN_FILE" | cut -d' ' -f2- || true)
  REC_SID=$(grep "^session_id: " "$ORPHAN_FILE" | cut -d' ' -f2- || echo unknown)
  REC_PATH=$(python3 -c "import os,sys; print(os.path.relpath(sys.argv[1], sys.argv[2]))" "$ORPHAN_FILE" "$IWE_ROOT")

  EVENT_JSON=$(python3 -c '
import json, sys
print(json.dumps({
    "original_path": sys.argv[1],
    "quarantine_reason": sys.argv[2],
    "wp": sys.argv[3] or "unknown",
    "slug": sys.argv[4] or "unknown",
    "session_id": sys.argv[5],
}))
' "$REC_PATH" "$REASON" "${REC_WP:-}" "${REC_SLUG:-}" "$REC_SID")

  # Terminal state is published first with no-clobber + directory fsync.
  # Ledger is a projection: its outage cannot roll terminal state back or
  # justify recreating the quarantine source on retry.
  _terminal_move_no_clobber "$ORPHAN_FILE" "${ORPHAN_FILE}.recovered" \
    || fail "recover-orphaned: destination .recovered уже принадлежит другому inode" 1
  if [ -f "$IWE_ROOT/$GOV_REPO/scripts/ledger-append.sh" ]; then
    bash "$IWE_ROOT/$GOV_REPO/scripts/ledger-append.sh" day "$(now_date)" \
      session_recovered_closed "$EVENT_JSON" session-guard >/dev/null 2>&1 \
      || echo "  ⚠️  ledger session_recovered_closed не записан (terminal state уже durable)" >&2
  else
    echo "  ⚠️  ledger-append.sh отсутствует (terminal state уже durable)" >&2
  fi

  echo "Recovered: $(basename "$ORPHAN_FILE") — файл помечен .recovered, session_recovered_closed записан в ledger ($REC_PATH, wp=${REC_WP:-unknown}, session_id=$REC_SID). Исходный карантинный файл НЕ возвращён в .open — это честная терминальная запись, не имитация штатного закрытия."
  exit 0
fi

# A registered directory covers everything under it (QUICKCLOSE-GAPS1 item 2, found
# live 04.08): a peer-conversation opens ONE session directory and then writes a
# dozen files into it as the run goes on. Before this, every one of those files
# needed its own note-file call right before the commit -- 13 calls for a single
# session, and the gate blocked whatever was forgotten, even though `open` had
# already claimed that exact directory. A directory entry is stored with a
# trailing slash, so it can never be confused with a file of the same name.
scope_has_path() {  # scope_has_path <semaphore> <repo-relative-path>
  local sem="$1" path="$2" entry
  while IFS= read -r entry; do
    [ -z "$entry" ] && continue
    [ "$entry" = "$path" ] && return 0
    case "$entry" in
      */) case "$path" in "$entry"*) return 0 ;; esac ;;
    esac
  done < <(sed -n 's/^file: //p' "$sem")
  return 1
}

# --- GIT PRE-COMMIT CHECK ---
if [ "$CMD" = "pre-commit-check" ]; then
  # WP-484 Phase 49: the right to allow commits expires by lease and is revoked from the WHOLE
  # set of the semaphore's files at once. A partial revocation (forbidding only new
  # `file:`) does not close the WP-507 hole: already listed paths would keep
  # letting through foreign edits made after the session had in effect
  # ended. Hence also the removal of the mtime bypass for an expired semaphore —
  # the older it is, the more extraneous files passed "by freshness".
  # The mechanism's boundary (deliberate, not an oversight): the expiry is checked once per
  # hook, so a commit started a moment before the lease expires will pass.
  # A re-check before exit does not close the window — between the end of the hook and
  # the write of the git object time passes anyway — but would look like
  # a guarantee of atomicity. With a 4-hour term, "expired by a fraction of a second" and
  # "valid" describe the same state of the session.
  ALL_OPEN=$(find "$SESSION_DIR" -name "*.open" -type f 2>/dev/null)
  ACTIVE=""
  EXPIRED=""
  for sem in $ALL_OPEN; do
    if lease_valid "$sem"; then
      ACTIVE="${ACTIVE}${sem}"$'\n'
    else
      EXPIRED="${EXPIRED}${sem}"$'\n'
    fi
  done
  ACTIVE="${ACTIVE%$'\n'}"
  EXPIRED="${EXPIRED%$'\n'}"

  if [ -z "$ACTIVE" ]; then
    if [ -n "$EXPIRED" ]; then
      echo "🚫 SESSION-GUARD: коммит заблокирован — у открытых сессий истёк срок полномочий." >&2
      echo "" >&2
      for sem in $EXPIRED; do
        sem_wp=$(grep "^wp: " "$sem" | cut -d' ' -f2- || echo "?")
        echo "  · $(basename "$sem") (WP: $sem_wp)" >&2
      done
      echo "" >&2
      echo "Сессия по-прежнему существует и закрывается штатно. Выбери:" >&2
      echo "  продлить:  bash {{WORKSPACE_DIR}}/scripts/session-guard.sh renew --wp WP-N" >&2
      echo "  закрыть:   bash {{WORKSPACE_DIR}}/scripts/session-guard.sh close --wp WP-N" >&2
      exit 4
    fi
    cat >&2 <<'EOF'
🚫 SESSION-GUARD: коммит заблокирован.

Сессия не открыта по протоколу. Перед работой с файлами:
  bash {{WORKSPACE_DIR}}/scripts/session-guard.sh open --wp WP-N --task "..."

Или, если это emergency-фикс без РП:
  GIT_OPTIONAL_LOCKS=0 git commit --no-verify -m "..."
EOF
    exit 4
  fi

  # Scope gate: every staged file must be touched in at least one active session.
  # Existing/new files: mtime > semaphore mtime.
  # Deleted files: path must be listed in at least one semaphore append-log.
  BLOCKED=0
  SEMAPHORE_MTIMES=()
  for sem in $ACTIVE; do
    SEMAPHORE_MTIMES+=("$(python3 -c "import sys,os; print(os.stat(sys.argv[2]).st_mtime_ns)" -- "$sem")")
  done

  while IFS= read -r line; do
    [ -z "$line" ] && continue
    status="${line%%$'\t'*}"
    f="${line##*$'\t'}"
    status_char="${status:0:1}"

    if [ "$status_char" = "D" ]; then
      # Deleted file: check append-log across all active semaphores
      FOUND=0
      for sem in $ACTIVE; do
        if scope_has_path "$sem" "$f"; then
          FOUND=1
          break
        fi
      done
      if [ "$FOUND" -eq 0 ]; then
        echo "🚫 BLOCK: $f удалён, но не числится в scope активных сессий" >&2
        BLOCKED=1
      fi
      continue
    fi

    if [ "$status_char" = "A" ] || [ "$status_char" = "R" ] || [ "$status_char" = "C" ]; then
      # New path (added/renamed/copied): no mtime bypass. A semaphore's mtime
      # is refreshed by every heartbeat, so a long-open session (bug-2026-07-07:
      # Kimi session open 42h) makes "mtime > semaphore" pass for ANY file any
      # OTHER agent happens to touch near commit time — mtime says nothing
      # about whether the file is actually this session's work. New paths must
      # be explicitly declared via note-file.
      FOUND=0
      for sem in $ACTIVE; do
        if scope_has_path "$sem" "$f"; then
          FOUND=1
          break
        fi
      done
      if [ "$FOUND" -eq 0 ]; then
        echo "🚫 BLOCK: $f — новый файл вне scope активных сессий (нужен note-file, mtime не засчитывается)" >&2
        BLOCKED=1
      fi
      continue
    fi

    # Modified existing (already-tracked) file: mtime > semaphore, or explicit
    # note-file append-log entry (needed for files edited before `open` was
    # called — e.g. peer-conversation-skill sessions whose own meta.yaml/
    # report.md already document the session).
    FILE_MTIME=$(python3 -c "import sys,os; print(os.stat(sys.argv[2]).st_mtime_ns)" -- "$f")
    PASS=0
    for sem_mtime in "${SEMAPHORE_MTIMES[@]}"; do
      if [ "$FILE_MTIME" -gt "$sem_mtime" ]; then
        PASS=1
        break
      fi
    done
    if [ "$PASS" -eq 0 ]; then
      for sem in $ACTIVE; do
        if scope_has_path "$sem" "$f"; then
          PASS=1
          break
        fi
      done
    fi
    if [ "$PASS" -eq 0 ]; then
      echo "🚫 BLOCK: $f не тронут в активных сессиях (mtime <= всех семафоров, нет в note-file)" >&2
      BLOCKED=1
    fi
  done < <(git -c core.quotepath=false diff --cached --name-status)

  if [ "$BLOCKED" -ne 0 ]; then
    echo "" >&2
    echo "Scope gate: staged-файлы вне текущих сессий." >&2
    echo "Если файл относится к сессии, добавь его вручную:" >&2
    echo "  bash {{WORKSPACE_DIR}}/scripts/session-guard.sh note-file <path>" >&2
    echo "Или убери из staged:" >&2
    echo "  git restore --staged <file>" >&2
    # Emit AR.216 warn to rule-engine session warn log
    _SESSION_ID="${CLAUDE_SESSION_ID:-default}"
    _WARN_LOG="$HOME/.claude/state/session-${_SESSION_ID}-warns.jsonl"
    mkdir -p "$(dirname "$_WARN_LOG")" 2>/dev/null || true
    printf '{"ts":"%s","event":"pre-commit","rule":"AR.216","verdict":"warn","reason":"Scope gate: staged files outside active session — use git add <specific-path>"}\n' \
      "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> "$_WARN_LOG" 2>/dev/null || true
    exit 6
  fi

  exit 0
fi


# --- FREEZE-CANONICAL (WP-485 Phase 14 / WP-520) ---
if [ "$CMD" = "freeze-canonical" ]; then
  FREEZE_PATH="${POSITIONAL[0]:-}"
  [ -z "$FREEZE_PATH" ] && fail "freeze-canonical: missing path argument" 1
  [ -d "$FREEZE_PATH" ] || fail "freeze-canonical: '$FREEZE_PATH' is not a directory" 1
  if [ -L "$FREEZE_PATH" ]; then
    fail "freeze-canonical: '$FREEZE_PATH' is a symlink — pass the resolved path" 1
  fi
  if [ "${FORCE_FLAG:-0}" != "1" ]; then
    LIVE=$(list_candidates "${AGENT:-${IWE_AGENT:-claude-code}}")
    if [ -n "$LIVE" ]; then
      echo "session-guard: freeze-canonical: agent has open semaphore(s) — close them first or pass --force:" >&2
      echo "$LIVE" >&2
      exit 1
    fi
  fi
  chflags -R uchg "$FREEZE_PATH" \
    || fail "freeze-canonical: chflags -R uchg failed on '$FREEZE_PATH'" 1
  echo "Frozen (chflags -R uchg): $FREEZE_PATH"
  exit 0
fi

if [ "$CMD" = "unfreeze-canonical" ]; then
  FREEZE_PATH="${POSITIONAL[0]:-}"
  [ -z "$FREEZE_PATH" ] && fail "unfreeze-canonical: missing path argument" 1
  fail "unfreeze-canonical больше не снимает chflags сама — пилот вручную: 'chflags -R nouchg $FREEZE_PATH'. Агент: request-unfreeze-canonical --reason \"...\"" 1
fi

if [ "$CMD" = "request-unfreeze-canonical" ]; then
  FREEZE_PATH="${POSITIONAL[0]:-}"
  [ -z "$FREEZE_PATH" ] && fail "request-unfreeze-canonical: missing path argument" 1
  [ -z "${UNFREEZE_REASON:-}" ] && fail "request-unfreeze-canonical: --reason обязателен" 1
  UNFREEZE_LOG="$IWE_ROOT/.iwe-runtime/unfreeze-requests.log"
  mkdir -p "$(dirname "$UNFREEZE_LOG")"
  NONCE=$(date +%s%N 2>/dev/null || date +%s)-$$
  {
    echo "---"
    echo "requested_at: $(now_iso)"
    echo "path: $FREEZE_PATH"
    echo "reason: $UNFREEZE_REASON"
    echo "agent: ${AGENT:-${IWE_AGENT:-unknown}}"
    echo "nonce: $NONCE"
    echo "---"
  } >> "$UNFREEZE_LOG"
  echo "Запрос на разморозку зарегистрирован (nonce: $NONCE)."
  echo "Причина: $UNFREEZE_REASON"
  echo ""
  echo "Разморозка — только вручную пилотом:"
  echo "  chflags -R nouchg $FREEZE_PATH"
  echo ""
  echo "Эта команда ничего не разморозила — только записала запрос в $UNFREEZE_LOG."
  exit 0
fi

fail "Unknown command: $CMD (use: open, close, audit, renew, heartbeat, note-file, recover-orphaned, pre-commit-check, freeze-canonical, unfreeze-canonical, request-unfreeze-canonical)"
