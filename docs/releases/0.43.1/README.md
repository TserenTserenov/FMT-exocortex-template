# IWE 0.43.1: Fixes After 0.43

**Summary.** This release contains fixes only. Update and rollback no longer lose your edits or leave agents without work: a copy is saved for any edited skill file, protective files are no longer written through a symlink into your personal files, an interrupted rollback now runs to completion, and a rollback to a release without Kimi checks stops in advance when Kimi checks are connected. Session logs in `MC-sessions` are found by all parts of IWE, a Work Product number with and without leading zeros refers to the same product, and Work Product creation works on Windows. New in this release: the release team can send subscribers an announcement using their own approved text.

**How to update.** Tell your Claude "update my exocortex", or run `bash update.sh` in the terminal from the template folder. Everything works immediately after the update.

### Update and Rollback

- **Edits in skill files.** If you edited any skill file — not only `SKILL.md` but also templates or reference files — the update saves a copy in `.backups/skills-pre-update/` before replacing it and lists those files in the final summary.
- **Protective files and symlinks.** If the Codex checks connection file (`.codex/hooks.json`) or a hook in `.claude/hooks/` is a symlink to another file, the symlink is replaced with a regular file and the target file is not changed. Your entries in `.codex/hooks.json` are preserved. If the `.claude/hooks` or `.codex` folder itself is a symlink pointing outside the IWE folder, the update leaves it untouched and names it; replace the symlink with a regular folder and run the update again.
- **Interrupted rollback.** If a rollback to the previous release was interrupted, running it again completes it, and the git checks of the strategy repository return to the previous version.
- **Rollback and Kimi checks.** If Kimi protective checks are connected to the folder but the release you are rolling back to does not include them, the update stops before the rollback without making any changes and shows the command to disable the checks first. The update still does not change your Kimi settings.
- **Update from 0.42.2.** After this update, the installation check `bash setup.sh --validate` passes again.

### Daily Work

- **Session logs in `MC-sessions`.** If you created this folder, Day Open, Day Close, Week Close, and peer-session closing all read logs from it.
- **Work Product numbers.** "WP-7", "WP-007", and "WP-0007" all refer to the same Work Product: Postman delivers a record to its inbox, the day plan counts its hours, and the day session summary shows its sessions.
- **Windows.** Work Product creation no longer fails on the "✅" character when the console uses the cp1251 encoding, and the product number is no longer lost.
- **Activity tracking consent.** The `/consent` command no longer loses a refusal: "refuse" and "revoke" save it as a record.
- **Codex and Kimi protective checks.** Direct write, move, and deletion of their files using a plain command is blocked by the check, as is moving or deleting the `.claude` and `.codex` folders entirely — any folder with that name, including one in another project or in a temporary copy. Not everything is covered: copying or symlinking a file with the same name when only a folder is named as the destination is not yet stopped by the check, as was the case in 0.43.0. The check reads the command text and does not catch deliberate bypasses.

### For the Release Team

The release page on GitHub is created even for a long list of changes; the release watcher reports a failure rather than reporting success; the subscriber announcement can be sent as approved text from the Release Owner; and the protection message is no longer sent to subscribers on every merge.

### Known Limitations

- **If the update says "could not verify update.sh".** Stop it and run it again. If updating through an agent, tell it: "stop the update and run it again". If in the terminal, answer "n" to the prompt asking whether to apply the update (or press Ctrl+C), then run `bash update.sh` again. If you do not stop it, the update continues with the previous program, the fixes in this release do not take effect in that run, and edits in skill files may be replaced without a copy. Fix is in 0.44.
- **Rollback to the previous release.** While 0.43.1 is the latest release, the update offers only it. Rolling back to 0.43.0 is only possible if the release team retracts 0.43.1.
- **Windows: agent does not find template programs.** In agent sessions on Windows, Day Open may print "No such file or directory" for `session-guard.sh` or other programs: the agent does not know the paths to the template programs. The workaround is to write the IWE paths into Windows environment variables so that all new programs receive them.
  1. Press the Windows key, type `Git Bash`, and press Enter. A black window opens with a prompt ending in `$`.
  2. Navigate to the IWE folder. Paste this command into the window (right-click → Paste) and press Enter; if your IWE folder is not in your home folder, substitute your own path:

     ```bash
     cd ~/IWE
     ```

  3. Paste this command and press Enter:

     ```bash
     . ./.iwe-paths && for v in IWE_WORKSPACE IWE_ROOT IWE_TEMPLATE IWE_SCRIPTS IWE_ROLES IWE_RUNTIME IWE_GOVERNANCE_REPO IWE_SESSIONS_ROOT; do setx "$v" "$(cygpath -w "${!v}" 2>/dev/null || printf '%s' "${!v}")"; done
     ```

     Lines indicating success appear on screen, one for each variable: on an English Windows system `SUCCESS: Specified value was saved.`, on a Russian system `USPEKH…` (in Git Bash Cyrillic characters may appear as unreadable symbols — this is not an error). If instead you see `No such file or directory`, you are not in the IWE folder: repeat step 2 with your own path.
  4. Close the agent (Kimi Code or Claude Code) and reopen it: only programs launched after step 3 receive the variables.

  Fix is in 0.44 ([#1785](https://github.com/iwesys/IWE/issues/1785)).
- **Kimi, Hermes, and Grok do not close the Strategizing session using the command from the skill.** Ask the agent to close the session using the same command without the `--only-own-harness` key. Without this key the agent does not verify that the marker was opened by this exact conversation: if another session of the same agent is running at the same time, close its marker only after that session ends. Fix is coming together with binding Kimi service markers to the conversation, after 0.43.1.
- **Symlinks that the update does not yet replace.** A protective file in the form of a hard link and a skill auxiliary file in the form of a symlink are still written through the link by the update. The rollback stop does not detect Kimi checks connected to a non-default Kimi settings folder (using the `--kimi-home` key): disable such checks before the rollback yourself. In the terminal from the IWE folder, substituting your own Kimi settings folder: `python3 IWE/setup/install-kimi-guards.py --workspace "$PWD" --kimi-home <Kimi settings folder> --remove`. If the template clone was moved by git commands before the update, the summary may label unedited skill files as "containing your edits" — no data is lost, the copies are redundant. Fix is in 0.44.
- **Moving files directly into `.claude` or `.codex`.** The dangerous-command check allows this only as a single simple command of the form `mv notes.txt .codex/`. If the command contains quotes (a name with a space), other commands alongside it, or the `-t` key, or if the file being moved has the same name as a protective file (`settings.json`, `hooks.json`, `config.toml`), the agent receives a refusal. Workaround: rename the file or run the move as a separate simple command.
- **Remaining 0.43 limitations** (re-running setup, a custom git checks folder after rollback, a separate repository copy, hours in the day plan, the weekly report on a fresh installation, Week Close) — unchanged; see the [0.43.0 description](https://github.com/iwesys/IWE/releases/tag/v0.43.0).

### How This Was Verified

Each fix in the programs has a test that fails on 0.43.0. The first release candidate was verified on macOS by an independent AI agent on disposable installations: fresh installation, update from 0.43.0 and from 0.42.2, rollback to 0.43.0, and normal operation. An independent attack and code audit found issues: some were fixed in subsequent builds, user-visible ones are listed in the limitations above, minor ones were moved to 0.44; the fixes were re-verified before release. Live agents, Linux, and Windows were not tested on real hardware.
