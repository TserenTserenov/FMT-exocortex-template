---
scope: IWE
status: active
title: Connecting Kimi to IWE
updated: 2026-06-17
---

# Connecting Kimi to IWE

> For: a pilot who has forked the `IWE` and wants to work with IWE through Kimi Code.
> Time: about 15 minutes.
> Source of truth: `AGENTS.md`, `.claude/skills/kimi-peer-writer/SKILL.md`, `.claude/skills/peer-conversation/SKILL.md`.

## What you get

- Kimi Code reads `AGENTS.md` when you open the repository and applies the IWE rules.
- Kimi can see IWE skills such as `/kimi-peer-writer` and `/peer-conversation`.
- You can start peer sessions with Kimi as either the writer or the peer partner.

## Prerequisites

- VS Code.
- The **Kimi Code** extension (Moonshot AI).
- A fork of `IWE` cloned to your machine.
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
- The style for responses to the pilot.
- Rules for commits that involve Kimi.
- Coordination through MCP Gateway.

Put Kimi-specific customizations in `extensions/` or `AGENTS-agent-blocks.md`.

## Setting up IWE skills

**Kimi Code 0.11 and later (VS Code extension).** Kimi Code looks for project skills only in `<workspace>/.kimi-code/skills` and `<workspace>/.agents/skills`. It does not read `.claude/skills`. IWE setup and updates put links in `.kimi-code/skills` for skills whose `runs_on` field includes `kimi`. They put Codex skill links in `.agents/skills`. Kimi Code also reads that directory, so every Codex skill is marked for Kimi as well. No manual setup is needed. Open the IWE workspace itself in VS Code. Kimi Code searches from the nearest parent directory that contains `.git`, so it does not find IWE skills when you open a repository such as the strategy repository on its own. To check, start a new conversation and ask Kimi, “Which IWE skills can you run?” The response lists the skills from the Project section. To rebuild the links manually, run `python3 scripts/skill_links.py --workspace ~/IWE --agent kimi` from the template directory. The script moves old skill copies that occupy the link locations to a backup only if you opt in with `--adopt`. See `docs/AGENT-VENDOR-SETUP.md`.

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
- The array must contain the path to `.claude/skills` in **your repository**, not `.kimi/skills`. These are different directories.
- If the path contains spaces or special characters, enclose it in quotation marks.
- After saving, restart the Kimi Code window or refresh the skill list.

## Smoke test

Run these three checks:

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

   Enter this in the Kimi chat:

   ```
   /kimi-peer-writer --list
   ```

   If the skill is connected, you see the peer session log from `sessions/00-index.md`.

If `/kimi-peer-writer --list` does not work, check that `extra_skill_dirs` points to `.claude/skills` and that `merge_all_available_skills = true`.

## Operating modes

### Kimi = writer, Claude = peer partner

Skill: `/kimi-peer-writer` (`.claude/skills/kimi-peer-writer/SKILL.md`).

Triggers:

- “Start a peer session”
- “Work together with Claude”
- “With Claude”
- “Bring in Claude”
- Slash command `/peer-writer`

Kimi starts the session, writes its initial position, and calls Claude through `scripts/claude-peer-adapter.sh`. They take turns until they reach consensus. Kimi implements the result if the pilot decides to proceed.

### Kimi = peer partner, Claude = writer

Skill: `/peer-conversation` (`.claude/skills/peer-conversation/SKILL.md`).

Triggers:

- “Start a peer session”
- “Peer session”
- Slash command `/peer-conversation`

Claude starts the session and calls Kimi through `scripts/kimi-peer-adapter.sh`.

### Kimi standalone (without Claude)

Kimi works without a peer partner on scheduled headless tasks (`kimi-wp-queue.sh`) or in manually started standalone sessions.

- `scripts/session-guard.sh open --wp WP-N --task "..." --agent kimi` — open a session before making any edits.
- `scripts/kimi-standalone-preflight.sh` — a blocking check that stops work unless the session is open and current. The default threshold for `IWE_SESSION_STALE_THRESHOLD` is 30 minutes.
- `scripts/kimi-auto-heartbeat.sh --interval 120` — start this background heartbeat as soon as you open the session so that `kimi-session-watchdog.sh` does not flag the session as stalled.
- `scripts/kimi-whisper-safe.sh` — a safe wrapper for audio transcription. See `docs/PLATFORM-COMPAT.md` for the optional dependencies `ffmpeg` and `openai-whisper`.

## Protective checks

Kimi reads its checks only from your personal configuration file. IWE setup and updates do not enable them. Enable them yourself from the workspace directory with one command. You need Python 3.11 or later. Preview the changes first:

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD" --dry-run
```

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD"
```

You do not need to repeat the command after every update. The configuration block lists only events: a Kimi action, the start of a conversation, and a message from you. The workspace files that come with the update determine which programs run for those events. **By enabling an event, you agree that an IWE update can add a new template program to that event without asking again.** The release notes list each new program. If your setup is outdated because you enabled it with release 0.44 or earlier, or because IWE needs a new event, `update.sh` and Kimi's session-opening step tell you what command to run. Neither changes your configuration file.

The command adds one block to each configuration file that exists: `~/.kimi/config.toml` for Kimi in the terminal and `~/.kimi-code/config.toml` for the VS Code extension. It saves the previous version beside each file. `--check` reports the setup status (exit codes: 0 — enabled, 1 — not enabled, 4 — outdated, 3 — cannot read the configuration file). `--remove` removes the block. The updater does not start a rollback to a release without Kimi checks while the block is enabled for this workspace. Otherwise, Kimi would reject every action there. The updater shows the `--remove` command to run before you roll back. After enabling the checks, restart Kimi. For the extension, reload the VS Code window. Then ask Kimi: “Run `bash .claude/scripts/guard-readiness.sh begin` and follow the instructions it prints.” The expected result is `ready`.

**Memory and style in Kimi Code.** The same command enables two more events in `~/.kimi-code/config.toml` for the VS Code extension with Kimi Code 0.11 or later. When a new conversation starts in the workspace, Kimi receives a pointer to your memory (`memory/MEMORY.md`). Before your message, it receives conversational style rules, just as Claude does. The Kimi check uses the template's style text. It does not run code from a subscribed language style pack because the check runs outside the Kimi sandbox. The model receives both texts as hidden context, so neither appears on screen. If there is no memory file, the conversation starts as usual. When you resume an existing conversation, Kimi does not receive the memory pointer again. After a long conversation is compacted, the pointer may drop out of context. Kimi then reads `memory/MEMORY.md` as directed by `AGENTS.md`. Kimi in the terminal (Kimi CLI 1.43, which also runs Kimi peer sessions) does not pass check output to the model, so `~/.kimi/config.toml` gets only the protective checks. IWE logs your messages for consent checks only in Kimi Code. In peer sessions, another agent writes messages to terminal Kimi, and the log would otherwise record those messages as yours.

**What the checks cover** inside the workspace: irreversible commands, exposure of secrets, reads of files containing secrets, edits to platform files and the checks themselves, rehearsal mode, and whether a session is open before a commit or push.

**What these checks do not cover:**
- Kimi does not run checks on MCP calls or SQL that handles personal data.
- The commit and push check looks at agent markers, not conversation markers. An open session or a marker for an approved housekeeping task, such as week or month closing, can let a commit or push proceed from another Kimi conversation. Day Open and Day Close markers are exceptions: only the Kimi conversation that sets one can use it to commit. This prevents accidental authorization, not deliberate edits to the marker file. The day skills set and clear these markers through the protective check. Without the check, the skill stops and waits for your go-ahead. To clear a marker left by an earlier version or an interrupted conversation, run `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-close --agent kimi` in the terminal. For Day Open, use `day-open` instead. If the marker is registered to Claude Code because you started Kimi without `export IWE_AGENT=kimi`, use `--agent claude-code` instead.
- The checks do not run for a Kimi conversation that starts outside the workspace, except for commands and files that explicitly name the workspace path.
- Kimi blocks an action only when a check explicitly rejects it. If Kimi does not run the check or the check times out, the action proceeds. This is not a security boundary.
- The shell command check blocks references to Kimi's configuration files (`~/.kimi/config.toml`, `~/.kimi-code/config.toml`) only when the path is written literally. Other forms of the same path pass without warning: a double slash, `/./`, quotation marks within the path, `..`, a pattern with `?` or `*`, `"$HOME"/…`, or using `cd` to enter the directory and then reading by filename. A shell command can therefore read keys from the file or modify it, for example by removing the configuration block and disabling the checks. Kimi's read tools (`ReadFile`, `Read`, `Grep`) can read the file even when the path is written literally. Kimi's write tools reject writes to the file regardless of how the path is written. Do not rely on this check to protect either your keys or the checks themselves.
- Run the readiness command yourself to verify the VS Code extension. The template's live check covers only Kimi in the terminal.
- The checks are tied to the workspace path. If you rename or move the workspace, Kimi continues without the checks and gives no warning. Run the setup command again.
- The checks do not cover new Kimi write tools until the template recognizes them. Repeat the readiness check after updating Kimi.
- Kimi rejects actions that Claude Code would ask you to confirm, such as `git log > file`. Run these commands yourself.
- The checks are not available on Windows.

## Handoff with Claude

When Kimi and Claude pass a task between them, use one of the methods in `docs/inter-agent-handoff.md`:

- **Git commits + `Co-Authored-By`** — for tasks that take more than 30 minutes:

  ```bash
  git commit -m "feat: ..." \
    --trailer "Co-Authored-By: Kimi <noreply@moonshot.ai>" \
    --trailer "Co-Authored-By: Claude <noreply@anthropic.com>"
  ```

- **A `.handoff.md` file** — for quick iterations of 5–15 minutes.
- **Branch-based relay** — for complex tasks involving several agents.

## Troubleshooting

1. Check the path in `extra_skill_dirs`. It must point to your repository's `.claude/skills` directory.
2. Make sure `merge_all_available_skills = true`.
3. Restart the Kimi Code window.
4. Check that Claude CLI is installed (`which claude`).
5. Check the peer session log in `sessions/00-index.md`.

## Related documents

- `AGENTS.md` — rules for all agents.
- `docs/inter-agent-handoff.md` — passing context between agents.
- `.claude/skills/kimi-peer-writer/SKILL.md` — Kimi as writer.
- `.claude/skills/peer-conversation/SKILL.md` — Kimi as peer partner.
- `docs/skills-catalog.md` and `docs/scripts-catalog.md` — skill and script catalogs.

