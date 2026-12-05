# IWE Release Process

> Who, when, and how to bump the template version. Goal: a clear "ready to release"
> criterion instead of a verbal agreement. Source: WP-347 F3, 22 May 2026.
> **Release by Release Owner decision** (WP-529 F251, 10.11.2026) — see "Release via Candidate" below. Weekly auto-bump (WP-5, 20.07.2026) cancelled 03.11.2026.

## What "release" means

`update.sh` works through the `release` channel by default: the update is pinned
to the latest published GitHub Release (tag; when Python is available the tag is
additionally resolved to a commit SHA). A commit to `main` reaches users only after
the next release is published. If the release cannot be determined, the update
stops (fail-closed) — there is no automatic fallback to `main`.
The `main` channel (`IWE_UPDATE_CHANNEL=main`) is a moving branch for the author workflow.

**Version** in `update-manifest.json["version"]` is shown when running `bash update.sh`
as "Exocortex Update (vX.Y.Z)", is downloaded with `--check` from the remote manifest for
comparison with the local version, and is compared during an update when the installed copy
and the release share no common commit (a fork with rewritten history): a release older than
the installed version is treated as a rollback and requires explicit confirmation
(`--yes` does not apply it; without `--yes` the user must type `ROLLBACK`).
The format is digits only — `X.Y.Z` (up to 9 digits per part), as validated by
`version_compare` in `update.sh`; otherwise a rollback cannot be determined and `--yes` stops.
A version bump is a signal that "this set of changes is stabilised — time to update."

## Release via Candidate (release-candidate.yml)

The weekly scheduled release was cancelled on 03.11.2026: only what the Release Owner
has selected and verified enters a release. There is no schedule; all steps are run manually
(Actions → **Release Candidate** → Run workflow).

1. **Cut.** The Release Owner names a commit on the main branch — a snapshot. Run with
   `mode=cut`, `snapshot_sha=<full SHA>`, `release_type=patch|minor`. The workflow
   checks that the commit is **the current tip of `main`** (a snapshot behind the tip means
   `main` has already moved: fail — name the current tip and retry), and that
   `[Unreleased]` is non-empty on that commit; it bumps the version, moves the notes into a
   new CHANGELOG section, updates the badge and manifest, creates a `release/vX.Y.Z` branch,
   and opens a PR into `main`. No candidate label is applied at cut time. If a branch with
   that version already exists — fail.
2. **Fields and selection.** On the release branch the Developer fills in the four
   handoff fields on every entry in the version section (see "Entry fields" below); the Release Owner
   removes deferred items via rollback (`git revert`) — on the release branch, not in `main`.
   A fix found during verification also goes onto the release branch. Do not move the main
   branch before the PR is merged. If it has moved anyway, `next-rc` will reject the run
   (`scripts/check-release-branch-base.sh`): a new cut is not possible because a branch with
   that version already exists, so the only path is to merge `main` into the release branch
   (`git merge origin/main`, resolve `[Unreleased]` and the fields of new entries), run
   `next-rc`, and re-verify every line of the protocol on the new candidate.
3. **Candidate.** After every change to the release branch, run with
   `mode=next-rc`, `version=X.Y.Z`. First, the fields on all entries in the version section
   are checked (`scripts/check-changelog-fields.py`): if at least one entry is missing fields —
   no label is applied. Otherwise the label `vX.Y.Z-rc.N` (first one is `rc.1`) is placed on
   the tip of the branch and a comment is added to the PR. If the content matches the last
   candidate — fail.
4. **Verification.** Testers install the candidate: `IWE_UPDATE_CHANNEL=rc bash update.sh`
   and go through the release protocol lines (`releases/<X>.N/<N>/protocol.md` in
   [DS-iwe-releases](https://github.com/MimEcoSys/DS-iwe-releases)); the Release Owner decides
   which lines block the release. In addition — an **independent red-team attack**
   on the candidate using the `iwe-platform-redteam` skill (Evgeny Selivyorstov's method):
   the reviewer is not the author of the release code; the skill verdict GO / CAUTION /
   BLOCKED (or `cannot_verify` — not passed) is recorded **outside the release branch tree**
   before merge: as a PR comment and in the `red_team` field of the marks file in the
   `releases/<X>.N/<N>/tests/rc.<K>/` folder in DS-iwe-releases (tagged with the candidate
   label it refers to). An entry in `docs/developer/release-audit-log.md` changes the branch
   tree, and `release.yml` stops the release if the tree diverges from the last candidate,
   so the verdict is added to the log in a separate PR **after** the release. BLOCKED — do not
   merge; a significant finding is closed by a fix on the release branch and a new candidate,
   or by a caveat accepted by the Release Owner. The verdict applies to one candidate: a new
   `rc` requires a new verdict.
5. **Merge and release.** Immediately before merging, the Release Owner runs
   `bash scripts/check-release-branch-base.sh X.Y.Z` (the main branch has not moved) and
   verifies that the `red_team` verdict for the last `rc` label's candidate tree is recorded
   in the marks file in the `tests/rc.<K>/` folder
   (`python3 tools/check_decisions.py --require-final --rc-tree <tree from last label comment>` in DS-iwe-releases performs this check).
   The PR created via `GITHUB_TOKEN` waits for permission to run `pull_request` checks:
   the owner selects **Approve workflows to run** and waits for a successful `Validate Template`
   with the mandatory `release-receipt` for the current PR commit. A separate `workflow_dispatch`
   on the release branch
   [does not count as a required PR check](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks#checks-from-some-workflow-jobs-are-not-evaluated).
   After merging, the check on the `main` commit triggers `release.yml`: it applies the
   `vX.Y.Z` tag and creates a GitHub Release only if the content matches the last candidate;
   otherwise the release stops. If no candidate exists for the version at all — also a stop
   (WP-529 F240): a release without a verified candidate is not possible; an urgent release
   follows the same path through `next-rc`.

### Entry label

An entry receives the label `security`/
`migration`/`behavior`/`optional` via a git trailer in the commit body —
`Changelog-Tag: <tag>`. **The trailer must be in the last continuous
block of `key: value` lines at the very end of the message** (git trailer-parsing
convention) — if another paragraph follows it (for example, `Refs:`), git will not
recognise it and the commit will have no label:
```
fix(area): short description

Commit body with explanation.

Changelog-Tag: security
Refs: WP-NNN
```
The absence of a label does not mean "safe" — it simply means "not classified."

The rules are moved from the CHANGELOG.md header; the header retains the line with the label list and a link here.

### Urgent security fix

A regular `[security]` entry is not sent to subscribers immediately: the release
announcement states the number of security fixes. A separate urgent message is sent after
merging into `main` only for an entry that starts with
`- [security] [act-now] (#request-number) `; without the number in that position the
request check fails. This label is applied manually and only when the recipient must act
before the release; the entry itself states what to do. Editing an already-sent entry
(same request number) does not create a repeat message (WP-529).

### Entry fields (Developer → Release Owner handoff boundary, WP-529 F252)

An entry is considered handed off to the release only when it has three sub-items covering
four fields:

```
- [behavior] What the user will get (WP-529 F252, #1510).
  - Goal: 77 · Result: G77-03
  - How to verify: bash scripts/tests/test_check_changelog_fields.py
  - How to roll back: git revert merge #1510
```

"Goal" is a need number (or several, comma-separated); "Result" is a result code
`GNN-NN` or `service — <reason>`. The Changelog Gate requires fields on entries
that the PR adds to `main`; entries accumulated before that receive their fields on
the release branch. Verify locally:
`python3 scripts/check-changelog-fields.py [--section X.Y.Z]`. Fields are not
included in the user announcement (`scripts/release-notice-build.py`).

The candidate label is applied by `scripts/tag-release-candidate.sh` (the number is
determined from labels on the server; a parallel-run race is resolved by retrying with
a new number); tests: `scripts/tests/test_tag_release_candidate.sh`.

For a sensitive patch release (updater, security, agent behavior) the author manually
runs `post-release-audit.yml` with the published version: the automatic reminder is
created only for `X.Y.0` versions.

### Release PR merged but no tag

1. Find the release PR merge commit and confirm it is the current tip of `main`.
   On that commit, verify the version in `update-manifest.json`, the CHANGELOG section,
   and the README version badge. Do not trigger another bump.
2. Check `Validate Template` **for that commit**. If the check failed due to a stale
   manifest or badge, fix them in a new PR
   (`bash scripts/sync-version-badge.sh --fix`, `bash generate-manifest.sh`),
   merge after checks pass, and wait for the final commit's check to go green.
3. If the final check is green but `release.yml` did not create a tag, manually
   run `release.yml` with **explicit** `version` and `sha` for the verified commit:

   ```bash
   gh workflow run release.yml --ref main -f version="<X.Y.Z>" -f sha="<full SHA of verified commit>"
   ```

   A manual run bypasses the automatic check linkage. Before running it,
   confirm that `Validate Template` is green for the specified SHA and that the
   tag `vX.Y.Z` does not yet exist; then confirm that the tag points to that SHA
   and that the GitHub Release is published. If the tag already exists but the Release
   is absent, this workflow will not restore it: its step skips an existing tag.

---

## Version-bump readiness criteria

All items must be satisfied:

- [ ] CI is green (`Validate Template` + all jobs)
- [ ] No open hotfix branches (`git branch --list 'hotfix/*'` — empty)
- [ ] CHANGELOG.md is complete: the `[Unreleased]` section is non-empty, no "TODO" lines
- [ ] All new files are added to `update-manifest.json["files"]`
  (`git ls-files | python3 scripts/check-manifest-coverage.py update-manifest.json`)
- [ ] `deprecated_files` complies with the rule (see "deprecated_files convention" below)
- [ ] fix-commits since the last bump ≤ 5 (if > 5 → mandatory instability review required, see "Stability metric" section)

---

## Stability metric

The number of fix-commits since the last version bump serves as a proxy metric for codebase
stability. A threshold of ≤ 5 means accumulated instability is not yet critical and the
release can proceed without an additional review; exceeding the threshold requires an explicit
risk assessment.

```bash
# Count fix-commits since the last version bump
# Branch A — tags exist (normal path):
LAST_TAG=$(git tag --list 'v*' --sort=-v:refname | head -1)
if [ -n "$LAST_TAG" ]; then
  COUNT=$(git log "$LAST_TAG"..HEAD --oneline | grep -cE '^[a-f0-9]+ (fix|hotfix)(\(|: )' || true)
else
  # Branch B — no tags (legacy; delete two releases after tags are restored):
  LAST_MANIFEST_BUMP=$(git log -2 --format=%H -- update-manifest.json | sed -n '2p')
  if [ -z "$LAST_MANIFEST_BUMP" ]; then
    echo "No previous manifest bump — skipping fix-metric check (first release)"
    exit 0
  fi
  COUNT=$(git log "$LAST_MANIFEST_BUMP"..HEAD --oneline | grep -cE '^[a-f0-9]+ (fix|hotfix)(\(|: )' || true)
fi
echo "fix-commits: $COUNT"
if [ "$COUNT" -gt 5 ]; then
  echo "⚠️  >5 fixes — instability review required before bump"
  exit 1
fi
```

> Fallback branch B is deleted two releases after normal tagging is restored.

## Manual release steps

For `patch` or `minor`, use the Release Candidate process described in
"Release via Candidate" above.

For `major`, or when automated PR assembly is not suitable:

1. Start from the current `origin/main` in a separate `release/vX.Y.Z` branch.
   Check the readiness criteria above and assign the version explicitly.
2. Update `update-manifest.json["version"]`, move `[Unreleased]` into the
   `[X.Y.Z]` section via `scripts/changelog-flush.sh --version X.Y.Z`,
   sync the badge (`scripts/sync-version-badge.sh --fix`), and regenerate the
   manifest (`generate-manifest.sh`).
3. Open a PR. Merge it only after the release branch has been verified, including
   `release-receipt`. Then verify that `Validate Template` is green for the final
   `main` commit, that the tag exists, and that the GitHub Release is published.

---

## Release Owner

The template author (`author_mode: true` in `params.yaml`). A release is a synchronous
step and cannot be delegated to agents without explicit permission. Cadence: as changes
accumulate; target is approximately once a week when significant changes are present.

Release signal: ≥ 1 feature or ≥ 3 fixes in `[Unreleased]`.

---

## `deprecated_files` convention

An entry in `deprecated_files` means: **the file has ALREADY been deleted from the repo
or is no longer used.** This is NOT "planning to delete" or "migrating soon."

**Rule:**

1. When you delete a file from the repo — add it to `deprecated_files` in the same commit.
2. Manually verify that no script or hook in the repo references that path:
   ```bash
   grep -r "path/to/deprecated-file" . --include="*.sh" --include="*.md" --include="*.json"
   ```
   Detector 10 in `integration-contract-validator.sh` catches this case for
   `roles/strategist/prompts/` — but only for that file subset.
   For all other deprecated files, manual verification is mandatory.
3. Using `deprecated_files` as a TODO tracker ("will remove soon") is not allowed:
   after `update.sh` the user will not receive the new file, but the old one is already
   removed from delivery.

**Why this matters:** if `deprecated_files` contains a file that the runner still uses,
the runner will fail with "file not found" after `update.sh` (precedent: `af3b15c`,
strategist roles, 22 May 2026).

---

## Checklist when adding a new file to FMT

For every `git add <new-file>`, verify:

1. The file is added to `update-manifest.json["files"]` (otherwise users will not receive it).
   CI check: `git ls-files | python3 scripts/check-manifest-coverage.py update-manifest.json`.
2. If the file is intentionally NOT meant for delivery — add it to `excluded_paths` or to
   one of the excluded directories (`.github/`, `setup/`, `seed/`, `extensions/`, `templates/`).
3. If the file is a `.sh` script — run `bash scripts/validate-fmt-scripts.sh scripts/` to check
   for hardcoded values and unsafe arithmetic under `set -e`.

---

## Full git mirror of the template with its own CI — NOT supported (issue #850)

A full `git clone`/fork of this repository (rather than installation via `setup.sh` +
`update.sh`) receives `.github/workflows/*`, including `validate-template.yml`,
together with ALL repository content at the time of cloning — including files from
`excluded_paths` (for example `scripts/tests/smoke-test-fresh-install.sh`), which are
intended as internal dev/CI files of the canon, not part of delivery.

If such a mirror is then updated via `update.sh --yes` (rather than `git pull` from upstream)
— `update.sh` keeps only the files in `files`/delegated directories up to date;
`excluded_paths` files, once cloned, receive no further updates at all. Workflow files
that reference `excluded_paths` tests (`validate-template.yml` calls
`smoke-test-fresh-install.sh`) continue to run in such a mirror on `push`, but over time
they compare the current workflow against a stale copy of the test — a failure in this
scenario does not mean delivery is broken.

**This configuration is not supported.** Results of `validate-template.yml` in such a mirror
are not meaningful; compare against a run on the canon
(`iwesys/IWE`) at the same commit/version before treating
a discrepancy as a real defect.

---

## Related files

| File | Purpose |
|------|---------|
| `update-manifest.json` | List of delivered files + version |
| `CHANGELOG.md` | Changelog in Keep a Changelog format |
| `scripts/check-manifest-coverage.py` | CI check for manifest completeness (B2) |
| `scripts/validate-fmt-scripts.sh` | Hardcode + set-e arithmetic check (B8) |
| `setup/integration-contract-validator.sh` | Validator spec↔state (including Detector 10) |
| `docs/developer/SCRIPT-PROMOTION.md` | Script promotion process L3→L1 |

