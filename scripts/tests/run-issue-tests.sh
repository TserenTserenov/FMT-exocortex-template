#!/usr/bin/env bash
# run-issue-tests.sh — single versioned runner for issue-regression tests
# (WP-529 F6, peer-session 2026-08-19-01, codex V3).
#
# A new scripts/tests/test_issue_*.sh is picked up by mere existence of the
# file. Legacy-named issue regressions live in ADDITIONAL_ISSUE_TESTS below:
# they are explicit so a file cannot merely be shipped while remaining dormant.
# Stable order, shebang sanity check, run all, fail on any.
# This closes the recurring class "test sat in the repo, never wired into CI"
# (issue #226 in July; then the entire test_issue_* family found unwired on
# 18.08 by an external user). *.py siblings need the pytest context of
# scripts/tests and are listed here, not run — silence would read as coverage.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# The tests run as no agent, as in CI: a conversation id or agent name inherited
# from the agent that started the suite changes what the session guard records
# (WP-592 F7). Tests that need an identity set their own.
unset CLAUDE_CODE_SESSION_ID CODEX_THREAD_ID IWE_AGENT
# Kimi sets no variable and is recognised by its process (#2005): switch that off too.
export IWE_NO_PROCESS_PROBE=1
shopt -s nullglob
# Many tests swap HOME for a fake one. A `pip install --user` PyYAML lives under
# the real HOME and vanished with it, so those tests failed only on machines
# with a user-site install (issues #1342, #1343). Pin it once for every test.
PYTHONUSERBASE="${PYTHONUSERBASE:-$(python3 -m site --user-base 2>/dev/null || true)}"
export PYTHONUSERBASE

fail=0
ran=0
ADDITIONAL_ISSUE_TESTS=(
    "scripts/tests/test-cloud-health-open-sessions-1925.sh"
    "scripts/tests/test-windows-role-schedule-1917.sh"
    "scripts/tests/test-concept-kind-root-1898.sh"
    "scripts/tests/test-session-guard-auto-isolate-1896.sh"
    "scripts/tests/test-session-guard-main-folder-warning.sh"
    "scripts/tests/test-session-guard-iwe-root-1894.sh"
    "scripts/tests/test-exocortex-publish-empty-dirs-1937.sh"
    "scripts/tests/test_wp529_audit_044_small.sh"
    "scripts/tests/test-1743-task-tools.sh"
    "scripts/tests/test_secret_report.sh"
    "scripts/tests/test_iwe_secret.sh"
    "scripts/tests/test-wp262-setup-mcp-signin.sh"
    "scripts/tests/test_check_skill_method_duplicates.sh"
    "scripts/tests/test_setup_validate_exit_code.sh"
    "scripts/tests/test_check_wp_card_schema.sh"
    "scripts/tests/test_create_wp_artifactor_gate.sh"
    "scripts/tests/test_create_wp_card_template.sh"
    "scripts/tests/test_create_wp_contract.sh"
    "scripts/tests/test_create_wp_hypothesis_relation.sh"
    "scripts/tests/test_create_wp_isolated_copy.sh"
    "scripts/tests/test_create_wp_registry_coherence.sh"
    "scripts/tests/test_create_wp_repeat_and_cwd.sh"
    "scripts/tests/test_create_wp_verification_class.sh"
    "scripts/tests/test_fresh_seed_reproduction.sh"
    "scripts/tests/test_generate_manifest_registers_setup_exclusions.sh"
    "scripts/tests/test_hindsight_docs_contract.sh"
    "scripts/tests/test_hook_classification.sh"
    "scripts/tests/test_launchd_identity_runtime.sh"
    "scripts/tests/test_update_install_path_guard.sh"
    "scripts/tests/test_1229_sync_bundle.sh"
    "scripts/tests/test_1230_publish.sh"
    "scripts/tests/test_1231_artifactor.sh"
    "scripts/tests/test-artifactor-registry-status-1855.sh"
    "scripts/tests/test-update-other-template-copy.sh"
    "scripts/tests/test_update_install_path_guard_provenance.sh"
    "scripts/tests/test_changelog_append_blank_lines.sh"
    "scripts/tests/test_update_drop_dead_railway_mcp.sh"
    "scripts/tests/test_update_settings_merge_drift.sh"
    "scripts/tests/test_update_lib_load.sh"
    "scripts/tests/test_codex_report_lib.sh"
    "scripts/tests/test-update-rate-limit-hint.sh"
    ".claude/hooks/tests/test-session-open-gate.sh"
    ".claude/hooks/tests/test-issue-1657-secret-file-read-block-kimi-envelope.sh"
    ".claude/hooks/tests/test-secret-file-read-block-names-and-env.sh"
    ".claude/hooks/tests/test-protocol-artifact-validate-mandatory-fail-closed.sh"
    "scripts/tests/test_template_hygiene_checks.sh"
    "scripts/tests/test-issue-1411-secret-scan-fp.sh"
    "scripts/tests/test-issue-1411-update-rollback-unrelated-history.sh"
    "scripts/tests/test-wp529-f261-rollback-by-installed-version.sh"
    "scripts/tests/test-wp529-f261-release-branch-base.sh"
    "scripts/tests/test-wp529-f261-changelog-append-fields.sh"
    "scripts/tests/test-wp529-f268-release-from-branch.sh"
    "scripts/tests/test-wp529-f268-release-watchdog.sh"
    "scripts/tests/test-wp529-f268-merge-back-changelog.sh"
    ".claude/hooks/tests/test-issue-1411-stop-gate-blocked-skill.sh"
    "scripts/tests/test_kimi_standalone_preflight.sh"
    "scripts/tests/peer-fanout-smoke.sh"
    "scripts/tests/test-check-repo-residue.sh"
    "scripts/tests/wp-inbox-close-gate-smoke.sh"
    "scripts/tests/test_wp592_caller_identity.sh"
    "scripts/tests/test_wp529_i40_dayopen_7a3_guard.sh"
    "scripts/tests/session-guard-second-open-warning-smoke.sh"
)

run_shell_test() {
    local t="$1"
    local name
    name=$(basename "$t")
    if [ ! -f "$t" ]; then
        echo "❌ $name: зарегистрированный regression-файл отсутствует"
        fail=$((fail+1))
        return 0
    fi
    if ! head -1 "$t" | grep -q '^#!'; then
        echo "❌ $name: нет shebang — файл не запускаем"
        fail=$((fail+1))
        return 0
    fi
    echo "=== $name ==="
    if bash "$t"; then
        ran=$((ran+1))
    else
        echo "❌ $name: упал"
        fail=$((fail+1))
    fi
}

for t in "$ROOT"/scripts/tests/test_issue_*.sh; do
    run_shell_test "$t"
done
for t in "${ADDITIONAL_ISSUE_TESTS[@]}"; do
    run_shell_test "$ROOT/$t"
done

for t in "$ROOT"/scripts/tests/test_issue_*.py; do
    echo "ℹ $(basename "$t"): python-тест, запускается через pytest — вне scope этого раннера"
done

echo "---"
echo "issue-tests: прошло=$ran, упало=$fail"
# Cold review 2026-08-19: an empty family must not read as green — zero
# executed tests means the glob/layout broke, not that everything passed.
[ "$fail" -eq 0 ] && [ "$ran" -gt 0 ]
