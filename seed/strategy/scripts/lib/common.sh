#!/usr/bin/env bash
# SNAPSHOT — synced manually via script-promote.sh from FMT-exocortex-template/scripts/. Do not edit here directly.
# routing: library  deterministic=true
# lib/common.sh — shared shell helpers for IWE template scripts.
# Source, don't execute: `source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"`
#
# WP-5 Ubuntu-portability audit (2026-07-22, fact #5): 132 scripts, no shared
# library — IWE workspace root was resolved 5 different ways (IWE_WORKSPACE/
# IWE_ROOT/IWE_ROOT_ARG env vars, in varying precedence), governance-repo
# default duplicated with 4 variable names, and Telegram notification existed
# in 3 incompatible conventions (jq-built JSON vs hand-escaped, TG_TOKEN vs
# TELEGRAM_BOT_TOKEN directly) — some alert paths silently dropped messages
# because a caller used a convention no other caller tested. Pilot migration
# (this file) covers day-open-pipeline.sh + day-open-preflight.sh; the other
# ~40 call sites are backlog (WP-5 P4), not blind-swept in one pass.

# iwe_env_get FILE KEY — safely reads a single KEY=VALUE without source/eval.
# Only shell-like lines with a simple key are supported; outer quotes
# are stripped, commands and substitutions are never executed.
iwe_env_get() {
  local file="${1:-}" key="${2:-}" line value
  [ -f "$file" ] || return 1
  case "$key" in *[!A-Za-z0-9_]*|'') return 2 ;; esac
  line=$(grep -E "^[[:space:]]*${key}=" "$file" 2>/dev/null | head -1) || return 1
  [ -n "$line" ] || return 1
  value=${line#*=}
  value=${value#"${value%%[![:space:]]*}"}
  value=${value%"${value##*[![:space:]]}"}
  case "$value" in
    \"*\") value=${value#\"}; value=${value%\"} ;;
    \'*\') value=${value#\'}; value=${value%\'} ;;
  esac
  printf '%s\n' "$value"
}

# iwe_resolve_root [EXPLICIT] — canonical $IWE workspace root.
# Precedence: explicit arg > IWE_WORKSPACE > IWE_ROOT > workspace .exocortex.env
# > root derived from this installed library. No $HOME/IWE guess: a wrong root
# must fail loudly instead of letting a script succeed against another install.
# (IWE_ROOT_ARG, a third variant seen in some scripts, is intentionally NOT
# consulted here — callers that need a positional-arg override should pass
# it as EXPLICIT instead of adding a 4th env var to this precedence chain.)
#
# The library is installed at two depths. Three levels up is the root for
# <root>/FMT-exocortex-template/scripts/lib and <root>/<governance>/scripts/lib.
# Two levels up is the root for the workspace copy <root>/scripts/lib; there
# three levels up is the root's parent, which may carry its own .iwe-runtime
# and .exocortex.env (issue #1431). The two-level candidate is accepted only by
# the strict FMT-exocortex-template/ marker and never reads .exocortex.env: in
# the template layout that candidate is the template checkout, whose own
# .exocortex.env must not override the workspace root.
iwe_resolve_root() {
  local explicit="${1:-}" library_root configured
  [ -n "$explicit" ] && { printf '%s\n' "$explicit"; return 0; }
  [ -n "${IWE_WORKSPACE:-}" ] && { printf '%s\n' "$IWE_WORKSPACE"; return 0; }
  [ -n "${IWE_ROOT:-}" ] && { printf '%s\n' "$IWE_ROOT"; return 0; }

  # Both candidates climb the logical path the library was sourced from: a
  # physical lib/ first would move them when lib/ itself is a symlink.
  library_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." 2>/dev/null && pwd -P) || return 1
  if [ -d "$library_root/FMT-exocortex-template" ]; then
    printf '%s\n' "$library_root"
    return 0
  fi

  library_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." 2>/dev/null && pwd -P) || return 1
  if [ -f "$library_root/.exocortex.env" ]; then
    configured=$(iwe_env_get "$library_root/.exocortex.env" WORKSPACE_DIR 2>/dev/null || true)
    if [ -n "$configured" ] && [ -d "$configured" ]; then
      printf '%s\n' "$configured"
      return 0
    fi
  fi
  if [ -d "$library_root/FMT-exocortex-template" ] || [ -d "$library_root/.iwe-runtime" ]; then
    printf '%s\n' "$library_root"
    return 0
  fi
  echo "iwe_resolve_root: cannot determine workspace root; pass an explicit path or set IWE_WORKSPACE/IWE_ROOT" >&2
  return 1
}

# iwe_sha256 — sha256 of stdin, printed alone (no filename column).
# GNU-first (sha256sum, coreutils — on every Linux, absent on macOS by
# default) then shasum -a 256 (macOS default, also present on Linux only if
# perl's Digest::SHA happens to be installed — WP-5 Ubuntu-audit fact #4:
# 3 callers used bare `shasum -a 256` with no fallback, so a minimal Ubuntu
# install without it silently broke dedup/hash checks depending on it).
# lessons_stat_f_gnu_bsd_fallback_order.md: GNU-first is deliberate — the
# reverse order previously broke Linux checks the same way for `stat -f/-c`.
iwe_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | awk '{print $1}'
  else
    shasum -a 256 | awk '{print $1}'
  fi
}

# iwe_md5 — md5 of stdin, printed alone (no filename column). Same GNU-first
# rationale as iwe_sha256 (issue #1108): md5sum is coreutils (every Linux,
# absent on macOS by default); BSD `md5` with no file argument reads stdin
# and already prints just the bare hex digest (verified: no "MD5(-)=" prefix
# the way `md5 -p`/named-file invocations add one), so it needs no awk/cut.
iwe_md5() {
  if command -v md5sum >/dev/null 2>&1; then
    md5sum | awk '{print $1}'
  else
    md5
  fi
}

# iwe_semaphore_root — workspace root for session marks and runtime state (issue #1894).
# The guard and every reader of its marks must agree on the workspace the session runs
# in, which is not always the install the calling script belongs to: skills call the
# guard as ${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh, so with the variables
# unset the script of another install in $HOME/IWE can run for a session elsewhere.
# Order: IWE_ROOT (a caller that sets it sees no change), IWE_WORKSPACE, the nearest
# directory at or above the working directory that holds .iwe-runtime or
# FMT-exocortex-template, then iwe_resolve_root (.exocortex.env, the layout of this
# library), $HOME/IWE last. The two guessed steps accept only a directory inside $HOME
# (not $HOME itself): a run with a substituted HOME (tests) keeps writing under that
# HOME, as before, and a workspace outside $HOME is named by IWE_WORKSPACE.
iwe_semaphore_root() {
  [ -n "${IWE_ROOT:-}" ] && { printf '%s\n' "$IWE_ROOT"; return 0; }
  [ -n "${IWE_WORKSPACE:-}" ] && { printf '%s\n' "$IWE_WORKSPACE"; return 0; }
  local home_real dir guess
  home_real=$(cd "$HOME" 2>/dev/null && pwd -P) || home_real=""
  if [ -n "$home_real" ]; then
    dir=$(pwd -P 2>/dev/null) || dir=""
    while [ -n "$dir" ] && [ "$dir" != / ] && [ "$dir" != "$home_real" ]; do
      if [ -d "$dir/.iwe-runtime" ] || [ -d "$dir/FMT-exocortex-template" ]; then
        case "$dir/" in "$home_real"/?*) printf '%s\n' "$dir"; return 0 ;; esac
      fi
      dir=$(dirname "$dir")
    done
    guess=$(iwe_resolve_root 2>/dev/null) || guess=""
    # cd "" succeeds and stays put: an empty guess must not become the working directory.
    [ -n "$guess" ] && guess=$(cd "$guess" 2>/dev/null && pwd -P) || guess=""
    case "$guess/" in "$home_real"/?*) printf '%s\n' "$guess"; return 0 ;; esac
  fi
  printf '%s\n' "$HOME/IWE"
}

# iwe_file_mtime_date FILE — date YYYY-MM-DD without mixing the stdout of two
# incompatible stat implementations. GNU and BSD branches are chosen explicitly (#300).
iwe_file_mtime_date() {
  local file="$1" epoch
  if stat --version >/dev/null 2>&1; then
    epoch=$(stat -c %Y "$file") || return 1
    date -d "@$epoch" +%Y-%m-%d
  else
    epoch=$(stat -f %m "$file") || return 1
    date -r "$epoch" +%Y-%m-%d
  fi
}

# iwe_resolve_governance_repo [EXPLICIT] — canonical governance-repo name.
iwe_resolve_governance_repo() {
  echo "${1:-${IWE_GOVERNANCE_REPO:-DS-strategy}}"
}

# iwe_sessions_dir [GOVERNANCE_WORKTREE] — root of session logs (issues #545, #1256).
# The same contract as the writer (session-guard.sh resolve_orz_sessions_dir,
# port of WP-526 Phase 2): the writer switches to MC-sessions after migration, and
# readers hard-wired to the legacy path lost the carry-over from yesterday on a
# migrated install — and «not found» was indistinguishable from «nothing to
# find».
#   1. IWE_SESSIONS_ROOT is set explicitly → it; the directory must exist, otherwise
#      return 1 (an explicit override is a deliberate choice, a silent bypass would hide
#      a real misconfiguration; the WARN/skip decision is the reader's).
#   2. $IWE_ROOT/MC-sessions exists → it (migrated install).
#   3. Otherwise — legacy <GOVERNANCE_WORKTREE>/sessions, if the active working
#      copy is passed as an argument (an absolute path, verified by the caller).
#      Without an argument $IWE_ROOT/<governance-repo>/sessions is kept. Repository name:
#      GOVERNANCE_REPO (the senior override, day-close.sh semantics) >
#      IWE_GOVERNANCE_REPO > DS-strategy.
# Unlike the writer resolver — without side effects: creates nothing
# and does not fail, git validity is not required (files are enough for the reader).
iwe_sessions_dir() {
  local root="${IWE_ROOT:-${IWE_WORKSPACE:-}}"
  if [ -n "${IWE_SESSIONS_ROOT:-}" ]; then
    [ -d "$IWE_SESSIONS_ROOT" ] || return 1
    printf '%s\n' "$IWE_SESSIONS_ROOT"
    return 0
  fi
  # An empty root (neither IWE_ROOT nor IWE_WORKSPACE) — the same honest error as for a
  # broken explicit override: otherwise the function would return a path from the filesystem
  # root, read as valid.
  [ -n "$root" ] || return 1
  if [ -d "$root/MC-sessions" ]; then
    printf '%s\n' "$root/MC-sessions"
    return 0
  fi
  if [ -n "${1:-}" ]; then
    printf '%s\n' "${1%/}/sessions"
    return 0
  fi
  printf '%s\n' "$root/$(iwe_resolve_governance_repo "${GOVERNANCE_REPO:-}")/sessions"
}

# iwe_scheduler_active — is any IWE role scheduler (strategist/synchronizer/
# extractor) registered AND active with the launcher this OS actually uses?
# Returns 0 (active) / 1 (not active).
#
# WP-5 Ubuntu-audit fact #4: day-open-scaffold.sh checked `launchctl list`
# unconditionally — on Linux launchctl doesn't exist, so the check silently
# saw empty output and reported the scheduler as down (🔴) every single day
# even when the equivalent systemd --user timer was running fine. Two
# independent call sites had ALSO drifted from each other on macOS (one used
# the current per-role launchd labels post-issue-#261, the other still used
# the pre-#261 legacy iwe.scheduler/iwe.feedback labels that don't match any
# plist actually shipped) — this is now the single source of truth for both.
#
# issue #314 (third recurrence of the same class after #261/#292): the
# template ships no launcher-detection branch for cron, so a WSL install
# where the pilot hand-rolls a crontab entry (no launchd, no systemd --user
# timers there) always fell through to `return 1` → daily false Mode A +
# auto-incident even though the scheduler ran fine. Two independent signals
# added: (1) crontab, the launcher WSL installs actually use; (2) a generic
# evidence fallback — a scheduler log written in the last 2 days under
# ~/logs/synchronizer/, regardless of which launcher wrote it — so the next
# unenumerated launch mechanism doesn't reopen this same bug class again.
#
# issue #347 (fourth recurrence, this time not in detection but in interpretation):
# a plain boolean collapsed three very different situations into "not active" —
# never installed here, installed but stopped, and "the launcher query itself
# failed so nothing can be concluded". Callers painted all three red and opened a
# fresh incident file every morning on an install where the scheduler had simply
# never been deployed. iwe_scheduler_state() below reports which of the four it is;
# iwe_scheduler_active() stays as the boolean wrapper for callers that only ask
# "is it running right now".

# iwe_scheduler_deployment_evidence — did anyone ever install a scheduler here?
# Deployment artefacts outlive the scheduler being stopped, so their absence is
# what separates "never installed" from "installed and broken".
iwe_scheduler_deployment_evidence() {
  # find, not `ls A B C`: ls exits non-zero when ANY of the three globs matches
  # nothing, and roles install independently (synchronizer ships only
  # com.exocortex.scheduler.plist, extractor only its own). A partial install would
  # therefore read as "no evidence" and a real outage would silently downgrade to
  # not_deployed — disabling the very detection this function exists for.
  find "$HOME/Library/LaunchAgents" -maxdepth 1 \
    \( -name 'com.exocortex.*.plist' -o -name 'com.strategist.*.plist' -o -name 'com.extractor.*.plist' \) \
    2>/dev/null | grep -q . && return 0
  find "$HOME/.config/systemd/user" -maxdepth 1 -name 'iwe-*.timer' 2>/dev/null | grep -q . && return 0
  if command -v crontab >/dev/null 2>&1 \
    && crontab -l 2>/dev/null | grep -qE "scheduler\.sh|iwe-(exocortex-scheduler|strategist|extractor)"; then
    return 0
  fi
  # Any historical log, at any age — proof the scheduler ran here at least once.
  find "$HOME/logs/synchronizer" -maxdepth 1 -iname "*scheduler*.log" 2>/dev/null | grep -q . && return 0
  return 1
}

# iwe_scheduler_state — prints exactly one of:
#   active            — a unit is registered and live with this OS's launcher
#   deployed_inactive — artefacts exist, nothing live right now (a real outage)
#   not_deployed      — no unit, no crontab entry, no log history: never installed here
#   unknown           — a launcher is present but its query failed, so nothing is provable
iwe_scheduler_state() {
  local probe_failed=false launcher_out

  if command -v launchctl >/dev/null 2>&1; then
    if launcher_out=$(launchctl list 2>/dev/null); then
      printf '%s\n' "$launcher_out" \
        | grep -qE "com\.(exocortex\.scheduler|strategist\.morning|strategist\.weekreview|extractor\.inbox-check)" \
        && { echo active; return 0; }
    else
      probe_failed=true
    fi
  fi

  if command -v systemctl >/dev/null 2>&1; then
    # No --all: list-timers without it already restricts to loaded+active units.
    # --all would also match a disabled/stopped timer, reporting a dead scheduler
    # as 🟢. A failing call here is common and meaningful: inside WSL or a container
    # without a user session bus, `systemctl --user` errors out rather than
    # reporting "no timers" — that is `unknown`, not "not deployed".
    if launcher_out=$(systemctl --user list-timers --no-legend 2>/dev/null); then
      printf '%s\n' "$launcher_out" \
        | grep -qE "iwe-(exocortex-scheduler|strategist-morning|strategist-weekreview|extractor-inbox-check)\.timer" \
        && { echo active; return 0; }
    else
      probe_failed=true
    fi
  fi

  # `crontab -l` exits non-zero for the ordinary "no crontab for this user" case as
  # well as for a real failure, so a non-zero status here is not evidence of either.
  if command -v crontab >/dev/null 2>&1 \
    && crontab -l 2>/dev/null | grep -qE "scheduler\.sh|iwe-(exocortex-scheduler|strategist|extractor)"; then
    echo active
    return 0
  fi

  # Generic evidence fallback (issue #314): a scheduler log written in the last two
  # days counts as live regardless of which launcher wrote it.
  if find "$HOME/logs/synchronizer" -maxdepth 1 -iname "*scheduler*.log" -mtime -2 2>/dev/null | grep -q .; then
    echo active
    return 0
  fi

  # `unknown` is checked BEFORE deployment evidence, not after: on WSL the timer files
  # sit in ~/.config/systemd/user/ while `systemctl --user` cannot answer at all. With
  # the checks the other way round that host reads as deployed_inactive → red Mode A +
  # a fresh incident every morning, which is exactly the false alarm this split exists
  # to remove. A failed probe means "not provable", and that outranks any artefact.
  if [ "$probe_failed" = true ]; then
    echo unknown
    return 0
  fi

  if iwe_scheduler_deployment_evidence; then
    echo deployed_inactive
    return 0
  fi

  echo not_deployed
}

# Boolean wrapper: true only for `active`. Kept for callers that genuinely need a
# yes/no answer (day-open-smoke.sh); anything that reports status to a human should
# use iwe_scheduler_state() so "not deployed" and "cannot tell" stay distinguishable.
iwe_scheduler_active() {
  [ "$(iwe_scheduler_state)" = "active" ]
}

# tg_notify MESSAGE — best-effort Telegram alert via TELEGRAM_BOT_TOKEN/
# TELEGRAM_CHAT_ID. No-op, not an error, when either is unset — most callers
# run in contexts (CI, smoke-tests, fresh installs) that never configure them.
# jq-built payload (not hand-escaped JSON) so a message containing a quote or
# newline can't produce malformed JSON that silently drops the alert.
tg_notify() {
  local msg="$1"
  if [ -n "${TELEGRAM_BOT_TOKEN:-}" ] && [ -n "${TELEGRAM_CHAT_ID:-}" ]; then
    local payload
    payload=$(jq -n --arg chat "$TELEGRAM_CHAT_ID" --arg text "$msg" \
      '{chat_id: $chat, text: $text, parse_mode: "Markdown"}')
    curl -s -X POST "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
      -H "Content-Type: application/json" -d "$payload" > /dev/null
  fi
}

# iwe_safe_pull [-C REPO] — git pull --rebase that refuses to silently DROP a
# local commit whose patch is already upstream under a different hash (the
# case a plain `git rebase` mishandles: same change, different SHA, dropped
# without warning). Returns non-zero instead of exiting the calling script —
# callers keep their own `|| abort "..."` / cleanup-trap flow.
#
# Folded in from the formerly-standalone scripts/safe-pull.sh (found with
# zero callers in the same audit, fact #5) rather than deleted: this exact
# failure mode is a live, open risk this pilot's own sessions hit twice on
# 2026-07-23 (see feedback_parallel_agents_shared_workdir_git_race.md), and
# several callers were still doing a naive `git pull --rebase`.
#
# Scope: fast-forward and "only local ahead" cases are handled fully. A true
# two-sided divergence with NO same-patch collision rebases automatically
# (no tty/confirmation gate — day-open-pipeline.sh runs unattended from two
# machines by design, and gating on tty would turn every ordinary divergence
# into a hard pipeline failure; the git-cherry pre-check above IS the safety
# gate, not a human glancing at the output). A collision (the actual unsafe
# case) always returns 2 without touching the branch, tty or not.
iwe_safe_pull() {
  local repo="."
  while [ $# -gt 0 ]; do
    case "$1" in
      -C) repo="$2"; shift 2 ;;
      *) echo "iwe_safe_pull: unknown argument: $1" >&2; return 1 ;;
    esac
  done

  ( set -eu
    cd "$repo"

    if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
      echo "iwe_safe_pull: not inside a git repository ($repo)" >&2
      exit 1
    fi

    branch=$(git rev-parse --abbrev-ref HEAD)
    if [ "$branch" = "HEAD" ]; then
      echo "iwe_safe_pull: detached HEAD; refusing to guess a branch" >&2
      exit 1
    fi

    if ! git diff --quiet --ignore-submodules || ! git diff --cached --quiet --ignore-submodules; then
      echo "iwe_safe_pull: working tree or index is dirty; commit or stash first" >&2
      exit 1
    fi

    upstream=$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || true)
    if [ -z "$upstream" ]; then
      if git show-ref --verify --quiet refs/remotes/origin/main; then
        upstream=origin/main
      elif git show-ref --verify --quiet refs/remotes/origin/master; then
        upstream=origin/master
      else
        echo "iwe_safe_pull: no tracked upstream and no origin/main or origin/master" >&2
        exit 1
      fi
    fi

    remote=${upstream%%/*}
    git fetch --quiet "$remote"

    ahead=$(git rev-list --count "$upstream"..HEAD 2>/dev/null || echo 0)
    behind=$(git rev-list --count HEAD.."$upstream" 2>/dev/null || echo 0)

    if [ "$ahead" -eq 0 ] && [ "$behind" -eq 0 ]; then
      echo "iwe_safe_pull: already up to date with $upstream"
      exit 0
    fi

    if [ "$ahead" -eq 0 ] && [ "$behind" -gt 0 ]; then
      echo "iwe_safe_pull: only upstream ahead ($behind) — fast-forwarding"
      git merge --ff-only "$upstream"
      exit 0
    fi

    if [ "$behind" -eq 0 ] && [ "$ahead" -gt 0 ]; then
      echo "iwe_safe_pull: only local ahead ($ahead) — nothing to pull"
      exit 0
    fi

    # Diverged: both sides have commits.
    already_upstream=$(git cherry "$upstream" HEAD | grep -c '^-' || true)
    if [ "$already_upstream" -gt 0 ]; then
      echo "iwe_safe_pull: $already_upstream local commit(s) already have an equivalent patch in $upstream." >&2
      echo "  A plain rebase would DROP them. Review: git log --cherry-mark --oneline --right-only $upstream...HEAD" >&2
      exit 2
    fi

    orig_pids=()
    while IFS= read -r sha; do
      [ -n "$sha" ] || continue
      orig_pids+=("$(git diff-tree -p "$sha" | git patch-id --stable | awk '{print $1}')")
    done < <(git rev-list --reverse "$upstream"..HEAD)

    echo "iwe_safe_pull: diverged ($ahead local / $behind upstream). Rebasing $branch onto $upstream..."
    if ! git rebase "$upstream"; then
      echo "iwe_safe_pull: rebase stopped (conflict) — resolve manually or 'git rebase --abort'" >&2
      exit 3
    fi

    # Defense-in-depth: the pre-check above catches same-patch-different-hash
    # drops before they happen; this re-check catches any OTHER way the
    # rebase could have lost a commit (e.g. a mid-rebase --skip) rather than
    # trusting a clean `git rebase` exit code alone.
    new_pids=()
    while IFS= read -r sha; do
      [ -n "$sha" ] || continue
      new_pids+=("$(git diff-tree -p "$sha" | git patch-id --stable | awk '{print $1}')")
    done < <(git rev-list --reverse "$upstream"..HEAD)

    # Multiset diff, not membership: two distinct local commits can share a
    # patch-id (identical diff, different message) — a naive "does opid
    # exist anywhere in new_pids" membership check would mark both as
    # present after only one survived. `comm -23` on two sorted streams
    # treats each line occurrence separately, so a genuinely dropped
    # duplicate still shows up as one missing line.
    missing=$(comm -23 <(printf '%s\n' "${orig_pids[@]}" | sort) <(printf '%s\n' "${new_pids[@]}" | sort))
    if [ -n "$missing" ]; then
      echo "iwe_safe_pull: ERROR — local patch(es) lost during rebase:" >&2
      echo "$missing" | sed 's/^/  /' >&2
      echo "iwe_safe_pull: rebase dropped local commit(s). Recover: git rebase --abort, or inspect: git reflog $branch" >&2
      exit 4
    fi

    echo "iwe_safe_pull: rebase complete, ${#orig_pids[@]} local patch(es) verified preserved"
  )
}

# iwe_calendar_source [PARAMS_FILE] — where Day Open takes the calendar from
# (issue #942): connector (default: calendar connector, then server-calendar.sh),
# script (server-calendar.sh only), none (the calendar is not used at all).
# A missing key or file means connector, so existing installs keep working; an
# unknown value warns on stderr and also means connector.
iwe_calendar_source() {
  local file="${1:-}" value
  [ -f "$file" ] || { echo connector; return 0; }
  value=$(grep -E '^calendar_source:' "$file" 2>/dev/null | head -1 \
    | sed -E 's/^calendar_source:[[:space:]]*//; s/[[:space:]]+#.*$//; s/[[:space:]]+$//; s/^["'"'"']//; s/["'"'"']$//')
  case "$value" in
    ''|connector) echo connector ;;
    script|none) echo "$value" ;;
    *)
      echo "WARN: params.yaml: calendar_source «$value» неизвестно (connector|script|none), использую connector" >&2
      echo connector ;;
  esac
}

# iwe_timezone [PARAMS_FILE] — the install's IANA time zone (issue #1410):
# the `timezone:` key of params.yaml, e.g. Asia/Vladivostok. A missing key or
# file prints nothing, meaning "use the host's system zone" (/etc/localtime) —
# callers set TZ only when this prints a value. A value with no zoneinfo file
# behind it warns on stderr and also prints nothing: glibc silently treats an
# unknown TZ as UTC, which is worse than the system zone. With no zoneinfo
# database at all (Git Bash on Windows, issue #1734) the value cannot be checked
# and `TZ=<name> date` silently prints UTC there, so it is the same case: warn,
# print nothing, keep the system zone (which Git Bash reports correctly).
# IWE_ZONEINFO_DIRS (space-separated) replaces the default database list; tests
# use it to reproduce a host without a database.
iwe_timezone() {
  local file="${1:-}" value
  [ -f "$file" ] || return 0
  value=$(grep -E '^timezone:' "$file" 2>/dev/null | head -1 \
    | sed -E 's/^timezone:[[:space:]]*//; s/[[:space:]]+#.*$//; s/[[:space:]]+$//; s/^["'"'"']//; s/["'"'"']$//')
  [ -n "$value" ] || return 0
  # The directory list is split on blanks whatever IFS the caller set.
  local IFS=$' \t\n' zdir found_db=false
  local zdirs="${IWE_ZONEINFO_DIRS-/usr/share/zoneinfo /etc/zoneinfo /var/db/timezone/zoneinfo /usr/lib/zoneinfo}"
  # shellcheck disable=SC2086 # word splitting of the directory list is intended
  for zdir in ${TZDIR:+"$TZDIR"} $zdirs; do
    [ -d "$zdir" ] || continue
    found_db=true
    if [ -f "$zdir/$value" ]; then
      echo "$value"
      return 0
    fi
  done
  if [ "$found_db" = false ]; then
    echo "WARN: params.yaml: базы часовых поясов нет, проверить timezone «${value}» нечем, использую системный" >&2
    return 0
  fi
  echo "WARN: params.yaml: timezone «${value}» не найден в базе часовых поясов, использую системный" >&2
}

# iwe_heading_style [PARAMS_FILE] — DayPlan/WeekPlan section heading style
# (issue #496): details (default) uses <details><summary> per formatting.md
# (collapsible in GitHub/VS Code); markdown uses `## ` headings instead
# (readable in viewers that render HTML literally, e.g. Obsidian — the PR's
# original complaint). A missing key or file means details, so existing
# installs keep working; an unknown value warns on stderr and also means
# details.
iwe_heading_style() {
  local file="${1:-}" value
  [ -f "$file" ] || { echo details; return 0; }
  value=$(grep -E '^dayplan_weekplan_heading_style:' "$file" 2>/dev/null | head -1 \
    | sed -E 's/^dayplan_weekplan_heading_style:[[:space:]]*//; s/[[:space:]]+#.*$//; s/[[:space:]]+$//; s/^["'"'"']//; s/["'"'"']$//')
  case "$value" in
    ''|details) echo details ;;
    markdown) echo "$value" ;;
    *)
      # `${value}` not `$value` before the closing guillemet: bash's parameter-
      # name scanner can swallow the first byte of a following multibyte UTF-8
      # character as part of the variable name (found running this function
      # under `set -u`: "value<replacement-char>: unbound variable" — the same
      # unbraced pattern already exists in iwe_calendar_source above and is a
      # pre-existing, separate latent bug there, not fixed here/out of scope).
      echo "WARN: params.yaml: dayplan_weekplan_heading_style «${value}» неизвестно (details|markdown), использую details" >&2
      echo details ;;
  esac
}

# iwe_render_heading_style STYLE — filters stdin, converting DayPlan/WeekPlan
# section headings between the two forms iwe_heading_style selects (issue
# #496). `details` (the default) passes text through unchanged — the
# validator (.claude/hooks/protocol-artifact-validate.sh Check 1) already
# accepts both forms, so this is purely a rendering choice, not a format
# migration. Only converts the two literal patterns producers actually emit:
# `<summary><b>TEXT</b></summary>` and `<summary><strong>TEXT</strong></summary>`
# (the latter used by the captures section) — `<details[ open]>`/`</details>`
# lines are dropped in markdown mode since `## ` headings need no wrapper.
iwe_render_heading_style() {
  local style="${1:-details}"
  if [ "$style" != markdown ]; then
    cat
    return 0
  fi
  # delimiter `|` (not `#`): the replacement text itself is a `## ` heading,
  # which would terminate a `#`-delimited s/// before reaching the capture
  # group (found running this function for the first time: `sed: bad flag in
  # substitute command: '#'`).
  sed -E \
    -e '/^<details( open)?>[[:space:]]*$/d' \
    -e '/^<\/details>[[:space:]]*$/d' \
    -e 's|^<summary><b>(.*)</b></summary>[[:space:]]*$|## \1|' \
    -e 's|^<summary><strong>(.*)</strong></summary>[[:space:]]*$|## \1|'
}

# iwe_scheduler_model KEY DEFAULT [PARAMS_FILE] — model alias for one
# strategist background scenario (issue #1092), read from a flat params.yaml
# key (e.g. scheduler_model_week_review). A missing key means DEFAULT, so
# existing installs keep working unchanged after this is added. A key that
# is present but empty (or only whitespace) is a config error, not a silent
# fallback to DEFAULT -- a user who just edited the file to change the model
# and mistyped it should see that, not keep running the old hardcoded model
# unaware the edit had no effect. No allowlist of known model aliases: that
# would go stale as new ones ship and block them until the template catches up.
iwe_scheduler_model() {
  local key="$1" default="$2" file="${3:-}" value
  [ -f "$file" ] || { printf '%s\n' "$default"; return 0; }
  grep -qE "^${key}:" "$file" 2>/dev/null || { printf '%s\n' "$default"; return 0; }
  value=$(grep -E "^${key}:" "$file" | head -1 \
    | sed -E "s/^${key}:[[:space:]]*//; s/[[:space:]]+#.*\$//; s/[[:space:]]+\$//; s/^[\"']//; s/[\"']\$//")
  if [ -z "${value//[[:space:]]/}" ]; then
    echo "ERROR: params.yaml: $key задан пустым значением — укажи алиас модели строкой или убери строку целиком, чтобы использовать $default" >&2
    return 1
  fi
  printf '%s\n' "$value"
}

# iwe_day_open_subscription [PARAMS_FILE] — 0 when the user allowed the scheduled day
# plan to use their Claude subscription (`day_open_subscription: true`, issue #1478).
# Only a literal true switches it on: it spends the user's own limits. Any other
# non-empty value except false warns, so a typo does not look like a broken plan.
iwe_day_open_subscription() {
  local file="${1:-}" value
  [ -f "$file" ] || return 1
  value=$(grep -E '^day_open_subscription:' "$file" 2>/dev/null | head -1 \
    | sed -E 's/^day_open_subscription:[[:space:]]*//; s/(^|[[:space:]]+)#.*$//; s/[[:space:]]+$//')
  case "$value" in
    true) return 0 ;;
    ''|false) return 1 ;;
    *)
      echo "WARN: params.yaml: day_open_subscription «${value}» неизвестно (true|false, без кавычек), подписка не используется" >&2
      return 1 ;;
  esac
}

# iwe_timeout DURATION CMD [ARGS...] — portable `timeout`. Delegates to the
# real timeout(1) when present (GNU coreutils on every Linux, Homebrew
# coreutils on macOS); falls back to a perl polyfill when it's missing
# (stock macOS with no Homebrew — issue #1006, re-found for a 4th call site
# by #1108). Centralized here instead of a 4th inline copy-paste — three
# scripts (roles/extractor/scripts/extractor.sh, scripts/active-wp-sweep.sh,
# roles/strategist/scripts/strategist.sh) each still carry their own inline
# copy of the #1006 fix predating this helper; left as-is (migrating them is
# out of scope for #1108) but any new caller should use this instead of a
# 5th copy. Same exit-code contract as GNU timeout: 124 on an actual
# timeout, otherwise the child's own exit status (128+signal if the child
# was killed by a signal, matching how the shell itself reports that case).
iwe_timeout() {
  if command -v timeout >/dev/null 2>&1; then
    timeout "$@"
    return $?
  fi
  local duration="$1"; shift
  perl -e '
      my $timeout = shift @ARGV;
      my $timed_out = 0;
      my $pid = fork();
      if ($pid == 0) { exec @ARGV; die "exec failed: $!"; }
      eval {
          local $SIG{ALRM} = sub { $timed_out = 1; die "timeout\n"; };
          alarm $timeout;
          waitpid($pid, 0);
          alarm 0;
      };
      if ($timed_out) {
          kill "TERM", $pid;
          select(undef, undef, undef, 0.5);
          kill "KILL", $pid;
          waitpid($pid, 0);
          exit 124;
      }
      # A child ended by a signal reports 128+signal, like the shell does.
      exit(($? & 127) ? 128 + ($? & 127) : ($? >> 8));
  ' "$duration" "$@"
}
