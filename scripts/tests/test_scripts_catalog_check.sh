#!/usr/bin/env bash
# test_scripts_catalog_check.sh — generate-catalogs.py --check catches an incomplete
# or stale docs/scripts-catalog.md (WP-5 F81.6). Runs on a synthetic repo root.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GEN="$ROOT/scripts/generate-catalogs.py"
# python-resolver contract: no bare python3 — resolve via find-python3.sh
PYTHON3=$("$ROOT/scripts/lib/find-python3.sh" --stdlib-only) || { echo "FAIL: python3 not found (find-python3.sh)" >&2; exit 1; }
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
fails=0
ok()   { echo "  ✅ $1"; }
bad()  { echo "  ❌ $1"; fails=$((fails + 1)); }

mkdir -p "$WORK/scripts" "$WORK/docs"
printf '#!/bin/bash\n# day-close.sh — closes the day\n' > "$WORK/scripts/day-close.sh"
printf '#!/bin/bash\n# check-thing.sh — checks a thing\n' > "$WORK/scripts/check-thing.sh"
printf '#!/bin/bash\n# ci-only.sh — not delivered\n' > "$WORK/scripts/ci-only.sh"
cat > "$WORK/update-manifest.json" <<'EOF'
{"files": [{"path": "scripts/day-close.sh"}, {"path": "scripts/check-thing.sh"}]}
EOF

# 1. A catalog that misses a delivered script fails the check and names it.
cat > "$WORK/docs/scripts-catalog.md" <<'EOF'
| Скрипт | Путь | Что делает |
|--------|------|------------|
| `day-close.sh` | `scripts/day-close.sh` | closes the day |
EOF
if out=$("$PYTHON3" "$GEN" --root "$WORK" --check 2>&1); then
    bad "missing script: --check passed"
elif grep -q "нет в каталоге: scripts/check-thing.sh" <<<"$out"; then
    ok "missing script: --check fails and names scripts/check-thing.sh"
else
    bad "missing script: unexpected output: $out"
fi

# 2. Regenerating fixes it; the undelivered script stays out; groups are headings.
"$PYTHON3" "$GEN" --root "$WORK" --only scripts >/dev/null
if "$PYTHON3" "$GEN" --root "$WORK" --check >/dev/null 2>&1; then
    ok "after --only scripts: --check passes"
else
    bad "after --only scripts: --check still fails"
fi
grep -q 'scripts/ci-only.sh' "$WORK/docs/scripts-catalog.md" \
    && bad "undelivered scripts/ci-only.sh is listed" \
    || ok "undelivered scripts/ci-only.sh is not listed"
grep -q '^## Ритм работы: день, неделя, сессия$' "$WORK/docs/scripts-catalog.md" \
    && grep -q '^## Проверки и диагностика$' "$WORK/docs/scripts-catalog.md" \
    && ok "scripts are grouped by purpose" \
    || bad "group headings missing"
[ ! -e "$WORK/docs/skills-catalog.md" ] \
    && ok "--only scripts writes no other catalog" \
    || bad "--only scripts also wrote skills-catalog.md"

# 3. A listed script that is no longer delivered fails the check.
printf '| `gone.sh` | `scripts/gone.sh` | removed |\n' >> "$WORK/docs/scripts-catalog.md"
if out=$("$PYTHON3" "$GEN" --root "$WORK" --check 2>&1); then
    bad "dead row: --check passed"
elif grep -q "не доставляется или не существует: scripts/gone.sh" <<<"$out"; then
    ok "dead row: --check fails and names scripts/gone.sh"
else
    bad "dead row: unexpected output: $out"
fi

echo "scripts-catalog check: $([ "$fails" -eq 0 ] && echo 'all passed' || echo "$fails failed")"
[ "$fails" -eq 0 ]
