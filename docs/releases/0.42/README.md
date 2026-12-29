# IWE 0.42: What is new and how to use it

**In brief.** You can now try IWE on your own task in a single conversation, with no account or subscription. A trial skill finds a method for the problem you are facing. This release fixes issues that prevented updates and trial runs in Git Bash on Windows. IWE now blocks agent commands that find and immediately delete files. This release also includes fixes for day and session closing, knowledge review, and the English edition.

**How to update.** Tell Claude “update my exocortex” (the Assistant uses “exocortex” to refer to your IWE folder), or run `bash update.sh` in your terminal. Most changes take effect immediately after the update. See the last section for changes you may need to make yourself.

### Get started with IWE in one conversation

**What you can do now.** If you are new to IWE, you can try it on your own task in a single conversation. The Assistant helps you work through the task using a suitable method from a library on your computer. At the end, it summarizes what changed in a “before → after” comparison using your own words. You do not need an account or the subscription to try this. Saving progress and connecting services are separate. The introductory pages no longer mention the subscription or pricing. The quick start now includes a step to try a method on your own task.

**How to use it.** Start a new conversation with Claude in your IWE folder and type `/onboarding`. Or just ask “Where should I start?” and describe what is holding you up.

**Example request.** “/onboarding — I keep missing deadlines on my project and want to figure out why.”

### Find a method for a problem you are facing (trial version)

**What you can do now.** The `/find-method` skill searches the libraries on your computer for a method that fits your situation. These libraries include the collection of principles and your own knowledge bases. The skill shows suitable methods with a quote from the source, then walks you through the steps of the method you choose. It quotes the steps verbatim in the source language (often English), then gives an explanation in Russian. If it cannot find a method, or if the source only describes the method without giving step-by-step instructions, the skill says so. It searches only the libraries on your computer. It does not use the network or paid tools.

**How to use it.** Type `/find-method` and describe the problem in your own words.

**Examples.**
- “/find-method Do I need to do research to answer my question, or is what I already know enough?” — The skill suggests a research method. If you choose it, the skill shows all eight steps.
- “/find-method How do I make a sourdough starter?” — With the standard libraries, the skill reports that it cannot find a method.

### Updating

- **Git Bash on Windows:** This release fixes an issue that stopped the update after it wrote the first file. The fix has not been tested on a live Windows installation (see “What we have not tested”).
- **Rollback.** A confirmed rollback (`ROLLBACK`) returns the installation to an earlier release and keeps your edits. The updater moves files that came only with a newer release and that you did not edit into a backup. Without confirmation, the updater makes no changes.
- The updater no longer replaces itself with an older version when the installation is newer than the release. It stops with a clear message if the server sends a different `update.sh` again immediately after the updater restarts.
- When updating from 0.36, the updater enables the startup trash check once, not twice, and no longer reports dozens of memory files as your edits. On installations set up with version 0.38.3 or earlier, the update restores the agent's normal editing mode: it asks for confirmation before changing files.
- If you edit a memory file directly in the template folder, the updater backs it up before replacing it.
- A core-only installation (`setup.sh --core`) remembers its mode. The updater does not install background note review and tells you how to enable it manually.
- If the updater cannot safely update your `CLAUDE.md`, it no longer reports the file as updated. Follow the updater's instructions to check it manually.
- The knowledge candidate review skill (`apply-captures`) no longer fails at steps 1 and 6. It checks for duplicates against your own knowledge base.
- To stop the updater from automatically adding a new work product to the WeekPlan, set `wp_new_add_to_weekplan: false` in `params.yaml`. The default behavior is unchanged.

### Installation check and trial run

- **Git Bash on Windows:** This release fixes an issue that prevented the trial run from starting. The fix has not been tested on a live Windows installation.
- The installation check (`/audit-installation`) no longer requires you to add a path manually. It shows the GitHub check as paused without the subscription rather than reporting an error.
- Day Close no longer stops at the memory tally during a trial run.
- The memory tally runs faster on large collections. It now lists undated files in the report instead of silently skipping them.
- The repository freshness check no longer fails on a standard installation.
- During a trial run in Kimi Code, IWE enforces stricter blocks on running scripts by path and writing through IWE and Google Calendar tools.
- On macOS, after an update, morning and weekly planning no longer run a second time alongside the shared scheduler.

### Safety

- **Less risk of losing files.** An agent could previously find and immediately delete files with one command (for example, `find … -delete` or `find … -exec rm`), and IWE did not stop it. IWE now blocks that command before it runs and tells the agent why. Ordinary file searches still work as before.
- **What this looks like.** You ask the agent to “clean up temporary files in the project folder.” The agent tries to find and delete them in one command. IWE blocks the command and tells the agent why. The files stay in place.
- Without a request from you, the agent can no longer use a single command to write a file with `git diff --output`, `find -fprint`, or similar forms, change a branch's upstream (`git branch -u`), or modify the list of remotes (`git remote add/remove`).
- If IWE cannot read the safety rules, it denies the action and tells the agent why instead of silently letting it proceed without checks.

### Sessions and work products

- **“Push” no longer closes the session:** the agent saves and pushes changes. To close the session, say “close” or “push and close.” A word in quotation marks, as in “I did not write ‘close’,” does not count as a command.
- Closing a session no longer fails if its changes have already been pushed.
- Day Open and Day Close clear only their own markers and leave a parallel session's marker alone.
- When you open a work product, IWE checks incoming records against the server rather than a stale copy.

### Knowledge review

- This release fixes a bug that caused two simultaneous knowledge reviews to interfere with each other.
- If the installation lacks the publication check file, IWE saves the review result locally and sends a notification asking you to update. After the update, the next run sends the saved result or reviews the notes again.

### Telegram notifications

- The template now sends all Telegram messages through a single command. On a standard installation, messages still arrive directly in Telegram.

### Linux and WSL2

- The installer once again sets up background roles automatically, including morning planning. The roles use systemd or cron. If neither is available, the installer continues and shows the command to install the role later.

### WakaTime

- WakaTime no longer accepts the plugin key for summaries. The script uses a different request to get today's time. For past days, it shows an explanation instead of a number if you have not set a personal token.
- **How to restore time totals for past days:** Get a personal token at https://wakatime.com/oauth and set it in the `WAKATIME_OAUTH_TOKEN` environment variable. You can also type `/setup-wakatime` in Claude to get step-by-step instructions. Do not paste the token into the chat.

### English edition

- The English translation of the template is published again. The Translator uses the shared glossary and lists new English terms that have not been approved in its report.
- `IWE_LANG=en` enables English messages for the session closing check and translated DayPlan elements. The check also recognizes English closing phrases.

### What we have not tested

The release passed automated checks on Linux and macOS and an independent adversarial security test. The verdict was “approved,” with no medium- or high-severity findings. We have not tested the following in live use:

- **Windows** — The release includes fixes for Git Bash, but we had no Windows tester and make no compatibility promise.
- **Updating from 0.36** — The update passed automated checks, and running it again made no changes. We did not compare the files byte for byte after the second run.
- **Day Open and Day Close** — Automated tests covered both, but we did not run either live on this build.
- **Safety checks in Kimi Code** — We tested the logic but did not test whether Kimi runs the hooks (known limitation #1124). Trial runs of these routines are reliable only in Claude Code.
- **Nine improvements described above** — Code tests confirm them, but we did not test them in live conversations.
- **Access modes in Claude Desktop and ChatGPT** — We did not test these modes or half of the IWE onboarding flow in ChatGPT.

If any of these features fail for you, let us know. Your report helps us improve 0.42.1.

### Changes you may need to make yourself

- **WakaTime totals for past days** — Set a personal token (see “WakaTime”).
- **Russian links in IWE onboarding** — Add `region: ru` to `params.yaml`. Without it, onboarding uses aisystant.com links.
- **Custom language catalog** (if you created one) — Add the `recognition.push_only` and `agent.close_gate.push` keys. Otherwise, the session closing check does not load the catalog.
- **`CLAUDE.md` if the updater leaves it unchanged** — Follow the updater's instructions to check it manually.
- **Linux and WSL2 if background roles did not install before** — Run the role installation command shown by the installer.

See the 0.42.0 section of the template changelog for the full release notes.

## How to go back to 0.41.11

The updater treats a move to an earlier release as a rollback and waits for you to enter `ROLLBACK`. The `--yes` flag never authorizes a rollback. After you confirm:

- the installation returns to 0.41.11;
- files that came only with 0.42 and that you did not edit move to `.backups/deprecated/`;
- files you edited stay in place, and the updater lists them.

## Known limitations

- **The agent can read your secrets without asking.** Read commands such as `cat` and `git show` do not require confirmation. The agent can therefore read a file that contains keys, such as `.env`, inside the IWE folder. Keep keys outside the IWE folder, for example in `~/.secrets/`, and do not ask the agent to display them. This limitation also applies to 0.41.11. A separate fix is in progress.
- **The dangerous-command check sees only the command text.** It does not resolve paths stored in variables. This check is a last line of defense, not a substitute for reviewing what the agent proposes to run.
- **macOS and Windows.** The build went through automated checks on GitHub runners for macOS, Windows, and Linux. It also went through manual testing and independent adversarial testing on Linux. We did not test this build manually on macOS or Windows. The release makes no compatibility promise for Windows, and macOS may still have issues the automated checks missed. We will list any issues we find here.

