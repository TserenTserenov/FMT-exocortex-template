# IWE — Intellectual Work Environment

[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.42.2-blue.svg)](CHANGELOG.md)
[![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux%20%7C%20Windows%20(partial)-lightgrey.svg)]()

<img src="docs/assets/orz-cycle.svg" alt="Open, Work, Close — the same cycle at every scale: session, day, week" width="100%">

> The operating system for intellectual work. Your knowledge. Your experience. Your environment — runs on top of any AI platform.
>
> **Repository type:** `Base/Formats` (FMT) — distribution template. After forking it becomes your personal environment with AI agents.

---

## The Problem

AI assistants can generate text, code, and answers. Yet most users face the same problems:

- **Work context is scattered.** AI services may store conversations and project materials, but decisions and plans from other tools are not always available in the next session or to another agent.
- **Knowledge stays in your head.** You finish a course, read a book, solve a problem — but a month later you cannot reconstruct the reasoning.
- **AI replaces thinking instead of amplifying it.** You get an answer but do not become more competent. Without AI — back to zero.
- **No system.** Plans are in notes, tasks are in your head, knowledge is in chats. Everything is fragmented.
- **Time slips away.** It is unclear what you worked on, what you accomplished, where you are heading.

---

## The Solution: an IDE, but for Thinking

**IWE (Intellectual Work Environment)** is an intellectual work environment.

Just as an IDE combines an editor, compiler, and debugger into one environment for a developer — IWE combines knowledge, planning, and AI agents into one environment for thinking.

| IDE (for code) | IWE (for thinking) |
|---------------|-------------------|
| Editor → you write code | Exocortex → you capture knowledge |
| Compiler → checks syntax | Principles → verify correctness of decisions |
| Debugger → finds errors | ORZ protocols (Opening→Work→Closing) → find knowledge and context losses |
| Linter → improves quality | ArchGate → evaluates architectural decisions |
| Git → change history | Strategist → work history and planning |

> **Core principle: exoskeleton, not prosthetic.** IWE amplifies your thinking; it does not replace it. After every session you become more competent, not merely delivered a result. More: [principles-vs-skills.md](docs/principles-vs-skills.md).

## Key IWE Terms

| Term | What it is |
|------|-----------|
| **Exocortex** | Your external Memory — files containing plans, context, and conclusions that Claude reads in every session |
| **Pack** | A formalised knowledge base for your domain — the single source of truth for domain knowledge |
| **ORZ** | Opening → Work → Closing — a ritual for every session and every day that prevents context loss |
| **ArchGate** | Structured assessment of architectural decisions across 7 characteristics (instead of "I think this is good") |
| **Strategist** | An AI agent that automatically drafts day/week plans and tracks progress |
| **5 repository families** | Recommended structure for separating code, knowledge, and data — see below |


### 5 Repository Families

The Exocortex is not a single repository but a set with clear boundaries: code, domain knowledge, and personal data do not mix. `setup.sh` creates a minimal starting point (your own strategic repository + 3 base principles repositories); everything else is added as needed.

| Family | What it stores | Example name |
|---|---|---|
| Base (`ZP`/`FPF`/`SPF`/`FMT-*`) | Platform principles and formats — delivered ready to use | `ZP`, `FPF` |
| `PACK-*` | Formalised domain knowledge (source of truth) | `PACK-my-domain` |
| `DS-*` | Code, plans, courses — derived from Pack | `DS-strategy` |
| `PD-*` | Personal data of one type (no code) | `PD-persona`, `PD-metrics` |
| `MC-*` | Data for agents (dialogues, service logs) — not read by humans day-to-day | `MC-sessions` |

Detailed data-domain map and rationale: [ADR-004](docs/adr/ADR-004-data-domain-map.md).

---

## Work Culture — a New Style of AI Interaction


### ORZ Protocol (Opening → Work → Closing)

Every session and every day passes through three stages:

- **Opening** — Claude reviews the plan, identifies the task, and aligns on the approach. You do not start work "from a blank slate" — the AI knows the context.
- **Work** — as work proceeds, Claude captures valuable knowledge (Capture-to-Pack). Insights are not lost.
- **Closing** — the result is recorded, the plan is updated, and the next session starts from where you stopped.

Skipping Opening = unplanned work. Skipping Closing = lost result.

### Exocortex — External Memory

Your knowledge, principles, distinctions, plans, and context are stored in files that Claude reads in every session. This is not a "prompt" — it is an **accumulated base** that grows with you.

### Knowledge Formalization (Pack)

What you learn does not stay in your head. Valuable knowledge is formalised into a Pack — the passport of a domain. Pack is the single source of truth for domain knowledge. More: [LEARNING-PATH.md](docs/LEARNING-PATH.md).

---

## Who It Is For

Every professional drowns in information: 12+ tools (Notion, Google Docs, Slack, ChatGPT, courses…), knowledge is spread thin, nothing is connected. AI can account for the project materials available to it, but keeping decisions from different tools in one up-to-date work context is difficult.

IWE is for those who want to change that:

- **Entrepreneurs and executives** — you strategise, make decisions, and manage projects. IWE gives you a system: from weekly planning to formalising domain knowledge.
- **Engineers and developers** — you work with code and architecture. IWE preserves context between sessions; the AI knows your codebase, technical debt, and roadmap.
- **Researchers and analysts** — you study, synthesise, and publish. IWE turns scattered notes into a structured knowledge base that grows with you.
- **Anyone who does intellectual work** — and wants **symbiosis with AI**, not dependence on it. An exoskeleton for thinking, not a prosthetic.

---

## Use Cases

### Work Projects

| Scenario | What happens | More |
|----------|-------------|------|
| **Product development** | Claude knows the architecture, technical debt, and roadmap. Every session is a continuation, not a restart from zero. | [SC.013](docs/use-cases/USE-CASES.md#sc013-work-session-with-claude-code), [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |
| **Documentation** | Knowledge is captured in Pack during work. No need to "write docs later" — they are written during work. | [SC.004](docs/use-cases/USE-CASES.md#sc004-knowledge-capture-and-extraction), [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |
| **Project coordination** | WeekPlan, DayPlan, work product registry — the Strategist helps plan and track progress. | [SC.001](docs/use-cases/USE-CASES.md#sc001-day-planning), [SC.002](docs/use-cases/USE-CASES.md#sc002-week-planning-and-review) |
| **Review and refactoring** | ArchGate assesses decisions across 7 characteristics. Not "I think it looks good" — a structured assessment. | [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |

### Personal Development

| Scenario | What happens | More |
|----------|-------------|------|
| **Taking a course** | Claude helps capture key ideas, asks questions to check understanding, and connects new material to what you already know. | [SC.003](docs/use-cases/USE-CASES.md#sc003-learning-and-development) |
| **Writing articles** | Creative Pipeline: fleeting note → draft → Draft → publication. Every artifact is tracked. | [SC.005](docs/use-cases/USE-CASES.md#sc005-content-publishing) |
| **Strategizing** | Weekly session: review the past week, plan the new one, align with goals. The Strategist prepares a draft — you make the decisions. | [SC.011](docs/use-cases/USE-CASES.md#sc011-strategizing) |
| **Building a knowledge base** | Your Pack grows. After six months you have a formalised domain knowledge base, not a collection of notes. | [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |

> Full catalogue of 15 scenarios: **[USE-CASES.md](docs/use-cases/USE-CASES.md)**

---

## What It Looks Like in Practice

- In the morning — the Strategist has drafted a plan: a Telegram notification + a DayPlan file in the repository.
- You open VS Code → `claude` → Claude knows what is in the plan and suggests starting with the top priority.
- You work — Claude captures knowledge along the way (Capture-to-Pack).
- You close the session — the result is recorded, the plan is updated.
- On Monday — the Strategist prepares a draft weekly plan; you discuss it in a Strategizing session.

---

## Machine Requirements

A minimum of **4 GiB of free RAM** is required while Claude Code (or another agent) runs on top of IWE. With less RAM — especially on shared servers with multiple users — file read/write tools may fail intermittently with a message such as `PreToolUse hook did not respond before its timeout`. This message indicates insufficient memory in the host process, not a broken template hook (issue [#461](https://github.com/iwesys/IWE/issues/461)) — `bash scripts/iwe-audit.sh` shows the current available memory level under the "Available memory" section.

## Get Started

**Quick start** (Git, Node.js, Claude Code already installed): **[QUICK-START.md](docs/QUICK-START.md)** — 15 minutes to your first session.

**Full installation** from a clean machine: **[SETUP-GUIDE.md](docs/SETUP-GUIDE.md)** — 30–60 minutes including all dependencies.

**Not on macOS or not using Claude Code?** Read **[PORTABILITY.md](docs/PORTABILITY.md)** — instructions for Kimi Code, Hermes Agent, and others.

**Different agent or LLM?** IWE is not tied to Claude. If your agent can see files in the repository folder and edit files, it will work. How to connect → [PORTABILITY.md](docs/PORTABILITY.md).

```bash
mkdir -p ~/IWE && cd ~/IWE
gh repo fork iwesys/IWE --clone
cd IWE
bash setup.sh
```

After installation:

```bash
cd ~/IWE
claude
```

Tell Claude: **"Let's run the first strategic session"** — and it will walk you through defining goals, creating the first plan, and configuring your environment.

---

## Customisation

IWE updates like a distribution — you receive platform updates without losing your settings.

**Extensions (extensions/)** — add your own blocks to the protocols:

```bash
# Add end-of-day reflection
echo "## Day Reflection
- What was difficult?
- What would I do differently?
- What deserves credit?" > extensions/day-close.after.md
```

**Parameters (params.yaml)** — enable or disable protocol steps:

```yaml
reflection_enabled: true    # Enable reflection
video_check: false          # Disable video check
multiplier_enabled: true    # IWE Multiplier
```

**Updates** — `bash update.sh` updates the platform while preserving your extensions/, params.yaml, and edits in CLAUDE.md (3-way merge).


---

## Documentation

| Document | Contents |
|----------|---------|
| **[Beginner's guide](docs/onboarding/onboarding-guide.md)** | Start here if you are new to IWE. What it is, why it exists, what it consists of — no technical jargon. |
| **[Quick start](docs/QUICK-START.md)** | 15 minutes from `git clone` to your first session. For those who already have Git and Claude Code. |
| **[SETUP-GUIDE.md](docs/SETUP-GUIDE.md)** | Step-by-step installation from a clean machine. Requirements, modes (core/full), verification. |
| **[LEARNING-PATH.md](docs/LEARNING-PATH.md)** | The IWE learning path: architecture, principles, protocols, Pack, roles. |
| **[DATA-POLICY.md](docs/DATA-POLICY.md)** | IWE Data Policy: what is collected, where it is stored, how to delete it. |
| **[DATA-RESIDENCY.md](docs/DATA-RESIDENCY.md)** | Residency principle: data you bring into IWE from outside (health, calendar, work hours) — where it may and may not go. |
| **[IWE-HELP.md](docs/IWE-HELP.md)** | Quick reference and FAQ. |
| **[principles-vs-skills.md](docs/principles-vs-skills.md)** | Why principles matter more than skills: the generative hierarchy. |
| **[CHANGELOG.md](CHANGELOG.md)** | Template change history. |

> Two documents cover adjacent topics: `DATA-POLICY.md` — data the platform collects about you; `DATA-RESIDENCY.md` — data you bring into IWE yourself from outside.

---

## FAQ

**Q: Do I need an Anthropic subscription?**
A: For the full installation (Claude Code) — Claude Pro ($20/month) is recommended. If needed, you can switch to Claude Max (~$100/month) for unlimited work. For the minimal setup (`setup.sh --core`) — works with any AI CLI. More: [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

**Q: Does it work with other AIs (not Claude)?**
A: Yes, four agents are supported out of the box:
- **Claude Code** — full support: reads `CLAUDE.md`, all skills and hooks work.
- **Codex** (OpenAI) — reads `AGENTS.md`. Skills marked for Codex (including Day Open and Day Close) are delivered via `.agents/skills`; protective checks come from `.codex/` in your working folder after two confirmations from you. More: [CHATGPT-CODEX-SETUP.md](docs/CHATGPT-CODEX-SETUP.md).
- **Kimi Code** (VS Code) — reads `AGENTS.md` automatically when the repository is opened. Customisation: `extensions/` or `AGENTS-agent-blocks.md`. Skills are connected via `extra_skill_dirs` ([KIMI-SETUP.md](docs/KIMI-SETUP.md)); the template does not connect protective checks to Kimi.
- **Hermes Agent** — connect the aisystant MCP through Hermes settings and it will receive instructions automatically.

A table showing what parts of IWE work in Claude Code, Codex, and Kimi Code is in [AGENT-VENDOR-SETUP.md](docs/AGENT-VENDOR-SETUP.md), "First day with a new agent". Other agents (Cursor, Copilot, Gemini) require adaptation. More: [PORTABILITY.md](docs/PORTABILITY.md).
The minimal installation (`setup.sh --core`) works without being tied to a specific agent.

**Q: Does it work on Linux/Windows?**
A: On macOS and Linux the standard scenarios work; Strategist automation uses launchd and systemd respectively, and the cloud option uses GitHub Actions. On Windows, specific parts have been tested via Git Bash with native Python (the Strategist lock, #1030), but `session-guard.sh` and session opening require WSL2: in native Git Bash they fail early due to the Unix `fcntl` lock (#1032). Full installation and IWE updates on Windows remain untested — more: [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) § Windows.

**Q: What if the computer is off or sleeping — will automation stop?**
A: Cloud Scheduler (GitHub Actions) runs in the cloud even when the computer is off. For local agents: scripts automatically prevent sleep during operation (macOS: `caffeinate`, Linux: `systemd-inhibit`). For laptops, it is recommended to configure automatic wake and disable idle sleep — see [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

**Q: What is a Pack?**
A: A formalised domain — the single source of truth for domain knowledge. More: [LEARNING-PATH.md](docs/LEARNING-PATH.md).

**Q: Is my data safe?**
A: Three protection zones: local, GitHub (private repositories), and platform (per-user isolation). More: [DATA-POLICY.md](docs/DATA-POLICY.md).

**Q: How is IWE different from Obsidian / Notion / Logseq?**
A: Obsidian is a note store. IWE is a **work environment** with protocols, AI agents, and knowledge formalisation. For notes, you can open a separate governance repository (`DS-strategy`) in Obsidian — that specific folder as a vault. The IWE root (`~/IWE`) is not supported as an Obsidian vault: it may contain very large Markdown files (for example, `FPF/FPF-Spec.md`) that cause Obsidian to show a white screen. The entire workspace can be browsed safely via VS Code.

**Q: Do I need to know how to program?**
A: No. The template is a ready-made configuration. Installation via setup.sh. Work via Claude Code in natural language.

**Q: Can I use it without the Strategist?**
A: Yes. Claude Code + CLAUDE.md + memory/ work fully. The Strategist is planning automation. Without it you plan manually.

**Q: How do I configure the Strategizing day?**
A: In `memory/day-rhythm-config.yaml` change `strategy_day: sunday` to the day you need. More: [LEARNING-PATH.md](docs/LEARNING-PATH.md).

**Q: The clone landed in `~` instead of `~/IWE`?**
A: All installation commands must be run in the same terminal. If you opened a new one — it starts from `~`. Delete the folder from `~` and repeat with `cd ~/IWE`. More: [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).


---

## IWE Community

IWE is an environment you build alone. But you develop it together.

The **IWE Community** is a closed chat for practitioners who work by the same system: ORZ, Pack, Exocortex. A place where the conversation is not "how to prompt better" but how to build intellectual work seriously.

### What Happens There

- **Work Product reviews** — participants show real Packs, plans, and retrospectives. They receive feedback from people who understand what "closing without capturing the result" means.
- **IWE installation and customisation experience** — what broke, how it was fixed, which extensions proved useful.
- **Method discussions** — the ORZ fractal, ArchGate, Capture-to-Pack in practice: what works and where theory diverges from reality.
- **Links and findings** — tools, patterns, SOTA that fit the IWE philosophy.

### Why It Matters

You can study the system alone. But most questions arise at the application stage: "How do I formalise this domain?", "Am I using ORZ correctly?", "Who has experience with this tool?"

In the community those questions get answers from people who have already been through it.

### Free Channels

- [GitHub Discussions](https://github.com/iwesys/IWE/discussions) — questions, ideas, show your setup.
- [Issues](https://github.com/iwesys/IWE/issues) — bug reports and feature requests.

### Closed Community (Telegram)

Deep practice, Work Product reviews, direct support. Entry — through the seminar **"IWE for Practitioners"** (5000₽) in the bot [@aist_me_bot](https://t.me/aist_me_bot).

---

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) — how to help the project.

**IWE team developers (level T4+):** the single entry point is [Getting started as a developer](docs/developer/). In 10 minutes you will understand the development pipeline (6 stations, double output) and complete your first task.

---

## License

MIT

