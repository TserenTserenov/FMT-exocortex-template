# Release Audit Log

> This log records the results of post-release adversarial audits. The
> `.github/workflows/post-release-audit.yml` workflow automatically creates a
> reminder issue when a push to main updates `update-manifest.json` to an x.y.0
> version. For a patch release, run the workflow manually.
> Record the audit result here. Each unresolved material finding needs a
> separate open issue linked from the audit result.
> The preventive check `verify-before-promote.sh` does not exist yet.

## Purpose

In an adversarial audit, the reviewer looks for regressions that existing
detectors, installation checks, and `promote-checks` (`validate-fmt-scripts.sh`)
do not cover. Take the check count from the receipt for the exact commit under
test.

For each confirmed material finding, link to an executable detector, fixture,
or environment test that fails on the defective artifact and passes on the
candidate. If there is no such control, the product owner or designated release
approver must explicitly accept the exception. The person who reported the
finding cannot approve it. Record a permanent link to the decision in an issue,
PR, or decision record, along with the scope, reason, and condition for
reconsideration. A proposed exception leaves the finding open until someone
with authority accepts it. For each unresolved material finding, open a
separate issue in this repository and link to it from the audit result. Close
the audit reminder only after creating these issues. Closing the reminder does
not close the findings. An audit entry can be complete while the defects it
identifies remain open.

## Process

```
push update-manifest.json to main, version x.y.0 → automatic reminder issue
patch → reminder issue when someone runs the workflow manually
audit → record the result here; unresolved material finding → open issue
```

| Field | Description |
|------|----------|
| `version` | Release tag (vX.Y.Z) |
| `status` | `pending` / `in-progress` / `completed` / `skipped-unverified` |
| `date` | Audit date (YYYY-MM-DD) or `—` |
| `findings` | Number of findings or `—` |
| `result` | Cross-reference to a PR, commit, or issue with fixes, or `—` |
| `notes` | Migration source or additional information |

Example for a confirmed finding: the morning pipeline incorrectly reports an
open schedule when it fails (#983). PR #992 adds
`scripts/tests/test_issue_983_morning_alarm.sh` to test an actual run. An
independent rerun of the PR test on the parent of the #992 merge exits with
code 1 and 64 failures, including the open-schedule prompt after pipeline
failure. On the #992 merge commit, it exits with code 0, with 90 checks
passing and none failing. The PR separately identifies the live scheduler and
Linux as untested. This receipt covers only the open-schedule fallback and
alarm delivery. It does not establish coverage for other parts of #983,
including building the scaffold without the model gateway, or for all earlier
findings.

## Log

| Version | Status | Date | Findings | Result | Notes |
|---------|--------|------|----------|--------|-------|
| v0.44.0 | **completed** | 2026-12-28 | 0 blockers; 1 material finding (P2): a fresh installation uses main, which lacks the release branch fixes until that branch is merged back. This includes the consent prompt for instructions in someone else's knowledge base. Merge [#1924](https://github.com/iwesys/IWE/pull/1924) closes the finding. 6 low-severity findings (P3): `secrets_report_enabled: false` has no effect when the user follows the Step verbatim; `update.sh` silently skips an unknown key, and the `--adopt` hint does not name the program; after an interrupted update, the report attributes edits to the user; wording in the secrets store; `test_issue_1855_routing_map_sample.sh` fails under bash 3.2; the parser recognizes `--choose-calendars` only as the first argument. See the [release Backlog](https://github.com/MimEcoSys/DS-iwe-releases/blob/main/releases/backlog.md), 0.45. | Adversarial test of the published version (product only, `iwe-platform-redteam`): **CAUTION**, no need to withdraw the Release | Tag v0.44.0 → commit 36f61169, tree 44481cda = rc.3. macOS checks: 963 Manifest files with no discrepancies, clean installation, updates from 0.43.2 and 0.42.2 through the release channel, recovery after an interrupted update, and user edits intact. The release page inaccuracies were corrected on 2026-12-28. See the [report](https://github.com/MimEcoSys/DS-iwe-releases/blob/main/releases/0.N/0.44/tests/v0.44.0/redteam-macos.md) for scope and untested areas. |
| v0.43.0 | **completed** | 2026-12-05 | 0 blockers; 1 material finding: the update silently overwrites edits to supplementary Skill files without a Backup, while the release page promises to preserve the “Skill” (F1, incomplete Fix for #1689) [#1776](https://github.com/iwesys/IWE/issues/1776). Low-severity findings: users cannot roll back to 0.42.2 on their own while 0.43.0 is marked as the latest Release (F2); the release job applies the tag before it creates the page (F3, release Backlog for 0.43.1); after rollback, the updater recommends a program that 0.42.2 does not include (F4, known since rc.3). | Adversarial test of the published version (product only, `iwe-platform-redteam`): **CAUTION** | Tag 58b4dee1 → commit 24dc1dfd, tree 956e6793 = rc.3 (`git diff v0.43.0-rc.3 v0.43.0` is empty). macOS sandbox (`sandbox-exec`) and Skill guard, calibration 21/21. The known-bad control (0.42.1 → 0.42.2) reproduces #1688 and #1689. Checks: Manifest 941/941, clean installation from the tag and `setup.sh --validate`, update from 0.42.2 to v0.43.0 through the real GitHub release channel (user files stay intact and a rerun changes nothing), rollback to 0.42.2 and return to v0.43.0 (the test substitutes the latest-release response locally), release-channel request failures, and regression checks for #1688 (the user's check directory stays intact) and #1689 for `SKILL.md`. CI receipt for 24dc1dfd: Validate Template passes; Release fails when creating the page after tagging. The page is created manually. Not tested: live agents, Linux, Windows, full installation mode, reinstallation, and rollback with a custom check directory. The Release Owner accepts these exceptions before publication. |
| v0.42.2 | **completed** | 2026-11-26 | 0 blockers; 2 material findings: the update silently overwrites the user's `core.hooksPath` in the governance Repository (F1) [#1688](https://github.com/iwesys/IWE/issues/1688), and edits to a Platform Skill outside USER-SPACE are lost without a Backup (F2) [#1689](https://github.com/iwesys/IWE/issues/1689). Low-severity finding: gaps in the name lists used to prevent secret reads (F3), recorded in the release Backlog. | Adversarial test of the published version (product only, `iwe-platform-redteam`): **CAUTION** | Tag 78ada137 (tree 99f59854 = rc.4). Checks: Manifest 895/895, no secrets, passing checks on the tagged commit, live update from 0.42.1 to v0.42.2 through the release channel on a disposable installation (preserves user extensions, custom Skills and Hooks, Memory, `settings.local.json`, entries in `settings.json`, a line in CLAUDE.md, and a symlink in Memory; backs up a modified Platform Hook in `.backups/hooks-pre-update`; changes nothing on rerun), the new `session-open-gate` exception (11 attempted bypasses, none found), and `memory-write-permission`. Accepted exceptions H3, H5, H7, H8, and H10 are not revisited. Not tested: Linux, Windows, full installation mode (only `--core`), versions older than 0.42.1, live Claude Code and Kimi, schedulers and live Day Open and Day Close, update interruption and rollback, and instruction injection through Memory. F1 and F2 also affect 0.42.1 because the relevant code is unchanged. |
| v0.42.1 | **completed** | 2026-11-20 | 0 blockers; 3 medium-severity findings: #1487 is not in the Release (the issue remains open); for the DeepSeek Harness bridge, installation from the tag needs checking and rollback leaves files behind [#1623](https://github.com/iwesys/IWE/issues/1623). Low-severity findings: #1585 appears twice in the CHANGELOG, and announcement distribution is manual. | Adversarial test of the dangerous-command check in rc.15: **GO** (6,799 commands × 9 versions, 0 executable bypasses under weaker controls than before). Pre-merge check of rc.16: **CAUTION**. The Release Owner accepts the exceptions on 2026-11-20. See the [decision form](https://github.com/MimEcoSys/DS-iwe-releases/blob/main/releases/0.N/0.42.1/decisions.md) and [rc.16 records](https://github.com/MimEcoSys/DS-iwe-releases/tree/main/releases/0.N/0.42.1/tests/rc.16). | Tag 492aeaee (tree 8ffebee2 = rc.16). Independent AI agents, not the code authors, perform the pre-release checks: Fable runs adversarial tests and checks, Codex audits the code, and Hermes reviews it. The Release Owner accepts an exception for not running the full iwe-platform-redteam Method on rc.16 (rollback to 0.42.0 and adversarial testing of agent permissions). The protocol requires a separate request to record the verdict after publication. |
| v0.42.0 | **completed** | 2026-11-17 | 4 material findings: F1 [#1567](https://github.com/iwesys/IWE/issues/1567), F2 [#1568](https://github.com/iwesys/IWE/issues/1568), F3 [#1569](https://github.com/iwesys/IWE/issues/1569), F4 [#1570](https://github.com/iwesys/IWE/issues/1570); 2 low-severity findings, F5–F6 | [Layer 5: 6 classes found; Layer 6: CAUTION](https://github.com/iwesys/IWE/issues/1556#issuecomment-6940617093) | Tag d14a5ad3 (tree = rc.15): calibration, validators 11/11, Manifest 878/878, CI 15/15, upgrade-from-release 4/4, and a custom full-mode upgrade from 0.41.11 to 0.42.0 on macOS that preserves all 6 synthetic customizations. F1: the write guard does not cover all paths to protected files. F2: the command denylist does not prevent all unintended file truncation. F3: the shipped `scripts/iwe-notify` contains an author's name; the check does not scan files without extensions. F4: an authorized onboarding reset clears the WP Gate reminder. The audit confirms F1–F4 again on the tag. Not tested: Windows, live Service activation, and host permissions for redirection. #1564 fixes Translate Sync; the security announcement does not go out for this tag. |
| unreleased@2841a0e7 | **completed** | 2026-10-17 | 1 new P1: incomplete directory-change protection in dry-run-gate.sh [#1258](https://github.com/iwesys/IWE/issues/1258) | Layer 6: **BLOCKED** (because of this finding) | Independent audit for WP-529 Phase 20 (Peer partner Session with Claude, Kimi, and Codex; at the pilot's direct request, the writer acts as reviewer instead of external reviewer Evgeny). Range: v0.41.6→main (219 commits, 13 days of sensitive Hook changes). `iwe-platform-redteam` calibration: 9/9. Live testing of the dry-run-gate.sh Fix for #1238 confirms a new, independent gap in directory-change detection. The known-bad control still blocks as expected, and the unchanged trusted control still passes. destructive-guard.sh blocks all tested variants of the corresponding destructive-command class. The pull-on-touch.sh smoke test (`pull-on-touch-ff-only-smoke.sh`) passes in full for the ff-only behavior without autostash (#1245/#1249). The same range includes T50 (WP-529 Phase 96, PR #1255) and the required `changelog-entry` check (WP-529 Phase 95), with no findings for either. |
| unreleased@893bf1cd | **completed** | 2026-10-09 | 1 new low-severity finding (F1) [#1171](https://github.com/iwesys/IWE/issues/1171); v0.41.6 debt (#1104, #1106–#1108) resolved | Layer 6: CAUTION | Unscheduled audit at the pilot's request, not an x.y.0 reminder. The range contains 56 commits after v0.41.6/v0.41.7, including 18 Fix commits, above the limit of 5 (`docs/RELEASE-PROCESS.md`). Required gates, both validators (11/11, 55/55), the Manifest (803/803), calibration (21/21), and all debt from the previous Audit pass tests on commit `893bf1cd`. F1 (new): Migration #1132 (`inbox/WP-425/` → `.cache/`) does not remove the old file from already affected installations. Code confirms that `_resolve_snapshot_path()` leaves the old path untouched. This is visual clutter with no effect on functionality or security [#1171](https://github.com/iwesys/IWE/issues/1171). The audit again observes the lingering F2 class from v0.40.0, not a new finding: 8 of 25 `substituted` files lack `{{X}}`, which the contract already allows. |
| v0.41.6 | **completed** | 2026-10-05 | 5 material findings: F1 high (process), F2–F3 medium, F4 medium-low, F5 low-medium — [#1104](https://github.com/iwesys/IWE/issues/1104), [#1105](https://github.com/iwesys/IWE/issues/1105), [#1106](https://github.com/iwesys/IWE/issues/1106), [#1107](https://github.com/iwesys/IWE/issues/1107), [#1108](https://github.com/iwesys/IWE/issues/1108) | [Layer 6: CAUTION](https://github.com/iwesys/IWE/issues/1087#issuecomment-5993311098) | On tag 4ee4fef4, the Manifest, tag, and Release agree (793/0/0). Clean installation and update from 0.41.5 to 0.41.6 pass. No product P0/P1 findings. F1: without `strategy_day`, the `test_issues_919_920_929_day_open.sh` fixture uses the default `monday` and fails the required `validate`/`release-receipt` checks on Mondays, regardless of product behavior. #1103 applies and verifies the Fix (`DAY_OPEN_FORCE_STRATEGY_DAY=1`) that day. Revisit after the scheduled main run on October 6. F2: fresh installations do not get `memory/reference/agent-core.md`. F3: Detector 7 incorrectly passes five mutations involving a hard-coded governance Repository. F4: author-specific constants (`tsekh-1`, `DS-Knowledge-Index`) go undetected by author-scan. F5: unguarded use of `timeout` on stock macOS. No one accepts any of these as an exception; all five remain open pending their Fixes. |
| v0.41.5 | **completed** | 2026-10-05 | 7 findings (F1–F7): 1 already resolved, 3 new issues, and 3 added as evidence for v0.41.6 findings | [Layer 6: CAUTION](https://github.com/iwesys/IWE/issues/1083#issuecomment-5993362888) | On tag 60341824 (26f0f585), all required gates pass, Manifest matches 792/792, fresh installation and extension points are verified, and there are no P0/P1 findings. F1: `update.sh` gives a false warning for large `.iwe-runtime/` directories, already fixed in v0.41.6 (#1084, closed). F2: no Hook loader registers `pack-creator-spf-guard.sh`, so the declared SPF/FPF PreToolUse block fails open; new issue [#1109](https://github.com/iwesys/IWE/issues/1109). F3/F4/F5: same classes as the v0.41.6 findings on Detector 7 and platform portability. Comments on [#1106](https://github.com/iwesys/IWE/issues/1106)/[#1107](https://github.com/iwesys/IWE/issues/1107)/[#1108](https://github.com/iwesys/IWE/issues/1108) add evidence (hard-coded value in active code at `dt-collect.sh:37`, more author-specific constants, and `flock`/bash-4 without a shim) instead of opening duplicate issues. F6: broken links in shipped Skills and Memory (setup-wakatime Step 3 and others), independently identified by both audits on different tags; new issue [#1110](https://github.com/iwesys/IWE/issues/1110). F7: no explanation for `{{IWE_ROOT}}`/`{{MEMORY_DIR}}` in week-close/SKILL.md; new issue [#1111](https://github.com/iwesys/IWE/issues/1111). |
| v0.41.4 | **completed** | 2026-10-04 | 0 new material classes; Fix for [#1072](https://github.com/iwesys/IWE/issues/1072) confirmed | [Layer 5: STABLE](https://github.com/iwesys/IWE/issues/1077#issuecomment-5973802411); [Layer 6: CAUTION](https://github.com/iwesys/IWE/issues/1077#issuecomment-5973803726) | Published tag 41da1331 matches main CI and its publishable=true receipt. Calibration 21/21; red/green controls for #1072 pass 12/12. A disposable installation updates from v0.41.3 to v0.41.4 through the real release channel: 8 files change, 1 is removed, 792/792 hashes and file modes match, 5 synthetic customizations survive, and a rerun makes no updates. The test does not call any Service managers. A shell wrapper does not replace a VM when the test involves a Service manager invoked by absolute path or a replaced PATH. Personal acceptance for Phase 96 remains open. |
| v0.41.3 | **completed** | 2026-10-03 | 1 material audit-boundary defect [#1072](https://github.com/iwesys/IWE/issues/1072); 0 new confirmed defects in the behavior covered by #1067 | [Layer 5: 0 new material findings](https://github.com/iwesys/IWE/issues/1071#issuecomment-5973120428); [Layer 6: BLOCKED](https://github.com/iwesys/IWE/issues/1071#issuecomment-5973157100) | On published tag 774b0898, the shipped copy passes the #1067 Fix check. An update from v0.41.2 to v0.41.3 through the real release channel preserves synthetic user files. The disposable audit's protective wrapper does not block host-global `launchctl` calls; the audit does not establish that a host Service changed. #1071 retains the historical BLOCKED verdict. The log records the #1072 Fix and safe rerun under v0.41.4. Earlier issues #1002/#1005/#1006/#1032 remain open. |
| v0.41.2 | **completed** | 2026-10-03 | 1 new material P1 [#1067](https://github.com/iwesys/IWE/issues/1067) | [Layer 5: BLOCKED](https://github.com/iwesys/IWE/issues/1066#issuecomment-5972449899); [Layer 6: BLOCKED](https://github.com/iwesys/IWE/issues/1066#issuecomment-5972436902) | On published tag 77fe2f2d, after two week-review failures, the shipped DayPlan shows a false green status even though the report does not arrive. The CI receipt is green but does not cover this case. #1066 remains open pending a Fix and an independent rerun of the control; earlier issue #1006 is also open. |
| v0.41.1 | **completed** | 2026-10-03 | 2 material findings: P1 #1060, P2 #1061 | [Layer 6: BLOCKED](https://github.com/iwesys/IWE/issues/1059#issuecomment-5971646785) | [Layer 5: 2 classes found](https://github.com/iwesys/IWE/issues/1059#issuecomment-5971645767) on tag faccdf3c: the release receipt is green, but the installed Day Open incorrectly shows a green status when the scheduler fails, and the Platform Skill is missing a required map. Both issues remain open, and #1059 is not closed. |
| v0.41.0 | **completed** | 2026-10-02 | 0 blockers; 2 important release regressions, earlier findings, and notification defects | “No blockers” according to the [pilot's comment](https://github.com/iwesys/IWE/issues/998#issuecomment-5949272475) | Pilot run #998: #999 and #1000 fix the two regressions; #1001 covers notifications with limited Verification; earlier findings remain open in #1002–#1006. As #998 notes, the pilot checks the Release and updates in a sandbox. These checks do not close individual findings. |
| v0.41.0 | **completed** | 2026-10-02 | 0 blockers; 4 important and 3 nice-to-have findings (reported separately) | “Not STABLE” according to the external reviewer; no independent rerun on record | [Separate comment from a fork user](https://github.com/iwesys/IWE/issues/998#issuecomment-5949629589): WSL2, update from 0.40.2 to 0.41.0, `core.fileMode=false`. Findings cover a Migration path outside the Manifest, loss of `+x`, Python literals, and Linux systemd. Do not combine these counts with the pilot run or treat the decision on that run as closing these findings. |
| v0.40.0 | **completed** | 2026-09-10 | 0 blockers, 0 important findings, 5 nice-to-have findings (F1–F5) | STABLE in the [first run](https://github.com/iwesys/IWE/issues/748#issuecomment-5613470222) | F1: detector gap. F2: two dead links. F3: outdated names and counts. F4: 7 of 24 `substituted` files lack `{{}}`. F5: link to a nonexistent warn gate. This is a separate, earlier Assessment that does not include the false YooKassa alarm or NixOS. |
| v0.40.0 | **completed** | 2026-09-10 | 1 initial false alarm and 4 confirmed items | STABLE after technical follow-up on the [later pilot run](https://github.com/iwesys/IWE/issues/748#issuecomment-5619310904) | The false YooKassa “leak” is documented fail-closed behavior. #779 removes dead links, extends DETECTOR_07, and fixes the NixOS smoke test (from 23 PASS/4 FAIL to 49/0). The fourth item, `/lesson-close` without `/lesson`, becomes issue #778. The pilot resolves it later in #845, not in #779. |
| v0.39.0 | **completed** | 2026-08-30 | 1 blocking regression #559 | BLOCKED, v0.39.1 supersedes this Release | [Run #576](https://github.com/iwesys/IWE/issues/576#issuecomment-5467737058): `main()` in Day Close does not handle `RC_STEP_SKIPPED`; skipping an optional Step returns code 1. Fix: #575. |
| v0.39.1 | **completed** | 2026-08-30 | 0 new P0/P1 findings in the Fix under test | GO according to [run #576](https://github.com/iwesys/IWE/issues/576#issuecomment-5467737058) | Release #577 follows #575. The Fix author performs the Audit with the pilot's permission. The Audit recommends an independent rerun but does not record one. #588 separately records an Assessment of the personal-guide changes in #585/#586, but no executable receipt is available for the 3 earlier minor observations it lists. Do not count this as an independent release rerun. |
| v0.34.1 | skipped-unverified | — | — | — | migrated from #133 |
| v0.34.0 | skipped-unverified | — | — | — | migrated from #130 |
| v0.33.x | skipped-unverified | — | — | — | migrated from #129, #127 |
| v0.32.x | skipped-unverified | — | — | — | migrated from #126, #123 |
| v0.31.x | skipped-unverified | — | — | — | migrated from #117 |
| v0.30.x | skipped-unverified | — | — | — | migrated from #55, #54 |
| v0.29.25 | skipped-unverified | — | — | — | migrated from #41 |
| v0.29.x (legacy) | skipped-unverified | — | — | — | migrated from #15, #16, #18, #21, #22, #27, #32, #43, #44, #45, #52, #53 |
| v0.29.x (round-2) | **completed** | 2026-05-06 | 40 reported findings | #75 records only some statuses | [M1.6 #75](https://github.com/iwesys/IWE/issues/75) lists 6 `Fixed` (C1–C4, H2–H3) and 3 `To verify` (H1, H4–H5). The available record does not contain the full list of 40 or a receipt that confirms their closure. The current tree does not include `TESTING.md` or the audit report cited in #75. |

Receipts and scope limits for these historical entries:

- For v0.41.3, the published annotated tag points to `774b08988bbd2dfb16a023d3e1bc2e83f87fd3cf`. [Final CI](https://github.com/iwesys/IWE/actions/runs/37149861369) reports `publishable=true`, and [Release](https://github.com/iwesys/IWE/actions/runs/37150528108) passes. An independent Layer 5 reviewer checks calibration (9/9), the validator (11/11), clean installation (53/53), 792/792 hashes, and ten classes. Controls for earlier issues #1060/#1061 and #1067 pass on the exact tag. The earlier detector bypass remains open in #1006. Layer 6 updates a disposable v0.41.2 installation to v0.41.3 through the real release channel. All 792 files and four synthetic user markers retain the expected hashes, bytes, and modes. A rerun with Service manager stubs makes no changes (797 files and markers). On the shipped Projection, the #1067 test records 59 passes, versus 33 expected failures on v0.41.2. During the first update, `boundary-guard.sh` does not block calls to host-global `launchctl`. A safe red control with a stub confirms that the call reaches the boundary, but not that it changes an existing Service. Layer 6 therefore returns BLOCKED, and separate issue #1072 is open. The audit does not cover a macOS smoke test with real `launchctl`, live WSL/systemd, or a personal installation. #1071 remains open, and the Release does not receive an overall STABLE verdict.
- For v0.41.2, the audit checks the published annotated tag `77fe2f2d7d26743f1dd73c1ae0f5ee47b6f7da9b`, not the PR candidate. A new independent reviewer checks all 10 classes in the post-release Prompt, calibrates the protective wrapper (9/9), runs the validator (11/11), and runs the clean-install smoke test (53/53). Both delivery Projections match all 792 SHA hashes in the Manifest. A separate reviewer updates a disposable core installation from v0.41.1 to v0.41.2 through the real release channel: 7 files change, 1 is removed, and three synthetic user markers retain their contents, sizes, and permissions. A rerun makes no updates and verifies all 792 SHA hashes again. The earlier red controls for #1060/#1061 pass on the shipped files. The new red control for #1067 exposes a false green Scheduler/triage status after `FAILED`/`GAVE UP` in the weekly review and `dispatch completed`. A clean log also shows green, while adding `WARN` makes the defective log show red. The [Main CI receipt](https://github.com/iwesys/IWE/actions/runs/37144719175/job/111268303582) reports `publishable=true` for the exact SHA, but does not cover this path. Both layers therefore return BLOCKED. No one accepts an exception, and separate issue #1067 is open. The temporary core fixture does not run host-global launchd, a real LLM, live WSL/systemd, or a full Windows installation. The optional extractor backfill warns about a missing LaunchAgents directory in the fixture HOME. The Layer 6 reviewer previously reviews the release PR but does not write its code.
- For v0.41.1, the audit checks the published tag faccdf3c7fa1429145de4d9bd43c65ed78788b95: protective-wrapper calibration, 11/11 Integration checks, 53/53 clean-install checks, and 3/3 detector fixtures. All 791 Manifest hashes match. A disposable v0.41.0 installation updates successfully through the real release channel: 75 changes, 1 removal, and all three user markers intact. The second run reports no updates. The [CI receipt for the exact tag](https://github.com/iwesys/IWE/actions/runs/37139099577) marks the tree publishable but does not cover the findings. The red control for #1060 shows that v0.41.0 reports a white status for an error log while v0.41.1 reports green. The red control for #1061 checks for a required file in a Manifest-only installation. Neither finding has a passing candidate Fix or an exception accepted by the owner, so the verdict is BLOCKED and #1059 stays open. The final push skips the macOS job as expected, but two macOS jobs pass on the [PR tree that matches the tag](https://github.com/iwesys/IWE/actions/runs/37137661479). Only targeted CI jobs cover Windows/Git Bash. The audit does not cover WSL2 or live Linux systemd and does not provide a separate signed attestation.
- For F1 from the early v0.40.0 run, #779 adds
  `setup/detector-fixtures/detector_07/positive_quoted_literal.md`. The old
  regex misses the sample, while the current `scripts/tests/test-detectors.sh`
  passes all 3 fixtures. F2 removes links without a separate executable check.
  For F3, #1024 corrects the current descriptions; the old #748 reminder text
  remains as a historical record. F4 requires a per-file justification or
  control for `substituted`: the contract allows a file without `{{}}` if it
  must reside in the workspace. For F5, #1024 removes the false promise of a
  warn gate. No such gate exists. #845 delivers the accepted decision to remove
  `/lesson-close`. There are no separate red and green checks on record for
  that finding.
- For v0.41.0, #999 reproduces exit code 49 on the old `update.sh` and then
  runs `scripts/tests/test_issue_541_workspace_base.sh` (142 checks and 7
  mutants that fail as expected). #1000 checks `strategy-session` with
  `scripts/tests/test_issue_969_strategy_session_isolated_copy.sh`
  (3 mutants fail and the candidate passes). This does not establish
  full test coverage of the old Release. #1001 checks YAML and code, but not
  live bot delivery or deduplication. #1002–#1006 remain open, with no accepted
  exception.
- The four important findings from the external v0.41.0 run have separate
  issues: Migration path #1036, `core.fileMode=false` #1037, Python literals
  #1038, and Linux systemd #1039. #1041 fixes Migration issue #1036 in main
  and checks an old installation. #1040 fixes and closes Python path issue
  #1038 in main; the affected scripts belong to the authors and sit outside
  the user Manifest. #1042 fixes #1037 in main after reproducing the failure
  and running an end-to-end check. #1039 remains open. A new Release has yet
  to deliver these Fixes from main. None of these items has an accepted
  exception or a completed check on an installed Release in this log.
- For #559, code review in #576 confirms the v0.39.0 defect. v0.39.1 passes a
  manual check after #575. #1035 adds a regression test for `RC_STEP_SKIPPED`
  and the lesson-link count to main. No independent release rerun is on
  record.

## Overlooked finding from migrated issues

A spot check of migrated issues confirms that the adversarial audit of
2026-05-06 took place and reported 40 findings (#75), so its status here is
`completed`. However, #75 does not establish that all 40 received Fixes. It
lists six `Fixed` and three `To verify`. The current tree does not include the
full findings Registry or its executable receipts. The earlier claim that
all findings were fixed is withdrawn.

## Ongoing use

- Add one row to this table for each audited Release. The workflow issue is a
  reminder. It does not replace the result record or separate open issues for
  unresolved material findings.
- There is currently no automatic warning for a Release without a row in this
  table. The Template tree does not contain `verify-before-promote.sh`.
- Review the log quarterly. For `skipped-unverified` entries older than
  90 days, choose `run-now`, `accept-debt`, or `wontfix`.

## Related

- `.github/workflows/post-release-audit.yml` — creates the reminder issue
- `setup/integration-contract-validator.sh` and `scripts/tests/test-detectors.sh` —
  current detectors and their fixtures
- Peer-session 2026-06-01-18 (author's governance Repository) — Migration from 22 open issues

