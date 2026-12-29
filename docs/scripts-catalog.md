# IWE Script Catalog

> `scripts/generate-catalogs.py` generates this catalog · 24 December 2026 · Do NOT edit it by hand.
> Source: `scripts/*.{sh,py}`, `.claude/scripts/*.{sh,py}`. The catalog covers only scripts that ship with IWE installations. These are helpers, utilities, and servers, not skills. Run `python3 scripts/generate-catalogs.py --check` to verify that the catalog is complete.

## Releases and changelog

| Script | Path | What it does |
|--------|------|--------------|
| `attestation-build-statement.sh` | `scripts/attestation-build-statement.sh` | Builds an in-toto Statement. |
| `attestation-canonical-digest.sh` | `scripts/attestation-canonical-digest.sh` | Computes a canonical digest for red-team attestation. |
| `changelog-append.sh` | `scripts/changelog-append.sh` | Updates the [Unreleased] section in CHANGELOG.md idempotently. |
| `changelog-diff-lines.sh` | `scripts/changelog-diff-lines.sh` | Extracts lines added to CHANGELOG.md. |
| `changelog-flush.sh` | `scripts/changelog-flush.sh` | Renames the [Unreleased] section in CHANGELOG.md to a specific version. |
| `next-rc-tag.sh` | `scripts/next-rc-tag.sh` | Prints the next release candidate tag for a version. |
| `release-receipt.sh` | `scripts/release-receipt.sh` | Generates a release receipt and fails closed on error. |
| `security-notice-build.py` | `scripts/security-notice-build.py` | Builds an urgent security notice for subscribers from new act-now CHANGELOG entries. |
| `sync-version-badge.sh` | `scripts/sync-version-badge.sh` | Syncs the version badge in README.md with CHANGELOG.md. |
| `tag-release-candidate.sh` | `scripts/tag-release-candidate.sh` | Tags HEAD as the next release candidate, vX.Y.Z-rc.N. |

## Work products (WPs)

| Script | Path | What it does |
|--------|------|--------------|
| `active-wp-sweep.sh` | `scripts/active-wp-sweep.sh` | Runs a heartbeat sweep of active work products. |
| `archive-done-wp.sh` | `scripts/archive-done-wp.sh` | Archives a completed work product atomically. |
| `artifactor.py` | `scripts/artifactor.py` | Classifies tasks by keyword for the IWE Task Formulator skill. |
| `build-active-wp.py` | `scripts/build-active-wp.py` | Rebuilds current/active-wp.md from docs/WP-REGISTRY.md. |
| `check-wp-card-schema.py` | `scripts/check-wp-card-schema.py` | Checks the work product card schema. Reports problems without blocking. |
| `check-wp-format.py` | `scripts/check-wp-format.py` | Lints WP-REGISTRY.md and checks for name contamination. |
| `check-wp-registered.sh` | `scripts/check-wp-registered.sh` | Blocks the operation if the work product registration is inconsistent. |
| `check-wp-transfer-completeness.sh` | `scripts/check-wp-transfer-completeness.sh` | Checks that the transfer is complete before archiving inbox/WP-N/. |
| `close-wp.sh` | `scripts/close-wp.sh` | Closes a work product by striking through its row in REGISTRY and appending a ## Closure section to its card. |
| `create-wp.sh` | `scripts/create-wp.sh` | Creates a work product atomically across local locations: the inbox, REGISTRY, and WeekPlan. |
| `external-tracker.py` | `scripts/external-tracker.py` | Connects IWE work products to an external tracker. |
| `pending-phases-sweep.sh` | `scripts/pending-phases-sweep.sh` | Scans active WP-context files and prints pending phases. |
| `route-task.sh` | `scripts/route-task.sh` | Routes tasks in IWE (DP.ROLE.059). |
| `test-wp-inbox.sh` | `scripts/test-wp-inbox.sh` | Tests scripts/wp-inbox.sh in a temporary directory. |
| `validate-hypothesis-priority.sh` | `scripts/validate-hypothesis-priority.sh` | Checks the p= field in hypothesis log entries. |
| `wp-inbox-close-gate.sh` | `scripts/wp-inbox-close-gate.sh` | Handles the inbox close gate on behalf of a governance repository hook. |
| `wp-inbox.sh` | `scripts/wp-inbox.sh` | Provides a mailbox for incoming work product context. |
| `wp-list.py` | `scripts/wp-list.py` | Provides a single entry point for finding work product cards. |
| `wp-phase-digest.sh` | `.claude/scripts/wp-phase-digest.sh` | Computes a deterministic digest of the phase state on a work product card. |
| `wp-pool-cascade.sh` | `scripts/wp-pool-cascade.sh` | Applies a series of binary filters to the preapproved pool. |
| `wp-sync-bundle.sh` | `.claude/scripts/wp-sync-bundle.sh` | Bundles work product context deterministically for the sync phase of WP Gate. |
| `wp499-agent-coordination-test.sh` | `scripts/wp499-agent-coordination-test.sh` | Runs a reproducible coordination test for N IWE agents. |

## Work rhythm: day, week, and session

| Script | Path | What it does |
|--------|------|--------------|
| `archive-cadence-sweep.py` | `scripts/archive-cadence-sweep.py` | Looks for stale work product cards that have passed the archiving threshold. |
| `check-open-sessions.sh` | `scripts/check-open-sessions.sh` | Detects external sessions that are still open. |
| `close_verify_fallback.py` | `scripts/close_verify_fallback.py` | Uses a helper with fresh context as a fallback for checking the closing protocol. |
| `day-close-lock.sh` | `scripts/day-close-lock.sh` | Uses a Git-native lock across machines to prevent duplicate Day Close runs. |
| `day-close-prepare.sh` | `scripts/day-close-prepare.sh` | Collects the data digest for the Day Close protocol in one call. |
| `day-close.sh` | `scripts/day-close.sh` | Runs automatic Day Close steps: backup, reindexing, Linear sync, and session handling. |
| `day-open-bottleneck-patch.sh` | `scripts/day-open-bottleneck-patch.sh` | Adds the "Weekly bottleneck" entry deterministically. |
| `day-open-budget-patch.py` | `scripts/day-open-budget-patch.py` | Updates the DayPlan budget line with a deterministic total from the plan table. |
| `day-open-checks-runner.sh` | `scripts/day-open-checks-runner.sh` | Parses and runs Bash blocks from extensions/day-open.checks.md. |
| `day-open-close-error-patch.py` | `scripts/day-open-close-error-patch.py` | Adds the previous night's closing failure to the DayPlan "Needs attention" section. |
| `day-open-hooks-runner.sh` | `scripts/day-open-hooks-runner.sh` | Runs Bash blocks from extensions/day-open.<hook>*.md. |
| `day-open-ledger-render-patch.py` | `scripts/day-open-ledger-render-patch.py` | Appends the output of render-open.py. |
| `day-open-llm-fill.py` | `scripts/day-open-llm-fill.py` | Uses an LLM to fill PENDING markers in the DayPlan one section at a time. |
| `day-open-multiplier-backfill-patch.py` | `scripts/day-open-multiplier-backfill-patch.py` | Backfills the previous day's multiplier in the DayPlan and ledger using the local WakaTime CLI. |
| `day-open-pipeline.sh` | `scripts/day-open-pipeline.sh` | Orchestrates the full Day Open pipeline. |
| `day-open-preflight.sh` | `scripts/day-open-preflight.sh` | Checks system health before Day Open. |
| `day-open-priorities-patch.py` | `scripts/day-open-priorities-patch.py` | Adds discrepancies in priorities.yaml to the DayPlan "Needs attention" section. |
| `day-open-scaffold.sh` | `scripts/day-open-scaffold.sh` | Generates the DayPlan skeleton deterministically. |
| `day-open-smoke-extended.sh` | `scripts/day-open-smoke-extended.sh` | Runs extended Day Open smoke tests on an hourly cron schedule and caches the results. |
| `day-open-smoke.sh` | `scripts/day-open-smoke.sh` | Runs core Day Open smoke tests (≤10 s). |
| `day-open-sync-banner-patch.py` | `scripts/day-open-sync-banner-patch.py` | Shows "Day Open input may be stale" in the DayPlan and the digest. |
| `day-open-version-check-patch.py` | `scripts/day-open-version-check-patch.py` | Flags the host's code in the DayPlan "Needs attention" section when it falls behind upstream. |
| `day-open-week-sync-patch.py` | `scripts/day-open-week-sync-patch.py` | Rebuilds the DayPlan task table from the WeekPlan (template release 0.43). |
| `iwe-w-reflection.sh` | `scripts/iwe-w-reflection.sh` | Runs W-reflection. |
| `ledger-append.sh` | `scripts/ledger-append.sh` | ledger-append.sh <scale> <period> <kind> <json-data> [<source>] [--dedup-by-kind\|--dedup-by-kind-and-date] |
| `session-dir-reserve.sh` | `scripts/session-dir-reserve.sh` | Atomically reserves today's session number and creates the session directory. |
| `session-guard.sh` | `scripts/session-guard.sh` | Provides one gate for session opening, closing, and audits across all agents (Claude, Kimi, Hermes). |
| `session-manifest-write.sh` | `scripts/session-manifest-write.sh` | Writes the session attestation manifest. |
| `wakatime-day-total.py` | `scripts/wakatime-day-total.py` | Prints WakaTime coding time for one calendar day, in seconds. |
| `week-draft-append.sh` | `scripts/week-draft-append.sh` | Updates the current day's metrics in the weekly post draft. |
| `week-draft-init.sh` | `scripts/week-draft-init.sh` | Creates an empty weekly post draft for a new week. |
| `week-plan-revision-fields.py` | `scripts/week-plan-revision-fields.py` | Defines fields for the gateway tools mark_week_plan_revised and mark_week_main_result. |
| `week-report-ensure.sh` | `scripts/week-report-ensure.sh` | Creates the matching `WeekReport W{N} YYYY-MM-DD.md` skeleton. |

## Agents and collaborative sessions

| Script | Path | What it does |
|--------|------|--------------|
| `agent-heartbeat.sh` | `scripts/agent-heartbeat.sh` | Handles agent heartbeats. |
| `agent-status-report.sh` | `scripts/agent-status-report.sh` | Writes agent status reports with fail-safe behavior. |
| `agent_fault_remind.py` | `scripts/agent_fault_remind.py` | Delegates compatibility reminders to the canonical agent-fault CLI. |
| `agent_fault_remind.sh` | `scripts/agent_fault_remind.sh` | Passes legacy positional arguments to the Python compatibility shim. |
| `claude-peer-adapter.sh` | `scripts/claude-peer-adapter.sh` | Adapts Claude to the partner role in peer conversations. |
| `codex-peer-adapter.sh` | `scripts/codex-peer-adapter.sh` | Adapts the Codex CLI (ChatGPT) for peer-conversation.sh. |
| `gate_launch_usage.py` | `scripts/gate_launch_usage.py` | Monitors a dispatcher-owned CLI launch in memory within set limits. |
| `grok-peer-adapter.sh` | `scripts/grok-peer-adapter.sh` | Adapts the Grok CLI (xAI, "Grok Build TUI") for peer-conversation.sh. |
| `headless-runner.sh` | `scripts/headless-runner.sh` | Provides the entry point for the Headless adapter (DP.IWE.011-adapter-headless). |
| `hermes-peer-adapter.sh` | `scripts/hermes-peer-adapter.sh` | Adapts Hermes to the partner role in peer conversations. |
| `iwe-agent-dispatcher.py` | `scripts/iwe-agent-dispatcher.py` | Dispatches tasks from the IWE Agent Inbox. |
| `kimi-auto-heartbeat.sh` | `scripts/kimi-auto-heartbeat.sh` | Handles automatic Kimi heartbeats. |
| `kimi-compaction-watchdog.sh` | `scripts/kimi-compaction-watchdog.sh` | Monitors Kimi compaction. |
| `kimi-lock-prepare.sh` | `scripts/kimi-lock-prepare.sh` | Prepares the Kimi peer OAuth lock once. |
| `kimi-peer-adapter.sh` | `scripts/kimi-peer-adapter.sh` | Adapts Kimi for peer-conversation.sh and filters personally identifiable information (v4). |
| `kimi-session-watchdog.sh` | `scripts/kimi-session-watchdog.sh` | Monitors Kimi sessions. |
| `kimi-standalone-preflight.sh` | `scripts/kimi-standalone-preflight.sh` | Runs preflight checks for standalone Kimi. |
| `kimi-whisper-safe.sh` | `scripts/kimi-whisper-safe.sh` | Wraps Whisper with safeguards. |
| `llm-proxy-launcher.sh` | `scripts/llm-proxy-launcher.sh` | Launches llm-proxy.py with OpenRouter secrets. |
| `peer-adapter-filter.py` | `scripts/peer-adapter-filter.py` | Applies the .agentigore filter and checks for personally identifiable information. |
| `peer-fanout.sh` | `scripts/peer-fanout.sh` | Sends independent subtasks to several AI agents in parallel. |
| `peer-session-finalize.sh` | `scripts/peer-session-finalize.sh` | Finalizes or interrupts peer sessions (DP.SC.154). |
| `postman-address-book.py` | `scripts/postman-address-book.py` | Validates and resolves entries in the Postman address book (DP.ROLE.044, section 5). |
| `postman.py` | `scripts/postman.py` | Delivers a prepared parcel to the addressee using the Postman address book. |

## Memory and knowledge

| Script | Path | What it does |
|--------|------|--------------|
| `concept-kind.py` | `scripts/concept-kind.py` | Looks up a word's kind or checks text against the concept-kind registry. |
| `hindsight_adapter.py` | `scripts/hindsight_adapter.py` | Provides a detached Hindsight HTTP client. |
| `hindsight_trigger.py` | `scripts/hindsight_trigger.py` | Provides the entry point for Hindsight L2 memory integration. |
| `ke-classify.sh` | `scripts/ke-classify.sh` | Classifies a capture report for automatic batching. |
| `ke-queue-stats.sh` | `scripts/ke-queue-stats.sh` | Provides a read-only projection. It does not write, run Git operations, or use the network. |
| `ke-report-reconcile.sh` | `scripts/ke-report-reconcile.sh` | Writes only to the explicitly selected scope. It does not implicitly modify the whole queue. |
| `ke-report-state.py` | `scripts/ke-report-state.py` | Provides a shared read-only queue projection and supports explicit reconciliation. |
| `memory-active-wp-update.sh` | `scripts/memory-active-wp-update.sh` | Updates the "Current WPs" section in MEMORY.md. |
| `memory-bleed.sh` | `scripts/memory-bleed.sh` | Detects violations in memory/. |
| `memory-drift-scan.py` | `.claude/scripts/memory-drift-scan.py` | Detects status drift between MEMORY.md and WP-context. |
| `memory-health.sh` | `scripts/memory-health.sh` | Reports health metrics for memory/. |
| `memory-migrate.sh` | `scripts/memory-migrate.sh` | Adds missing frontmatter fields. |
| `memory-validate.sh` | `scripts/memory-validate.sh` | Validates the frontmatter of memory/*.md. |
| `pack-ci-install.sh` | `scripts/pack-ci-install.sh` | Installs the CI guard that detects ID collisions in all pack repositories in ~/IWE/. |
| `pack-duplicate-check.py` | `scripts/pack-duplicate-check.py` | Looks for possible duplicates of a knowledge candidate in the user's own pack files. |
| `sync_feedback_to_memory.py` | `scripts/sync_feedback_to_memory.py` | Provides a compatibility entry point for explicit feedback imports. |

## Skills and promotion to the template

| Script | Path | What it does |
|--------|------|--------------|
| `add-skill-markers.sh` | `scripts/add-skill-markers.sh` | Inserts an empty USER-SPACE block into L1 SKILL.md files that lack one. |
| `coverage-skills.sh` | `scripts/coverage-skills.sh` | Checks promotion coverage for B12a/B12b/B12c/B12d. |
| `create-skill.sh` | `scripts/create-skill.sh` | Creates the skeleton for a new IWE skill (SKILL.md v2). |
| `hook-promote.sh` | `scripts/hook-promote.sh` | Promotes a personal hook to the IWE platform template. |
| `migrate-skills-to-v2.sh` | `scripts/migrate-skills-to-v2.sh` | Migrates existing skills to the SKILL.md v2 standard. |
| `post-update-check-skills.sh` | `scripts/post-update-check-skills.sh` | Checks SKILL.md routing blocks after an update. |
| `promote-common.sh` | `scripts/promote-common.sh` | Provides a shared library for promotion scripts. |
| `script-promote.sh` | `scripts/script-promote.sh` | Promotes a personal script or all shared scripts to the IWE platform template. |
| `settings-promote.sh` | `scripts/settings-promote.sh` | Registers a hook in the template's .claude/settings.json. |
| `skill-promote.sh` | `scripts/skill-promote.sh` | Promotes a skill to the IWE platform template (v2.1). |
| `skill_agents.py` | `scripts/skill_agents.py` | Defines and checks the header contract for a skill's audience and selects the agents that can run it. |
| `skill_links.py` | `scripts/skill_links.py` | Provides links for individual skills so another agent can see the workspace skills. |
| `skills-pull.sh` | `scripts/skills-pull.sh` | Syncs L1 skills from FMT to the personal IWE. |
| `style-check-post-run.sh` | `scripts/style-check-post-run.sh` | Checks the style of Kimi's reply after a peer session. |
| `style-promote.sh` | `scripts/style-promote.sh` | Promotes a style snapshot file to the IWE platform template. |
| `sync-communication-style.py` | `scripts/sync-communication-style.py` | Syncs communication style layers to downstream files. |
| `validate-skill.sh` | `scripts/validate-skill.sh` | Validates SKILL.md v2 before promotion. |

## Backups and security

| Script | Path | What it does |
|--------|------|--------------|
| `add-secret.sh` | `scripts/add-secret.sh` | Provides one way to save any API key or token to ~/.secrets/. |
| `backup-icloud.sh` | `scripts/backup-icloud.sh` | Backs up IWE to an archive and excludes .git, node_modules, and .venv. |
| `content-filter-apply.py` | `scripts/content-filter-apply.py` | Applies the content filter. |
| `exocortex-publish.sh` | `scripts/exocortex-publish.sh` | Publishes the memory backup mirror at <governance>/exocortex/. |
| `fmt-critical-alert.sh` | `scripts/fmt-critical-alert.sh` | Provides a basic mechanism for detecting critical FMT issues. |
| `iwe-backup-check.sh` | `scripts/iwe-backup-check.sh` | Checks the health of the IWE backup system. |
| `iwe-backup-protect.sh` | `scripts/iwe-backup-protect.sh` | Protects source files before a destructive operation. |
| `iwe-backup-run.sh` | `scripts/iwe-backup-run.sh` | Runs scheduled encrypted backups of source files. |
| `iwe-backup.sh` | `scripts/iwe-backup.sh` | Provides one entry point for IWE backups under the installation contract. |
| `iwe-consent.sh` | `scripts/iwe-consent.sh` | Manages IWE consent. |
| `iwe-grep-secret.sh` | `scripts/iwe-grep-secret.sh` | Detects secret drift. |
| `pre-commit-secret-scan.sh` | `scripts/pre-commit-secret-scan.sh` | Blocks staged additions that match the canonical secret corpus. |
| `restore-from-exocortex.sh` | `scripts/restore-from-exocortex.sh` | Restores IWE memory from an exocortex backup. |

## Updates, installation, and sync

| Script | Path | What it does |
|--------|------|--------------|
| `canon-dirty-proposals.sh` | `scripts/canon-dirty-proposals.sh` | Builds proposals for local changes. Usage: canon-dirty-proposals.sh <repo-path> <snapshot-dir> <new-head-oid>. |
| `canon-dirty-snapshot.sh` | `scripts/canon-dirty-snapshot.sh` | Takes two snapshots of local changes. Usage: canon-dirty-snapshot.sh <repo-path> <snapshot-dir>. |
| `canon-reconcile-published.sh` | `scripts/canon-reconcile-published.sh` | Reconciles the published branch. Usage: canon-reconcile-published.sh <repo-path> <branch> [<pinned-oid>]. |
| `classify-workspace-copy.sh` | `.claude/scripts/classify-workspace-copy.sh` | Classifies a workspace copy that author_mode skips. |
| `codex-hooks-merge.py` | `.claude/scripts/codex-hooks-merge.py` | Merges the template's .codex/hooks.json into the workspace copy. |
| `git-dirty-guard.sh` | `scripts/git-dirty-guard.sh` | Protects a repository's periodic pull from an unclean working tree. |
| `install-hooks.sh` | `scripts/install-hooks.sh` | Sets .githooks/ as core.hooksPath for the governance repository. |
| `isolate-push.sh` | `scripts/isolate-push.sh` | Supports conflict cleanup and retry: -cleanup-retry-conflict <conflict-worktree-path> <control-worktree> <expected-commits-csv> <target-branch>. |
| `iwe-drift.sh` | `scripts/iwe-drift.sh` | Produces a basic drift report based on .claude/sync-manifest.yaml. |
| `iwe-multipath.py` | `scripts/iwe-multipath.py` | Provides the iwe-multipath CLI, which runs N agent paths in parallel and picks the best result. |
| `iwe-safe-pull.sh` | `scripts/iwe-safe-pull.sh` | Checks freshness for Pull-on-Touch without changing state (AR.006). |
| `light-onboarding-state.sh` | `.claude/scripts/light-onboarding-state.sh` | Provides a single check for whether a person is new. |
| `load-extensions.sh` | `.claude/scripts/load-extensions.sh` | Provides a shared loader for suffix extensions. |
| `migrate-initial-marker.sh` | `scripts/migrate-initial-marker.sh` | Adds the IWE-INITIAL-NEEDED skeleton marker to Strategy.md. |
| `migrate-to-runtime-target.sh` | `scripts/migrate-to-runtime-target.sh` | Migrates from dirty FMT (<=0.28.x) to Generated runtime (>=0.29.0). |
| `normalize_en_phase_labels.py` | `scripts/normalize_en_phase_labels.py` | Normalizes Russian phase labels in the English draft tree to the F21 format. |
| `settings-merge-apply.sh` | `.claude/scripts/settings-merge-apply.sh` | Applies stage B of the settings.json merge. |
| `settings-merge-preview.py` | `.claude/scripts/settings-merge-preview.py` | Previews a three-way-style settings.json merge at the key level. |
| `setup-extractor-feeders.sh` | `scripts/setup-extractor-feeders.sh` | Activates the feeder system during onboarding. |
| `setup-vscode-auto-mode.sh` | `scripts/setup-vscode-auto-mode.sh` | Sets auto mode as the default for the Claude Code extension in VS Code. |
| `sync-agent-instructions.sh` | `scripts/sync-agent-instructions.sh` | Generates AGENTS.md from the shared core in CLAUDE.md and the agent blocks. |
| `update-derived-snapshot.py` | `scripts/update-derived-snapshot.py` | Periodically updates the local derived_snapshot.json. |

## Checks and diagnostics

| Script | Path | What it does |
|--------|------|--------------|
| `check-changelog-entry.sh` | `scripts/check-changelog-entry.sh` | Checks release notes as a gate. |
| `check-changelog-fields.py` | `scripts/check-changelog-fields.py` | Checks the four handoff fields in CHANGELOG entries. |
| `check-claude-md-links.py` | `scripts/check-claude-md-links.py` | Checks path references in the shipped CLAUDE.md. |
| `check-critical-files-map.sh` | `scripts/check-critical-files-map.sh` | Runs the acceptance check for the critical files map. |
| `check-delivery-route-label.sh` | `scripts/check-delivery-route-label.sh` | Checks the delivery route label for a range of commits. |
| `check-dirty-repos.sh` | `scripts/check-dirty-repos.sh` | Scans all IWE repositories for uncommitted changes. |
| `check-hardcoded-workspace-md.py` | `scripts/check-hardcoded-workspace-md.py` | Fails if agent instruction Markdown hardcodes the workspace path. |
| `check-index-health.py` | `.claude/scripts/check-index-health.py` | Detects bloated index files. |
| `check-locale-catalogs.py` | `scripts/check-locale-catalogs.py` | Checks the language catalogs in .claude/lib/locale/. |
| `check-manifest-coverage.py` | `scripts/check-manifest-coverage.py` | Checks that update-manifest.json covers every repository file. |
| `check-orphan-hooks.sh` | `scripts/check-orphan-hooks.sh` | Checks that the system invokes every hook in .claude/hooks/. |
| `check-platform-compat.sh` | `scripts/check-platform-compat.sh` | Enforces docs/PLATFORM-COMPAT.md as a CI gate. |
| `check-platform-systems-map.sh` | `scripts/check-platform-systems-map.sh` | Finds the user-owned input that /platform-bottleneck requires. It does not create the input. |
| `check-python-encoding.py` | `scripts/check-python-encoding.py` | Uses the AST to flag open()/Path.open() calls that omit an encoding. |
| `check-python-resolver-contract.sh` | `scripts/check-python-resolver-contract.sh` | Checks the Python resolver contract. |
| `check-release-branch-base.sh` | `scripts/check-release-branch-base.sh` | Checks the base of a release branch before tagging a release candidate. |
| `check-release-merge-back.py` | `scripts/check-release-merge-back.py` | Checks the CHANGELOG in a release merge-back pull request. |
| `check-repo-residue.sh` | `scripts/check-repo-residue.sh` | Finds forgotten work in local working copies that other checks miss. |
| `check-script-collisions.sh` | `scripts/check-script-collisions.sh` | Checks for script collisions between the author zone and the FMT template. |
| `check-seed-drift.sh` | `scripts/check-seed-drift.sh` | Checks that snapshots in seed/strategy/scripts/ still match scripts/. |
| `check-setup-update-parity.sh` | `scripts/check-setup-update-parity.sh` | Runs static analysis on paired scripts. |
| `check-skill-method-duplicates.py` | `scripts/check-skill-method-duplicates.py` | Checks that each method has only one entry point. |
| `dry-run-begin.sh` | `scripts/dry-run-begin.sh` | Starts a dry run and prevents multiple runs from starting at once. |
| `dry-run-complete.sh` | `scripts/dry-run-complete.sh` | dry-run-complete.sh <gate_id> <reason> [owner_session_id] <token> |
| `gate-metrics.sh` | `scripts/gate-metrics.sh` | Measures reflex, passthrough, and LLM routing from gate-decisions.jsonl. |
| `guard-readiness.sh` | `.claude/scripts/guard-readiness.sh` | Checks live readiness of the destructive-command guard for any agent. |
| `iwe-audit.sh` | `scripts/iwe-audit.sh` | Orchestrates the IWE installation audit. |
| `iwe-bug-report.sh` | `scripts/iwe-bug-report.sh` | Wraps the /iwe-bug-report skill. |
| `iwe-capabilities.sh` | `scripts/iwe-capabilities.sh` | Detects and records the capabilities of the current installation. |
| `run-regression-tests.sh` | `scripts/run-regression-tests.sh` | Runs regression tests for bug fixes (#338, #339, #340). |
| `smoke-clean-env.sh` | `scripts/smoke-clean-env.sh` | Smoke-tests new scripts/*.sh in FMT in a clean environment. |
| `staging-audit.sh` | `scripts/staging-audit.sh` | Detects B12e Decay drift in STAGING.md. |
| `validate-fmt-scripts.sh` | `scripts/validate-fmt-scripts.sh` | Checks FMT for hardcoded personal values and convention violations. |
| `validate-staged-artifacts.sh` | `scripts/validate-staged-artifacts.sh` | Validates staged artifacts before commit. |
| `verify-context-budget.sh` | `scripts/verify-context-budget.sh` | Checks the M1 contract: the hot-framework budget is ≤55K tokens per session. |
| `verify-manifest.sh` | `scripts/verify-manifest.sh` | Checks that update-manifest.json matches the Git tree. |

## Catalogs and generators

| Script | Path | What it does |
|--------|------|--------------|
| `generate-catalogs.py` | `scripts/generate-catalogs.py` | Generates all public IWE catalogs. |
| `generate-executor-catalog.py` | `scripts/generate-executor-catalog.py` | Generates executor-catalog.yaml for the Task Router (DP.ROLE.059). |
| `generate-hot-files-list.sh` | `scripts/generate-hot-files-list.sh` | Regenerates hot-files.list from the installation configuration. |
| `generate-rules-registry.py` | `.claude/scripts/generate-rules-registry.py` | Builds rules-registry.yaml from PACK-agent-rules/rules/AR.NNN.md. |
| `generate-skills-catalog.sh` | `scripts/generate-skills-catalog.sh` | Generates skills-catalog.yaml. |

## Servers and integrations

| Script | Path | What it does |
|--------|------|--------------|
| `iwe-transcribe.sh` | `scripts/iwe-transcribe.sh` | Transcribes audio and video with MLX Whisper on Apple Silicon. |
| `server-calendar.sh` | `scripts/server-calendar.sh` | Provides a cross-platform replacement for mcp__ext-google-calendar in server mode. |
| `server-news.sh` | `scripts/server-news.sh` | Provides a cross-platform replacement for WebSearch in server mode. |

## Other scripts

| Script | Path | What it does |
|--------|------|--------------|
| `concept_dictionaries.py` | `scripts/concept_dictionaries.py` | Finds dictionaries stored alongside the concept graph (AR.352 in PACK-agent-rules). |
| `iwe-secret-report.sh` | `scripts/iwe-secret-report.sh` | Produces a read-only report on secrets in unprotected files (stage 1 of agent access to secrets). |
| `iwe-secret.sh` | `scripts/iwe-secret.sh` | Stores secrets in encrypted form and issues them according to the inventory. |
| `method-library-connection.py` | `scripts/method-library-connection.py` | Manages the Method Library connection in the workspace .mcp.json and records the person's decision about it. |
| `refresh-method-library-snapshot.py` | `scripts/refresh-method-library-snapshot.py` | Refreshes or checks the pinned snapshot of public Method Library card IDs. |
| `windows-role-schedule.sh` | `scripts/windows-role-schedule.sh` | Tells Windows users running Git Bash that IWE roles are not scheduled. |

_Total scripts: 208_


