#!/usr/bin/env bash
# behaviour-report.sh
# see DP.SC.026 (agent behavior monitoring), WP-229 Phase 8
# Pattern aggregator: reads gate_log + all incident-logs → summary by P{N}.
#
# Supports two formats:
#   (A) JSON payload from auto-detectors: {"payload": {"pattern": "P1_not_capturing"}}
#   (B) YAML block from manual entries:   pattern: P5
#
# Usage:
#   behaviour-report.sh [--period YYYY-MM] [--threshold N] [--json]
#
#   --period YYYY-MM   period (default: current month)
#   --threshold N      threshold for the "create a detector" recommendation (default: 3)
#   --json             output as JSON instead of text

set -uo pipefail
export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"

# Load unified environment: WORKSPACE_DIR, IWE_ROOT, IWE_SCRIPTS, etc.
LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./iwe-env-bootstrap.sh
source "$LIB_DIR/iwe-env-bootstrap.sh" || exit 1
PERIOD=$(date +%Y-%m)
THRESHOLD=3
OUTPUT_JSON=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --period) PERIOD="$2"; shift 2 ;;
    --threshold) THRESHOLD="$2"; shift 2 ;;
    --json) OUTPUT_JSON=1; shift ;;
    *) shift ;;
  esac
done

# Temporary files for aggregation (key=pattern, value=count via sort|uniq -c)
TMP_GATE_ALL=$(mktemp /tmp/br_gate_all.XXXX)
TMP_GATE_FIRED=$(mktemp /tmp/br_gate_fired.XXXX)
TMP_INCIDENTS=$(mktemp /tmp/br_incidents.XXXX)
TMP_STYLE=$(mktemp /tmp/br_style.XXXX)
trap "rm -f $TMP_GATE_ALL $TMP_GATE_FIRED $TMP_INCIDENTS $TMP_STYLE" EXIT

# --- Step 1: gate_log ---
GATE_LOG="$IWE_ROOT/.claude/logs/gate_log.jsonl"
if [ -f "$GATE_LOG" ]; then
  while IFS= read -r line; do
    ts=$(echo "$line" | jq -r '.ts // empty' 2>/dev/null)
    [[ "$ts" != "${PERIOD}"* ]] && continue
    pat=$(echo "$line" | jq -r '.pattern // empty' 2>/dev/null)
    [ -z "$pat" ] && continue
    fired=$(echo "$line" | jq -r '.fired // "false"' 2>/dev/null)
    echo "$pat" >> "$TMP_GATE_ALL"
    [ "$fired" = "true" ] && echo "$pat" >> "$TMP_GATE_FIRED"
  done < "$GATE_LOG"
fi

# --- Step 2: all incident-log files ---
while IFS= read -r logfile; do
  [ -f "$logfile" ] || continue

  # Format A: JSON  "pattern": "P1_not_capturing"
  grep -o '"pattern"[[:space:]]*:[[:space:]]*"[^"]*"' "$logfile" 2>/dev/null \
    | sed 's/.*"pattern"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' \
    >> "$TMP_INCIDENTS" || true

  # Format B: YAML  pattern: P5  (indented or not; may be "P2, P5 (×3)")
  grep -E 'pattern:[[:space:]]*P[0-9]' "$logfile" 2>/dev/null \
    | grep -oE 'P[0-9]+[a-zA-Z_]*' \
    >> "$TMP_INCIDENTS" || true

done < <(find "$IWE_ROOT" -name "incident-log-${PERIOD}.md" -not -path "*/.git/*" 2>/dev/null)

# --- Step 3: counting ---
# Function: count pattern in file
count_pat() {
  local pat="$1" file="$2"
  [ -f "$file" ] || { echo "0"; return; }
  local n
  n=$(grep -c "^${pat}$" "$file" 2>/dev/null) || n=0
  echo "${n:-0}"
}

# --- Step 5: style-violations.log + agent-fault registry (issue #1715) ---
# The weekly questionnaire (memory/r-questionnaire.md) reads this report, but two
# behavior journals never reached it: the response-style violation log and the
# private agent-fault registry. Expose both here so repeated issues surface
# before the detector threshold is hit elsewhere.
STYLE_LOGS=()
[ -f "${HOME}/.claude/logs/style-violations.log" ] && STYLE_LOGS+=("${HOME}/.claude/logs/style-violations.log")
[ -f "${HOME}/.iwe/style-violations.log" ] && STYLE_LOGS+=("${HOME}/.iwe/style-violations.log")

STYLE_RULES=""   # "A1=2 A10=1 ..." for text
STYLE_JSON="{}"  # {"A1":2,...} for JSON
if [ ${#STYLE_LOGS[@]} -gt 0 ]; then
  for f in "${STYLE_LOGS[@]}"; do
    # violation line: "TIMESTAMP | AGENT | RULE | DESC | EXAMPLE" — field 3 is the rule code
    # (A1, R3, or dotted like L0.4 from scripts/style-check-post-run.sh).
    # Only lines whose first field (timestamp) starts with the requested period count.
    awk -F'|' -v p="$PERIOD" 'index($1, p)==1 {r=$3; gsub(/^[ \t]+|[ \t]+$/, "", r); if (r ~ /^[A-Z]+[0-9]*(\.[0-9]+)*$/) print r}' "$f" 2>/dev/null >> "$TMP_STYLE" || true
  done
  if [ -s "$TMP_STYLE" ]; then
    STYLE_RULES=$(sort "$TMP_STYLE" | uniq -c | awk '{printf "%s=%s ", $2, $1}')
    STYLE_JSON=$(sort "$TMP_STYLE" | uniq -c | awk 'BEGIN{printf "{"} {if(n++) printf ","; printf "\"%s\":%d", $2, $1} END{printf "}"}')
  fi
fi

STYLE_CHECKS_N=""
STYLE_CHECKS_LOG="${HOME}/.claude/logs/style-checks-total.log"
if [ -f "$STYLE_CHECKS_LOG" ]; then
  # denominator: count only lines whose first field (timestamp) starts with the period.
  STYLE_CHECKS_N=$(awk -F'|' -v p="$PERIOD" 'index($1, p)==1 {n++} END{print n+0}' "$STYLE_CHECKS_LOG" 2>/dev/null)
fi

AF_SCRIPT="$IWE_SCRIPTS/agent-fault/iwe_checklist_memory.py"
AF_OUT=""
AF_JSON="[]"
if [ -f "$AF_SCRIPT" ] && command -v python3 >/dev/null 2>&1; then
  AF_OUT=$(python3 "$AF_SCRIPT" escalation-check --threshold "$THRESHOLD" 2>/dev/null) || AF_OUT=""
fi
# escalation-check prints a "No active faults ..." line when nothing qualifies;
# only its "Agent Fault Escalation" header means there are faults to report.
AF_HAS_DATA=0
case "$AF_OUT" in "Agent Fault Escalation"*) AF_HAS_DATA=1 ;; esac
if [ "$AF_HAS_DATA" = "1" ] && command -v jq >/dev/null 2>&1; then
  AF_JSON=$(printf '%s\n' "$AF_OUT" | jq -R . | jq -s . 2>/dev/null) || AF_JSON="[]"
fi

print_style_text() {
  echo ""
  echo "--- Стиль (style-violations.log) ---"
  if [ ${#STYLE_LOGS[@]} -eq 0 ]; then
    echo "  нет журнала нарушений стиля"
    return
  fi
  if [ -n "$STYLE_RULES" ]; then
    echo "  правила: $STYLE_RULES"
  else
    echo "  правила: (нарушений не записано)"
  fi
  if [ -n "$STYLE_CHECKS_N" ]; then
    echo "  проверено ходов (denominator): $STYLE_CHECKS_N"
  fi
}

print_af_text() {
  echo ""
  echo "--- Реестр ошибок агента (escalation ≥${THRESHOLD}, за всё время, не только ${PERIOD}) ---"
  if [ -n "$AF_OUT" ]; then
    printf '%s\n' "$AF_OUT"
  else
    echo "  (реестр ошибок агента недоступен или пуст)"
  fi
}

# Collect the list of all unique patterns
ALL_PATS=$(cat "$TMP_GATE_ALL" "$TMP_GATE_FIRED" "$TMP_INCIDENTS" 2>/dev/null \
  | sort -u)

# Whether the style and agent-fault sections carry any data for this run:
# the report is "empty" only when patterns, style and fault registry are all empty.
# Data means lines FOR the period, not the mere existence of a log file.
STYLE_HAS_DATA=0
[ -n "$STYLE_RULES" ] && STYLE_HAS_DATA=1
[ -n "$STYLE_CHECKS_N" ] && [ "$STYLE_CHECKS_N" != "0" ] && STYLE_HAS_DATA=1

if [ -z "$ALL_PATS" ]; then
  if [ "$OUTPUT_JSON" = "1" ]; then
    echo "{\"period\":\"$PERIOD\",\"patterns\":[],\"recommendations\":[],\"style_violations\":${STYLE_JSON},\"style_checks_total\":${STYLE_CHECKS_N:-0},\"agent_fault_escalation\":${AF_JSON}}"
  else
    echo "behaviour-report: нет паттернов за $PERIOD"
    print_style_text
    print_af_text
  fi
  if [ "$STYLE_HAS_DATA" = "1" ] || [ "$AF_HAS_DATA" = "1" ]; then
    exit 0
  fi
  exit 1
fi

# --- Step 4: summary ---
INCIDENT_FILE_COUNT=$(find "$IWE_ROOT" -name "incident-log-${PERIOD}.md" \
  -not -path "*/.git/*" 2>/dev/null | wc -l | tr -d ' ')

if [ "$OUTPUT_JSON" = "1" ]; then
  # JSON output
  PATTERNS_ARR="["
  RECS_ARR="["
  first_p=1
  first_r=1

  while IFS= read -r pat; do
    [ -z "$pat" ] && continue
    gate_total=$(count_pat "$pat" "$TMP_GATE_ALL")
    gate_fired=$(count_pat "$pat" "$TMP_GATE_FIRED")
    incidents=$(count_pat "$pat" "$TMP_INCIDENTS")
    total=$(( gate_fired + incidents ))

    [ "$first_p" = "0" ] && PATTERNS_ARR+=","
    PATTERNS_ARR+="{\"pattern\":\"$pat\",\"gate_total\":$gate_total,\"gate_fired\":$gate_fired,\"incidents\":$incidents,\"total\":$total}"
    first_p=0

    # Recommendations
    rec_code=""
    if [ "$gate_total" -gt 0 ]; then
      fp=$(( gate_total - gate_fired ))
      fp_rate=$(( fp * 100 / gate_total ))
      if [ "$fp_rate" -gt 10 ]; then
        rec_code="revert_gate"
      fi
    fi
    if [ -z "$rec_code" ] && [ "$total" -ge "$THRESHOLD" ]; then
      case "$pat" in
        P1*|P3*|P9*) rec_code="ok" ;;
        *) rec_code="create_detector" ;;
      esac
    fi

    if [ "$rec_code" = "create_detector" ]; then
      [ "$first_r" = "0" ] && RECS_ARR+=","
      RECS_ARR+="{\"pattern\":\"$pat\",\"action\":\"$rec_code\",\"total\":$total}"
      first_r=0
    fi
  done <<< "$ALL_PATS"

  PATTERNS_ARR+="]"
  RECS_ARR+="]"
  echo "{\"period\":\"$PERIOD\",\"threshold\":$THRESHOLD,\"patterns\":${PATTERNS_ARR},\"recommendations\":${RECS_ARR},\"style_violations\":${STYLE_JSON},\"style_checks_total\":${STYLE_CHECKS_N:-0},\"agent_fault_escalation\":${AF_JSON}}"

else
  # Text output
  echo "=== Behaviour Report: ${PERIOD} (порог: ≥${THRESHOLD} → детектор) ==="
  echo ""
  printf "%-30s %10s %12s %11s  %s\n" "Паттерн" "gate/fired" "incidents" "итого" "Статус"
  printf "%-30s %10s %12s %11s  %s\n" "-------" "----------" "---------" "-----" "------"

  while IFS= read -r pat; do
    [ -z "$pat" ] && continue
    gate_total=$(count_pat "$pat" "$TMP_GATE_ALL")
    gate_fired=$(count_pat "$pat" "$TMP_GATE_FIRED")
    incidents=$(count_pat "$pat" "$TMP_INCIDENTS")
    total=$(( gate_fired + incidents ))

    # Status
    status=""
    if [ "$gate_total" -gt 0 ]; then
      fp=$(( gate_total - gate_fired ))
      fp_rate=$(( fp * 100 / gate_total ))
      if [ "$fp_rate" -gt 10 ]; then
        status="⚠️  FP ${fp_rate}% → откатить гейт"
      fi
    fi
    if [ -z "$status" ] && [ "$total" -ge "$THRESHOLD" ]; then
      case "$pat" in
        P1*|P3*|P9*) status="✅ детектор активен" ;;
        *)            status="🔴 создать детектор!" ;;
      esac
    fi
    if [ -z "$status" ]; then
      status="📊 копим (${total}/${THRESHOLD})"
    fi

    printf "%-30s %10s %12s %11s  %s\n" \
      "$pat" "${gate_fired}/${gate_total}" "$incidents" "$total" "$status"
  done <<< "$ALL_PATS"

  echo ""
  echo "Источники: gate_log + ${INCIDENT_FILE_COUNT} incident-log файл(ов) в ~/IWE/"
  echo "Запустить: ~/.claude/lib/behaviour-report.sh [--period YYYY-MM] [--threshold N] [--json]"

  print_style_text
  print_af_text
fi

exit 0
