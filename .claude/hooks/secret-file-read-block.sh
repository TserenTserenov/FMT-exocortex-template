#!/bin/bash
# Secret File Read Block Hook (B7.7c, WP-212 / WP-544 D6.4)
# Event: PreToolUse (matcher: Read|Edit|MultiEdit|Grep). Kimi Code tool names
# (ReadFile, ReadMediaFile, WriteFile, StrReplaceFile; path in `path`) and an
# envelope without hook_event_name / session_id are accepted too (issue #1657).
#
# Denies sensitive file paths before their content reaches Claude; a path whose
# symbolic links lead to a sensitive file is denied as well. The one-file
# bypass is active only for a canonical existing regular file and needs three
# fields set by the pilot for no more than 900 seconds:
#   CC_ALLOW_SECRET_PATH=1
#   CC_ALLOW_SECRET_PATH_FILE=<absolute canonical file>
#   CC_ALLOW_SECRET_PATH_UNTIL=<unix-time>
# The legacy one-variable path form is rejected.
# Accepted residual risk: this hook cannot transfer its validated descriptor to
# the later Read/Edit process. A cooperating process can replace the file after
# approval, so the authorization does not pin the inode used by the tool. Only
# descriptor handoff or the Read/Edit sandbox can close that inter-process race.

set -uo pipefail
umask 077
export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"

security_failure() {
  printf '%s\n' 'Secret file PreToolUse guard failed to validate its input; the file operation is blocked.' >&2
  exit 2
}

HOOK_DIR=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
[ -r "$HOOK_DIR/secret-bypass-lib.sh" ] || security_failure
# shellcheck source=secret-bypass-lib.sh
# shellcheck disable=SC1091
. "$HOOK_DIR/secret-bypass-lib.sh" || security_failure
[ -x "$SECRET_BYPASS_JQ" ] && [ -x "$SECRET_BYPASS_PYTHON" ] || security_failure

IWE_ROOT="${IWE_ROOT:-$HOME/IWE}"
LOG_FILE="$IWE_ROOT/.claude/logs/secret-file-read-block.jsonl"
mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true
SESSION_ID=""

log_decision() {
  local decision="$1" pattern="$2" path_value="${3:-}" ts time_bucket record
  ts=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  time_bucket=$(date -u +"%Y-%m-%dT%H:00:00Z")
  # The jq program references jq variables.
  # shellcheck disable=SC2016
  record=$("$SECRET_BYPASS_JQ" -nc \
    --arg ts "$ts" \
    --arg bucket "$time_bucket" \
    --arg sid "$SESSION_ID" \
    --arg dec "$decision" \
    --arg pat "$pattern" \
    --argjson path_length "${#path_value}" \
    '{ts:$ts,time_bucket:$bucket,hook:"secret-file-read-block",
      session_id:$sid,decision:$dec,pattern:$pat,path_length:$path_length}') || return 1
  secret_bypass_audit_append "$LOG_FILE" "$record"
}

make_payload() {
  # make_payload <tool_name> <field> <value-or-empty> <has_value> <value_type:str|num>
  python3 -I - "$1" "$2" "${3-}" "$4" "${5:-str}" <<'PYEOF'
import json
import sys

tool_name, field, value, has_value, value_type = sys.argv[1:6]
if has_value != "1":
    tool_input = {}
elif value_type == "num":
    tool_input = {field: int(value)}
else:
    tool_input = {field: value}
print(json.dumps({
    "hook_event_name": "PreToolUse",
    "session_id": "self-test-session",
    "tool_name": tool_name,
    "tool_input": tool_input,
}))
PYEOF
}

self_test() {
  local failures=0

  run_case() {
    # run_case <name> <expect: deny|allow|error(rc=N)> <tool_name> <field> <value> [has_value=1] [value_type=str]
    local name expect tool_name field value has_value value_type out rc decision
    name="$1"; expect="$2"; tool_name="$3"; field="$4"; value="${5-}"; has_value="${6:-1}"; value_type="${7:-str}"
    out=$(make_payload "$tool_name" "$field" "$value" "$has_value" "$value_type" | "$0" 2>/dev/null)
    rc=$?
    if [ "$rc" -ne 0 ]; then
      decision="error(rc=$rc)"
    elif [ -z "$out" ]; then
      decision="allow"
    else
      decision=$(printf '%s' "$out" | "$SECRET_BYPASS_JQ" -r '.hookSpecificOutput.permissionDecision // "allow"' 2>/dev/null)
    fi
    if [ "$decision" = "$expect" ]; then
      printf 'PASS %s\n' "$name"
    else
      printf 'FAIL %s: tool=%s field=%s value=%s expected=%s got=%s\n' \
        "$name" "$tool_name" "$field" "$value" "$expect" "$decision" >&2
      failures=$((failures + 1))
    fi
  }

  # One positive case per matched category (lines 94-123) — a regression guard
  # per pattern class, same density as the sibling self-tests in this family.
  run_case env_file_denied deny Read file_path ".env"
  run_case env_suffix_denied deny Read file_path "config.env"
  run_case pem_denied deny Read file_path "server.pem"
  run_case token_denied deny Read file_path "api.token"
  run_case ssh_key_denied deny Read file_path "id_rsa"
  run_case ssh_key_pub_denied deny Read file_path "id_rsa.pub"
  run_case secret_creds_file_denied deny Read file_path "secrets.yaml"
  run_case dash_secret_file_denied deny Read file_path "db-secret.yaml"
  run_case secrets_dir_denied deny Read file_path "config/secrets/db.yaml"
  run_case dotsecrets_dir_denied deny Read file_path "/home/user/.secrets/api"
  run_case dotrailway_dir_denied deny Read file_path "/home/user/.railway/token"
  run_case wrangler_toml_denied deny Read file_path "wrangler.toml"
  run_case netrc_denied deny Read file_path ".netrc"
  run_case ecdsa_key_denied deny Read file_path "id_ecdsa"
  run_case git_credentials_denied deny Read file_path "/home/user/.git-credentials"
  run_case aws_credentials_denied deny Read file_path "/home/user/.aws/credentials"
  # Only the credentials file of that folder is secret, its other files stay readable.
  run_case aws_config_allowed allow Read file_path "/home/user/.aws/config"
  # Lowercasing (base_n/target_n) must not regress — a mixed-case path is the
  # same file as its lowercase form on a case-insensitive filesystem.
  run_case case_insensitive_denied deny Read file_path "ID_RSA"

  # Every matcher tool_name, not just Read — the case in lines 66-70 must
  # apply the same deny to Edit/MultiEdit as it does to Read.
  run_case edit_denied deny Edit file_path ".env"
  run_case multiedit_denied deny MultiEdit file_path "id_rsa"

  run_case safe_file_allowed allow Read file_path "README.md"
  # Template-exception short-circuit (lines 94-99) runs BEFORE the pattern
  # match — a *.example copy of a secret filename must still be readable.
  run_case template_exception_allowed allow Read file_path "secrets.yaml.example"
  # Grep's path is optional (lines 78-88): missing or whitespace-only must
  # allow, not fail closed like the same case would for Read/Edit/MultiEdit.
  run_case grep_missing_path_allowed allow Grep path "" 0
  run_case grep_whitespace_path_allowed allow Grep path "   "

  # Malformed/unexpected input must fail closed (security_failure, exit 2),
  # never fall through to allow — same invariant this whole session's Д22
  # fix enforced in the destructive-* hooks.
  run_case unknown_tool_fails_closed "error(rc=2)" Bash file_path ".env"
  run_case missing_tool_name_fails_closed "error(rc=2)" "" file_path ".env"
  run_case wrong_type_file_path_fails_closed "error(rc=2)" Read file_path "123" 1 num

  run_raw_case() {
    # run_raw_case <name> <expect: deny|allow|error(rc=N)> <raw stdin>
    local name expect raw out rc decision
    name="$1"; expect="$2"; raw="$3"
    out=$(printf '%s' "$raw" | "$0" 2>/dev/null)
    rc=$?
    if [ "$rc" -ne 0 ]; then
      decision="error(rc=$rc)"
    elif [ -z "$out" ]; then
      decision="allow"
    else
      decision=$(printf '%s' "$out" | "$SECRET_BYPASS_JQ" -r '.hookSpecificOutput.permissionDecision // "allow"' 2>/dev/null)
    fi
    if [ "$decision" = "$expect" ]; then
      printf 'PASS %s\n' "$name"
    else
      printf 'FAIL %s: expected=%s got=%s\n' "$name" "$expect" "$decision" >&2
      failures=$((failures + 1))
    fi
  }

  # Kimi Code envelope (issue #1657): own tool names, `path` instead of
  # `file_path`, no hook_event_name / session_id. Secret paths still deny.
  run_raw_case kimi_readfile_secret_denied deny '{"tool_name":"ReadFile","tool_input":{"path":".env"}}'
  run_raw_case kimi_readfile_safe_allowed allow '{"tool_name":"ReadFile","tool_input":{"path":"README.md"}}'
  run_raw_case kimi_strreplace_secret_denied deny '{"tool_name":"StrReplaceFile","tool_input":{"path":"id_rsa"}}'
  run_raw_case kimi_writefile_secret_denied deny '{"tool_name":"WriteFile","tool_input":{"path":"config/secrets/db.yaml"}}'
  run_raw_case kimi_readmedia_secret_denied deny '{"tool_name":"ReadMediaFile","tool_input":{"path":"server.pem"}}'
  run_raw_case kimi_full_envelope_secret_denied deny '{"hook_event_name":"PreToolUse","session_id":"k1","tool_name":"ReadFile","tool_input":{"path":".env"}}'
  run_raw_case kimi_grep_secret_dir_denied deny '{"tool_name":"Grep","tool_input":{"path":"/home/u/.secrets"}}'
  run_raw_case claude_tool_without_session_denied deny '{"tool_name":"Read","tool_input":{"file_path":"id_rsa"}}'
  run_raw_case path_only_secret_denied deny '{"tool_name":"Read","tool_input":{"path":".env"}}'
  run_raw_case file_path_wins_over_path_denied deny '{"tool_name":"Read","tool_input":{"file_path":".env","path":"README.md"}}'
  run_raw_case differing_file_path_and_secret_path_denied deny '{"tool_name":"ReadFile","tool_input":{"file_path":"README.md","path":".env"}}'
  run_raw_case blank_session_id_allowed allow '{"session_id":"  ","tool_name":"Read","tool_input":{"file_path":"README.md"}}'
  # The relaxed envelope must not relax anything else.
  run_raw_case other_event_fails_closed "error(rc=2)" '{"hook_event_name":"PostToolUse","tool_name":"Read","tool_input":{"file_path":"README.md"}}'
  run_raw_case non_string_event_fails_closed "error(rc=2)" '{"hook_event_name":5,"tool_name":"Read","tool_input":{"file_path":"README.md"}}'
  run_raw_case non_string_session_fails_closed "error(rc=2)" '{"session_id":7,"tool_name":"Read","tool_input":{"file_path":"README.md"}}'
  run_raw_case missing_tool_input_fails_closed "error(rc=2)" '{"tool_name":"ReadFile"}'
  run_raw_case no_path_fails_closed "error(rc=2)" '{"tool_name":"ReadFile","tool_input":{"offset":1}}'
  run_raw_case numeric_path_fails_closed "error(rc=2)" '{"tool_name":"ReadFile","tool_input":{"path":123}}'
  run_raw_case numeric_file_path_hides_secret_path_fails_closed "error(rc=2)" '{"tool_name":"Read","tool_input":{"file_path":123,"path":".env"}}'
  run_raw_case unknown_kimi_tool_fails_closed "error(rc=2)" '{"tool_name":"Shell","tool_input":{"command":"cat .env"}}'
  run_raw_case array_input_fails_closed "error(rc=2)" '[]'
  run_raw_case garbage_input_fails_closed "error(rc=2)" 'not json'
  run_raw_case empty_input_fails_closed "error(rc=2)" ''

  [ "$failures" -eq 0 ]
}

if [ "${1:-}" = "--self-test" ]; then
  self_test
  exit $?
fi

input=$(cat) || security_failure
# Envelope (issue #1657). Claude Code sends hook_event_name, session_id, tool_name
# and tool_input. Kimi Code is not guaranteed to send the first two (its own
# session-open-gate test payload has no session_id), and its file tools are named
# ReadFile / ReadMediaFile / WriteFile / StrReplaceFile and take `path`. The two
# fields that decide the verdict stay mandatory: tool_name (a known tool) and
# tool_input (an object holding a string path). The event name and session id only
# label the log, so they may be absent; a present value of the wrong type or a
# different event is still a malformed envelope and fails closed.
printf '%s' "$input" | "$SECRET_BYPASS_JQ" -e '
  type == "object"
  and (.hook_event_name | . == null
       or (type == "string" and (ascii_downcase | gsub("[_-]"; "")) == "pretooluse"))
  and (.session_id | . == null or type == "string")
  and (.tool_name | type == "string" and test("\\S"))
  and (.tool_input | type == "object")' >/dev/null 2>&1 || security_failure

tool_name=$(printf '%s' "$input" | "$SECRET_BYPASS_JQ" -r '.tool_name')
SESSION_ID=$(printf '%s' "$input" | "$SECRET_BYPASS_JQ" -r '(.session_id // "") | if test("\\S") then . else "unknown" end')
# For file tools the path may sit in `file_path` (Claude Code) or `path` (Kimi Code);
# `file_path` wins when both are present, as it does for Claude's own tools.
case "$tool_name" in
  Read|Edit|MultiEdit|ReadFile|ReadMediaFile|WriteFile|StrReplaceFile)
    fp_field='(.tool_input.file_path // .tool_input.path)' ;;
  Grep) fp_field='.tool_input.path' ;;
  *) security_failure ;;
esac

# Kimi reads `path`, Claude reads `file_path`: when a file tool carries BOTH string
# fields and they differ, judge each path on its own (re-run this hook once per field);
# the first deny wins, so an ordinary file_path cannot hide a secret path.
# The re-run is marked by an argument, not by an environment variable: a variable set in the
# environment of the agent would switch this check off (rc.3 observation).
if [ "$tool_name" != "Grep" ] && [ "${1:-}" != "--single-field" ] && printf '%s' "$input" | "$SECRET_BYPASS_JQ" -e \
  '(.tool_input.file_path | type) == "string" and (.tool_input.path | type) == "string" and .tool_input.file_path != .tool_input.path' >/dev/null 2>&1; then
  for split_field in file_path path; do
    # The jq program references a jq variable.
    # shellcheck disable=SC2016
    split_input=$(printf '%s' "$input" | "$SECRET_BYPASS_JQ" -c --arg f "$split_field" '.tool_input |= {($f): .[$f]}') || security_failure
    split_out=$(printf '%s' "$split_input" | bash "$0" --single-field) || security_failure
    if [ -n "$split_out" ]; then
      printf '%s\n' "$split_out"
      exit 0
    fi
  done
  exit 0
fi

fp_type=$(printf '%s' "$input" | "$SECRET_BYPASS_JQ" -r "$fp_field | type" 2>/dev/null) || security_failure
case "$tool_name:$fp_type" in
  Read:string|Edit:string|MultiEdit:string|Grep:string|Grep:null) ;;
  ReadFile:string|ReadMediaFile:string|WriteFile:string|StrReplaceFile:string) ;;
  *) security_failure ;;
esac
target=$(printf '%s' "$input" | "$SECRET_BYPASS_JQ" -r "$fp_field // empty" 2>/dev/null) || security_failure
[ -n "$target" ] || {
  [ "$tool_name" = "Grep" ] && exit 0
  security_failure
}
case "$target" in
  *[![:space:]]*) ;;
  *)
    [ "$tool_name" = "Grep" ] && exit 0
    security_failure
    ;;
esac

# match_secret_path <path>: applies the secret-name rules to one spelling of a path.
# Sets `matched` (rule name, empty when no rule fires) and `template_hit` (1 when the
# base name is a template copy such as *.example; such a name never matches).
match_secret_path() {
  local path_value="$1" target_original_n target_written_n target_n base base_n base_original_n
  local candidate_path candidate_base pat
  matched=""
  template_hit=0
  target_original_n=$(printf '%s' "$path_value" | tr '[:upper:]' '[:lower:]') || security_failure
  target_written_n=$(printf '%s' "$path_value" | tr '\\' '/' | tr '[:upper:]' '[:lower:]') || security_failure
  target_n=$("$SECRET_BYPASS_PYTHON" -I - "$path_value" <<'PY_PATH'
import posixpath
import re
import sys

value = sys.argv[1]
windows = "\\" in value or re.match(r"^[A-Za-z]:", value)
value = value.replace("\\", "/")
if windows:
    # Win32 ignores trailing dots/spaces in names; keep . and .. as path operators.
    value = "/".join(
        part.rstrip(" ") if part.rstrip(" ") in (".", "..") else part.rstrip(" .")
        for part in value.split("/")
    )
print(posixpath.normpath(value).lower())
PY_PATH
  ) || security_failure
  base=$(basename "$target_n")
  base_n=$(printf '%s' "$base" | sed -E 's/[[:space:].]+$//' | tr '[:upper:]' '[:lower:]')
  base_original_n=$(basename "$target_original_n" | sed -E 's/[[:space:].]+$//') || security_failure

  # Normalised aliases add denials; they must never remove a denial of the original spelling.
  for candidate_path in "$target_original_n" "$target_written_n" "$target_n"; do
    case "/$candidate_path/" in
      */.secrets/*) matched=".secrets/ dir" ;;
      */.railway/*) matched=".railway/ dir" ;;
    esac
    if [ -z "$matched" ]; then
      case "$candidate_path" in
        */secrets/*.yaml|*/secrets/*.yml|*/secrets/*.json|secrets/*.yaml|secrets/*.yml|secrets/*.json)
          matched="secrets/ dir (sops)" ;;
        */.aws/credentials|.aws/credentials) matched=".aws/credentials" ;;
      esac
    fi
    [ -z "$matched" ] || break
  done
  # A template name (*.example) is an exception to the rules about file names only:
  # inside .secrets/ and .railway/ every file stays protected.
  if [ -z "$matched" ] || [ "$matched" = "secrets/ dir (sops)" ]; then
    case "$base_original_n" in
      *.example|*.sample|*.template|*.dist|*.example.*|*.sample.*)
        matched=""
        template_hit=1
        return 0
        ;;
    esac
  fi
  if [ -z "$matched" ]; then
    for candidate_base in "$base_original_n" "$base_n"; do
    case "$candidate_base" in
      .env|.env.*|*.env) matched="*.env" ;;
      *.pem|*.key|*.p12|*.pfx) matched="private-key" ;;
      *.token) matched="*.token" ;;
      id_rsa|id_rsa.*|id_ed25519|id_ed25519.*|id_ecdsa|id_ecdsa.*) matched="ssh-key" ;;
      *-secret.yaml|*-secret.yml|*-secret.json|*-secret.txt|*-secret.ini|*-secret.conf|secrets.yaml|secrets.yml|secrets.json|credentials.yaml|credentials.yml|credentials.json) matched="secret/creds file" ;;
      .netrc|.proxy-env|.proxy-secret) matched=".netrc/proxy" ;;
      .npmrc) matched=".npmrc" ;;
      .envrc) matched=".envrc" ;;
      .git-credentials) matched="git-credentials" ;;
      wrangler.toml) matched="wrangler.toml" ;;
    esac
    [ -z "$matched" ] || break
    done
  fi

  EXTRA="$HOME/.iwe/secret-read-extra.deny"
  if [ -z "$matched" ] && [ -f "$EXTRA" ]; then
    while IFS= read -r pat; do
      [ -z "$pat" ] && continue
      case "$pat" in \#*) continue ;; esac
      # shellcheck disable=SC2254
      for candidate_base in "$base_original_n" "$base_n"; do
        # shellcheck disable=SC2254
        case "$candidate_base" in $pat) matched="extra-file-policy"; break ;; esac
      done
      [ -z "$matched" ] || break
      for candidate_path in "$target_original_n" "$target_written_n" "$target_n"; do
        case "/$candidate_path/" in *"/$pat/"*) matched="extra-directory-policy"; break ;; esac
      done
      [ -z "$matched" ] || break
    done < "$EXTRA"
  fi
  return 0
}

match_secret_path "$target"
original_template_hit=$template_hit

# Symbolic links (WP-529 F1, red team of 0.43): the rules above judge the spelling only,
# so an innocent name such as notes/tips.md -> ../../.env (a subscribed pack can ship
# one; git keeps links on clone) used to pass. Follow every link hop of every path
# component, with a hop limit, and judge each intermediate path and the final target
# by the same rules; any match denies. Links can only add a denial, never remove one.
# Policy decisions:
#   - a broken link is judged by the text it points to: tips.md -> ../../.env with no
#     .env on disk is still denied, an ordinary missing target is allowed (the tool
#     itself then reports the missing file);
#   - more than SECRET_LINK_HOP_LIMIT hops (a loop, or a chain longer than any OS
#     follows: Linux 40, macOS 32) is denied without hanging;
#   - a path without links is not re-judged in its absolute form, so the verdict for
#     ordinary files stays exactly as before.
# The walk starts where the tool reads: a leading ~ or ~/ is expanded as the Read tool does,
# and a relative path is taken from the request's cwd (the process cwd only without one).
SECRET_LINK_HOP_LIMIT=64
if [ -z "$matched" ]; then
  request_cwd=$(printf '%s' "$input" | "$SECRET_BYPASS_JQ" -r '.cwd | if type == "string" then . else "" end') || security_failure
  link_walk_done=""
  while IFS= read -r -d '' link_record; do
    case "$link_record" in
      hop:*)
        match_secret_path "${link_record#hop:}"
        [ -z "$matched" ] || { matched="$matched (via symlink)"; break; }
        ;;
      end:ok) link_walk_done=ok ;;
      end:limit) matched="symlink loop or over $SECRET_LINK_HOP_LIMIT hops"; break ;;
      end:error) break ;;
    esac
  # stderr is dropped: an early break closes the pipe under the helper, and a failed
  # helper is caught below by the missing end:ok record.
  done < <("$SECRET_BYPASS_PYTHON" -I - "$target" "$SECRET_LINK_HOP_LIMIT" "$request_cwd" 2>/dev/null <<'PY_LINKS'
import os
import stat
import sys

value, limit, request_cwd = sys.argv[1], int(sys.argv[2]), sys.argv[3]
out = sys.stdout.buffer


def emit(tag, path=""):
    out.write(tag.encode() + b":" + os.fsencode(path) + b"\0")


try:
    # Only a bare ~ and ~/ are expanded, as the Read tool does; ~name/... is read by the
    # tool as an ordinary relative path, so it is judged as one.
    path = os.path.expanduser(value) if value == "~" or value.startswith("~/") else value
    if not path.startswith("/"):
        base = request_cwd if request_cwd.startswith("/") else os.getcwd()
        path = os.path.join(base, path)
except OSError:
    emit("end", "error")
    sys.exit(0)
pending = [part for part in path.split("/") if part]
resolved = "/"
hops = 0
while pending:
    name = pending.pop(0)
    if name == ".":
        continue
    if name == "..":
        resolved = os.path.dirname(resolved)
        continue
    candidate = os.path.join(resolved, name)
    try:
        is_link = stat.S_ISLNK(os.lstat(candidate).st_mode)
        link = os.readlink(candidate) if is_link else ""
    except OSError:
        # Missing or unreadable component: the rest of the path is plain text.
        resolved = os.path.join(candidate, *pending)
        pending = []
        break
    if not is_link:
        resolved = candidate
        continue
    hops += 1
    if hops > limit:
        emit("end", "limit")
        sys.exit(0)
    if link.startswith("/"):
        resolved = "/"
    pending = [part for part in link.split("/") if part] + pending
    # The path as it reads after this hop; the final hop is the target itself.
    emit("hop", os.path.join(resolved, *pending))
if hops:
    emit("hop", resolved)
emit("end", "ok")
PY_LINKS
)
  # A walk that neither matched nor finished (the helper failed) must not allow.
  [ -n "$matched" ] || [ "$link_walk_done" = ok ] || security_failure
fi

if [ -z "$matched" ] && [ "$original_template_hit" = 1 ]; then
  log_decision "allow-template" "template-exception" "$target" || true
  exit 0
fi

[ -n "$matched" ] || exit 0

if secret_bypass_check INPUT; then
  if secret_bypass_authorize INPUT log_decision "emergency-override-temporary" "$matched" "$target"; then
    exit 0
  fi
  [ "$SECRET_BYPASS_STATE" = "rejected" ] || {
    SECRET_BYPASS_STATE="rejected"
    SECRET_BYPASS_REASON="authorization helper unavailable"
  }
  BYPASS_NOTICE=$(secret_bypass_rejected_message INPUT)
elif [ "$SECRET_BYPASS_STATE" = "rejected" ]; then
  log_decision "emergency-override-rejected" "$SECRET_BYPASS_REASON" "$target" || true
  BYPASS_NOTICE=$(secret_bypass_rejected_message INPUT)
fi

if secret_path_bypass_check "$target"; then
  if secret_bypass_authorize PATH log_decision "path-allow-used" "$matched" "$target"; then
    exit 0
  fi
  [ "$SECRET_BYPASS_STATE" = "rejected" ] || {
    SECRET_BYPASS_STATE="rejected"
    SECRET_BYPASS_REASON="authorization helper unavailable"
  }
  BYPASS_NOTICE=$(secret_bypass_rejected_message PATH)
elif [ "$SECRET_BYPASS_STATE" = "rejected" ]; then
  log_decision "path-allow-rejected" "$SECRET_BYPASS_REASON" "$target" || true
  BYPASS_NOTICE=$(secret_bypass_rejected_message PATH)
fi

reason="Чтение чувствительного файла заблокировано до попадания значения в контекст (паттерн: $matched). Используй значение через \$VAR/env или wrapper. Разовый однофайловый обход требует одновременно CC_ALLOW_SECRET_PATH=1, CC_ALLOW_SECRET_PATH_FILE=<absolute canonical existing regular file> и CC_ALLOW_SECRET_PATH_UNTIL=<unix-time> не более чем на 15 минут."
log_decision "deny" "$matched" "$target" || true
# The jq program references jq variables.
# shellcheck disable=SC2016
if ! "$SECRET_BYPASS_JQ" -n \
  --arg reason "$reason" \
  --arg message "${BYPASS_NOTICE:-}" \
  '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $reason}}
   + (if $message == "" then {} else {systemMessage:$message} end)'; then
  security_failure
fi
exit 0
