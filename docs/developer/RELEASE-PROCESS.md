# IWE Release Process

> Who bumps the template version, when, and how. The goal is to define clear release readiness criteria instead of relying on a verbal agreement.
> **The Release Owner decides when to release** (10 November 2026). See “Releasing through a candidate” below. The weekly automatic version bump was canceled on 3 November 2026.
> **Release from a release branch without freezing `main`** (24 November 2026): tag the verified candidate and merge back into `main` after publication.

## What a release means

By default, `update.sh` uses the `release` channel. It pins the update to the latest published GitHub Release by tag. If Python is available, it also resolves the tag to a commit SHA. A commit on `main` reaches users only after the next release is published. If the updater cannot identify a release, it stops (fails closed). It does not fall back to `main`. The `main` channel (`IWE_UPDATE_CHANNEL=main`) follows the moving branch for the template author's workflow.

**The version** in `update-manifest.json["version"]` appears as “Exocortex updates (vX.Y.Z)” when you run `bash update.sh`. With `--check`, the updater fetches the remote manifest version and compares it with the local version. It also compares versions during an update if the installed copy and the release have no common commit, as can happen with a fork whose history has been rewritten. An older release counts as a rollback and requires explicit confirmation. `--yes` does not apply it. Without `--yes`, enter `ROLLBACK` to confirm. The format is `X.Y.Z`, with up to nine digits per component and no other characters. The `version_compare` function in `update.sh` enforces this format. If the format is invalid, the updater cannot detect a rollback, so `--yes` stops. A version bump signals that the changes are stable and ready to install.

## Releasing through a candidate (release-candidate.yml, release.yml)

The scheduled weekly release was canceled on 3 November 2026. A release includes only what the Release Owner selects and verifies. There is no schedule. Start each step manually (Actions → **Release Candidate** / **Release** → Run workflow).

**The main branch stays open.** The Release Owner decided this on 24 November 2026. `main` continues to accept changes while the release is under review. The release tag `vX.Y.Z` goes on the verified candidate on `release/vX.Y.Z`. Merge the release branch into `main` **after** publication. For the manual procedure, see “Releasing without freezing the main branch” in [`method/pipeline.md` in DS-iwe-releases](https://github.com/MimEcoSys/DS-iwe-releases/blob/main/method/pipeline.md).

**Prerequisite.** Before the first release under this process, the owner sets up GitHub branch protection for `release/*`: require `Validate Template` with `release-receipt`, and block force pushes and branch deletion. Do not use the new process without this protection. The release tag points to a commit on the release branch, so that branch needs the same protection as `main`.

1. **Cut the release branch.** The Release Owner selects a commit on the main branch as the snapshot. Run the workflow with `mode=cut`, `snapshot_sha=<full SHA>`, and `release_type=patch|minor`. The workflow checks that the commit is **the current tip of `main`**, that **the previous release tag (the highest `vA.B.C`) is already in `main`**, and that `[Unreleased]` is not empty in the snapshot. If the previous release PR has not merged, the version and `[Unreleased]` on `main` are out of date, and the workflow refuses to cut the branch. The workflow then bumps the version, moves the notes into a new CHANGELOG section, updates the badge and manifest, creates `release/vX.Y.Z`, and immediately opens a PR from `release/vX.Y.Z` to `main`. This step does not tag a candidate. If the branch already exists, the workflow stops.
2. **Fill in fields and select changes.** On the release branch, the Developer adds the four handoff fields to every entry in the version section (see “Entry fields” below). The Release Owner uses `git revert` to remove deferred changes on the release branch, not on `main`. Fixes found during verification also go on the release branch. **Changes on `main` do not enter the release automatically.** They do not invalidate the candidate or its verification. If a fix already exists on `main`, the Release Owner decides whether to bring it into the release branch, with an entry in the version section, or leave it for the next release. Merging all of `main` into the release branch is also allowed, but it creates a new candidate and requires repeating every verification check.
3. **Tag the candidate.** After each change to the release branch, run with `mode=next-rc` and `version=X.Y.Z`. Run the workflow on the release branch:
   `gh workflow run release-candidate.yml --ref release/vX.Y.Z -f mode=next-rc -f version=X.Y.Z`.
   `scripts/check-release-branch-base.sh` checks that the branch tip is the one it checked, that the branch was cut from `main`, and that it contains the previous release tag. If `main` has moved since the cut, the script reports it without stopping. Next, `scripts/check-changelog-fields.py` checks the fields in every entry in the version section. If any entry lacks a required field, the workflow does not tag the candidate. Otherwise, it tags the branch tip `vX.Y.Z-rc.N` (starting with `rc.1`) and posts a comment on the PR. If the content matches the latest candidate, the workflow stops. `Validate Template` runs on every push to `release/**`. A commit pushed by the cut workflow does not trigger validation automatically. In that case, run `gh workflow run validate-template.yml --ref release/vX.Y.Z`.
4. **Verify the candidate.** Testers install the candidate with `IWE_UPDATE_CHANNEL=rc bash update.sh` and work through the release protocol checklist (`releases/<X>.N/<N>/protocol.md` in [DS-iwe-releases](https://github.com/MimEcoSys/DS-iwe-releases)). The Release Owner decides which checklist items block the release. The candidate also needs an **independent red-team review** using the `iwe-platform-redteam` skill. The reviewer must not have authored the release code. Before release, record the verdict, GO / CAUTION / BLOCKED (or `cannot_verify`, which does not count as a pass), **outside the release branch tree**. Post it as a PR comment and record it in the `red_team` field of the results file in `releases/<X>.N/<N>/tests/rc.<K>/` in DS-iwe-releases, with the corresponding candidate tag. Writing to `docs/developer/release-audit-log.md` changes the branch tree, so the release would no longer match the verified candidate. Add the verdict to the log through a separate PR to `main` **after** publication. Do not release with a BLOCKED verdict. Resolve a significant finding by fixing it on the release branch and creating a new candidate, or by documenting a caveat that the Release Owner accepts. A verdict applies to one candidate only. Each new `rc` needs a new verdict.
5. **Release, then merge.** The Release Owner confirms that the results file under `tests/rc.<K>/` records a `red_team` verdict for the tree of the latest `rc` tag. Run `python3 tools/check_decisions.py --require-final --rc-tree <tree from the latest tag comment>` in DS-iwe-releases, then start the release:

   ```bash
   gh workflow run release.yml --ref main -f version=X.Y.Z
   ```

   `release.yml` tags the **latest candidate commit** `vX.Y.Z-rc.N` on `release/vX.Y.Z` as `vX.Y.Z`. It creates a GitHub Release using the CHANGELOG version section from that commit. The workflow stops if no candidate exists for the version (urgent releases also go through `next-rc`), the branch tip is not the latest candidate (the branch has unverified commits), the specified `sha` is not the latest candidate, the tree or manifest version differs from the candidate, or the candidate commit lacks a successful `Validate Template` run. The run must come from a push or manual trigger on `release/vX.Y.Z`. A PR check does not count because it tests the merge with `main`, not the candidate itself.

   Only the highest version among all release tags gets the “latest release” designation, which `update.sh` reads on the `release` channel. For `X.Y.0`, the workflow immediately creates an audit reminder through `post-release-audit.yml`. The workflow builds the release page text before tagging by running `.github/scripts/release-body.sh` on the candidate. If the text is too long, the workflow does not leave behind a tag without a release page. If a tag exists but the page does not, as happened with 0.43.0, rerunning with the same version creates only the page, and only if the tag points to the latest candidate.

   Merge the PR from step 1 **on the same day**. It brings the version number, the CHANGELOG version section (moving released entries out of `[Unreleased]`), the entry fields, the release branch fixes, and the reverts of deferred changes into `main`. Restore the deferred changes to `main` separately (step 17a of the DS-iwe-releases checklist). A PR created through `GITHUB_TOKEN` needs approval before its checks can run. The owner selects **Approve workflows to run** and waits for `Validate Template` with `release-receipt` to pass. The Developer resolves conflicts with `main` in this PR without losing changes from either branch.

   **Git moves entries merged into `main` after the cut under `## [X.Y.Z]` without reporting a conflict.** On the release branch, the version heading sits immediately below `[Unreleased]`, above those entries. The `release-merge-back` job in Changelog Gate (`scripts/check-release-merge-back.py`) compares the merge result's `[X.Y.Z]` section with the section at `vX.Y.Z`, or at the latest `rc` before the release tag exists. It also rejects “fields pending” placeholders outside `[Unreleased]`. If the check fails, it lists the extra entries. Merge `main` into the release branch, move those entries back to `[Unreleased]`, and push the branch. Merge the PR only after the check passes. The next cut fails until this PR merges.

   The subscriber announcement (`notify-update.yml`) reads the version section from the CHANGELOG at the release tag and does not wait for the merge. A scheduled run only sends a draft to the Release Owner. To send the announcement to subscribers, run the workflow manually with `dry_run` cleared. Set `notice_path` to the approved text and `version` to the release version.

**Not yet supported:** a patch release from an older branch after a newer release (for example, `0.42.3` after `0.43.0`). `release.yml` does not mark it as “latest,” but `cut` only starts from the tip of `main`. The cut check and the CHANGELOG section assume a single release line. Do not make these releases until the process supports them.

### Entry tag

Assign an entry the `security`, `migration`, `behavior`, or `optional` tag through a Git trailer in the commit message: `Changelog-Tag: <tag>`. **The trailer must appear in the last contiguous block of `key: value` lines at the very end of the message.** This is how Git parses trailers. If a separate paragraph follows it, such as one containing `Refs:`, Git does not recognize the trailer and the commit remains untagged:

```
fix(area): short description

Commit body explaining the change.

Changelog-Tag: security
Refs: WP-NNN
```

An untagged entry is not necessarily safe. It is simply unclassified.

These rules used to appear at the top of CHANGELOG.md. The header now lists the tags and links here.

### Urgent security fix

A regular `[security]` entry does not trigger an immediate message to subscribers. The release announcement gives the number of security fixes. A separate urgent message goes out after the merge into `main` only for an entry that starts with `- [security] [act-now] (#PR number) `. If the number is missing from that position, the PR check fails. Add this tag manually and only when recipients need to act before the release. State what to do in the entry itself. Editing an entry that has already been sent does not send another message if the PR number stays the same.

### Entry fields (Developer → Release Owner handoff)

A CHANGELOG entry is ready for release handoff only if it has three sub-items containing four fields:

```
- [behavior] What the user gets (#1510).
  - Goal: 77 · Result: C77-03
  - How to verify: bash scripts/tests/test_check_changelog_fields.py
  - How to roll back: git revert the merge for #1510
```

“Goal” is a need number or a comma-separated list of need numbers. “Result” is a result code in the form `CNN-NN` or `internal — <reason>`. Changelog Gate requires these fields for entries a PR adds to `main`. Add the fields to accumulated entries on the release branch. To check locally, run `python3 scripts/check-changelog-fields.py [--section X.Y.Z]`. These fields do not appear in the user announcement (`scripts/release-notice-build.py`).

`scripts/tag-release-candidate.sh` tags the candidate. It takes the candidate number from the tags on the server. If parallel runs race, retry with a new number. `scripts/tests/test_tag_release_candidate.sh` tests this behavior.

For a sensitive patch release that affects the updater, security, or agent behavior, the author manually runs `post-release-audit.yml` with the published version. The workflow creates an automatic reminder only for `X.Y.0` versions.

### The candidate passes verification, but there is no release tag

1. Check the `release.yml` run log. The failing step reports why the workflow stopped.
2. If the branch tip is not the latest candidate, tag a new candidate with `next-rc` and repeat verification, or remove the unverified commits from the branch.
3. If the candidate commit lacks a successful `Validate Template` run, run `gh workflow run validate-template.yml --ref release/vX.Y.Z`, wait for it to pass, and rerun `gh workflow run release.yml --ref main -f version=X.Y.Z`.
4. If `vX.Y.Z` already exists but the GitHub Release does not, this workflow does not restore it: its tagging step skips existing tags. Create the release manually with `gh release create vX.Y.Z --verify-tag --notes-file …`. Mark it as “latest” only if it is the highest version.

---

## Version bump readiness criteria

All items must pass:

- [ ] CI passes (`Validate Template` and all jobs).
- [ ] There are no open hotfix branches (`git branch --list 'hotfix/*'` returns nothing).
- [ ] CHANGELOG.md is up to date: `[Unreleased]` is not empty and contains no `TODO` lines.
- [ ] All new files appear in `update-manifest.json["files"]`
  (`git ls-files | python3 scripts/check-manifest-coverage.py update-manifest.json`).
- [ ] `deprecated_files` follows the rule below (see “`deprecated_files` convention”).
- [ ] There are at most five fix commits since the last version bump. If there are more than five, review instability before proceeding (see “Stability metric”).

---

## Stability metric

The number of fix commits since the last version bump is a proxy for codebase stability. With five or fewer, accumulated instability is below the threshold and the release can proceed without an additional review. More than five requires an explicit risk assessment.

```bash
# Count fix commits since the last version bump
# Path A — tags exist (normal path):
LAST_TAG=$(git tag --list 'v*' --sort=-v:refname | head -1)
if [ -n "$LAST_TAG" ]; then
  COUNT=$(git log "$LAST_TAG"..HEAD --oneline | grep -cE '^[a-f0-9]+ (fix|hotfix)(\(|: )' || true)
else
  # Path B — no tags (legacy; remove two releases after tagging resumes):
  LAST_MANIFEST_BUMP=$(git log -2 --format=%H -- update-manifest.json | sed -n '2p')
  if [ -z "$LAST_MANIFEST_BUMP" ]; then
    echo "ℹ️  No previous manifest bump — skipping the fix-count check (first release)"
    exit 0
  fi
  COUNT=$(git log "$LAST_MANIFEST_BUMP"..HEAD --oneline | grep -cE '^[a-f0-9]+ (fix|hotfix)(\(|: )' || true)
fi
echo "Fix commits: $COUNT"
if [ "$COUNT" -gt 5 ]; then
  echo "⚠️  More than five fixes — review instability before bumping the version"
  exit 1
fi
```

> Remove fallback path B two releases after normal tagging resumes.

## Manual release steps

For a `patch` or `minor` release, use Release Candidate and follow “Releasing through a candidate” above.

For a `major` release or when automatic PR creation is not suitable:

1. Create a separate `release/vX.Y.Z` branch from the current `origin/main`. Check the readiness criteria above and set the version explicitly.
2. Update `update-manifest.json["version"]`. Move the contents of `[Unreleased]` into `[X.Y.Z]` with `scripts/changelog-flush.sh --version X.Y.Z`, sync the badge with `scripts/sync-version-badge.sh --fix`, and rebuild the manifest with `generate-manifest.sh`.
3. Push the branch and open a PR from `release/vX.Y.Z` to `main`. Follow steps 3–5 of “Releasing through a candidate”: create the candidate with `next-rc`, verify it, publish it from the release branch with `release.yml`, then merge the PR after publication.

---

## Publishing the English edition

On 30 December 2026, the owner decided to publish one English edition (`iwesys/IWE`) per template release starting with 0.45, after verifying installation and updates. Use the same version number as the Russian release. The updater accepts only `X.Y.Z` version numbers.

After publishing the Russian `vX.Y.Z` release, run these steps in order:

1. `gh workflow run translate-sync.yml --ref vX.Y.Z` — build and publish the English tree for this exact release. The next merge into `main` puts newer documents back into the English edition without affecting the tag. If the merge enters the queue before the run on the tag starts, GitHub may cancel the run. If that happens, rerun it. After every manual edit to `en-draft`, repeat this step on the same tag. The release uses only the latest snapshot for this version and stops if that snapshot is not published.
2. `gh workflow run release-en.yml --ref main -f version=X.Y.Z` — run the checks only.
3. Run the same command with `-f publish=true` to create the tag and release page. After publication, the workflow updates existing installations again, this time through the actual latest release.

The workflow stops if the Russian release or its English tree is missing, the manifest version differs, the file set does not match the Russian release, installation or update checks fail, migration from the same version of the Russian template fails, or the English tag already points to a different commit. Rerunning with the same tag creates only a missing release page.

If the post-publication update fails, run `gh release edit vX.Y.Z -R iwesys/IWE --draft` to stop serving the release. Users who already updated stay on that version. Rerunning the workflow does not restore a withdrawn release. It stops and reports the command to restore it.

The English programs are maintained separately on `en-draft` and are older than the documentation. `templates/en-distribution/edition-status.md` explains this. Its text appears in the English README and on the release page. Update the text when the programs and documentation are built together (`EN_DISTRIBUTION_ASSEMBLE`).

---

## Release Owner

The template author owns the release (`author_mode: true` in `params.yaml`). Releasing is a synchronous step. Do not delegate it to agents without explicit permission. Release as changes accumulate, roughly once a week if there are significant changes.

Release signal: at least one feature or at least three fixes in `[Unreleased]`.

---

## `deprecated_files` convention

An entry in `deprecated_files` means **the file is already gone from the repository or is no longer in use**. It does not mean “planned for removal” or “migration coming soon.”

**Rule:**

1. When you remove a file from the repository, add it to `deprecated_files` in the same commit.
2. Manually check that no script or hook in the repository references the path:
   ```bash
   grep -r "path/to/deprecated-file" . --include="*.sh" --include="*.md" --include="*.json"
   ```
   Detector 10 in `integration-contract-validator.sh` catches this for `roles/strategist/prompts/` only. For all other deprecated files, the manual check is mandatory.
3. Do not use `deprecated_files` as a TODO list for files you plan to remove. After `update.sh` runs, the user does not receive the new file, and the old one is no longer delivered.

**Why this matters:** If `deprecated_files` lists a file that a runner still uses, the runner fails with “file not found” after `update.sh` runs. This happened with the strategist roles on 22 May 2026.

---

## Checklist for adding a file to FMT

Whenever you run `git add <new-file>`, check the following:

1. The file appears in `update-manifest.json["files"]`. Otherwise, users do not receive it. CI check: `git ls-files | python3 scripts/check-manifest-coverage.py update-manifest.json`.
2. If the file is intentionally not for delivery, add it to `excluded_paths` or put it in an excluded directory (`.github/`, `setup/`, `seed/`, `extensions/`, `templates/`).
3. If it is an `.sh` script, run `bash scripts/validate-fmt-scripts.sh scripts/` to catch hard-coded values and arithmetic that is unsafe under `set -e`.

---

## A full Git mirror of the template with its own CI is NOT supported (issue #850)

A full `git clone` or fork of this repository, rather than an installation through `setup.sh` and `update.sh`, gets `.github/workflows/*`, including `validate-template.yml`, along with **all** repository contents at the time of cloning. This includes files in `excluded_paths`, such as `scripts/tests/smoke-test-fresh-install.sh`, which are for development and CI in the canonical repository, not for delivery.

If you update this mirror through `update.sh --yes` instead of running `git pull` from upstream, `update.sh` keeps only the files listed in `files` and the delegated directories up to date. It never updates the cloned files in `excluded_paths`. Workflows that refer to tests in `excluded_paths` still run on `push` in the mirror. For example, `validate-template.yml` calls `smoke-test-fresh-install.sh`. Over time, the mirror can run a current workflow against a stale copy of the test. A failure in this setup does not show that delivery is broken.

**This configuration is not supported.** Do not rely on `validate-template.yml` results from such a mirror. Compare them with a run in the canonical repository (`iwesys/IWE`) at the same commit or version before treating a difference as a defect.

---

## Related files

| File | Purpose |
|------|---------|
| `update-manifest.json` | List of delivered files and version |
| `CHANGELOG.md` | Changelog in Keep a Changelog format |
| `scripts/check-manifest-coverage.py` | CI check for manifest coverage (B2) |
| `scripts/validate-fmt-scripts.sh` | Checks for hard-coded values and arithmetic under `set -e` (B8) |
| `setup/integration-contract-validator.sh` | Checks the specification against actual state (including Detector 10) |
| `docs/developer/SCRIPT-PROMOTION.md` | Process for promoting a script from L3 to L1 |

