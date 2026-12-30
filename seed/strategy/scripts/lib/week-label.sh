#!/usr/bin/env bash
# SNAPSHOT — synced manually via script-promote.sh from FMT-exocortex-template/scripts/. Do not edit here directly.
# week-label.sh — the week label (number + first day) of the week containing a day.
#
# Sourced by day-open-scaffold.sh and day-open-pipeline.sh (one rule, two callers).
#
# issue #1820: the week label used to be the ISO number only (`%V`), so an
# installation with its own week numbering (`current/WeekPlan W11 2026-12-07.md`
# while ISO says W50) got silently empty week sections and no yesterday summary,
# and Day Open's Sunday-night "week closed?" guard looked for a WeekReport name that
# never existed. The label now comes from the WeekPlan whose week contains the day:
# the date in its name is the first day, the week covers that date and the next six.
# Only when no such plan exists does the ISO number stand in.
#
# Portable: bash 3.2, BSD date (macOS) and GNU date (Linux).

# Prints the Y-m-d date $1 shifted by $2 days ("+6", "-3").
_iwe_add_days() {
  date -j -v"$2"d -f "%Y-%m-%d" "$1" "+%Y-%m-%d" 2>/dev/null \
    || date -d "$1 $2 days" "+%Y-%m-%d" 2>/dev/null
}

# resolve_week_label <day> [governance-dir]
# Prints "<number> <first day> <plan|iso>" for the week containing <day>.
# The governance directory defaults to $IWE/${IWE_GOVERNANCE_REPO:-DS-strategy}.
resolve_week_label() {
  local day="$1" gov="${2:-}" f base start end num dow
  local re='^WeekPlan W([0-9]+) ([0-9]{4}-[0-9]{2}-[0-9]{2})'
  [ -n "$gov" ] || gov="${IWE:-}/${IWE_GOVERNANCE_REPO:-DS-strategy}"
  for f in "$gov/current"/WeekPlan\ W*.md "$gov/archive/week-plans"/WeekPlan\ W*.md; do
    [ -f "$f" ] || continue
    base="${f##*/}"
    [[ "$base" =~ $re ]] || continue
    num="${BASH_REMATCH[1]}"
    start="${BASH_REMATCH[2]}"
    [[ "$start" > "$day" ]] && continue
    end=$(_iwe_add_days "$start" +6) || continue
    [[ "$end" < "$day" ]] && continue
    printf '%s %s plan\n' "$num" "$start"
    return 0
  done
  num=$(date -j -f "%Y-%m-%d" "$day" "+%V" 2>/dev/null || date -d "$day" "+%V" 2>/dev/null) || return 1
  dow=$(date -j -f "%Y-%m-%d" "$day" "+%u" 2>/dev/null || date -d "$day" "+%u" 2>/dev/null) || return 1
  start=$(_iwe_add_days "$day" "-$((dow - 1))") || return 1
  printf '%s %s iso\n' "$num" "$start"
}

# resolve_week_plan_file <day> [governance-dir]
# Prints the current/ WeekPlan file of the week containing <day>: the plan whose
# name carries that week's first day ("WeekPlan W<N> <day>…" or the night-cycle
# "WeekPlan <year>-W<N> <day>…"), else an undated "WeekPlan W<N>.md" /
# "WeekPlan W<N> <suffix>.md" for the resolved number, with or without a leading
# zero (ISO gives "05", the strategy session writes "W5"). A plan whose name
# carries another date is never taken; probe copies and the seed placeholder
# (still "[заполняется на первой стратегической сессии]") are skipped.
# Exit 1 and no output when there is no such plan.
#
# WP-529 N9 (0.43.2 tester): day-open step 7a3 and the pipeline's week sync took
# the newest "WeekPlan *" file, so a new installation fed the seed
# "WeekPlan W1.md" to the week sync. Both now resolve the plan here.
resolve_week_plan_file() {
  local day="$1" gov="${2:-}" num start source f n base
  local any_date='[0-9]{4}-[0-9]{2}-[0-9]{2}'
  local seed_mark='[заполняется на первой стратегической сессии]'
  [ -n "$gov" ] || gov="${IWE:-}/${IWE_GOVERNANCE_REPO:-DS-strategy}"
  read -r num start source <<< "$(resolve_week_label "$day" "$gov")"
  [ -n "${num:-}" ] || return 1
  for n in "$num" "${num#0}"; do
    for f in "$gov/current/WeekPlan W${n} ${start}"*.md "$gov/current/WeekPlan "*"-W${n} ${start}"*.md \
             "$gov/current/WeekPlan W${n}.md" "$gov/current/WeekPlan W${n} "*.md; do
      [ -f "$f" ] || continue
      base="${f##*/}"
      case "$base" in *'(probe)'*) continue ;; esac
      # A name with a date is this week's plan only when the date is its first day.
      if [[ "$base" =~ $any_date ]] && [[ "$base" != *"${start}"* ]]; then
        continue
      fi
      grep -qF -- "$seed_mark" "$f" 2>/dev/null && continue
      printf '%s\n' "$f"
      return 0
    done
  done
  return 1
}

# find_week_plan <governance-dir>
# Prints the plan a WP is written into or marked done in: the plan of the current week, else the one
# with the latest date in its name (before the week is planned there is only the old one), else the
# last by name (a new installation has only the seed plan, without a date). By name alone W9 beats
# W10, and W53 beats W1 after the New Year. No output when there is none.
find_week_plan() {
  resolve_week_plan_file "$(date +%Y-%m-%d)" "$1" && return 0
  local f date date_in_name='[0-9]{4}-[0-9]{2}-[0-9]{2}'
  for f in "$1/current/WeekPlan"*.md; do
    [ -f "$f" ] || continue
    case "$f" in *'(probe)'*) continue ;; esac
    date="0000-00-00"
    [[ "${f##*/}" =~ $date_in_name ]] && date="${BASH_REMATCH[0]}"
    printf '%s\t%s\n' "$date" "$f"
  done | sort -r | head -1 | cut -f2-
}

# Run as a program, for callers outside bash (the agent's shell may be zsh):
#   bash week-label.sh plan-file <day> [governance-dir]
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  case "${1:-}" in
    plan-file) shift; resolve_week_plan_file "$@"; exit $? ;;
    *) echo "usage: bash week-label.sh plan-file <day> [governance-dir]" >&2; exit 2 ;;
  esac
fi
