#!/usr/bin/env bash
# routing: utility  deterministic=true
# see DP.SC.159, DP.ROLE.059
#
# iwe-secret-report.sh - read-only report of secrets lying in open files (stage 1 of agent access to secrets)
#
# WP-529 F290, DRR WP-616 F24, PACK-digital-platform DP.ARCH.001 9.7.
#
# READ-ONLY. Tells where secrets lie as open files on this computer, never what
# they are. It does not write files, does not log, does not use the network.
#
# Usage:
#   iwe-secret-report.sh             numbers and categories only
#   iwe-secret-report.sh --signal    one line, only when something was found
#                                    (used by the week-close step; prints nothing otherwise)
#   iwe-secret-report.sh --names     file names and variable names per place;
#                                    refused unless a human runs it in a terminal
#
# What counts as an open secret (checked places are listed in KNOWN_PLACES below):
#   - a non-empty file in a token directory or a token file;
#   - a line "NAME=value" with a non-empty value in an env-style file, where NAME
#     contains KEY, TOKEN, SECRET, PASSWORD, PASSWD or CREDENTIAL.
# Values are never printed, in any mode.
#
# Limit: only the known places are checked. "Nothing found" is not a guarantee
# that no secret lies elsewhere. The --names refusal is a guard against an agent
# running it by mistake, not a security boundary: an agent under the same OS user
# can read the same files directly. The real protection is stage 2 (storage and
# issuing by the inventory), which waits for the server trial of WP-544.
#
# Env: IWE_SECRET_REPORT_HOME - directory used instead of $HOME (tests).
# Exit: 0 report printed (also when nothing found), 2 usage error, 3 --names refused.
# Compatible: bash 3.2+

set -uo pipefail

MODE="summary"
for arg in "$@"; do
  case "$arg" in
    --signal) MODE="signal" ;;
    --names) MODE="names" ;;
    -h|--help) sed -n 2,28p "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "iwe-secret-report: неизвестный аргумент: $arg" >&2; exit 2 ;;
  esac
done

H="${IWE_SECRET_REPORT_HOME:-$HOME}"

if [ "$MODE" = "names" ]; then
  if [ ! -t 0 ] || [ ! -t 1 ] || [ -n "${CLAUDECODE:-}${CLAUDE_CODE_SESSION_ID:-}${CODEX_THREAD_ID:-}${IWE_AGENT:-}" ]; then
    echo "iwe-secret-report: имена показываются только при запуске человеком в терминале." >&2
    exit 3
  fi
fi

# kind: dir = every regular file in it is a token file; tok = one token file;
#       env = env-style file with NAME=value lines
KNOWN_PLACES="dir:.secrets
env:.config/aist/env
env:.zshenv
env:.iwe-env
env:.iwe/hindsight.env
env:.iwe/.proxy-env
tok:.wakatime/oauth_token
env:.exocortex.env
dir:.hermes/mcp-tokens"

SECRET_NAME_RE='^[[:space:]]*(export[[:space:]]+)?[A-Za-z0-9_]*(KEY|TOKEN|SECRET|PASSWORD|PASSWD|CREDENTIAL)[A-Za-z0-9_]*=[^[:space:]]+'

mode_of() {
  # octal permissions of a file; BSD stat first, then GNU stat
  stat -f '%Lp' "$1" 2>/dev/null || stat -c '%a' "$1" 2>/dev/null || echo ""
}

wide_perm() {
  # 0 = group/other can read or write, 1 = owner only or unknown
  local m
  m="$(mode_of "$1")"
  [ -n "$m" ] || return 1
  case "$m" in
    *00) return 1 ;;
    *) return 0 ;;
  esac
}

CHECKED=0
FILES=0
LINES=0
WIDE=0
NAMES_OUT=""

note_file() {
  # $1 label, $2 path, $3 count of secret items in it
  FILES=$((FILES + 1))
  LINES=$((LINES + $3))
  if wide_perm "$2"; then WIDE=$((WIDE + 1)); fi
  if [ "$MODE" = "names" ]; then
    NAMES_OUT="${NAMES_OUT}  ~/$1: $3\n"
  fi
}

while IFS=: read -r kind rel; do
  [ -n "$rel" ] || continue
  path="$H/$rel"
  CHECKED=$((CHECKED + 1))
  case "$kind" in
    dir)
      [ -d "$path" ] || continue
      for f in "$path"/* "$path"/.[!.]*; do
        [ -f "$f" ] || continue
        [ -s "$f" ] || continue
        note_file "$rel/$(basename "$f")" "$f" 1
      done
      ;;
    tok)
      [ -f "$path" ] && [ -s "$path" ] || continue
      note_file "$rel" "$path" 1
      ;;
    env)
      [ -f "$path" ] || continue
      n="$(grep -E -i -c "$SECRET_NAME_RE" "$path" 2>/dev/null || true)"
      n="${n:-0}"
      [ "$n" -gt 0 ] 2>/dev/null || continue
      note_file "$rel" "$path" "$n"
      if [ "$MODE" = "names" ]; then
        vars="$(grep -E -i "$SECRET_NAME_RE" "$path" 2>/dev/null | sed -E 's/^[[:space:]]*(export[[:space:]]+)?//; s/=.*$//' | tr '\n' ' ')"
        NAMES_OUT="${NAMES_OUT}    имена переменных: ${vars}\n"
      fi
      ;;
  esac
done <<EOF
$KNOWN_PLACES
EOF

if [ "$MODE" = "signal" ]; then
  if [ "$FILES" -gt 0 ]; then
    echo "Секреты лежат открытыми файлами: $FILES (с правами шире 600: $WIDE). Подробности: bash scripts/iwe-secret-report.sh"
  fi
  exit 0
fi

echo "Отчёт о секретах в открытых файлах (только чтение, значения не показываются)"
echo "Проверено известных мест: $CHECKED (~/.secrets, ~/.config/aist/env, ~/.zshenv, ~/.iwe-env, ~/.iwe/hindsight.env, ~/.iwe/.proxy-env, ~/.wakatime/oauth_token, ~/.exocortex.env, ~/.hermes/mcp-tokens)"
echo "Файлов с открытыми секретами: $FILES"
echo "Строк или токенов в них: $LINES"
echo "Файлов с правами шире 600: $WIDE"
if [ "$FILES" -eq 0 ]; then
  echo "В известных местах открытых секретов не найдено. Это не гарантия: другие места не проверялись."
else
  echo "Что делать: смените ключ у выдатчика, не кладите файл в git и в резервные копии без шифрования. Ключ можно перенести в зашифрованное хранилище: bash scripts/iwe-secret.sh help."
fi
if [ "$MODE" = "names" ] && [ -n "$NAMES_OUT" ]; then
  echo "По местам (число секретов в файле):"
  printf '%b' "$NAMES_OUT"
fi
exit 0
