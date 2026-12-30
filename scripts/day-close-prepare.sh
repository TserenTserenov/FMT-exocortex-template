#!/bin/bash
# routing: helper  skill=day-close  called-by=sonnet  deterministic=true
# see DP.SC.159, DP.ROLE.059
# day-close-prepare.sh — one-call data digest for the Day Close protocol (issue #234).
# Replaces ~10 separate agent round-trips (commit scan, drift scan, index health,
# lesson stats, WakaTime, dirty repos) with a single compact digest, so Day Close
# cost does not scale with the size of the day's conversation.
#
# Usage:
#   day-close-prepare.sh                      # full digest (SKILL.md step 0б)
#   day-close-prepare.sh --date 2026-11-01    # the day being closed (Day Close after midnight)
#   day-close-prepare.sh --verify [--date D]  # postconditions 9a/9b/9c + dirty-repo recheck
#   day-close-prepare.sh --facts [--date D]   # only section 13, fresh (before the check 10a-1)
#   day-close-prepare.sh --results [--date D] [--strategy-day]  # the day's results as written in the files
#
# The closed day comes from --date, else from day_boundary in
# memory/day-rhythm-config.yaml (before that hour the previous calendar day is
# still open), else from the clock. Every dated section uses that one day.
#
# Exit codes: digest mode 0; --verify returns 1 if any check FAILs, --facts if they
# could not be collected, --results if one of the texts is not written;
# invalid arguments return 2.
#
# Contributed by @maxborovik (issue #234), adapted to iwe-env-bootstrap conventions.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/../.claude/lib/iwe-env-bootstrap.sh" || exit 1

GOV="$IWE_DS_MY_STRATEGY"

VERIFY=false
FACTS_ONLY=false
RESULTS_ONLY=false
STRATEGY_DAY=()
CLOSE_DATE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --verify) VERIFY=true; shift ;;
    --facts) FACTS_ONLY=true; shift ;;
    --results) RESULTS_ONLY=true; shift ;;
    --strategy-day) STRATEGY_DAY=(--strategy-day); shift ;;
    # --for-date: the name the governance-repo port of this script uses.
    --date|--for-date)
      [ $# -ge 2 ] || { echo "ERR: --date ожидает YYYY-MM-DD" >&2; exit 2; }
      CLOSE_DATE="$2"; shift 2 ;;
    *) echo "ERR: неизвестный аргумент: $1" >&2; exit 2 ;;
  esac
done

# Calendar arithmetic on YYYY-MM-DD: BSD date first, GNU date as fallback.
shift_date() {
  date -j -v"$2"d -f "%Y-%m-%d" "$1" "+%Y-%m-%d" 2>/dev/null \
    || date -d "$1 $2 day" "+%Y-%m-%d" 2>/dev/null
}

# issue #924 day_boundary, read the same way as day-open-pipeline.sh: scoped
# to the day_open: block, commented-out lines skipped, live memory/ copy.
DAY_BOUNDARY=$(awk '
  /^[^[:space:]]/ && !/^day_open:/ { f=0 }
  /^day_open:/ { f=1 }
  f && /day_boundary:/ && !/^[[:space:]]*#/ { print; exit }
' "$WORKSPACE_DIR/memory/day-rhythm-config.yaml" 2>/dev/null \
  | sed -E 's/.*day_boundary:[[:space:]]*"?([0-9]{1,2}:[0-9]{2})"?.*/\1/')

# A Day Close after midnight used to digest the new calendar day: commits,
# sessions, WakaTime and the 9a/9b checks all looked at the wrong date.
DATE_SOURCE="--date"
if [ -z "$CLOSE_DATE" ]; then
  CLOSE_DATE=$(date +%Y-%m-%d)
  DATE_SOURCE="clock"
  if [[ "$DAY_BOUNDARY" =~ ^([0-9]{1,2}):([0-9]{2})$ ]]; then
    boundary_min=$(( 10#${BASH_REMATCH[1]} * 60 + 10#${BASH_REMATCH[2]} ))
    now_min=$(( 10#$(date +%H) * 60 + 10#$(date +%M) ))
    if [ "$now_min" -lt "$boundary_min" ]; then
      CLOSE_DATE=$(shift_date "$CLOSE_DATE" -1)
      DATE_SOURCE="day_boundary $DAY_BOUNDARY"
    fi
  fi
fi
# Round trip, not a single parse: BSD date rolls 2026-02-30 over to March
# without an error, GNU date rejects it.
NEXT_DATE=""
if [[ "$CLOSE_DATE" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
  NEXT_DATE=$(shift_date "$CLOSE_DATE" +1)
fi
if [ -z "$NEXT_DATE" ] || [ "$(shift_date "$NEXT_DATE" -1)" != "$CLOSE_DATE" ]; then
  if [ "$DATE_SOURCE" = "--date" ]; then
    echo "ERR: --date ожидает YYYY-MM-DD, получено: $CLOSE_DATE" >&2
  else
    echo "ERR: не удалось вычислить закрываемый день (date не умеет -v/-d?)" >&2
  fi
  exit 2
fi
DAY_NUM=$(( 10#${CLOSE_DATE##*-} ))

# Half-open commit window of the closed day, [D <boundary>, D+1 <boundary>).
# KEEP IN SYNC with day-open-pipeline.sh / day-open-scaffold.sh
# (test_issue_924 compares all three copies).
iwe_day_window() {
  local yday="$1" today="$2" b="${3:-}" bm=0 em
  if [[ "$b" =~ ^([0-9]{1,2}):([0-9]{2})$ ]]; then
    bm=$(( 10#${BASH_REMATCH[1]} * 60 + 10#${BASH_REMATCH[2]} ))
  fi
  if [ "$bm" -eq 0 ]; then
    printf '%s 00:00:00|%s 23:59:59' "$yday" "$yday"
    return 0
  fi
  em=$(( bm - 1 ))
  printf '%s %02d:%02d:00|%s %02d:%02d:59' \
    "$yday" $(( bm / 60 )) $(( bm % 60 )) "$today" $(( em / 60 )) $(( em % 60 ))
}
DAY_WINDOW=$(iwe_day_window "$CLOSE_DATE" "$NEXT_DATE" "$DAY_BOUNDARY")

# MEMORY.md location: workspace symlink first, auto-memory glob as fallback.
memory_files() {
  if [ -f "$WORKSPACE_DIR/memory/MEMORY.md" ]; then
    echo "$WORKSPACE_DIR/memory/MEMORY.md"
  else
    ls "$HOME"/.claude/projects/*/memory/MEMORY.md 2>/dev/null
  fi
}

dirty_scan() {
  if [ -x "$IWE_TEMPLATE/scripts/check-dirty-repos.sh" ]; then
    bash "$IWE_TEMPLATE/scripts/check-dirty-repos.sh" 2>/dev/null
  else
    local d n
    for d in "$WORKSPACE_DIR"/*/ "$WORKSPACE_DIR"/*/*/; do
      [ -d "$d/.git" ] || continue
      n=$(git -C "$d" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
      [ "$n" -gt 0 ] && echo "dirty: $(basename "$d") ($n files)"
      n=$(git -C "$d" rev-list --count '@{upstream}..HEAD' 2>/dev/null || echo 0)
      [ "$n" -gt 0 ] && echo "↗️  $(basename "$d"): $n unpushed commits"
    done
    echo "(fallback scan — repos one and two levels deep)"
  fi
}

# WP-592: a day opened on another computer or by another agent lives only on the
# server until this copy catches up. A digest of a stale copy does not mention it,
# so a leftover DayPlan or an inbox letter silently drops out of the close.
# Compared with the server's main branch, not with @{upstream}: a branch can track
# a local or an outdated one. The checker only asks the server (git ls-remote).
server_lag() {
  local answer branch
  # shellcheck source=lib/git-sync-status.sh
  . "$SCRIPT_DIR/lib/git-sync-status.sh"
  export GIT_TERMINAL_PROMPT=0
  # The server names its main branch itself: the local origin/HEAD goes stale.
  # When it names none, main is compared; when it does not answer, nothing is.
  answer=$(_git_sync_run_with_timeout 15 git -C "$GOV" ls-remote --symref origin HEAD 2>/dev/null) || answer=failed
  branch=$(printf '%s\n' "$answer" | sed -n 's|^ref: refs/heads/\(.*\)[[:space:]]HEAD$|\1|p')
  branch=${branch:-main}
  GIT_SYNC_PRECOMPUTED_STATUS="" check_git_sync_status "$GOV" "$branch"
  if [ "$answer" = failed ] && [ "$GIT_SYNC_STATUS" = OK ]; then
    GIT_SYNC_STATUS=fetch_failed
    GIT_SYNC_DETAIL="reason=main_branch_unknown"
  fi
  case "$GIT_SYNC_STATUS:$GIT_SYNC_DETAIL" in
    OK:*)
      echo "OK: strategy repo has every commit of the server's main branch ($branch)" ;;
    NOT_A_REPO:*|NO_UPSTREAM:reason=no_origin_remote)
      echo "(no server: the strategy repo has no origin)" ;;
    STALE:*|DIVERGED:*)
      echo "⚠️ папка репозитория стратегии отстала от сервера (ветка $branch). До первой записи догони сервер (навык day-close, шаг 0г) и запусти сводку заново: git -C \"$GOV\" fetch origin && git -C \"$GOV\" merge --ff-only --no-autostash \"origin/$branch\"" ;;
    *)
      echo "⚠️ сверить папку репозитория стратегии с сервером не удалось ($GIT_SYNC_DETAIL): возможно, она отстала и сводка ниже неполная" ;;
  esac
}

# WP-592: facts a program can settle, so that nobody writes them from memory.
day_facts() {
  local py
  if ! py=$(bash "$SCRIPT_DIR/lib/find-python3.sh" --stdlib-only); then
    echo "⚠️ факты дня не собраны: python3 не найден"
    return 1
  fi
  "$py" "$SCRIPT_DIR/day_facts.py" report --workspace "$WORKSPACE_DIR" --template "$IWE_TEMPLATE" \
    --since "${DAY_WINDOW%%|*}" --until "${DAY_WINDOW##*|}" \
    || { echo "⚠️ факты дня не собраны: day_facts.py завершилась с ошибкой"; return 1; }
}

if $FACTS_ONLY; then
  day_facts
  exit $?
fi

# The check 10a-1 reads the results themselves, not a retelling by the closing agent.
if $RESULTS_ONLY; then
  if ! py=$(bash "$SCRIPT_DIR/lib/find-python3.sh" --stdlib-only); then
    echo "⚠️ текст итогов не прочитан: python3 не найден"
    exit 1
  fi
  # ${a[@]+…}: an empty array is an error under `set -u` in the bash 3.2 of macOS.
  "$py" "$SCRIPT_DIR/day_facts.py" results --strategy "$GOV" --day "$CLOSE_DATE" ${STRATEGY_DAY[@]+"${STRATEGY_DAY[@]}"}
  exit $?
fi

# ---------------------------------------------------------------- --verify --
# Postcondition patterns mirror SKILL.md step 9 (language-tolerant, 1c62621):
# 9a "Итоги дня|Day summary", 9b "Итоги|Сводка|Results" + day number.
if $VERIFY; then
  FAIL=0

  DP="$GOV/archive/day-plans/DayPlan $CLOSE_DATE.md"
  if [ -f "$DP" ] && grep -qE "Итоги дня|Day summary" "$DP" && grep -q "$CLOSE_DATE" "$DP"; then
    echo "9a OK: day summary present in archived DayPlan $CLOSE_DATE"
  else
    echo "9a FAIL: no day summary in $DP (file missing, not archived, or summary heading absent)"
    FAIL=1
  fi

  if grep -lE "(Итоги|Сводка|Results).*${DAY_NUM}" "$GOV/current/"WeekReport*.md >/dev/null 2>&1 \
     || grep -lE "(Итоги|Сводка|Results).*${DAY_NUM}" "$GOV/current/"WeekPlan*.md >/dev/null 2>&1; then
    echo "9b OK: day results found in WeekReport (or WeekPlan fallback)"
  else
    echo "9b FAIL: day results not found in WeekReport or WeekPlan"
    FAIL=1
  fi

  # Runs after the push, so plans that arrived from the server are visible here.
  LEFTOVER=""
  for plan in "$GOV/current/DayPlan"*.md; do
    plan=$(basename "$plan")
    # A sync tool may add a suffix: "DayPlan 2026-10-30 (conflicted copy).md".
    [[ "$plan" =~ ^DayPlan[^0-9]*([0-9]{4}-[0-9]{2}-[0-9]{2}) ]] || continue
    [[ "${BASH_REMATCH[1]}" > "$CLOSE_DATE" ]] || LEFTOVER="$LEFTOVER «${plan}»"
  done
  if [ -z "$LEFTOVER" ]; then
    echo "9c OK: no DayPlan up to $CLOSE_DATE left in current/"
  else
    echo "9c FAIL: DayPlan not archived, still in current/:$LEFTOVER"
    FAIL=1
  fi

  DIRTY=$(dirty_scan)
  if [ -z "$DIRTY" ]; then
    echo "dirty FAIL: the repository scan gave no output"
    FAIL=1
  elif echo "$DIRTY" | grep -qE "⚠️|↗️|dirty:"; then
    echo "dirty FAIL:"
    echo "$DIRTY"
    FAIL=1
  else
    echo "dirty OK: nothing uncommitted or unsent in the repos one and two levels inside the workspace (not checked: the workspace folder itself, branches without an upstream, repos listed in IWE_DIRTY_SKIP_REPOS; step 10b-1 item 2 confirms delivery)"
  fi

  exit $FAIL
fi

# ----------------------------------------------------------------- digest --
echo "=== DAY CLOSE DIGEST $CLOSE_DATE (now $(date '+%Y-%m-%d %H:%M'), date from: $DATE_SOURCE) ==="
# Hint only, never a guess: without day_boundary the clock decides, and in the
# small hours that is usually the day after the one being closed.
if [ "$DATE_SOURCE" = "clock" ] && [ -z "$DAY_BOUNDARY" ] && [ "$(( 10#$(date +%H) ))" -lt 6 ]; then
  echo "⚠️ после полуночи: если закрываешь вчерашний день — перезапусти с --date $(shift_date "$CLOSE_DATE" -1) или задай day_boundary"
fi

echo "--- 0. STRATEGY REPO VS SERVER ---"
server_lag

echo "--- 1. COMMITS TODAY (filtered) ---"
FOUND=0
for d in "$WORKSPACE_DIR"/*/; do
  [ -d "$d/.git" ] || continue
  commits=$(git -C "$d" log --since="${DAY_WINDOW%%|*}" --until="${DAY_WINDOW##*|}" \
    --oneline --no-merges 2>/dev/null \
    | grep -vE "^[a-f0-9]+ (docs|chore|ci|style|perf|test)(\(|:| )" \
    | grep -vE "memory/|\.claude/rules/|template-sync|backup|reindex" || true)
  if [ -n "$commits" ]; then
    echo "=== $(basename "$d") ==="
    echo "$commits"
    FOUND=1
  fi
done
[ "$FOUND" -eq 0 ] && echo "(no substantive commits on $CLOSE_DATE)"

echo "--- 2. DIRTY REPOS ---"
dirty_scan

echo "--- 3. OPEN SESSIONS LOG ---"
# The log is append-only history (issue #1266): head showed the oldest lines.
# Show today's openings; lines start with "YYYY-MM-DD HH:MM |".
if [ -s "$GOV/inbox/open-sessions.log" ]; then
  grep "^$CLOSE_DATE " "$GOV/inbox/open-sessions.log" || echo "(no sessions opened on $CLOSE_DATE)"
else
  echo "(empty or absent)"
fi

echo "--- 4. MEMORY DRIFT ---"
HITS=""
for m in $(memory_files); do
  H=$(grep -nE "→ ждёт|ждёт|dep:|блокер|blocked:|остановлен|ждёт согласования|waiting on|blocked by" "$m" 2>/dev/null || true)
  [ -n "$H" ] && HITS="$HITS$m:
$H
"
done
if [ -n "$HITS" ]; then echo "$HITS"; else echo "(no drift patterns found)"; fi

echo "--- 5. INDEX HEALTH ---"
IH="$IWE_TEMPLATE/.claude/scripts/check-index-health.py"
if [ -f "$IH" ]; then
  python3 "$IH" 2>&1 | head -60
else
  echo "skip: check-index-health.py not found"
fi

echo "--- 6. LESSON / MEMORY STATS ---"
for m in $(memory_files); do
  [ -f "$m" ] || continue
  LINES=$(wc -l < "$m" | tr -d ' ')
  # issue #1314: the "lessons_" filename grep always counted against a section
  # ("Уроки" in MEMORY.md) that no longer exists under the frontmatter-based
  # memory scheme (memory/memory-lifecycle-spec.md) -- it printed a number but
  # no close protocol ever acted on it. memory-bleed.sh --hot-only is the real,
  # already-wired signal (same one Week/Month Close already run for their own
  # cadence); reuse it here instead of a second, disconnected counter.
  # --hot-only still prints the (unconditional) orphan-files warning before the
  # HOT-limit line when any memory/*.md lacks frontmatter -- a plain "first ###
  # line" grep picked that warning up instead of the HOT status (cold-review).
  BLEED_HOT=$(bash "$IWE_TEMPLATE/scripts/memory-bleed.sh" --hot-only --dir "$(dirname "$m")" 2>/dev/null | grep -E '^### .*HOT-лимит' | head -1)
  echo "MEMORY.md: $LINES lines (flag if >200). ${BLEED_HOT:-memory-bleed.sh: нет данных}"
done

# secrets_vault_enabled from params.yaml: on | off | invalid (missing key = off).
iwe_param_secrets_vault() {
  local v
  v=$(sed -nE 's/^secrets_vault_enabled[[:space:]]*:[[:space:]]*([^#]*).*$/\1/p' "${IWE_ROOT}/params.yaml" 2>/dev/null | head -1 | tr -d "\"' \t\r" | tr '[:upper:]' '[:lower:]')
  case "$v" in
    ''|false|no|off) echo off ;;
    true|yes|on) echo on ;;
    *) echo invalid ;;
  esac
}

echo "--- 7. WAKATIME ---"
# The consumer's HTTP 403 answer in store mode: the stored key is a plugin-only key.
# Its own hint (WAKATIME_OAUTH_TOKEN in the environment) does not reach a consumer
# started by the store, so say what to store instead (live check on a Mac, 13.12).
wakatime_store_hint() {
  case "$1" in
    *"HTTP 403"*) echo "(WakaTime accepts the stored key only as an editor plugin key, so past days are missing: store the key from the file a direct run of scripts/wakatime-day-total.py reads, or WAKATIME_OAUTH_TOKEN under its own name and allow wakatime-day-total with it; see bash scripts/iwe-secret.sh help)" ;;
  esac
}

# Summaries endpoint, not `wakatime-cli --today` (issues #859, #1414):
# scripts/wakatime-day-total.py prints seconds, or a reason in parentheses.
if ! WAKA_PY=$(bash "$SCRIPT_DIR/lib/find-python3.sh" --stdlib-only); then
  echo "(python3 not found — use Neon fallback: domain_event coding_time)"
# WP-529 F290 stage 2: with the secrets store on, the key comes only from the store;
# a store failure does not fall back to the open file. iwe-secret.sh prints its own
# errors on stderr only, so a non-empty stdout is the consumer's answer (seconds or
# a reason in parentheses) and is shown as is, whatever its exit code.
elif [ "$(iwe_param_secrets_vault)" != off ]; then
  if [ "$(iwe_param_secrets_vault)" = invalid ]; then
    echo "(WakaTime: secrets_vault_enabled in params.yaml is neither true nor false; the open file is not read)"
  else
    WAKA_OUT=$(bash "$SCRIPT_DIR/iwe-secret.sh" run wakatime-day-total "$CLOSE_DATE")
    WAKA_RC=$?
    if [ -z "$WAKA_OUT" ]; then
      echo "(WakaTime: the secrets store did not issue the key (code $WAKA_RC), see iwe-secret.sh doctor; the open file is not read)"
    elif [ "$WAKA_RC" -eq 0 ] && printf '%s' "$WAKA_OUT" | grep -qE '^[0-9]+$'; then
      awk -v s="$WAKA_OUT" 'BEGIN { printf "%.2f h (WakaTime summaries, key from the secrets store)\n", s / 3600 }'
    else
      echo "$WAKA_OUT"
      wakatime_store_hint "$WAKA_OUT"
    fi
  fi
elif WAKA_OUT=$("$WAKA_PY" "$SCRIPT_DIR/wakatime-day-total.py" "$CLOSE_DATE"); then
  awk -v s="$WAKA_OUT" 'BEGIN { printf "%.2f h (WakaTime summaries)\n", s / 3600 }'
else
  echo "$WAKA_OUT"
fi

echo "--- 8. PEER SESSIONS TODAY ---"
# #1773: the sessions root (MC-sessions when present), not only $GOV/sessions.
# shellcheck source=lib/common.sh
. "$SCRIPT_DIR/lib/common.sh"
SESSIONS_INDEX="$(iwe_sessions_dir "$GOV" 2>/dev/null || printf '%s' "$GOV/sessions")/00-index.md"
if [ -f "$SESSIONS_INDEX" ]; then
  grep "$CLOSE_DATE" "$SESSIONS_INDEX" || echo "(none on $CLOSE_DATE)"
else
  echo "(no sessions index: $SESSIONS_INDEX)"
fi

echo "--- 9. DAYPLANS IN current/ (to archive) ---"
ls "$GOV/current/"DayPlan*.md 2>/dev/null || echo "(none — already archived)"

echo "--- 10. DONE WP CONTEXTS IN inbox/ (to archive) ---"
# ^status matches only the top-level frontmatter key; indented phase entries
# don't count. Both layouts supported: inbox/WP-N.md and inbox/WP-N/WP-N.md.
grep -lE "^status: (done|closed)" "$GOV/inbox/"WP-*.md "$GOV/inbox/"WP-*/WP-*.md 2>/dev/null || echo "(none)"

echo "--- 11. WEEKREPORT ---"
ls "$GOV/current/"WeekReport*.md 2>/dev/null || echo "(absent — fallback: write day facts to WeekPlan, flag for split)"

echo "--- 12. NEW LETTERS TO WPS ---"
LETTER_NOTES=$(mktemp)
if LETTERS=$(bash "$SCRIPT_DIR/wp-inbox.sh" pending --repo "$GOV" 2>"$LETTER_NOTES"); then
  [ -z "$LETTERS" ] && echo "(none)"
  # A mailbox in a second folder of the same WP is not read; the mailbox program names it on stderr.
  sed -n 's/^wp-inbox: \(.*две папки.*\)$/⚠️ \1/p' "$LETTER_NOTES"
  while IFS=$'\t' read -r wp count oldest; do
    [ -n "$wp" ] && echo "$wp: новых писем $count, старейшее от $oldest"
  done <<< "$LETTERS"
else
  echo "⚠️ ящики писем прочитать не удалось: bash \"$SCRIPT_DIR/wp-inbox.sh\" pending --repo \"$GOV\""
fi
rm -f "$LETTER_NOTES"

echo "--- 13. FACTS OF THE DAY (records of programs) ---"
day_facts

echo "=== END DIGEST ==="
