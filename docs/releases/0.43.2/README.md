# IWE 0.43.2: Fixes after 0.43.1 and a few new features

**In brief.** This release is mostly fixes. Day Open works with strategy repositories on `master` and with custom week numbering. Day Open checks the day plan against the week plan again. Status rows no longer turn red without a reason. On Windows, the time no longer shifts and the Knowledge Queue row stays visible. Installation validation no longer reports success when it finds errors. New in this release: Memory follows you into Codex, new Work Product Cards follow a standard template with an inbox, one command checks the cards, requests in the inbox cannot slip through, and you can set the model for the Extractor's background jobs.

**How to update.** Tell Claude “Update my exocortex,” or run `bash update.sh` in a terminal from the template directory. The changes take effect as soon as the update finishes.

### New features

- **Memory in Codex.** If you also work in Codex, it now reads your Memory (`memory/MEMORY.md`) at the start of each Session, following the same rule in `AGENTS.md`. To let Codex write to Memory, run `bash IWE/setup/install-codex-memory.sh --workspace .` once from your IWE directory. Without this step, Codex only reads Memory and explicitly tells you it cannot write to it. **Important:** Codex sends everything it reads to OpenAI. Before your first Session, review your Memory and remove anything you do not want to share (see “First Day” in `docs/AGENT-VENDOR-SETUP.md`).
- **A standard template for Work Product Cards.** Each new card comes with an inbox (`inbox/WP-N/INBOX.md`), fields for the budget, audience, and result location, and a “Summary in Three Lines” section. Existing cards stay as they are.
- **Card checks.** Run `python3 IWE/scripts/check-wp-card-schema.py --repo <your strategy repository> --all` to find cards that lack required fields, use a status outside the allowed list, lack an inbox, or use a standalone file instead of a directory. The command only reports issues. It does not block anything.
- **Inbox requests cannot slip through.** You cannot mark a request (`wp-inbox.sh add --ask`) as “accounted for” until the card has a task with an assignee and a deadline. To close a request, you must record an outcome: done, handed off, or declined. Before archiving a Work Product, the closing process shows you any unread messages and waits for a decision on each one.
- **Model for the Extractor's background jobs.** In `params.yaml`, you can set the model for the Extractor's overnight jobs with `scheduler_model_extractor` or a key for an individual job, just as you can for the Strategist. If you do not set these keys, the behavior stays the same.

### Daily work

- **The `master` branch.** Day Open now works when `master` is the default branch of the strategy repository. In 0.43.1, Day Open silently skipped about ten steps, and the Week Close check stopped it.
- **Custom week numbering.** If you use a custom week plan filename, such as `WeekPlan W11 2026-12-07.md`, the day plan takes the week number from that file and finds the week's priorities and yesterday's results. Overnight into Monday, Day Open also recognizes the week that just closed.
- **Check against the week plan.** Day Open once again checks the day plan against a week plan that labels its hours column “Budget.”
- **Day plan traffic lights.** The “Update IWE” row does not turn yellow on a slow network. The “Scheduler/Triage” row does not turn red because of harmless log entries. A second installation on the same computer no longer displays the first installation's logs as its own.
- **Day Close** no longer pauses to ask you to approve the command that records completion.
- **Week, day, and month logs** no longer leave auxiliary files in the strategy repository.
- **Distributing subtasks to multiple agents** (`/peer-fanout`) runs without unnecessary pauses and reports why each failed subtask fails.
- **The VDV and Tool Design Skills** pause and ask a question when they need your answer.

### Windows

- **Time zone.** The `timezone:` key in `params.yaml` no longer shifts the time. In 0.43.1, the morning collector was off by the full UTC offset and used the previous day's date after midnight.
- **The Knowledge Queue row** in the day plan no longer disappears when the console uses cp1251 encoding.

### Update and installation validation

- **Installation validation** (`bash setup.sh --validate`) no longer reports “Validation passed” when the template structure check finds violations.
- **Internal files for the template author** no longer ship with installations. The update moves previously shipped files to `.backups/deprecated/`.
- **An interrupted rollback** to an earlier release completes when you rerun it, as in 0.43.1.

### For the release team

The team releases from a separate release branch, so work on the default branch continues during checks. The team tags the latest verified release candidate. The “Notify Security Changelog” check no longer fails after a rewrite of the default branch. The template's English translation process rejects incomplete model responses and uses an OpenAI model by default. The script catalog lists all scripts and organizes them into groups.

### Known limitations

- **Rolling back to an earlier release.** While 0.43.2 is the latest release, the updater offers only 0.43.2. You can roll back to 0.43.1 only if the release team withdraws 0.43.2. If you rerun an interrupted rollback, the summary may label unmodified Skills as “with your edits” and report that `wp-inbox-decision.py` was not delivered. No files are lost. Copies are in `.backups/`.
- **Day Open overwrites uncommitted changes to the registry and priorities.** If your strategy repository has uncommitted changes to `docs/WP-REGISTRY.md` or `current/priorities.yaml`, the full scheduled Day Open pipeline replaces each affected file with the remote version without making a backup. This also happens on `main` in 0.43.1 and now affects `master` as well. Workaround: commit and push changes to these two files before Day Open. The fix is planned for 0.44.
- **The `master` branch without a default branch reference.** If you create the strategy repository with `git init` and push it to GitHub manually, Git may not know its default branch, and Day Open still skips steps. To fix this, run `git remote set-head origin -a` once from the strategy repository directory.
- **If the updater reports “Could not verify update.sh.”** Stop it and run it again as described in the [0.43.1 release notes](https://github.com/iwesys/IWE/releases/tag/v0.43.1). The fix is planned for 0.44.
- **Windows: the agent cannot find the template programs** ([#1785](https://github.com/iwesys/IWE/issues/1785)). The workaround stays the same: add the IWE paths to your Windows environment variables. For step-by-step instructions, see “Known Limitations” in the [0.43.1 release notes](https://github.com/iwesys/IWE/releases/tag/v0.43.1). The fix is planned for 0.44.
- **The Codex Memory read rule** ships to every installation and has no separate off switch. If you do not want Codex to read your Memory, do not open the IWE directory in Codex. An off switch is planned for 0.44.
- **All other limitations from 0.43 and 0.43.1** still apply. See the [0.43.1 release notes](https://github.com/iwesys/IWE/releases/tag/v0.43.1).

### How we test this release

Every code fix has a test that fails on 0.43.1. Testing uses disposable installations. On macOS, an independent AI agent checks installation, the update, Day Open in the default macOS shell, and a live Codex Session with Memory. Linux testing covers rollback to 0.43.1, cards, Windows fixes, and the full suite of request tests. Independent adversarial testing of the first release candidate found that interrupted rollbacks failed and that some card rules did not ship. The second candidate fixes both issues and passes the same checks. The known limitations above cover the remaining user-visible issues. The team defers minor issues to 0.44. Testing does not include a live Windows run.

