#!/usr/bin/env bash
# test-release-body.sh — checks .github/scripts/release-body.sh on synthetic trees:
#   1. docs/releases/<X.Y.Z>/README.md is used when present;
#   2. an X.Y.0 release takes docs/releases/<X.Y>/README.md;
#   3. an X.Y.Z (Z > 0) release does not take the X.Y description, it takes its CHANGELOG section;
#   4. a text over the limit is cut at a line boundary, fits the limit and links the full section;
#   5. a version without a CHANGELOG section gets a one-line pointer.
set -uo pipefail
SCRIPT="$(cd "$(dirname "$0")" && pwd)/release-body.sh"
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT
fail=0
pass() { echo "PASS: $*"; }
bad() { echo "FAIL: $*" >&2; fail=1; }

# tree DIR — a CHANGELOG with sections 0.9.1 and 0.9.0, a 0.9 description, no 0.9.1 description.
tree() {
    mkdir -p "$1/docs/releases/0.9"
    {
        printf '# Changelog\n\n## [Unreleased]\n\n## [0.9.1] — 2026-12-10\n\n'
        printf -- '- fix line %s\n' 1 2 3
        printf '\n## [0.9.0] — 2026-12-01\n\n- feature line\n'
    } > "$1/CHANGELOG.md"
    printf 'Описание выпуска 0.9 для людей\n' > "$1/docs/releases/0.9/README.md"
}

run() {  # DIR VERSION [LIMIT] — prints the body
    (cd "$1" && RELEASE_BODY_LIMIT="${3:-120000}" bash "$SCRIPT" "$2" "$1/body.md" owner/repo >/dev/null) \
        && cat "$1/body.md"
}

tree "$TMP/a"
mkdir -p "$TMP/a/docs/releases/0.9.1"
printf 'Описание 0.9.1\n' > "$TMP/a/docs/releases/0.9.1/README.md"
[ "$(run "$TMP/a" 0.9.1)" = "Описание 0.9.1" ] && pass "exact version description is used" \
    || bad "exact version description not used: $(run "$TMP/a" 0.9.1 | head -2)"

tree "$TMP/b"
[ "$(run "$TMP/b" 0.9.0)" = "Описание выпуска 0.9 для людей" ] && pass "X.Y.0 takes the X.Y description" \
    || bad "X.Y.0 description not used: $(run "$TMP/b" 0.9.0 | head -2)"

body=$(run "$TMP/b" 0.9.1)
if grep -q '^- fix line 3$' <<<"$body" && ! grep -q 'feature line\|Описание выпуска' <<<"$body"; then
    pass "X.Y.1 takes its own CHANGELOG section, not the X.Y description"
else
    bad "X.Y.1 body: $body"
fi

tree "$TMP/c"
for i in $(seq 1 200); do printf -- '- long fix line number %s with some words\n' "$i"; done > "$TMP/c/lines"
python3 - "$TMP/c/CHANGELOG.md" "$TMP/c/lines" <<'PY'
import sys
p, lines = sys.argv[1], open(sys.argv[2], encoding="utf-8").read()
s = open(p, encoding="utf-8").read().replace("- fix line 3\n", "- fix line 3\n" + lines, 1)
open(p, "w", encoding="utf-8").write(s)
PY
body=$(run "$TMP/c" 0.9.1 2000)
len=$(printf '%s' "$body" | python3 -c 'import sys; print(len(sys.stdin.read()))')
if [ "$len" -le 2000 ] && grep -q 'https://github.com/owner/repo/blob/v0.9.1/CHANGELOG.md' <<<"$body" \
    && grep -q '^- fix line 1$' <<<"$body" && ! grep -qE 'number [0-9]+ with some$|number [0-9]+$' <<<"$body"; then
    pass "a body over the limit is cut at a line boundary ($len chars) and links the full section"
else
    bad "cut body: $len chars; tail: $(printf '%s' "$body" | tail -3 | tr '\n' '|')"
fi

tree "$TMP/d"
[ "$(run "$TMP/d" 0.9.7)" = "Release 0.9.7 — see CHANGELOG.md for details." ] && pass "missing section gives a pointer" \
    || bad "missing section body: $(run "$TMP/d" 0.9.7)"

[ "$fail" -eq 0 ] && echo "ALL PASS"
exit "$fail"
