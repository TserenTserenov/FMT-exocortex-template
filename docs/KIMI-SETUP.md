---
scope: IWE
status: active
title: Connecting Kimi to IWE
updated: 2026-06-17
---

# Connecting Kimi to IWE

> For: A pilot who forks `IWE` and wants to work with IWE through Kimi Code.
> Time: ~15 minutes.
> Sources of truth: `AGENTS.md`, `.claude/skills/kimi-peer-writer/SKILL.md`, `.claude/skills/peer-conversation/SKILL.md`.

## What you get

- Kimi Code reads `AGENTS.md` and applies IWE rules when you open the Repository.
- Kimi sees IWE Skills such as `/kimi-peer-writer` and `/peer-conversation`.
- You can start peer sessions with Kimi as the writer or Peer partner.

## Prerequisites

- VS Code.
- The **Kimi Code** extension (Moonshot AI).
- A fork of `IWE` cloned to your machine.
- **Claude Code CLI** (`claude`). Kimi needs it to call Claude during peer sessions.

Check that `claude` is available:

```bash
which claude
```

If the command returns nothing, install Claude Code CLI before starting a peer session.

## How Kimi learns the IWE rules

Kimi Code automatically reads the root `AGENTS.md` file when you open the Repository in VS Code. The file covers:

- WP Gate — the routine for starting each task.
- Git staging rules.
- Response style for the pilot.
- Rules for commits that Kimi contributes to.
- Coordination through MCP Gateway.

Put Kimi-specific customizations in `extensions/` or `AGENTS-agent-blocks.md`.

## Setting up IWE Skills

**Kimi Code 0.11 and later (VS Code extension).** Kimi Code looks for project Skills only in `<workspace>/.kimi-code/skills` and `<workspace>/.agents/skills`. It does not read `.claude/skills`. IWE setup and updates add links to `.kimi-code/skills` for Skills whose `runs_on` field includes `kimi`. They add Codex Skill links to `.agents/skills`. Kimi Code also reads that directory, so every Codex Skill lists Kimi as well. No manual setup is needed. Open the IWE workspace itself in VS Code. Kimi Code searches for Skills from the nearest directory at or above the open folder that contains `.git`. If you open a separate Repository, such as your strategy Repository, IWE Skills are not available there. To check, start a new conversation and ask Kimi, "Which IWE Skills can you run?" The answer lists Skills from the Project section. To rebuild the links manually, run `python3 scripts/skill_links.py --workspace ~/IWE --agent kimi` from the Template directory. The Script backs up old Skill copies that occupy the link locations only if you opt in with `--adopt` (see `docs/AGENT-VENDOR-SETUP.md`).

**Kimi in the terminal (Kimi CLI 1.43).** Kimi looks for Skills in `~/.kimi/skills/` and `<git-root>/.kimi/skills/`. Add IWE Skills manually. Open `~/.kimi/config.toml` and add the path to your Repository's `.claude/skills` directory to the `extra_skill_dirs` array:

```toml
merge_all_available_skills = true
extra_skill_dirs = [
  "/path/to/IWE/.claude/skills",
  # Other paths already in the array, if any
]
```

Important:

- `~/.kimi/config.toml` is a personal file on your machine. **Do not commit it** to the Repository.
- If `extra_skill_dirs` already contains paths, such as the path to `.kimi/skills` in your governance Repository, **add** the new path without replacing the existing ones.
- Use the path to `.claude/skills` **in your Repository**, not the path to `.kimi/skills`. These are different directories.
- If the path contains spaces or special characters, enclose it in quotes.
- After saving the file, restart the Kimi Code window or refresh the Skill list.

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

   In Kimi chat, enter:

   ```
   /kimi-peer-writer --list
   ```

   If the Skill is available, you see the peer session log from `sessions/00-index.md`.

If `/kimi-peer-writer --list` does not work, check that `extra_skill_dirs` points to `.claude/skills` and that `merge_all_available_skills = true`.

## Operating modes

### Kimi = writer, Claude = Peer partner

Skill: `/kimi-peer-writer` (`.claude/skills/kimi-peer-writer/SKILL.md`).

Triggers:

- "Start a peer session"
- "Work together with Claude"
- "With Claude"
- "Bring in Claude"
- Slash command `/peer-writer`

Kimi starts the Session, writes its initial position, and calls Claude through `scripts/claude-peer-adapter.sh`. Kimi and Claude take turns until they reach consensus. Kimi implements the result if the pilot approves.

### Kimi = Peer partner, Claude = writer

Skill: `/peer-conversation` (`.claude/skills/peer-conversation/SKILL.md`).

Triggers:

- "Start a peer session"
- "Peer session"
- Slash command `/peer-conversation`

Claude starts the Session and calls Kimi through `scripts/kimi-peer-adapter.sh`.

### Kimi standalone (without Claude)

Kimi works without a Peer partner for scheduled headless tasks (`kimi-wp-queue.sh`) or manually started standalone Sessions.

- `scripts/session-guard.sh open --wp WP-N --task "..." --agent kimi` — opens the required Session before any edits.
- `scripts/kimi-standalone-preflight.sh` — blocks work unless a Session is open and current. `IWE_SESSION_STALE_THRESHOLD` sets the staleness threshold (default: 30 minutes).
- `scripts/kimi-auto-heartbeat.sh --interval 120` — starts a background heartbeat as soon as the Session opens so `kimi-session-watchdog.sh` does not treat it as stalled.
- `scripts/kimi-whisper-safe.sh` — provides a safe wrapper for audio transcription (see `docs/PLATFORM-COMPAT.md`; optional dependencies: `ffmpeg` and `openai-whisper`).

## Protective checks

Kimi reads its checks only from your personal settings files, so IWE setup and updates do not install them. Run the installer from the workspace (requires Python 3.11 or later). Preview the changes first:

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD" --dry-run
```

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD"
```

The command adds one block to each settings file that exists: `~/.kimi/config.toml` for Kimi in the terminal and `~/.kimi-code/config.toml` for the VS Code extension. It saves the previous version alongside each file. Use `--check` to see whether the block is installed and `--remove` to remove it. The updater blocks a rollback to a Release without Kimi checks while the block is active for this workspace. Otherwise, Kimi would refuse every action there. The updater displays the `--remove` command to run before rolling back. After installation, restart Kimi. For the extension, reload the VS Code window. Then ask Kimi: "Run `bash .claude/scripts/guard-readiness.sh begin` and follow the instructions it prints." The expected result is `ready`.

**Memory and style in Kimi Code.** The same command adds two more checks to `~/.kimi-code/config.toml` for the VS Code extension with Kimi Code engine 0.11 or later. When you start a new conversation in the workspace, Kimi receives a pointer to your Memory (`memory/MEMORY.md`). Before each message, it receives the conversation style rules, as Claude does. The Kimi check uses the Template's style text. It does not execute code from the signed language style Pack because the check runs outside the Kimi sandbox. Both texts reach the model as hidden context and do not appear on screen. If there is no Memory file, the conversation starts as usual. When you resume a conversation, the check does not send the Memory pointer again. Compaction in a long conversation can drop the pointer. If that happens, Kimi reads `memory/MEMORY.md` as directed by `AGENTS.md`. Kimi in the terminal (Kimi CLI 1.43, which also runs peer sessions with Kimi) does not pass check output to the model, so the installer adds only the protective checks to `~/.kimi/config.toml`.

**What the checks cover** in the workspace: irreversible commands, printing secrets, reading files that contain secrets, editing Platform files or the checks themselves, rehearsal mode, and requiring an open Session for commits and pushes.

**What these checks do not do:**
- Kimi does not run checks on MCP calls or on SQL involving personal data.
- The commit and push check uses markers tied to the agent, not the conversation. An open Session or a marker from a fixed list of housekeeping actions (such as Week Close or month close) can allow a commit or push from another Kimi conversation. Day Open and Day Close markers are the exception: they allow commits only from the Kimi conversation that sets them. This prevents accidental passage through the check, not deliberate edits to the marker file. The daily Skills set and clear their own markers through the protective check. Without the check, the Skill stops and continues only if you tell it to. To clear a marker left by an earlier version or an interrupted conversation, run `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-close --agent kimi` in the terminal. For Day Open, use `day-open` instead. If the marker belongs to Claude Code because you started Kimi without `export IWE_AGENT=kimi`, use the same command with `--agent claude-code`.
- The checks do not cover Kimi conversations that start outside the workspace, except for commands and files that explicitly include the workspace path.
- Kimi blocks an action only when a check explicitly denies it. If Kimi does not run the check or the check exceeds Kimi's time limit, Kimi allows the action. This is not a security boundary.
- The shell command check blocks references to Kimi settings files (`~/.kimi/config.toml`, `~/.kimi-code/config.toml`) only when the path matches literally. Other spellings of the same path pass without warning, including a double slash, `/./`, quotes within the path, `..`, a pattern containing `?` or `*`, `"$HOME"/…`, or using `cd` to enter the directory and then reading the file by name. A shell command can therefore read keys from the file or change it, for example by removing the block that enables the checks. Kimi's read tools (`ReadFile`, `Read`, `Grep`) can read the file even when the path matches literally. Kimi's write tools reject writes to the file regardless of how the path is written. Do not rely on this check to protect keys or the checks themselves.
- Run the readiness command yourself to verify the VS Code extension. The Template's live test covers only Kimi in the terminal.
- The checks are tied to the workspace path. If you rename or move the workspace, Kimi runs without the checks and does not warn you. Run the installer again.
- The checks do not cover new Kimi write tools until the Template recognizes them. Run the readiness check again after updating Kimi.
- Kimi denies actions that Claude Code would ask you to confirm, such as `git log > file`. Run those commands yourself.
- The checks are not available on Windows.

## Handoff with Claude

When you hand off a task between Kimi and Claude, use one of the mechanisms in `docs/inter-agent-handoff.md`:

- **Git commits + `Co-Authored-By`** — for tasks that take more than 30 minutes:

  ```bash
  git commit -m "feat: ..." \
    --trailer "Co-Authored-By: Kimi <noreply@moonshot.ai>" \
    --trailer "Co-Authored-By: Claude <noreply@anthropic.com>"
  ```

- **`.handoff.md` bridge file** — for quick iterations of 5–15 minutes.
- **Branch-based relay** — for complex tasks with multiple agents.

## Troubleshooting

1. Check the path in `extra_skill_dirs`. It must point to `.claude/skills` in your Repository.
2. Make sure `merge_all_available_skills = true`.
3. Restart the Kimi Code window.
4. Check that Claude CLI is installed (`which claude`).
5. Check the peer session log in `sessions/00-index.md`.

## Related documents

- `AGENTS.md` — rules for all agents.
- `docs/inter-agent-handoff.md` — context handoff between agents.
- `.claude/skills/kimi-peer-writer/SKILL.md` — Kimi as writer.
- `.claude/skills/peer-conversation/SKILL.md` — Kimi as Peer partner.
- `docs/skills-catalog.md` and `docs/scripts-catalog.md` — Skill and Script catalogs.

