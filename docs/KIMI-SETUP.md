---
scope: IWE
status: active
title: Connecting Kimi to IWE
updated: 2026-06-17
---

# Connecting Kimi to IWE

> For: Pilots who fork `IWE` and want to work with IWE through Kimi Code.
> Time: ~15 minutes.
> Sources of truth: `AGENTS.md`, `.claude/skills/kimi-peer-writer/SKILL.md`, `.claude/skills/peer-conversation/SKILL.md`.

## What you get

- Kimi Code reads `AGENTS.md` and applies IWE rules when you open the repository.
- Kimi can find IWE Skills (`/kimi-peer-writer`, `/peer-conversation`, and others).
- You can start peer sessions with Kimi as the writer or Peer partner.

## Prerequisites

- VS Code.
- The **Kimi Code** extension (Moonshot AI).
- A fork and local clone of `IWE`.
- **Claude Code CLI** (`claude`), which Kimi needs to call Claude in peer sessions.

Check that `claude` is available:

```bash
which claude
```

If the command returns nothing, install Claude Code CLI before starting a peer session.

## How Kimi learns the IWE rules

Kimi Code automatically reads `AGENTS.md` from the repository root when you open the repository in VS Code. The file covers:

- WP Gate — the ritual for opening each task.
- Git staging rules.
- The style Kimi uses when replying to the pilot.
- Rules for commits that Kimi contributes to.
- Coordination through MCP Gateway.

Put Kimi-specific customizations in `extensions/` or `AGENTS-agent-blocks.md`.

## Configure IWE Skills

By default, Kimi Code looks for Skills in `~/.kimi/skills/` and `<git-root>/.kimi/skills/`. IWE Skills live in your repository's `.claude/skills/` directory, so you need to add that directory manually.

Open `~/.kimi/config.toml` and add the path to your repository's `.claude/skills` directory to the `extra_skill_dirs` array:

```toml
merge_all_available_skills = true
extra_skill_dirs = [
  "/path/to/IWE/.claude/skills",
  # Keep any existing paths here.
]
```

Important:

- `~/.kimi/config.toml` is a personal file on your machine. **Do not commit it** to the repository.
- If `extra_skill_dirs` already contains paths, such as the `.kimi/skills` directory in your governance repository, **add** the new path without replacing any existing entries.
- Use the path to `.claude/skills` in **your repository**, not `.kimi/skills`. These are different directories.
- Enclose the path in quotes if it contains spaces or special characters.
- After saving, reload the Kimi Code window or refresh the Skill list.

## Check the connection (smoke test)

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

   Enter this in the Kimi chat:

   ```
   /kimi-peer-writer --list
   ```

   If the Skill is available, Kimi shows the peer session log from `sessions/00-index.md`.

If `/kimi-peer-writer --list` does not work, check that `extra_skill_dirs` points to `.claude/skills` and that `merge_all_available_skills = true`.

## Operating modes

### Kimi = writer, Claude = Peer partner

Skill: `/kimi-peer-writer` (`.claude/skills/kimi-peer-writer/SKILL.md`).

Triggers:

- “Start a peer session”
- “Together with Claude”
- “With Claude”
- “Bring in Claude”
- Slash command `/peer-writer`

Kimi starts the session, writes its initial position, and calls Claude through `scripts/claude-peer-adapter.sh`. Kimi manages the turn loop until both agents agree. It implements the result if the pilot decides to proceed.

### Kimi = Peer partner, Claude = writer

Skill: `/peer-conversation` (`.claude/skills/peer-conversation/SKILL.md`).

Triggers:

- “Start a peer session”
- “Peer session”
- Slash command `/peer-conversation`

Claude starts the session and calls Kimi through `scripts/kimi-peer-adapter.sh`.

### Kimi standalone (without Claude)

Kimi works without a Peer partner for scheduled headless tasks (`kimi-wp-queue.sh`) or manually started standalone sessions.

- `scripts/session-guard.sh open --wp WP-N --task "..." --agent kimi` — open a session before making any edits.
- `scripts/kimi-standalone-preflight.sh` — a hard gate that stops work unless the session is open and current. The `IWE_SESSION_STALE_THRESHOLD` defaults to 30 minutes.
- `scripts/kimi-auto-heartbeat.sh --interval 120` — start the background heartbeat immediately after opening the session so that `kimi-session-watchdog.sh` does not treat the session as stuck.
- `scripts/kimi-whisper-safe.sh` — a safe wrapper for audio transcription (see `docs/PLATFORM-COMPAT.md`; optional dependencies: `ffmpeg`/`openai-whisper`).

## Guard checks

Kimi reads its guard settings only from your personal Configuration files. IWE setup and updates do not enable the guards. Enable them from your workspace with the command below. You need Python 3.11 or later. Run a dry run first:

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD" --dry-run
```

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD"
```

The command adds one block to each Configuration file it finds: `~/.kimi/config.toml` (terminal) and `~/.kimi-code/config.toml` (VS Code extension). It saves a Backup next to each file it changes. Use `--check` to see whether the block is present and `--remove` to remove it. The updater does not start a rollback to a Release without Kimi guards while the block is active for this workspace. Otherwise, Kimi denies every action in that workspace. The updater shows the `--remove` command to run before rolling back. After enabling the guards, restart Kimi. If you use the extension, reload the VS Code window. Ask Kimi: “Run `bash .claude/scripts/guard-readiness.sh begin` and follow the instructions it prints.” The expected result is `ready`.

**Memory and style in Kimi Code.** The same command adds two more checks to `~/.kimi-code/config.toml` for the VS Code extension with Kimi Code engine 0.11 or later. When you start a new conversation in the workspace, Kimi receives a pointer to your Memory (`memory/MEMORY.md`). Before a message, Kimi receives the same conversational style rules as Claude. The check supplies the style text from the Template. It runs outside the Kimi sandbox and does not execute code from the signed language style Pack. Kimi sends both texts to the model as hidden context. Neither appears on screen. If the Memory file is missing, the conversation starts as usual. When you resume an existing conversation, Kimi does not supply the Memory pointer again. Compaction can drop the pointer in a long conversation. If that happens, Kimi follows the instructions in `AGENTS.md` to read `memory/MEMORY.md`. Kimi in the terminal (Kimi CLI 1.43, which also runs peer sessions with Kimi) does not pass check output to the model. The installer therefore enables only the guards in `~/.kimi/config.toml`.

**What the guards check** in the workspace: irreversible commands, secret output, reads of files that contain secrets, edits to Platform files or the guards themselves, and rehearsal mode. They also check for an open session before a commit or push.

**What the guards do not cover:**
- Kimi does not use the checks for MCP calls or for SQL that involves personal data.
- The commit and push check reads markers for the agent, not for the conversation. An open session or an allowed housekeeping marker (for example, for opening or closing the day, week, or month) from another Kimi conversation can pass the check. Kimi does not clear its own Day Open or Day Close marker. While the marker remains, commits and pushes can pass without an open Work Product session. The marker's expiry does not prevent this. After Day Open or Day Close, clear the marker yourself: `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-open --agent kimi` (after Day Close, use `day-close` instead). This command uses the correct agent if you set `export IWE_AGENT=kimi` before starting Kimi. Otherwise, the marker belongs to Claude Code, does not let Kimi pass the commit check, and requires `--agent claude-code` to clear it.
- The guards do not check Kimi conversations that start outside the workspace, except for commands and files that explicitly reference the workspace path.
- Kimi blocks an action only if a check explicitly denies it. If Kimi does not run the check or the check times out, Kimi allows the action. This is not a security boundary.
- The shell command guard blocks references to Kimi Configuration files (`~/.kimi/config.toml`, `~/.kimi-code/config.toml`) only when the path matches literally. It silently accepts other spellings of the same path: a doubled slash, `/./`, quotes within the path, `..`, a glob with `?` or `*`, `"$HOME"/…`, or using `cd` to enter the directory and then reading by filename. A shell command can therefore read keys from the file or modify it, including removing the guard block and disabling the checks. Kimi's read tools (`ReadFile`, `Read`, `Grep`) can read the file even with the literal path. The guard blocks writes through Kimi's write tools regardless of path spelling. Do not rely on this check to protect either your keys or the guards themselves.
- Run the readiness command yourself to check the VS Code extension. The Template's live check covers only Kimi in the terminal.
- The guards use the workspace path. If you rename or move the workspace, Kimi runs without the guards and gives no warning. Run the install command again.
- A new Kimi write tool bypasses these checks until the Template recognizes it. Run the readiness check again after updating Kimi.
- Where Claude Code asks for confirmation, Kimi receives a denial instead. Run such commands yourself, for example, `git log > file`.
- The installer does not enable the guards on Windows.

## Handoff with Claude

When Kimi and Claude hand off a task, use one of the mechanisms in `docs/inter-agent-handoff.md`:

- **Git commits + `Co-Authored-By`** — for tasks that take more than 30 minutes:

  ```bash
  git commit -m "feat: ..." \
    --trailer "Co-Authored-By: Kimi <noreply@moonshot.ai>" \
    --trailer "Co-Authored-By: Claude <noreply@anthropic.com>"
  ```

- **`.handoff.md` handoff file** — for a quick iteration of 5–15 minutes.
- **Branch-based relay** — for complex tasks that involve multiple agents.

## Troubleshooting

1. Check the path in `extra_skill_dirs`. It must point to your repository's `.claude/skills` directory.
2. Confirm that `merge_all_available_skills = true`.
3. Reload the Kimi Code window.
4. Check that Claude Code CLI is installed (`which claude`).
5. Check the peer session log in `sessions/00-index.md`.

## Related documents

- `AGENTS.md` — rules for all agents.
- `docs/inter-agent-handoff.md` — context handoff between agents.
- `.claude/skills/kimi-peer-writer/SKILL.md` — Kimi as writer.
- `.claude/skills/peer-conversation/SKILL.md` — Kimi as Peer partner.
- `docs/skills-catalog.md` and `docs/scripts-catalog.md` — Skill and Script catalogs.

