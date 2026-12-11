# IWE — Intellectual Work Environment

[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.43.2-blue.svg)](CHANGELOG.md)
[![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux%20%7C%20Windows%20(partial)-lightgrey.svg)](docs/PLATFORM-COMPAT.md)

<img src="docs/assets/orz-cycle.svg" alt="Open, Work, Close: the same cycle at every scale - session, day, week" width="100%">

> A work environment for intellectual work with AI agents. Your knowledge, plans, and conclusions stay in your repositories and carry over between sessions. IWE works with Claude Code, Codex, Kimi Code, and Hermes.


## Get started

You need Git, Node.js, GitHub CLI, Claude Code or another agent, and at least 4 GiB of free RAM.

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

Tell the agent: **“Let us run our first strategy session.”** The agent helps you define your goals, create your first plan, and configure your environment.

| Your situation | Where to go |
|---|---|
| You already have Git, Node.js, and Claude Code | [Quick Start](docs/QUICK-START.md): 15 minutes to your first session |
| You are starting from a clean machine | [Full Setup](docs/SETUP-GUIDE.md): 30–60 minutes |
| You use another agent (Codex, Kimi Code, Hermes) or an operating system other than macOS | [Portability](docs/PORTABILITY.md) |
| You are new to IWE | [Beginner’s Guide](docs/onboarding/onboarding-guide.md): no technical jargon |

---

## Why use IWE?

AI assistants answer questions well, but most people still run into the same problems:

- **Context is scattered.** Decisions and plans sit in different tools. The next session or another agent cannot see them.
- **Knowledge does not build up.** A month after finishing a course or solving a problem, you can no longer reconstruct your reasoning.
- **AI thinks for you.** You get an answer without improving your own skills.
- **There is no system.** Plans are in your notes, tasks are in your head, and knowledge is in chats. You cannot tell where your time goes.

IWE is like an IDE for thinking: it brings knowledge, planning, and AI agents into one environment.

| IDE (for code) | IWE (for thinking) |
|---|---|
| Editor: you write code | Exocortex: you capture knowledge |
| Compiler: checks syntax | Principles: check whether decisions are sound |
| Linter: improves quality | ArchGate: assesses architectural decisions |

**Main principle: an Exoskeleton, not a prosthesis.** IWE strengthens your thinking instead of replacing it. See [principles-vs-skills.md](docs/principles-vs-skills.md).

## What it looks like in practice

- In the morning, the Strategist creates your day plan, sends a Telegram notification, and saves a DayPlan file in the repository.
- You open VS Code and run `claude`. The agent already knows the plan and suggests starting with the top priority.
- As you work, the agent captures useful conclusions in the knowledge base.
- At Closing, the agent records the result and updates the plan. Your next session picks up where you leave off.
- On Monday, the Strategist drafts your weekly plan. You review it together in a strategy session.

## Key concepts

| Concept | What it means |
|---|---|
| **Exocortex** | Your external memory: files with plans, context, and conclusions that the agent reads in each session. It grows with you |
| **ORZ** | Opening → Work → Closing. A ritual for each session, day, and week. At Opening, the agent checks the plan. During Work, it captures knowledge. At Closing, it records the result. Without Opening, work starts without a plan. Without Closing, the result gets lost |
| **Pack** | The formalized knowledge base for your domain and the single authoritative source of domain knowledge. See [LEARNING-PATH.md](docs/LEARNING-PATH.md) |
| **ArchGate** | An assessment of an architectural decision against seven characteristics instead of “this looks good to me” |
| **Strategist** | An AI agent that creates day and week plans and tracks progress. IWE also works without it: you plan manually |



### Five repository families

Your Exocortex spans several repositories with clear boundaries. Code, domain knowledge, and personal data stay separate. `setup.sh` creates a minimal starting set: your strategy repository and three base repositories for principles. Add the rest as needed.

| Family | What it stores | Example name |
|---|---|---|
| Base (`ZP`/`FPF`/`SPF`/`FMT-*`) | Ready-to-use platform principles and formats | `ZP`, `FPF` |
| `PACK-*` | Formalized domain knowledge (the authoritative source) | `PACK-my-domain` |
| `DS-*` | Code, plans, and courses derived from a Pack | `DS-strategy` |
| `PD-*` | One type of personal data per repository, without code | `PD-persona`, `PD-metrics` |
| `MC-*` | Data for agents, such as conversations and operational logs, that people do not normally read | `MC-sessions` |

Data domain map and rationale: [ADR-004](docs/adr/ADR-004-data-domain-map.md).

---

## Who it is for

IWE is for anyone who does intellectual work and wants to work with AI without becoming dependent on it:

- **Entrepreneurs and managers:** use IWE for everything from weekly planning to formalizing knowledge in your domain.
- **Engineers and developers:** the agent remembers the codebase, technical debt, and roadmap between sessions.
- **Researchers and analysts:** turn scattered notes into a structured knowledge base.

## Use cases

### Work projects

| Use case | What happens | Details |
|----------|---------------|-----------|
| **Product development** | The agent knows the architecture, technical debt, and roadmap. Each session picks up where the previous one leaves off | [SC.013](docs/use-cases/USE-CASES.md#sc013-work-session-with-claude-code), [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |
| **Maintaining documentation** | You capture knowledge in a Pack as you work instead of putting off the documentation | [SC.004](docs/use-cases/USE-CASES.md#sc004-knowledge-capture-and-extraction), [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |
| **Project coordination** | The Strategist helps you plan and track progress using the weekly plan, the daily plan, and the Work Product registry | [SC.001](docs/use-cases/USE-CASES.md#sc001-day-planning), [SC.002](docs/use-cases/USE-CASES.md#sc002-week-planning-and-review) |
| **Review and Refactoring** | ArchGate assesses decisions against seven characteristics | [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |

### Personal development

| Use case | What happens | Details |
|----------|---------------|-----------|
| **Taking a course** | The agent helps you capture key ideas, asks questions to check your understanding, and connects new ideas to what you already know | [SC.003](docs/use-cases/USE-CASES.md#sc003-learning-and-development) |
| **Writing articles** | The Creative Pipeline tracks each step: note → draft → Seed → publication | [SC.005](docs/use-cases/USE-CASES.md#sc005-content-publishing) |
| **Strategizing** | In a weekly session, you review the previous week, plan the next one, and check your goals. The Strategist prepares the draft; you make the decisions | [SC.011](docs/use-cases/USE-CASES.md#sc011-strategizing) |
| **Building a knowledge base** | After six months, you have a formalized knowledge base for your domain, not just a collection of notes | [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |

Full catalog of 15 use cases: **[USE-CASES.md](docs/use-cases/USE-CASES.md)**.

---

## Where to find things

| Folder or file | What it contains | Can you edit it? |
|---|---|---|
| `extensions/`, `params.yaml` | Your protocol extensions and settings | Yes. Updates leave them alone |
| `CLAUDE.md`, `AGENTS.md` | Agent instructions. Claude Code reads the first file; Codex and Kimi read the second | Only your own sections. The platform updates the rest |
| `memory/` | Initial agent Memory: protocols, distinctions, and reference material | No. The platform updates it |
| `.claude/`, `.codex/` | Skills, rules, and safety checks for Claude Code and Codex | No, but you can add your own Skill to `.claude/skills/` |
| `roles/` | Background roles: Strategist, Extractor, Synchronizer, Auditor | No |
| `docs/` | Documentation | No |
| `setup.sh`, `update.sh`, `setup/`, `scripts/` | Platform setup, update, and maintenance scripts | No |
| `seed/`, `templates/`, `pack-templates/` | Starter files that the installer uses to create your strategy repository and Packs | No |
| `guide-kit/` | Tools for assembling a personal guide from your notes | No |
| `sessions/` | Log of joint agent sessions (`00-index.md`) | Yes. Updates do not overwrite the log |
| `shared/rubrics/` | Assessment scale for determining your Mastery stage with the `/diagnose` Skill | No |
| `exocortex/hindsight/` | Files for running the optional local Hindsight Memory store ([setup instructions](docs/hindsight-setup.md)) | No |

The remaining files (`translation/` and the root manifest files) support Template releases and translation.

## Customization

IWE updates like a software distribution: you get platform updates without losing your settings.

**Extensions (`extensions/`)** add your own blocks to protocols:

```bash
# Add an end-of-day reflection
echo "## Daily Reflection
- What was difficult?
- What would I do differently?
- What deserves praise?" > extensions/day-close.after.md
```

**Parameters (`params.yaml`)** turn protocol steps on and off:

```yaml
reflection_enabled: true    # Enable reflection
video_check: false          # Disable the video check
multiplier_enabled: true    # IWE multiplier
```

**Updates:** `bash update.sh` updates the platform and preserves your `extensions/`, `params.yaml`, and edits to `CLAUDE.md` through a three-way merge.


---

## Documentation

| Document | What it covers |
|----------|-----------|
| **[Beginner’s Guide](docs/onboarding/onboarding-guide.md)** | What IWE is, why to use it, and what it contains, without technical jargon |
| **[Quick Start](docs/QUICK-START.md)** | 15 minutes from `git clone` to your first session if you already have Git and Claude Code |
| **[SETUP-GUIDE.md](docs/SETUP-GUIDE.md)** | Step-by-step setup on a clean machine: requirements, modes (core/full), checks, and troubleshooting |
| **[LEARNING-PATH.md](docs/LEARNING-PATH.md)** | How to learn IWE: architecture, principles, protocols, Pack, and roles |
| **[DATA-POLICY.md](docs/DATA-POLICY.md)** | What data the platform collects about you, where it stores the data, and how to delete it |
| **[DATA-RESIDENCY.md](docs/DATA-RESIDENCY.md)** | Where you can and cannot send the data you bring into IWE, such as health, calendar, and work-time data |
| **[IWE-HELP.md](docs/IWE-HELP.md)** | Quick help and frequently asked questions |
| **[principles-vs-skills.md](docs/principles-vs-skills.md)** | Why principles matter more than skills |
| **[CHANGELOG.md](CHANGELOG.md)** | Template change history |

All documents by topic: **[Documentation index](docs/README.md)**.

---

## FAQ

**Q: Do I need an Anthropic subscription?**
A: For a full installation with Claude Code, Claude Pro ($20 per month) is recommended. For unrestricted use, you can upgrade to Claude Max (about $100 per month). The minimal installation (`setup.sh --core`) works with any AI CLI. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

**Q: Does IWE work with AI agents other than Claude?**
A: Yes. IWE supports four agents out of the box:
- **Claude Code:** full support. It reads `CLAUDE.md`, and all Skills and safety checks work.
- **Codex** (OpenAI): reads `AGENTS.md`. It loads Skills marked for Codex, including Day Open and Day Close, from `.agents/skills`. It uses the safety checks in the workspace’s `.codex/` after you grant two permissions. See [CHATGPT-CODEX-SETUP.md](docs/CHATGPT-CODEX-SETUP.md).
- **Kimi Code** (VS Code): automatically reads `AGENTS.md` when you open the repository. Use `extensions/` or `AGENTS-agent-blocks.md` to customize it and `extra_skill_dirs` to load Skills ([KIMI-SETUP.md](docs/KIMI-SETUP.md)). The Template does not enable safety checks for Kimi.
- **Hermes Agent:** connect Aisystant MCP in the Hermes settings. Hermes then receives the instructions automatically.

For a comparison of IWE support in Claude Code, Codex, and Kimi Code, see the “First day with a new agent” section of [AGENT-VENDOR-SETUP.md](docs/AGENT-VENDOR-SETUP.md). Other agents (Cursor, Copilot, Gemini) require adaptation. See [PORTABILITY.md](docs/PORTABILITY.md).

**Q: Does IWE work on Linux and Windows?**
A: Standard workflows work on macOS and Linux. Strategist automation uses launchd on macOS and systemd on Linux. The cloud option uses GitHub Actions. On Windows, individual components such as the Strategist lock pass tests in Git Bash with native Python (#1030). However, `session-guard.sh` and session Opening require WSL2. Both fail early in native Git Bash because they rely on Unix file locking with `fcntl` (#1032). Full installation and updates on Windows remain untested. See the Windows section of [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) and [PLATFORM-COMPAT.md](docs/PLATFORM-COMPAT.md).

**Q: The agent sometimes reports `PreToolUse hook did not respond before its timeout`. What is wrong?**
A: The most likely cause is insufficient RAM. See the troubleshooting section in [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

**Q: What if my computer is off or asleep?**
A: The cloud scheduler (GitHub Actions) runs even when your computer is off. Local agents keep your computer awake while they work (macOS: `caffeinate`, Linux: `systemd-inhibit`). On laptops, consider enabling automatic wake and preventing sleep. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

**Q: Is my data safe?**
A: IWE protects data in three places: locally, on GitHub through private repositories, and on the platform through per-user data isolation. See [DATA-POLICY.md](docs/DATA-POLICY.md).

**Q: How does IWE differ from Obsidian, Notion, or Logseq?**
A: Obsidian stores notes. IWE provides a **work environment** with protocols, AI agents, and knowledge formalization. To work with notes in Obsidian, open the separate governance repository (`DS-strategy`) as your vault. IWE does not support opening the root (`~/IWE`) as an Obsidian vault. The root contains very large Markdown files, such as `FPF/FPF-Spec.md`, that cause Obsidian to show a blank screen. Use VS Code to browse the full workspace.

**Q: Do I need to write code?**
A: No. The Template comes preconfigured. Run `setup.sh` to install it, then work with the agent in natural language.

**Q: How do I change my strategy day?**
A: In `memory/day-rhythm-config.yaml`, replace `strategy_day: sunday` with the day you want. See [LEARNING-PATH.md](docs/LEARNING-PATH.md).

**Q: What if I clone the repository into `~` instead of `~/IWE`?**
A: Run all setup commands in the same terminal. A new terminal starts in `~`. Delete the cloned folder from `~`, run `cd ~/IWE`, and try again. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).


Practical reference: [Learning Path Quick Reference](docs/learning-path/11-quick-reference.md).

---

## IWE community

- [GitHub Discussions](https://github.com/iwesys/IWE/discussions): ask questions, share ideas, or show your setup.
- [Issues](https://github.com/iwesys/IWE/issues): report bugs and request features.
- **Private Telegram community for Practitioners:** Work Product reviews, setup tips, and direct support. To join, sign up for the **“IWE for Practitioners”** Seminar (5,000 RUB) through [@aist_me_bot](https://t.me/aist_me_bot).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

**For IWE team developers (T4+):** start with [Getting started as a developer](docs/developer/). In 10 minutes, you learn how the development pipeline works (six stations and a double output) and complete your first task.

## License

MIT

