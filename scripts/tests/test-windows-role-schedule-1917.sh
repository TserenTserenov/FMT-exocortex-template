#!/usr/bin/env bash
# Regression for issue #1917 (item 1): on Windows the role installers printed one line and
# exited 0, so nobody learnt that no role was ever scheduled. The notice must be loud, give
# one ready schtasks command per task, keep paths with spaces intact, refuse paths it cannot
# quote, and stay within the Task Scheduler /TR limit (261 characters).
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
HINT="$ROOT/scripts/windows-role-schedule.sh"
NOTICE="$ROOT/roles/lib/windows-schedule-notice.sh"
fail=0
pass() { echo "  ✅ PASS: $*"; }
fail_test() { echo "  ❌ FAIL: $*" >&2; fail=1; }

# 1. Loud notice and two tasks for a workspace path with a space.
out=$(env -u IWE_RUNTIME bash "$HINT" --workspace "/c/Work Area/IWE" 2>&1); rc=$?
[ "$rc" -eq 0 ] && pass "spaced path: exit 0" || fail_test "spaced path: exit $rc"
case "$out" in *"расписание ролей IWE НЕ установлено"*) pass "notice says nothing is scheduled" ;; *) fail_test "no loud notice: $out" ;; esac
n=$(printf '%s\n' "$out" | grep -c '^schtasks /Create ')
[ "$n" -eq 2 ] && pass "two schtasks commands" || fail_test "expected 2 schtasks commands, got $n"
printf '%s\n' "$out" | grep -q "exec bash '/c/Work Area/IWE/.iwe-runtime/roles/synchronizer/scripts/scheduler.sh' dispatch" \
    && pass "dispatcher path kept whole inside quotes" || fail_test "dispatcher path broken: $out"
printf '%s\n' "$out" | grep -q "extractor.sh' inbox-check" && pass "extractor task present" || fail_test "extractor task missing"

# 2. Every printed /TR value fits the Task Scheduler limit for this ordinary path.
while IFS= read -r line; do
    tr=${line#*/TR \"}; tr=${tr%\"}
    tr=${tr//\\\"/\"}
    [ "${#tr}" -le 261 ] || fail_test "/TR is ${#tr} characters (> 261): $line"
done < <(printf '%s\n' "$out" | grep '^schtasks /Create ')
pass "/TR values checked against 261"

# 2a. cmd.exe toggles quoting on every `"` and knows no \" escape: outside its quotes no
# cmd operator may appear, or cmd runs it itself (a `2>/dev/null` there broke the command).
outside_quotes_clean() { # $1 = one command line; fails on & | < > ^ % outside cmd quotes
    local line=$1 inq=0 i ch
    for (( i = 0; i < ${#line}; i++ )); do
        ch=${line:i:1}
        if [ "$ch" = '"' ]; then inq=$((1 - inq)); continue; fi
        if [ "$inq" -eq 0 ]; then
            case "$ch" in '&'|'|'|'<'|'>'|'^'|'%') return 1 ;; esac
        fi
    done
    return 0
}
while IFS= read -r line; do
    outside_quotes_clean "$line" || fail_test "cmd.exe would interpret an operator outside quotes: $line"
done < <(printf '%s\n' "$out" | grep '^schtasks /Create ')
pass "no cmd.exe operator outside quotes"

# 3. A path too long for /TR gets a manual instruction instead of a broken command.
long="/c/$(printf 'x%.0s' $(seq 1 150))/IWE"
out=$(env -u IWE_RUNTIME bash "$HINT" --workspace "$long" 2>&1)
if printf '%s\n' "$out" | grep -q 'длиннее 261' && ! printf '%s\n' "$out" | grep -q '^schtasks /Create '; then
    pass "over-long path: manual instruction, no schtasks command"
else
    fail_test "over-long path handled wrongly: $out"
fi

# 4. A quote in the path cannot cross both quoting layers: refuse with exit 3.
q=$(printf '/c/Work/o%sneil/IWE' "'")
env -u IWE_RUNTIME bash "$HINT" --workspace "$q" >/dev/null 2>&1; rc=$?
[ "$rc" -eq 3 ] && pass "quote in path: refused (exit 3)" || fail_test "quote in path: expected exit 3, got $rc"

# 4a. cmd.exe operators and %VAR% in a path are refused the same way.
for bad in '/c/A&B/IWE' '/c/100%/IWE' '/c/x(y)/IWE' '/c/a>b/IWE'; do
    env -u IWE_RUNTIME bash "$HINT" --workspace "$bad" >/dev/null 2>&1; rc=$?
    [ "$rc" -eq 3 ] || fail_test "path $bad: expected exit 3, got $rc"
done
pass "cmd.exe operators in path: refused (exit 3)"

# 5. Missing workspace: exit 2.
env -u IWE_WORKSPACE bash "$HINT" >/dev/null 2>&1; rc=$?
[ "$rc" -eq 2 ] && pass "no workspace: exit 2" || fail_test "no workspace: expected exit 2, got $rc"

# 6. Off Windows the installer helper declines (returns 1) and prints nothing.
case "$(uname -s)" in
    MINGW*|MSYS*) echo "  SKIP: non-Windows branch of the notice helper" ;;
    *) out=$(bash -c 'source "$1"; iwe_windows_schedule_notice; echo "rc=$?"' _ "$NOTICE" 2>&1)
       [ "$out" = "rc=1" ] && pass "notice helper declines off Windows" || fail_test "notice helper off Windows: $out" ;;
esac

# 6a. Tasks already in Task Scheduler (schtasks faked): says so, prints no commands.
SCHT=$(mktemp -d)
printf '#!/bin/sh\nexit 0\n' > "$SCHT/schtasks"
chmod +x "$SCHT/schtasks"
out=$(PATH="$SCHT:$PATH" bash "$HINT" --workspace "/c/Work Area/IWE" 2>&1)
if printf '%s\n' "$out" | grep -q 'расписание ролей IWE поставлено' && ! printf '%s\n' "$out" | grep -q '^schtasks /Create '; then
    pass "tasks already present: reported, no commands"
else
    fail_test "tasks already present: $out"
fi
rm -rf "$SCHT"

# 7. On Windows (uname faked as Git Bash) the helper prints the notice and returns 0.
FAKE=$(mktemp -d)
trap 'rm -rf "$FAKE"' EXIT
printf '#!/bin/sh\necho MINGW64_NT-10.0-22631\n' > "$FAKE/uname"
chmod +x "$FAKE/uname"
out=$(PATH="$FAKE:$PATH" IWE_WORKSPACE="/c/Work Area/IWE" bash -c 'source "$1"; iwe_windows_schedule_notice; echo "rc=$?"' _ "$NOTICE" 2>&1)
if printf '%s\n' "$out" | grep -q 'расписание ролей IWE НЕ установлено' && printf '%s\n' "$out" | tail -1 | grep -qx 'rc=0'; then
    pass "notice helper on Windows: notice printed, returns 0"
else
    fail_test "notice helper on Windows: $out"
fi

exit "$fail"
