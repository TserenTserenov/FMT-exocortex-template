#!/bin/bash
# codex-peer-adapter.sh — Codex CLI (ChatGPT) adapter for peer-conversation.sh.
# Sibling of kimi-peer-adapter.sh (same PII/.agentigore/content-filter reuse,
# same exit-code contract) — second peer-agent vendor, issue #296.
#
# Not ported from kimi-peer-adapter.sh in this first cut (parity gap, ok for now):
#   - IWE_PEER_DIFF (session-state diff) — optional feature, default off
#   - IWE_PEER_INLINE (inline files into prompt) — optional feature, default off
#
# Env overrides:
#   CODEX_BIN     — override codex binary path
#   IWE_TEMPLATE  — path to FMT-exocortex-template for optional Hindsight retain
#   IWE_PEER_LOCK_DIR, IWE_HINDSIGHT_RETAIN — same as kimi-peer-adapter.sh
#   CODEX_PEER_REASONING_EFFORT — model_reasoning_effort passed to `codex exec`
#     via -c (default: medium). Overrides whatever ~/.codex/config.toml sets
#     globally (found live 2026-08-20: a host-wide "ultra" default made every
#     peer-turn slow enough to outrun the caller's own tool-level timeout,
#     misread as "codex returned empty output" — it was still thinking).
#   CODEX_PEER_TIMEOUT_SEC — internal watchdog deadline in seconds (default:
#     270). Deliberately shorter than the peer-conversation contract's
#     documented "5 minutes" (SKILL.md §3.1) so the adapter's own timeout
#     fires first and leaves time to write diagnostics before any outer
#     caller-side deadline would kill the whole tree less gracefully.
#
# Exit codes (same contract as kimi-peer-adapter.sh):
#   0 — OK
#   1 — general error (codex not found, args, timeout, empty output)
#   2 — .agentigore filter violation (Python filter error)
#   3 — PII Hard Block
#   4 — --add-dir too large (>100MB or >5000 files)
#   5 — peer session already running (pidfile lock)

set -uo pipefail

IWE_TEMPLATE="${IWE_TEMPLATE:-$HOME/IWE/FMT-exocortex-template}"
TEMPLATE_SCRIPTS="$IWE_TEMPLATE/scripts"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# The reply is read by this adapter, not by the pilot: the style guard inside the
# vendor CLI must not ask for a rewrite (WP-388 Phase 24). Same line in claude/kimi adapters.
# Codex loads the project hook only when the working directory is an IWE checkout
# (e.g. --add-dir of the IWE root), so this is a safety net for that call shape.
export IWE_STYLE_CONTEXT=peer

# === Codex binary auto-detect: env override → PATH → VS Code extension (bundled, versioned dir) ===
# The ChatGPT desktop app ships a newer Codex than the PATH install (0.169 vs 0.155
# on 23.11: the old one rejects the model from ~/.codex/config.toml), so it goes first.
# IWE_CHATGPT_APP_CODEX names the same place for scripts/peer-fanout.sh and its tests.
CHATGPT_APP_CODEX="${IWE_CHATGPT_APP_CODEX:-/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex}"
if [ -z "${CODEX_BIN:-}" ] && [ -x "$CHATGPT_APP_CODEX" ]; then
  CODEX_BIN="$CHATGPT_APP_CODEX"
fi
CODEX_BIN="${CODEX_BIN:-$(command -v codex 2>/dev/null || true)}"
if [ -z "$CODEX_BIN" ]; then
  for base in \
    "$HOME/.vscode/extensions" \
    "$HOME/.vscode-server/extensions" \
    "$HOME/.cursor/extensions"; do
    [ -d "$base" ] || continue
    candidate=$(ls -d "$base"/openai.chatgpt-*/bin/*/codex 2>/dev/null | sort -V | tail -1)
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then
      CODEX_BIN="$candidate"
      break
    fi
  done
fi

if [ -z "$CODEX_BIN" ] || [ ! -x "$CODEX_BIN" ]; then
  echo "ERROR: codex binary not found. Install the 'ChatGPT' (Codex) VS Code extension or set CODEX_BIN env var." >&2
  echo "  Looked in: PATH, ~/.vscode/extensions/openai.chatgpt-*/bin/*/codex (and .vscode-server/.cursor variants)" >&2
  exit 1
fi

# The three safety filters travel with the adapter. Refuse the peer call if a
# local copy is absent; an absent map must never silently disable filtering.
for FILTER_FILE in peer-adapter-filter.py content-filter-apply.py content-filter-map.txt; do
  if [ ! -s "$SCRIPT_DIR/$FILTER_FILE" ]; then
    echo "ABORT: required local peer filter missing or empty: $SCRIPT_DIR/$FILTER_FILE" >&2
    exit 2
  fi
done

# Auto-source OpenRouter key (hosts without a ChatGPT login route codex
# through OpenRouter, see reference_codex_peer_openrouter_linux.md).
CODEX_USES_OPENROUTER=false
grep -q '^env_key = "OPENROUTER_API_KEY"' "$HOME/.codex/config.toml" 2>/dev/null && CODEX_USES_OPENROUTER=true

if [ -z "${OPENROUTER_API_KEY:-}" ] && [ "$CODEX_USES_OPENROUTER" = true ]; then
  OPENROUTER_KEY_FILE="$HOME/.secrets/openrouter_key.env"
  if [ -f "$OPENROUTER_KEY_FILE" ]; then
    set -a
    # shellcheck disable=SC1090
    source "$OPENROUTER_KEY_FILE"
    set +a
  fi
fi

ADD_DIRS=()
MODEL_ARG=()

# WP-516 Phase 5: cross-vendor whitelist (§0в.1) = {-p, --model, --add-dir}.
# An unknown flag is an explicit error, not a silent ignore: otherwise the requested
# mode (e.g. a security one) may fail to apply unnoticed by the caller.
# --permission-mode is excluded from the whitelist: it can weaken the read-only
# guarantee of the sandbox; the claude adapter always rejects it (exit 64).
while [[ $# -gt 0 ]]; do
  case "$1" in
    -p)                shift ;;
    --model)
      [ $# -ge 2 ] || { echo "ERROR: --model requires a value" >&2; exit 1; }
      MODEL_ARG=("--model" "$2"); shift 2 ;;
    --add-dir)
      [ $# -ge 2 ] || { echo "ERROR: --add-dir requires a value" >&2; exit 1; }
      ADD_DIRS+=("$2"); shift 2 ;;
    *)
      echo "ERROR: unknown flag '$1'. Known: -p, --model, --add-dir" >&2
      exit 1
      ;;
  esac
done

if [ ${#MODEL_ARG[@]} -ge 2 ]; then
  case "${MODEL_ARG[1]-}" in
    sonnet|opus|haiku|claude-*) MODEL_ARG=() ;;
  esac
fi

# === Filtering --add-dir via .agentigore + PII sanity-check (neighboring copies) ===

FILTERED_DIRS=()
# `-t template` is BSD/GNU compatible in practice but its exact semantics
# differ (docs/PLATFORM-COMPAT.md) — a fully-qualified template path avoids
# `-t` entirely and is identical on both.
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/codex-peer-XXXXXX")

MERGED_AGENTIGORE="$TMP_ROOT/.agentigore"
: > "$MERGED_AGENTIGORE"
[ -f "$HOME/.iwe/.agentigore" ] && cat "$HOME/.iwe/.agentigore" >> "$MERGED_AGENTIGORE"

for ADD_DIR in "${ADD_DIRS[@]+"${ADD_DIRS[@]}"}"; do
  [ ! -d "$ADD_DIR" ] && continue
  GIT_ROOT=$(git -C "$ADD_DIR" rev-parse --show-toplevel 2>/dev/null || true)
  [ -n "$GIT_ROOT" ] && [ -f "$GIT_ROOT/.agentigore" ] && cat "$GIT_ROOT/.agentigore" >> "$MERGED_AGENTIGORE"
  [ -f "$ADD_DIR/.agentigore" ] && cat "$ADD_DIR/.agentigore" >> "$MERGED_AGENTIGORE"
done

# === Fail-fast on size ===
for ADD_DIR in "${ADD_DIRS[@]+"${ADD_DIRS[@]}"}"; do
  [ ! -d "$ADD_DIR" ] && continue
  SIZE_MB=$(du -sm "$ADD_DIR" 2>/dev/null | awk '{print $1}')
  FILES=$(find "$ADD_DIR" -type f 2>/dev/null | wc -l | tr -d ' ')
  if [ "${SIZE_MB:-0}" -gt 100 ] || [ "${FILES:-0}" -gt 5000 ]; then
    echo "ABORT: --add-dir $ADD_DIR too large (${SIZE_MB}MB / ${FILES} files; limit 100MB/5000)" >&2
    exit 4
  fi
done

# === Filtering via Python fnmatch + PII sanity-check (local peer-adapter-filter.py) ===
for ADD_DIR in "${ADD_DIRS[@]+"${ADD_DIRS[@]}"}"; do
  [ ! -d "$ADD_DIR" ] && continue
  CLEAN_DIR="$TMP_ROOT/$(basename "$ADD_DIR")"
  mkdir -p "$CLEAN_DIR"

  AGENTIGORE_FILE="$MERGED_AGENTIGORE" SRC_DIR="$ADD_DIR" DST_DIR="$CLEAN_DIR" \
    python3 "$SCRIPT_DIR/peer-adapter-filter.py"
  RC=$?
  if [ $RC -eq 3 ]; then
    exit 3
  elif [ $RC -ne 0 ]; then
    echo "ABORT: filter failed with code $RC" >&2
    exit 2
  fi

  FILTERED_DIRS+=("--add-dir" "$CLEAN_DIR")
done

# === Content-filter guard (local copy of content-filter-map.txt) ===
PROMPT_FILE="$TMP_ROOT/peer-prompt.in"
cat > "$PROMPT_FILE"

CONTENT_FILTER_MAP="$SCRIPT_DIR/content-filter-map.txt"
if python3 "$SCRIPT_DIR/content-filter-apply.py" "$CONTENT_FILTER_MAP" \
     --strict-map < "$PROMPT_FILE" > "$PROMPT_FILE.filtered" 2>/dev/null \
   && [ -s "$PROMPT_FILE.filtered" ]; then
  PROMPT_FILE="$PROMPT_FILE.filtered"
else
  echo "ABORT: local peer content filter failed or returned an empty prompt" >&2
  exit 2
fi

# === Sanitize surrogate characters before Codex call ===
if python3 - "$PROMPT_FILE" << 'PYEOF'
import sys
try:
    with open(sys.argv[1], 'r', encoding='utf-8') as f:
        f.read()
    sys.exit(0)
except (UnicodeDecodeError, UnicodeError):
    sys.exit(1)
PYEOF
then
    :
else
    python3 - "$PROMPT_FILE" "$PROMPT_FILE.clean" << 'PYEOF'
import codecs, sys
reader = codecs.getreader('utf-8')(open(sys.argv[1], 'rb'), errors='surrogateescape')
text = reader.read()
sanitized = text.encode('utf-8', errors='replace').decode('utf-8')
with open(sys.argv[2], 'w', encoding='utf-8') as f:
    f.write(sanitized)
PYEOF
    PROMPT_FILE="$PROMPT_FILE.clean"
fi

# === Pidfile lock: prevent parallel/hung copies of one peer session ===
CODEX_TASK="$(basename "${ADD_DIRS[0]:-}" 2>/dev/null)"
if [ -z "$CODEX_TASK" ]; then CODEX_TASK="codex-peer-ppid-${PPID:-$$}"; fi
CODEX_SESSION_ID="$CODEX_TASK"

LOCK_DIR="${IWE_PEER_LOCK_DIR:-/tmp/codex-peer-locks}"
mkdir -p "$LOCK_DIR"
LOCK_FILE="$LOCK_DIR/${CODEX_SESSION_ID//\//_}.pid"
OUR_PID="$$"

if [ -f "$LOCK_FILE" ]; then
  OLD_PID=$(cat "$LOCK_FILE" 2>/dev/null | tr -d '[:space:]')
  if [ -n "$OLD_PID" ] && kill -0 "$OLD_PID" 2>/dev/null; then
    echo "ABORT: peer session '$CODEX_SESSION_ID' already running (PID $OLD_PID)" >&2
    exit 5
  fi
fi
echo "$OUR_PID" > "$LOCK_FILE"

_IWE_ARS="$HOME/IWE/scripts/agent-status-report.sh"

cleanup_peer() {
  rm -f "$LOCK_FILE"
  # Redirect BOTH stdout and stdin, not just stderr: a background job that
  # inherits the parent's stdout keeps a caller-side `OUT=$(...)` command
  # substitution open until this job's fd closes, even after the parent has
  # exited — found live 2026-08-20 (WP-530 watchdog work made the parent's
  # own lifetime long enough for this pre-existing gap to actually bite:
  # `OUT=$(... | bash codex-peer-adapter.sh)` hung ~15s per call instead of
  # ~2s once this status-report fire-and-forget started outliving its parent).
  [ -x "$_IWE_ARS" ] && bash "$_IWE_ARS" --session-id "$CODEX_SESSION_ID" codex idle </dev/null >/dev/null 2>&1 &
  rm -rf "$TMP_ROOT"
}
trap cleanup_peer EXIT INT TERM
[ -x "$_IWE_ARS" ] && bash "$_IWE_ARS" --session-id "$CODEX_SESSION_ID" codex peer-session "$CODEX_TASK" </dev/null >/dev/null 2>&1 &

# === Launch Codex headless: `codex exec`, -o for a clean file with the final answer + process-group watchdog ===
OUT_FILE="$TMP_ROOT/codex-output.txt"
# BUGFIX (found by review, issue #296): -C is Codex's sandbox root — Codex reads
# from and writes to whatever this points at. Using $ADD_DIRS[0] (the RAW,
# unfiltered original directory) here defeated the whole PII/.agentigore filter
# above: FILTERED_DIRS holds the scrubbed copies in $TMP_ROOT, but the sandbox
# root itself was still the unfiltered source. Must be the FILTERED copy of the
# first --add-dir (FILTERED_DIRS[1] — [0] is the literal "--add-dir" token).
#
# WP-516 Phase 5 (peer-session 2026-08-11-22-wp516-f5-contract-adapter): without
# --add-dir the sandbox root was the writer's $PWD, and in workspace-write mode —
# implicit write access to the writer's working tree. Now: without --add-dir
# the root = an empty temporary directory; the mode is ALWAYS read-only (contract §0в.1:
# the peer does not write files; --add-dir gives read access to context, not consent to write).
if [ ${#FILTERED_DIRS[@]} -ge 2 ]; then
  PRIMARY_DIR="${FILTERED_DIRS[1]}"
else
  PRIMARY_DIR="$TMP_ROOT/empty-root"
  mkdir -p "$PRIMARY_DIR"
fi

# --skip-git-repo-check: PRIMARY_DIR is the PII-filtered temp copy (mktemp -d
# above), never a git worktree — codex exec otherwise refuses with
# "Not inside a trusted directory" and the adapter reports it as empty output.
CODEX_EXEC_ARGS=(exec -s read-only -C "$PRIMARY_DIR" --skip-git-repo-check -o "$OUT_FILE")
# Start at 3, not 1: FILTERED_DIRS[0..1] is the pair already consumed as
# PRIMARY_DIR above — re-adding it as --add-dir would just be a harmless-but-
# redundant duplicate, skip it.
for ((i=3; i<${#FILTERED_DIRS[@]}; i+=2)); do
  CODEX_EXEC_ARGS+=("--add-dir" "${FILTERED_DIRS[$i]}")
done
if [ ${#MODEL_ARG[@]} -ge 2 ]; then
  CODEX_EXEC_ARGS+=("-m" "${MODEL_ARG[1]}")
fi
CODEX_EXEC_ARGS+=(-c "model_reasoning_effort=${CODEX_PEER_REASONING_EFFORT:-medium}")
CODEX_EXEC_ARGS+=("-")

# WP-530 (2026-08-20, peer-session with Codex): the old `perl -e 'alarm 300;
# exec @ARGV'` only ever kills the perl-exec'd process itself — `codex exec`
# spawns node, which spawns the actual codex-darwin-arm64 binary, and neither
# grandchild is in perl's kill path. Reproduced live: on SIGALRM the sleeping
# grandchild survives as an orphan (see test-codex-peer-adapter-orphan-smoke.sh).
#
# `set -m` + `kill -- -PGID` looked like the fix but isn't portable enough:
# live testing found hosts/shells where a backgrounded job's process group id
# does not equal its own PID even with job control on, so `-PGID` misses the
# real descendants. `pgrep -P` walks the actual parent-child tree instead —
# no dependency on process-group semantics, no job control requirement. Two
# passes because a still-spawning multi-level tree (bash -> bash -> codex)
# can have children appear between the first pgrep and the first kill.
kill_tree() {
  local pid="$1" child
  for child in $(pgrep -P "$pid" 2>/dev/null || true); do
    kill_tree "$child"
  done
  kill -TERM "$pid" 2>/dev/null || true
}

# codex_api_errors <stderr-file>
# Prints one line per distinct API error record the CLI logged as
# `ERROR: {"type":"error",...}` — status, code, subreason, message. Only fields
# of a parsed error object, or the fixed model refusal phrase with its model
# name, are printed, never arbitrary lines, because the same stderr also
# carries the prompt echo (WP-524, inbox item 3, 12.12: a 400
# model_not_in_accessible_catalog hid behind a bare cli_exit=1). Two formats at
# column 0 are recognised: `ERROR: {"type":"error","status":N,"error":{...}}`
# (codex-cli 0.147) and the plain model refusal of codex-cli 0.169 (14.12);
# anything else yields "none recorded", not a guess.
codex_api_errors() {
  python3 - "$1" <<'PYEOF'
import json
import os
import re
import sys

PLAIN_MODEL_REFUSAL = re.compile(
    r"^ERROR: (The '[A-Za-z0-9._-]+' model is not supported when using Codex with a ChatGPT account\.)$")

path = sys.argv[1]
lines = []
if os.path.exists(path):
    with open(path, encoding="utf-8", errors="replace") as stderr_file:
        lines = stderr_file.read().splitlines()
seen = set()
for line in lines:
    refusal = PLAIN_MODEL_REFUSAL.match(line)
    if refusal:
        reason = "CODEX_API_ERROR: subreason=model_not_in_accessible_catalog message=%r" % refusal.group(1)
        if reason not in seen:
            seen.add(reason)
            print(reason)
        continue
    if not line.startswith("ERROR: {"):
        continue
    try:
        record = json.loads(line[len("ERROR: "):])
    except ValueError:
        continue
    if not isinstance(record, dict) or record.get("type") != "error":
        continue
    err = record.get("error") if isinstance(record.get("error"), dict) else {}
    # repr() keeps a message on one line even if it carries newlines.
    reason = "CODEX_API_ERROR: status=%s code=%s subreason=%s message=%r" % (
        record.get("status"), err.get("code"), err.get("subreason"), err.get("message"))
    if reason not in seen:
        seen.add(reason)
        print(reason)
if not seen:
    print("CODEX_API_ERROR: none recorded in CLI stderr")
PYEOF
}

CODEX_TIMEOUT_SEC="${CODEX_PEER_TIMEOUT_SEC:-270}"
# run_codex_once: one CLI call under the watchdog; sets CODEX_EXIT,
# CODEX_TIMED_OUT and CODEX_CALL_ELAPSED for the checks below.
run_codex_once() {
  rm -f "$TMP_ROOT/.watchdog-fired"
  CODEX_CALL_START=$(date -u +%s)
  CODEX_TIMEOUT_MARKER="$TMP_ROOT/.watchdog-fired"
  # The CLI echoes the prompt into its stderr, so this file is never printed
  # whole: only parsed API error records leave it (codex_api_errors below).
  CODEX_STDERR_FILE="$TMP_ROOT/codex.stderr"
  (
    exec "$CODEX_BIN" "${CODEX_EXEC_ARGS[@]}" < "$PROMPT_FILE" >/dev/null 2>"$CODEX_STDERR_FILE"
  ) &
  CODEX_JOB_PID=$!
  CODEX_TIMED_OUT=false
  (
    sleep "$CODEX_TIMEOUT_SEC"
    kill -0 "$CODEX_JOB_PID" 2>/dev/null || exit 0
    # Marker written BEFORE the kill, not inferred afterward from exit code +
    # elapsed time: a real (non-timeout) CLI crash that happens to land right
    # at the deadline would otherwise be misdiagnosed as a timeout by that
    # heuristic (review finding, WP-530 2026-08-20).
    touch "$CODEX_TIMEOUT_MARKER" 2>/dev/null || true
    kill_tree "$CODEX_JOB_PID"
    sleep 0.3
    kill -0 "$CODEX_JOB_PID" 2>/dev/null && kill_tree "$CODEX_JOB_PID"
  ) &
  CODEX_WATCHDOG_PID=$!
  wait "$CODEX_JOB_PID"
  CODEX_EXIT=$?
  # The watchdog subshell itself is a multi-command sequence (sleep, kill -0,
  # touch, kill_tree, sleep, kill -0, kill_tree) — bash does NOT collapse it
  # into a single process the way it does for a lone `( exec foo )`. `$!` only
  # names the subshell wrapper; a plain `kill` on it leaves its own
  # still-running internal `sleep` as an orphan holding stdout open (found live
  # 2026-08-20: this exact gap is what made `OUT=$(... | codex-peer-adapter.sh)`
  # hang for minutes on the success path even after the adapter itself had
  # exited).
  kill_tree "$CODEX_WATCHDOG_PID"
  wait "$CODEX_WATCHDOG_PID" 2>/dev/null
  CODEX_CALL_ELAPSED=$(( $(date -u +%s) - CODEX_CALL_START ))

  [ -f "$CODEX_TIMEOUT_MARKER" ] && CODEX_TIMED_OUT=true
}

# codex_fallback_model: the pilot's choice for this ChatGPT login (12.12),
# used only if it is in the CLI's own accessible-model cache.
codex_fallback_model() {
  local model="${CODEX_PEER_FALLBACK_MODEL:-gpt-5.6-sol}"
  python3 - "$model" "${CODEX_HOME:-$HOME/.codex}/models_cache.json" <<'PYEOF'
import json, sys
model, cache = sys.argv[1], sys.argv[2]
try:
    slugs = {m.get("slug") for m in json.load(open(cache)).get("models", []) if isinstance(m, dict)}
except (OSError, ValueError, AttributeError):
    sys.exit(1)
if model not in slugs:
    sys.exit(1)
print(model)
PYEOF
}

run_codex_once
# Parsed once into a variable: `codex_api_errors | grep -q` under pipefail can
# lose the match to SIGPIPE when grep exits early (Codex review, 13.12).
FIRST_ATTEMPT_ERRORS=""
FALLBACK_MODEL=""
[ "$CODEX_TIMED_OUT" = false ] && [ "$CODEX_EXIT" -ne 0 ] && FIRST_ATTEMPT_ERRORS=$(codex_api_errors "$CODEX_STDERR_FILE")
# The default model in ~/.codex/config.toml is shared with interactive Codex
# sessions, which write their own model back into it (13.12: a session on
# another login restored gpt-6.2-sol, refused for this ChatGPT login). If the
# caller did not pin a model and the CLI says the default is not in this
# account's catalog, retry once with the fallback model (WP-524, 13.12).
if [ "$CODEX_TIMED_OUT" = false ] && [ "$CODEX_EXIT" -ne 0 ] && [ ${#MODEL_ARG[@]} -eq 0 ] \
   && [[ "$FIRST_ATTEMPT_ERRORS" == *subreason=model_not_in_accessible_catalog* ]] \
   && FALLBACK_MODEL=$(codex_fallback_model); then
  echo "WARN: Codex default model is not available for this login; retrying once with ${FALLBACK_MODEL}" >&2
  # FIRST_ATTEMPT_ERRORS keeps the first reason: the retry overwrites codex.stderr.
  unset 'CODEX_EXEC_ARGS[${#CODEX_EXEC_ARGS[@]}-1]'
  CODEX_EXEC_ARGS+=("-m" "$FALLBACK_MODEL" "-")
  # The retry gets only what is left of the caller's deadline (floor 30 s).
  CODEX_TIMEOUT_SEC=$(( CODEX_TIMEOUT_SEC - CODEX_CALL_ELAPSED ))
  [ "$CODEX_TIMEOUT_SEC" -ge 30 ] || CODEX_TIMEOUT_SEC=30
  run_codex_once
fi

if [ "$CODEX_TIMED_OUT" = true ]; then
  # Diagnostics without the prompt text itself (S-33 secrets discipline: this
  # goes to stderr, which callers may log — never echo prompt content here).
  PROMPT_BYTES=$(wc -c < "$PROMPT_FILE" 2>/dev/null | tr -d ' ')
  echo "ERROR: Codex peer call timed out after ${CODEX_CALL_ELAPSED}s (internal watchdog, limit ${CODEX_TIMEOUT_SEC}s)" >&2
  [ -n "${FALLBACK_MODEL:-}" ] && printf 'first attempt (default model): %s\n' "$FIRST_ATTEMPT_ERRORS" >&2
  echo "CODEX_TIMEOUT: reasoning_effort=${CODEX_PEER_REASONING_EFFORT:-medium} prompt_bytes=$PROMPT_BYTES add_dirs=$(( ${#FILTERED_DIRS[@]} / 2 )) elapsed_s=$CODEX_CALL_ELAPSED" >&2
  exit 1
fi

# WP-516 Phase 5 (§0в.1, Codex finding 12.08): a non-timeout nonzero CLI exit
# must be normalized to 1 — otherwise a failed CLI with a non-empty output file
# could return a successful adapter 0.
if [ "$CODEX_EXIT" -ne 0 ]; then
  echo "ERROR: Codex peer call failed with exit code $CODEX_EXIT (cli_exit=$CODEX_EXIT, elapsed_s=$CODEX_CALL_ELAPSED)" >&2
  [ -n "${FALLBACK_MODEL:-}" ] && printf 'first attempt (default model): %s\n' "$FIRST_ATTEMPT_ERRORS" >&2
  codex_api_errors "$CODEX_STDERR_FILE" >&2
  exit 1
fi

if [ ! -s "$OUT_FILE" ]; then
  # WP-524 Phase 1 (12.08): reproduced live — provider is OpenRouter on hosts without
  # a ChatGPT login (see reference_codex_peer_openrouter_linux.md), and a missing
  # OPENROUTER_API_KEY in the caller's shell produces this exact symptom with no
  # other signal. Distinguishing it here turns a silent bootstrap failure into an
  # actionable message instead of leaving the caller to guess network/auth/quota.
  if [ -z "${OPENROUTER_API_KEY:-}" ] && [ "$CODEX_USES_OPENROUTER" = true ]; then
    echo "ERROR: codex returned empty output — OPENROUTER_API_KEY is not set." >&2
    echo "HINT: this adapter already tried auto-sourcing ~/.secrets/openrouter_key.env and it didn't take." >&2
    echo "  Check the file exists and is readable: ls -la ~/.secrets/openrouter_key.env" >&2
  else
    echo "ERROR: codex returned empty output (network/auth/quota?)" >&2
  fi
  exit 1
fi

CODEX_OUTPUT=$(cat "$OUT_FILE")

# === Hindsight L2 retain — writer-only per-turn (opt-in via env) ===
HINDSIGHT_SCRIPT="$TEMPLATE_SCRIPTS/hindsight_trigger.py"
if [ "${IWE_HINDSIGHT_RETAIN:-}" = "1" ] && [ -n "$CODEX_OUTPUT" ] && [ -f "$HINDSIGHT_SCRIPT" ]; then
  {
    echo "{\"action\":\"retain\",\"source\":\"codex-peer\",\"text\":$(echo "$CODEX_OUTPUT" | head -c 4000 | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))')}" \
    | python3 "$HINDSIGHT_SCRIPT" 2>/dev/null || true
  } &
fi

# WP-516 Phase 5 (§0в.1): stdout must start with frontmatter; an answer without
# frontmatter = a format violation → exit 1 with a diagnostic.
# The check is for the peer replies of the turn-loop. The writer's service calls
# (review/verify/synth), whose output is NOT a peer reply, disable it
# via IWE_PEER_PLAIN=1 (IWE integration layer, §0в.1).
if [ "${IWE_PEER_PLAIN:-0}" != "1" ]; then
  # awk in one process: 'sed | head' under pipefail catches SIGPIPE on a long
  # valid reply and crashes the adapter without a diagnostic (review-02, WP-516 Phase 5).
  _FIRST_LINE=$(printf '%s\n' "$CODEX_OUTPUT" | awk 'length { print; exit }')
  _FM_FENCES=$(printf '%s\n' "$CODEX_OUTPUT" | grep -c '^---$' || true)
  if [ "$_FIRST_LINE" != "---" ] || [ "${_FM_FENCES:-0}" -lt 2 ]; then
    echo "ERROR: peer response missing frontmatter (first non-empty line must be '---' with a closing '---')." >&2
    exit 1
  fi

  # WP-484 Phase 89: alert-only self-check — the share of Cyrillic in the reply after
  # subtracting code/paths/A2 glosses. Never blocks the output, only
  # warns on stderr — a non-peer reply (IWE_PEER_PLAIN=1) does not see it.
  _LANG_CHECK="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/language-check.py"
  if [ -f "$_LANG_CHECK" ]; then
    _LANG_RESULT=$(printf '%s' "$CODEX_OUTPUT" | python3 "$_LANG_CHECK" 2>/dev/null || true)
    if printf '%s' "$_LANG_RESULT" | grep -q '"alert": true'; then
      echo "WARNING: peer response may not be in Russian (language-check alert) — $_LANG_RESULT" >&2
    fi
  fi

  # WP-388 Phase 17: the same shared style-check as Kimi's (peer_adapter_check_style
  # in lib/peer-adapter-common.sh) — here inline, not via that function, because
  # this file does not source common.sh (the existing architecture of this file,
  # not changing it here). The same hook core (response-clarity-hook.sh) via
  # the same wrapper (style-check-text.sh), not a second implementation.
  _STYLE_WRAPPER="${IWE_ROOT:-$HOME/IWE}/.claude/hooks/style-check-text.sh"
  if [ -x "$_STYLE_WRAPPER" ]; then
    _STYLE_TMP=$(mktemp) && {
      printf '%s' "$CODEX_OUTPUT" > "$_STYLE_TMP" 2>/dev/null
      # timeout 10: same guard as peer_adapter_check_style in
      # peer-adapter-common.sh (code review, this session) -- a hung hook
      # here would stall delivery of CODEX_OUTPUT to stdout below. `timeout`
      # is GNU/Homebrew-only (platform-compat check, WP-5) -- command -v
      # guard: no timeout(1) on this host -> skip the check entirely.
      if command -v timeout >/dev/null 2>&1; then
        timeout 10 bash "$_STYLE_WRAPPER" "codex" "$_STYLE_TMP" peer >/dev/null 2>&1 || true
      fi
      rm -f "$_STYLE_TMP"
    }
  fi
fi

# cleanup_peer() via trap will remove the lock and temp
echo "$CODEX_OUTPUT"
