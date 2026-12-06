---
scope: IWE
status: active
title: Connecting Kimi to IWE
updated: 2026-06-17
---

# Connecting Kimi to IWE

> Audience: a Creator who has forked the `IWE` and wants to work with IWE through Kimi Code.
> Time: ~15 minutes.
> Source-of-truth: `AGENTS.md`, `.claude/skills/kimi-peer-writer/SKILL.md`, `.claude/skills/peer-conversation/SKILL.md`.

## What you will get

- When you open the repository, Kimi Code reads `AGENTS.md` and applies IWE rules.
- Kimi sees IWE Skills (`/kimi-peer-writer`, `/peer-conversation`, and others).
- You can run peer Sessions where Kimi acts as the writer or Peer Partner.

## Prerequisites

- VS Code.
- The **Kimi Code** extension (Moonshot AI) installed.
- The `IWE` forked and cloned.
- **Claude Code CLI** (`claude`) installed — required for peer Sessions where Kimi calls Claude.

Verify that `claude` is available:

```bash
which claude
```

If the command returns nothing, install Claude Code CLI before starting peer Sessions.

## How Kimi learns IWE rules

The file `AGENTS.md` in the repository root is read by Kimi Code automatically when you open the repository in VS Code. It contains:

- WP Gate — the opening ritual for each task.
- Git-staging rules.
- Response Style toward the Creator.
- Commit rules when Kimi participates.
- Coordination through the MCP Gateway.

Customizations specific to Kimi go into `extensions/` or `AGENTS-agent-blocks.md`.

## Configuring IWE Skills

By default, Kimi Code looks for Skills in standard paths (`~/.kimi/skills/`, `<git-root>/.kimi/skills/`). IWE Skills live in `.claude/skills/` inside your repository, so you must connect them manually.

Open `~/.kimi/config.toml` and add the path to `.claude/skills` of your repository to the `extra_skill_dirs` array:

```toml
merge_all_available_skills = true
extra_skill_dirs = [
  "/path/to/IWE/.claude/skills",
  # other paths, if any already existed
]
```

Important:

- `~/.kimi/config.toml` is a personal file on your machine — do **not commit** it to the repository.
- If `extra_skill_dirs` already contains paths (for example, to `.kimi/skills` in your governance repository) — **add** the new path to the array; do not replace the existing entries.
- The array must contain the path to `.claude/skills` **in your repository**, not to `.kimi/skills`. These are different directories.
- If the path contains spaces or special characters, wrap it in quotes.
- After saving, restart the Kimi Code window or refresh the Skills list.

## Connection smoke test

Run three checks:

1. **Claude CLI is available**:

   ```bash
   which claude
   ```

2. **IWE Skill files are present**:

   ```bash
   ls /path/to/IWE/.claude/skills/kimi-peer-writer/SKILL.md
   ls /path/to/IWE/.claude/skills/peer-conversation/SKILL.md
   ```

3. **The Skill responds in Kimi Code**:

   In the Kimi chat, type:

   ```
   /kimi-peer-writer --list
   ```

   If the Skill is connected, you will see the peer Session log from `sessions/00-index.md`.

If `/kimi-peer-writer --list` did not work, verify that `extra_skill_dirs` points to `.claude/skills` and that `merge_all_available_skills = true`.

## Operating modes

### Kimi = writer, Claude = Peer Partner

Skill: `/kimi-peer-writer` (`.claude/skills/kimi-peer-writer/SKILL.md`).

Triggers:

- "start peer session"
- "together with Claude"
- "with Claude"
- "bring in Claude"
- slash `/peer-writer`

Kimi initiates the Session, writes the opening position, calls Claude via `scripts/claude-peer-adapter.sh`, runs the turn-loop until consensus, and — on the Creator's decision — implements the result.

### Kimi = Peer Partner, Claude = writer

Skill: `/peer-conversation` (`.claude/skills/peer-conversation/SKILL.md`).

Triggers:

- "start peer session"
- "peer session"
- slash `/peer-conversation`

Claude initiates the Session and calls Kimi via `scripts/kimi-peer-adapter.sh`.

### Kimi standalone (without Claude)

Kimi works alone, without a Peer Partner — for headless scheduled tasks (`kimi-wp-queue.sh`) or manual standalone Sessions.

- `scripts/session-guard.sh open --wp WP-N --task "..." --agent kimi` — mandatory Session open before making changes.
- `scripts/kimi-standalone-preflight.sh` — hard gate: checks that a Session is open and not stale (threshold `IWE_SESSION_STALE_THRESHOLD`, default 30 min); stops work if not.
- `scripts/kimi-auto-heartbeat.sh --interval 120` — background heartbeat immediately after the Session opens, so `kimi-session-watchdog.sh` does not treat the Session as hung.
- `scripts/kimi-whisper-safe.sh` — safe wrapper for audio transcription (see `docs/PLATFORM-COMPAT.md`, optional dependencies `ffmpeg`/`openai-whisper`).

## Safety checks

Kimi reads its checks only from your personal settings file, so IWE installation and updates do not connect them — you do that yourself, with one command from the working directory (requires Python 3.11 or later):

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD" --dry-run
```

```bash
python3 IWE/setup/install-kimi-guards.py --workspace "$PWD"
```

The command adds one block to `~/.kimi/config.toml` (Kimi in the terminal) and `~/.kimi-code/config.toml` (VS Code extension), whichever files exist, and saves a copy of the previous version alongside each. `--check` shows whether the checks are connected; `--remove` removes the block. Rolling back to a Release that does not include Kimi checks will not proceed while the block is connected to this directory — otherwise Kimi would refuse any action inside it; the command will print the `--remove` command you must run before rolling back. After that, restart Kimi (for the extension, reload the VS Code window) and ask it: "Run `bash .claude/scripts/guard-readiness.sh begin` and do what it prints." The expected result is `ready`.

**What is checked** inside the working directory: irreversible commands, secrets output, reading files that contain secrets, editing platform files and the checks themselves, rehearsal mode, commit and push only when a Session is open.

**What this protection does not do:**
- MCP call checks and SQL checks involving personal data are not connected to Kimi.
- The commit-and-push check looks at agent markers, not conversation markers: it passes both an open Session and a housekeeping marker from the closed list (Day Open, Day Close, week, month, and others) from another Kimi conversation. Kimi does not remove its own Day Open or Day Close marker by itself, and while that marker is active, commit and push proceed without a Work Product Session; the marker's age does not limit this. After Day Open or Day Close, remove the marker yourself: `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-open --agent kimi` (after Day Close — the same with `day-close`). This is the marker name when `export IWE_AGENT=kimi` is set before starting Kimi; without it, the marker is recorded under Claude Code, Kimi's commit check is not opened, and removal uses `--agent claude-code`.
- A Kimi conversation started outside the working directory is not checked (except for commands and files where the working directory path is named explicitly).
- Kimi blocks an action only on an explicit check refusal. If Kimi did not run the check itself or the check exceeded its time limit, the action is permitted. This is not a security boundary.
- The shell-command block that names a Kimi settings file (`~/.kimi/config.toml`, `~/.kimi-code/config.toml`) triggers only on the literal path spelling. Any other spelling of the same file passes silently: double slash, `/./`, quotes inside the path, `..`, a glob with `?` or `*`, `"$HOME"/…`, a `cd` into the directory followed by a short filename read. As a result, a shell command can both read keys from that file and modify it — for example, remove the guard-connection block and thereby disable the checks. Kimi's read tools (`ReadFile`, `Read`, `Grep`) read this file without refusal even on the literal path. Write tools refuse to write this file regardless of spelling. Do not rely on this check to protect either secrets or the checks themselves.
- Verify the VS Code extension's operation yourself using the readiness command: the live template check covers only Kimi in the terminal.
- The checks are bound to the working directory path: if you rename or move the directory, Kimi silently works without them — rerun the connection command.
- A new write tool that appears in Kimi will not be checked until the template recognizes it: after updating Kimi, rerun the readiness check.
- Where Claude Code would ask for confirmation (for example, `git log > file`), Kimi receives a refusal: run such a command yourself.
- Does not connect on Windows.

## Handoff with Claude

When a task is handed off between Kimi and Claude, use one of the mechanisms from `docs/inter-agent-handoff.md`:

- **Git commits + `Co-Authored-By`** — for tasks longer than 30 minutes:

  ```bash
  git commit -m "feat: ..." \
    --trailer "Co-Authored-By: Kimi <noreply@moonshot.ai>" \
    --trailer "Co-Authored-By: Claude <noreply@anthropic.com>"
  ```

- **`.handoff.md` bridge file** — for quick iterations of 5–15 minutes.
- **Branch-based relay** — for complex tasks involving multiple agents.

## Troubleshooting

1. Check the path in `extra_skill_dirs` — it must point to `.claude/skills` in your repository.
2. Confirm that `merge_all_available_skills = true`.
3. Restart the Kimi Code window.
4. Verify that the `claude` CLI is installed (`which claude`).
5. Review the peer Session log: `sessions/00-index.md`.

## Related documents

- `AGENTS.md` — rules for all agents.
- `docs/inter-agent-handoff.md` — context handoff between agents.
- `.claude/skills/kimi-peer-writer/SKILL.md` — Kimi as writer.
- `.claude/skills/peer-conversation/SKILL.md` — Kimi as Peer Partner.
- `docs/skills-catalog.md` and `docs/scripts-catalog.md` — Skill and Script catalogs.

