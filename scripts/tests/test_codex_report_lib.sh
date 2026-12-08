#!/usr/bin/env bash
# WP-5 F81.6 part D: setup/lib/codex-hooks-report.sh and its loader in update.sh.
#   1. codex_hooks_merge_entries: "N: a; b" for the KIND lines of a codex-hooks-merge.py
#      report, empty when there are none;
#   2. the library is pure: sourcing it prints nothing and only sets its version and function;
#   3. load_codex_hooks_report_lib, cut out of update.sh: takes the downloaded copy first, the
#      installed one otherwise; refuses a missing library, one without a version, an older one
#      and one without the function, also when the environment carries a stale version or an
#      exported function; accepts a newer one (functions are only ever widened).
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
LIB="$ROOT/setup/lib/codex-hooks-report.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

fail=0
ok() { echo "  ok: $*"; }
bad() { echo "  FAIL: $*" >&2; fail=1; }

# --- 1. the report reader ----------------------------------------------------
entries() {  # KIND REPORT -> what codex_hooks_merge_entries prints, then "|rc=N"
    bash -c '. "$1"; codex_hooks_merge_entries "$2" "$3"; echo "|rc=$?"' _ "$LIB" "$1" "$2"
}
check_entries() {  # WANT KIND REPORT TEXT
    local got
    got=$(entries "$2" "$3")
    if [ "$got" = "$1|rc=0" ]; then ok "$4"; else bad "$4 (got '$got', want '$1|rc=0')"; fi
}
TAB=$(printf '\t')
REPORT="kept${TAB}PreToolUse [Bash]: own-guard.sh
removed${TAB}Stop: old-platform.py
kept${TAB}SessionStart: my-hello.sh
keptx${TAB}not a kind of its own
note without a tab"
check_entries "2: PreToolUse [Bash]: own-guard.sh; SessionStart: my-hello.sh" kept "$REPORT" \
    "kept: counted and joined in report order"
check_entries "1: Stop: old-platform.py" removed "$REPORT" "removed: only its own lines"
check_entries "" absent "$REPORT" "a kind with no lines: empty"
check_entries "" kept "" "an empty report: empty"
check_entries "1: a${TAB}b" kept "kept${TAB}a${TAB}b" "a tab inside the entry is kept"

# --- 2. purity ---------------------------------------------------------------
out=$(bash -c '. "$1"' _ "$LIB" 2>&1)
[ -z "$out" ] && ok "sourcing prints nothing" || bad "sourcing printed: $out"
ver=$(bash -c '. "$1"; printf %s "$CODEX_HOOKS_REPORT_LIB_VERSION"' _ "$LIB")
case "$ver" in
    ''|*[!0-9]*) bad "CODEX_HOOKS_REPORT_LIB_VERSION is not a number: '$ver'" ;;
    *) ok "CODEX_HOOKS_REPORT_LIB_VERSION=$ver" ;;
esac

# --- 3. the loader -----------------------------------------------------------
{
    grep '^CODEX_HOOKS_REPORT_LIB_MIN_VERSION=' "$ROOT/update.sh"
    sed -n '/^load_codex_hooks_report_lib() {/,/^}/p' "$ROOT/update.sh"
} > "$TMP/loader.sh"
if ! grep -q '^load_codex_hooks_report_lib() {' "$TMP/loader.sh" \
        || ! grep -q '^CODEX_HOOKS_REPORT_LIB_MIN_VERSION=' "$TMP/loader.sh"; then
    bad "load_codex_hooks_report_lib or CODEX_HOOKS_REPORT_LIB_MIN_VERSION not found in update.sh"
    echo "Result: FAIL"
    exit 1
fi
min=$(sed -n 's/^CODEX_HOOKS_REPORT_LIB_MIN_VERSION=//p' "$TMP/loader.sh")

# case_dir NAME — a fresh SCRIPT_DIR (installation) and TMPDIR_UPDATE (this run's download);
# every case has its own NAME
case_dir() {
    mkdir -p "$TMP/$1/install/setup/lib" "$TMP/$1/run/files/setup/lib"
    printf '%s' "$TMP/$1"
}
# load CASE [ENV...] — runs the loader; prints "rc=N", then on success what the loaded
# codex_hooks_merge_entries prints for one kept line, so the copy that was loaded is visible;
# stderr goes to CASE/err
load() {
    local c="$1"; shift
    env "$@" SCRIPT_DIR="$c/install" TMPDIR_UPDATE="$c/run" bash -c '
        . "$1"
        load_codex_hooks_report_lib; rc=$?
        echo "rc=$rc"
        [ "$rc" -eq 0 ] && echo "out=$(codex_hooks_merge_entries kept "$(printf "kept\tx")")"
        exit 0' _ "$TMP/loader.sh" 2>"$c/err"
}
# a stand-in library that prints FAKE, to tell it from the real one
fake_lib() {  # FILE VERSION|- [nofn]
    {
        [ "$2" = "-" ] || echo "CODEX_HOOKS_REPORT_LIB_VERSION=$2"
        [ "${3:-}" = "nofn" ] || echo 'codex_hooks_merge_entries() { printf FAKE; }'
    } > "$1"
}
REAL="$(printf 'rc=0\nout=1: x')"
FAKE="$(printf 'rc=0\nout=FAKE')"

c=$(case_dir missing)
res=$(load "$c")
if [ "$res" = "rc=1" ] && grep -q 'setup/lib/codex-hooks-report.sh не найдена' "$c/err"; then
    ok "missing library: refused with a message naming it"
else
    bad "missing library: '$res' err='$(cat "$c/err")'"
fi

c=$(case_dir installed)
cp "$LIB" "$c/install/setup/lib/codex-hooks-report.sh"
res=$(load "$c")
[ "$res" = "$REAL" ] && [ ! -s "$c/err" ] \
    && ok "installed copy only: loaded silently, the real function answers" \
    || bad "installed copy: '$res' err='$(cat "$c/err")'"

c=$(case_dir transition)
cp "$LIB" "$c/run/files/setup/lib/codex-hooks-report.sh"
res=$(load "$c")
[ "$res" = "$REAL" ] \
    && ok "transition run (downloaded copy only): loaded" \
    || bad "transition run: '$res' err='$(cat "$c/err")'"

c=$(case_dir prefer)
cp "$LIB" "$c/install/setup/lib/codex-hooks-report.sh"
fake_lib "$c/run/files/setup/lib/codex-hooks-report.sh" "$((min + 1))"
res=$(load "$c")
[ "$res" = "$FAKE" ] \
    && ok "downloaded copy wins over the installed one; a newer version is accepted" \
    || bad "preference or newer version: '$res' err='$(cat "$c/err")'"

c=$(case_dir noversion)
fake_lib "$c/install/setup/lib/codex-hooks-report.sh" -
res=$(load "$c" CODEX_HOOKS_REPORT_LIB_VERSION=99)
if [ "$res" = "rc=1" ] && grep -q 'не сообщает свою версию' "$c/err"; then
    ok "no version in the library: refused, a version from the environment does not count"
else
    bad "no version: '$res' err='$(cat "$c/err")'"
fi

c=$(case_dir badversion)
fake_lib "$c/install/setup/lib/codex-hooks-report.sh" "1a"
res=$(load "$c")
[ "$res" = "rc=1" ] && grep -q 'не сообщает свою версию' "$c/err" \
    && ok "a version that is not a number: refused" \
    || bad "non-numeric version: '$res' err='$(cat "$c/err")'"

c=$(case_dir older)
fake_lib "$c/install/setup/lib/codex-hooks-report.sh" "$((min - 1))"
res=$(load "$c")
if [ "$res" = "rc=1" ] && grep -q "нужна не ниже $min" "$c/err"; then
    ok "older library (version $((min - 1)) < $min): refused"
else
    bad "older library: '$res' err='$(cat "$c/err")'"
fi

# A rollback downloads the previous release's library; the installed one still fits.
c=$(case_dir rollback)
fake_lib "$c/run/files/setup/lib/codex-hooks-report.sh" "$((min - 1))"
cp "$LIB" "$c/install/setup/lib/codex-hooks-report.sh"
res=$(load "$c")
[ "$res" = "$REAL" ] && [ ! -s "$c/err" ] \
    && ok "older downloaded copy: the fitting installed one is loaded silently" \
    || bad "older downloaded copy: '$res' err='$(cat "$c/err")'"

c=$(case_dir nofn)
fake_lib "$c/install/setup/lib/codex-hooks-report.sh" "$min" nofn
# an exported function of the same name must not pass for the library's own
res=$(codex_hooks_merge_entries() { printf EXPORTED; }; export -f codex_hooks_merge_entries; load "$c")
if [ "$res" = "rc=1" ] && grep -q 'не определяет codex_hooks_merge_entries' "$c/err"; then
    ok "library without the function: refused, an exported function does not count"
else
    bad "no function: '$res' err='$(cat "$c/err")'"
fi

c=$(case_dir broken)
printf 'CODEX_HOOKS_REPORT_LIB_VERSION=%s\nreturn 3\n' "$min" > "$c/install/setup/lib/codex-hooks-report.sh"
res=$(load "$c")
[ "$res" = "rc=1" ] && grep -q 'не загрузилась' "$c/err" \
    && ok "a library whose sourcing fails: refused" \
    || bad "failing source: '$res' err='$(cat "$c/err")'"

echo "Result: $([ "$fail" -eq 0 ] && echo PASS || echo FAIL)"
exit "$fail"
