#!/usr/bin/env bash
# routing: helper  skill=day-close  called-by=day-close
# see DP.SC.159, DP.ROLE.059
# week-report-ensure.sh — create the paired skeleton of `WeekReport W{N} YYYY-MM-DD.md`
# for the current week when it does not exist yet (issue #886).
#
# Why: day-close appends a summary of every day to the WeekReport (steps 2f/9b),
# but nothing created the file before the end of the week, so the first days
# fell back into the WeekPlan and left with it into the archive. The first
# Day Close of a week now creates the skeleton; the nightly week-review and
# `/week-close` append their "Итоги W{N}" section to the same file.
#
# Usage:
#   week-report-ensure.sh [--date YYYY-MM-DD] [--governance-dir <path>]
#
# --date picks the week that contains that day (default: today). Day Close after
# midnight or the first Day Close after a pause passes the day being closed.
# The week label comes from lib/week-label.sh (the WeekPlan of that week, else ISO),
# not from "the newest WeekPlan". A missing WeekPlan no longer skips the report:
# the skeleton is created with a note that the plan is absent (issue #1855, point 1).
#
# Output (one line, machine-readable): WEEKREPORT: created|exists|skipped <path or reason>
# Exit: 0 always for the three states above (never blocks Day Close), 2 on bad usage.

set -uo pipefail

GOV_DIR=""
DAY=""
while [ $# -gt 0 ]; do
    case "$1" in
        --governance-dir|--date)
            # A flag without a value must not loop: "shift 2" fails on one argument.
            [ $# -ge 2 ] || { echo "missing value for $1 (usage: week-report-ensure.sh [--date YYYY-MM-DD] [--governance-dir <path>])" >&2; exit 2; }
            if [ "$1" = "--date" ]; then DAY="$2"; else GOV_DIR="$2"; fi
            shift 2 ;;
        *) echo "unknown argument: $1" >&2; exit 2 ;;
    esac
done

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=lib/week-label.sh
. "$HERE/lib/week-label.sh" || { echo "WEEKREPORT: skipped lib/week-label.sh not found"; exit 0; }

[ -n "$DAY" ] || DAY=$(date +%Y-%m-%d)
if ! [[ "$DAY" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || ! _iwe_add_days "$DAY" +0 >/dev/null; then
    echo "invalid --date (expected YYYY-MM-DD): $DAY" >&2
    exit 2
fi

if [ -z "$GOV_DIR" ]; then
    ROOT="${IWE_WORKSPACE:-${WORKSPACE_DIR:-$HOME/IWE}}"
    GOV_DIR="$ROOT/${IWE_GOVERNANCE_REPO:-DS-strategy}"
fi
CURRENT="$GOV_DIR/current"

if [ ! -d "$CURRENT" ]; then
    echo "WEEKREPORT: skipped no current/ in $GOV_DIR"
    exit 0
fi

# Week of $DAY: number and first day (WeekPlan name if one exists, else ISO).
read -r NUM START _SRC <<< "$(resolve_week_label "$DAY" "$GOV_DIR")"
if [ -z "${NUM:-}" ] || [ -z "${START:-}" ]; then
    echo "WEEKREPORT: skipped cannot resolve the week of $DAY"
    exit 0
fi
WEEK="W${NUM#0}"                                   # ISO gives "05", plans use "W5"
STEM="$WEEK $START"

# An existing report counts only when its date lies inside this week
# (first day .. first day + 6): a leftover of the same number from another year
# is not this week's report.
END=$(_iwe_add_days "$START" +6) || { echo "WEEKREPORT: skipped cannot resolve the week of $DAY"; exit 0; }
EXISTING=""
for n in "$NUM" "${NUM#0}"; do
    while IFS= read -r f; do
        [ -n "$f" ] || continue
        fd="${f##* }"; fd="${fd%.md}"
        [[ "$fd" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || continue
        if [[ ! "$fd" < "$START" ]] && [[ ! "$fd" > "$END" ]]; then EXISTING="$f"; fi
    done < <(find "$CURRENT" -maxdepth 1 -type f -name "WeekReport W${n} [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9].md" | sort)
    [ -n "$EXISTING" ] && break
done
if [ -n "$EXISTING" ]; then
    echo "WEEKREPORT: exists $EXISTING"
    exit 0
fi

TARGET="$CURRENT/WeekReport $STEM.md"
{
    printf -- '---\n'
    printf 'type: week-report\n'
    printf 'week: %s\n' "$WEEK"
    printf 'created: %s\n' "$(date +%Y-%m-%d)"
    printf -- '---\n\n'
    printf '# WeekReport %s\n\n' "$WEEK"
    printf '> Факты недели (WP-297: WeekPlan = намерения, WeekReport = факты). Сводки дней дописывает Day Close (шаги 2f/9b), итог недели дописывает week-review.\n\n'
    if ! resolve_week_plan_file "$DAY" "$GOV_DIR" >/dev/null 2>&1; then
        printf '> WeekPlan этой недели (%s) не найден: отчёт создан без парного плана.\n\n' "$START"
    fi
    printf '## Итоги %s\n\n' "$WEEK"
    printf '_Сводки дней ниже, обратная хронология._\n'
} > "$TARGET" || { echo "WEEKREPORT: skipped cannot write $TARGET"; exit 0; }

echo "WEEKREPORT: created $TARGET"
exit 0
