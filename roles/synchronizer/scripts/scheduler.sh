#!/bin/bash
# scheduler.sh — central dispatcher of the Synchronizer role
#
# Lifecycle: `roles/synchronizer/install.sh` activates this script via
# launchd (macOS), systemd --user (Linux) or a cron fallback. The role is optional:
# without its installation the script stays available only for manual runs
# (`scheduler.sh dispatch|status`).
#
# State: ~/.local/state/exocortex/ (run markers)
#
# Usage:
#   scheduler.sh dispatch    — check the schedule and run what is needed
#   scheduler.sh status      — show the state of all agents

set -euo pipefail

# Prevent sleep while the script is running
# macOS: caffeinate -diu (idle+display+user, works on battery; we do NOT use -s — it is ignored on AC→BATT)
# Linux: systemd-inhibit (if available)
if [[ "$(uname)" == "Darwin" ]]; then
    caffeinate -diu -w $$ &
elif command -v systemd-inhibit &>/dev/null; then
    systemd-inhibit --what=idle:sleep --who=scheduler --why="agent dispatch" --mode=block sleep infinity &
    _INHIBIT_PID=$!
    trap 'kill $_INHIBIT_PID 2>/dev/null' EXIT
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SYNC_DIR="$(dirname "$SCRIPT_DIR")"
STATE_DIR="$HOME/.local/state/exocortex"
LOG_DIR="$HOME/logs/synchronizer"
LOG_FILE="$LOG_DIR/scheduler-$(date +%Y-%m-%d).log"

# WP-273 R5 fix (Evgeny's Round 5): substituted runners are in .iwe-runtime/, but
# role.yaml is read-only metadata (not substituted, no placeholders) — must
# come from FMT via $IWE_TEMPLATE. notify.sh is also read-only.
# WP-273 0.29.4 R6.1 fix (issue #271): runtime resolve instead of build-time {{IWE_RUNTIME}} — as in notify.sh.
ROLES_DIR_RUNTIME="${IWE_RUNTIME:-${IWE_WORKSPACE:-$HOME/IWE}/.iwe-runtime}/roles"
ROLES_DIR_TEMPLATE="${IWE_TEMPLATE:-$HOME/IWE/FMT-exocortex-template}/roles"
# WP-273 0.29.3: silent degradation guard. If IWE_TEMPLATE is empty — the env is incomplete.
if [ -z "${IWE_TEMPLATE:-}" ]; then
    echo "[$(date '+%H:%M:%S')] WARN: \$IWE_TEMPLATE не задана, scheduler использует fallback $HOME/IWE/FMT-exocortex-template. source ~/.zshenv?" >&2
fi
ROLES_DIR="$ROLES_DIR_RUNTIME"  # backward-compat alias for downstream logic
# notify.sh is read-only, not substituted (taken from FMT, not from .iwe-runtime).
# Therefore notify.sh ITSELF resolves templates from .iwe-runtime (see #169): otherwise its
# $SCRIPT_DIR/templates points to FMT copies with unresolved {{WORKSPACE_DIR}}.
if [ -n "${IWE_TEMPLATE:-}" ] && [ -f "$IWE_TEMPLATE/roles/synchronizer/scripts/notify.sh" ]; then
    NOTIFY_SH="$IWE_TEMPLATE/roles/synchronizer/scripts/notify.sh"
elif [ -f "$HOME/IWE/FMT-exocortex-template/roles/synchronizer/scripts/notify.sh" ]; then
    NOTIFY_SH="$HOME/IWE/FMT-exocortex-template/roles/synchronizer/scripts/notify.sh"
else
    NOTIFY_SH="$SCRIPT_DIR/notify.sh"  # legacy fallback
fi

# Task timeout (sec): prevents dispatch from being blocked by a hung task
TASK_TIMEOUT_SHORT=300    # 5 min — bash scripts (code-scan, dt-collect, reindex)
TASK_TIMEOUT_LONG=1800    # 30 min — Claude CLI (strategist, scout, extractor)

# Role runner discovery: role.yaml is read-only from FMT (template), the runner is substituted from runtime.
# WP-273 R5: locations were split — yaml from the template, runner from runtime.
get_role_runner() {
    local role="$1"
    local yaml="$ROLES_DIR_TEMPLATE/$role/role.yaml"
    if [ -f "$yaml" ]; then
        local runner
        runner=$(grep '^runner:' "$yaml" | sed 's/runner: *//' | tr -d '"' | tr -d "'")
        [ -n "$runner" ] && echo "$ROLES_DIR_RUNTIME/$role/$runner" && return
    fi
    # Fallback: convention-based path (substituted runner in runtime)
    echo "$ROLES_DIR_RUNTIME/$role/scripts/$role.sh"
}

STRATEGIST_SH="$(get_role_runner strategist)"
EXTRACTOR_SH="$(get_role_runner extractor)"

# Current time
HOUR=$(date +%H)
DOW=$(date +%u)   # 1=Mon, 7=Sun
DATE=$(date +%Y-%m-%d)
WEEK=$(date +%V)
NOW=$(date +%s)

mkdir -p "$STATE_DIR" "$LOG_DIR"

# macOS has no GNU timeout — use a perl fallback
if ! command -v timeout &>/dev/null; then
    timeout() {
        local duration="$1"; shift
        perl -e '
            use POSIX ":sys_wait_h";
            my $timeout = shift @ARGV;
            my $pid = fork();
            defined($pid) or die "fork failed: $!";
            if ($pid == 0) {
                POSIX::setpgid(0, 0) == 0 or die "setpgid failed: $!";
                exec @ARGV; die "exec failed: $!";
            }
            eval {
                local $SIG{ALRM} = sub { die "alarm" };
                alarm($timeout);
                waitpid($pid, 0);
                alarm(0);
            };
            if ($@ =~ /alarm/) {
                kill("TERM", -$pid);
                sleep(1);
                kill("KILL", -$pid);
                waitpid($pid, WNOHANG);
                exit(124);
            }
            exit($? >> 8);
        ' "$duration" "$@"
    }
fi

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [scheduler] $1" | tee -a "$LOG_FILE"
}

# Strategist exit 2 means that its own non-blocking lock is already held by a
# live run. This is a neutral skip: keep the marker absent so a later dispatch
# retries, but do not report the concurrent healthy run as a failure (#527).
run_strategist_scenario() {
    local scenario="$1"
    local rc=0

    timeout "$TASK_TIMEOUT_LONG" "$STRATEGIST_SH" "$scenario" >> "$LOG_FILE" 2>&1 || rc=$?
    case "$rc" in
        0)
            return 0
            ;;
        2)
            log "SKIP: strategist $scenario already running (lock held; will retry next dispatch)"
            ;;
        75)
            log "ALARM: strategist $scenario deferred: template update incomplete (rc=75; finish or repair update.sh; will retry next dispatch)"
            if [ "$scenario" = morning ]; then
                notify_incomplete_morning_update || true
            fi
            ;;
        76)
            log "ALARM: strategist $scenario exhausted today's automatic attempts (rc=76; manual retry remains available)"
            ;;
        77)
            if [ "$scenario" = week-review ] && week_review_exhausted_today; then
                log "ALARM: strategist week-review automatic retry paused (rc=77; delivery outcome uncertain or attempts exhausted; inspect status before manual retry)"
            else
                log "WARN: strategist $scenario failed (rc=77; next dispatch will recheck status)"
            fi
            ;;
        *)
            log "WARN: strategist $scenario failed (rc=$rc; will retry next dispatch)"
            ;;
    esac
    return "$rc"
}

# === State management ===

ran_today() {
    [ -f "$STATE_DIR/$1-$DATE" ]
}

ran_this_week() {
    [ -f "$STATE_DIR/$1-W$WEEK" ]
}

# #1067: use the strategist's published status record, never its mixed log:
# model stdout in that log can contain forged GAVE UP/RECORDED markers. UNKNOWN
# means a run may have delivered before its final status write failed; pause.
week_review_exhausted_today() {
    local status_file="$HOME/logs/strategist/week-review-last-status"
    local stamped_at outcome rc failed_runs extra
    [ -f "$status_file" ] && [ ! -L "$status_file" ] || return 1
    IFS=$'\t' read -r stamped_at outcome rc failed_runs extra < "$status_file" || return 1
    [ -z "$extra" ] && [ "${stamped_at%% *}" = "$DATE" ] &&
        { { [ "$outcome" = FAILED ] && [[ "$rc" =~ ^[0-9]+$ ]] &&
            { [ "$failed_runs" = 2 ] || [ -z "$failed_runs" ]; }; } ||
          { [ "$outcome" = UNKNOWN ] && [ "$rc" = 77 ] &&
            { [ "$failed_runs" = 1 ] || [ "$failed_runs" = 2 ]; }; }; }
}

# A manual retry can succeed after the cap. The next scheduler dispatch then
# observes its dated success status and records the weekly postcondition.
week_review_recovered_today() {
    local status_file="$HOME/logs/strategist/week-review-last-status"
    local stamped_at outcome rc failed_runs extra
    [ -f "$status_file" ] && [ ! -L "$status_file" ] || return 1
    IFS=$'\t' read -r stamped_at outcome rc failed_runs extra < "$status_file" || return 1
    [ -z "$extra" ] && [ "${stamped_at%% *}" = "$DATE" ] &&
        [ "$outcome" = SUCCESS ] && [ "$rc" = 0 ] && [ "$failed_runs" = 0 ]
}

mark_done() {
    echo "$(date '+%H:%M:%S')" > "$STATE_DIR/$1-$DATE"
}

# The strategist exits 75 before its own notifier is available. Use the existing
# day-open-failed path here; a failed send (which notify.sh may report with exit 0)
# must not consume the one-per-day notice or the morning retry.
notify_incomplete_morning_update() {
    local notice="strategist-morning-update-alert" output="" notify_rc=0
    ran_today "$notice" && return 0
    if [ ! -f "$NOTIFY_SH" ]; then
        log "WARN: Day Open update-incomplete notification unavailable; will retry next dispatch"
        return 1
    fi
    # Bound the whole notifier below TASK_TIMEOUT_SHORT (300s). The macOS
    # fallback kills its process group, including children that inherited the
    # command substitution's stdout; notify.sh also bounds curl itself.
    output=$(DAY_OPEN_FAILED_REASON=update-incomplete DAY_OPEN_FAILED_RC=75 \
        timeout 15 "$NOTIFY_SH" strategist day-open-failed 2>&1) || notify_rc=$?
    if [ "$notify_rc" -eq 0 ] && printf '%s\n' "$output" | grep -qxF \
        'Telegram notification sent: strategist/day-open-failed'; then
        if mark_done "$notice"; then
            log "Day Open update-incomplete notification delivered"
            return 0
        fi
    fi
    log "WARN: Day Open update-incomplete notification not confirmed (notifier rc=$notify_rc); will retry next dispatch"
    return 1
}

mark_done_week() {
    echo "$DATE $(date '+%H:%M:%S')" > "$STATE_DIR/$1-W$WEEK"
}

last_run_seconds_ago() {
    local marker="$STATE_DIR/$1-last"
    if [ -f "$marker" ]; then
        local prev
        prev=$(cat "$marker")
        echo $(( NOW - prev ))
    else
        echo 999999
    fi
}

mark_interval() {
    echo "$NOW" > "$STATE_DIR/$1-last"
}

# "Every N hours" tasks are gated on the time since the previous dispatch START
# (mark_interval stores NOW), and the timer fires every N hours too. A dispatch may
# start a few seconds earlier than the previous one did: 15:00:52 -> 18:00:51 is
# 10799 s < 10800 and the extractor lost a whole interval (a pilot's remote host, 21.09.2026).
# The slack absorbs that jitter; it is far below any interval, so a manual dispatch
# still holds the next timer tick off.
INTERVAL_SLACK_SECONDS=300

# interval_reached ELAPSED_SECONDS INTERVAL_SECONDS
interval_reached() {
    [ "$1" -ge $(( $2 - INTERVAL_SLACK_SECONDS )) ]
}

# === Backup and install capabilities (WP-7 Phase 267, stage 2) ===

# Platform scripts live outside the role directory: IWE_SCRIPTS comes from the scheduler
# unit (launchd plist / systemd service); the template checkout is the fallback.
PLATFORM_SCRIPTS="${IWE_SCRIPTS:-${IWE_TEMPLATE:-$HOME/IWE/FMT-exocortex-template}/scripts}"

# Daily backup through the one entry point (scripts/iwe-backup.sh picks the engine from
# the backup contract in params.yaml). The ATTEMPT is stamped first, so a hang or a
# failure is retried after the interval and never every 10 minutes. The daily "done"
# marker is set only when the entry point reported success (a confirmed snapshot) or
# had nothing to do (switched off / undecided); an invalid contract is also marked done
# so it does not retry all day - the warning is in the log and in audit section 8.
run_backup_task() {
    local rc=0
    mark_interval "synchronizer-backup"
    # A missing entry point means the template update did not finish: that is not a failed
    # backup, so it must not look like one. The DayPlan scheduler row reads this log:
    # WARN:/ALARM: lines make it red and SKIP: lines make it "deferred", so this is a plain line.
    if [ ! -f "$PLATFORM_SCRIPTS/iwe-backup.sh" ]; then
        log "backup: iwe-backup.sh is not in $PLATFORM_SCRIPTS (template update incomplete), nothing to run; next try after the 3h interval"
        return 0
    fi
    timeout "$TASK_TIMEOUT_LONG" bash "$PLATFORM_SCRIPTS/iwe-backup.sh" >> "$LOG_FILE" 2>&1 || rc=$?
    case "$rc" in
        0)
            mark_done "synchronizer-backup"
            log "backup: finished (a confirmed snapshot, or switched off / undecided - see the output above)"
            ;;
        2)
            mark_done "synchronizer-backup"
            log "WARN: backup contract is invalid (rc=2): fix backup_engine in params.yaml; no retry today"
            ;;
        124)
            # A timed-out run holds the shared dispatch lock for the whole limit; repeating it
            # every 3 hours would block the other roles again and again. Not retried today.
            mark_done "synchronizer-backup"
            log "WARN: backup timed out after ${TASK_TIMEOUT_LONG}s; no retry today (check the size of the IWE directory)"
            ;;
        *)
            log "WARN: backup failed (rc=$rc; next try after the 3h interval)"
            ;;
    esac
}

# Once a day: did something that worked disappear? One Telegram message per regression,
# repeated only after the thing came back and went away again. A failed delivery leaves
# the regression pending and the check is retried after the 3h interval, not on every
# dispatch (a broken token would otherwise cost a network call every 10 minutes).
run_capability_regress_task() {
    local rc=0
    mark_interval "synchronizer-cap-regress"
    if [ ! -f "$PLATFORM_SCRIPTS/iwe-capabilities.sh" ]; then
        log "capability regress check: iwe-capabilities.sh is not in $PLATFORM_SCRIPTS (template update incomplete), nothing to run; next try after the 3h interval"
        return 0
    fi
    timeout "$TASK_TIMEOUT_SHORT" bash "$PLATFORM_SCRIPTS/iwe-capabilities.sh" regress --notify >> "$LOG_FILE" 2>&1 || rc=$?
    if [ "$rc" -eq 0 ]; then
        mark_done "synchronizer-cap-regress"
    else
        log "WARN: capability regress check did not finish (rc=$rc; will retry next dispatch)"
    fi
}

# === Cleanup of old markers (>7 days) ===

cleanup_state() {
    find "$STATE_DIR" -name "*-202*" -mtime +7 -delete 2>/dev/null || true
}

# === Dispatcher ===

dispatch() {
    # WP-273 0.29.4 R6.5: self-reentrancy guard. If the previous dispatch is still running
    # (Claude CLI 30 min), launchd may start the next one — a double morning strategist.
    # Use flock on $STATE_DIR/scheduler.lock (non-blocking: the new dispatch exits immediately).
    if command -v flock >/dev/null 2>&1; then
        exec 8>"$STATE_DIR/scheduler.lock"
        if ! flock -n 8; then
            log "SKIP: another scheduler dispatch уже работает (flock contended)"
            return 0
        fi
    fi

    # WP-273 0.29.4 R6.3: shared lock on runtime swap — wait if build-runtime is in progress.
    if command -v flock >/dev/null 2>&1 && [ -f "${IWE_WORKSPACE:-$HOME/IWE}/.iwe-runtime.lock" ]; then
        exec 7>"${IWE_WORKSPACE:-$HOME/IWE}/.iwe-runtime.lock"
        flock -s -w 5 7 2>/dev/null || log "WARN: runtime lock contended >5s — proceeding (read paths могут быть устаревшими)"
    fi

    log "dispatch started (hour=$HOUR, dow=$DOW)"
    local ran=0

    # --- AC sleep check (macOS): on charge the Mac must not sleep ---
    if [[ "$(uname)" == "Darwin" ]] && ! ran_today "pmset-check"; then
        local ac_sleep
        ac_sleep=$(pmset -g custom 2>/dev/null | sed -n '/AC Power/,/Battery Power/p' | grep '^ sleep' | awk '{print $2}')
        if [ -n "$ac_sleep" ] && [ "$ac_sleep" != "0" ]; then
            log "⚠️  AC sleep=$ac_sleep (should be 0) — Mac will sleep on charger. Fix: sudo pmset -c sleep 0"
        fi
        mark_done "pmset-check"
    fi

    # --- Strategist: week-review (Mon, before morning) ---
    if [ "$DOW" = "1" ] && ! ran_this_week "strategist-week-review"; then
        if week_review_recovered_today; then
            mark_done_week "strategist-week-review"
            log "week-review manual recovery confirmed; weekly marker recorded"
        elif week_review_exhausted_today; then
            log "SKIP: strategist week-review automatic retry paused (attempts exhausted or delivery outcome uncertain); inspect status before manual retry"
        else
            log "→ strategist week-review (catch-up: hour=$HOUR)"
            if run_strategist_scenario "week-review"; then
                mark_done_week "strategist-week-review"
            fi
        fi
        ran=1
    fi

    # --- Strategist: morning (04:00-21:59) ---
    if (( 10#$HOUR >= 4 && 10#$HOUR < 22 )) && ! ran_today "strategist-morning"; then
        log "→ strategist morning (catch-up: hour=$HOUR)"
        if run_strategist_scenario "morning"; then
            mark_done "strategist-morning"
        fi
        ran=1
    fi

    # --- Strategist: note-review — no scheduled runs (template owner's decision, July 2026) ---
    # Notes are reviewed ONLY by hand, in a live session with the pilot (e.g. the Day Open
    # "Разбор заметок" section). The nightly run kept stripping bold and archiving notes without
    # a pilot decision, so BOTH scheduler paths are gone: the evening run (22:00+) and the
    # morning catch-up for "yesterday". A manual `strategist.sh note-review` from a terminal
    # still works, but it has no chat: it only marks notes and writes proposals, the model archives
    # nothing (only the cleanup safety net archives, and only a note the pilot struck through or decided on).

    # --- Synchronizer: code-scan (daily) ---
    if ! ran_today "synchronizer-code-scan"; then
        log "→ synchronizer code-scan (hour=$HOUR)"
        if timeout "$TASK_TIMEOUT_SHORT" "$SCRIPT_DIR/code-scan.sh" >> "$LOG_FILE" 2>&1; then
            mark_done "synchronizer-code-scan"
        else
            log "WARN: code-scan failed (will retry next dispatch)"
        fi
        ran=1
    fi

    # --- Synchronizer: dt-collect (after code-scan) ---
    # AUTHOR-ONLY: requires NEON_URL + DT_USER_ID in ~/.config/aist/env (secrets of the template
    # author). The user path is via event-gateway, phase in the WP-253 roadmap.
    if ! ran_today "synchronizer-dt-collect"; then
        if [ -f "$HOME/.config/aist/env" ] && grep -qE '^NEON_URL=' "$HOME/.config/aist/env" \
           && grep -qE '^DT_USER_ID=' "$HOME/.config/aist/env"; then
            log "→ synchronizer dt-collect (hour=$HOUR)"
            if timeout "$TASK_TIMEOUT_SHORT" "$SCRIPT_DIR/dt-collect.sh" >> "$LOG_FILE" 2>&1; then
                mark_done "synchronizer-dt-collect"
            else
                log "WARN: dt-collect failed (will retry next dispatch)"
            fi
            ran=1
        fi
        # If env is missing — skip silently (author-only, users have no secrets).
    fi

    # --- Synchronizer: daily-report (after code-scan and strategist morning) ---
    if ! ran_today "synchronizer-daily-report"; then
        if ran_today "strategist-morning" || (( 10#$HOUR >= 6 )); then
            log "→ synchronizer daily-report (hour=$HOUR)"
            if timeout "$TASK_TIMEOUT_SHORT" "$SCRIPT_DIR/daily-report.sh" >> "$LOG_FILE" 2>&1; then
                mark_done "synchronizer-daily-report"
            else
                log "WARN: daily-report failed (will retry next dispatch)"
            fi
            ran=1
        fi
    fi

    # --- Extractor: inbox-check (every 3h, 07-23) ---
    if (( 10#$HOUR >= 7 && 10#$HOUR <= 23 )); then
        local elapsed
        elapsed=$(last_run_seconds_ago "extractor-inbox-check")
        if interval_reached "$elapsed" 10800; then
            log "→ extractor inbox-check (${elapsed}s since last)"
            # A failed run is stamped too: every run is a full AI pass, so retrying on
            # each 10-min dispatch turned one persistent post-AI failure into an
            # unbounded loop burning the subscription (issue #1348).
            mark_interval "extractor-inbox-check"
            if ! timeout "$TASK_TIMEOUT_LONG" "$EXTRACTOR_SH" inbox-check >> "$LOG_FILE" 2>&1; then
                log "WARN: extractor inbox-check failed (next try after the 3h interval)"
            fi
            ran=1
        fi
    fi

    # --- Backup: once a day, not earlier than 06:00; retry after a failure no more than once per 3 hours ---
    if (( 10#$HOUR >= 6 )) && ! ran_today "synchronizer-backup"; then
        local backup_elapsed
        backup_elapsed=$(last_run_seconds_ago "synchronizer-backup")
        if interval_reached "$backup_elapsed" 10800; then
            log "→ backup (${backup_elapsed}s since the last attempt)"
            run_backup_task
            ran=1
        fi
    fi

    # --- Install capabilities: regression check, once a day (after the backup) ---
    if ! ran_today "synchronizer-cap-regress"; then
        local regress_elapsed
        regress_elapsed=$(last_run_seconds_ago "synchronizer-cap-regress")
        if interval_reached "$regress_elapsed" 10800; then
            log "→ capability regress check (${regress_elapsed}s since the last attempt)"
            run_capability_regress_task
            ran=1
        fi
    fi

    if [ "$ran" -eq 0 ]; then
        log "dispatch: nothing to run"
    fi

    cleanup_state
    log "dispatch completed"
}

# === Status ===

show_status() {
    echo "=== Exocortex Scheduler Status ==="
    echo "Date: $DATE  Hour: $HOUR  DOW: $DOW  Week: W$WEEK"
    echo ""

    echo "--- Today's runs ---"
    local daily_files
    daily_files=$(ls "$STATE_DIR"/*-"$DATE" 2>/dev/null || true)
    if [ -n "$daily_files" ]; then
        echo "$daily_files" | while read -r f; do
            echo "  $(basename "$f"): $(cat "$f")"
        done
    else
        echo "  (none)"
    fi

    echo ""
    echo "--- Interval markers ---"
    local interval_files
    interval_files=$(ls "$STATE_DIR"/*-last 2>/dev/null || true)
    if [ -n "$interval_files" ]; then
        echo "$interval_files" | while read -r f; do
            local ts ago
            ts=$(cat "$f")
            ago=$(( NOW - ts ))
            echo "  $(basename "$f"): ${ago}s ago"
        done
    else
        echo "  (none)"
    fi

    echo ""
    echo "--- Week markers ---"
    local week_files
    week_files=$(ls "$STATE_DIR"/*-W"$WEEK" 2>/dev/null || true)
    if [ -n "$week_files" ]; then
        echo "$week_files" | while read -r f; do
            echo "  $(basename "$f"): $(cat "$f")"
        done
    else
        echo "  (none)"
    fi
}

# === Main ===

case "${1:-}" in
    dispatch)
        dispatch
        ;;
    status)
        show_status
        ;;
    *)
        echo "Usage: scheduler.sh {dispatch|status}"
        echo ""
        echo "  dispatch  — check schedules and run due agents"
        echo "  status    — show current state of all agents"
        exit 1
        ;;
esac
