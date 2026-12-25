# IWE Release Process

> Who bumps the Template version, when, and how. The goal is to replace a verbal agreement with clear release readiness criteria. Source: WP-347 F3, 22 May 2026.
> **Release at the Release Owner's discretion** (WP-529 F251, 10 November 2026) — see "Releasing from a candidate" below. The automatic weekly version bump (WP-5, 20 July 2026) ended on 3 November 2026.
> **Release from a release branch without freezing `main`** (WP-529 F268, 24 November 2026): tag the verified candidate, then merge into `main` after publication.

## What "release" means

By default, `update.sh` uses the `release` channel. It pins the update to the latest published GitHub Release tag. If Python is available, it also resolves the tag to a commit SHA. A commit in `main` reaches users only after the next release is published. If the script cannot identify a release, it stops (fails closed). It does not fall back to `main`. The `main` channel (`IWE_UPDATE_CHANNEL=main`) tracks the moving branch for the Template author's workflow.

The **version** in `update-manifest.json["version"]` appears as "Exocortex Updates (vX.Y.Z)" when you run `bash update.sh`. With `--check`, the script fetches the version from the remote manifest and compares it with the local version. During an update, the script also compares versions if the installed copy and the release have no common commit, as with a fork that has rewritten history. A release older than the installed version counts as a rollback and requires explicit confirmation. `--yes` does not apply it. Without `--yes`, enter `ROLLBACK` to confirm. The format is numeric `X.Y.Z`, with up to 9 digits per part, as enforced by `version_compare` in `update.sh`. If the format is invalid, the script cannot detect a rollback and stops in `--yes` mode. A version bump signals that this set of changes is stable and ready for users to install.

## Releasing from a candidate (release-candidate.yml, release.yml)

Scheduled weekly releases ended on 3 November 2026. A release includes only changes that the Release Owner selects and verifies. There is no schedule. Run every step manually (Actions → **Release Candidate** / **Release** → Run workflow).

**The main branch stays open** (WP-529 F268, Release Owner decision of 24 November 2026): `main` continues to accept changes during release verification. Tag the verified candidate on `release/vX.Y.Z` with `vX.Y.Z`. Merge the release branch PR into `main` **after** publication. For the procedure, see "Releasing without freezing the main branch" in [`method/pipeline.md` DS-iwe-releases](https://github.com/MimEcoSys/DS-iwe-releases/blob/main/method/pipeline.md).

**Prerequisite.** Before the first release under this process, the owner configures GitHub branch protection for `release/*`: require `Validate Template` (with `release-receipt`), block force pushes, and block branch deletion. Do not use the new process without this protection. The release tag points to a commit on the release branch, which needs the same protection as `main`.

1. **Cut the release branch.** The Release Owner selects a commit on `main` as the snapshot. Run the workflow with `mode=cut`, `snapshot_sha=<full SHA>`, and `release_type=patch|minor`. The workflow checks that the commit is **the current tip of `main`** and that **the previous release tag (the highest `vA.B.C`) is already in `main`**. The tag must be in `main` because the previous release PR must already be merged. Otherwise, the version and `[Unreleased]` in `main` are stale, and the workflow refuses to cut the branch. It also checks that `[Unreleased]` is not empty in the snapshot. The workflow then bumps the version, moves the notes into a new CHANGELOG section, updates the badge and manifest, creates `release/vX.Y.Z`, and immediately opens the `release/vX.Y.Z → main` PR. This step does not tag a candidate. If a branch for that version already exists, the workflow stops.
2. **Complete the entry fields and select changes.** On the release branch, the Developer adds the four handoff fields to each entry in the version section (see "Entry fields" below). The Release Owner reverts deferred changes (`git revert`) on the release branch, not in `main`. Fixes found during verification also go on the release branch. **Changes in `main` do not enter the release automatically**. They do not invalidate the candidate or its verification. If a fix already exists in `main`, the Release Owner decides whether to bring it into the release branch and add an entry to the version section, or leave it for the next release. You can also merge all of `main` into the release branch, but this requires a new candidate and a fresh pass through every verification item.
3. **Tag the candidate.** After each change to the release branch, run the workflow with `mode=next-rc` and `version=X.Y.Z`. Run it on the release branch:
   `gh workflow run release-candidate.yml --ref release/vX.Y.Z -f mode=next-rc -f version=X.Y.Z`.
   `scripts/check-release-branch-base.sh` checks that the branch tip matches the commit under verification, that the branch starts from `main`, and that it contains the previous release tag. If `main` has moved since the cut, the script reports the change but does not stop. The workflow then checks the fields on every entry in the version section (`scripts/check-changelog-fields.py`). If any field is missing, it does not create a tag. Otherwise, it tags the branch tip with `vX.Y.Z-rc.N`, starting at `rc.1`, and posts a comment on the PR. If the contents match the last candidate, the workflow stops.
   `Validate Template` runs on every push to `release/**`. A commit pushed by the cut workflow does not trigger it, so run it manually:
   `gh workflow run validate-template.yml --ref release/vX.Y.Z`.
4. **Verify the candidate.** Testers install the candidate with `IWE_UPDATE_CHANNEL=rc bash update.sh` and work through the release protocol (`releases/<X>.N/<N>/protocol.md` in [DS-iwe-releases](https://github.com/MimEcoSys/DS-iwe-releases)). The Release Owner decides which items block the release. The candidate also undergoes **independent red-team testing** with the `iwe-platform-redteam` Skill (Evgeny Seliverstov's method). The reviewer must not be the author of the release code. Before publication, record the Skill verdict (GO / CAUTION / BLOCKED, or `cannot_verify` if verification does not pass) **outside the release branch tree**. Record it in a PR comment and in the `red_team` field of the check record under `releases/<X>.N/<N>/tests/rc.<K>/` in DS-iwe-releases. Include the candidate tag. Writing to `docs/developer/release-audit-log.md` changes the branch tree, so the release would no longer use the verified candidate. Add the verdict to the audit log in a separate PR to `main` **after** publication. If the verdict is BLOCKED, do not release. Address a significant finding with a fix on the release branch and a new candidate, or with a caveat that the Release Owner accepts. Each verdict applies to one candidate. A new `rc` requires a new verdict.
5. **Publish, then merge.** For the latest `rc` tag, the Release Owner checks that the check record in `tests/rc.<K>/` contains a `red_team` verdict for that candidate's tree (`python3 tools/check_decisions.py --require-final --rc-tree <tree from the latest tag comment>` in DS-iwe-releases), then runs the release workflow:

   ```bash
   gh workflow run release.yml --ref main -f version=X.Y.Z
   ```

   `release.yml` tags **the latest candidate commit** `vX.Y.Z-rc.N` on `release/vX.Y.Z` with `vX.Y.Z`. It creates a GitHub Release using the CHANGELOG version section from that commit. The workflow stops if there is no candidate for the version (WP-529 F240: urgent releases also go through `next-rc`); the branch tip is not the latest candidate (the branch has unverified commits); the specified `sha` is not the latest candidate; the tree or manifest version does not match the candidate; or `Validate Template` has not passed on the candidate commit. The check must run on a push to `release/vX.Y.Z` or through a manual run on that branch. A PR check does not count because it checks the merge with `main`, not the candidate.

   Only the highest version across all release tags receives the "Latest" label, which `update.sh` reads on the `release` channel. For `X.Y.0`, the workflow immediately creates an audit reminder (`post-release-audit.yml`). It builds the release page text before tagging, using `.github/scripts/release-body.sh` on the candidate. This prevents oversized release notes from leaving a tag without a page. If the tag exists without a page anyway, as with 0.43.0, rerun with the same version to create only the page. This works only if the tag points to the latest candidate.

   **On the same day**, merge the PR from step 1. It brings the version number, the CHANGELOG version section and its entry fields, release branch fixes, and reverts of deferred changes into `main`. Released entries leave `[Unreleased]`. Restore deferred changes to `main` separately (item 17a of the DS-iwe-releases checklist). A PR created with `GITHUB_TOKEN` needs approval before its checks can run. The owner selects **Approve workflows to run** and waits for `Validate Template` to pass with `release-receipt`. The Developer resolves conflicts with `main` in this PR and preserves both the changes in `main` and the release branch fixes.

   **Git moves entries merged into `main` after the cut under `## [X.Y.Z]` without reporting a conflict**. This happens because the release branch puts the version heading directly below `[Unreleased]`, above those entries. The `release-merge-back` job in Changelog Gate (`scripts/check-release-merge-back.py`) compares the merged `[X.Y.Z]` section with the section at `vX.Y.Z` (or the latest `rc` before the release tag exists). It also rejects any "pending markup" placeholder outside `[Unreleased]`. If the check fails, it lists the extra entries. Merge `main` into the release branch, move those entries back to `[Unreleased]`, and push the branch. Merge the PR only after the check passes. The next cut stops until this PR is merged.

   The subscriber announcement (`notify-update.yml`) reads the CHANGELOG version section at the release tag and does not wait for the merge. A scheduled run sends only a draft to the Release Owner. To notify subscribers, run the workflow manually with `dry_run` cleared. Set `notice_path` to the approved text and `version` to the release version.

**Not yet supported:** a patch release on an older line after a newer release, for example, `0.42.3` after `0.43.0`. `release.yml` does not mark it as "Latest", but `cut` only starts from the tip of `main`. The cut prerequisites and the CHANGELOG section assume a single release line. Do not publish these releases until the process supports them.

### Entry tag

Use a Git trailer in the commit body to assign an entry one of the tags `security`/
`migration`/`behavior`/`optional`: `Changelog-Tag: <tag>`. **The trailer must be in the last uninterrupted block of `key: value` lines at the very end of the message**. This is how Git parses trailers. If another paragraph follows it, for example, one starting with `Refs:`, Git does not recognize the trailer and the commit remains untagged:
```
fix(area): short description

Commit body with an explanation.

Changelog-Tag: security
Refs: WP-NNN
```
An untagged entry means "unclassified", not "safe".

These rules were in the CHANGELOG.md header. The header now lists the tags and links here.

### Urgent security fix

A regular `[security]` entry does not trigger an immediate subscriber notification. The release announcement lists the number of security fixes. After a merge into `main`, a separate urgent notification goes out only for an entry that starts with `- [security] [act-now] (#PR number) `. The PR check fails if the number is missing from that position. Add this tag manually and only when the recipient needs to act before the release. The entry itself states what to do. Editing an entry that already triggered a notification does not send it again if the PR number stays the same (WP-529).

### Entry fields (Developer → Release Owner handoff, WP-529 F252)

A CHANGELOG entry is ready for release only if it has three sub-items with four fields:

```
- [behavior] What the user gets (WP-529 F252, #1510).
  - Goal: 77 · Outcome: Ts77-03
  - How to verify: bash scripts/tests/test_check_changelog_fields.py
  - How to roll back: git revert of the merge for #1510
```

"Goal" is a Need number, or several comma-separated numbers. "Outcome" is an outcome code `TsNN-NN` or `internal — <reason>`. Changelog Gate requires these fields on entries that a PR adds to `main`. Add the fields to older entries on the release branch. To check locally, run `python3 scripts/check-changelog-fields.py [--section X.Y.Z]`. The subscriber announcement omits these fields (`scripts/release-notice-build.py`).

`scripts/tag-release-candidate.sh` tags the candidate. It determines the number from the tags on the server. If concurrent runs race, it retries with a new number. `scripts/tests/test_tag_release_candidate.sh` tests this behavior.

For a sensitive patch release involving the updater, security, or agent behavior, the author manually runs `post-release-audit.yml` with the published version. The workflow creates automatic reminders only for `X.Y.0` versions.

### The candidate passes verification, but there is no release tag

1. Check the `release.yml` run log. The failing step reports the reason.
2. If the branch tip is not the latest candidate, tag a new candidate (`next-rc`) and verify it again, or remove the unverified commits from the branch.
3. If `Validate Template` has not passed on the candidate commit, run `gh workflow run validate-template.yml --ref release/vX.Y.Z`, wait for it to pass, and rerun `gh workflow run release.yml --ref main -f version=X.Y.Z`.
4. If `vX.Y.Z` already exists but there is no GitHub Release, this workflow does not restore it: its step skips existing tags. Create the release manually (`gh release create vX.Y.Z --verify-tag --notes-file …`). Mark it as "Latest" only if it is the highest version.

---

## Version bump readiness criteria

Meet every criterion:

- [ ] CI passes (`Validate Template` + all jobs)
- [ ] No open hotfix branches (`git branch --list 'hotfix/*'` returns nothing)
- [ ] CHANGELOG.md is up to date: `[Unreleased]` is not empty and has no "TODO" lines
- [ ] `update-manifest.json["files"]` lists all new files
  (`git ls-files | python3 scripts/check-manifest-coverage.py update-manifest.json`)
- [ ] `deprecated_files` follows the rule (see "`deprecated_files` convention" below)
- [ ] There are ≤5 fix commits since the last bump (if >5, review instability as described in "Stability metric")

---

## Stability metric

The number of fix commits since the last version bump is a proxy for codebase stability. A count of ≤5 means the accumulated instability is not critical and the release can proceed without additional Review. If the count exceeds 5, assess the risks explicitly.

```bash
# Count fix commits since the last version bump
# Path A — tags exist (normal path):
LAST_TAG=$(git tag --list 'v*' --sort=-v:refname | head -1)
if [ -n "$LAST_TAG" ]; then
  COUNT=$(git log "$LAST_TAG"..HEAD --oneline | grep -cE '^[a-f0-9]+ (fix|hotfix)(\(|: )' || true)
else
  # Path B — no tags (legacy; remove two releases after tags are restored):
  LAST_MANIFEST_BUMP=$(git log -2 --format=%H -- update-manifest.json | sed -n '2p')
  if [ -z "$LAST_MANIFEST_BUMP" ]; then
    echo "ℹ️  No previous manifest bump — skipping the fix-count check (first release)"
    exit 0
  fi
  COUNT=$(git log "$LAST_MANIFEST_BUMP"..HEAD --oneline | grep -cE '^[a-f0-9]+ (fix|hotfix)(\(|: )' || true)
fi
echo "Fix commits: $COUNT"
if [ "$COUNT" -gt 5 ]; then
  echo "⚠️  >5 fixes — review instability before bumping the version"
  exit 1
fi
```

> Remove fallback path B two releases after normal tagging resumes.

## Manual release steps

For `patch` or `minor`, use Release Candidate and follow "Releasing from a candidate" above.

For `major`, or when automated PR preparation does not fit:

1. Start from the current `origin/main` on a separate `release/vX.Y.Z` branch. Check the readiness criteria above and set the version explicitly.
2. Update `update-manifest.json["version"]`. Move the `[Unreleased]` entries into `[X.Y.Z]` with `scripts/changelog-flush.sh --version X.Y.Z`. Sync the badge (`scripts/sync-version-badge.sh --fix`) and rebuild the manifest (`generate-manifest.sh`).
3. Push the branch and open the `release/vX.Y.Z → main` PR. Then follow steps 3–5 in "Releasing from a candidate": create the candidate with `next-rc`, verify it, publish from the release branch with `release.yml`, and merge the PR after publication (WP-529 F268).

---

## Release owner

The Template author owns the release (`author_mode: true` in `params.yaml`). The release is a synchronous step. Do not delegate it to agents without explicit permission. Release as changes accumulate, roughly once a week when there are significant changes.

Release signal: ≥1 Feature or ≥3 Fixes in `[Unreleased]`.

---

## `deprecated_files` convention

An entry in `deprecated_files` means **the file is already gone from the repository or no longer in use**. It does NOT mean "planned for removal" or "migration coming soon".

**Rule:**

1. When you remove a file from the repository, add it to `deprecated_files` in the same commit.
2. Manually check that no script or Hook in the repository refers to that path:
   ```bash
   grep -r "path/to/deprecated-file" . --include="*.sh" --include="*.md" --include="*.json"
   ```
   Detector 10 in `integration-contract-validator.sh` catches references under `roles/strategist/prompts/`, but only for that subset of files. Check all other deprecated files manually.
3. Do not use `deprecated_files` as a TODO tracker for planned removals. After `update.sh` runs, the user does not receive a replacement file, and the old file is already out of distribution.

**Why this matters:** If `deprecated_files` lists a file that a runner still uses, the runner fails with "file not found" after `update.sh` runs. See `af3b15c`, Strategist roles, 22 May 2026.

---

## Checklist for adding a file to FMT

Each time you run `git add <new-file>`, check the following:

1. Add the file to `update-manifest.json["files"]` so users receive it.
   CI check: `git ls-files | python3 scripts/check-manifest-coverage.py update-manifest.json`.
2. If the file is intentionally not part of distribution, add it to `excluded_paths` or put it in an excluded directory (`.github/`, `setup/`, `seed/`, `extensions/`, `templates/`).
3. For a `.sh` script, run `bash scripts/validate-fmt-scripts.sh scripts/` to check for hardcoded values and unsafe arithmetic under `set -e`.

---

## Full Git mirrors of the Template with their own CI are NOT supported (issue #850)

A full `git clone` or fork of this repository, rather than an installation through `setup.sh` and `update.sh`, receives `.github/workflows/*`, including `validate-template.yml`, and **all** repository contents at the time of cloning. This includes files in `excluded_paths`, such as `scripts/tests/smoke-test-fresh-install.sh`. These files support development and CI in the canonical repository. They are not part of distribution.

If you update such a mirror with `update.sh --yes` instead of using `git pull` from upstream, `update.sh` keeps only the files in `files` and the delegated directories current. It does not update any of the cloned `excluded_paths` files. Workflows that reference tests in `excluded_paths` still run on `push` in the mirror (`validate-template.yml` calls `smoke-test-fresh-install.sh`). Over time, an up-to-date workflow can run against a stale test copy. A failure in this setup does not mean distribution is broken.

**This configuration is not supported.** Do not rely on `validate-template.yml` results from this mirror. Compare them with a run in the canonical repository (`iwesys/IWE`) at the same commit or version before treating the difference as a defect.

---

## Related files

| File | Purpose |
|------|---------|
| `update-manifest.json` | List of distributed files + version |
| `CHANGELOG.md` | Changelog in Keep a Changelog format |
| `scripts/check-manifest-coverage.py` | CI check for manifest coverage (B2) |
| `scripts/validate-fmt-scripts.sh` | Checks for hardcoded values and unsafe arithmetic under `set -e` (B8) |
| `setup/integration-contract-validator.sh` | Spec-to-state validator (including Detector 10) |
| `docs/developer/SCRIPT-PROMOTION.md` | L3→L1 script promotion process |

