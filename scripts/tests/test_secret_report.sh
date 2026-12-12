#!/usr/bin/env bash
# test_secret_report.sh - tests for scripts/iwe-secret-report.sh (WP-529 F290, stage 1).
#
# Checks: counts are right; a canary value never reaches any output mode; names stay
# hidden unless a human runs --names in a terminal; the report writes nothing; a home
# without any secret place does not fail; the week-close signal is silent when clean.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT/scripts/iwe-secret-report.sh"
CANARY="CANARY-VALUE-9f3a7c41"

pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1" >&2; }

assert_contains() { # name text needle
  case "$2" in *"$3"*) ok ;; *) bad "$1: expected to contain '$3', got: $2" ;; esac
}
assert_lacks() { # name text needle
  case "$2" in *"$3"*) bad "$1: must not contain '$3'" ;; *) ok ;; esac
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Home with four open secrets: two token files, two env-style lines
H="$TMP/home"
mkdir -p "$H/.secrets" "$H/.config/aist"
printf '%s\n' "$CANARY" > "$H/.secrets/openai_api_key"
printf '%s\n' "$CANARY" > "$H/.secrets/other_token"
printf 'OPENROUTER_API_KEY=%s\nPLAIN_SETTING=ok\n' "$CANARY" > "$H/.config/aist/env"
printf 'export TELEGRAM_BOT_TOKEN=%s\n' "$CANARY" > "$H/.zshenv"
chmod 600 "$H/.secrets/openai_api_key" "$H/.config/aist/env" "$H/.zshenv"
chmod 644 "$H/.secrets/other_token"

before="$(cd "$H" && find . -type f -exec cksum {} + | sort)"

# 1. Summary: counts, no values, no names
out="$(IWE_SECRET_REPORT_HOME="$H" bash "$SCRIPT" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && ok || bad "summary exit code is $rc, expected 0"
assert_contains "summary files" "$out" "Файлов с открытыми секретами: 4"
assert_contains "summary lines" "$out" "Строк или токенов в них: 4"
assert_contains "summary wide perms" "$out" "Файлов с правами шире 600: 1"
assert_contains "summary lists checked places" "$out" "Проверено известных мест: 9"
assert_lacks "summary leaks the value" "$out" "$CANARY"
assert_lacks "summary leaks a file name" "$out" "openai_api_key"
assert_lacks "summary leaks a variable name" "$out" "OPENROUTER_API_KEY"

# 2. Signal: one line, no values, no names
sig="$(IWE_SECRET_REPORT_HOME="$H" bash "$SCRIPT" --signal 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && ok || bad "signal exit code is $rc, expected 0"
assert_contains "signal count" "$sig" "Секреты лежат открытыми файлами: 4"
assert_lacks "signal leaks the value" "$sig" "$CANARY"
assert_lacks "signal leaks a file name" "$sig" "openai_api_key"
lines="$(printf '%s\n' "$sig" | grep -c .)"
[ "$lines" -eq 1 ] && ok || bad "signal must be one line, got $lines"

# 3. --names without a terminal is refused: exit 3, nothing on stdout
nout="$(IWE_SECRET_REPORT_HOME="$H" bash "$SCRIPT" --names 2>/dev/null </dev/null)"; rc=$?
[ "$rc" -eq 3 ] && ok || bad "--names without terminal: exit $rc, expected 3"
[ -z "$nout" ] && ok || bad "--names without terminal must print nothing to stdout, got: $nout"
aout="$(CLAUDECODE=1 IWE_SECRET_REPORT_HOME="$H" bash "$SCRIPT" --names 2>&1 </dev/null)"; rc=$?
[ "$rc" -eq 3 ] && ok || bad "--names under an agent marker: exit $rc, expected 3"
assert_lacks "--names refusal leaks the value" "$aout" "$CANARY"

# 4. Unknown argument
IWE_SECRET_REPORT_HOME="$H" bash "$SCRIPT" --nope >/dev/null 2>&1; rc=$?
[ "$rc" -eq 2 ] && ok || bad "unknown argument: exit $rc, expected 2"

# 5. The report writes nothing
after="$(cd "$H" && find . -type f -exec cksum {} + | sort)"
[ "$before" = "$after" ] && ok || bad "the report changed files in the home directory"
extra="$(find "$H" -newer "$SCRIPT" -type f 2>/dev/null | grep -v -e '\.secrets' -e '\.config' -e '\.zshenv' || true)"
[ -z "$extra" ] && ok || bad "the report created extra files: $extra"

# 6. Empty home: no failure, honest "nothing found", silent signal
E="$TMP/empty"
mkdir -p "$E"
eout="$(IWE_SECRET_REPORT_HOME="$E" bash "$SCRIPT" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && ok || bad "empty home: exit $rc, expected 0"
assert_contains "empty home count" "$eout" "Файлов с открытыми секретами: 0"
assert_contains "empty home is not a guarantee" "$eout" "Это не гарантия"
esig="$(IWE_SECRET_REPORT_HOME="$E" bash "$SCRIPT" --signal 2>&1)"
[ -z "$esig" ] && ok || bad "empty home: signal must be silent, got: $esig"

# 7. Empty token file and a harmless env line are not counted
C="$TMP/clean"
mkdir -p "$C/.secrets" "$C/.config/aist"
: > "$C/.secrets/empty_file"
printf 'PLAIN_SETTING=ok\nSOME_KEY=\n' > "$C/.config/aist/env"
cout="$(IWE_SECRET_REPORT_HOME="$C" bash "$SCRIPT" 2>&1)"
assert_contains "clean home count" "$cout" "Файлов с открытыми секретами: 0"

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
