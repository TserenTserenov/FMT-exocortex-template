# IWE — Intellectual Work Environment

[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.43.2-blue.svg)](CHANGELOG.md)
[![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux%20%7C%20Windows%20(partial)-lightgrey.svg)](docs/PLATFORM-COMPAT.md)

<img src="docs/assets/orz-cycle.svg" alt="Open, Work, Close: the same cycle at every scale - session, day, week" width="100%">

> A workspace for intellectual work with AI agents. Your knowledge, plans, and findings stay in your repositories and carry over between sessions. IWE works with Claude Code, Codex, Kimi Code, and Hermes.


## Get started

You need Git, Node.js, GitHub CLI, Claude Code (or another agent), and at least 4 GiB of available RAM.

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

Tell the agent: **“Let us run our first strategy session.”** The agent helps you set goals, draft your first plan, and configure your environment.

| Your situation | Where to go |
|---|---|
| You already have Git, Node.js, and Claude Code | [Quick Start](docs/QUICK-START.md): 15 minutes to your first session |
| You are starting with a clean machine | [Full Setup](docs/SETUP-GUIDE.md): 30–60 minutes |
| You use another agent (Codex, Kimi Code, Hermes) or an operating system other than macOS | [Portability](docs/PORTABILITY.md) |
| You are new to IWE | [Beginner’s Guide](docs/onboarding/onboarding-guide.md): no technical jargon |

---

## Why use IWE?

AI assistants answer questions well, but most people still face the same problems:

- **Context is scattered.** Decisions and plans sit in different tools. Your next session or another agent cannot see them.
- **Knowledge does not accumulate.** A month after finishing a course or solving a problem, you can no longer retrace your thinking.
- **AI thinks for you.** You get an answer, but you do not build your own Competency.
- **There is no system.** Plans are in your notes, tasks are in your head, and knowledge is in your chats. It is hard to tell where your time goes.

IWE is like an IDE for thinking. It brings knowledge, Planning, and AI agents into one environment.

| IDE (for coding) | IWE (for thinking) |
|---|---|
| Editor: you write code | Exocortex: you capture Knowledge |
| Compiler: checks syntax | Principles: check whether decisions are sound |
| Linter: improves quality | ArchGate: assesses architecture decisions |

**The core principle: an Exoskeleton, not a prosthesis.** IWE strengthens your thinking rather than replacing it. For more, see [principles-vs-skills.md](docs/principles-vs-skills.md).

## What it looks like in practice

- In the morning, the Strategist creates a DayPlan in your Repository and sends a Telegram notification.
- You open VS Code and run `claude`. The agent already knows the plan and suggests starting with the top Priority.
- As you work, the agent records useful findings in your knowledge base.
- When you close the Session, the agent records the result and updates the plan. The next Session picks up where you left off.
- On Monday, the Strategist drafts a WeekPlan. You discuss it in your strategy session.

## Key concepts

| Concept | What it means |
|---|---|
| **Exocortex** | Your external Memory: files with plans, context, and findings that the agent reads in every Session. It grows with you |
| **ORZ** | Opening → Work → Closing. This routine applies to every Session, day, and week. At Opening, the agent checks the plan. During Work, it captures Knowledge. At Closing, it records the result. Without Opening, the work has no plan. Without Closing, the result gets lost |
| **Pack** | The formalized knowledge base for your Domain and the single primary source of Domain Knowledge. For more, see [LEARNING-PATH.md](docs/LEARNING-PATH.md) |
| **ArchGate** | An Assessment of an architecture decision against 7 Characteristics instead of relying on “this seems good to me” |
| **Strategist** | An AI agent that creates DayPlans and WeekPlans and tracks Progress. IWE works without it if you plan manually |



### 5 Repository families

Your Exocortex spans several Repositories with clear boundaries. Code, Domain Knowledge, and personal data stay separate. `setup.sh` creates a minimal starting set: your strategy Repository and 3 base Repositories for principles. You add the others as needed.

| Family | What it stores | Example name |
|---|---|---|
| Base (`ZP`/`FPF`/`SPF`/`FMT-*`) | Ready-to-use Platform principles and formats | `ZP`, `FPF` |
| `PACK-*` | Formalized Domain Knowledge (the primary source) | `PACK-my-domain` |
| `DS-*` | Code, plans, and courses derived from a Pack | `DS-strategy` |
| `PD-*` | One type of personal data, with no code | `PD-persona`, `PD-metrics` |
| `MC-*` | Data for agents, such as conversations and operational logs. People do not usually read it | `MC-sessions` |

Data domain map and rationale: [ADR-004](docs/adr/ADR-004-data-domain-map.md).

---

## Who it is for

IWE is for anyone who does intellectual work and wants to work with AI without becoming dependent on it:

- **Entrepreneurs and managers:** use IWE for everything from weekly planning to formalizing Knowledge in your Domain.
- **Engineers and developers:** the agent remembers the codebase, technical debt, and Roadmap between Sessions.
- **Researchers and analysts:** turn scattered notes into a structured knowledge base.

## Use cases

### Work projects

| Use case | What happens | Learn more |
|----------|---------------|-----------|
| **Product development** | The agent knows the Architecture, technical debt, and Roadmap. Each Session picks up where the last one ends | [SC.013](docs/use-cases/USE-CASES.md#sc013-work-session-with-claude-code), [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |
| **Maintaining documentation** | You capture Knowledge in a Pack as you work, so there is no need to write the documentation later | [SC.004](docs/use-cases/USE-CASES.md#sc004-knowledge-capture-and-extraction), [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |
| **Project coordination** | The Strategist helps you plan and track Progress with a WeekPlan, a DayPlan, and the WP-Registry | [SC.001](docs/use-cases/USE-CASES.md#sc001-day-planning), [SC.002](docs/use-cases/USE-CASES.md#sc002-week-planning-and-review) |
| **Review and Refactoring** | ArchGate assesses decisions against 7 Characteristics | [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |

### Personal development

| Use case | What happens | Learn more |
|----------|---------------|-----------|
| **Taking a course** | The agent helps you capture key ideas, asks questions to check your Understanding, and connects new ideas to what you already know | [SC.003](docs/use-cases/USE-CASES.md#sc003-learning-and-development) |
| **Writing articles** | The Creative Pipeline tracks each Step: note → draft → Seed → publication | [SC.005](docs/use-cases/USE-CASES.md#sc005-content-publishing) |
| **Strategizing** | In a weekly Session, you review the past week, plan the next one, and check both against your goals. The Strategist prepares the draft, but you make the decisions | [SC.011](docs/use-cases/USE-CASES.md#sc011-strategizing) |
| **Building a knowledge base** | After six months, you have a formalized knowledge base for your Domain, not just a collection of notes | [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |

Full catalog of 15 use cases: **[USE-CASES.md](docs/use-cases/USE-CASES.md)**.

---

## Where to find things

| Folder or file | What it contains | Can you edit it? |
|---|---|---|
| `extensions/`, `params.yaml` | Your Protocol extensions and settings | Yes. Updates leave them untouched |
| `CLAUDE.md`, `AGENTS.md` | Instructions for agents: Claude Code reads the first file, and Codex and Kimi read the second | Only your own sections. The Platform updates the rest |
| `memory/` | The agent’s initial Memory: Protocols, Distinctions, and reference material | No. The Platform updates it |
| `.claude/`, `.codex/` | Skills, rules, and safety checks for Claude Code and Codex | No, but you can add your own Skill in `.claude/skills/` |
| `roles/` | Background Roles: Strategist, Extractor, Synchronizer, Auditor | No |
| `docs/` | Documentation | No |
| `setup.sh`, `update.sh`, `setup/`, `scripts/` | Platform setup, update, and utility Scripts | No |
| `seed/`, `templates/`, `pack-templates/` | Starter files that setup uses to create your strategy Repository and Packs | No |
| `guide-kit/` | Tools for building a personal guide from your notes | No |
| `sessions/` | Log of joint agent Sessions (`00-index.md`) | Yes. Updates do not overwrite the log |
| `exocortex/hindsight/` | Files for running Hindsight, an optional local Memory store ([instructions](docs/hindsight-setup.md)) | No |

The remaining files (`translation/` and the Manifest files in the root) support Template Releases and translation.

## Customization

IWE updates like a software distribution: you get Platform updates without losing your settings.

**Extensions (`extensions/`)** add your own blocks to Protocols:

```bash
# Add Reflection at the end of the day
echo "## Daily Reflection
- What was difficult?
- What would I do differently?
- What went well?" > extensions/day-close.after.md
```

**Parameters (`params.yaml`)** enable or disable Protocol Steps:

```yaml
reflection_enabled: true    # Enable Reflection
video_check: false          # Disable the video check
multiplier_enabled: true    # IWE multiplier
```

**Updates:** `bash update.sh` updates the Platform and preserves your `extensions/`, `params.yaml`, and changes to `CLAUDE.md` (using a three-way merge).


---

## Documentation

| Document | What it covers |
|----------|-----------|
| **[Beginner’s Guide](docs/onboarding/onboarding-guide.md)** | What IWE is, why it exists, and what it includes, without technical jargon |
| **[Quick Start](docs/QUICK-START.md)** | 15 minutes from `git clone` to your first Session if you already have Git and Claude Code |
| **[SETUP-GUIDE.md](docs/SETUP-GUIDE.md)** | Step-by-step setup on a clean machine: Requirements, modes (core/full), setup checks, and troubleshooting |
| **[LEARNING-PATH.md](docs/LEARNING-PATH.md)** | How to learn IWE: Architecture, principles, Protocols, Pack, and Roles |
| **[DATA-POLICY.md](docs/DATA-POLICY.md)** | What data the Platform collects about you, where it stores the data, and how to delete it |
| **[DATA-RESIDENCY.md](docs/DATA-RESIDENCY.md)** | Where you can and cannot send the data you bring into IWE, such as health, calendar, and work time data |
| **[IWE-HELP.md](docs/IWE-HELP.md)** | Quick help and answers to common questions |
| **[principles-vs-skills.md](docs/principles-vs-skills.md)** | Why principles matter more than Skills |
| **[CHANGELOG.md](CHANGELOG.md)** | Template change history |

All documents by topic: **[documentation index](docs/README.md)**.

---

## FAQ

**Q: Do I need an Anthropic subscription?**
A: For the full setup with Claude Code, we recommend Claude Pro ($20/month). For unrestricted use, you can upgrade to Claude Max (about $100/month). The minimal setup (`setup.sh --core`) works with any AI CLI. For more, see [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

**Q: Does IWE work with AI agents other than Claude?**
A: Yes. IWE supports four agents out of the box:
- **Claude Code:** full support. It reads `CLAUDE.md` and supports all Skills and safety checks.
- **Codex** (OpenAI): reads `AGENTS.md`. It loads Skills marked for Codex, including Day Open and Day Close, from `.agents/skills`. It loads safety checks from the workspace’s `.codex/` folder after you grant two permissions. For more, see [CHATGPT-CODEX-SETUP.md](docs/CHATGPT-CODEX-SETUP.md).
- **Kimi Code** (VS Code): reads `AGENTS.md` automatically when you open the Repository. Customize it through `extensions/` or `AGENTS-agent-blocks.md`, and load Skills through `extra_skill_dirs` ([KIMI-SETUP.md](docs/KIMI-SETUP.md)). The Template does not enable safety checks for Kimi Code.
- **Hermes Agent:** connect Aisystant MCP in the Hermes settings to load the instructions automatically.

For a comparison of IWE features in Claude Code, Codex, and Kimi Code, see the table in [AGENT-VENDOR-SETUP.md](docs/AGENT-VENDOR-SETUP.md) under “First day with a new agent.” Other agents (Cursor, Copilot, Gemini) need adaptation. See [PORTABILITY.md](docs/PORTABILITY.md).

**Q: Does IWE work on Linux and Windows?**
A: Standard workflows run on macOS and Linux. Strategist automation uses launchd on macOS and systemd on Linux. The cloud option uses GitHub Actions. On Windows, testing in Git Bash with native Python covers some components, such as the Strategist lock (#1030). However, `session-guard.sh` and Session Opening require WSL2. They stop before running in native Git Bash because they rely on the Unix `fcntl` lock (#1032). Full setup and updates on Windows are not yet verified. For more, see the Windows section of [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) and [PLATFORM-COMPAT.md](docs/PLATFORM-COMPAT.md).

**Q: The agent sometimes reports `PreToolUse hook did not respond before its timeout`. What is wrong?**
A: The most likely cause is low available RAM. For a fix, see the troubleshooting section of [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

**Q: What if my computer is off or asleep?**
A: The cloud scheduler (GitHub Actions) runs even when your computer is off. Local agents keep the computer awake while they run (macOS: `caffeinate`, Linux: `systemd-inhibit`). On laptops, consider configuring automatic wake and disabling sleep. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

**Q: Is my data safe?**
A: IWE protects data at three levels: locally, on GitHub with private Repositories, and on the Platform with per-user data isolation. For more, see [DATA-POLICY.md](docs/DATA-POLICY.md).

**Q: How does IWE differ from Obsidian, Notion, or Logseq?**
A: Obsidian stores notes. IWE provides a **workspace** with Protocols, AI agents, and Knowledge Formalization. To use Obsidian for notes, open the separate governance Repository (`DS-strategy`) as a vault. Use that folder only. IWE does not support opening its root (`~/IWE`) as an Obsidian vault. The root contains very large Markdown files, such as `FPF/FPF-Spec.md`, which cause Obsidian to display a blank screen. Use VS Code to browse the entire workspace.

**Q: Do I need to write code?**
A: No. The Template comes preconfigured. Run `setup.sh` to install it, then work with the agent in natural language.

**Q: How do I change the day for Strategizing?**
A: In `memory/day-rhythm-config.yaml`, replace `strategy_day: sunday` with the day you want. For more, see [LEARNING-PATH.md](docs/LEARNING-PATH.md).

**Q: What if I clone the Repository into `~` instead of `~/IWE`?**
A: Run all setup commands in the same terminal. A new terminal starts in `~`. Remove the cloned folder from `~`, run `cd ~/IWE`, and try again. For more, see [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).


Practical reference: [Learning Path Quick Reference](docs/learning-path/11-quick-reference.md).

---

## IWE community

- [GitHub Discussions](https://github.com/iwesys/IWE/discussions): ask questions, share ideas, or show your setup.
- [Issues](https://github.com/iwesys/IWE/issues): report bugs and request Features.
- **Private Telegram community for Practitioners:** review Work Products, share setup experience, and get direct support. Join through the **“IWE for Practitioners”** seminar (RUB 5,000) in the [@aist_me_bot](https://t.me/aist_me_bot) bot.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

**For IWE team developers (T4+):** start with [Getting Started for Developers](docs/developer/). In 10 minutes, you can learn how the development pipeline works (6 stations, double output) and complete your first task.

## License

MIT

