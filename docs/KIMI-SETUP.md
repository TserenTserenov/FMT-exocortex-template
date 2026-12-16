---
scope: IWE
status: active
title: Connecting Kimi to IWE
updated: 2026-06-17
---

# Connecting Kimi to IWE

> Audience: pilots who fork `IWE` and want to work with IWE through Kimi Code.
> Time: ~15 minutes.
> Sources of truth: `AGENTS.md`, `.claude/skills/kimi-peer-writer/SKILL.md`, `.claude/skills/peer-conversation/SKILL.md`.

## What you get

- Kimi Code reads `AGENTS.md` and applies the IWE rules when you open the repository.
- Kimi can access IWE Skills (`/kimi-peer-writer`, `/peer-conversation`, and others).
- You can start peer sessions with Kimi as the writer or Peer partner.

## Prerequisites

- VS Code.
- The **Kimi Code** extension (Moonshot AI).
- A local clone of your `IWE` fork.
- **Claude Code CLI** (`claude`). Kimi needs it to call Claude in peer sessions.

Check that `claude` is available:

```bash
which claude
```

If the command returns nothing, install Claude Code CLI before starting a peer session.

## How Kimi learns the IWE rules

Kimi Code automatically reads `AGENTS.md` at the repository root when you open the repository in VS Code. The file covers:

- WP Gate: the ritual for starting each task.
- Git staging rules.
- How to respond to the pilot.
- Rules for commits that Kimi contributes to.
- Coordination through MCP Gateway.

Put Kimi-specific customizations in `extensions/` or `AGENTS-agent-blocks.md`.

## Setting up IWE Skills

By default, Kimi Code looks for Skills in its standard locations (`~/.kimi/skills/`, `<git-root>/.kimi/skills/`). Your repository stores IWE Skills in `.claude/skills/`, so you need to add that directory manually.

Open `~/.kimi/config.toml` and add the path to your repository's `.claude/skills` directory to the `extra_skill_dirs` array:

```toml
merge_all_available_skills = true
extra_skill_dirs = [
  "/path/to/IWE/.claude/skills",
  # Keep any existing paths here
]
```

Important:

- `~/.kimi/config.toml` is a personal file on your machine. **Do not commit it** to the repository.
- If `extra_skill_dirs` already contains paths, such as the path to `.kimi/skills` in your governance repository, **add** the new path to the array. Do not replace the existing paths.
- Use the path to `.claude/skills` in **your repository**, not `.kimi/skills`. These are different directories.
- If the path contains spaces or special characters, enclose it in quotes.
- After saving, restart the Kimi Code window or refresh the Skill list.

## Checking the connection (smoke test)

Run three checks:

1. **Claude CLI is available**:

   ```bash
   which claude
   ```

2. **The IWE Skill files are in place**:

   ```bash
   ls /path/to/IWE/.claude/skills/kimi-peer-writer/SKILL.md
   ls /path/to/IWE/.claude/skills/peer-conversation/SKILL.md
   ```

3. **The Skill responds in Kimi Code**:

   Enter this command in Kimi chat:

   ```
   /kimi-peer-writer --list
   ```

   If the Skill is available, Kimi shows the peer session log from `sessions/00-index.md`.

If `/kimi-peer-writer --list` does not work, check that `extra_skill_dirs` points to `.claude/skills` and that `merge_all_available_skills = true`.

## Operating modes

### Kimi = writer, Claude = Peer partner

Skill: `/kimi-peer-writer` (`.claude/skills/kimi-peer-writer/SKILL.md`).

Triggers:

- “start a peer session”
- “together with Claude”
- “with Claude”
- “bring in Claude”
- Slash command `/peer-writer`

Kimi starts the session, writes its initial position, and calls Claude through `scripts/claude-peer-adapter.sh`. Kimi manages the exchange until both agents reach consensus, then implements the result if the pilot decides to proceed.

### Kimi = Peer partner, Claude = writer

Skill: `/peer-conversation` (`.claude/skills/peer-conversation/SKILL.md`).

Triggers:

- “start a peer session”
- “peer session”
- Slash command `/peer-conversation`

Claude starts the session and calls Kimi through `scripts/kimi-peer-adapter.sh`.

### Kimi standalone (without Claude)

Kimi works without a Peer partner on scheduled headless tasks (`kimi-wp-queue.sh`) or in manually started standalone sessions.

- `scripts/session-guard.sh open --wp WP-N --task "..." --agent kimi` — opens the required session before you make edits.
- `scripts/kimi-standalone-preflight.sh` — hard gate: checks that a session is open and has not gone stale (`IWE_SESSION_STALE_THRESHOLD`, 30 minutes by default). It stops work if either check fails.
- `scripts/kimi-auto-heartbeat.sh --interval 120` — starts a background heartbeat immediately after the session opens so `kimi-session-watchdog.sh` does not treat the session as stalled.
- `scripts/kimi-whisper-safe.sh` — safety wrapper for audio transcription (see `docs/PLATFORM-COMPAT.md`; optional dependencies: `ffmpeg`/`openai-whisper`).

## Safeguard checks

Kimi reads its checks only from your personal Configuration files. IWE installation and updates do not enable them. Run the installer from your working directory to enable them (requires Python 3.11 or later):

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD" --dry-run
```

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD"
```

The command adds one block to each Configuration file it finds: `~/.kimi/config.toml` for terminal Kimi and `~/.kimi-code/config.toml` for the VS Code extension. It saves a copy of the previous version alongside each file. `--check` shows whether the block is installed, and `--remove` removes it. The updater does not start a rollback to a Release without Kimi checks while the block is active for this directory. Otherwise, Kimi would reject every action in the directory. The updater shows the `--remove` command to run before rolling back. After enabling the checks, restart Kimi. For the extension, reload the VS Code window. Then ask Kimi: “Run `bash .claude/scripts/guard-readiness.sh begin` and follow the instructions it prints.” The expected result is `ready`.

**Memory and style in Kimi Code.** In `~/.kimi-code/config.toml` (the VS Code extension with Kimi Code engine 0.11 or later), the same command adds two more checks. At the start of a new conversation in the working directory, Kimi receives your Memory pointer (`memory/MEMORY.md`). Before each message, Kimi receives the conversational style rules, just as Claude does. The model receives both as hidden context. Neither appears on screen. If the Memory file is missing, the conversation starts as usual. Kimi does not receive the Memory pointer again when you resume an existing conversation. After Kimi compacts a long conversation, it may lose the pointer. In that case, Kimi follows the instructions in `AGENTS.md` and reads `memory/MEMORY.md`. Terminal Kimi (Kimi CLI 1.43, which also runs peer sessions with Kimi) does not pass check output to the model, so the installer adds only the safeguards to `~/.kimi/config.toml`.

**What the checks cover** inside the working directory: irreversible commands, secret disclosure, reads of files containing secrets, edits to Platform files and the checks themselves, rehearsal mode, and whether a session is open before a commit or push.

**What the safeguards do not cover:**
- They do not check MCP calls or SQL that handles personal data.
- The commit and push check looks for markers associated with the agent, not the conversation. An open session or a housekeeping marker from a closed list (for opening or closing the day, week, or month, among other operations) allows commits and pushes even if it comes from another Kimi conversation. Kimi does not clear its own Day Open or Day Close marker. While the marker remains, commits and pushes go through without a Work Product session, even after the marker expires. After Day Open, clear it yourself: `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-open --agent kimi` (after Day Close, use `day-close` instead). The marker belongs to Kimi if you set `export IWE_AGENT=kimi` before starting Kimi. Otherwise, it belongs to Claude Code, does not let Kimi pass the commit check, and requires `--agent claude-code` to clear.
- The checks do not apply to Kimi conversations that start outside the working directory, except for commands and files that explicitly reference the working directory path.
- Kimi blocks an action only if a check explicitly denies it. If Kimi does not run the check or the check times out, Kimi allows the action. This is not a security boundary.
- The shell command check blocks references to Kimi Configuration files (`~/.kimi/config.toml`, `~/.kimi-code/config.toml`) only when the path matches literally. Other spellings of the same path pass silently: a double slash, `/./`, quotes within the path, `..`, a glob with `?` or `*`, `"$HOME"/…`, or using `cd` to enter the directory and reading by filename. A shell command can therefore read keys from the file or modify it, for example by removing the block that enables the checks. Kimi's read tools (`ReadFile`, `Read`, `Grep`) can read the file even when the path matches literally. Kimi's write tools reject writes to the file regardless of how the path is spelled. Do not rely on this check to protect either your keys or the checks themselves.
- Run the readiness command yourself to verify the VS Code extension. The Template's live check covers only terminal Kimi.
- The checks depend on the working directory path. If you rename or move the directory, Kimi silently runs without them. Rerun the installer.
- The checks do not cover new Kimi write tools until the Template recognizes them. Repeat the readiness check after updating Kimi.
- When Claude Code would ask for confirmation (for example, for `git log > file`), Kimi denies the action. Run the command yourself.
- The safeguards are not available on Windows.

## Handoff with Claude

When you hand off a task between Kimi and Claude, use one of the mechanisms in `docs/inter-agent-handoff.md`:

- **Git commits + `Co-Authored-By`** — for tasks that take more than 30 minutes:

  ```bash
  git commit -m "feat: ..." \
    --trailer "Co-Authored-By: Kimi <noreply@moonshot.ai>" \
    --trailer "Co-Authored-By: Claude <noreply@anthropic.com>"
  ```

- **`.handoff.md` bridge file** — for quick iterations of 5–15 minutes.
- **Branch-based relay** — for complex tasks involving multiple agents.

## Troubleshooting

1. Check the path in `extra_skill_dirs`. It must point to your repository's `.claude/skills` directory.
2. Make sure `merge_all_available_skills = true`.
3. Restart the Kimi Code window.
4. Check that Claude CLI is installed (`which claude`).
5. Check the peer session log: `sessions/00-index.md`.

## Related documents

- `AGENTS.md` — rules for all agents.
- `docs/inter-agent-handoff.md` — context handoff between agents.
- `.claude/skills/kimi-peer-writer/SKILL.md` — Kimi as the writer.
- `.claude/skills/peer-conversation/SKILL.md` — Kimi as the Peer partner.
- `docs/skills-catalog.md` and `docs/scripts-catalog.md` — Skill and Script catalogs.

