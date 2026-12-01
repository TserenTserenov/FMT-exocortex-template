# IWE Portability

> Read this file if: you are not on macOS, you do not use Claude Code,
> or you want to understand whether you need to change a specific section of the instructions.

---

## Quick answer: look at the layer

IWE is divided into three layers. The layer determines how tightly a rule is bound to the platform:

| Layer | Where | Platform dependency |
|-------|-------|---------------------|
| **L1** — platform | CLAUDE.md §1–7, `.claude/hooks/`, `.claude/skills/` | **Bound to Claude Code and macOS** |
| **L2** — staging | CLAUDE.md §8 | Partially specific |
| **L3** — personal | `extensions/`, `params.yaml`, CLAUDE.md §9 | **Universal — your logic** |

**Rule:** when you encounter an instruction, check which layer it lives in. L3 does not need changes. L1 requires changes when you switch platforms.

---

## Kimi Code (VS Code)

**Works out of the box — no additional configuration needed.**

1. Install the Kimi Code extension in VS Code.
2. Open the forked repository — Kimi automatically picks up `AGENTS.md` from the root.
3. Work as usual: Kimi reads all instructions from `AGENTS.md`.

**Customization for Kimi:** place your instructions in `extensions/` or in `AGENTS-agent-blocks.md`. They will appear in `AGENTS.md` after you run `bash scripts/sync-agent-instructions.sh`. Do not edit `AGENTS.md` manually — it will be overwritten.

**Skills and checks for Kimi:** IWE Skills connect through `extra_skill_dirs` (`docs/KIMI-SETUP.md`, "IWE Skill Configuration"). The template does not connect protective checks (hooks) to Kimi: verify the file list yourself before submitting changes.

---

## Codex (OpenAI)

1. Open your IWE working folder in Codex (the ChatGPT app with Codex or the VS Code extension) — Codex reads `AGENTS.md`.
2. Enable checks: trust the project and trust the checks (`/hooks`), then verify readiness — `docs/CHATGPT-CODEX-SETUP.md`, "Protective Checks". Without these permissions, Codex operates without checks and does not warn you.
3. Skills marked for Codex are placed in `.agents/skills` by installation and updates (`docs/AGENT-VENDOR-SETUP.md`, Step 5), including Day Open and Day Close.

What works in Codex, Kimi, and Claude Code — see the table in `docs/AGENT-VENDOR-SETUP.md`, "First Day with a New Agent".

---

## Hermes Agent

Two ways to connect aisystant MCP — choose whichever is convenient:

**Option A — through the interface:**
1. Settings → MCP Servers → Add → aisystant.
2. Sign in through Ory (a browser will open).

**Option B — through CLI:**
```bash
hermes mcp login aisystant
```
If an OAuth error appears, run `hermes mcp update aisystant` or check `hermes --help mcp`.

After connecting, Hermes will automatically receive instructions through the `get_instructions` tool.

**Important:** Hermes does not read repository files directly (unlike Claude Code and Kimi Code). It receives all instructions through MCP, not from `CLAUDE.md` or `AGENTS.md`.

---

## What depends on Claude Code

If you use Cursor, Copilot, Gemini, or another assistant (not Codex, not Kimi, and not Hermes) — the following L1 components require replacement or adaptation:

- **CLAUDE.md format** — read by Claude Code at startup. Codex and Kimi read `AGENTS.md` (already in the template). Other assistants use different formats (`.cursorrules`, system prompt, etc.)
- **`.claude/hooks/`** — events (pre-commit, post-tool) — a Claude Code CLI mechanism; for Codex, `.codex/hooks.json` connects ten protective checks from them
- **Skills and slash commands** (`/day-open`, `/ke`, `/archgate`) — internal to Claude Code; Codex and Kimi connect Skills their own way (see above)
- **MCP servers** — Hermes supports them. Other assistants — depends on the implementation.
- **Model selection** (Opus / Sonnet / Haiku) — specific to the Anthropic API

**What transfers without changes:** ORZ protocols as concepts, Pack/DS/Base architecture, memory and capture logic, everything in `extensions/` and `params.yaml`.

---

## What depends on macOS

If you are on Linux or Windows (WSL) — the following L1 components require replacement:

| Component | macOS | Linux / WSL |
|-----------|-------|-------------|
| Automation timers | `launchd` + `.plist` | `systemd` timer or `cron` |
| Laptop wake | `pmset repeat wakeorpoweron` | `rtcwake` / `WakeSystem=true` |
| `/transcribe` transcription | MLX Whisper (Apple Silicon) | Requires model replacement |
| Paths | `~/Library/LaunchAgents`, Homebrew paths | Standard Linux paths |

`setup.sh` detects the OS automatically and skips macOS steps on Linux. Technical details for contributors: [PLATFORM-COMPAT.md](PLATFORM-COMPAT.md).

---

## What is universal (do not change)

Regardless of platform and AI assistant — the following works without changes:

- **ORZ fractal** (Opening → Work → Closing) — a principle, not a tool
- **Pack / DS / Base architecture** — organization of knowledge in files
- **Memory and Capture** — knowledge capture logic
- **Protocols** (Day Open, Week Close, Strategy Session) — as concepts
- **All of L3:** `extensions/`, `params.yaml`, personal Distinctions

---

## How to adapt to another platform

1. Transfer L3 (`extensions/`, `params.yaml`) without changes — this is your logic
2. Rewrite L1 to match the new assistant's format (system prompt, `.cursorrules`, etc.)
3. Protocol concepts (ORZ, Pack, capture) — describe them in the new format: they are platform-neutral

---

## Adding support for a new agent

> For developers who want to integrate an agent not yet listed here.

IWE is not tied to a specific LLM or agent. Any agent that satisfies the minimum contract will work with IWE without changes to Pack, protocols, or L3.

### Minimum contract

| Requirement | Why | Level |
|---|---|---|
| Reads an instruction file from the project | CLAUDE.md / AGENTS.md / system prompt | **Required** |
| Tool use: edits files, runs commands | code changes, protocol scripts | **Required** |
| MCP support | aisystant cloud: knowledge, Persona, Digital Twin | Optional |
| Headless / CLI mode | automations (cron, hooks) | Optional |

Without MCP the agent operates autonomously — only the cloud knowledge layer is lost.
Without headless mode — manual launch instead of a schedule.

### How to add an adapter

1. **Create an instruction file** — an adapter for the agent to read. Examples:
   - Claude Code reads `CLAUDE.md`
   - Kimi Code reads `AGENTS.md` (generated from CLAUDE.md by the `sync-agent-instructions.sh` script)
   - Hermes receives instructions through MCP `get_instructions`
   - Cursor — `.cursorrules`, Copilot — system prompt through `.github/copilot-instructions.md`

2. **Add the agent to `setup.sh`** — include the CLI command name in `AI_CLI_CANDIDATES` (via env or hardcoded in the script).

3. **Document it** — add a section to this file (PORTABILITY.md) following the same pattern as Kimi Code and Hermes Agent above.

4. **A pull request is welcome** — if you want to add the agent for all IWE users.

---

*Last updated: 2026-06-04*

