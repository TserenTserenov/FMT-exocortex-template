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
# "WeekPlan <year>-W<N> <day>…"), else "WeekPlan W<N>.md" or
# "WeekPlan W<N> <anything>.md" for the resolved number; probe copies are skipped.
# Exit 1 and no output when there is no such plan.
#
# WP-529 N9 (0.43.2 tester): day-open step 7a3 took the newest "WeekPlan *" file,
# so on a new installation it read the seed "WeekPlan W1.md" while the scaffold,
# by resolve_week_label, found no plan for the week. Both now use this one rule.
resolve_week_plan_file() {
  local day="$1" gov="${2:-}" num start source f
  [ -n "$gov" ] || gov="${IWE:-}/${IWE_GOVERNANCE_REPO:-DS-strategy}"
  read -r num start source <<< "$(resolve_week_label "$day" "$gov")"
  [ -n "${num:-}" ] || return 1
  for f in "$gov/current/WeekPlan W${num} ${start}"*.md "$gov/current/WeekPlan "*"-W${num} ${start}"*.md \
           "$gov/current/WeekPlan W${num}.md" "$gov/current/WeekPlan W${num} "*.md; do
    [ -f "$f" ] || continue
    case "${f##*/}" in *'(probe)'*) continue ;; esac
    printf '%s\n' "$f"
    return 0
  done
  return 1
}
