# IWE Script Catalog

> `scripts/generate-catalogs.py` generates this catalog automatically · 2026-12-08 · Do NOT edit manually.
> Source: `scripts/*.{sh,py}` and `.claude/scripts/*.{sh,py}` that ship with IWE installations. These are supporting scripts (helpers, utilities, and servers), not Skills. `python3 scripts/generate-catalogs.py --check` checks catalog completeness.

## Releases and Changelog

| Script | Path | What it does |
|--------|------|--------------|
| `attestation-build-statement.sh` | `scripts/attestation-build-statement.sh` | Builds an in-toto Statement (WP-529 Phase 21). |
| `attestation-canonical-digest.sh` | `scripts/attestation-canonical-digest.sh` | Generates the canonical digest for red-team attestation (WP-529 Phase 21). |
| `changelog-append.sh` | `scripts/changelog-append.sh` | Updates the [Unreleased] section in CHANGELOG.md idempotently. |
| `changelog-diff-lines.sh` | `scripts/changelog-diff-lines.sh` | Extracts added lines from CHANGELOG.md. |
| `changelog-flush.sh` | `scripts/changelog-flush.sh` | Replaces [Unreleased] with a specific version in CHANGELOG.md. |
| `next-rc-tag.sh` | `scripts/next-rc-tag.sh` | Prints the next release candidate tag name for a version (WP-529 Phase 239). |
| `release-receipt.sh` | `scripts/release-receipt.sh` | Produces a fail-closed release receipt (WP-529 Phase 3). |
| `security-notice-build.py` | `scripts/security-notice-build.py` | Builds an urgent security notice for subscribers from new act-now CHANGELOG entries (WP-529 F275). |
| `sync-version-badge.sh` | `scripts/sync-version-badge.sh` | Syncs the version badge in README.md with CHANGELOG.md. |
| `tag-release-candidate.sh` | `scripts/tag-release-candidate.sh` | Tags HEAD as the next release candidate, vX.Y.Z-rc.N (WP-529 Phase 251). |

## Work Products (WPs)

| Script | Path | What it does |
|--------|------|--------------|
| `active-wp-sweep.sh` | `scripts/active-wp-sweep.sh` | Runs a heartbeat sweep of active WPs. |
| `archive-done-wp.sh` | `scripts/archive-done-wp.sh` | Atomically archives a completed WP. |
| `artifactor.py` | `scripts/artifactor.py` | Classifies tasks by keyword for the IWE Task Formulator Skill. |
| `build-active-wp.py` | `scripts/build-active-wp.py` | Rebuilds current/active-wp.md from docs/WP-REGISTRY.md. |
| `check-wp-card-schema.py` | `scripts/check-wp-card-schema.py` | Checks the WP card schema and reports issues without blocking. |
| `check-wp-format.py` | `scripts/check-wp-format.py` | Lints WP-REGISTRY.md (WP-7 T2 and the name contamination guard). |
| `check-wp-registered.sh` | `scripts/check-wp-registered.sh` | Blocks if WP registration is inconsistent (issue #1257). |
| `check-wp-transfer-completeness.sh` | `scripts/check-wp-transfer-completeness.sh` | Checks transfer completeness before archiving inbox/WP-N/. |
| `close-wp.sh` | `scripts/close-wp.sh` | Closes a WP: strikes through its row in REGISTRY and appends ## Closure to archive/wp-contexts/. |
| `create-wp.sh` | `scripts/create-wp.sh` | Creates a WP atomically in local locations (inbox, REGISTRY, and WeekPlan). |
| `external-tracker.py` | `scripts/external-tracker.py` | Adapts an external tracker for IWE Work Products. |
| `pending-phases-sweep.sh` | `scripts/pending-phases-sweep.sh` | Scans active WP-context files and prints pending Phases. |
| `route-task.sh` | `scripts/route-task.sh` | Runs the IWE Task Router (DP.ROLE.059). |
| `test-wp-inbox.sh` | `scripts/test-wp-inbox.sh` | Tests scripts/wp-inbox.sh in a temporary directory (WP-5 Phase 69). |
| `validate-hypothesis-priority.sh` | `scripts/validate-hypothesis-priority.sh` | Checks the p= field in hypothesis log entries. |
| `wp-inbox-close-gate.sh` | `scripts/wp-inbox-close-gate.sh` | Acts as the Hook delegate for the governance Repository (WP-503 Phase 110). |
| `wp-inbox.sh` | `scripts/wp-inbox.sh` | Provides a mailbox for incoming WP context (WP-5 Phase 69, DRR-f69-wp-inbound-mailbox). |
| `wp-list.py` | `scripts/wp-list.py` | Provides a single entry point for finding Work Product (WP) cards. |
| `wp-phase-digest.sh` | `.claude/scripts/wp-phase-digest.sh` | Generates a deterministic digest of the Phase state of a WP card. |
| `wp-pool-cascade.sh` | `scripts/wp-pool-cascade.sh` | Applies a cascade of binary filters to the pre-approved pool (WP-503 Phase 8). |
| `wp-sync-bundle.sh` | `.claude/scripts/wp-sync-bundle.sh` | Bundles WP context deterministically for the WP Gate sync Phase. |
| `wp499-agent-coordination-test.sh` | `scripts/wp499-agent-coordination-test.sh` | Runs a reproducible coordination test for N IWE agents (WP-499 Phase 7/11, with extensions in Phase 17, items 3–4). |

## Work Rhythm: Day, Week, Session

| Script | Path | What it does |
|--------|------|--------------|
| `archive-cadence-sweep.py` | `scripts/archive-cadence-sweep.py` | Proactively finds stale WP cards past the archive trigger (WP-545 F3). |
| `check-open-sessions.sh` | `scripts/check-open-sessions.sh` | Detects external Sessions that remain open (WP-358 Phase 10). |
| `close_verify_fallback.py` | `scripts/close_verify_fallback.py` | Provides a fallback for a helper with a clean context to check the close Protocol (WP-592 F7). |
| `day-close-lock.sh` | `scripts/day-close-lock.sh` | Uses a Git-native lock across machines to prevent duplicate Day Close runs (WP-484 Phase 2). |
| `day-close-prepare.sh` | `scripts/day-close-prepare.sh` | Generates a data digest for the Day Close Protocol in one call (issue #234). |
| `day-close.sh` | `scripts/day-close.sh` | Runs automatic Day Close Steps (Backup, reindexing, Linear sync, and Sessions). |
| `day-open-bottleneck-patch.sh` | `scripts/day-open-bottleneck-patch.sh` | Inserts the "Weekly bottleneck" deterministically (WP-484 Phase 2). |
| `day-open-budget-patch.py` | `scripts/day-open-budget-patch.py` | Updates the DayPlan budget line with a deterministic sum from the plan table. |
| `day-open-checks-runner.sh` | `scripts/day-open-checks-runner.sh` | Parses and runs Bash blocks from extensions/day-open.checks.md. |
| `day-open-close-error-patch.py` | `scripts/day-open-close-error-patch.py` | Adds last night's Close-cycle failure to "Needs attention" in DayPlan. |
| `day-open-hooks-runner.sh` | `scripts/day-open-hooks-runner.sh` | Runs the Bash block in extensions/day-open.<hook>*.md. |
| `day-open-ledger-render-patch.py` | `scripts/day-open-ledger-render-patch.py` | Appends output from render-open.py (WP-484 F16.2 2b). |
| `day-open-llm-fill.py` | `scripts/day-open-llm-fill.py` | Uses an LLM to fill PENDING markers in DayPlan section by section (WP-356). |
| `day-open-multiplier-backfill-patch.py` | `scripts/day-open-multiplier-backfill-patch.py` | Backfills yesterday's multiplier in DayPlan and the ledger. |
| `day-open-pipeline.sh` | `scripts/day-open-pipeline.sh` | Orchestrates the full Day Open pipeline (WP-356 DOE3). |
| `day-open-preflight.sh` | `scripts/day-open-preflight.sh` | Checks system health before Day Open. |
| `day-open-priorities-patch.py` | `scripts/day-open-priorities-patch.py` | Adds discrepancies in priorities.yaml to "Needs attention" in DayPlan. |
| `day-open-scaffold.sh` | `scripts/day-open-scaffold.sh` | Generates the DayPlan skeleton deterministically. |
| `day-open-smoke-extended.sh` | `scripts/day-open-smoke-extended.sh` | Runs the extended Day Open smoke test on an hourly cron schedule and caches the result. |
| `day-open-smoke.sh` | `scripts/day-open-smoke.sh` | Runs the core Day Open smoke test (≤10s). |
| `day-open-sync-banner-patch.py` | `scripts/day-open-sync-banner-patch.py` | Shows "Day Open input may be stale" in DayPlan and the digest (refs #1245). |
| `day-open-version-check-patch.py` | `scripts/day-open-version-check-patch.py` | Updates "Needs attention" in DayPlan when the host's code is stale compared with origin/main. |
| `day-open-week-sync-patch.py` | `scripts/day-open-week-sync-patch.py` | Rebuilds the DayPlan task table from the week plan (Template Release 0.43). |
| `iwe-w-reflection.sh` | `scripts/iwe-w-reflection.sh` | iwe-w-reflection.sh |
| `ledger-append.sh` | `scripts/ledger-append.sh` | ledger-append.sh <scale> <period> <kind> <json-data> [<source>] [--dedup-by-kind\|--dedup-by-kind-and-date] |
| `session-dir-reserve.sh` | `scripts/session-dir-reserve.sh` | Atomically reserves today's Session number and creates the Session directory. |
| `session-guard.sh` | `scripts/session-guard.sh` | Provides a single gate for opening, closing, and auditing Sessions for all agents (Claude, Kimi, and Hermes). |
| `session-manifest-write.sh` | `scripts/session-manifest-write.sh` | Writes the Session attestation Manifest (F1). |
| `wakatime-day-total.py` | `scripts/wakatime-day-total.py` | Prints WakaTime coding time for one calendar day in seconds. |
| `week-draft-append.sh` | `scripts/week-draft-append.sh` | Updates the current day's metrics in the weekly post draft. |
| `week-draft-init.sh` | `scripts/week-draft-init.sh` | Creates an empty weekly post draft for a new week. |
| `week-report-ensure.sh` | `scripts/week-report-ensure.sh` | Creates the matching skeleton for `WeekReport W{N} YYYY-MM-DD.md`. |

## Agents and Shared Sessions

| Script | Path | What it does |
|--------|------|--------------|
| `agent-heartbeat.sh` | `scripts/agent-heartbeat.sh` | agent-heartbeat.sh |
| `agent-status-report.sh` | `scripts/agent-status-report.sh` | Writes agent status reports in a fail-safe manner (WP-395 Phase 3). |
| `agent_fault_remind.py` | `scripts/agent_fault_remind.py` | Delegates compatibility reminders to the canonical agent-fault CLI. |
| `agent_fault_remind.sh` | `scripts/agent_fault_remind.sh` | Delegates the legacy positional Protocol to the Python compatibility shim. |
| `claude-peer-adapter.sh` | `scripts/claude-peer-adapter.sh` | Adapts Claude for the partner Role in peer-conversation. |
| `codex-peer-adapter.sh` | `scripts/codex-peer-adapter.sh` | Adapts Codex CLI (ChatGPT) for peer-conversation.sh. |
| `gate_launch_usage.py` | `scripts/gate_launch_usage.py` | Observes a CLI launch that the dispatcher owns, within fixed bounds and in memory. |
| `grok-peer-adapter.sh` | `scripts/grok-peer-adapter.sh` | Adapts Grok CLI (xAI, "Grok Build TUI") for peer-conversation.sh. |
| `headless-runner.sh` | `scripts/headless-runner.sh` | Provides the entry point for the Headless adapter (DP.IWE.011-adapter-headless). |
| `hermes-peer-adapter.sh` | `scripts/hermes-peer-adapter.sh` | Adapts Hermes for the partner Role in peer-conversation. |
| `iwe-agent-dispatcher.py` | `scripts/iwe-agent-dispatcher.py` | Dispatches tasks from the IWE Agent Inbox (WP-324 F8). |
| `kimi-auto-heartbeat.sh` | `scripts/kimi-auto-heartbeat.sh` | kimi-auto-heartbeat.sh |
| `kimi-compaction-watchdog.sh` | `scripts/kimi-compaction-watchdog.sh` | Runs the Kimi Compaction Watchdog. |
| `kimi-peer-adapter.sh` | `scripts/kimi-peer-adapter.sh` | Adapts Kimi for peer-conversation.sh and filters PII (v4). |
| `kimi-session-watchdog.sh` | `scripts/kimi-session-watchdog.sh` | kimi-session-watchdog.sh |
| `kimi-standalone-preflight.sh` | `scripts/kimi-standalone-preflight.sh` | kimi-standalone-preflight.sh |
| `kimi-whisper-safe.sh` | `scripts/kimi-whisper-safe.sh` | Wraps Whisper with safeguards. |
| `llm-proxy-launcher.sh` | `scripts/llm-proxy-launcher.sh` | Launches llm-proxy.py with OpenRouter secrets (WP-366 Phase 4.A). |
| `peer-adapter-filter.py` | `scripts/peer-adapter-filter.py` | Applies the .agentigore filter and checks for PII. |
| `peer-fanout.sh` | `scripts/peer-fanout.sh` | Distributes independent subtasks to several AI agents at once. |
| `peer-session-finalize.sh` | `scripts/peer-session-finalize.sh` | Finalizes or interrupts peer Sessions (DP.SC.154). |
| `postman-address-book.py` | `scripts/postman-address-book.py` | Validates and resolves Postman address book entries (WP-418 F9, DP.ROLE.044 section 5). |
| `postman.py` | `scripts/postman.py` | Delivers a ready parcel to its addressee using the Postman address book (WP-418 F10). |

## Memory and Knowledge

| Script | Path | What it does |
|--------|------|--------------|
| `concept-kind.py` | `scripts/concept-kind.py` | Looks up the kind of a word or checks a text against the concept-kind Registry (WP-388 F27). |
| `hindsight_adapter.py` | `scripts/hindsight_adapter.py` | Provides a detached Hindsight HTTP client. |
| `hindsight_trigger.py` | `scripts/hindsight_trigger.py` | Provides the entry point for Hindsight L2 Memory Integration. |
| `ke-classify.sh` | `scripts/ke-classify.sh` | Classifies a captures report for automatic batching. |
| `ke-queue-stats.sh` | `scripts/ke-queue-stats.sh` | Provides a read-only Projection without writes, Git Operations, or network access (WP-170/WP-569). |
| `ke-report-reconcile.sh` | `scripts/ke-report-reconcile.sh` | Writes only within an explicit scope. It does not implicitly modify the whole queue (WP-170/WP-569). |
| `ke-report-state.py` | `scripts/ke-report-state.py` | Provides a shared read-only queue Projection and explicit reconciliation (WP-170/569). |
| `memory-active-wp-update.sh` | `scripts/memory-active-wp-update.sh` | Updates the "Current WPs" section in MEMORY.md. |
| `memory-bleed.sh` | `scripts/memory-bleed.sh` | Detects violations in memory/ (WP-217 Phase 10.2). |
| `memory-drift-scan.py` | `.claude/scripts/memory-drift-scan.py` | Detects status drift between MEMORY.md and WP-context. |
| `memory-health.sh` | `scripts/memory-health.sh` | Reports health metrics for memory/ (WP-217 Phase 10.2). |
| `memory-migrate.sh` | `scripts/memory-migrate.sh` | Adds missing frontmatter fields (WP-217 Phase 10.2/10.4). |
| `memory-validate.sh` | `scripts/memory-validate.sh` | Validates frontmatter in memory/*.md (WP-217 Phase 10.2). |
| `pack-ci-install.sh` | `scripts/pack-ci-install.sh` | Installs the CI guard that detects ID collisions in all Pack Repositories in ~/IWE/. |
| `pack-duplicate-check.py` | `scripts/pack-duplicate-check.py` | Finds possible duplicates of a Knowledge candidate in the user's own Pack files. |
| `sync_feedback_to_memory.py` | `scripts/sync_feedback_to_memory.py` | Provides a compatibility entry point for explicit feedback import. |

## Skills and Promotion to the Template

| Script | Path | What it does |
|--------|------|--------------|
| `add-skill-markers.sh` | `scripts/add-skill-markers.sh` | Inserts an empty USER-SPACE block into L1 SKILL.md files that lack one. |
| `coverage-skills.sh` | `scripts/coverage-skills.sh` | Checks promotion coverage (B12a/B12b/B12c/B12d). |
| `create-skill.sh` | `scripts/create-skill.sh` | Scaffolds a new IWE Skill (SKILL.md v2). |
| `hook-promote.sh` | `scripts/hook-promote.sh` | Promotes a personal Hook to the IWE Platform Template. |
| `migrate-skills-to-v2.sh` | `scripts/migrate-skills-to-v2.sh` | Migrates existing Skills to the SKILL.md v2 standard. |
| `post-update-check-skills.sh` | `scripts/post-update-check-skills.sh` | Checks SKILL.md routing blocks after an update (WP-350 Phase 18). |
| `promote-common.sh` | `scripts/promote-common.sh` | Provides a shared library for promotion scripts. |
| `script-promote.sh` | `scripts/script-promote.sh` | Promotes a personal Script or all shared scripts to the IWE Platform Template. |
| `settings-promote.sh` | `scripts/settings-promote.sh` | Registers a Hook in the Template's .claude/settings.json. |
| `skill-promote.sh` | `scripts/skill-promote.sh` | Promotes a Skill to the IWE Platform Template (v2.1). |
| `skill_agents.py` | `scripts/skill_agents.py` | Defines and checks the header contract for Skill audiences and selects the agents that run the Skills. |
| `skill_links.py` | `scripts/skill_links.py` | Creates per-Skill links so another agent can find the workspace Skills (WP-592 F7). |
| `skills-pull.sh` | `scripts/skills-pull.sh` | Syncs L1 Skills from FMT to the personal IWE. |
| `style-check-post-run.sh` | `scripts/style-check-post-run.sh` | Checks the style of Kimi's reply after a peer Session (WP-388 Phase 9). |
| `style-promote.sh` | `scripts/style-promote.sh` | Promotes a style snapshot file to the IWE Platform Template. |
| `sync-communication-style.py` | `scripts/sync-communication-style.py` | Syncs communication-style layers to downstream files. |
| `validate-skill.sh` | `scripts/validate-skill.sh` | Validates SKILL.md v2 against the pre-promotion checklist. |

## Backups and Security

| Script | Path | What it does |
|--------|------|--------------|
| `add-secret.sh` | `scripts/add-secret.sh` | Provides a single way to save any API key or token to ~/.secrets/. |
| `backup-icloud.sh` | `scripts/backup-icloud.sh` | Backs up IWE to an archive that excludes .git, node_modules, and .venv. |
| `content-filter-apply.py` | `scripts/content-filter-apply.py` | Applies the content filter (WP-394 Phase 3.2; design: Kimi; implementation and edits: Claude). |
| `exocortex-publish.sh` | `scripts/exocortex-publish.sh` | Publishes the Memory Backup mirror <governance>/exocortex/. |
| `fmt-critical-alert.sh` | `scripts/fmt-critical-alert.sh` | Detects critical FMT issues (MVP). |
| `iwe-backup-check.sh` | `scripts/iwe-backup-check.sh` | Checks the health of the IWE Backup System. |
| `iwe-backup-protect.sh` | `scripts/iwe-backup-protect.sh` | Protects sources before a destructive Operation. |
| `iwe-backup-run.sh` | `scripts/iwe-backup-run.sh` | Runs regular encrypted Backups of the sources on a schedule. |
| `iwe-backup.sh` | `scripts/iwe-backup.sh` | Provides a single entry point for running an IWE Backup under the installation contract. |
| `iwe-consent.sh` | `scripts/iwe-consent.sh` | iwe-consent.sh |
| `iwe-grep-secret.sh` | `scripts/iwe-grep-secret.sh` | Runs the Secret Drift Detector (WP-315). |
| `pre-commit-secret-scan.sh` | `scripts/pre-commit-secret-scan.sh` | Blocks staged additions that match the canonical secret corpus. |
| `restore-from-exocortex.sh` | `scripts/restore-from-exocortex.sh` | Restores IWE Memory from an exocortex Backup (closes #125). |

## Updates, Installation, and Synchronization

| Script | Path | What it does |
|--------|------|--------------|
| `canon-dirty-proposals.sh` | `scripts/canon-dirty-proposals.sh` | canon-dirty-proposals.sh <repo-path> <snapshot-dir> <new-head-oid> |
| `canon-dirty-snapshot.sh` | `scripts/canon-dirty-snapshot.sh` | canon-dirty-snapshot.sh <repo-path> <snapshot-dir> — takes a double snapshot. |
| `canon-reconcile-published.sh` | `scripts/canon-reconcile-published.sh` | canon-reconcile-published.sh <repo-path> <branch> [<pinned-oid>] |
| `classify-workspace-copy.sh` | `.claude/scripts/classify-workspace-copy.sh` | Classifies a workspace copy that author_mode skips. |
| `codex-hooks-merge.py` | `.claude/scripts/codex-hooks-merge.py` | Merges the Template's .codex/hooks.json into the workspace copy. |
| `git-dirty-guard.sh` | `scripts/git-dirty-guard.sh` | Protects a Repository's periodic pull from a dirty working tree. |
| `install-hooks.sh` | `scripts/install-hooks.sh` | Sets core.hooksPath to .githooks/ for the governance Repository. |
| `isolate-push.sh` | `scripts/isolate-push.sh` | -cleanup-retry-conflict <conflict-worktree-path> <control-worktree> <expected-commits-csv> <target-branch> |
| `iwe-drift.sh` | `scripts/iwe-drift.sh` | Reports drift in .claude/sync-manifest.yaml (MVP). |
| `iwe-multipath.py` | `scripts/iwe-multipath.py` | Provides the iwe-multipath CLI, which runs N parallel agent paths and picks the best (WP-295 F3). |
| `iwe-safe-pull.sh` | `scripts/iwe-safe-pull.sh` | Checks freshness for Pull-on-Touch without changing state (AR.006). |
| `light-onboarding-state.sh` | `.claude/scripts/light-onboarding-state.sh` | Provides a single source for the "new person" predicate. |
| `load-extensions.sh` | `.claude/scripts/load-extensions.sh` | Loads suffix extensions through a single entry point (R4.4 Fix, WP-273 Stage 2). |
| `migrate-initial-marker.sh` | `scripts/migrate-initial-marker.sh` | Adds the IWE-INITIAL-NEEDED skeleton marker to Strategy.md. |
| `migrate-to-runtime-target.sh` | `scripts/migrate-to-runtime-target.sh` | Migrates from dirty FMT (<=0.28.x) to Generated runtime (>=0.29.0). |
| `normalize_en_phase_labels.py` | `scripts/normalize_en_phase_labels.py` | Converts Russian Phase labels to English forms such as F21 in the English draft tree. |
| `settings-merge-apply.sh` | `.claude/scripts/settings-merge-apply.sh` | Applies stage B of the settings.json merge (WP-7 F71). |
| `settings-merge-preview.py` | `.claude/scripts/settings-merge-preview.py` | Previews a key-level, three-way-style merge for settings.json. |
| `setup-extractor-feeders.sh` | `scripts/setup-extractor-feeders.sh` | Activates the feeder System during Onboarding. |
| `setup-vscode-auto-mode.sh` | `scripts/setup-vscode-auto-mode.sh` | Sets the default mode for the Claude Code extension in VS Code. |
| `sync-agent-instructions.sh` | `scripts/sync-agent-instructions.sh` | Generates AGENTS.md from the shared core in CLAUDE.md and the agent blocks. |
| `update-derived-snapshot.py` | `scripts/update-derived-snapshot.py` | Periodically updates the local derived_snapshot.json (WP-425 Level 2a). |

## Checks and Diagnostics

| Script | Path | What it does |
|--------|------|--------------|
| `check-changelog-entry.sh` | `scripts/check-changelog-entry.sh` | Enforces the release notes gate (WP-529, 29.09.2026). |
| `check-changelog-fields.py` | `scripts/check-changelog-fields.py` | Checks the four handoff fields in CHANGELOG entries (WP-529 Phase 252). |
| `check-claude-md-links.py` | `scripts/check-claude-md-links.py` | Checks path references in the CLAUDE.md that ships with IWE. |
| `check-critical-files-map.sh` | `scripts/check-critical-files-map.sh` | Runs an acceptance check for the critical files map (WP-529 Phase 1). |
| `check-delivery-route-label.sh` | `scripts/check-delivery-route-label.sh` | Checks the delivery route label for a commit range (WP-529 Phase 2). |
| `check-dirty-repos.sh` | `scripts/check-dirty-repos.sh` | Scans all IWE Repositories for uncommitted Changes. |
| `check-hardcoded-workspace-md.py` | `scripts/check-hardcoded-workspace-md.py` | Fails if agent instruction Markdown hardcodes the workspace path (issue #876). |
| `check-index-health.py` | `.claude/scripts/check-index-health.py` | Detects oversized index files. |
| `check-locale-catalogs.py` | `scripts/check-locale-catalogs.py` | Checks the language catalogs in .claude/lib/locale/ (WP-610 F9 Step 2). |
| `check-manifest-coverage.py` | `scripts/check-manifest-coverage.py` | Checks that update-manifest.json covers all Repository files. |
| `check-orphan-hooks.sh` | `scripts/check-orphan-hooks.sh` | Checks that something invokes every Hook in .claude/hooks/. |
| `check-platform-compat.sh` | `scripts/check-platform-compat.sh` | Enforces docs/PLATFORM-COMPAT.md as a CI gate. |
| `check-platform-systems-map.sh` | `scripts/check-platform-systems-map.sh` | Resolves the user-owned input that /platform-bottleneck requires. |
| `check-python-encoding.py` | `scripts/check-python-encoding.py` | Uses an AST check to block open()/Path.open() calls without an explicit encoding. |
| `check-python-resolver-contract.sh` | `scripts/check-python-resolver-contract.sh` | Checks the Python resolver contract (WP-529 Phase 9, Evgenii 20.08). |
| `check-release-branch-base.sh` | `scripts/check-release-branch-base.sh` | Checks that the candidate matches the Release (WP-529 F261, finding 2 of the 10.11 pipeline Review). |
| `check-release-merge-back.py` | `scripts/check-release-merge-back.py` | After a Release from the release branch, checks that merging it back into main keeps released CHANGELOG entries out of `[Unreleased]` and preserves all Fixes (WP-529 F268). |
| `check-repo-residue.sh` | `scripts/check-repo-residue.sh` | Finds forgotten work in local working copies that other checks miss. |
| `check-script-collisions.sh` | `scripts/check-script-collisions.sh` | Checks for Script collisions between the author zone and the FMT Template. |
| `check-seed-drift.sh` | `scripts/check-seed-drift.sh` | Checks that snapshots in seed/strategy/scripts/ match scripts/. |
| `check-setup-update-parity.sh` | `scripts/check-setup-update-parity.sh` | Runs static analysis on paired scripts. |
| `dry-run-begin.sh` | `scripts/dry-run-begin.sh` | Creates a dry-run rehearsal with exclusive access (issue #549 stage 2). |
| `dry-run-complete.sh` | `scripts/dry-run-complete.sh` | dry-run-complete.sh <gate_id> <reason> [owner_session_id] <token> |
| `gate-metrics.sh` | `scripts/gate-metrics.sh` | Measures reflex, passthrough, and LLM routing from gate-decisions.jsonl (WP-436). |
| `guard-readiness.sh` | `.claude/scripts/guard-readiness.sh` | Checks live readiness of the destructive-command guard for any agent. |
| `iwe-audit.sh` | `scripts/iwe-audit.sh` | Orchestrates the IWE installation Audit. |
| `iwe-bug-report.sh` | `scripts/iwe-bug-report.sh` | Wraps the /iwe-bug-report Skill. |
| `iwe-capabilities.sh` | `scripts/iwe-capabilities.sh` | Detects and records the capabilities of this installation. |
| `run-regression-tests.sh` | `scripts/run-regression-tests.sh` | Runs regression tests for bug Fixes (#338, #339, #340). |
| `smoke-clean-env.sh` | `scripts/smoke-clean-env.sh` | Runs a smoke test for new scripts/*.sh in FMT (see WP-347 PD-1). |
| `staging-audit.sh` | `scripts/staging-audit.sh` | Detects B12e Decay drift in STAGING.md. |
| `validate-fmt-scripts.sh` | `scripts/validate-fmt-scripts.sh` | Checks FMT for hardcoded personal settings and convention violations. |
| `validate-staged-artifacts.sh` | `scripts/validate-staged-artifacts.sh` | Enforces correctness checks for staged Artifacts before commit. |
| `verify-context-budget.sh` | `scripts/verify-context-budget.sh` | Verifies the M1 contract: the hot framework uses ≤55K tokens per Session (WP-445 Phase 6). |
| `verify-manifest.sh` | `scripts/verify-manifest.sh` | Checks that update-manifest.json matches the Git tree. |

## Catalogs and Generators

| Script | Path | What it does |
|--------|------|--------------|
| `generate-catalogs.py` | `scripts/generate-catalogs.py` | Generates all public IWE catalogs. |
| `generate-diagnose-skill.py` | `scripts/generate-diagnose-skill.py` | Uses shared/rubrics/form-089.yaml as its source of truth. |
| `generate-executor-catalog.py` | `scripts/generate-executor-catalog.py` | Generates executor-catalog.yaml for the Task Router (DP.ROLE.059, WP-350 F8). |
| `generate-hot-files-list.sh` | `scripts/generate-hot-files-list.sh` | Regenerates hot-files.list from the installation Configuration (WP-450 S-50). |
| `generate-rules-registry.py` | `.claude/scripts/generate-rules-registry.py` | Generates rules-registry.yaml from PACK-agent-rules/rules/AR.NNN.md. |
| `generate-skills-catalog.sh` | `scripts/generate-skills-catalog.sh` | Generates skills-catalog.yaml. |

## Servers and Integrations

| Script | Path | What it does |
|--------|------|--------------|
| `iwe-transcribe.sh` | `scripts/iwe-transcribe.sh` | Transcribes audio and video with MLX Whisper (Apple Silicon). |
| `server-calendar.sh` | `scripts/server-calendar.sh` | Provides a cross-platform replacement for mcp__ext-google-calendar in server mode. |
| `server-news.sh` | `scripts/server-news.sh` | Provides a cross-platform replacement for WebSearch in server mode. |

_Total scripts: 197_


