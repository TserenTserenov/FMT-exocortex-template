#!/bin/bash
# Session Open Gate (PreToolUse, WP-561, 16.10.2026)
#
# Problem it solves: session-guard.sh's own header claims "mechanical
# enforcement: git pre-commit hook checks for an active semaphore" — but the
# live .git/hooks/pre-commit only runs syntax checks, never session-guard.sh.
# A short/trivial session (explicitly exempt from the full WP Gate Ritual per
# CLAUDE.md §2.1 — "trivial question, fix ≤15 min") can escalate
# into an actual file edit and `git commit` with zero open semaphore at all:
# found live 16.10.2026, a question-only session committed+pushed a CLAUDE.md
# edit directly to the frozen canonical checkout with no session-guard.sh open
# anywhere in its lifetime — Quick Close then had nothing to close.
#
# What this gate does: the same proven git-commit detection this repo already
# uses (close-runner-gate.sh) — but checks for an open semaphore carrying both
# this session's harness_session_id AND a real `wp: WP-N` field. Missing →
# block, point at `session-guard.sh open --wp WP-N`; session-guard.sh's own
# freeze guard then tells the agent to use an isolated worktree, this gate
# does not re-implement that logic.
#
# Why `--wp` only, not any `--housekeeping` reason (pilot decision 16.10.2026,
# S-68 in STAGING.md): a free-text housekeeping reason isn't tracked anywhere
# as a real work product, so every edit must carry a real WP-N -- the one the
# work actually belongs to, or a new one per the WP Entry Filter (S-47).
#
# Sessions with no WP at all (pilot decision 29.10.2026, WP-7 Phase 274, option
# "entry without commits"): reading, research and reversible local checks need
# no semaphore, this gate stays silent until commit/push. A commit needs a
# session opened on a real WP. An umbrella tech-debt WP is fine only for work
# that really is tech debt, never as a stub for unbound work -- a convention
# this gate cannot check. There is deliberately no separate "read-only" mode:
# a session without a WP binding is that mode.
#
# Exception, added 21.10.2026 (community report: day/week/month close
# rejected outright, with no WP to bind to -- they are not a numbered work
# product by design). ALLOWED_HOUSEKEEPING_REASONS below is a CLOSED,
# platform-defined list, not an open door: S-68 forbids an arbitrary
# `--housekeeping <anything>` from standing in for a real WP (that is exactly
# what the first version of this fix got wrong -- it accepted any reason at
# all, reverting S-68 wholesale; caught by adversarial review before merge).
# These names are the operational protocols that open this binding
# themselves, from their own SKILL.md, not something a session can claim for
# an arbitrary unrelated commit. strategy-session (issue #1659): the weekly and
# monthly strategy session edits the week documents, which are no work product
# (memory/protocol-open.md, scale "Week"); its skill opens the binding in step 0,
# with an isolated copy when the canonical checkout is frozen.
ALLOWED_HOUSEKEEPING_REASONS='^(day-open|day-close|week-close|month-close|update-delivery|strategy-session)$'
# Scheduled runs of non-Claude agents, whole-value match: no trim, case-sensitive,
# so `sched-1 extra`, a trailing space or a tab do not pass (WP-7 Phase 274).
SCHED_HOUSEKEEPING_REASON='sched-[A-Za-z0-9._-]+'
#
# What this gate does NOT do: it does not require the semaphore to live in the
# repo being committed to — the semaphore directory is session-scoped, not
# repo-scoped, matching the rest of this hook family. It does not block
# `git commit` run as a subprocess of another tool (process-runner.py etc.) —
# PreToolUse only observes the top-level Bash tool call, same limitation
# close-runner-gate.sh documents for the same reason.
#
# PreToolUse hook contract (Claude Code):
# - Stdin: JSON {"tool_name", "tool_input", "session_id", ...}
# - Exit 0 = allow; exit 2 = block (stderr = the reason, shown to the LLM).

set -uo pipefail

# issue #1894: same workspace as session-guard.sh: the shared rule iwe_semaphore_root from
# this workspace's scripts/lib/common.sh (or the template clone's); without that library,
# IWE_WORKSPACE, then the workspace this hook is installed in (<workspace>/.claude/hooks),
# $HOME/IWE only as the last resort.
if [ -z "${IWE_ROOT:-}" ]; then
  _hook_ws=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." 2>/dev/null && pwd -P) || _hook_ws=""
  for _hook_lib in "$_hook_ws/scripts/lib/common.sh" "$_hook_ws/FMT-exocortex-template/scripts/lib/common.sh"; do
    [ -n "$_hook_ws" ] && [ -f "$_hook_lib" ] || continue
    IWE_ROOT=$(. "$_hook_lib" && iwe_semaphore_root 2>/dev/null) || IWE_ROOT=""
    [ -n "$IWE_ROOT" ] && break
  done
  if [ -z "$IWE_ROOT" ]; then
    if [ -n "${IWE_WORKSPACE:-}" ]; then
      IWE_ROOT="$IWE_WORKSPACE"
    elif [ -n "$_hook_ws" ] && { [ -d "$_hook_ws/.iwe-runtime" ] || [ -d "$_hook_ws/FMT-exocortex-template" ]; }; then
      IWE_ROOT="$_hook_ws"
    else
      IWE_ROOT="$HOME/IWE"
    fi
  fi
fi

INPUT=$(cat)
[ -z "$INPUT" ] && exit 0

TOOL_NAME=$(printf '%s' "$INPUT" | jq -r '.tool_name // empty' 2>/dev/null)
# Kimi names its shell tool "Shell" (~/.kimi/config.toml matcher); Claude uses "Bash".
case "$TOOL_NAME" in Bash|Shell) ;; *) exit 0 ;; esac

COMMAND=$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null)
[ -n "$COMMAND" ] || exit 0

AGENT="${IWE_AGENT:-claude-code}"
# WP-484 Phase 261: `claude` is an alias of `claude-code` (session-guard.sh normalizes it
# on open); normalized before the mode is chosen, so the alias is not agent-keyed.
[ "$AGENT" = claude ] && AGENT=claude-code
SESSION_ID=$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
NATIVE_SESSION_ID="$SESSION_ID"
# Same fallback as close-runner-gate.sh (bug-2026-08-31): payload .session_id
# has come back empty while CLAUDE_CODE_SESSION_ID was present and correct.
# Claude only: a Kimi process started from a Claude shell inherits the variable,
# and it names a Claude session that no kimi-*.open semaphore can carry.
if [ "$AGENT" = "claude-code" ] && [ -z "$SESSION_ID" ] && [ -n "${CLAUDE_CODE_SESSION_ID:-}" ]; then
  SESSION_ID="$CLAUDE_CODE_SESSION_ID"
fi
# Non-Claude agents (Kimi: tool "Shell", own payload id that no semaphore
# records) -> agent-keyed mode: any open semaphore of this agent counts, since
# the session that opened it cannot be told apart. WP-561 Phase 51 (27.10.2026) made
# this mode fail-open except for one proven incident shape; WP-7 Phase 274
# (29.10.2026, pilot decision) closes it: no WP-bound, allowed or scheduled
# semaphore of the agent -> block, the same rule as for Claude.
AGENT_KEYED=0
if [ "$AGENT" != "claude-code" ]; then
  AGENT_KEYED=1
  SESSION_ID="agent-keyed"
fi
# Claude without a usable session id (payload and CLAUDE_CODE_SESSION_ID both empty,
# or unsafe characters) cannot be matched to a semaphore: Claude Code always sends
# one, so this is a fault, not a legitimate path. Decided after commit detection and
# after the Git Bash skip below; earlier versions let such a commit through (Phase 275).
NO_SESSION_ID=0
case "$SESSION_ID" in
  ''|*[!A-Za-z0-9._-]*) NO_SESSION_ID=1; SESSION_ID="" ;;
esac
SESSION_ID_SAFE="$SESSION_ID"

# Same hardened git-commit/push detection as close-runner-gate.sh (Phase 74a) —
# reused verbatim, not reinvented, to inherit its evasion coverage.
NORMALIZED_COMMAND=$(printf '%s' "$COMMAND" | tr '\n' ';' | tr -s '[:space:]' ' ')
GIT_GLOBAL_FLAGS_RE='(-C [^ ]+|-c [^ ]+|--(git-dir|work-tree|namespace|exec-path)(=[^ ]+| [^ ]+)|--(literal-pathspecs|glob-pathspecs|noglob-pathspecs|icase-pathspecs|no-optional-locks|no-lazy-fetch|no-replace-objects|no-pager|paginate|bare)|-P)'
# The command word is matched without regard to case: on a case-insensitive file system (macOS,
# Windows) `GIT commit` and `Git commit` run the same git. The sub-command stays case-sensitive.
echo "$NORMALIZED_COMMAND" | grep -qE "(^|[;&|(]) *(([A-Za-z_][A-Za-z0-9_]*=[^ ]+ *)*)(command |builtin |exec )?[Gg][Ii][Tt]( $GIT_GLOBAL_FLAGS_RE)* (commit|push)( |$)" || exit 0

# The agent name goes into the semaphore globs below: `*` or `[...]` would match
# other agents' semaphores (a claude-code one with `wp:`) and let the commit
# through (WP-7 Phase 274). Checked after commit detection, so it blocks nothing else.
case "$AGENT" in
  *[!A-Za-z0-9._-]*)
    echo "[session-open-gate] IWE_AGENT='$AGENT' содержит недопустимые символы (разрешены A-Z a-z 0-9 . _ -) — git commit/push заблокирован. Исправьте IWE_AGENT." >&2
    exit 2 ;;
esac

SESSION_DIR="$IWE_ROOT/.iwe-runtime/sessions"
SCHED_LOG="$IWE_ROOT/.iwe-runtime/session-open-gate-sched.log"
# -x (whole-line match), not a bare -F substring search (close-runner-gate.sh
# ПП-74б/31.08 already hit this exact defect: a shorter session_id that is a
# prefix of a longer one would otherwise match it as a substring).
# Names that denote one agent, the same family as session-guard.sh _agent_family
# (WP-484 Phase 261): `claude` and `claude-code` are one agent, and older `open --agent
# claude` wrote claude-<id>.open with `agent: claude`. Change both places together.
AGENT_FAMILY="$AGENT"
SEM_GLOB="${AGENT}-*.open"
if [ "$AGENT" = claude-code ]; then
  AGENT_FAMILY="claude claude-code"
  SEM_GLOB="claude-*.open"
fi
if [ "$AGENT_KEYED" = 1 ]; then
  SEM_MATCHES=$(ls -d "$SESSION_DIR"/$SEM_GLOB 2>/dev/null)
elif [ "$NO_SESSION_ID" = 1 ]; then
  SEM_MATCHES=""
else
  SEM_MATCHES=$(grep -lxF "harness_session_id: $SESSION_ID" "$SESSION_DIR"/$SEM_GLOB 2>/dev/null)
fi

sem_owned() { # $1 = semaphore file -> 0 if its single `agent:` line names this agent's family
  local name
  [ "$(grep -c '^agent: ' "$1" 2>/dev/null)" = 1 ] || return 1
  for name in $AGENT_FAMILY; do
    grep -qxF "agent: $name" "$1" 2>/dev/null && return 0
  done
  return 1
}

# Semaphore files are named <agent>-<id>.open, so an agent name that is a prefix
# of another one (kimi / kimi-peer) globs foreign files too.
# The owner is the single `agent:` line, the same check session-guard.sh applies.
OWN_SEMS=()
while IFS= read -r sem_file; do
  [ -f "$sem_file" ] && [ ! -L "$sem_file" ] || continue
  sem_owned "$sem_file" || continue
  OWN_SEMS+=("$sem_file")
done <<< "$SEM_MATCHES"

sem_housekeeping_reason() { # $1 = semaphore file -> first housekeeping reason, verbatim
  grep -E '^housekeeping: ' "$1" 2>/dev/null | head -1 | cut -d' ' -f2-
}

sem_housekeeping_authorizes() { # $1 = semaphore file, $2 = allowed reason
  if [ "$AGENT" = kimi ] && { [ "$2" = day-open ] || [ "$2" = day-close ]; }; then
    case "$NATIVE_SESSION_ID" in ''|*[!A-Za-z0-9._-]*) return 1 ;; esac
    [ "$(grep -c '^harness_session_id: ' "$1" 2>/dev/null)" = 1 ] &&
      grep -qxF "harness_session_id: $NATIVE_SESSION_ID" "$1"
  else
    return 0
  fi
}

# ${arr[@]+...}: an empty array under `set -u` is an error in bash 3.2 (macOS /bin/bash).
for sem_file in ${OWN_SEMS[@]+"${OWN_SEMS[@]}"}; do
  grep -qE '^wp: *[^[:space:]]' "$sem_file" 2>/dev/null && exit 0
  HK_REASON=$(sem_housekeeping_reason "$sem_file")
  if [ -n "$HK_REASON" ] && printf '%s' "$HK_REASON" | grep -qE "$ALLOWED_HOUSEKEEPING_REASONS"; then
    sem_housekeeping_authorizes "$sem_file" "$HK_REASON" && exit 0
  fi
done

# Scheduled runs without a WP (`--housekeeping sched-<id>`, Kimi queue runner)
# are a launcher, not an agent's choice. The hook cannot tell a real queue id
# from a self-chosen `sched-research`: a self-certified loophole, accepted by
# the pilot; every pass is logged for the weekly review (docs/PLATFORM-COMPAT.md).
# Checked only after no WP-bound semaphore was found, so the log holds real sched passes.
if [ "$AGENT_KEYED" = 1 ]; then
  for sem_file in ${OWN_SEMS[@]+"${OWN_SEMS[@]}"}; do
    HK_REASON=$(sem_housekeeping_reason "$sem_file")
    printf '%s' "$HK_REASON" | grep -qxE "$SCHED_HOUSEKEEPING_REASON" || continue
    { mkdir -p "$(dirname "$SCHED_LOG")" && printf '%s agent=%s reason=%s\n' "$(command date -u +%Y-%m-%dT%H:%M:%SZ)" "$AGENT" "$HK_REASON" >> "$SCHED_LOG"; } 2>/dev/null \
      || echo "[session-open-gate] не удалось записать $SCHED_LOG — плановый запуск всё равно пропущен" >&2
    exit 0
  done
fi

# Personal local history outside the IWE folder (issue #1658). The gate protects the
# work products of IWE (governance, Pack, DS). A commit into a separate local git
# repository that lies wholly outside $IWE_ROOT and has no remote is not such a
# product: it needs no WP. The exemption is deliberately narrow, every condition
# must hold for EVERY commit/push in the command, any doubt keeps the gate on:
#  - the WHOLE command is one `git -C <dir> add|commit ...` or several joined by ` && `: no `;`, `|`,
#    other `&`, substitution, redirection, `export`/`env`/`cd`/function statements, one `-C` per
#    call, a literal path (no `$`, backticks, globs, quotes inside); a relative path is resolved
#    against the hook payload `cwd`;
#  - push is never exempt; `--git-dir`, `--work-tree`, `--namespace`, `-c` and
#    GIT_* assignments in the command are never exempt (they can retarget the repo);
#  - the repository top level AND its common git dir are disjoint from $IWE_ROOT
#    (neither inside it nor above it), so a worktree of an IWE repository placed
#    elsewhere is still guarded;
#  - the repository has no remote at all: a clone of a real project, which could be
#    pushed on, stays guarded.
# `cd <dir> && git commit` is not recognised (the payload cwd is the cwd before the
# command), so it stays blocked; the agent uses `git -C`.
local_outside_commit_only() {
  local cmd="$NORMALIZED_COMMAND" parts part kind args quoted dir top top_real common common_real root_real p n=0 cwd
  # The whole command must be a plain chain of `git -C <dir> add|commit ...` joined by ` && `
  # (rc.2 red team and code audit: the exemption used to judge only the matched fragment, so an
  # earlier `export GIT_DIR=...;`, a shell function named git, `cd <IWE repo> && git -C . commit`
  # or a tail such as `env git commit` retargeted or hid a commit). Any other statement,
  # separator, substitution, redirection or retargeting name keeps the gate on.
  [[ "$cmd" =~ (GIT_[A-Za-z_]+|--git-dir|--work-tree|--namespace) ]] && return 1
  [[ "$cmd" == *';'* || "$cmd" == *'|'* || "$cmd" == *'`'* || "$cmd" == *'$'* || "$cmd" == *'('* \
     || "$cmd" == *')'* || "$cmd" == *'<'* || "$cmd" == *'>'* || "$cmd" == *'\'* ]] && return 1
  parts=${cmd// \&\& /$'\n'}
  [[ "$parts" == *'&'* ]] && return 1
  root_real=$(cd "$IWE_ROOT" 2>/dev/null && pwd -P) || return 1
  while IFS= read -r part; do
    part=${part# }; part=${part% }
    [[ "$part" =~ ^git\ -C\ ([^[:space:]]+)\ (add|commit)([[:space:]].*)?$ ]] || return 1
    dir=${BASH_REMATCH[1]}; kind=${BASH_REMATCH[2]}; args=${BASH_REMATCH[3]:-}
    [[ "$args" =~ (^|[[:space:]])-[Cc]([[:space:]]|$) ]] && return 1
    # add is never gated and the commit below is checked on its own
    [ "$kind" = commit ] || continue
    n=$((n + 1))
    # a path may carry one pair of surrounding quotes and no other quote character; the shell
    # does not expand `~` inside quotes, so a quoted tilde path is a literal relative path
    quoted=0
    case "$dir" in
      \"*\") dir=${dir#\"}; dir=${dir%\"}; quoted=1 ;;
      \'*\') dir=${dir#\'}; dir=${dir%\'}; quoted=1 ;;
    esac
    case "$dir" in
      *'"'*|*"'"*|*'*'*|*'?'*|*'['*|'') return 1 ;;
      '~'*) [ "$quoted" = 0 ] && [[ "$dir" == '~/'* ]] || return 1; dir="$HOME/${dir#\~/}" ;;
      /*) ;;
      *)
        cwd=$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null)
        case "$cwd" in /*) dir="$cwd/$dir" ;; *) return 1 ;; esac
        ;;
    esac
    top=$(env -u GIT_DIR -u GIT_WORK_TREE git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || return 1
    common=$(env -u GIT_DIR -u GIT_WORK_TREE git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
    top_real=$(cd "$top" 2>/dev/null && pwd -P) || return 1
    common_real=$(cd "$common" 2>/dev/null && pwd -P) || return 1
    for p in "$top_real" "$common_real"; do
      case "$p/" in "$root_real"/*) return 1 ;; esac
      case "$root_real/" in "$p"/*) return 1 ;; esac
    done
    [ -z "$(env -u GIT_DIR -u GIT_WORK_TREE git -C "$dir" remote 2>/dev/null)" ] || return 1
  done <<< "$parts"
  [ "$n" -gt 0 ]
}
if local_outside_commit_only; then
  exit 0
fi

# Opt-in skip for Windows / Git Bash (WP-7 Phase 271, issue #1281). session-guard.sh
# cannot open a `--wp` semaphore there (no fcntl), so without a way out every
# commit is blocked although PLATFORM-COMPAT.md calls Git Bash "best-effort".
# The gate stays mandatory by default: the skip needs an explicit, dated key in
# $IWE_ROOT/params.yaml, works only where bash reports OSTYPE msys/cygwin, and
# every use is announced on stderr and logged. Any doubt (missing/duplicate/garbled
# key, impossible date, date in the past or more than 30 days ahead) keeps the gate on.
#   session_open_gate_skip_until: 2026-11-05   # optional trailing comment
# Platform is read from $OSTYPE, not from `uname`: uname is looked up through PATH,
# which holds user-writable directories, so a fake `uname` would turn the skip on
# under Linux/macOS with one command (found by the cold review of Phase 271).
# Residual risks, accepted in the peer session (Kimi dissented on the first):
# (1) an agent that can write params.yaml can set or renew the key itself;
# (2) an `env` entry in settings.local.json can set OSTYPE for the next session.
# Visibility (warning with the end date, log) is the only control, see
# docs/PLATFORM-COMPAT.md.
SKIP_MAX_DAYS=30
SKIP_LOG="$IWE_ROOT/.iwe-runtime/session-open-gate-skip.log"

gate_day_num() { # $1 = offset in days from today -> YYYYMMDD; empty on failure
  local ts
  # printf %(..)T needs bash >= 4.2 (Git Bash has it); older bash falls back to date
  if ts=$(printf '%(%s)T' -1 2>/dev/null) && [ -n "$ts" ]; then
    printf '%(%Y%m%d)T' $((ts + $1 * 86400))
    return
  fi
  command date -d "$1 days" +%Y%m%d 2>/dev/null || command date -v+"$1"d +%Y%m%d 2>/dev/null
}

gate_is_calendar_date() { # $1 = YYYY-MM-DD, already shape-checked
  local y=${1:0:4} m=$((10#${1:5:2})) d=$((10#${1:8:2})) dim
  dim=(0 31 28 31 30 31 30 31 31 30 31 30 31)
  if [ $((10#$y % 4)) = 0 ] && { [ $((10#$y % 100)) != 0 ] || [ $((10#$y % 400)) = 0 ]; }; then dim[2]=29; fi
  [ "$m" -ge 1 ] && [ "$m" -le 12 ] && [ "$d" -ge 1 ] && [ "$d" -le "${dim[$m]}" ]
}

gate_skip_check() { # prints the end date and returns 0 only when the skip is valid today
  local params lines val today_num val_num max_num
  params="$IWE_ROOT/params.yaml"
  [ -f "$params" ] || return 1
  lines=$(tr -d '\r' < "$params" | grep -E '^session_open_gate_skip_until:')
  [ -n "$lines" ] || return 1
  case "${OSTYPE:-}" in
    msys*|cygwin*) ;;
    *) echo "[session-open-gate] session_open_gate_skip_until в params.yaml не действует на этой платформе (${OSTYPE:-?}): пропуск только для Git Bash" >&2; return 1 ;;
  esac
  [ "$(printf '%s\n' "$lines" | wc -l | tr -d ' ')" = 1 ] || { echo "[session-open-gate] ключ session_open_gate_skip_until повторён — пропуск не действует" >&2; return 1; }
  printf '%s' "$lines" | grep -qE '^session_open_gate_skip_until:[[:space:]]+[0-9]{4}-[0-9]{2}-[0-9]{2}([[:space:]]+#.*|[[:space:]]*)$' \
    || { echo "[session-open-gate] ключ session_open_gate_skip_until записан не как ГГГГ-ММ-ДД — пропуск не действует" >&2; return 1; }
  val=$(printf '%s' "$lines" | sed -E 's/^session_open_gate_skip_until:[[:space:]]+([0-9]{4}-[0-9]{2}-[0-9]{2}).*$/\1/')
  gate_is_calendar_date "$val" || { echo "[session-open-gate] session_open_gate_skip_until=$val не календарная дата — пропуск не действует" >&2; return 1; }
  today_num=$(gate_day_num 0)
  max_num=$(gate_day_num "$SKIP_MAX_DAYS")
  val_num="${val//-/}"
  case "$today_num$max_num" in *[!0-9]*|'') return 1 ;; esac
  if [ "${#today_num}" != 8 ] || [ "${#max_num}" != 8 ]; then return 1; fi
  if [ "$val_num" -lt "$today_num" ]; then echo "[session-open-gate] срок session_open_gate_skip_until=$val истёк — гейт снова обязателен" >&2; return 1; fi
  if [ "$val_num" -gt "$max_num" ]; then echo "[session-open-gate] session_open_gate_skip_until=$val дальше $SKIP_MAX_DAYS дней — пропуск не действует" >&2; return 1; fi
  printf '%s' "$val"
}

if SKIP_UNTIL=$(gate_skip_check); then
  echo "[session-open-gate] ВНИМАНИЕ: проверка сессии отключена по params.yaml (session_open_gate_skip_until=$SKIP_UNTIL), git commit/push пропущен без семафора. Ключ ставит человек; если ты его не ставил, удали строку. Сверяй params.yaml и .iwe-runtime/session-open-gate-skip.log." >&2
  # Best-effort audit: a failed write must not change the decision.
  # uname_s comes from the default system PATH (command -p), not from the user's PATH
  # or from $OSTYPE: an `env` entry can fake OSTYPE, so the logged ostype alone proves
  # nothing; ostype=msys next to uname_s=Linux shows the faked platform.
  GATE_UNAME_S=$(command -p uname -s 2>/dev/null) || GATE_UNAME_S=UNKNOWN
  { mkdir -p "$(dirname "$SKIP_LOG")" && printf '%s agent=%s until=%s ostype=%s uname_s=%s\n' "$(command date -u +%Y-%m-%dT%H:%M:%SZ)" "$AGENT" "$SKIP_UNTIL" "${OSTYPE:-?}" "${GATE_UNAME_S:-UNKNOWN}" >> "$SKIP_LOG"; } 2>/dev/null \
    || echo "[session-open-gate] не удалось записать $SKIP_LOG — пропуск всё равно действует" >&2
  exit 0
fi

if [ "$NO_SESSION_ID" = 1 ]; then
  echo "[session-open-gate] Claude без пригодного идентификатора сессии (session_id в запросе хука пуст или содержит символы вне A-Za-z0-9._-, а при пустом нет и CLAUDE_CODE_SESSION_ID): семафор этой беседы найти нельзя — git commit/push заблокирован. Это сбой окружения, а не обычный путь; перезапустите сессию Claude Code или откройте сессию на РП и повторите в ней." >&2
  exit 2
fi

if [ "$AGENT_KEYED" = 1 ]; then
  echo "[session-open-gate] agent=$AGENT no open ${SESSION_DIR}/${SEM_GLOB} semaphore with exactly one matching agent: line and a wp:, an allowed housekeeping or a sched-<id> reason — blocking direct git commit/push" >&2
else
  echo "[session-open-gate] session=$SESSION_ID_SAFE no semaphore with both harness_session_id: $SESSION_ID and a wp: field or an allowed housekeeping reason (${SESSION_DIR}/${SEM_GLOB}) — blocking direct git commit/push" >&2
fi
echo "[session-open-gate] Личный репозиторий вне папки IWE и без remote сохраняется без сессии только простой командой: git -C <абсолютный путь> commit -m \"одна строка\" (при необходимости git -C <путь> add … && git -C <путь> commit …); цепочки с ;, |, подстановками, переносами и многострочные сообщения этим исключением не покрываются." >&2

cat >&2 <<EOF
🚫 Session Open Gate (WP-561/S-68): прямой git commit/push без привязки к РП заблокирован.

Сессия без РП работает только на чтение: читать, исследовать и проверять
локально можно, коммитить и пушить нельзя (WP-7 Ф274). Чтобы закоммитить,
откройте сессию на РП, к которому относится работа:

  bash "\${IWE_SCRIPTS:-\$HOME/IWE/scripts}/session-guard.sh" open --wp WP-N --task "..." --agent ${AGENT}

WP-N — РП, который уже обсуждался в этой сессии, или новый РП по фильтру
входа (S-47). Зонтичный РП техдолга — только для работы, которая и есть
техдолг, не как заглушка для работы без своего РП.

Исключения без своего номера: закрытый список операционных протоколов
(day-open, day-close, week-close, month-close, update-delivery,
strategy-session) — их SKILL.md открывают open --housekeeping REASON сами
(сессия стратегирования при заморозке — с --isolate) — и плановые запуски не-Claude
агентов (housekeeping sched-<id>, каждый пропуск пишется в журнал).

Канонический чекаут может быть заморожен (WP-520/WP-484) — session-guard.sh в
этом случае сам укажет, как перейти в изолированную копию (EnterWorktree /
git worktree add); следовать этой инструкции, не обходить её другим путём.
EOF
# issue #1411: on Git Bash `open --wp` itself is refused (issue #1359), so the
# advice above is a dead end there; point to what does work on this platform.
case "${OSTYPE:-}" in
  msys*|cygwin*)
    cat >&2 <<'GITBASH'

Git Bash (Windows): open --wp здесь недоступен, работает только упрощённый
режим (open/close --housekeeping, note-file). Варианты:
  - коммит обновления шаблона: open --housekeeping update-delivery, затем
    close --housekeeping update-delivery;
  - временно снять проверку: человек ставит в params.yaml строку
    session_open_gate_skip_until: ГГГГ-ММ-ДД (не дальше 30 дней,
    см. params.yaml.example и docs/PLATFORM-COMPAT.md);
  - полноценный режим: WSL2.
GITBASH
    ;;
esac
exit 2
