# Каталог скриптов IWE

> Автогенерировано `scripts/generate-catalogs.py` · 2026-12-24 · НЕ редактировать вручную.
> Источник: `scripts/*.{sh,py}`, `.claude/scripts/*.{sh,py}` — те, что доставляются в установки. Это вспомогательные скрипты (хелперы, утилиты, серверы), не скиллы. Полноту каталога проверяет `python3 scripts/generate-catalogs.py --check`.

## Выпуск версий и журнал изменений

| Скрипт | Путь | Что делает |
|--------|------|------------|
| `attestation-build-statement.sh` | `scripts/attestation-build-statement.sh` | WP-529 Phase 21 in-toto Statement builder. |
| `attestation-canonical-digest.sh` | `scripts/attestation-canonical-digest.sh` | WP-529 Phase 21 canonical digest for red-team attestation. |
| `changelog-append.sh` | `scripts/changelog-append.sh` | idempotent update of the [Unreleased] section in CHANGELOG.md |
| `changelog-diff-lines.sh` | `scripts/changelog-diff-lines.sh` | extracts the added lines of CHANGELOG.md over |
| `changelog-flush.sh` | `scripts/changelog-flush.sh` | renames [Unreleased] → a concrete version in CHANGELOG.md |
| `next-rc-tag.sh` | `scripts/next-rc-tag.sh` | WP-529 Phase 239: print the next release-candidate tag name for a version. |
| `release-receipt.sh` | `scripts/release-receipt.sh` | WP-529 Phase 3 fail-closed release receipt. |
| `security-notice-build.py` | `scripts/security-notice-build.py` | Build the urgent security notice for subscribers from new act-now CHANGELOG entries (WP-529 F275). |
| `sync-version-badge.sh` | `scripts/sync-version-badge.sh` | sync of the version badge in README.md with CHANGELOG.md |
| `tag-release-candidate.sh` | `scripts/tag-release-candidate.sh` | WP-529 Phase 251: tag HEAD as the next release candidate vX.Y.Z-rc.N. |

## Рабочие продукты (РП)

| Скрипт | Путь | Что делает |
|--------|------|------------|
| `active-wp-sweep.sh` | `scripts/active-wp-sweep.sh` | heartbeat sweep of active WPs |
| `archive-done-wp.sh` | `scripts/archive-done-wp.sh` | atomic archiving of a completed WP |
| `artifactor.py` | `scripts/artifactor.py` | Keyword-based task classifier for IWE Artifactor skill. |
| `build-active-wp.py` | `scripts/build-active-wp.py` | build-active-wp.py — пересборка current/active-wp.md из docs/WP-REGISTRY.md. |
| `check-wp-card-schema.py` | `scripts/check-wp-card-schema.py` | WP card schema check (report only, never blocks). |
| `check-wp-format.py` | `scripts/check-wp-format.py` | check-wp-format.py — линтер WP-REGISTRY.md (WP-7 T2 + name contamination guard) |
| `check-wp-registered.sh` | `scripts/check-wp-registered.sh` | blocking check: a WP is registered consistently (issue #1257). |
| `check-wp-transfer-completeness.sh` | `scripts/check-wp-transfer-completeness.sh` | check before archiving inbox/WP-N/: |
| `close-wp.sh` | `scripts/close-wp.sh` | WP closure: strikes through the row in REGISTRY, appends ## Closure to archive/wp-contexts/ |
| `create-wp.sh` | `scripts/create-wp.sh` | atomic creation of a WP in local locations (inbox, REGISTRY, WeekPlan); |
| `external-tracker.py` | `scripts/external-tracker.py` | External tracker adapter for IWE work products. |
| `pending-phases-sweep.sh` | `scripts/pending-phases-sweep.sh` | walks active WP-context files and prints pending phases |
| `route-task.sh` | `scripts/route-task.sh` | IWE task router (DP.ROLE.059) |
| `test-wp-inbox.sh` | `scripts/test-wp-inbox.sh` | checks scripts/wp-inbox.sh in a temp directory (WP-5 Phase 69). |
| `validate-hypothesis-priority.sh` | `scripts/validate-hypothesis-priority.sh` | check of the p= field in hypothesis log entries |
| `wp-inbox-close-gate.sh` | `scripts/wp-inbox-close-gate.sh` | governance repo hook delegate (WP-503 Phase 110). |
| `wp-inbox.sh` | `scripts/wp-inbox.sh` | inbound context mailbox of a WP (WP-5 Phase 69, DRR-f69-wp-inbound-mailbox). |
| `wp-list.py` | `scripts/wp-list.py` | wp-list.py — single discovery entrypoint for WP (рабочий продукт) cards. |
| `wp-phase-digest.sh` | `.claude/scripts/wp-phase-digest.sh` | deterministic digest of the phase state of a WP card |
| `wp-pool-cascade.sh` | `scripts/wp-pool-cascade.sh` | cascade of binary filters of the pre-approved pool (WP-503 Phase 8) |
| `wp-sync-bundle.sh` | `.claude/scripts/wp-sync-bundle.sh` | deterministic bundler of WP context for the sync phase of WP Gate |
| `wp499-agent-coordination-test.sh` | `scripts/wp499-agent-coordination-test.sh` | Reproducible coordination test of N IWE agents (WP-499 Phase 7/11, extended in Phase 17 items 3-4, |

## Ритм работы: день, неделя, сессия

| Скрипт | Путь | Что делает |
|--------|------|------------|
| `archive-cadence-sweep.py` | `scripts/archive-cadence-sweep.py` | Proactive sweep for stale WP cards past the archive-trigger (WP-545 Ф3, |
| `check-open-sessions.sh` | `scripts/check-open-sessions.sh` | WP-358 Phase 10 — detector of unclosed external sessions. |
| `close_verify_fallback.py` | `scripts/close_verify_fallback.py` | Fallback for the close-protocol check by a helper with a clean context (WP-592 Ф7). |
| `day-close-lock.sh` | `scripts/day-close-lock.sh` | git-native cross-machine lock against duplicate Day Close runs (WP-484 Phase 2). |
| `day-close-prepare.sh` | `scripts/day-close-prepare.sh` | one-call data digest for the Day Close protocol (issue #234). |
| `day-close.sh` | `scripts/day-close.sh` | Automatic Day Close steps (backup + reindex + linear sync + sessions) |
| `day-open-bottleneck-patch.sh` | `scripts/day-open-bottleneck-patch.sh` | deterministic "Weekly bottleneck" injection (WP-484 Phase 2) |
| `day-open-budget-patch.py` | `scripts/day-open-budget-patch.py` | Patch DayPlan budget line with deterministic sum from plan table. |
| `day-open-checks-runner.sh` | `scripts/day-open-checks-runner.sh` | parser and executor of bash blocks from extensions/day-open.checks.md |
| `day-open-close-error-patch.py` | `scripts/day-open-close-error-patch.py` | Patch DayPlan «Требует внимания» with last night's Close-cycle failure. |
| `day-open-hooks-runner.sh` | `scripts/day-open-hooks-runner.sh` | runs extensions/day-open.<hook>*.md bash-block |
| `day-open-ledger-render-patch.py` | `scripts/day-open-ledger-render-patch.py` | day-open-ledger-render-patch.py — WP-484 Ф16.2 2b: appends render-open.py's |
| `day-open-llm-fill.py` | `scripts/day-open-llm-fill.py` | day-open-llm-fill.py — WP-356: per-section LLM-заполнение PENDING-маркеров DayPlan. |
| `day-open-multiplier-backfill-patch.py` | `scripts/day-open-multiplier-backfill-patch.py` | Backfill yesterday's DayPlan/ledger multiplier when the local WakaTime CLI |
| `day-open-pipeline.sh` | `scripts/day-open-pipeline.sh` | orchestrator of the full Day Open pipeline (WP-356 DOE3) |
| `day-open-preflight.sh` | `scripts/day-open-preflight.sh` | pre-flight healthcheck for Day Open |
| `day-open-priorities-patch.py` | `scripts/day-open-priorities-patch.py` | Patch DayPlan «Требует внимания» with priorities.yaml discrepancies. |
| `day-open-scaffold.sh` | `scripts/day-open-scaffold.sh` | deterministic generation of the DayPlan skeleton |
| `day-open-smoke-extended.sh` | `scripts/day-open-smoke-extended.sh` | extended smoke for Day Open (runs on hourly cron, cached) |
| `day-open-smoke.sh` | `scripts/day-open-smoke.sh` | core smoke for Day Open (≤10s) |
| `day-open-sync-banner-patch.py` | `scripts/day-open-sync-banner-patch.py` | Show «Day Open input may be stale» in the DayPlan and in the digest (Refs #1245). |
| `day-open-version-check-patch.py` | `scripts/day-open-version-check-patch.py` | Patch DayPlan «Требует внимания» when this host's code is stale vs its upstream. |
| `day-open-week-sync-patch.py` | `scripts/day-open-week-sync-patch.py` | Rebuild the DayPlan task table from the week plan (template release 0.43). |
| `iwe-w-reflection.sh` | `scripts/iwe-w-reflection.sh` | iwe-w-reflection.sh |
| `ledger-append.sh` | `scripts/ledger-append.sh` | ledger-append.sh <scale> <period> <kind> <json-data> [<source>] [--dedup-by-kind|--dedup-by-kind-and-date] |
| `session-dir-reserve.sh` | `scripts/session-dir-reserve.sh` | - atomically reserve today's session number and create |
| `session-guard.sh` | `scripts/session-guard.sh` | unified gate open/close/audit for all agents (Claude, Kimi, Hermes) |
| `session-manifest-write.sh` | `scripts/session-manifest-write.sh` | writer of the session attest manifest (F1, consensus |
| `wakatime-day-total.py` | `scripts/wakatime-day-total.py` | Print WakaTime coding time for one calendar day, in seconds. |
| `week-draft-append.sh` | `scripts/week-draft-append.sh` | update the current day's metrics in the weekly post draft. |
| `week-draft-init.sh` | `scripts/week-draft-init.sh` | - create an empty weekly post draft for a new week. |
| `week-plan-revision-fields.py` | `scripts/week-plan-revision-fields.py` | Fields for the gateway tools mark_week_plan_revised and mark_week_main_result (WP-602 F18). |
| `week-report-ensure.sh` | `scripts/week-report-ensure.sh` | create the paired skeleton of `WeekReport W{N} YYYY-MM-DD.md` |

## Агенты и совместные сессии

| Скрипт | Путь | Что делает |
|--------|------|------------|
| `agent-heartbeat.sh` | `scripts/agent-heartbeat.sh` | agent-heartbeat.sh |
| `agent-status-report.sh` | `scripts/agent-status-report.sh` | WP-395 Phase 3 fail-safe writer. |
| `agent_fault_remind.py` | `scripts/agent_fault_remind.py` | Compatibility reminder delegated to the canonical agent-fault CLI. |
| `agent_fault_remind.sh` | `scripts/agent_fault_remind.sh` | Legacy positional protocol delegated to the Python compatibility shim. |
| `claude-peer-adapter.sh` | `scripts/claude-peer-adapter.sh` | Claude adapter for peer-conversation (partner role) |
| `codex-peer-adapter.sh` | `scripts/codex-peer-adapter.sh` | Codex CLI (ChatGPT) adapter for peer-conversation.sh. |
| `gate_launch_usage.py` | `scripts/gate_launch_usage.py` | Bounded, in-memory observation of a dispatcher-owned CLI launch. |
| `grok-peer-adapter.sh` | `scripts/grok-peer-adapter.sh` | Grok CLI (xAI, "Grok Build TUI") adapter for peer-conversation.sh. |
| `headless-runner.sh` | `scripts/headless-runner.sh` | entry point of the Headless adapter (DP.IWE.011-adapter-headless) |
| `hermes-peer-adapter.sh` | `scripts/hermes-peer-adapter.sh` | Hermes adapter for peer-conversation (the partner role) |
| `iwe-agent-dispatcher.py` | `scripts/iwe-agent-dispatcher.py` | iwe-agent-dispatcher.py — диспетчер Agent Inbox IWE (WP-324 Ф8). |
| `kimi-auto-heartbeat.sh` | `scripts/kimi-auto-heartbeat.sh` | kimi-auto-heartbeat.sh |
| `kimi-compaction-watchdog.sh` | `scripts/kimi-compaction-watchdog.sh` | Kimi Compaction Watchdog |
| `kimi-lock-prepare.sh` | `scripts/kimi-lock-prepare.sh` | one-time preparation of the Kimi peer OAuth lock (WP-529, 14.12.2026). |
| `kimi-peer-adapter.sh` | `scripts/kimi-peer-adapter.sh` | kimi-peer-adapter.sh v4 — Kimi adapter for peer-conversation.sh with PII filtering |
| `kimi-session-watchdog.sh` | `scripts/kimi-session-watchdog.sh` | kimi-session-watchdog.sh |
| `kimi-standalone-preflight.sh` | `scripts/kimi-standalone-preflight.sh` | kimi-standalone-preflight.sh |
| `kimi-whisper-safe.sh` | `scripts/kimi-whisper-safe.sh` | a safe wrapper for whisper with protection against |
| `llm-proxy-launcher.sh` | `scripts/llm-proxy-launcher.sh` | wrapper for launching llm-proxy.py with OpenRouter secrets (WP-366 Phase 4.A) |
| `peer-adapter-filter.py` | `scripts/peer-adapter-filter.py` | peer-adapter-filter.py — .agentigore filter + PII sanity-check. |
| `peer-fanout.sh` | `scripts/peer-fanout.sh` | fan-out of independent subtasks to several AI agents at once. |
| `peer-session-finalize.sh` | `scripts/peer-session-finalize.sh` | finalize / interrupt for peer sessions (DP.SC.154) |
| `postman-address-book.py` | `scripts/postman-address-book.py` | Postman address book: validate and resolve (WP-418 F9, DP.ROLE.044 section 5). |
| `postman.py` | `scripts/postman.py` | Postman: deliver a ready parcel to an addressee by the address book (WP-418 F10). |

## Память и знания

| Скрипт | Путь | Что делает |
|--------|------|------------|
| `concept-kind.py` | `scripts/concept-kind.py` | Look up the kind of a word, or check a text, against the concept-kind registry (РП-388 Ф27). |
| `hindsight_adapter.py` | `scripts/hindsight_adapter.py` | hindsight_adapter.py — detached Hindsight HTTP client. |
| `hindsight_trigger.py` | `scripts/hindsight_trigger.py` | hindsight_trigger.py — entry point for Hindsight L2 memory integration. |
| `ke-classify.sh` | `scripts/ke-classify.sh` | classifier of a captures report for auto-batch |
| `ke-queue-stats.sh` | `scripts/ke-queue-stats.sh` | WP-170/WP-569: Read-only projection; no writes, Git operations or network. |
| `ke-report-reconcile.sh` | `scripts/ke-report-reconcile.sh` | WP-170/WP-569: Explicit scoped writer; no implicit whole-queue mutation. |
| `ke-report-state.py` | `scripts/ke-report-state.py` | Shared read-only queue projection and explicit reconciliation (WP-170/569). |
| `memory-active-wp-update.sh` | `scripts/memory-active-wp-update.sh` | update the "Current WPs" section in MEMORY.md |
| `memory-bleed.sh` | `scripts/memory-bleed.sh` | detector of memory/ violations (WP-217 Phase 10.2) |
| `memory-drift-scan.py` | `.claude/scripts/memory-drift-scan.py` | Детектор дрейфа статусов между MEMORY.md и WP-context. |
| `memory-health.sh` | `scripts/memory-health.sh` | memory/ health metrics (WP-217 Phase 10.2) |
| `memory-migrate.sh` | `scripts/memory-migrate.sh` | add missing frontmatter fields (WP-217 Phase 10.2/10.4) |
| `memory-validate.sh` | `scripts/memory-validate.sh` | validate frontmatter of memory/*.md (WP-217 Phase 10.2) |
| `pack-ci-install.sh` | `scripts/pack-ci-install.sh` | Installs the CI guard (ID collision detector) into all Pack repos in ~/IWE/ |
| `pack-duplicate-check.py` | `scripts/pack-duplicate-check.py` | Find possible duplicates of a knowledge candidate in the user's own Pack files. |
| `sync_feedback_to_memory.py` | `scripts/sync_feedback_to_memory.py` | Compatibility entrypoint for explicit feedback import. |

## Навыки и продвижение в шаблон

| Скрипт | Путь | Что делает |
|--------|------|------------|
| `add-skill-markers.sh` | `scripts/add-skill-markers.sh` | inject empty USER-SPACE block into L1 SKILL.md files that lack it. |
| `coverage-skills.sh` | `scripts/coverage-skills.sh` | detector B12a/B12b/B12c/B12d (promotion coverage) |
| `create-skill.sh` | `scripts/create-skill.sh` | create a scaffold of a new IWE skill (SKILL.md v2) |
| `hook-promote.sh` | `scripts/hook-promote.sh` | promote a personal hook into the IWE platform template |
| `migrate-skills-to-v2.sh` | `scripts/migrate-skills-to-v2.sh` | migration of existing skills to the SKILL.md v2 standard |
| `post-update-check-skills.sh` | `scripts/post-update-check-skills.sh` | post-update detector for SKILL.md routing blocks (WP-350 Phase 18) |
| `promote-common.sh` | `scripts/promote-common.sh` | shared library for promote scripts |
| `script-promote.sh` | `scripts/script-promote.sh` | - promotion of a personal script (or all shared scripts) into the IWE platform template |
| `settings-promote.sh` | `scripts/settings-promote.sh` | registering a hook in the template's .claude/settings.json |
| `skill-promote.sh` | `scripts/skill-promote.sh` | promote a skill into the IWE platform template (v2.1) |
| `skill_agents.py` | `scripts/skill_agents.py` | Skill audience and executing agents: header contract, check and selection. |
| `skill_links.py` | `scripts/skill_links.py` | Per-skill links that let another agent see the workspace skills (WP-592 Ф7). |
| `skills-pull.sh` | `scripts/skills-pull.sh` | synchronization of L1 skills from FMT into the personal IWE |
| `style-check-post-run.sh` | `scripts/style-check-post-run.sh` | checking the style of Kimi's reply after a peer session (WP-388 Phase 9) |
| `style-promote.sh` | `scripts/style-promote.sh` | promote a style snapshot file to the IWE platform template |
| `sync-communication-style.py` | `scripts/sync-communication-style.py` | Sync communication-style layers to downstream files. |
| `validate-skill.sh` | `scripts/validate-skill.sh` | validation of SKILL.md v2 (pre-promote checklist) |

## Резервные копии и безопасность

| Скрипт | Путь | Что делает |
|--------|------|------------|
| `add-secret.sh` | `scripts/add-secret.sh` | a single way to save any API key/token to ~/.secrets/ |
| `backup-icloud.sh` | `scripts/backup-icloud.sh` | IWE backup into an archive (without .git, node_modules, .venv) |
| `content-filter-apply.py` | `scripts/content-filter-apply.py` | WP-394 Phase 3.2 (design: Kimi; implementation+edits: Claude) |
| `exocortex-publish.sh` | `scripts/exocortex-publish.sh` | publishes the memory backup mirror <governance>/exocortex/ |
| `fmt-critical-alert.sh` | `scripts/fmt-critical-alert.sh` | MVP mechanism for detecting critical FMT issues. |
| `iwe-backup-check.sh` | `scripts/iwe-backup-check.sh` | IWE backup system health check |
| `iwe-backup-protect.sh` | `scripts/iwe-backup-protect.sh` | protecting sources before a destructive operation |
| `iwe-backup-run.sh` | `scripts/iwe-backup-run.sh` | regular scheduled encrypted backup of the sources |
| `iwe-backup.sh` | `scripts/iwe-backup.sh` | single entry point for running an IWE backup per the installation contract |
| `iwe-consent.sh` | `scripts/iwe-consent.sh` | iwe-consent.sh |
| `iwe-grep-secret.sh` | `scripts/iwe-grep-secret.sh` | Secret Drift Detector (WP-315) |
| `pre-commit-secret-scan.sh` | `scripts/pre-commit-secret-scan.sh` | Blocks staged additions that match the canonical secret corpus. |
| `restore-from-exocortex.sh` | `scripts/restore-from-exocortex.sh` | restore IWE memory from an exocortex backup (closes #125) |

## Обновление, установка и синхронизация

| Скрипт | Путь | Что делает |
|--------|------|------------|
| `canon-dirty-proposals.sh` | `scripts/canon-dirty-proposals.sh` | canon-dirty-proposals.sh <repo-path> <snapshot-dir> <new-head-oid> -- turn a |
| `canon-dirty-snapshot.sh` | `scripts/canon-dirty-snapshot.sh` | canon-dirty-snapshot.sh <repo-path> <snapshot-dir> -- double snapshot of every |
| `canon-reconcile-published.sh` | `scripts/canon-reconcile-published.sh` | canon-reconcile-published.sh <repo-path> <branch> [<pinned-oid>] -- replace a |
| `classify-workspace-copy.sh` | `.claude/scripts/classify-workspace-copy.sh` | classify an author_mode-skipped workspace copy |
| `codex-hooks-merge.py` | `.claude/scripts/codex-hooks-merge.py` | codex-hooks-merge.py - merge the template's .codex/hooks.json into the workspace copy. |
| `git-dirty-guard.sh` | `scripts/git-dirty-guard.sh` | protects a repo's periodic pull from a dirty working tree. |
| `install-hooks.sh` | `scripts/install-hooks.sh` | устанавливает .githooks/ как core.hooksPath для governance-репо. |
| `isolate-push.sh` | `scripts/isolate-push.sh` | -cleanup-retry-conflict <conflict-worktree-path> <control-worktree> <expected-commits-csv> <target-branch> |
| `iwe-drift.sh` | `scripts/iwe-drift.sh` | MVP drift report on .claude/sync-manifest.yaml |
| `iwe-multipath.py` | `scripts/iwe-multipath.py` | WP-295 Ф3: CLI iwe-multipath — run N parallel agent paths and pick the best. |
| `iwe-safe-pull.sh` | `scripts/iwe-safe-pull.sh` | - non-mutating Pull-on-Touch freshness gate (AR.006). |
| `light-onboarding-state.sh` | `.claude/scripts/light-onboarding-state.sh` | single source of the "new person" predicate for the |
| `load-extensions.sh` | `.claude/scripts/load-extensions.sh` | unified loader for suffix extensions (R4.4 fix, WP-273 Stage 2). |
| `migrate-initial-marker.sh` | `scripts/migrate-initial-marker.sh` | add the IWE-INITIAL-NEEDED skeleton marker to Strategy.md |
| `migrate-to-runtime-target.sh` | `scripts/migrate-to-runtime-target.sh` | migration from dirty FMT (<=0.28.x) to Generated runtime (>=0.29.0). |
| `normalize_en_phase_labels.py` | `scripts/normalize_en_phase_labels.py` | Normalize Russian phase labels (Ф21 -> F21) in the English draft tree. |
| `settings-merge-apply.sh` | `.claude/scripts/settings-merge-apply.sh` | stage B of the settings.json merge (WP-7 F71, |
| `settings-merge-preview.py` | `.claude/scripts/settings-merge-preview.py` | settings-merge-preview.py — key-level 3-way-style merge PREVIEW for settings.json. |
| `setup-extractor-feeders.sh` | `scripts/setup-extractor-feeders.sh` | onboarding script for activating the feeder system |
| `setup-vscode-auto-mode.sh` | `scripts/setup-vscode-auto-mode.sh` | default the VS Code Claude Code extension to |
| `sync-agent-instructions.sh` | `scripts/sync-agent-instructions.sh` | generates AGENTS.md from the single core of CLAUDE.md + agent-blocks |
| `update-derived-snapshot.py` | `scripts/update-derived-snapshot.py` | Periodic updater for the local derived_snapshot.json (WP-425 Level 2a). |

## Проверки и диагностика

| Скрипт | Путь | Что делает |
|--------|------|------------|
| `check-changelog-entry.sh` | `scripts/check-changelog-entry.sh` | release-notes gate (WP-529, 29.09.2026). |
| `check-changelog-fields.py` | `scripts/check-changelog-fields.py` | Check the four handoff fields of CHANGELOG entries (WP-529 Phase 252). |
| `check-claude-md-links.py` | `scripts/check-claude-md-links.py` | check-claude-md-links.py — path references in shipped CLAUDE.md, |
| `check-critical-files-map.sh` | `scripts/check-critical-files-map.sh` | WP-529 Phase 1 acceptance check for |
| `check-delivery-route-label.sh` | `scripts/check-delivery-route-label.sh` | WP-529 Phase 2: a commit range that adds or |
| `check-dirty-repos.sh` | `scripts/check-dirty-repos.sh` | scan all IWE repos for uncommitted changes |
| `check-hardcoded-workspace-md.py` | `scripts/check-hardcoded-workspace-md.py` | Fail when agent-instruction markdown hardcodes the workspace path (issue #876). |
| `check-index-health.py` | `.claude/scripts/check-index-health.py` | Детектор раздутых индекс-файлов. |
| `check-locale-catalogs.py` | `scripts/check-locale-catalogs.py` | Check the language catalogs in .claude/lib/locale/ (WP-610 F9 step 2). |
| `check-manifest-coverage.py` | `scripts/check-manifest-coverage.py` | checks that all repo files are covered by update-manifest.json |
| `check-orphan-hooks.sh` | `scripts/check-orphan-hooks.sh` | every hook in .claude/hooks/ is actually invoked |
| `check-platform-compat.sh` | `scripts/check-platform-compat.sh` | enforces docs/PLATFORM-COMPAT.md as a CI gate, |
| `check-platform-systems-map.sh` | `scripts/check-platform-systems-map.sh` | Resolve the user-owned input required by /platform-bottleneck. Never create |
| `check-python-encoding.py` | `scripts/check-python-encoding.py` | AST gate against open()/Path.open() calls without |
| `check-python-resolver-contract.sh` | `scripts/check-python-resolver-contract.sh` | WP-529 Phase 9 (Evgenii 20.08): anti- |
| `check-release-branch-base.sh` | `scripts/check-release-branch-base.sh` | Base check of a release branch before a release candidate is tagged. |
| `check-release-merge-back.py` | `scripts/check-release-merge-back.py` | Check the CHANGELOG of a release back-merge PR (WP-529 Phase 268). |
| `check-repo-residue.sh` | `scripts/check-repo-residue.sh` | find forgotten work in local working copies that no other check sees. |
| `check-script-collisions.sh` | `scripts/check-script-collisions.sh` | check script collisions between the author zone and the FMT template. |
| `check-seed-drift.sh` | `scripts/check-seed-drift.sh` | seed/strategy/scripts/ snapshots have not diverged from scripts/ |
| `check-setup-update-parity.sh` | `scripts/check-setup-update-parity.sh` | static analysis of paired scripts |
| `check-skill-method-duplicates.py` | `scripts/check-skill-method-duplicates.py` | Duplicate guard: one entry into each method (WP-608 F38, DRR item 6). |
| `dry-run-begin.sh` | `scripts/dry-run-begin.sh` | exclusive creation of a dry-run rehearsal (issue #549 stage 2). |
| `dry-run-complete.sh` | `scripts/dry-run-complete.sh` | dry-run-complete.sh <gate_id> <reason> [owner_session_id] <token> |
| `gate-metrics.sh` | `scripts/gate-metrics.sh` | - WP-436: measure reflex/passthrough/llm routing from gate-decisions.jsonl |
| `guard-readiness.sh` | `.claude/scripts/guard-readiness.sh` | live readiness check of the destructive-command guard for any agent |
| `iwe-audit.sh` | `scripts/iwe-audit.sh` | orchestrator of the IWE installation audit |
| `iwe-bug-report.sh` | `scripts/iwe-bug-report.sh` | wrapper for the /iwe-bug-report skill |
| `iwe-capabilities.sh` | `scripts/iwe-capabilities.sh` | find out what this installation has and record it. |
| `run-regression-tests.sh` | `scripts/run-regression-tests.sh` | Run regression tests for bug fixes (#338, #339, #340). |
| `smoke-clean-env.sh` | `scripts/smoke-clean-env.sh` | Smoke test for new scripts/*.sh in FMT. see WP-347 PD-1. |
| `staging-audit.sh` | `scripts/staging-audit.sh` | B12e Decay drift detector in STAGING.md |
| `validate-fmt-scripts.sh` | `scripts/validate-fmt-scripts.sh` | check FMT for personal hardcodes and convention violations |
| `validate-staged-artifacts.sh` | `scripts/validate-staged-artifacts.sh` | the correctness boundary of pre-commit for |
| `verify-context-budget.sh` | `scripts/verify-context-budget.sh` | M1 contract: hot-framework ≤55K tokens per session (WP-445 Phase 6) |
| `verify-manifest.sh` | `scripts/verify-manifest.sh` | checks that update-manifest.json is in sync with the git tree. |

## Каталоги и генераторы

| Скрипт | Путь | Что делает |
|--------|------|------------|
| `generate-catalogs.py` | `scripts/generate-catalogs.py` | generate-catalogs.py — единый генератор публичных каталогов IWE. |
| `generate-diagnose-skill.py` | `scripts/generate-diagnose-skill.py` | SoT: shared/rubrics/form-089.yaml |
| `generate-executor-catalog.py` | `scripts/generate-executor-catalog.py` | генерирует executor-catalog.yaml для Маршрутизатора (DP.ROLE.059, WP-350 Ф8). |
| `generate-hot-files-list.sh` | `scripts/generate-hot-files-list.sh` | regenerates hot-files.list from install config (WP-450 S-50) |
| `generate-rules-registry.py` | `.claude/scripts/generate-rules-registry.py` | generate-rules-registry.py — собрать rules-registry.yaml из PACK-agent-rules/rules/AR.NNN.md. |
| `generate-skills-catalog.sh` | `scripts/generate-skills-catalog.sh` | generator of skills-catalog.yaml |

## Серверы и интеграции

| Скрипт | Путь | Что делает |
|--------|------|------------|
| `iwe-transcribe.sh` | `scripts/iwe-transcribe.sh` | transcription of audio/video via MLX Whisper (Apple Silicon) |
| `server-calendar.sh` | `scripts/server-calendar.sh` | cross-platform replacement for mcp__ext-google-calendar in server-mode |
| `server-news.sh` | `scripts/server-news.sh` | cross-platform replacement of WebSearch for server-mode |

## Прочее

| Скрипт | Путь | Что делает |
|--------|------|------------|
| `concept_dictionaries.py` | `scripts/concept_dictionaries.py` | Find dictionaries kept next to the concept graph (rule AR.352 of PACK-agent-rules, WP-620 F6). |
| `iwe-secret-report.sh` | `scripts/iwe-secret-report.sh` | read-only report of secrets lying in open files (stage 1 of agent access to secrets) |
| `iwe-secret.sh` | `scripts/iwe-secret.sh` | encrypted storage and issuing of secrets by the inventory |
| `method-library-connection.py` | `scripts/method-library-connection.py` | Method library connection in the workspace .mcp.json and the person's decision about it. |
| `refresh-method-library-snapshot.py` | `scripts/refresh-method-library-snapshot.py` | Refresh or check the pinned snapshot of public method library card ids (WP-608 F38). |
| `windows-role-schedule.sh` | `scripts/windows-role-schedule.sh` | tell a Windows (Git Bash) user that IWE roles are not scheduled |

_Всего скриптов: 208_

