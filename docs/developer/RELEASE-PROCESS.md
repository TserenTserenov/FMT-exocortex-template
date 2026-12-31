# IWE Release Process

> Who bumps the template version, when, and how. The goal is to define a clear
> release readiness criterion instead of relying on a verbal agreement.
> **The Release Owner decides when to release** (10 November 2026). See "Releasing a Candidate" below. The scheduled weekly version bump ended on 3 November 2026.
> **Release from a release branch without freezing `main`** (24 November 2026): tag the verified candidate and merge into `main` after publication.

## What a Release Means

By default, `update.sh` uses the `release` channel. It pins the update to the
latest published GitHub Release tag. If Python is available, it also resolves
the tag to a commit SHA. A commit in `main` reaches users only after the next
release. If the script cannot identify a release, it stops the update
(fail-closed). It does not fall back to `main`. The `main` channel
(`IWE_UPDATE_CHANNEL=main`) follows the moving branch for the template author's workflow.

**The version** in `update-manifest.json["version"]` appears as "Exocortex Updates (vX.Y.Z)"
when you run `bash update.sh`. With `--check`, the script fetches the version from
the remote manifest and compares it with the local version. During an update, it
also compares versions if the installed copy and the release have no common commit,
as with a fork whose history has been rewritten. An older release counts as a
rollback and requires explicit confirmation. `--yes` does not apply it. Without
`--yes`, enter `ROLLBACK` to confirm. The format is numeric `X.Y.Z`, with up to
nine digits per part, as checked by `version_compare` in `update.sh`. If the
format is invalid, the script cannot detect a rollback, and `--yes` stops the
update. A version bump signals that the changes are stable and ready for users to install.

## Releasing a Candidate (release-candidate.yml, release.yml)

The scheduled weekly release ended on 3 November 2026. A release includes only
what the Release Owner selects and verifies. There is no schedule. Run every
step manually (Actions → **Release Candidate** / **Release** → Run workflow).

**The main branch stays open** (the Release Owner decided this on 24 November 2026).
`main` accepts changes while the release is under verification. The verified
candidate on `release/vX.Y.Z` gets the `vX.Y.Z` release tag. The pull request from
the release branch to `main` merges **after** publication. For the human workflow,
see "Releasing Without Freezing the Main Branch" in
[`method/pipeline.md` DS-iwe-releases](https://github.com/MimEcoSys/DS-iwe-releases/blob/main/method/pipeline.md).

**Prerequisite.** Before the first release under this process, the owner configures
GitHub branch protection for `release/*`. Require `Validate Template` with
`release-receipt`, and block force pushes and branch deletion. Do not use the
new process without this protection. The tag points to a release branch commit,
which needs the same protection as `main`.

1. **Cut the release branch.** The Release Owner selects a commit on `main` as
   the snapshot. Run the workflow with `mode=cut`, `snapshot_sha=<full SHA>`, and
   `release_type=patch|minor`. The workflow checks that the commit is **the
   current tip of `main`**, that **the previous release tag (the highest
   `vA.B.C`) is already in `main`**, and that `[Unreleased]` is not empty in the
   snapshot. If the previous release PR has not merged, the version and
   `[Unreleased]` on `main` are stale, so the workflow refuses to cut the branch.
   It then bumps the version, moves the notes to a new CHANGELOG section, updates
   the badge and manifest, creates `release/vX.Y.Z`, and immediately opens the
   PR `release/vX.Y.Z → main`. This step does not tag a candidate. It refuses
   to proceed if a branch for that version already exists.
2. **Complete the fields and select changes.** On the release branch, the
   developer adds the four handoff fields to every entry in the version section
   (see "Entry Fields" below). The Release Owner uses `git revert` to remove
   deferred changes on the release branch, not on `main`. Fixes identified
   during verification also go to the release branch. **Changes on `main` do
   not enter the release automatically**, so they do not invalidate the candidate
   or its verification. If a fix is already on `main`, the Release Owner decides
   whether to bring it into the release branch and record it in the version
   section, or leave it for the next release. Merging all of `main` into the
   release branch is also allowed, but it creates a new candidate and requires
   repeating every verification item.
3. **Tag a candidate.** After each change to the release branch, run the workflow
   with `mode=next-rc` and `version=X.Y.Z`. Run it on the release branch:
   `gh workflow run release-candidate.yml --ref release/vX.Y.Z -f mode=next-rc -f version=X.Y.Z`.
   `scripts/check-release-branch-base.sh` checks that the branch tip matches
   the commit it checked, that the branch came from `main`, and that it contains
   the previous release tag. It reports any advance of `main` since the cut, but
   does not fail on that basis. `scripts/check-changelog-fields.py` then checks
   the fields on every entry in the version section. If any entry is missing a
   field, the workflow does not tag the candidate. Otherwise, it adds
   `vX.Y.Z-rc.N` to the branch tip, starting with `rc.1`, and comments on the PR.
   It refuses to tag content that matches the last candidate.
   `Validate Template` runs on every push to `release/**`. The automated push
   that cuts the branch does not trigger the check. In that case, run
   `gh workflow run validate-template.yml --ref release/vX.Y.Z`.
4. **Verify the candidate.** Testers install the candidate with
   `IWE_UPDATE_CHANNEL=rc bash update.sh` and work through the release protocol
   (`releases/<X>.N/<N>/protocol.md` in
   [DS-iwe-releases](https://github.com/MimEcoSys/DS-iwe-releases)). The Release
   Owner decides which items block the release. The candidate also undergoes an
   **independent red-team review** using the `iwe-platform-redteam` skill.
   The reviewer must not be the author of the release code. Before publication,
   record the skill's verdict, GO / CAUTION / BLOCKED (or `cannot_verify`, which
   does not count as a pass), **outside the release branch tree**. Record it in a
   PR comment and in the `red_team` field of the results file under
   `releases/<X>.N/<N>/tests/rc.<K>/` in DS-iwe-releases. Include the candidate
   tag. Writing to `docs/developer/release-audit-log.md` changes the branch tree,
   so the release would no longer match the verified candidate. Instead, add the
   verdict to the log in a separate PR to `main` **after** publication. Do not
   publish on BLOCKED. Address a significant finding with a fix on the release
   branch and a new candidate, or with a caveat that the Release Owner accepts.
   A verdict applies to one candidate. A new `rc` requires a new verdict.
5. **Publish, then merge.** The Release Owner checks that the results file under
   `tests/rc.<K>/` contains a `red_team` verdict for the tree of the latest
   `rc` tag. In DS-iwe-releases, run
   `python3 tools/check_decisions.py --require-final --rc-tree <tree from the latest tag comment>`.
   Then start the release:

   ```bash
   gh workflow run release.yml --ref main -f version=X.Y.Z
   ```

   `release.yml` puts the `vX.Y.Z` tag on **the latest candidate commit**
   `vX.Y.Z-rc.N` on `release/vX.Y.Z`. It creates a GitHub Release using the
   version section from that commit's CHANGELOG. The workflow stops if any of
   the following is true: there is no candidate for the version (an urgent
   release also goes through `next-rc`); the branch tip is not the latest
   candidate because it contains unverified commits; the supplied `sha` is not
   the latest candidate; the tree or manifest version does not match the
   candidate; or the candidate commit has no successful `Validate Template` run
   from a push or a manual run on `release/vX.Y.Z`. The PR check does not count:
   it checks the merge with `main`, not the candidate.

   Only the highest version among all release tags gets the "latest release"
   label, which `update.sh` reads on the `release` channel. For `X.Y.0`,
   `post-release-audit.yml` creates an audit reminder immediately. The workflow
   builds the release page text before tagging, using
   `.github/scripts/release-body.sh` on the candidate. Oversized release text
   therefore does not leave a tag without a page. If the tag still exists
   without a page, as with 0.43.0, rerunning the workflow for the same version
   creates only the page, and only if the tag points to the latest candidate.

   Merge the PR from step 1 **on the same day**. It brings the version number,
   the CHANGELOG version section, the entry fields, the release branch fixes,
   and the reverts of deferred changes into `main`. Published entries leave
   `[Unreleased]`. Restore any deferred changes to `main` separately (step 17a
   of the DS-iwe-releases checklist). A PR created with `GITHUB_TOKEN` needs
   approval to run checks. The owner selects **Approve workflows to run** and
   waits for `Validate Template` with `release-receipt` to pass. The developer
   resolves conflicts in this PR without losing either changes from `main` or
   fixes from the release branch.

   **Git moves entries that merge into `main` after the cut under the
   `## [X.Y.Z]` heading without reporting a conflict.** On the release branch,
   that heading sits immediately below `[Unreleased]`, so the incoming entries
   end up below it. The `release-merge-back` job in Changelog Gate
   (`scripts/check-release-merge-back.py`) compares the merged `[X.Y.Z]` section
   with the section at `vX.Y.Z`, or at the latest `rc` before the release tag
   exists. It also rejects the "pending markup" placeholder outside
   `[Unreleased]`. A failing check lists the extra entries. Merge `main` into the
   release branch, move those entries back to `[Unreleased]`, and push the branch.
   Merge the PR only after the check passes. The next cut fails until this PR
   merges.

   The subscriber announcement (`notify-update.yml`) reads the version section
   from the CHANGELOG at the release tag. It does not wait for the merge.
   A scheduled run only sends a draft to the Release Owner. Subscribers get
   the announcement only after a manual run with `dry_run` cleared. Set
   `notice_path` to the approved text and specify the release in `version`.

**Not yet supported:** a patch release for an older branch after a newer release
(for example, `0.42.3` after `0.43.0`). `release.yml` does not mark it as
"latest", but `cut` only starts at the tip of `main`, and both the cut
prerequisites and the CHANGELOG section assume a single release line. Do not
make such releases until the process supports them.

### Entry Tag

Add a `security`/`migration`/`behavior`/`optional` tag to an entry through a Git
trailer in the commit message: `Changelog-Tag: <tag>`. **The trailer must be in
the final uninterrupted block of `key: value` lines at the end of the message**
under Git's trailer parsing rules. If a separate paragraph follows it (for
example, `Refs:`), Git does not recognize it and the commit has no tag:

```
fix(area): short description

Commit body explaining the change.

Changelog-Tag: security
Refs: WP-NNN
```

No tag means "unclassified", not "safe".

These rules replace the instructions at the top of CHANGELOG.md. Its header
still lists the tags and links here.

### Urgent Security Fix

A standard `[security]` entry does not go to subscribers immediately. The
release announcement lists the number of security fixes. A separate urgent
notification goes out after the merge into `main` only for an entry that starts
with `- [security] [act-now] (#PR-number) `. The PR check fails if the number is
missing from that position. Add this tag manually and only when the recipient
needs to act before the release. The entry itself states what to do. Editing an
entry that has already gone out does not send another notification if the PR
number stays the same.

### Entry Fields (Developer → Release Owner Handoff)

A CHANGELOG entry is ready for release handoff only if it has three subitems
with four fields:

```
- [behavior] What the user gets (#1510).
  - Goal: 77 · Outcome: C77-03
  - How to verify: bash scripts/tests/test_check_changelog_fields.py
  - How to roll back: git revert the merge of #1510
```

"Goal" is a need number, or multiple numbers separated by commas. "Outcome" is
an outcome code in the form `CNN-NN` or `internal — <reason>`. Changelog Gate
requires the fields on entries that a PR adds to `main`. Add the fields to older
entries on the release branch. To check locally, run
`python3 scripts/check-changelog-fields.py [--section X.Y.Z]`. The fields do not
appear in the subscriber announcement (`scripts/release-notice-build.py`).

`scripts/tag-release-candidate.sh` tags the candidate. It derives the number
from tags on the server. If concurrent runs race, it retries with a new number.
`scripts/tests/test_tag_release_candidate.sh` tests this behavior.

For a sensitive patch release that affects the updater, security, or agent
behavior, the author manually runs `post-release-audit.yml` with the published
version. Only `X.Y.0` releases get an automatic reminder.

### The Candidate Passes Verification but Has No Release Tag

1. Check the `release.yml` run log. The failing step reports the reason.
2. If the branch tip is not the latest candidate, tag a new candidate
   (`next-rc`) and verify it again, or remove the unverified commits from the
   branch.
3. If `Validate Template` has not passed on the candidate commit, run
   `gh workflow run validate-template.yml --ref release/vX.Y.Z`. Wait for it to
   pass, then rerun `gh workflow run release.yml --ref main -f version=X.Y.Z`.
4. If the `vX.Y.Z` tag already exists but the GitHub Release does not, this
   workflow does not restore the release: its step skips an existing tag.
   Create the release manually (`gh release create vX.Y.Z --verify-tag --notes-file …`).
   Mark it as "latest" only if it is the highest version.

---

## Version Bump Readiness Criteria

All items must be complete:

- [ ] CI passes (`Validate Template` and all jobs)
- [ ] No open hotfix branches (`git branch --list 'hotfix/*'` returns nothing)
- [ ] CHANGELOG.md has a nonempty `[Unreleased]` section and no "TODO" lines
- [ ] `update-manifest.json["files"]` includes all new files
  (`git ls-files | python3 scripts/check-manifest-coverage.py update-manifest.json`)
- [ ] `deprecated_files` follows the rule below (see "`deprecated_files` Convention")
- [ ] There are no more than five fix commits since the last bump. If there are more, review the instability (see "Stability Metric")

---

## Stability Metric

The number of fix commits since the last version bump serves as a proxy for
codebase stability. With five or fewer, the release can proceed without an
additional review. Above five, assess the risks explicitly before releasing.

```bash
# Count fix commits since the last version bump
# Branch A — tags exist (normal path):
LAST_TAG=$(git tag --list 'v*' --sort=-v:refname | head -1)
if [ -n "$LAST_TAG" ]; then
  COUNT=$(git log "$LAST_TAG"..HEAD --oneline | grep -cE '^[a-f0-9]+ (fix|hotfix)(\(|: )' || true)
else
  # Branch B — no tags (legacy; remove two releases after tags are restored):
  LAST_MANIFEST_BUMP=$(git log -2 --format=%H -- update-manifest.json | sed -n '2p')
  if [ -z "$LAST_MANIFEST_BUMP" ]; then
    echo "ℹ️  No previous manifest bump — skipping the fix count check (first release)"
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

> Remove fallback branch B two releases after regular tagging resumes.

## Manual Release Steps

For `patch` or `minor`, use Release Candidate and follow the steps in
"Releasing a Candidate" above.

For `major`, or when automatic PR assembly is not suitable:

1. Create a separate `release/vX.Y.Z` branch from the current `origin/main`.
   Check the readiness criteria above and set the version explicitly.
2. Update `update-manifest.json["version"]`. Use
   `scripts/changelog-flush.sh --version X.Y.Z` to move the `[Unreleased]`
   entries into `[X.Y.Z]`. Synchronize the badge
   (`scripts/sync-version-badge.sh --fix`) and rebuild the manifest
   (`generate-manifest.sh`).
3. Push the branch and open the PR `release/vX.Y.Z → main`. Follow steps 3–5
   in "Releasing a Candidate": tag the candidate with `next-rc`, verify it,
   publish from the release branch with `release.yml`, and merge the PR after
   publication.

---

## Releasing the English Edition

On 30 December 2026, the owner decided to publish one English edition
(`iwesys/IWE`) for every template release starting with 0.45, after the
installation and update checks pass. Use the same version number as the Russian
release. The updater accepts only `X.Y.Z` version numbers.

After publishing the Russian `vX.Y.Z`, run these steps in order:

1. `gh workflow run translate-sync.yml --ref vX.Y.Z` — build and publish the
   English tree for that exact release. The next merge into `main` brings newer
   documents back into the English edition without affecting the tag. If that
   merge enters the queue before the run on the tag starts, GitHub may cancel
   the run. Run it again. After each manual edit to `en-draft`, repeat this step
   on the same tag. The release uses only the latest snapshot for that release
   and stops if that snapshot is not published.
2. `gh workflow run release-en.yml --ref main -f version=X.Y.Z` — run the
   checks only.
3. Run the same command with `-f publish=true` to create the tag and release
   page. After publication, the workflow updates existing installations again,
   this time through the actual latest release.

The workflow stops if the Russian release or its English tree is missing, the
manifest has a different version, the file inventory does not match the Russian
release, installation or update fails, or the English tag already points to a
different commit. Rerunning with the same tag creates only the missing page.

If the update fails after publication, run
`gh release edit vX.Y.Z -R iwesys/IWE --draft` to stop distribution. Anyone who
already updated stays on that version. A rerun does not restore a withdrawn
release. It stops and reports the command that restores it.

The English edition's programs are maintained separately on `en-draft` and
predate the documentation. `templates/en-distribution/edition-status.md`
explains this, and its text appears in the English README and on the release
page. Update the text when the programs and documentation are built together
(`EN_DISTRIBUTION_ASSEMBLE`).

---

## Release Owner

The template author owns the release (`author_mode: true` in `params.yaml`).
The release is a synchronous step. Do not delegate it to agents without explicit
permission. Release as changes accumulate, roughly once a week when there are
significant changes.

Release signal: at least one feature or at least three fixes in `[Unreleased]`.

---

## `deprecated_files` Convention

An entry in `deprecated_files` means **the repository no longer contains the
file, or nothing uses it anymore**. It does NOT mean "we plan to delete it" or
"we will migrate soon".

**Rule:**

1. When you delete a file from the repository, add it to `deprecated_files` in
   the same commit.
2. Manually check that no script or hook in the repository refers to that path:
   ```bash
   grep -r "path/to/deprecated-file" . --include="*.sh" --include="*.md" --include="*.json"
   ```
   Detector 10 in `integration-contract-validator.sh` catches these references
   for `roles/strategist/prompts/` only. Manually check all other deprecated
   files.
3. Do not use `deprecated_files` as a TODO tracker ("remove soon"). After
   `update.sh` runs, the user does not get a new file, and the old one is
   already excluded from delivery.

**Why this matters:** If `deprecated_files` lists a file that a runner still
uses, the runner fails with "file not found" after `update.sh` runs. This
happened to the strategist roles on 22 May 2026.

---

## Checklist for Adding a New File to FMT

Each time you run `git add <new-file>`, check the following:

1. Add the file to `update-manifest.json["files"]`. Otherwise, users do not
   receive it. The CI check is
   `git ls-files | python3 scripts/check-manifest-coverage.py update-manifest.json`.
2. If you intentionally exclude the file from delivery, add it to
   `excluded_paths` or put it in an excluded directory (`.github/`, `setup/`,
   `seed/`, `extensions/`, `templates/`).
3. For a `.sh` script, run `bash scripts/validate-fmt-scripts.sh scripts/` to
   check for hardcoded values and unsafe arithmetic under `set -e`.

---

## A Full Git Mirror of the Template with Its Own CI Is NOT Supported (issue #850)

A full `git clone` or fork of this repository, rather than installation through
`setup.sh` and `update.sh`, gets `.github/workflows/*`, including
`validate-template.yml`, and **everything else** in the repository at clone
time. This includes `excluded_paths` files such as
`scripts/tests/smoke-test-fresh-install.sh`. These are development and CI files
for the canonical repository, not part of the distribution.

If you later update the mirror through `update.sh --yes` instead of running
`git pull` from upstream, `update.sh` keeps only the files in `files` and the
delegated directories up to date. The `excluded_paths` files copied at clone
time never receive updates. Workflows that reference tests in `excluded_paths`
still run on `push` in the mirror. For example, `validate-template.yml` calls
`smoke-test-fresh-install.sh`. Over time, the current workflow runs against an
outdated copy of the test. A failure in this setup does not mean delivery is
broken.

**This configuration is not supported.** Results from `validate-template.yml`
in such a mirror are not reliable. Compare them with a run on the canonical
repository (`iwesys/IWE`) at the same commit or
version before treating a discrepancy as a defect.

---

## Related Files

| File | Purpose |
|------|---------|
| `update-manifest.json` | List of delivered files and the version |
| `CHANGELOG.md` | Changelog in Keep a Changelog format |
| `scripts/check-manifest-coverage.py` | CI check for manifest coverage (B2) |
| `scripts/validate-fmt-scripts.sh` | Checks for hardcoded values and unsafe arithmetic under `set -e` (B8) |
| `setup/integration-contract-validator.sh` | Validates the specification against the current state (including Detector 10) |
| `docs/developer/SCRIPT-PROMOTION.md` | Process for promoting a script from L3 to L1 |

