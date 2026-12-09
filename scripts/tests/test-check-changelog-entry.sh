#!/usr/bin/env bash
# test-check-changelog-entry.sh — сценарии гейта scripts/check-changelog-entry.sh
# на временном git-репозитории. Каждый сценарий проверяет наблюдаемый
# результат (код выхода и текст вердикта), не факт запуска скрипта.

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CHECK="$HERE/scripts/check-changelog-entry.sh"
DIFF_CHECK="$HERE/scripts/changelog-diff-lines.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

git -C "$TMP" init -q -b main
git -C "$TMP" config user.email t@example.invalid
git -C "$TMP" config user.name t

BASE_CHANGELOG='# Changelog

## [Unreleased]

## [1.0.0] - 2026-01-01

### Fixed

- old entry (#1)
'
printf '%s' "$BASE_CHANGELOG" > "$TMP/CHANGELOG.md"
git -C "$TMP" add CHANGELOG.md
git -C "$TMP" commit -q -m base
BASE="$(git -C "$TMP" rev-parse HEAD)"

fail=0
# run_case <name> <expected-exit> <expected-text> <changelog-content> [pr-number]
run_case() {
    local name="$1" want_rc="$2" want_text="$3" content="$4" pr="${5:-42}"
    git -C "$TMP" checkout -q "$BASE" 2>/dev/null
    printf '%s' "$content" > "$TMP/CHANGELOG.md"
    git -C "$TMP" commit -q -am "case" --allow-empty
    local out rc
    out="$(cd "$TMP" && bash "$CHECK" "$BASE" HEAD "$pr")"; rc=$?
    if [[ "$rc" -ne "$want_rc" || "$out" != *"$want_text"* ]]; then
        echo "FAIL [$name]: rc=$rc (want $want_rc), out=$out"
        fail=1
    else
        echo "ok   [$name]"
    fi
}

run_case "entry with PR ref under subsection" 0 "PASS" '# Changelog

## [Unreleased]

### Fixed

- [behavior] fixed the thing (#42)

## [1.0.0] - 2026-01-01

### Fixed

- old entry (#1)
'

run_case "no CHANGELOG change" 1 "не добавил ни одного пункта" "$BASE_CHANGELOG"

run_case "entry without PR ref" 1 "не ссылается на этот PR" '# Changelog

## [Unreleased]

### Fixed

- fixed the thing without a number

## [1.0.0] - 2026-01-01

### Fixed

- old entry (#1)
'

run_case "entry references another PR number (#420 is not #42)" 1 "не ссылается на этот PR" '# Changelog

## [Unreleased]

### Fixed

- fixed the thing (#420)

## [1.0.0] - 2026-01-01

### Fixed

- old entry (#1)
'

run_case "entry added to a released section only" 1 "не добавил ни одного пункта" '# Changelog

## [Unreleased]

## [1.0.0] - 2026-01-01

### Fixed

- old entry (#1)
- cosmetic edit in a released section (#42)
'

run_case "entry outside any subsection" 1 "вне подраздела" '# Changelog

## [Unreleased]

- loose bullet (#42)

## [1.0.0] - 2026-01-01

### Fixed

- old entry (#1)
'

run_case "urgent entry with the number after the markers" 0 "PASS" '# Changelog

## [Unreleased]

### Fixed

- [security] [act-now] (#42) rotate the key

## [1.0.0] - 2026-01-01
'

run_case "urgent entry with the number elsewhere is refused" 1 "срочная запись должна начинаться" '# Changelog

## [Unreleased]

### Fixed

- [security] [act-now] rotate the key (#42)

## [1.0.0] - 2026-01-01
'

LONG_TAIL="$(printf 'x%.0s' {1..600})"
MANY_ENTRIES="$(for n in {1..60}; do printf -- '- [behavior] entry %s %s (#42)\n' "$n" "$LONG_TAIL"; done)"
run_case "malformed urgent entry is refused in a large change" 1 "срочная запись должна начинаться" "# Changelog

## [Unreleased]

### Fixed

- [security] [act-now] rotate the key (#42)
$MANY_ENTRIES

## [1.0.0] - 2026-01-01
"

# Usage error: non-numeric PR number must exit 2.
out="$(cd "$TMP" && bash "$CHECK" "$BASE" HEAD abc 2>&1)"; rc=$?
if [[ "$rc" -eq 2 ]]; then echo "ok   [usage error exits 2]"; else echo "FAIL [usage error]: rc=$rc out=$out"; fail=1; fi

# The same CHANGELOG is used by the security notification extractor. Its
# empty result is valid only after a successful read/diff; extraction errors
# must not silently become "no new security lines".
check_extractor() {
    local name="$1" want_rc="$2" want_out="$3" want_err="$4" base="$5"
    local fixture_path="${6:-$PATH}" out err rc err_matches=1
    PATH="$fixture_path" IWE_TEMPLATE="$TMP" bash "$DIFF_CHECK" "$base" --act-now-only \
        > "$TMP/.extract-out" 2> "$TMP/.extract-err"
    rc=$?
    out="$(cat "$TMP/.extract-out")"
    err="$(cat "$TMP/.extract-err")"
    if [[ -z "$want_err" ]]; then
        [[ -z "$err" ]] || err_matches=0
    else
        [[ "$err" == *"$want_err"* ]] || err_matches=0
    fi
    if [[ "$rc" -ne "$want_rc" || "$out" != "$want_out" || "$err_matches" -eq 0 ]]; then
        echo "FAIL [$name]: rc=$rc (want $want_rc), out=$out (want $want_out), err=$err (want *$want_err*)"
        fail=1
    else
        echo "ok   [$name]"
    fi
}

git -C "$TMP" checkout -q "$BASE" 2>/dev/null
cat > "$TMP/CHANGELOG.md" <<'CHANGELOG'
# Changelog

## [Unreleased]

### Fixed

- [behavior] ordinary change (#42)

## [1.0.0] - 2026-01-01

### Fixed

- old entry (#1)
CHANGELOG
git -C "$TMP" commit -q -am ordinary
ORDINARY="$(git -C "$TMP" rev-parse HEAD)"
check_extractor "healthy non-security diff stays empty" 0 "" "" "$BASE"

# add_entry <line> <message>: append one CHANGELOG entry above the released section and commit it.
add_entry() {
    awk -v entry="$1" '/^## \[1\.0\.0\]/ { print entry; print "" } { print }' "$TMP/CHANGELOG.md" > "$TMP/.changelog-new"
    mv "$TMP/.changelog-new" "$TMP/CHANGELOG.md"
    git -C "$TMP" commit -q -am "$2"
}

add_entry "- [security] ordinary fix (#43)" security
check_extractor "ordinary security entry is not urgent" 0 "" "" "$ORDINARY"

PLAIN="$(git -C "$TMP" rev-parse HEAD)"
add_entry "- [security] [act-now] (#44) rotate the key" urgent
check_extractor "act-now entry is returned" 0 "- [security] [act-now] (#44) rotate the key" "" "$PLAIN"
check_extractor "initial-push zero base returns act-now entry" 0 "- [security] [act-now] (#44) rotate the key" "" \
    "0000000000000000000000000000000000000000"

URGENT="$(git -C "$TMP" rev-parse HEAD)"
sed -i.bak 's/rotate the key/rotate the key today/' "$TMP/CHANGELOG.md"
rm "$TMP/CHANGELOG.md.bak"
git -C "$TMP" commit -q -am reword
check_extractor "edited act-now entry is not sent again" 0 "" "" "$URGENT"

REWORDED="$(git -C "$TMP" rev-parse HEAD)"
add_entry "- [security] [act-now] rotate the other key (#45)" misplaced
check_extractor "act-now entry without leading number fails closed" 1 "" "ERROR: act-now entry must start with" "$REWORDED"
git -C "$TMP" reset -q --hard "$REWORDED"

unknown_rc=0
IWE_TEMPLATE="$TMP" bash "$DIFF_CHECK" "$REWORDED" --security-only > /dev/null 2>&1 || unknown_rc=$?
if [[ "$unknown_rc" -eq 2 ]]; then echo "ok   [unknown filter argument exits 2]"; else echo "FAIL [unknown filter argument]: rc=$unknown_rc"; fail=1; fi

check_extractor "bad base fails closed" 1 "" "ERROR: git diff failed" deadbeef
# #1727: a well-formed base that is gone (force-push or rollback) yields no lines and a
# warning, not a red run and not a resend of the top block.
check_extractor "unreachable full-SHA base warns and returns nothing" 0 "" \
    "is unreachable (force-push or rollback?)" 1111111111111111111111111111111111111111

rm "$TMP/CHANGELOG.md"
check_extractor "missing CHANGELOG fails closed" 1 "" "ERROR: CHANGELOG.md is missing" "$ORDINARY"

# Run the actual warning-only workflow block with the CHANGELOG absent. The
# security notifier fails closed; this advisory job must instead report that
# its check was not performed, without claiming PASS or silently saying SKIP.
WARNING_RUN="$(python3 - "$HERE/.github/workflows/validate-template.yml" <<'PY'
import pathlib
import sys

source = pathlib.Path(sys.argv[1]).read_text()
marker = "      - name: Warn on unlabeled security-like CHANGELOG entries\n        run: |\n"
start = source.find(marker)
if start < 0:
    sys.exit("warning workflow step not found")
block = []
for line in source[start + len(marker):].splitlines():
    if line.startswith("          "):
        block.append(line[10:])
    elif not line.strip():
        block.append("")
    else:
        break
script = "\n".join(block)
script = script.replace("${{ github.event_name }}", "push")
script = script.replace("${{ github.event.before }}", "deadbeef")
script = script.replace("${{ github.event.pull_request.base.sha }}", "deadbeef")
print(script)
PY
)"
warning_out="$(cd "$TMP" && bash --noprofile --norc -e -o pipefail -c "$WARNING_RUN" 2>&1)"; warning_rc=$?
if [[ "$warning_rc" -eq 0 && "$warning_out" == *"::warning file=CHANGELOG.md::"* &&
      "$warning_out" == *"проверка меток не выполнена"* && "$warning_out" != *"PASS:"* &&
      "$warning_out" != *"SKIP:"* ]]; then
    echo "ok   [warning-only workflow reports missing CHANGELOG]"
else
    echo "FAIL [warning-only workflow missing CHANGELOG]: rc=$warning_rc out=$warning_out"
    fail=1
fi
git -C "$TMP" restore CHANGELOG.md

mkdir "$TMP/fixture-bin"
cat > "$TMP/fixture-bin/awk" <<'AWK'
#!/bin/sh
echo "fixture awk failure" >&2
exit 7
AWK
chmod +x "$TMP/fixture-bin/awk"
check_extractor "initial-push read failure fails closed" 1 "" "ERROR: CHANGELOG.md extraction failed" \
    "0000000000000000000000000000000000000000" "$TMP/fixture-bin:$PATH"
check_extractor "diff parsing failure fails closed" 1 "" "ERROR: CHANGELOG diff parsing failed" \
    "$ORDINARY" "$TMP/fixture-bin:$PATH"

# The advisory workflow must distinguish grep's ordinary no-match (1) from
# a tool failure (>1) in both keyword and prefix checks.
CVE_BASE="$(git -C "$TMP" rev-parse HEAD)"
sed -i.bak '/- \[security\] ordinary fix (#43)/a\
- [behavior] CVE-2026-9999 is fixed (#42)
' "$TMP/CHANGELOG.md"
rm "$TMP/CHANGELOG.md.bak"
git -C "$TMP" commit -q -am cve
WARNING_RUN_CVE="${WARNING_RUN//deadbeef/$CVE_BASE}"
mkdir "$TMP/scripts"
ln -s "$DIFF_CHECK" "$TMP/scripts/changelog-diff-lines.sh"
REAL_GREP="$(command -v grep)"
mkdir "$TMP/grep-bin"
cat > "$TMP/grep-bin/grep" <<'GREP'
#!/bin/sh
if [ "$FAIL_GREP_MODE" = first ] || [ "$1" != -qiE ]; then
    echo "fixture grep failure" >&2
    exit 7
fi
exec "$REAL_GREP" "$@"
GREP
chmod +x "$TMP/grep-bin/grep"

check_warning_grep() {
    local name="$1" mode="$2" want_text="$3" want_pass="$4" path="$PATH"
    local out rc pass_ok=0
    [[ "$mode" == healthy ]] || path="$TMP/grep-bin:$PATH"
    out="$(cd "$TMP" && PATH="$path" IWE_TEMPLATE="$TMP" FAIL_GREP_MODE="$mode" REAL_GREP="$REAL_GREP" \
        bash --noprofile --norc -e -o pipefail -c "$WARNING_RUN_CVE" 2>&1)"
    rc=$?
    if [[ "$want_pass" == yes && "$out" == *"PASS: проверка завершена"* ]]; then
        pass_ok=1
    elif [[ "$want_pass" == no && "$out" != *"PASS:"* ]]; then
        pass_ok=1
    fi
    if [[ "$rc" -eq 0 && "$out" == *"$want_text"* && "$pass_ok" -eq 1 ]]; then
        echo "ok   [$name]"
    else
        echo "FAIL [$name]: rc=$rc, out=$out"
        fail=1
    fi
}

check_warning_grep "healthy CVE line gets missing-label warning" healthy "возможно security-пункт без метки" yes
check_warning_grep "keyword grep failure reports unchecked warning" first "Поиск security-ключевых слов завершился с кодом 7; проверка меток не выполнена" no
check_warning_grep "prefix grep failure reports unchecked warning" second "Поиск метки [security] завершился с кодом 7; проверка меток не выполнена" no

git -C "$TMP" checkout -q "$ORDINARY" 2>/dev/null
WARNING_RUN_ORDINARY="${WARNING_RUN//deadbeef/$BASE}"
ordinary_out="$(cd "$TMP" && IWE_TEMPLATE="$TMP" bash --noprofile --norc -e -o pipefail \
    -c "$WARNING_RUN_ORDINARY" 2>&1)"; ordinary_rc=$?
if [[ "$ordinary_rc" -eq 0 && "$ordinary_out" == *"PASS: проверка завершена"* &&
      "$ordinary_out" != *"::warning"* ]]; then
    echo "ok   [ordinary line keeps advisory check green]"
else
    echo "FAIL [ordinary advisory line]: rc=$ordinary_rc out=$ordinary_out"
    fail=1
fi

exit "$fail"
