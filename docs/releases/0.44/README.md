# IWE 0.44: Memory keeps your edits, you can encrypt secrets, and Kimi and Codex know your style

**In brief.** The update no longer replaces Memory files you edit. A third-party knowledge base cannot silently give your agent new instructions. This release adds an encrypted secrets vault, a Stakeholder Map, and Google Calendar selection. Kimi gets your Memory, and both Kimi and Codex get your communication style. Stage diagnosis asks the same questions as the Aisystant bot.

**How to update.** Tell Claude “update my exocortex” or run `bash update.sh` in a terminal from the Template folder. If you use Kimi, Codex, or DeepSeek, read “What to do after updating.”

### What is new

- **Stakeholder Map.** Tell your agent: “Create a Stakeholder Map for this work item: …” The agent opens a ready-made form and fills it out with you. You can update an existing map the same way.
- **Secrets vault** (macOS and Linux). You can store keys and passwords encrypted, and each program receives only the secret it needs. You need `sops` and `age`. Run `bash scripts/iwe-secret.sh help` from the Template folder. The help text covers creating the vault (`init`), adding a secret (`add`), and getting the recovery key (`recovery-key`). WakaTime is the first program to use the vault. It reads its key from the vault at Day Close if you set `secrets_vault_enabled: true` in `params.yaml`. Without that setting, everything works as before.
- **Reminder about exposed secrets.** At Week Close, the agent shows a one-line reminder if it finds secrets in plaintext files. It does not show the values, include the reminder in the report, or send it to the server. To turn this off, set `secrets_report_enabled: false` in `params.yaml`.
- **Google Calendar selection.** Tell the Secretary which calendars it needs, and IWE reads only those. You need your own Google credentials file. For the command and setup steps, search for `--choose-calendars` in `docs/SETUP-GUIDE.md` in the Template. Before setup, back up your credentials file and your calendar settings file.
- **One Repository for personal development.** Skill-building materials and the guide for the Personal Development with AI program now live in one private Repository. If you already have `DS-personal-guide`, it still works. You do not need to move anything. To start from scratch, use `/personal-guide-start`.
- **Invite another agent to a multi-agent conversation.** In `/peer-conversation`, a participant can ask to invite another connected agent.
- **Test stand** for Method and guide authors: see `extensions/test-stand` in the Template for details.

### Memory, knowledge bases, and security

- **Memory edits.** The update replaces a Memory file only if it can confirm that you did not change it. It leaves other files in place and lists the reason and a comparison command in the report.
- **Subscribed knowledge bases.** If a knowledge base contains files the agent reads as instructions or settings, `/pack-subscribe` lists them and asks for your approval. The same check runs when you update that knowledge base. A catalog at a third-party address can no longer substitute a different knowledge base for one in the Template catalog.
- **Knowledge extraction reports** now include line numbers for errors. Decision reasons can be plain text with quotation marks and colons.

### Daily work

- **Day Open.** The agent checks the DayPlan only against the WeekPlan for that day’s week. If there is no WeekPlan, the agent notes that it skips the check and continues. It now handles decimal hours such as “1,5” correctly. With the multiplier off, the DayPlan saves on the first attempt.
- **Day Close.** The agent finds the WeekReport by date even if there is no WeekPlan. The checker no longer creates temporary files or triggers unnecessary prompts.
- **Task List support in Protocols** works with any Claude Code build.
- **Daily and weekly activity marks.** If the Aisystant server is connected, IWE records Day Open and Day Close automatically. It records a WeekPlan Review only after you say “yes.” Without the server, the Protocols run as usual.
- **Work Product names.** A request like “audit the Day Open Protocols” no longer turns into “DayPlan.”
- **Stage diagnosis** (`/diagnose`) asks about Mastery separately. Self-assessment can place you no higher than Stage 4. Stage 5 requires a separate check.
- **DEP Extraction Method** (`/discovery-session`) focuses on extraction. You choose Monthly priorities in the strategy session (`/strategy-session`).
- **Pre-message hints** do not slow down work, even if the internal folder is large.

### Kimi, Codex, DeepSeek

- **Kimi Code** (the VS Code extension) gets your Memory and communication style and can see IWE Skills.
- **Codex** gets your communication style.
- **DeepSeek** in the desktop app sees the same Skills as Codex.
- **Multi-agent conversations** report why they fail. If a model is unavailable, Codex tries a fallback model once.

### Windows

Claude Code in Git Bash should find the Template programs automatically. The release team did not test this on Windows before release. If you use Windows, please report whether Day Open works after the update: run `/iwe-bug-report` in your agent or [open an issue](https://github.com/iwesys/IWE/issues). Kimi and Codex on Windows still need the workaround in the [0.43.1 release notes](https://github.com/iwesys/IWE/releases/tag/v0.43.1).

### What to do after updating

- **Kimi Code:** From the IWE folder, rerun `python3 IWE/setup/install-kimi-guards.py --workspace "$PWD"`, then start a new conversation.
- **Codex:** Open `/hooks` and approve the new check. Otherwise, Codex does not receive your style.
- **Old Skill copies.** If the update report shows `CONFLICT` for a Skill copy, you can replace the copy with a link. The `HINT` line shows which name to pass to `--adopt NAME`. The update saves the old copy in `.backups/` and leaves your own Skills untouched.
- **DeepSeek:** Open the IWE folder itself. If the installer identifies an extra block in the DeepSeek settings file, remove that block.

### Known limitations

- **Memory files on older installations.** If the updater does not know which version of a file it installed, it does not update that file automatically. The report provides a comparison command.
- **Subscribed knowledge bases.** After you approve an instruction file, the author can change ordinary files it references without another prompt. Deleting files from a knowledge base does not trigger a prompt either. The check does not detect instruction files that were already in the knowledge base before 0.44. Subscribe only to knowledge bases from authors you trust.
- **Session Opening.** Claude does not always open a Session before the first edit. In testing, it did so in only one of four conversations. If Claude skips this step, a check blocks the edit, and Claude then opens the Session.
- **Daily activity marks.** Testing used a stand-in for the Aisystant server, not the real server. If IWE cannot record a mark, the agent usually reports it in one line, but it may say nothing. Day Open and Day Close still work as usual.
- **Kimi** has only partial test coverage. Testing does not cover the longer weekly and monthly Protocols.
- **Rolling back to 0.43.2** is possible only if the release team withdraws 0.44. The rollback leaves two files from 0.44 in place. The `--choose-calendars` option in one of them does not work after rollback. If you first connected a calendar in 0.44, you need to set it up again after rolling back.
- **Secrets vault.** The vault does not work on Windows. It protects against agent mistakes, not against an attacker who uses your account.

