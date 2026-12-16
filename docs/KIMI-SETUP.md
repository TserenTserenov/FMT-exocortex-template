---
scope: IWE
status: active
title: Connecting Kimi to IWE
updated: 2026-06-17
---

# Connecting Kimi to IWE

> Audience: pilots who fork the `IWE` template and want to work with IWE through Kimi Code.
> Time: ~15 minutes.
> Sources of truth: `AGENTS.md`, `.claude/skills/kimi-peer-writer/SKILL.md`, `.claude/skills/peer-conversation/SKILL.md`.

## What you get

- Kimi Code reads `AGENTS.md` and applies IWE rules when you open the Repository.
- Kimi can discover IWE Skills (`/kimi-peer-writer`, `/peer-conversation`, and others).
- You can start peer sessions with Kimi as the writer or Peer partner.

## Prerequisites

- VS Code.
- The **Kimi Code** extension (Moonshot AI).
- A fork of the `IWE` template cloned to your machine.
- **Claude Code CLI** (`claude`). Kimi needs it to call Claude in peer sessions.

Check that `claude` is available:

```bash
which claude
```

If the command returns nothing, install Claude Code CLI before starting peer sessions.

## How Kimi learns the IWE rules

Kimi Code automatically reads `AGENTS.md` at the Repository root when you open the Repository in VS Code. The file covers:

- WP Gate, the ritual for opening each task.
- Git staging rules.
- Response style for the pilot.
- Commit rules for work involving Kimi.
- Coordination through MCP Gateway.

Put Kimi-specific customizations in `extensions/` or `AGENTS-agent-blocks.md`.

## Setting up IWE Skills

**Kimi Code 0.11 and later (VS Code extension).** Kimi Code looks for project Skills only in `<workspace>/.kimi-code/skills` and `<workspace>/.agents/skills`. It does not read `.claude/skills`. IWE setup and updates place links in `.kimi-code/skills` for Skills that list `kimi` in the `runs_on` header. They place Codex links in `.agents/skills`. Kimi Code also reads that directory, so each Codex Skill is marked for Kimi as well. No manual setup is needed. Open the IWE workspace itself in VS Code. Kimi Code searches upward for the nearest directory with `.git` and looks for Skills there. If you open a Repository separately, such as your strategy Repository, the IWE Skills are not available. To check, start a new conversation and ask Kimi, "Which IWE Skills can you run?" The response lists Skills from the Project section. To rebuild the links manually, run `python3 scripts/skill_links.py --workspace ~/IWE --agent kimi` from the template directory. If old Skill copies occupy the link locations, the script moves them to a Backup only if you opt in (`--adopt`, see `docs/AGENT-VENDOR-SETUP.md`).

**Kimi in the terminal (Kimi CLI 1.43).** Kimi CLI looks for Skills in `~/.kimi/skills/` and `<git-root>/.kimi/skills/`. You need to add IWE Skills manually. Open `~/.kimi/config.toml` and add the path to your Repository's `.claude/skills` directory to the `extra_skill_dirs` array:

```toml
merge_all_available_skills = true
extra_skill_dirs = [
  "/path/to/IWE/.claude/skills",
  # other paths, if already present
]
```

Important:

- `~/.kimi/config.toml` is a personal file on your machine. **Do not commit it** to the Repository.
- If `extra_skill_dirs` already contains paths, such as the path to `.kimi/skills` in your governance Repository, **add** the new path to the array. Do not replace the existing paths.
- The array must contain the path to `.claude/skills` in **your Repository**, not to `.kimi/skills`. These are different directories.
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

   Enter the following in Kimi chat:

   ```
   /kimi-peer-writer --list
   ```

   If the Skill is available, Kimi shows the peer session log from `sessions/00-index.md`.

If `/kimi-peer-writer --list` does not work, check that `extra_skill_dirs` points to `.claude/skills` and that `merge_all_available_skills = true`.

## Working modes

### Kimi = writer, Claude = Peer partner

Skill: `/kimi-peer-writer` (`.claude/skills/kimi-peer-writer/SKILL.md`).

Triggers:

- "Start a peer session"
- "Together with Claude"
- "With Claude"
- "Bring in Claude"
- Slash command `/peer-writer`

Kimi starts the session, writes its opening position, and calls Claude through `scripts/claude-peer-adapter.sh`. Kimi coordinates the turns until both agents agree, then implements the result if the pilot decides to proceed.

### Kimi = Peer partner, Claude = writer

Skill: `/peer-conversation` (`.claude/skills/peer-conversation/SKILL.md`).

Triggers:

- "Start a peer session"
- "Peer session"
- Slash command `/peer-conversation`

Claude starts the session and calls Kimi through `scripts/kimi-peer-adapter.sh`.

### Kimi standalone (without Claude)

Kimi works without a Peer partner for scheduled headless tasks (`kimi-wp-queue.sh`) or manual standalone sessions.

- `scripts/session-guard.sh open --wp WP-N --task "..." --agent kimi` — open a session before making edits.
- `scripts/kimi-standalone-preflight.sh` — hard gate: checks that the session is open and not stale. It stops work if either check fails. `IWE_SESSION_STALE_THRESHOLD` sets the threshold (30 minutes by default).
- `scripts/kimi-auto-heartbeat.sh --interval 120` — start this background heartbeat immediately after opening the session so `kimi-session-watchdog.sh` does not mark the session as stalled.
- `scripts/kimi-whisper-safe.sh` — safe wrapper for audio transcription (see `docs/PLATFORM-COMPAT.md`; optional dependencies: `ffmpeg` and `openai-whisper`).

## Safety checks

Kimi loads its checks only from your personal Configuration file. IWE setup and updates do not enable them. To enable them, run one command from your workspace. You need Python 3.11 or later. Preview the changes first:

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD" --dry-run
```

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD"
```

The command adds a block to `~/.kimi/config.toml` (Kimi in the terminal) and `~/.kimi-code/config.toml` (the VS Code extension), if those files exist. It saves a Backup next to each file it changes. `--check` shows whether the block is active, and `--remove` removes it. The updater does not start a rollback to a Release without Kimi checks while the block is active for this workspace. Otherwise, Kimi would deny every action in the workspace. The updater shows the `--remove` command to run before rolling back. After enabling the checks, restart Kimi (reload the VS Code window for the extension) and ask it: "Run `bash .claude/scripts/guard-readiness.sh begin` and follow the instructions it prints." The expected result is `ready`.

**Memory and style in Kimi Code.** The same command adds two more checks to `~/.kimi-code/config.toml` (VS Code extension with the Kimi Code 0.11 engine or later). When a new conversation starts in the workspace, Kimi receives a pointer to your Memory (`memory/MEMORY.md`). Before a message, Kimi receives conversational style rules, as Claude does. The Kimi check uses the template's style text. It does not run code from a subscribed language style Pack because the check runs outside Kimi's sandbox. Both texts go to the model as hidden context and do not appear on screen. If there is no Memory file, the conversation starts as usual. When you resume an existing conversation, Kimi does not receive the Memory pointer again. The pointer may drop out after compaction of a long conversation. If that happens, Kimi reads `memory/MEMORY.md` as instructed in `AGENTS.md`. Kimi in the terminal (Kimi CLI 1.43, which also runs peer sessions with Kimi) does not pass check output to the model, so the command installs only the protective checks in `~/.kimi/config.toml`.

**What the checks cover** inside the workspace: irreversible commands, output of secrets, reads of files containing secrets, edits to Platform files and to the checks themselves, and dry-run mode. The checks also require an open session for commits and pushes.

**What these checks do not cover:**
- The MCP call checks and the SQL check for personal data do not run in Kimi.
- The commit and push check uses agent markers, not conversation markers. It permits commits and pushes based on an open session or a housekeeping marker from a fixed list, even if the marker comes from another Kimi conversation. The list includes opening and closing the day, week, and month. Kimi does not clear its own Day Open or Day Close marker. While the marker remains, commits and pushes can proceed without a Work Product session. The marker's lifetime does not limit this behavior. After Day Open or Day Close, clear the marker yourself: `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-open --agent kimi` (after Day Close, use `day-close` instead). This command targets the right agent if you set `export IWE_AGENT=kimi` before starting Kimi. Otherwise, the marker belongs to Claude Code, does not let Kimi pass its commit check, and requires `--agent claude-code` to clear it.
- The checks do not apply to a Kimi conversation that starts outside the workspace, except for commands and files that explicitly name the workspace path.
- Kimi blocks an action only when a check explicitly denies it. If Kimi does not run the check or the check exceeds Kimi's time limit, Kimi allows the action. This is not a security boundary.
- The shell command check for Kimi Configuration files (`~/.kimi/config.toml`, `~/.kimi-code/config.toml`) blocks only literal path matches. Other spellings of the same path pass silently: a double slash, `/./`, quotes within the path, `..`, a pattern with `?` or `*`, `"$HOME"/…`, or using `cd` to enter the directory and reading the file by its short name. A shell command can therefore read keys from the file or change it. For example, it can remove the block that enables the checks, disabling them. Kimi's read tools (`ReadFile`, `Read`, `Grep`) can read the file even when the path is literal. Kimi's write tools reject writes to the file regardless of how the path is written. Do not rely on this check to protect either the keys or the checks themselves.
- Run the readiness command yourself to verify the VS Code extension. The template's live check covers only Kimi in the terminal.
- The checks bind to the workspace path. If you rename or move the workspace, Kimi silently runs without the checks. Run the installation command again.
- The checks do not cover new Kimi write tools until the template recognizes them. Repeat the readiness check after updating Kimi.
- Where Claude Code would ask for confirmation (for example, `git log > file`), Kimi receives a denial. Run the command yourself.
- These checks are not available on Windows.

## Handoff with Claude

When handing off a task between Kimi and Claude, use one of the mechanisms in `docs/inter-agent-handoff.md`:

- **Git commits + `Co-Authored-By`** — for tasks >30 min:

  ```bash
  git commit -m "feat: ..." \
    --trailer "Co-Authored-By: Kimi <noreply@moonshot.ai>" \
    --trailer "Co-Authored-By: Claude <noreply@anthropic.com>"
  ```

- **`.handoff.md` handoff file** — for a quick 5–15 min Iteration.
- **Branch-based relay** — for complex tasks with multiple agents.

## Troubleshooting

1. Check the path in `extra_skill_dirs`. It must point to `.claude/skills` in your Repository.
2. Make sure `merge_all_available_skills = true`.
3. Restart the Kimi Code window.
4. Check that Claude CLI is installed (`which claude`).
5. Check the peer session log: `sessions/00-index.md`.

## Related documents

- `AGENTS.md` — rules for all agents.
- `docs/inter-agent-handoff.md` — context handoff between agents.
- `.claude/skills/kimi-peer-writer/SKILL.md` — Kimi as writer.
- `.claude/skills/peer-conversation/SKILL.md` — Kimi as Peer partner.
- `docs/skills-catalog.md` and `docs/scripts-catalog.md` — Skill and Script catalogs.

