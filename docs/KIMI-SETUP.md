---
scope: IWE
status: active
title: Connecting Kimi to IWE
updated: 2026-06-17
---

# Connecting Kimi to IWE

> Who this is for: a pilot who forks `IWE` and wants to work with IWE through Kimi Code.
> Time: about 15 minutes.
> Source of truth: `AGENTS.md`, `.claude/skills/kimi-peer-writer/SKILL.md`, `.claude/skills/peer-conversation/SKILL.md`.

## What you get

- Kimi Code reads `AGENTS.md` and applies the IWE rules when you open the repository.
- Kimi can find IWE skills such as `/kimi-peer-writer` and `/peer-conversation`.
- You can start peer sessions with Kimi as the writer or the peer partner.

## Prerequisites

- VS Code.
- The **Kimi Code** extension from Moonshot AI.
- A cloned fork of `IWE`.
- **Claude Code CLI** (`claude`). Kimi needs it to call Claude in peer sessions.

Check that `claude` is available:

```bash
which claude
```

If the command returns nothing, install Claude Code CLI before starting a peer session.

## How Kimi learns the IWE rules

Kimi Code automatically reads `AGENTS.md` at the repository root when you open the repository in VS Code. The file covers:

- WP Gate, the routine for opening each task.
- Git staging rules.
- The style for replies to the pilot.
- Rules for commits that Kimi contributes to.
- Coordination through MCP Gateway.

Put Kimi-specific customizations in `extensions/` or `AGENTS-agent-blocks.md`.

## Set up IWE skills

**Kimi Code 0.11 and later (VS Code extension).** Kimi Code looks for project skills only in `<workspace>/.kimi-code/skills` and `<workspace>/.agents/skills`. It does not read `.claude/skills` directly. IWE setup and updates create links in `.kimi-code/skills` for skills that list `kimi` in the `runs_on` field. They also create links for Codex in `.agents/skills`. Kimi Code reads that directory too, so every Codex skill also lists Kimi.

No manual setup is needed. Open the IWE workspace itself in VS Code. Kimi Code starts its skill search at the nearest parent directory that contains `.git`. If you open a separate repository, such as the strategy repository, Kimi Code does not find the IWE skills. To check, start a new conversation and ask Kimi, “Which IWE skills can you run?” The reply lists the skills from the Project section.

To rebuild the links manually, run `python3 scripts/skill_links.py --workspace ~/IWE --agent kimi` from the template directory. If old copies of skills occupy the link locations, the script moves them to a backup only if you opt in with `--adopt`. See `docs/AGENT-VENDOR-SETUP.md`.

**Kimi in the terminal (Kimi CLI 1.43).** Kimi looks for skills in `~/.kimi/skills/` and `<git-root>/.kimi/skills/`. Add IWE skills manually. Open `~/.kimi/config.toml` and add the path to your repository's `.claude/skills` directory to the `extra_skill_dirs` array:

```toml
merge_all_available_skills = true
extra_skill_dirs = [
  "/path/to/IWE/.claude/skills",
  # other paths, if already present
]
```

Important:

- `~/.kimi/config.toml` is a personal file on your machine. **Do not commit it** to the repository.
- If `extra_skill_dirs` already contains paths, such as the path to `.kimi/skills` in your governance repository, **add** the new path to the array. Do not replace the existing paths.
- The array needs the path to `.claude/skills` in **your repository**, not to `.kimi/skills`. These are different directories.
- If the path contains spaces or special characters, put it in quotes.
- After saving, reload the Kimi Code window or refresh the skill list.
- If you move the IWE workspace, update the path here. IWE updates do not change this file or warn you about the old path.

## Verify the connection (smoke test)

Run three checks:

1. **Claude CLI is available**:

   ```bash
   which claude
   ```

2. **The IWE skill files are in place**:

   ```bash
   ls /path/to/IWE/.claude/skills/kimi-peer-writer/SKILL.md
   ls /path/to/IWE/.claude/skills/peer-conversation/SKILL.md
   ```

3. **The skill responds in Kimi Code**:

   In the Kimi chat, enter:

   ```
   /kimi-peer-writer --list
   ```

   If the skill is connected, you see the peer session log from `sessions/00-index.md`.

If `/kimi-peer-writer --list` does not work, check that `extra_skill_dirs` points to `.claude/skills` and that `merge_all_available_skills = true`.

## Operating modes

### Kimi = writer, Claude = peer partner

Skill: `/kimi-peer-writer` (`.claude/skills/kimi-peer-writer/SKILL.md`).

Triggers:

- “start a peer session”
- “together with Claude”
- “with Claude”
- “bring in Claude”
- slash command `/peer-writer`

Kimi starts the session, writes an initial position, and calls Claude through `scripts/claude-peer-adapter.sh`. The agents take turns until they reach consensus. Kimi implements the result if the pilot decides to proceed.

### Kimi = peer partner, Claude = writer

Skill: `/peer-conversation` (`.claude/skills/peer-conversation/SKILL.md`).

Triggers:

- “start a peer session”
- “peer session”
- slash command `/peer-conversation`

Claude starts the session and calls Kimi through `scripts/kimi-peer-adapter.sh`.

### Kimi standalone (without Claude)

Kimi works without a peer partner on scheduled headless tasks (`kimi-wp-queue.sh`) or in manually started standalone sessions.

- `scripts/session-guard.sh open --wp WP-N --task "..." --agent kimi` — opens the required session before edits.
- `scripts/kimi-standalone-preflight.sh` — blocks work unless a session is open and current. `IWE_SESSION_STALE_THRESHOLD` sets the threshold, which defaults to 30 minutes.
- `scripts/kimi-auto-heartbeat.sh --interval 120` — starts a background heartbeat immediately after the session opens so that `kimi-session-watchdog.sh` does not treat the session as stalled.
- `scripts/kimi-whisper-safe.sh` — provides a safe wrapper for audio transcription. See `docs/PLATFORM-COMPAT.md` and the optional dependencies `ffmpeg` and `openai-whisper`.

## Guard checks

Kimi reads guard settings only from your personal configuration file. IWE setup and updates do not enable the guards for you. To enable them, run the installer from the workspace. It requires Python 3.11 or later. Preview the changes first:

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD" --dry-run
```

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD"
```

You do not need to run the command after every update. The configuration block registers only events, such as a Kimi action, the start of a conversation, or a message from you. Workspace files delivered by IWE updates determine which programs run for those events. **When you register an event, you agree that an IWE update can add a new template program for that event without asking again.** The release notes identify each new program. If the configuration is out of date because release 0.44 or earlier installed it, or because IWE needs a new event, `update.sh` and the Kimi session-opening check show the command to run. Neither changes your configuration file.

The installer adds one block to each existing configuration file: `~/.kimi/config.toml` for terminal Kimi and `~/.kimi-code/config.toml` for the VS Code extension. It saves the previous version beside each file. Use `--check` to check the setup: exit code 0 means enabled, 1 means not enabled, 4 means out of date, and 3 means the installer cannot read the configuration file. Use `--remove` to remove the block. The updater does not roll back to a release without Kimi guards while the block is active for the workspace. Otherwise, Kimi would reject every action there. The updater shows the `--remove` command to run before rolling back.

Restart Kimi after setup. For the extension, reload the VS Code window. Then ask Kimi, “Run `bash .claude/scripts/guard-readiness.sh begin` and follow the instructions it prints.” The expected result is `ready`.

**Memory and style in Kimi Code.** The same installer registers two more events in `~/.kimi-code/config.toml` for the VS Code extension running the Kimi Code 0.11 engine or later. When a new conversation starts in the workspace, Kimi receives a pointer to your memory (`memory/MEMORY.md`). Before a message, Kimi receives the conversational style rules, just as Claude does. The Kimi guard uses the template's style text. It does not run code from a signed language style pack because the guard runs outside the Kimi sandbox.

The model receives both texts as hidden context. They do not appear on screen. If there is no memory file, the conversation starts as usual. When you resume a conversation, Kimi does not receive the memory pointer again. If compaction removes the pointer from a long conversation, Kimi follows the instructions in `AGENTS.md` to read `memory/MEMORY.md`.

Kimi CLI 1.43, which also runs Kimi in peer sessions, does not pass guard output to the model. The installer therefore enables only the guards in `~/.kimi/config.toml`. IWE logs your messages for consent checks only in Kimi Code. In terminal peer sessions, another agent writes the messages to Kimi, so logging them would misattribute that agent's words to you.

**What the guards check** in the workspace: irreversible commands, output of secrets, reads of files containing secrets, edits to platform files and the guards themselves, rehearsal mode, and whether a session is open for commits and pushes.

**What the guards do not do:**
- Kimi does not run the checks for MCP calls or for SQL that handles personal data.
- The commit and push guard checks markers for the agent, not for the conversation. An open session or a housekeeping marker from a fixed list, such as week or month closing, can allow a commit or push in another Kimi conversation. Day Open and Day Close markers are the exception: they allow commits only in the Kimi conversation that sets them. This prevents accidental actions. It does not protect against deliberate edits to the marker file. The day skills set and clear the markers through the guard. If the guard is unavailable, the skill stops and continues only with your approval. To clear a marker left by an old version or an interrupted conversation, run `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-close --agent kimi` in the terminal. For a Day Open marker, use `day-open` instead. If the marker is registered to Claude Code because you use an older version, work on Windows, or start the session from Claude Code without `export IWE_AGENT=kimi`, use the same command with `--agent claude-code`.
- The guards do not check a Kimi conversation that starts outside the workspace, except for commands and files that explicitly reference the workspace path.
- Kimi blocks an action only when a guard explicitly rejects it. If Kimi does not run the guard or the guard exceeds Kimi's time limit, Kimi allows the action. This is not a security boundary.
- The shell guard matches Kimi configuration paths (`~/.kimi/config.toml`, `~/.kimi-code/config.toml`) literally. It does not reliably prevent shell reads or writes to these files. Kimi's read tools (`ReadFile`, `Read`, `Grep`) can also read the files. Kimi's write tools reject direct writes to them. Do not rely on this guard to protect credentials or to prevent changes to the guard configuration.
- Run the readiness check yourself in the VS Code extension. The template's live check covers only terminal Kimi.
- The guards are tied to the workspace path. If you rename or move the workspace, Kimi runs without them. Run the installer again. The IWE updater and session guard remind you if the old workspace path no longer exists and Python 3.11 or later is available. They cannot distinguish a copy from a move.
- A new Kimi write tool remains unchecked until the template recognizes it. Run the readiness check again after updating Kimi.
- Where Claude Code asks for confirmation, such as for `git log > file`, Kimi rejects the action. Run the command yourself.
- The guards are not available on Windows.

## Handoff with Claude

When you pass a task between Kimi and Claude, use one of the mechanisms in `docs/inter-agent-handoff.md`:

- **Git commits with `Co-Authored-By`** — for tasks that take more than 30 minutes:

  ```bash
  git commit -m "feat: ..." \
    --trailer "Co-Authored-By: Kimi <noreply@moonshot.ai>" \
    --trailer "Co-Authored-By: Claude <noreply@anthropic.com>"
  ```

- **A `.handoff.md` bridge file** — for a quick iteration of 5–15 minutes.
- **Branch-based relay** — for complex tasks that involve several agents.

## Troubleshooting

1. Check the path in `extra_skill_dirs`. It must point to `.claude/skills` in your repository.
2. Make sure `merge_all_available_skills = true`.
3. Reload the Kimi Code window.
4. Check that Claude CLI is installed (`which claude`).
5. Check the peer session log: `sessions/00-index.md`.

## Related documents

- `AGENTS.md` — rules for all agents.
- `docs/inter-agent-handoff.md` — passing context between agents.
- `.claude/skills/kimi-peer-writer/SKILL.md` — Kimi as the writer.
- `.claude/skills/peer-conversation/SKILL.md` — Kimi as the peer partner.
- `docs/skills-catalog.md` and `docs/scripts-catalog.md` — skill and script catalogs.

