---
scope: IWE
status: active
title: Connecting Kimi to IWE
updated: 2026-06-17
---

# Connecting Kimi to IWE

> For: practitioners who fork the `IWE` template and want to work with IWE through Kimi Code.
> Time: ~15 minutes.
> Source of truth: `AGENTS.md`, `.claude/skills/kimi-peer-writer/SKILL.md`, `.claude/skills/peer-conversation/SKILL.md`.

## What you get

- Kimi Code reads `AGENTS.md` and applies the IWE rules when you open the repository.
- Kimi can find IWE skills such as `/kimi-peer-writer` and `/peer-conversation`.
- You can start peer sessions with Kimi as the writer or peer partner.

## Prerequisites

- VS Code.
- The **Kimi Code** extension from Moonshot AI.
- A local clone of your `IWE` fork.
- **Claude Code CLI** (`claude`). You need it for peer sessions where Kimi calls Claude.

Check that `claude` is available:

```bash
which claude
```

If the command returns nothing, install Claude Code CLI before starting a peer session.

## How Kimi finds the IWE rules

Kimi Code automatically reads `AGENTS.md` from the repository root when you open the repository in VS Code. The file covers:

- WP Gate: the opening ritual for each task.
- Git staging rules.
- The style for replies to the practitioner.
- Rules for commits that Kimi contributes to.
- Coordination through MCP Gateway.

Put Kimi-specific customizations in `extensions/` or `AGENTS-agent-blocks.md`.

## Setting up IWE skills

**Kimi Code 0.11 and later (VS Code extension).** Kimi Code looks for project skills only in `<workspace>/.kimi-code/skills` and `<workspace>/.agents/skills`. It does not read `.claude/skills`. IWE setup and updates put links in `.kimi-code/skills` for skills whose `runs_on` field includes `kimi`. They put links for Codex in `.agents/skills`. Kimi Code also reads that directory, so every Codex skill is marked for Kimi as well. No manual setup is required. Open the IWE workspace itself in VS Code. Kimi Code looks for skills from the nearest ancestor directory that contains `.git`, so it does not find IWE skills if you open a separate repository, such as your strategy repository, on its own. To check, start a new conversation and ask Kimi, "Which IWE skills can you run?" The answer lists skills from the Project section. To rebuild the links manually, run `python3 scripts/skill_links.py --workspace ~/IWE --agent kimi` from the template directory. If old skill copies occupy the link locations, the script moves them to a backup only if you opt in with `--adopt`. See `docs/AGENT-VENDOR-SETUP.md`.

**Kimi in the terminal (Kimi CLI 1.43).** Kimi CLI looks for skills in `~/.kimi/skills/` and `<git-root>/.kimi/skills/`. Add IWE skills manually. Open `~/.kimi/config.toml` and add the path to your repository's `.claude/skills` directory to the `extra_skill_dirs` array:

```toml
merge_all_available_skills = true
extra_skill_dirs = [
  "/path/to/IWE/.claude/skills",
  # Keep any existing paths here.
]
```

Important:

- `~/.kimi/config.toml` is a personal file on your machine. **Do not commit it** to the repository.
- If `extra_skill_dirs` already contains paths, such as the path to `.kimi/skills` in your governance repository, **add** the new path to the array. Do not replace the existing paths.
- The array must contain the path to `.claude/skills` in **your repository**, not `.kimi/skills`. These are different directories.
- If the path contains spaces or special characters, enclose it in quotes.
- After saving the file, restart the Kimi Code window or refresh the skill list.
- If you move the IWE workspace, update the path here. The updater does not edit this file or warn you about the old path.

## Checking the connection (smoke test)

Run these three checks:

1. **Claude Code CLI is available**:

   ```bash
   which claude
   ```

2. **The IWE skill files are in place**:

   ```bash
   ls /path/to/IWE/.claude/skills/kimi-peer-writer/SKILL.md
   ls /path/to/IWE/.claude/skills/peer-conversation/SKILL.md
   ```

3. **The skill responds in Kimi Code**:

   In Kimi chat, enter:

   ```
   /kimi-peer-writer --list
   ```

   If the skill is available, Kimi displays the peer session log from `sessions/00-index.md`.

If `/kimi-peer-writer --list` does not work, check that `extra_skill_dirs` points to `.claude/skills` and that `merge_all_available_skills = true`.

## Working modes

### Kimi = writer, Claude = peer partner

Skill: `/kimi-peer-writer` (`.claude/skills/kimi-peer-writer/SKILL.md`).

Triggers:

- "Start a peer session"
- "Together with Claude"
- "With Claude"
- "Bring in Claude"
- Slash command `/peer-writer`

Kimi starts the session, writes its initial position, and calls Claude through `scripts/claude-peer-adapter.sh`. The agents take turns until they reach consensus. Kimi implements the result if the practitioner decides to proceed.

### Kimi = peer partner, Claude = writer

Skill: `/peer-conversation` (`.claude/skills/peer-conversation/SKILL.md`).

Triggers:

- "Start a peer session"
- "Peer session"
- Slash command `/peer-conversation`

Claude starts the session and calls Kimi through `scripts/kimi-peer-adapter.sh`.

### Kimi standalone (without Claude)

Kimi works without a peer partner for scheduled headless tasks (`kimi-wp-queue.sh`) or manual standalone sessions.

- `scripts/session-guard.sh open --wp WP-N --task "..." --agent kimi` — open the session before making any edits.
- `scripts/kimi-standalone-preflight.sh` — a hard gate that stops work if the session is not open or is stale. `IWE_SESSION_STALE_THRESHOLD` sets the threshold, which defaults to 30 minutes.
- `scripts/kimi-auto-heartbeat.sh --interval 120` — start the heartbeat in the background immediately after opening the session so that `kimi-session-watchdog.sh` does not treat the session as stalled.
- `scripts/kimi-whisper-safe.sh` — a safe wrapper for audio transcription. See `docs/PLATFORM-COMPAT.md`. Optional dependencies: `ffmpeg` and `openai-whisper`.

## Guard checks

Kimi loads its guard checks only from your personal configuration file. IWE setup and updates do not enable them. To enable them yourself, run the installer from the workspace. You need Python 3.11 or later. Preview the changes first:

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD" --dry-run
```

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD"
```

You do not need to run the command after every update. The configuration block lists only events: a Kimi action, the start of a conversation, or a message from you. Workspace files delivered with updates determine which programs run on those events. **When you enable an event, you agree that an IWE update can add a new template program for it without asking you again.** The release notes list each new program. If the configuration is out of date because you set it up with release 0.44 or earlier, or because IWE needs a new event, `update.sh` and Kimi's session-opening check tell you which command to run. They do not change your configuration file.

The command adds one block to each configuration file it finds: `~/.kimi/config.toml` for Kimi CLI and `~/.kimi-code/config.toml` for the VS Code extension. It saves the previous version next to each file. `--check` reports the status: exit code 0 means enabled, 1 means not enabled, 4 means out of date, and 3 means the configuration file could not be read. `--remove` removes the block. If the block is still enabled for this workspace, the updater refuses to roll back to a release that does not support Kimi guard checks. Otherwise, Kimi would refuse every action in the workspace after the rollback. The updater shows you which `--remove` command to run first. After enabling the checks, restart Kimi. For the extension, reload the VS Code window. Then ask Kimi: "Run `bash .claude/scripts/guard-readiness.sh begin` and follow the instructions it prints." The expected result is `ready`.

**Memory and style in Kimi Code.** In `~/.kimi-code/config.toml` (the VS Code extension with Kimi Code 0.11 or later), the same command enables two more events. When you start a new conversation in the workspace, Kimi receives your memory pointer (`memory/MEMORY.md`). Before it receives your message, Kimi gets the same conversational style rules as Claude. The Kimi guard uses the template's style text. It does not run code from the subscribed language style pack because the guard runs outside the Kimi sandbox. The model receives both texts as hidden context, and neither appears on screen. If the memory file is missing, the conversation starts as usual. When you resume an existing conversation, Kimi does not receive the memory pointer again. If compaction drops the pointer from a long conversation, Kimi follows the instructions in `AGENTS.md` to read `memory/MEMORY.md`. Kimi CLI 1.43, which also runs peer sessions with Kimi, does not pass guard output to the model. The installer therefore enables only the guard checks in `~/.kimi/config.toml`. IWE logs your messages for consent verification only in Kimi Code. In peer sessions, another agent writes the messages sent to Kimi CLI, and the log would otherwise attribute those messages to you.

**What the guards check** inside the workspace: irreversible commands, output that exposes secrets, reads of files containing secrets, edits to platform files and the guard checks themselves, rehearsal mode, and whether a session is open before a commit or push.

**What the guards do not cover:**
- Kimi does not run checks on MCP calls or SQL involving personal data.
- The commit and push check looks at agent markers, not conversations. An open session or an approved housekeeping marker from another Kimi conversation can allow a commit or push. Approved housekeeping markers include week and month closure. Day Open and Day Close markers are exceptions: only the Kimi conversation that sets one can use it to commit. This prevents accidental use. It does not prevent deliberate changes to the marker file. The day skills set and clear their own markers through the guard check. Without the check, the skill stops and continues only when you tell it to. To clear a marker left by an older version or an interrupted conversation, run `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-close --agent kimi` in the terminal. Use `day-open` for Day Open. If the marker is assigned to Claude Code because Kimi started without `export IWE_AGENT=kimi`, use the same command with `--agent claude-code`.
- The guards do not check a Kimi conversation that starts outside the workspace, except for commands and files that explicitly name the workspace path.
- Kimi blocks an action only if a guard explicitly denies it. If Kimi does not run the guard or the guard times out, Kimi allows the action. This is not a security boundary.
- Shell checks for the Kimi configuration files (`~/.kimi/config.toml`, `~/.kimi-code/config.toml`) rely on literal path matching. They cannot reliably prevent reads or changes to those files. Kimi's read tools also do not enforce this restriction. Kimi's write tools reject edits to these files. Do not rely on the guard to protect keys or prevent changes to the guard configuration.
- Run the readiness check yourself for the VS Code extension. The template's live test covers only Kimi CLI.
- The guards are tied to the workspace path. If you rename or move the workspace, Kimi runs without them. Run the installer again. The IWE updater and session guard warn you if the old directory is missing. This requires Python 3.11 or later. They cannot distinguish a copy from a move.
- The guards do not check new Kimi write tools until the template recognizes them. Run the readiness check again after updating Kimi.
- Where Claude Code asks for confirmation, Kimi denies the action. For example, run `git log > file` yourself.
- Guard setup is not available on Windows.

## Handoff with Claude

When you hand off a task between Kimi and Claude, use one of the mechanisms in `docs/inter-agent-handoff.md`:

- **Git commits + `Co-Authored-By`** — for tasks that take more than 30 minutes:

  ```bash
  git commit -m "feat: ..." \
    --trailer "Co-Authored-By: Kimi <noreply@moonshot.ai>" \
    --trailer "Co-Authored-By: Claude <noreply@anthropic.com>"
  ```

- **A `.handoff.md` file** — for quick iterations of 5–15 minutes.
- **Branch-based relay** — for complex tasks involving multiple agents.

## Troubleshooting

1. Check that the path in `extra_skill_dirs` points to your repository's `.claude/skills` directory.
2. Make sure `merge_all_available_skills = true`.
3. Restart the Kimi Code window.
4. Check that Claude Code CLI is installed with `which claude`.
5. Check the peer session log in `sessions/00-index.md`.

## Related documents

- `AGENTS.md` — rules for all agents.
- `docs/inter-agent-handoff.md` — context handoff between agents.
- `.claude/skills/kimi-peer-writer/SKILL.md` — Kimi as writer.
- `.claude/skills/peer-conversation/SKILL.md` — Kimi as peer partner.
- `docs/skills-catalog.md` and `docs/scripts-catalog.md` — skill and script catalogs.

