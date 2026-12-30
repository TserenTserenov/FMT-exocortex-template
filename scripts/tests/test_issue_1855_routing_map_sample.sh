#!/usr/bin/env bash
# Regression coverage for issue #1855, point 2: strategy-session step 02 tells the
# agent to create docs/Routing-Map.md from a sample in the template folder. On an
# installation that was set up before the routing map existed and then only
# updated, the template folder holds just what update-manifest.json delivers, so
# the sample the step names must be one the manifest generator delivers.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
STEP="$ROOT/roles/strategist/prompts/strategy-session-weekly/steps/02-inbox.md"
GENERATOR="$ROOT/generate-manifest.sh"

fail=0
pass() { echo "  ✅ PASS: $*"; }
fail_test() { echo "  ❌ FAIL: $*" >&2; fail=1; }

# Sample paths named in backticks by the step: anything ending in docs/Routing-Map.md
# other than the governance repo's own docs/Routing-Map.md.
# bash 3.2 of macOS has no mapfile.
samples=()
while IFS= read -r sample; do samples+=("$sample"); done < <(grep -o '`[^`]*docs/Routing-Map\.md`' "$STEP" | tr -d '`' \
    | grep -v '^docs/Routing-Map\.md$' | sort -u)

if [ "${#samples[@]}" -eq 0 ]; then
    fail_test "шаг 02 не называет образец карты маршрутизации"
fi

# The curated arrays and is_explicit_include() are pure literals; extract that block
# the same way scripts/check-delivery-route-label.sh does instead of running the generator.
classifier=$(sed -n '/^SKIP_PATTERNS=(/,/^is_explicit_include() {/p' "$GENERATOR"; \
    sed -n '/^is_explicit_include() {/,/^}/p' "$GENERATOR" | tail -n +2)

delivered() {
    bash -c "$classifier"'
rel="$1"
if is_explicit_include "$rel" "${GITHUB_EXPLICIT_INCLUDE[@]}" "${SCRIPT_CONTRACT_EXPLICIT_INCLUDE[@]}" \
    "${PLATFORM_HOOKS_EXPLICIT_INCLUDE[@]}" "${AGENT_FAULT_EXPLICIT_INCLUDE[@]}"; then exit 0; fi
for pattern in "${SKIP_PATTERNS[@]}"; do case "$rel" in $pattern*) exit 1 ;; esac; done
exit 0' _ "$1"
}

for sample in "${samples[@]}"; do
    if [ -f "$ROOT/$sample" ]; then
        pass "образец $sample лежит в шаблоне"
    else
        fail_test "образца $sample нет в шаблоне"
    fi
    if delivered "$sample"; then
        pass "образец $sample доставляется обновлением"
    else
        fail_test "образец $sample не входит в сводку обновления — обновлённая установка его не получит"
    fi
done

if [ "$fail" -eq 0 ]; then
    echo "PASS: test_issue_1855_routing_map_sample.sh"
    exit 0
fi
echo "FAIL: test_issue_1855_routing_map_sample.sh" >&2
exit 1
