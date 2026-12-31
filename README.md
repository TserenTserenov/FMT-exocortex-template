# IWE — Intellectual Work Environment


[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.44.0-blue.svg)](CHANGELOG.md)
[![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux%20%7C%20Windows%20(partial)-lightgrey.svg)](docs/PLATFORM-COMPAT.md)

<img src="docs/assets/orz-cycle.svg" alt="Open, Work, Close: the same cycle at every scale - session, day, week" width="100%">

> A workspace for intellectual work with AI agents. Your knowledge, plans, and findings stay in your repositories and carry over between sessions. IWE works with Claude Code, Codex, Kimi Code, and Hermes.

**[Quick Start](docs/QUICK-START.md)** · **[Beginner's Guide](docs/onboarding/onboarding-guide.md)** · **[Learning Path](docs/LEARNING-PATH.md)** · **[Use Cases](docs/use-cases/USE-CASES.md)** · **[Documentation](docs/README.md)**

| What you get | How it works |
|---|---|
| **Memory across sessions** | The agent reads plans, decisions, and findings from your files and picks up where you left off |
| **Work Rhythm** | Sessions, days, and weeks follow the same cycle: Opening, Work, Closing |
| **Knowledge base** | You capture findings as you work instead of putting it off until later |
| **Freedom to switch agents** | You keep your files, so you can switch agents without losing what you have accumulated |

> **Status of this edition.** The documents follow the current version of the template. The programs (`scripts/`, hooks, roles) come from an earlier version with selected fixes, so some commands mentioned in the documents are not included yet. If a command is missing, please open an [issue](https://github.com/iwesys/IWE/issues).

## Get started

You need Git, Node.js, GitHub CLI (`gh`), Claude Code (or another agent), and at least 4 GiB of free RAM.

```bash
mkdir -p ~/IWE && cd ~/IWE
gh repo fork iwesys/IWE --clone
cd IWE
bash setup.sh
```

> **Your copy of the template on GitHub is public.** Do not push personal plans, notes, or settings from `IWE`. Setup creates a separate private repository for them. If you need a private copy of the template, see the [setup guide, §1.2b](docs/SETUP-GUIDE.md).

After setup:

```bash
cd ~/IWE
claude
```

Tell the agent: **"Let us run our first strategy session."** It helps you define your goals, draft your first plan, and configure your environment.

| Your situation | Where to go |
|---|---|
| You already have Git, Node.js, and Claude Code | [Quick Start](docs/QUICK-START.md), 15 minutes to your first session |
| You are starting with a fresh computer | [Full Setup](docs/SETUP-GUIDE.md), 30–60 minutes |
| You use another agent (Codex, Kimi Code, Hermes) or an OS other than macOS | [Portability](docs/PORTABILITY.md) |
| You are new to IWE | [Beginner's Guide](docs/onboarding/onboarding-guide.md), with no technical jargon |

---

## Why use IWE?

AI assistants answer questions well, but most people still run into the same problems:

- **Context is scattered.** Decisions and plans live in different tools, so your next session or another agent cannot see them.
- **Knowledge does not accumulate.** A month after finishing a course or solving a problem, you can no longer retrace your reasoning.
- **AI does the thinking for you.** You get an answer, but you do not get better at the task.
- **There is no system.** Plans are in your notes, tasks are in your head, and knowledge is in your chats. You cannot see where your time goes.

IWE is like an IDE for thinking. It brings knowledge, planning, and AI agents into one environment.

| IDE (for code) | IWE (for thinking) |
|---|---|
| Editor: you write code | Exocortex: you capture knowledge |
| Compiler: checks syntax | Principles: check whether decisions are sound |
| Linter: improves quality | Architecture Gate: assesses architecture decisions |

**Core principle: an exoskeleton, not a prosthesis.** IWE strengthens your thinking instead of replacing it. See [principles-vs-skills.md](docs/principles-vs-skills.md).

## What it looks like in practice

- In the morning, the Strategist creates your DayPlan, sends a Telegram notification, and saves the file in your repository.
- You open VS Code and run `claude`. The agent already knows your plan and suggests starting with your top priority.
- As you work, the agent captures useful findings in your knowledge base.
- At session closing, the agent records the result and updates the plan. The next session picks up where you left off.
- On Monday, the Strategist drafts your WeekPlan, and you discuss it in a strategy session.

## Key concepts

| Concept | What it means |
|---|---|
| **Exocortex** | Your external memory: files with plans, context, and findings that the agent reads in every session. It grows with you |
| **Work Rhythm (ORZ)** | Opening → Work → Closing. The same ritual applies to every session, day, and week. At Opening, the agent checks the plan. During Work, it captures knowledge. At Closing, it records the result. Without Opening, you work without a plan. Without Closing, you lose the result |
| **Pack** | A formalized knowledge base for your domain and the single authoritative source of domain knowledge. See [LEARNING-PATH.md](docs/LEARNING-PATH.md) |
| **Architecture Gate** | Assesses an architecture decision against seven characteristics instead of relying on "this seems good to me" |
| **Strategist** | An AI agent that creates your DayPlan and WeekPlan and tracks progress. IWE works without it if you plan manually |



### Five repository families

Your exocortex spans several repositories with clear boundaries. Code, domain knowledge, and personal data stay separate. `setup.sh` creates a minimal starting set: your strategy repository and three base repositories for principles. Add the rest as needed.

| Family | What it stores | Example name |
|---|---|---|
| Base (`ZP`/`FPF`/`SPF`/`FMT-*`) | Ready-to-use platform principles and formats | `ZP`, `FPF` |
| `PACK-*` | Formalized domain knowledge (the authoritative source) | `PACK-my-domain` |
| `DS-*` | Code, plans, and courses derived from a Pack | `DS-strategy` |
| `PD-*` | Personal data of one type, with no code | `PD-persona`, `PD-metrics` |
| `MC-*` | Data for agents, such as conversations and operational logs. People rarely need to read it | `MC-sessions` |

Data domain map and rationale: [ADR-004](docs/adr/ADR-004-data-domain-map.md).

---

## Who it is for

IWE is for anyone who does intellectual work and wants to work with AI without becoming dependent on it:

- **Entrepreneurs and managers:** use it for everything from weekly planning to formalizing knowledge in your domain.
- **Engineers and developers:** the agent remembers your codebase, technical debt, and roadmap across sessions.
- **Researchers and analysts:** turn scattered notes into a structured knowledge base.

## Use cases

### Work projects

| Use case | What happens | Learn more |
|----------|---------------|-----------|
| **Product development** | The agent knows the architecture, technical debt, and roadmap. Each session picks up where the last one ends | [SC.013](docs/use-cases/USE-CASES.md#sc013-work-session-with-claude-code), [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |
| **Maintaining documentation** | You capture knowledge in the Pack as you work, so there is no need to write the docs later | [SC.004](docs/use-cases/USE-CASES.md#sc004-knowledge-capture-and-extraction), [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |
| **Project coordination** | The Strategist helps you plan and track progress with WeekPlan, DayPlan, and the WP-Registry | [SC.001](docs/use-cases/USE-CASES.md#sc001-day-planning), [SC.002](docs/use-cases/USE-CASES.md#sc002-week-planning-and-review) |
| **Review and refactoring** | The Architecture Gate assesses decisions against seven characteristics | [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |

### Personal Development (LR)

| Use case | What happens | Learn more |
|----------|---------------|-----------|
| **Taking a course** | The agent helps you capture key ideas, asks questions to check your understanding, and connects new ideas to what you already know | [SC.003](docs/use-cases/USE-CASES.md#sc003-learning-and-development) |
| **Writing articles** | The Creative Pipeline tracks each step: note → draft → seed → publication | [SC.005](docs/use-cases/USE-CASES.md#sc005-content-publishing) |
| **Strategizing** | In a weekly session, you review last week, plan the next one, and check your goals. The Strategist prepares the draft. You make the decisions | [SC.011](docs/use-cases/USE-CASES.md#sc011-strategizing) |
| **Building a knowledge base** | After six months, you have a formalized knowledge base for your domain rather than a collection of notes | [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |

Full catalog of 15 use cases: **[USE-CASES.md](docs/use-cases/USE-CASES.md)**.

---

## Where things live

| Folder or file | What it contains | Can you edit it? |
|---|---|---|
| `extensions/`, `params.yaml` | Your additions to protocols and your settings | Yes. Updates leave them unchanged |
| `CLAUDE.md`, `AGENTS.md` | Agent instructions. Claude Code reads the first file; Codex and Kimi read the second | Only your own sections. The platform updates the rest |
| `memory/` | Initial agent memory: protocols, distinctions, and reference materials | No. The platform updates it |
| `.claude/`, `.codex/` | Skills, rules, and safety checks for Claude Code and Codex | No. Add your own skills in `.claude/skills/` |
| `roles/` | Background roles: Strategist, Extractor, Synchronizer, and Auditor | No |
| `docs/` | Documentation | No |
| `setup.sh`, `update.sh`, `setup/`, `scripts/` | Platform setup, updates, and utility scripts | No |
| `seed/`, `templates/`, `pack-templates/` | Templates that setup uses to create your strategy repository and packs | No |
| `guide-kit/` | Tools for building a personal guide from your notes | No |
| `sessions/` | Log of joint agent sessions (`00-index.md`) | Yes. Updates do not overwrite the log |
| `exocortex/hindsight/` | Setup for the optional local Hindsight memory store ([instructions](docs/hindsight-setup.md)) | No |

The remaining files (`translation/` and the manifests at the repository root) support template releases and translation.

## Customization

IWE updates like a software distribution: you get platform updates without losing your settings.

**Extensions (`extensions/`)** add your own blocks to protocols:

```bash
# Add an end-of-day reflection
echo "## Daily reflection
- What was difficult?
- What would I do differently?
- What went well?" > extensions/day-close.after.md
```

**Parameters (`params.yaml`)** turn protocol steps on or off:

```yaml
reflection_enabled: true    # Enable reflection
video_check: false          # Disable the video check
multiplier_enabled: true    # Enable the IWE multiplier
```

**Updates:** `bash update.sh` updates the platform and preserves your `extensions/`, `params.yaml`, and edits to `CLAUDE.md` using a three-way merge.


---

## Documentation

| Document | What it covers |
|----------|-----------|
| **[Beginner's Guide](docs/onboarding/onboarding-guide.md)** | What IWE is, why you might use it, and what it includes, without technical jargon |
| **[Quick Start](docs/QUICK-START.md)** | 15 minutes from `git clone` to your first session if you already have Git and Claude Code |
| **[SETUP-GUIDE.md](docs/SETUP-GUIDE.md)** | Step-by-step setup on a fresh computer: requirements, modes (core/full), verification, and troubleshooting |
| **[LEARNING-PATH.md](docs/LEARNING-PATH.md)** | How to learn IWE: architecture, principles, protocols, Pack, and roles |
| **[DATA-POLICY.md](docs/DATA-POLICY.md)** | What data the platform collects about you, where it stores the data, and how to delete it |
| **[DATA-RESIDENCY.md](docs/DATA-RESIDENCY.md)** | Where you can and cannot send data you bring into IWE, such as health, calendar, and work time data |
| **[IWE-HELP.md](docs/IWE-HELP.md)** | Quick help and answers to common questions |
| **[principles-vs-skills.md](docs/principles-vs-skills.md)** | Why principles matter more than skills |
| **[CHANGELOG.md](CHANGELOG.md)** | Template change history |

All documents by section: **[documentation table of contents](docs/README.md)**.

---

## FAQ

<details>
<summary><b>Do I need an Anthropic subscription?</b></summary>

For a full setup with Claude Code, Claude Pro ($20/month) is recommended. For higher usage limits, you can upgrade to Claude Max (around $100/month). The minimal setup (`setup.sh --core`) works with any AI CLI. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

</details>

<details>
<summary><b>Does IWE work with AI agents other than Claude?</b></summary>

Yes. IWE supports four agents out of the box:
- **Claude Code:** full support. It reads `CLAUDE.md`, and all skills and safety checks work.
- **Codex** (OpenAI): reads `AGENTS.md`. It loads skills marked for Codex, including Day Open and Day Close, through `.agents/skills`. It loads safety checks from `.codex/` in the workspace after you grant both permissions. See [CHATGPT-CODEX-SETUP.md](docs/CHATGPT-CODEX-SETUP.md).
- **Kimi Code** (VS Code): reads `AGENTS.md` automatically when you open the repository. Customize it through `extensions/` or `AGENTS-agent-blocks.md` and load skills through `extra_skill_dirs` ([KIMI-SETUP.md](docs/KIMI-SETUP.md)). The template does not configure safety checks for Kimi.
- **Hermes Agent:** connect Aisystant MCP in the Hermes settings to load the instructions automatically.

For a comparison of IWE features in Claude Code, Codex, and Kimi Code, see the table in the "First day with a new agent" section of [AGENT-VENDOR-SETUP.md](docs/AGENT-VENDOR-SETUP.md). Other agents (Cursor, Copilot, Gemini) require adaptation. See [PORTABILITY.md](docs/PORTABILITY.md).

</details>

<details>
<summary><b>Does IWE work on Linux and Windows?</b></summary>

Standard use cases work on macOS and Linux. The Strategist uses launchd on macOS and systemd on Linux, or GitHub Actions in the cloud. On Windows, testing in Git Bash with native Python covers some components, including the Strategist lock (#1030). However, `session-guard.sh` and session opening require WSL2. They stop early in native Git Bash because they rely on the Unix `fcntl` lock (#1032). Full setup and updates on Windows are still untested. See the Windows section of [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) and [PLATFORM-COMPAT.md](docs/PLATFORM-COMPAT.md).

</details>

<details>
<summary><b>My agent sometimes says "PreToolUse hook did not respond before its timeout." What is wrong?</b></summary>

Your computer is probably low on RAM. See the troubleshooting section of [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

</details>

<details>
<summary><b>What if my computer is off or asleep?</b></summary>

The cloud scheduler (GitHub Actions) runs even when your computer is off. Local agents keep the computer awake while they work (macOS: `caffeinate`, Linux: `systemd-inhibit`). On a laptop, configure automatic wake and prevent sleep as described in [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

</details>

<details>
<summary><b>Is my data safe?</b></summary>

IWE protects data in three places: locally, on GitHub through private repositories, and on the platform through per-user data isolation. See [DATA-POLICY.md](docs/DATA-POLICY.md).

</details>

<details>
<summary><b>How does IWE differ from Obsidian, Notion, or Logseq?</b></summary>

Obsidian stores notes. IWE provides a **workspace** with protocols, AI agents, and knowledge formalization. To use Obsidian for notes, open just the separate governance repository (`DS-strategy`) as a vault. The IWE root (`~/IWE`) does not work as an Obsidian vault. It contains very large Markdown files such as `FPF/FPF-Spec.md` that cause Obsidian to show a blank screen. Use VS Code to browse the entire workspace.

</details>

<details>
<summary><b>Do I need to know how to code?</b></summary>

No. The template is already configured. Run `setup.sh` to install it, then work with the agent in natural language.

</details>

<details>
<summary><b>How do I change my strategy day?</b></summary>

In `memory/day-rhythm-config.yaml`, change `strategy_day: sunday` to the day you want. See [LEARNING-PATH.md](docs/LEARNING-PATH.md).

</details>

<details>
<summary><b>Why did the repository clone into ~ instead of ~/IWE?</b></summary>

Run all setup commands in the same terminal. A new terminal starts in `~`. Remove the cloned folder from `~`, run `cd ~/IWE`, and clone again. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

</details>


Practical reference: [Learning Path Quick Reference](docs/learning-path/11-quick-reference.md).

---

## IWE community

- [GitHub Discussions](https://github.com/iwesys/IWE/discussions): ask questions, share ideas, or show your setup.
- [Issues](https://github.com/iwesys/IWE/issues): report bugs and request features.
- **Private practitioner community on Telegram:** review work products, share setup experience, and get direct support. Join through the **"IWE for Practitioners"** seminar. Find registration and access details in the platform's Telegram bot ([how to find it](docs/SETUP-GUIDE.md)).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

**For IWE team developers (level T4+):** start with [Getting Started as a Developer](docs/developer/). In 10 minutes, you learn how the development pipeline works (six stations, double output) and complete your first task.

## License

MIT

