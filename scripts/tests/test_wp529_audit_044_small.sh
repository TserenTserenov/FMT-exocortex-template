#!/usr/bin/env bash
# WP-529: small findings of the audit of the published 0.44.0. Each case runs the real program
# or the real command line of the skill and checks what the person sees.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
passed=0 failed=0
ok()  { echo "  PASS: $1"; passed=$((passed + 1)); }
bad() { echo "  FAIL: $1" >&2; failed=$((failed + 1)); }
expect_eq()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: expected [$2], got [$3]"; fi; }
expect_has() { case "$3" in *"$2"*) ok "$1" ;; *) bad "$1: [$2] not found in: $3" ;; esac; }
expect_not() { case "$3" in *"$2"*) bad "$1: [$2] found in: $3" ;; *) ok "$1" ;; esac; }

echo "--- update.sh refuses a key it does not know ---"
for key in --adopt --chek; do
  OUT=$(cd "$TMP" && HOME="$TMP" bash "$ROOT/update.sh" "$key" 2>&1); RC=$?
  expect_eq "$key: usage error code" 1 "$RC"
  expect_has "$key: says that nothing was updated" "Обновление не запускалось" "$OUT"
done
OUT=$(cd "$TMP" && HOME="$TMP" bash "$ROOT/update.sh" --adopt archgate 2>&1)
expect_has "--adopt: names the program that takes it" "scripts/skill_links.py" "$OUT"
OUT=$(cd "$TMP" && HOME="$TMP" bash "$ROOT/update.sh" --chek 2>&1)
expect_has "unknown key: says what to do with a key of a newer version" "сначала обновитесь без него" "$OUT"
(cd "$TMP" && HOME="$TMP" bash "$ROOT/update.sh" --version) >/dev/null 2>&1
expect_eq "a known key still works" 0 "$?"

echo "--- week close: the switches work with the variables a session really has ---"
SKILL="$ROOT/.claude/skills/week-close/SKILL.md"
for pair in "backup_enabled BACKUP_DISABLED" "secrets_report_enabled SECRETS_REPORT_DISABLED"; do
  key=${pair% *} var=${pair#* }
  line=$(grep -E "^grep .*${key}" "$SKILL")
  [ -n "$line" ] || { bad "$key: the command is not found in the skill"; continue; }
  while IFS='|' read -r text want; do
    printf '%s\n' "$text" > "$TMP/params.yaml"
    got=$(env -u WORKSPACE_DIR IWE_WORKSPACE="$TMP" bash -c "$line; echo \$$var")
    expect_eq "[$text]" "$want" "$got"
  done <<CASES
$key: false|1
$key: False   # my own backup|1
$key: "false"|1
$key: no|1
$key: off|1
$key: 'false'|1
$key: true|0
# $key: false|0
other_$key: false|0
$key: falsehood|0
CASES
done

echo "--- week close: every place the workspace can be named ---"
mkdir -p "$TMP/home/IWE"
printf 'backup_enabled: false\n' > "$TMP/home/IWE/params.yaml"
line=$(grep -E "^grep .*backup_enabled" "$SKILL")
expect_eq "WORKSPACE_DIR" 1 "$(env -u IWE_WORKSPACE HOME="$TMP" WORKSPACE_DIR="$TMP/home/IWE" bash -c "$line; echo \$BACKUP_DISABLED")"
expect_eq "home folder by default" 1 "$(env -u IWE_WORKSPACE -u WORKSPACE_DIR HOME="$TMP/home" bash -c "$line; echo \$BACKUP_DISABLED")"

echo "--- the capability probe reads the backup switch the same way ---"
for lib in scripts/lib/iwe-capabilities.sh seed/strategy/scripts/lib/iwe-capabilities.sh; do
  while IFS='|' read -r text want; do
    printf '%s\n' "$text" > "$TMP/params.yaml"
    got=$(WORKSPACE_DIR="$TMP" bash -c "$(sed -n '/^cap_backup_off() {/,/^}/p' "$ROOT/$lib")"'
if cap_backup_off; then echo off; else echo on; fi')
    expect_eq "$lib [$text]" "$want" "$got"
  done <<'CASES'
backup_enabled: false|off
backup_enabled: False  # mine|off
backup_enabled: "no"|off
backup_enabled: true|on
backup_enabled: falsehood|on
CASES
done

echo "--- calendar choice: the key works in any position ---"
OUT=$(cd "$TMP" && HOME="$TMP" IWE_WORKSPACE="$TMP" bash "$ROOT/setup/optional/setup-calendar.sh" \
  --calendar X --choose-calendars --client-secrets "$TMP/absent" 2>&1 </dev/null)
expect_not "the key is not taken for an account name" "Аккаунт:" "$OUT"

echo "--- secrets store: the help is for a person ---"
OUT=$(bash "$ROOT/scripts/iwe-secret.sh" help)
expect_has "help is in Russian" "зашифрованное хранилище секретов" "$OUT"
expect_has "help names the WakaTime consumer" "allow wakatime-day-total WAKATIME_API_KEY" "$OUT"
expect_not "help has no internal notes" "routing:" "$OUT"
for command in init add allow run recovery-key add-recipient list doctor report; do
  expect_has "help lists $command" "
  $command" "$OUT"
done

echo "--- interrupted update: untouched files are not called the user's edits ---"
note() { bash -c "$(sed -n '/^resumed_update_note() {/,/^}/p' "$ROOT/update.sh")"'
RESUMED_UPDATE=$1; resumed_update_note' _ "$1"; }
expect_has "after an interruption the note is shown" "которых вы не меняли" "$(note true)"
expect_eq "otherwise nothing is added" "" "$(note false)"
expect_eq "both summaries show the note" 2 "$(grep -c '^    resumed_update_note$' "$ROOT/update.sh")"
expect_eq "resuming an update turns the note on" 1 "$(grep -c '^    RESUMED_UPDATE=true$' "$ROOT/update.sh")"

echo "passed: $passed, failed: $failed"
[ "$failed" -eq 0 ]
