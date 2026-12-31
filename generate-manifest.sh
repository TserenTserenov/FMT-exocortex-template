#!/bin/bash
# Generates update-manifest.json from the current repo contents.
# Run before a release: bash generate-manifest.sh
#
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MANIFEST="$SCRIPT_DIR/update-manifest.json"

# Version from CHANGELOG.md (the first ## [X.Y.Z])
VERSION=$(grep -m1 '^\#\# \[[0-9]' "$SCRIPT_DIR/CHANGELOG.md" | sed 's/.*\[\(.*\)\].*/\1/')

if [ -z "$VERSION" ]; then
    echo "ERROR: Не удалось извлечь версию из CHANGELOG.md"
    exit 1
fi

# An unresolved conflict leaves each conflicted path in the index at stages
# 1/2/3 with no stage 0 — plain `git ls-files` below lists such a path once
# per stage (3x), and every stage-3 duplicate silently became a manifest
# entry (found via 3 real CI failures on PR #1296/#1297, 2026-10-21: the
# duplicate CHANGELOG.md entries broke scripts/verify-manifest.sh). Fail
# before generating rather than ship a corrupt manifest.
UNMERGED=$(git -C "$SCRIPT_DIR" diff --name-only --diff-filter=U)
if [ -n "$UNMERGED" ]; then
    echo "ERROR: незавершённый конфликт слияния — запустите generate-manifest.sh после git add/rebase --continue:" >&2
    echo "$UNMERGED" >&2
    exit 1
fi

echo "Генерация манифеста v$VERSION..."

# === Exclusions that go neither into files nor into excluded_paths ===
SKIP_PATTERNS=(
    ".git/"
    ".github/"
    ".backups/"
    ".DS_Store"
    # generate-manifest.sh is DELIVERED since WP-529 F6 (Evgenii defect #4,
    # 18.08): the shipped scripts/verify-manifest.sh hard-depends on the
    # repo-root generator, so an update-only install kept a stale copy and
    # the B2 completeness check exited 1 on the user's machine.
    "update-manifest.json"
    "update-manifest.local.json"
    "seed/"
    "templates/"
)

# === Exclusions that go into excluded_paths (dev-only, not distributed to users) ===
# issue #247 (root of #246): a blanket "scripts/" used to stand here — the whole directory
# was considered dev-only, and update.sh never delivered a single one of the 92 files
# to users, contrary to docs/DATA-POLICY.md. A full analysis of the reference graph
# (peer-session 2026-07-11-11) showed this is wrong: most scripts
# are called from delivered skills/hooks (sometimes transitively — day-open-pipeline.sh
# is run via launchd, not directly from a skill, and grep does not catch it).
# Decision from the ЭМОГССБ review: default = deliver scripts/ entirely; explicit
# exclude only for scripts that have NO reference from a delivered
# artifact (verified — only .github/workflows/* or nothing). An error in this
# direction (an extra dev script delivered) is harmless; the opposite (a needed script not
# delivered) reproduces #246. EXCLUDED_SCRIPTS below is a short list
# that does not grow with every new skill (unlike the former allow-list for *delivery*).
EXCLUDED_PATTERNS=(
    "scripts/tests/"
    "docs/developer/"    # never delivered since the first manifest commit (23b0494, WP-7 MFC4) —
                          # unrelated to the WP-401 Phase 6.1 docs/ freeze below, keep excluded
    "sessions/2026-06/"    # WP-401 Phase 6.1: archived transcript, not for delivery. NOTE: sessions/00-index.md
                            # stays OUT of this exclusion on purpose — it's a protected seed-once-then-never-
                            # touch file like memory/MEMORY.md (see is_protected_user_file() in update.sh),
                            # not a deprecated artifact. A future "sessions/YYYY-MM/" transcript must get its
                            # own dated exclusion here, not a blanket "sessions/".
)

EXCLUDED_SCRIPTS=(
    "scripts/check-component-parity.sh"        # CI-only: validate-template.yml + verify-template-integrity.sh
    "scripts/check-manifest-rename-coverage.py" # CI-only: validate-template.yml
    "scripts/check-copy-pairs.sh"               # CI-only: validate-template.yml and scripts/tests/test_template_hygiene_checks.sh (WP-7, template cleanup)
    "scripts/check-shipped-config-secrets.sh"   # CI-only: validate-template.yml and scripts/tests/test_template_hygiene_checks.sh (WP-7, template cleanup)
    "scripts/check-personal-contacts.sh"        # CI-only: setup/validate-template.sh check 11 and scripts/tests/test_template_hygiene_checks.sh (WP-526)
    "scripts/verify-template-integrity.sh"      # local mirror of the CI gate for template contributors, not for users
    "scripts/translate.py"                      # CI-only: translate-sync.yml (synchronization of EN docs by the template author)
    "scripts/export-glossary-snapshot.py"       # CI-only: snapshot of graph terms for translation (WP-5 Phase 67)
    "scripts/fetch-glossary-concepts.py"        # CI-only: traversal of concept_list for the terms snapshot (WP-5 Phase 67)
    "scripts/delivery_checks.py"                # CI-only: translate-sync.yml
    "scripts/glossary_source.py"                # CI-only: translate-sync.yml (glossary loader, WP-617 Phase 3)
    "scripts/glossary_supplier.py"              # CI-only: glossary-supplier.yml (daily terms snapshot refresh, WP-617 Phase 4)
    "scripts/glossary-run-issue.sh"             # CI-only: glossary-supplier.yml (single failure issue, WP-529 Phase 291)
    "scripts/check-card-terms.py"               # author-only: English method card vs approved pack terms (WP-620 Phase 4, D2)
    "scripts/assemble_distribution.py"          # CI-only: translate-sync.yml (assembling the composition of the English version, WP-610 Phase 10)
    "scripts/release-notice-build.py"           # CI-only: notify-update.yml (release announcement, WP-529)
    "scripts/audit-ad-hoc-roles.py"             # no references from any delivered artifact
    "scripts/agent-dashboard.py"                # only scripts/tests/, no references from delivered artifacts
    "scripts/generate-helper-catalog.py"        # no references from delivered artifacts
    "scripts/iwe-trace.py"                      # no references from delivered artifacts
    "scripts/session-dispatcher-tsekh.py"       # no references from delivered artifacts
    "scripts/iwe-catalog-list.py"               # referenced only by docs/developer/maintaining-skills.md (itself dev-only)
    "scripts/copy-to-aisystant.py"              # CI-only: aisystant-sync.yml; its targets file lives in .github/ (WP-5 F81.6)
    "scripts/guide-kit-sync.sh"                 # author-only: brings the iwesys/guide-kit release into the template tree (WP-483 Phase 4)
)

EXCLUDED_EXACT=(
    # The shipped pre-commit calls this gate only for the author origin.
    # Its sender fixtures depend on scripts/tests, which forks do not receive.
    ".githooks/urgent-action-check" # WP-625: author-only sender check
    ".githooks/test-urgent-action-check.py"
    "translation-manifest.yaml"                 # CI-only: translation pipeline config; its readers (translate.py, glossary_*.py, delivery_checks.py) are not delivered (WP-5 F81.6)
    ".gitleaks.toml"                            # CI-only: gitleaks config for nightly-template-audit.yml; stays in root, gitleaks finds it there (WP-5 F81.6)
    "translation/en-doc-style.md"               # CI-only: style and naming rules for translate.py; they quote Russian words, a delivered copy would stop the English publication; delivered up to 0.44, see deprecated_files (WP-620 Phase 6)
    "translation/glossary-snapshot-allowlist.yaml"  # CI-only: terms snapshot allowlist (WP-5 Phase 67)
    "translation/glossary-snapshot.csv"         # CI-only: graph terms snapshot (WP-5 Phase 67)
    "translation/glossary-snapshot.meta.json"   # CI-only: terms snapshot passport (WP-5 Phase 67)
    "translation/glossary-local.csv"            # CI-only: terms not yet in the graph, queue for WP-617 Phase 5
    "scripts/guide-kit-sync-state.yaml"         # provenance of the vendored guide-kit/ copy — needed by the CI drift check, not by users
    "${EXCLUDED_SCRIPTS[@]}"
)

# === Excluded from files but not in excluded_paths (user space) ===
FILES_EXCLUDE_PATTERNS=(
    "seed/"
    ".claude/settings.local.json"
)

FILES_EXCLUDE_EXACT=(
    "README.md"
    "README.en.md"
    "CONTRIBUTING.md"
    "LICENSE"
    "CODE_OF_CONDUCT.md"
    "SECURITY.md"
    "PRIVACY.md"
    "CODEOWNERS"
    "CITATION.cff"
    ".gitattributes"
    "params.yaml"
    "params.yaml.example"
    "extensions/day-close.after.md"
    "extensions/mcp-user.json"
)

# issue #325: .github/ and setup/ are blanket-excluded below (CI-only / install-time),
# but cloud-scheduler is a documented, maintained feature living in both namespaces —
# its workflow and install script never reached users despite fix #188. Explicit
# per-file include, same technique as setup/validate-template.sh below.
GITHUB_EXPLICIT_INCLUDE=(
    ".github/workflows/cloud-scheduler.yml"
    ".github/workflows/notify-security.yml"
    ".github/workflows/notify-update.yml"
    ".github/workflows/post-release-audit.yml"
    # issue #1223: never shipped at all (not in files, not in excluded_paths),
    # so a fork's copy froze at whatever version it last had and stayed red
    # forever on checks that need files this manifest deliberately never
    # delivers (setup/integration-contract-validator.sh, scripts/tests/*).
    # Shipping it now delivers the issue #1223 repo-gate fix (jobs skip on
    # forks instead of failing) to existing forks, not just new ones.
    ".github/workflows/validate-template.yml"
)
GITHUB_CI_ONLY_EXCLUDE=(
    ".github/workflows/urgent-sender-action.yml" # WP-625: author-only sender check
    ".github/workflows/nightly-template-audit.yml"
    # WP-529 Ф248: author-source gate is CI of this repository only; the list of paths is
    # rewritten by the author-side template-sync.sh and means nothing in a user installation
    # (delivery route: github-ci-only-exclude).
    ".github/workflows/author-source-gate.yml"
    ".github/scripts/author-source-gate.sh"
    ".github/scripts/test-author-source-gate.sh"
    ".github/author-sourced-paths.txt"
    ".github/aisystant-sync-targets.yaml"       # CI-only: targets of aisystant-sync.yml (WP-5 F81.6, moved from the root)
    ".github/promotion-status.yaml"             # author-only: promotion log written by scripts/promote-common.sh (WP-5 F81.6, moved from the root)
    # 0.43.1: the release page text builder and its test serve .github/workflows/release.yml,
    # which installs never run (not delivered).
    ".github/scripts/release-body.sh"
    ".github/scripts/test-release-body.sh"
    # WP-529 F288: release of the English edition, run only in the template's own repository
    ".github/scripts/check-en-distribution.py"
    ".github/scripts/find-en-release-commit.sh"
    ".github/scripts/test-en-release-scripts.sh"
    ".github/scripts/test-en-upgrade.sh"
)
SETUP_EXPLICIT_INCLUDE=(
    "setup/build-runtime.sh"
    "setup/install-iwe-paths.sh"
    "setup/install-dsh-skills.sh"                # update.sh re-syncs the DSH skill links (.dsh/skills) on every upgrade — without delivery the call has no target
    "setup/install-codex-memory.sh"             # run by the person (docs/AGENT-VENDOR-SETUP.md); Codex writes into the shared memory only after it
    "setup/install-kimi-guards.py"              # run by the person (docs/KIMI-SETUP.md); the guards reach Kimi only through it
    "setup/validate-template.sh"
    "setup/lib/apply-op.sh"                     # WP-529 Phase 245: Step 5 of update.sh writes through this executor; without delivery the update will stop
    "setup/lib/codex-hooks-report.sh"           # WP-5 F81.6 D: update.sh loads it after Step 2 (downloaded copy, else installed); without either the update stops
    "setup/optional/setup-cloud-scheduler.sh"   # install-time, but requires one-time delivery — issue #325
    "setup/optional/setup-calendar.sh"
    "setup/optional/setup-calendar.py"
    "setup/optional/setup-local-gateway.sh"     # referenced by delivered docs/AGENT-VENDOR-SETUP.md (WP-499 Phase 16), same class as #325
)
# issue #502/#508.2: seed/ is user-owned by default, but these files are
# platform delivery infrastructure. Existing installations need their target
# release bytes before update.sh can migrate hooks and the derived-snapshot
# updater into the governance repo. Routed via docs/critical-files-map.yaml
# category 'platform-hooks-explicit-include' — any future addition/removal
# here needs a matching `Delivery-Route: platform-hooks-explicit-include`
# trailer (scripts/check-delivery-route-label.sh, WP-529 Phase 2).
PLATFORM_HOOKS_EXPLICIT_INCLUDE=(
    "seed/strategy/.githooks/pre-commit"
    "seed/strategy/.githooks/pre-push"
    "seed/strategy/scripts/install-hooks.sh"
    # WP-485 Phase 14: portable isolate-push for template users (а∩г)
    "seed/strategy/scripts/isolate-push.sh"
    # issue #941: strategist.sh publishes through $governance/scripts/ds-publish.sh,
    # which the template never shipped; update.sh delivers it only when absent.
    "seed/strategy/scripts/ds-publish.sh"
    # #1803/#1806 (WP-529 F289): scripts/wp-inbox.sh marks a request letter only after
    # $governance/scripts/wp-inbox-decision.py confirms it (fail closed without the helper),
    # so existing installations need the helper, not only new ones.
    "seed/strategy/scripts/wp-inbox-decision.py"
    # #1822: scripts/check-wp-card-schema.py falls back to this template copy when the
    # governance repository has no docs/INBOX-CONVENTION.md. Delivered to the template folder
    # only; the user's own docs/ copy is never written.
    "seed/strategy/docs/INBOX-CONVENTION.md"
    # #1855: strategy-session step 02 creates docs/Routing-Map.md from this sample when the
    # governance repository predates the routing map (27.11). templates/ is never delivered,
    # so the sample has to be the seed copy setup.sh uses. Template folder only; the user's
    # own docs/Routing-Map.md is never written.
    "seed/strategy/docs/Routing-Map.md"
    # #533: existing installations need the subject-scoped Day Open reader.
    "seed/strategy/scripts/day-open-llm-fill.py"
    "seed/strategy/scripts/update-derived-snapshot.py"
    "seed/strategy/scripts/generate-executor-catalog.py"
    # issue #693: full transitive call graph of day-open-pipeline.sh (the live
    # Day Open pipeline) — every entry below is `source`d or invoked by
    # day-open-pipeline.sh, day-open-scaffold.sh, or one of the two *-runner.sh
    # it calls. Missing any one of them reproduces the FATAL that
    # scripts/iwe-audit.sh §3b already warns about for lib/common.sh (a stale
    # or absent lib/ breaks the scaffold identically to an outdated one), but
    # the audit only ever checked 3 of these 22 files — this list is the
    # verified full closure, not a re-scoped subset.
    "seed/strategy/scripts/day-open-pipeline.sh"
    "seed/strategy/scripts/day-open-scaffold.sh"
    "seed/strategy/scripts/day-open-hooks-runner.sh"
    "seed/strategy/scripts/day-open-checks-runner.sh"
    "seed/strategy/scripts/day-open-bottleneck-patch.sh"
    "seed/strategy/scripts/day-open-budget-patch.py"
    "seed/strategy/scripts/day-open-close-error-patch.py"
    "seed/strategy/scripts/day-open-ledger-render-patch.py"
    "seed/strategy/scripts/day-open-multiplier-backfill-patch.py"
    "seed/strategy/scripts/day-open-priorities-patch.py"
    "seed/strategy/scripts/day-open-sync-banner-patch.py"  # stale-input banner step 4.58 (#1245)
    "seed/strategy/scripts/day-open-version-check-patch.py"
    "seed/strategy/scripts/day-open-week-sync-patch.py"  # day plan from the week plan, step 4.45 (#1641)
    "seed/strategy/scripts/ledger-append.sh"
    "seed/strategy/scripts/llm-proxy-launcher.sh"
    "seed/strategy/scripts/lib/common.sh"
    "seed/strategy/scripts/lib/day-open-hooks.sh"
    # Both installed DayPlan readers import this parser from their seed copy.
    "seed/strategy/scripts/lib/dayplan_sections.py"
    "seed/strategy/scripts/lib/claude_cli.py"  # day plan on the Claude subscription (#1478)
    "seed/strategy/scripts/lib/iwe-capabilities.sh"  # where it finds the claude program
    "seed/strategy/scripts/lib/compact_dashboard.py"
    "seed/strategy/scripts/lib/day_open_attention.py"
    "seed/strategy/scripts/lib/plan_hours.py"
    "seed/strategy/scripts/lib/plan_table.py"
    "seed/strategy/scripts/lib/week_pool.py"
    # column names week_pool.py reads the week plan by
    "seed/strategy/scripts/lib/document_formats.py"
    "seed/strategy/scripts/lib/document-formats.json"
    # #1831: week-label rule sourced by day-open-scaffold.sh and day-open-pipeline.sh.
    "seed/strategy/scripts/lib/week-label.sh"
    "seed/strategy/scripts/lib/find-python3.sh"
    "seed/strategy/scripts/lib/ledger-path.sh"
    "seed/strategy/scripts/lib/ledger-publish-kick.sh"
    "seed/strategy/scripts/lib/ledger_path.py"
    "seed/strategy/scripts/lib/network-wait.sh"
    "seed/strategy/scripts/lib/notification-render.sh"
    "seed/strategy/scripts/lib/telegram.sh"
    "seed/strategy/scripts/lib/wp_inbox.py"
    # issue #1102: extractor.sh looks for scripts/lib/publish-gate.sh since
    # WP-5 F48, but it never shipped -- every install silently fell back to
    # a raw `git push` with no retry on a stale origin/main.
    "seed/strategy/scripts/lib/publish-gate.sh"
)
# #533: unlike ordinary seed content, these are platform-owned delivery and
# upgrade infrastructure.  Keep each path explicit so the blanket seed/
# exclusion cannot silently remove the canonical privacy boundary or its four
# compatibility entrypoints from an update payload.
AGENT_FAULT_EXPLICIT_INCLUDE=(
    "scripts/agent-fault/iwe_checklist_memory.py"
    "seed/strategy/exocortex/agent-fault-profile/.gitignore"
    "seed/strategy/scripts/iwe_checklist_memory.py"
    "seed/strategy/scripts/sync_feedback_to_memory.py"
    "seed/strategy/scripts/agent_fault_remind.py"
    "seed/strategy/scripts/agent_fault_remind.sh"
)
# WP-7 Phase script-contract-gate: EXCLUDED_PATTERNS below still blanket-excludes
# scripts/tests/ (correct default — it's mostly the author's own pytest suite,
# dev-only, same reasoning as issue #246/#247 above but scoped to this one
# directory instead of removed entirely). These paths are the exception —
# the verification gate itself, meant to ship so a user's own template copy
# can run it. Found live 03.08: without this list, generate-manifest.sh
# silently dropped all 11 back into excluded_paths on every real run, even
# though they'd been hand-added to files[] in an earlier commit — the next
# real release would have shipped a template without its own test gate and
# nobody would have noticed until a user hit the bug the gate exists to catch.
SCRIPT_CONTRACT_EXPLICIT_INCLUDE=(
    # Changes to this array require a `Delivery-Route: github-explicit-include`
    # commit trailer (docs/critical-files-map.yaml) — enforced by
    # scripts/check-delivery-route-label.sh in CI.
    # 2026-08-23 (v0.38.7 matrix, finding 4): check-python-resolver-contract.sh
    # is delivered, but its mandatory baseline sat in excluded — on an install
    # strictly from the manifest the guard failed with rc=2. The ratchet snapshot is part of the delivery.
    "scripts/tests/fixtures/python-resolver-baseline.txt"
    "scripts/tests/test_issue_728_agentigore_dirslash.sh"
    "scripts/tests/test_issue_718_sync_canary.sh"
    "scripts/tests/test_issue_720_decision_log_sot.sh"
    "scripts/tests/test_create_wp_registry_coherence.sh"
    "scripts/tests/test_check_orphan_hooks.sh"
    "scripts/tests/test_capture_bus_detector_timeout.sh"
    "scripts/tests/test_critical_alert_disabled_tracker.sh"
    "scripts/tests/test_create_wp_contract.sh"
    "scripts/tests/test_capture_bus_contract.sh"
    "scripts/tests/test_critical_alert_contract.sh"
    "scripts/tests/test_create_wp_number_padding.py"
    "scripts/tests/test_create_wp_weekplan_writer.py"
    "scripts/tests/validate_manifest_coverage.sh"
    "scripts/tests/lib/capture_fixture.sh"
    "scripts/tests/lib/seed_strategy_fixture.sh"
    "scripts/tests/test_critical_alert_failure_matrix.sh"
    "scripts/tests/test_create_wp_repeat_and_cwd.sh"
    "scripts/tests/test_create_wp_hypothesis_relation.sh"
    # issue #956: run-issue-tests.sh (delivered) names both in ADDITIONAL_ISSUE_TESTS,
    # and a registered test file that is missing fails the runner on an installed copy.
    "scripts/tests/test_create_wp_verification_class.sh"
    "scripts/tests/test_create_wp_artifactor_gate.sh"
    "scripts/tests/test_day_close_lock_timezone.sh"
    "scripts/tests/test_fresh_seed_reproduction.sh"
    "scripts/tests/test_generate_manifest_registers_setup_exclusions.sh"
    "scripts/tests/test_hook_classification.sh"
    "scripts/tests/test_install_hooks.py"
    "scripts/tests/test_update_install_path_guard.sh"
    "scripts/tests/test_update_install_path_guard_provenance.sh"
    "scripts/tests/test_update_deprecated_mirror_guard.sh"
    "scripts/tests/test_update_settings_merge_drift.sh"
    "scripts/tests/test_update_delivery_ref.sh"
    "scripts/tests/test_upgrade_worktree_cleanup.sh"
    "scripts/tests/test_issues_413_418.py"
    "scripts/tests/test_hindsight_docs_contract.sh"
    "scripts/tests/test_launchd_identity_runtime.sh"
    "scripts/tests/test_session_guard_hypothesis_gate.sh"
    # WP-529 F6 (Evgenii 18.08): the whole test_issue_* family plus its runner
    # ship with the template — a user's copy must be able to run its own
    # issue-regression gate (same rationale as the 03.08 block above).
    "scripts/tests/run-issue-tests.sh"
    "scripts/tests/test_issue_1032_strategy_session_offline.sh"
    "scripts/tests/test_issue_1032_windows_fail_closed.sh"
    # The delivered #1257 test invokes this verifier regression suite.
    "scripts/tests/check-wp-registered-smoke.sh"
    "scripts/tests/test_issue_1257_wp_registration.sh"
    "scripts/tests/test_issue_434_pipeline_scaffold_only.sh"
    "scripts/tests/test_issue_453_calendar_private_visibility.sh"
    "scripts/tests/test_issue_455_scaffold_missing_lib_fatal.sh"
    "scripts/tests/test_issue_463_pyyaml_explicit_diagnostics.sh"
    "scripts/tests/test_issue_463_setup_reuses_resolved_python3.sh"
    "scripts/tests/test_issue_469_settings_merge_hook_identity.py"
    "scripts/tests/test_issue_471_drift_scan_status_boundary.py"
    "scripts/tests/test_issue_473_build_active_wp_columns.py"
    "scripts/tests/test_issue_473_wp_sync_bundle_status.sh"
    "scripts/tests/test_issue_511_day_close_commit_guard.sh"
    # #533/#536: ship the installed-delivery and crash-recovery regressions.
    "scripts/tests/test_issue_533_agent_fault_delivery.py"
    "scripts/tests/test_issue_536_day_close_backup.sh"
    "scripts/tests/test_issue_calendar_api_error_named.sh"
    "scripts/tests/test_update_build_runtime_fail_closed.sh"
    "scripts/tests/test_update_delivers_python_resolver_before_roles.sh"
    "scripts/tests/test_role_runner_update_marker_guard.sh"
    # issue #557 (30.08): zsh regression for the day-close commit guard —
    # runs in CI via run-issue-tests.sh, must ship with the template like its
    # bash sibling above.
    "scripts/tests/test_issue_557_zsh_special_vars.sh"
    # WP-7 Phase 216 (11.10): phase-1 gate of issue #1114 (cp1251) and regressions of #1147
    # are delivered, like the whole test_issue_* family; the baseline is a mandatory
    # ratchet file of the delivered check-python-encoding.py (same reason as
    # python-resolver-baseline.txt above: without it the gate fails on install).
    "scripts/tests/cp1251-smoke.sh"
    "scripts/tests/python-encoding-baseline.txt"
    "scripts/tests/test_issue_1114_encoding_gate.sh"
    "scripts/tests/test_issue_1147_memory_migrate.sh"
)

is_explicit_include() {
    local rel="$1"; shift
    local item
    for item in "$@"; do
        [ "$rel" = "$item" ] && return 0
    done
    return 1
}

# Collect the files.
FILES=()
EXCLUDED_PATHS=()
while IFS= read -r rel; do
    # Skip junk/tooling
    if is_explicit_include "$rel" \
        "${GITHUB_EXPLICIT_INCLUDE[@]}" \
        "${SCRIPT_CONTRACT_EXPLICIT_INCLUDE[@]}" \
        "${PLATFORM_HOOKS_EXPLICIT_INCLUDE[@]}" \
        "${AGENT_FAULT_EXPLICIT_INCLUDE[@]}"; then
        FILES+=("$rel")
        continue
    fi
    # .github/ is normally outside the delivery manifest.  Keep every tracked
    # workflow explicitly classified, otherwise manifest-coverage correctly
    # reports a silent delivery gap (#423).
    if is_explicit_include "$rel" "${GITHUB_CI_ONLY_EXCLUDE[@]}"; then
        EXCLUDED_PATHS+=("$rel")
        continue
    fi
    skip=false
    for pattern in "${SKIP_PATTERNS[@]}"; do
        case "$rel" in
            $pattern*) skip=true; break ;;
        esac
    done
    [[ "$(basename "$rel")" == ".gitkeep" ]] && skip=true
    $skip && continue

    # setup/ contains install-time scripts; skip all except explicit includes
    # (validate-template.sh referenced by .githooks/pre-commit and update.sh
    # after delivery; setup-cloud-scheduler.sh — see SETUP_EXPLICIT_INCLUDE above).
    # Register in EXCLUDED_PATHS same as .github/ above (#423) — Evgenii's
    # Red Team review 2026-08-19 found scripts/tests/test-delivery-route-label.sh
    # (then in setup/, like every other test before WP-5 F81.5) as a silent manifest-coverage gap:
    # this branch's bare `continue` never recorded WHY the file was skipped,
    # so check-manifest-coverage.py had no way to distinguish it from a
    # forgotten delivery.
    if [[ "$rel" == setup/* ]] && ! is_explicit_include "$rel" "${SETUP_EXPLICIT_INCLUDE[@]}"; then
        EXCLUDED_PATHS+=("$rel")
        continue
    fi

    # Check excluded_paths (dev-only)
    is_excluded=false
    for pattern in "${EXCLUDED_PATTERNS[@]}"; do
        case "$rel" in
            $pattern*) is_excluded=true; break ;;
        esac
    done
    for exact in "${EXCLUDED_EXACT[@]}"; do
        [ "$rel" = "$exact" ] && { is_excluded=true; break; }
    done

    if $is_excluded; then
        EXCLUDED_PATHS+=("$rel")
        continue
    fi

    # Check files exclusions (user space)
    is_files_exclude=false
    for pattern in "${FILES_EXCLUDE_PATTERNS[@]}"; do
        case "$rel" in
            $pattern*) is_files_exclude=true; break ;;
        esac
    done
    for exact in "${FILES_EXCLUDE_EXACT[@]}"; do
        [ "$rel" = "$exact" ] && { is_files_exclude=true; break; }
    done

    $is_files_exclude && continue
    FILES+=("$rel")
# LC_ALL=C pins byte-order collation so the manifest is reproducible across
# contributor locales (CI sorts under C.UTF-8). Without it, a UTF-8 locale
# reorders entries like README.md / sync_feedback_to_memory.py and breaks the
# manifest-completeness check (issue #207).
done < <(git -C "$SCRIPT_DIR" ls-files | LC_ALL=C sort)

# Read the existing manifest for deprecated_files (managed manually)
DEPRECATED_JSON="[]"
if [ -f "$MANIFEST" ]; then
    DEPRECATED_JSON=$(python3 -c "
import json
with open('$MANIFEST') as f:
    data = json.load(f)
print(json.dumps(data.get('deprecated_files', []), ensure_ascii=False))
")
fi

TMPDIR=$(mktemp -d)
# Via printf: line-by-line write without bash-array interpolation inside a string
printf '%s\n' "${FILES[@]}" > "$TMPDIR/files.txt"
printf '%s\n' "${EXCLUDED_PATHS[@]}" > "$TMPDIR/excluded.txt"

# Generate JSON
python3 -c "
import hashlib
import json
from pathlib import Path

files = [line.strip() for line in open('$TMPDIR/files.txt') if line.strip()]
excluded = [line.strip() for line in open('$TMPDIR/excluded.txt') if line.strip()]
root = Path('$SCRIPT_DIR')

def manifest_entry(path):
    digest = hashlib.sha256((root / path).read_bytes()).hexdigest()
    return {'path': path, 'sha256': digest}

data = {
    'schema_version': 2,
    'version': '$VERSION',
    'description': 'Манифест платформенных файлов FMT-exocortex-template. Используется update.sh для доставки обновлений.',
    'files': [manifest_entry(p) for p in files],
    'excluded_paths': excluded,
    'deprecated_files': json.loads('''$DEPRECATED_JSON'''),
}

# 2026-08-22 (external report): deprecated_files is hand-managed and carried
# over from the previous manifest — a path that came BACK into the delivered
# tree stayed listed as deprecated, and update.sh deleted 10 files HEAD still
# ships. A path cannot be delivered and deprecated at once: delivery wins,
# the stale deprecation entry is dropped with a warning.
import subprocess
import sys
delivered_now = {e['path'] for e in data['files']}
# Same class, wider net (the live 10-file incident): a path still TRACKED in
# git HEAD ships with every fresh clone — deprecating it makes update.sh
# delete what the canon still distributes, leaving clones with tracked
# deletions. Deprecated may only list paths git no longer carries.
# 2026-08-22 (Codex peer-review): git ls-files без проверки кода возврата —
# при сбое git tracked_now молча становился пустым, и фильтр «deprecated ∩
# дерево» деградировал fail-open. Сбой git = отказ генерации (fail-closed).
_ls = subprocess.run(
    ['git', 'ls-files'], capture_output=True, text=True, cwd='$SCRIPT_DIR'
)
if _ls.returncode != 0:
    sys.exit('generate-manifest: git ls-files failed: ' + _ls.stderr.strip())
tracked_now = set(_ls.stdout.splitlines())
# WP-7 Ф92: a files[] to excluded_paths[] move needs a deprecated_files entry
# too (already-installed pilots got the file while it was still delivered),
# but bare tracked_now above would auto-purge that entry right back out.
# excluded_confirmed=true on the entry itself (not a code-side list) marks
# a deliberate transition, keeping the 22.08 protection for every other
# tracked-but-unmarked path.
excluded_now = set(excluded)
kept, dropped = [], []
for entry in data['deprecated_files']:
    path = entry.get('path')
    confirmed_excluded_transition = entry.get('excluded_confirmed') and path in excluded_now
    (kept if confirmed_excluded_transition or (path not in delivered_now and path not in tracked_now)
     else dropped).append(entry)
for entry in dropped:
    print('  ⚠ deprecated_files: %s снова в поставке — запись удалена из deprecated' % entry.get('path'), file=sys.stderr)
data['deprecated_files'] = kept

# Убираем пустые массивы
if not data['excluded_paths']:
    del data['excluded_paths']
if not data['deprecated_files']:
    del data['deprecated_files']

with open('$MANIFEST', 'w', encoding='utf-8') as f:
    json.dump(data, f, indent=2, ensure_ascii=False)
    f.write('\n')
"

rm -rf "$TMPDIR"

echo "Готово: $MANIFEST"
echo "  Версия: $VERSION"
echo "  Файлов: ${#FILES[@]}"
echo "  Исключённых (excluded_paths): ${#EXCLUDED_PATHS[@]}"
echo ""
echo "Проверьте diff и закоммитьте:"
echo "  git diff update-manifest.json"
