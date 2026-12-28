# IWE 0.44: Memory keeps your edits, you can encrypt secrets, and Kimi and Codex know your style

**In brief.** The update no longer overwrites Memory files you have edited. A third-party Knowledge Base cannot silently give the agent new instructions. You can now use an encrypted Secrets Vault, create a Stakeholder Map, and choose which Google Calendars IWE reads. Kimi gets access to your Memory, and both Kimi and Codex use your communication style. The Stage Diagnostic asks the same questions as the Aisystant bot.

**How to update.** Tell Claude “update my exocortex” or run `bash update.sh` in a terminal from the Template folder. If you use Kimi, Codex, or DeepSeek, read “What to do after updating.”

**If you installed IWE from scratch on December 28,** run `bash update.sh` from the Template folder to get the protections for third-party Knowledge Bases.

### What is new

- **Stakeholder Map.** Tell the agent: “Create a Stakeholder Map for this work item: …” The agent uses a ready-made form and fills it in with you. You can update an existing map the same way.
- **Secrets Vault** (macOS and Linux). You can store keys and passwords in encrypted form. Each program receives only its own secret. You need `sops` and `age`. Start by running `bash scripts/iwe-secret.sh help` from the Template folder. The help covers creating a vault (`init`), adding a secret (`add`), and getting a recovery key (`recovery-key`). WakaTime is the first program to use the vault, during Day Close. It reads its key from the vault if you set `secrets_vault_enabled: true` in `params.yaml`. Before enabling the vault, add the key (`add`) and grant WakaTime access (`allow`, program name `wakatime-day-total`; see `params.yaml.example` in Template version [0.44.0](https://github.com/iwesys/IWE/blob/v0.44.0/params.yaml.example) for the exact line). Otherwise, IWE stops counting WakaTime hours. If you leave the setting out of `params.yaml`, everything works as before.
- **Reminder about exposed secrets.** During Week Close, the agent displays a one-line reminder if it finds secrets in unencrypted files. It does not show their values, include the reminder in the report, or send it to the server. To turn off the reminder, set `secrets_report_enabled: false` in `params.yaml`. This setting may not work in 0.44. The fix is planned for 0.45.
- **Google Calendar selection.** Name the calendars the Secretary needs, and IWE reads only those calendars. Google still grants read access to all calendars. IWE enforces the restriction itself and creates a calendar if no calendar has the name you specify. You need your own Google credentials file. Search for `--choose-calendars` in `docs/SETUP-GUIDE.md` in the Template for the command and setup steps. Before you start, back up the credentials file and the calendar settings file.
- **One Repository for personal development.** Skill materials and the guide to the “Personal Development with AI” program now share one private Repository. If you already have `DS-personal-guide`, it continues to work. You do not need to move anything. To start from scratch, use `/personal-guide-start`.
- **Inviting agents to a Multi-agent conversational session.** In `/peer-conversation`, a participant can ask to invite another connected agent.
- **Test Stand** for method and guide authors: see `extensions/test-stand` in the Template for the documentation.

### Memory, Knowledge Bases, and security

- **Memory edits.** The update replaces a Memory file only if it can verify that you have not changed it. It leaves other files in place and reports why it skipped them and which command to use to compare versions.
- **Knowledge Base subscriptions.** If a Knowledge Base contains files the agent reads as instructions or settings, `/pack-subscribe` lists them and asks for your approval. The same applies when you update that Knowledge Base. A catalog at a third-party address can no longer substitute its own Knowledge Base for one listed in the Template catalog.
- **Errors in Knowledge extraction reports** include line numbers. Decision reasons can be plain text with quotation marks and colons.

### Daily work

- **Day Open.** The agent checks the DayPlan only against the WeekPlan for the week that contains that day. If no such WeekPlan exists, the agent notes that it skips the check and continues. It correctly handles hour values with a decimal comma, such as “1,5”. With the multiplier off, the DayPlan saves on the first attempt.
- **Day Close.** The agent finds the WeekReport by date, even if there is no WeekPlan. The checker no longer creates temporary files or asks unnecessary questions.
- **The Task List in Protocols** works in any build of Claude Code.
- **Day and week activity marks.** If you connect the Aisystant server, IWE records Day Open and Day Close there automatically. It records a WeekPlan review only after you say “yes.” Without the server, the Protocols run as usual.
- **Work Product name.** A request such as “audit the Day Open Protocols” no longer becomes “DayPlan.”
- **Stage Diagnostic** (`/diagnose`) asks about Mastery separately. Self-assessment can place you no higher than Stage 4. Stage 5 requires a separate check.
- **DEP Extraction Method** (`/discovery-session`) focuses on analyzing Dissatisfactions. Choose your Monthly priorities in the Strategy Session (`/strategy-session`).
- **Prompts before messages** do not slow down work, even if the internal folder grows large.

### Kimi, Codex, DeepSeek

- **Kimi Code** (the VS Code extension) gets access to your Memory, uses your communication style, and sees IWE Skills.
- **Codex** uses your communication style.
- **DeepSeek** in the desktop app sees the same Skills as Codex.
- **Multi-agent conversational sessions** report the cause when they fail. If a model is unavailable, Codex tries a fallback model once.

### Windows

Claude Code in Git Bash should find the Template utilities automatically. We did not test this on Windows before release. If you use Windows, please tell us whether Day Open works after the update. Tell the agent `/iwe-bug-report` or [open an issue](https://github.com/iwesys/IWE/issues). Kimi and Codex on Windows still need the workaround in the [0.43.1 release notes](https://github.com/iwesys/IWE/releases/tag/v0.43.1).

### What to do after updating

- **Kimi Code:** From the IWE folder, run `python3 IWE/setup/install-kimi-guards.py --workspace "$PWD"` again, then start a new conversation.
- **Codex:** Open `/hooks` and approve the new check. Otherwise, Codex does not receive your style.
- **Old Skill copies.** If the update report flags a Skill copy as `CONFLICT`, you can replace the copy with a link. From the Template folder, run `python3 scripts/skill_links.py --workspace <IWE folder> --adopt NAME`. For Kimi, add `--agent kimi`. The command keeps the old copy in `.backups/`. The update leaves your own Skills alone.
- **DeepSeek:** Open the IWE folder itself. If the installer identifies an extra block in the DeepSeek settings file, remove that block.

### Known limitations

- **Memory files on older installations.** If the updater cannot identify which version of a file it installed, it leaves the file unchanged. The report gives you a command to compare versions.
- **Knowledge Base subscriptions.** After you approve an instruction file, the Knowledge Base author can change ordinary files that it references without another approval prompt. File removals do not prompt for approval either. The check does not flag instruction files that were already in the Knowledge Base before 0.44. Connect only Knowledge Bases from authors you trust.
- **Session Opening.** Claude does not always open a Session before its first edit. It did so in one of four test conversations. If Claude tries to edit first, the check blocks the edit, and the agent then opens the Session.
- **Day activity marks.** We tested them against a stand-in for the Aisystant server, not the live server. If a mark fails to save, the agent usually reports it in one line, but it may say nothing. Day Open and Day Close still work as usual.
- **Kimi** has only partial test coverage. We did not run the long weekly or monthly Protocols on it.
- **Rolling back to 0.43.2** is possible only if the release team withdraws 0.44. Two extra files from 0.44 remain after rollback, and the `--choose-calendars` option in one of them does not work. If you first connected a calendar in 0.44, set up the connection again after rollback.
- **Secrets Vault** does not work on Windows. It protects against agent mistakes, not against an attacker operating under your account.

