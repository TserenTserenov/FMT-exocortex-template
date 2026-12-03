---
scope: IWE
status: active
title: Connecting Kimi to IWE
updated: 2026-06-17
---

# Connecting Kimi to IWE

> Who this is for: a pilot who has forked the `IWE` template and wants to work with IWE through Kimi Code.
> Time: ~15 minutes.
> Source-of-truth: `AGENTS.md`, `.claude/skills/kimi-peer-writer/SKILL.md`, `.claude/skills/peer-conversation/SKILL.md`.

## What you will get

- When you open the repository, Kimi Code will read `AGENTS.md` and apply IWE rules.
- Kimi will see IWE skills (`/kimi-peer-writer`, `/peer-conversation`, and others).
- You will be able to run peer sessions where Kimi acts as writer or peer partner.

## Prerequisites

- VS Code.
- The **Kimi Code** extension (Moonshot AI) installed.
- The `IWE` template forked and cloned.
- **Claude Code CLI** (`claude`) installed — required for peer sessions where Kimi calls Claude.

Verify that `claude` is available:

```bash
which claude
```

If the command returns nothing, install Claude Code CLI before starting peer sessions.

## How Kimi learns IWE rules

The `AGENTS.md` file at the repository root is read by Kimi Code automatically when you open the repository in VS Code. It contains:

- WP Gate — the opening ritual for every work item.
- Git staging rules.
- Response style toward the pilot.
- Commit rules involving Kimi.
- Coordination through the MCP Gateway.

Customizations specific to Kimi go into `extensions/` or `AGENTS-agent-blocks.md`.

## Setting up IWE skills

By default, Kimi Code looks for skills in standard paths (`~/.kimi/skills/`, `<git-root>/.kimi/skills/`). IWE skills live in `.claude/skills/` inside your repository, so you need to connect them manually.

Open `~/.kimi/config.toml` and add the path to `.claude/skills` in your repository to the `extra_skill_dirs` array:

```toml
merge_all_available_skills = true
extra_skill_dirs = [
  "/path/to/IWE/.claude/skills",
  # other paths, if any already exist
]
```

Important:

- `~/.kimi/config.toml` is a personal file on your machine — do **not commit** it to the repository.
- If `extra_skill_dirs` already contains paths (for example, to `.kimi/skills` in your governance repository) — **add** the new path to the array; do not replace existing entries.
- The array must point to `.claude/skills` in **your repository**, not to `.kimi/skills`. These are different directories.
- If the path contains spaces or special characters, enclose it in quotes.
- After saving, restart the Kimi Code window or refresh the skills list.

## Verifying the connection (smoke test)

Run three checks:

1. **Claude CLI is available**:

   ```bash
   which claude
   ```

2. **IWE skill files are present**:

   ```bash
   ls /path/to/IWE/.claude/skills/kimi-peer-writer/SKILL.md
   ls /path/to/IWE/.claude/skills/peer-conversation/SKILL.md
   ```

3. **The skill responds in Kimi Code**:

   In the Kimi chat, enter:

   ```
   /kimi-peer-writer --list
   ```

   If the skill is connected, you will see the peer session log from `sessions/00-index.md`.

If `/kimi-peer-writer --list` did not work, verify that `extra_skill_dirs` points to `.claude/skills` and that `merge_all_available_skills = true`.

## Working modes

### Kimi = writer, Claude = peer partner

Skill: `/kimi-peer-writer` (`.claude/skills/kimi-peer-writer/SKILL.md`).

Triggers:

- "start peer session"
- "together with Claude"
- "with Claude"
- "bring in Claude"
- slash `/peer-writer`

Kimi initiates the session, writes the opening position, calls Claude through `scripts/claude-peer-adapter.sh`, runs the turn-loop until consensus, and — at the pilot's decision — implements the result.

### Kimi = peer partner, Claude = writer

Skill: `/peer-conversation` (`.claude/skills/peer-conversation/SKILL.md`).

Triggers:

- "start peer session"
- "peer session"
- slash `/peer-conversation`

Claude initiates the session and calls Kimi through `scripts/kimi-peer-adapter.sh`.

### Kimi standalone (without Claude)

Kimi works alone, without a peer partner — for headless scheduled tasks (`kimi-wp-queue.sh`) or manual standalone sessions.

- `scripts/session-guard.sh open --wp WP-N --task "..." --agent kimi` — required session open before any edits.
- `scripts/kimi-standalone-preflight.sh` — hard gate: checks that the session is open and not stale (threshold `IWE_SESSION_STALE_THRESHOLD`, default 30 min); stops work if not.
- `scripts/kimi-auto-heartbeat.sh --interval 120` — background heartbeat immediately after session open, so `kimi-session-watchdog.sh` does not treat the session as hung.
- `scripts/kimi-whisper-safe.sh` — safe audio transcription wrapper (see `docs/PLATFORM-COMPAT.md`, optional dependencies `ffmpeg`/`openai-whisper`).

## Guard checks

Kimi reads its guard checks only from your personal settings file, so IWE installation and updates do not connect them — you do that yourself with one command from the working directory (requires Python 3.11 or newer):

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD" --dry-run
```

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD"
```

The command adds one block to `~/.kimi/config.toml` (Kimi in the terminal) and `~/.kimi-code/config.toml` (VS Code extension), whichever files exist; it saves a backup of the previous version alongside the original. `--check` shows whether the guards are connected; `--remove` removes the block. After that, restart Kimi (for the extension, reload the VS Code window) and ask it: "Run `bash .claude/scripts/guard-readiness.sh begin` and do what it prints." The expected result is `ready`.

**What is checked** inside the working directory: irreversible commands, secrets output, reading files with secrets, editing platform files and the guard checks themselves, rehearsal mode, commit and push only with an open session.

**What this protection does not do:**
- Guard checks for MCP calls and SQL with personal data are not connected to Kimi.
- A Kimi conversation started outside the working directory is not checked (except for commands and files where the working directory path is named explicitly).
- Kimi blocks an action only on an explicit guard refusal. If Kimi did not run the check itself, or the check did not complete within its time limit, the action is allowed. This is not a security boundary.
- Verify the VS Code extension's operation yourself using the readiness command: only Kimi in the terminal is covered by a live template check.
- Guard checks are bound to the working directory path: if you rename or move the directory, Kimi will silently operate without guards — run the connection command again.
- A new write tool that appears in Kimi will not be checked until the template recognizes it: after updating Kimi, run the readiness check again.
- Where Claude Code would ask for confirmation (for example, `git log > file`), Kimi receives a refusal — run such commands yourself.
- Does not connect on Windows.

## Handoff with Claude

When a task is handed off between Kimi and Claude, use one of the mechanisms from `docs/inter-agent-handoff.md`:

- **Git commits + `Co-Authored-By`** — for tasks longer than 30 minutes:

  ```bash
  git commit -m "feat: ..." \
    --trailer "Co-Authored-By: Kimi <noreply@moonshot.ai>" \
    --trailer "Co-Authored-By: Claude <noreply@anthropic.com>"
  ```

- **`.handoff.md` bridge file** — for fast iterations of 5–15 minutes.
- **Branch-based relay** — for complex tasks involving multiple agents.

## Troubleshooting

1. Check the path in `extra_skill_dirs` — it must point to `.claude/skills` in your repository.
2. Confirm that `merge_all_available_skills = true`.
3. Restart the Kimi Code window.
4. Verify that the `claude` CLI is installed (`which claude`).
5. Check the peer session log: `sessions/00-index.md`.

## Related documents

- `AGENTS.md` — rules for all agents.
- `docs/inter-agent-handoff.md` — context handoff between agents.
- `.claude/skills/kimi-peer-writer/SKILL.md` — Kimi as writer.
- `.claude/skills/peer-conversation/SKILL.md` — Kimi as peer partner.
- `docs/skills-catalog.md` and `docs/scripts-catalog.md` — skill and script catalogs.

