# IWE Release Process

> Who bumps the template version, when, and how. The goal is a clear release readiness criterion instead of a verbal agreement. Source: WP-347 Phase 3, 22 May 2026.
> **The Release Owner decides when to release** (WP-529 Phase 251, 10 November 2026). See “Release through a candidate” below. The weekly automatic bump (WP-5, 20 July 2026) ends on 3 November 2026.
> **Release from a release branch without freezing `main`** (WP-529 Phase 268, 24 November 2026): tag the verified candidate and merge into `main` after the release goes out.

## What “release” means

By default, `update.sh` uses the `release` channel. It pins the update to the latest published GitHub Release by tag. If Python is available, it also resolves the tag to a commit SHA. A commit in `main` reaches users only after the next release goes out. If `update.sh` cannot determine the release, it stops the update (fails closed). It does not fall back to `main`. The `main` channel (`IWE_UPDATE_CHANNEL=main`) tracks the moving branch for the author's workflow.

**The version** in `update-manifest.json["version"]` appears as “Exocortex updates (vX.Y.Z)” when you run `bash update.sh`. With `--check`, the script downloads the version from the remote manifest and compares it with the local version. During an update, it also compares versions if the installed copy and the release have no commit in common, as in a fork with rewritten history. A release older than the installed version counts as a rollback and requires explicit confirmation. `--yes` does not apply it. Without `--yes`, enter `ROLLBACK` to confirm. The `version_compare` function in `update.sh` accepts only the numeric format `X.Y.Z`, with up to 9 digits per part. Otherwise, the script cannot determine whether the update is a rollback, and `--yes` stops. A version bump signals that this set of changes is stable and ready for users to install.

## Release through a candidate (release-candidate.yml, release.yml)

The scheduled weekly release ends on 3 November 2026. A release includes only changes that the Release Owner selects and verifies. There is no schedule. Start every step manually (Actions → **Release Candidate** / **Release** → Run workflow).

**The main branch stays open** (WP-529 Phase 268, Release Owner decision, 24 November 2026). `main` accepts changes while release verification is in progress. Tag the verified candidate on `release/vX.Y.Z` with `vX.Y.Z` and merge the “release branch → `main`” pull request **after** the release goes out. For the manual procedure, see “Release without freezing the main branch” in [`method/pipeline.md` DS-iwe-releases](https://github.com/MimEcoSys/DS-iwe-releases/blob/main/method/pipeline.md).

**Prerequisite.** Before the first release under this process, the owner sets up GitHub branch protection for `release/*`: require `Validate Template` (with `release-receipt`) and prohibit force pushes and deletion. Do not use the new process without this protection. The release tag points to a commit on the release branch, so that branch needs the same protection as `main`.

1. **Cut the release branch.** The Release Owner names a commit on the main branch as the snapshot. Run with `mode=cut`, `snapshot_sha=<full SHA>`, and `release_type=patch|minor`. The workflow checks that the snapshot is **the current tip of `main`**, that **the previous release tag (the highest `vA.B.C`) is already in `main`**, and that `[Unreleased]` is not empty on the snapshot. If the previous release pull request is not yet merged, the version and `[Unreleased]` in `main` are stale, and the cut fails. The workflow then bumps the version, moves the notes into a new CHANGELOG section, updates the badge and manifest, creates `release/vX.Y.Z`, and immediately opens a PR from `release/vX.Y.Z → main`. This step does not tag a candidate. If a branch for that version already exists, the cut fails.
2. **Fill in fields and select changes.** On the release branch, the developer adds the four handoff fields to every entry in the version section (see “Entry fields” below). The Release Owner uses `git revert` to remove deferred changes on the release branch, not on `main`. Fixes found during verification also go on the release branch. **Changes on `main` do not enter the release automatically.** They do not reset the candidate or its verification. If a fix is already in `main`, the Release Owner decides whether to bring it onto the release branch with an entry in the version section or leave it for the next release. You can also merge all of `main` into the release branch, but that creates a new candidate and requires rerunning every verification item.
3. **Tag the candidate.** After each change to the release branch, run with `mode=next-rc` and `version=X.Y.Z`. Run the workflow on the release branch:
   `gh workflow run release-candidate.yml --ref release/vX.Y.Z -f mode=next-rc -f version=X.Y.Z`.
   `scripts/check-release-branch-base.sh` checks that the branch tip is the one it checked, that the branch was cut from `main`, and that it contains the previous release tag. If `main` moves after the cut, the script reports the change but does not fail. `scripts/check-changelog-fields.py` then checks every entry in the version section. If any entry lacks a required field, the workflow does not tag the candidate. Otherwise, it tags the branch tip with `vX.Y.Z-rc.N` (starting with `rc.1`) and comments on the PR. If the content matches the latest candidate, the workflow refuses to create another one. `Validate Template` runs on every push to `release/**`. A push made by the cut workflow does not trigger the check automatically. In that case, run `gh workflow run validate-template.yml --ref release/vX.Y.Z`.
4. **Verification.** Testers install the candidate with `IWE_UPDATE_CHANNEL=rc bash update.sh` and work through the release protocol items (`releases/<X>.N/<N>/protocol.md` in [DS-iwe-releases](https://github.com/MimEcoSys/DS-iwe-releases)). The Release Owner decides which items block the release. The candidate also undergoes an **independent red-team review** using the `iwe-platform-redteam` Skill (Evgeny Seliverstov's method). The reviewer does not author the release code. Before release, record the Skill verdict (GO / CAUTION / BLOCKED, or `cannot_verify` if verification does not pass) **outside the release branch tree**: in a PR comment and in the `red_team` field of the results file under `releases/<X>.N/<N>/tests/rc.<K>/` in DS-iwe-releases. Include the candidate tag. Writing to `docs/developer/release-audit-log.md` changes the branch tree, so the release would no longer match the verified candidate. Add the verdict to the audit log in a separate PR to `main` **after** the release goes out. If the verdict is BLOCKED, do not release. Address a significant finding with a fix on the release branch and a new candidate, or with a caveat that the Release Owner accepts. A verdict applies to one candidate. A new `rc` requires a new verdict.
5. **Release, then merge.** The Release Owner checks that the results file in `tests/rc.<K>/` records a `red_team` verdict for the tree of the latest `rc` tag. Run `python3 tools/check_decisions.py --require-final --rc-tree <tree from the latest tag comment>` in DS-iwe-releases. Then start the release:

   ```bash
   gh workflow run release.yml --ref main -f version=X.Y.Z
   ```

   `release.yml` tags the **latest candidate commit** `vX.Y.Z-rc.N` on `release/vX.Y.Z` with `vX.Y.Z`. It then creates a GitHub Release using the version section from the CHANGELOG at that commit. The release stops if any of these conditions apply: the version has no candidate (WP-529 Phase 240: urgent releases also go through `next-rc`); the branch tip is not the latest candidate, so the branch contains unverified commits; the specified `sha` is not the latest candidate; the tree or manifest version does not match the candidate; or the candidate commit has no successful `Validate Template` run. That run must come from a push or a manual run on `release/vX.Y.Z`. A PR check does not count because it tests the merge with `main`, not the candidate.
   Only the highest version across all release tags receives the “latest release” label, which `update.sh` reads on the `release` channel. For `X.Y.0`, `post-release-audit.yml` creates an audit reminder immediately. The workflow builds the release page text before tagging by running `.github/scripts/release-body.sh` on the candidate. This prevents overlong text from leaving a tag without a page. If the tag exists but the page does not, as with 0.43.0, rerunning the workflow for the same version creates only the page, and only if the tag points to the latest candidate.
   Merge the PR from step 1 **on the same day**. It brings the version number, the CHANGELOG version section, the entry fields, the release branch fixes, and the reverts of deferred changes into `main`. Released entries leave `[Unreleased]`. Restore deferred changes in `main` separately (item 17a of the DS-iwe-releases checklist). A PR created with `GITHUB_TOKEN` needs approval to run checks. The owner selects **Approve workflows to run** and waits for `Validate Template` with `release-receipt` to pass. The developer resolves conflicts with `main` in this PR without losing either the changes on `main` or the fixes on the release branch.
   **Git moves entries merged into `main` after the cut under `## [X.Y.Z]` without a conflict.** On the release branch, the version heading sits immediately below `[Unreleased]`, and these entries land below the version heading. The `release-merge-back` job in Changelog Gate (`scripts/check-release-merge-back.py`) compares the merged `[X.Y.Z]` section with the section at tag `vX.Y.Z` (or at the latest `rc` before the release tag exists). It also rejects the “awaiting markup” placeholder outside `[Unreleased]`. If the check fails, it lists the extra entries. Merge `main` into the release branch, move the entries back to `[Unreleased]`, and push the branch. Merge the PR only after the check passes. Until the PR merges, the next cut fails. The subscriber announcement (`notify-update.yml`) reads the version section from the CHANGELOG at the release tag and does not wait for the merge.

**Not yet supported:** a patch release for an older branch after a newer release, such as `0.42.3` after `0.43.0`. `release.yml` does not mark the older version as “latest,” but `cut` works only from the tip of `main`. The cut criteria and CHANGELOG section assume a single release line. Do not make these releases until the process supports them.

### Entry tag

An entry receives a `security`/
`migration`/`behavior`/`optional` tag through a Git trailer in the commit message body:
`Changelog-Tag: <tag>`. **The trailer must be in the final contiguous block of `key: value` lines at the very end of the message.** This is how Git parses trailers. If a separate paragraph follows it, for example one beginning with `Refs:`, Git does not recognize the trailer, and the commit remains untagged:
```
fix(area): short description

Commit body with an explanation.

Changelog-Tag: security
Refs: WP-NNN
```
No tag means “unclassified,” not “safe.”

These rules come from the CHANGELOG.md header. The header now lists the tags and links here.

### Urgent security fix

Subscribers do not receive an ordinary `[security]` entry immediately. The release announcement lists the number of security fixes. A separate urgent message goes out after the merge into `main` only for an entry that starts with `- [security] [act-now] (#PR-number) `. Without a number in that position, the PR check fails. Add the tag manually and only if the recipient needs to act before the release. State what to do in the entry itself. Editing an entry already sent does not trigger another message if the PR number stays the same (WP-529).

### Entry fields (developer → Release Owner handoff, WP-529 Phase 252)

A CHANGELOG entry is ready for release handoff only if it has three subitems with four fields:

```
- [behavior] What the user gets (WP-529 Phase 252, #1510).
  - Goal: 77 · Outcome: G77-03
  - How to verify: bash scripts/tests/test_check_changelog_fields.py
  - How to roll back: git revert the merge of #1510
```

“Goal” is a Need number, or several numbers separated by commas. “Outcome” is an outcome code in the form `GNN-NN` or `internal — <reason>`. Changelog Gate requires these fields on entries that a PR adds to `main`. Add the fields to older entries on the release branch. To check locally, run `python3 scripts/check-changelog-fields.py [--section X.Y.Z]`. The announcement builder (`scripts/release-notice-build.py`) leaves these fields out of user announcements.

`scripts/tag-release-candidate.sh` tags the candidate. It derives the candidate number from remote tags and retries with a new number if concurrent runs race. The test is `scripts/tests/test_tag_release_candidate.sh`.

For a sensitive patch release that affects the updater, security, or agent behavior, the author manually runs `post-release-audit.yml` with the published version. The automatic reminder applies only to `X.Y.0` versions.

### The candidate passes verification, but there is no release tag

1. Check the `release.yml` run log. The failing step gives the reason.
2. If the branch tip is not the latest candidate, tag a new candidate (`next-rc`) and verify it again, or remove the unverified commits from the branch.
3. If the candidate commit has no successful `Validate Template` run, run `gh workflow run validate-template.yml --ref release/vX.Y.Z`, wait for it to pass, and rerun `gh workflow run release.yml --ref main -f version=X.Y.Z`.
4. If the `vX.Y.Z` tag exists but the GitHub Release does not, this workflow does not restore the release because its step skips an existing tag. Create the Release manually (`gh release create vX.Y.Z --verify-tag --notes-file …`). Mark it “latest” only if it is the highest version.

---

## Version bump readiness criteria

All items must pass:

- [ ] CI passes (`Validate Template` and all jobs)
- [ ] No open hotfix branches (`git branch --list 'hotfix/*'` returns nothing)
- [ ] CHANGELOG.md is complete: `[Unreleased]` is not empty and has no “TODO” lines
- [ ] `update-manifest.json["files"]` includes all new files
  (`git ls-files | python3 scripts/check-manifest-coverage.py update-manifest.json`)
- [ ] `deprecated_files` follows the rule in “`deprecated_files` convention” below
- [ ] There are ≤5 fix commits since the last bump (if >5, review instability as described in “Stability metric”)

---

## Stability metric

Use the number of fix commits since the last version bump as a proxy for codebase stability. At ≤5, the accumulated instability is not critical, and the release can proceed without an additional review. Above 5, explicitly assess the risks.

```bash
# Count fix commits since the last version bump
# Branch A: tags exist (normal path):
LAST_TAG=$(git tag --list 'v*' --sort=-v:refname | head -1)
if [ -n "$LAST_TAG" ]; then
  COUNT=$(git log "$LAST_TAG"..HEAD --oneline | grep -cE '^[a-f0-9]+ (fix|hotfix)(\(|: )' || true)
else
  # Branch B: no tags (legacy, remove two releases after tag use resumes):
  LAST_MANIFEST_BUMP=$(git log -2 --format=%H -- update-manifest.json | sed -n '2p')
  if [ -z "$LAST_MANIFEST_BUMP" ]; then
    echo "ℹ️  No previous manifest bump. Skip the fix metric check for the first release."
    exit 0
  fi
  COUNT=$(git log "$LAST_MANIFEST_BUMP"..HEAD --oneline | grep -cE '^[a-f0-9]+ (fix|hotfix)(\(|: )' || true)
fi
echo "Fix commits: $COUNT"
if [ "$COUNT" -gt 5 ]; then
  echo "⚠️  More than 5 fixes. Review instability before bumping the version."
  exit 1
fi
```

> Remove fallback branch B two releases after normal tag use resumes.

## Manual release steps

For `patch` or `minor`, use Release Candidate and follow the steps in “Release through a candidate” above.

For `major`, or when automatic PR creation does not fit:

1. Start from the current `origin/main` on a separate `release/vX.Y.Z` branch. Check the readiness criteria above and set the version explicitly.
2. Update `update-manifest.json["version"]`. Move the entries from `[Unreleased]` to `[X.Y.Z]` with `scripts/changelog-flush.sh --version X.Y.Z`, sync the badge with `scripts/sync-version-badge.sh --fix`, and rebuild the manifest with `generate-manifest.sh`.
3. Push the branch, open the PR from `release/vX.Y.Z → main`, and follow steps 3–5 in “Release through a candidate”: tag the candidate with `next-rc`, verify it, release from the release branch with `release.yml`, and merge the PR after the release goes out (WP-529 Phase 268).

---

## Release Owner

The template author owns the release (`author_mode: true` in `params.yaml`). Releasing is a synchronous step. Do not delegate it to agents without explicit permission. Release as changes accumulate, roughly once a week if there are significant changes.

Release signal: at least 1 Feature or at least 3 Fixes in `[Unreleased]`.

---

## `deprecated_files` convention

An entry in `deprecated_files` means **the file is already removed from the repository or no longer in use**. It does NOT mean “we plan to delete it” or “we will migrate it soon.”

**Rule:**

1. When you delete a file from the repository, add it to `deprecated_files` in the same commit.
2. Manually check that no script or hook in the repository refers to the path:
   ```bash
   grep -r "path/to/deprecated-file" . --include="*.sh" --include="*.md" --include="*.json"
   ```
   Detector 10 in `integration-contract-validator.sh` catches this case for `roles/strategist/prompts/`, but only for that subset of files. Check all other deprecated files manually.
3. Do not use `deprecated_files` as a TODO tracker for files you plan to remove. After `update.sh` runs, the user does not receive the new file, and the old file is already out of delivery.

**Why this matters:** if `deprecated_files` lists a file the runner still uses, the runner fails with “file not found” after `update.sh` runs (precedent: `af3b15c`, strategist roles, 22 May 2026).

---

## Checklist for adding a new file to FMT

For every `git add <new-file>`, check the following:

1. Add the file to `update-manifest.json["files"]`. Otherwise, users do not receive it. CI check: `git ls-files | python3 scripts/check-manifest-coverage.py update-manifest.json`.
2. If the file is intentionally NOT for delivery, add it to `excluded_paths` or place it in an excluded directory (`.github/`, `setup/`, `seed/`, `extensions/`, `templates/`).
3. For a `.sh` script, run `bash scripts/validate-fmt-scripts.sh scripts/` to check for hardcoded values and unsafe arithmetic under `set -e`.

---

## A full Git mirror of the template with its own CI is NOT supported (issue #850)

A full `git clone` or fork of this repository, rather than an installation through `setup.sh` and `update.sh`, gets `.github/workflows/*`, including `validate-template.yml`, and ALL repository content at the time of cloning. This includes files in `excluded_paths`, such as `scripts/tests/smoke-test-fresh-install.sh`, that serve internal development and CI in the canonical repository and are not part of delivery.

If the mirror then updates through `update.sh --yes` rather than `git pull` from upstream, `update.sh` keeps only the files listed in `files` and the delegated directories up to date. It never updates the cloned `excluded_paths` files. Workflows that refer to tests in `excluded_paths` still run on `push` in the mirror. For example, `validate-template.yml` calls `smoke-test-fresh-install.sh`. Over time, the current workflow runs against a stale copy of the test. A failure in this scenario does not mean delivery is broken.

**This configuration is not supported.** Do not rely on `validate-template.yml` results in such a mirror. Compare them with a run in the canonical repository (`iwesys/IWE`) at the same commit or version before treating the difference as a defect.

---

## Related files

| File | Purpose |
|------|---------|
| `update-manifest.json` | List of files to deliver and the version |
| `CHANGELOG.md` | Changelog in Keep a Changelog format |
| `scripts/check-manifest-coverage.py` | CI check for manifest coverage (B2) |
| `scripts/validate-fmt-scripts.sh` | Checks for hardcoded values and unsafe arithmetic under `set -e` (B8) |
| `setup/integration-contract-validator.sh` | Checks the spec against the actual state (includes Detector 10) |
| `docs/developer/SCRIPT-PROMOTION.md` | L3→L1 script promotion process |

