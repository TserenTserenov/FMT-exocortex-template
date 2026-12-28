# IWE — Intellectual Work Environment


[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.44.0-blue.svg)](CHANGELOG.md)
[![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux%20%7C%20Windows%20(partial)-lightgrey.svg)](docs/PLATFORM-COMPAT.md)

<img src="docs/assets/orz-cycle.svg" alt="Open, Work, Close: the same cycle at every scale - session, day, week" width="100%">

> A workspace for intellectual work with AI agents. Your knowledge, plans, and conclusions stay in your repositories and carry over between sessions. IWE works with Claude Code, Codex, Kimi Code, and Hermes.

**[Quick Start](docs/QUICK-START.md)** · **[Beginner's Guide](docs/onboarding/onboarding-guide.md)** · **[Learning Path](docs/LEARNING-PATH.md)** · **[Use Cases](docs/use-cases/USE-CASES.md)** · **[Documentation](docs/README.md)**

| What you get | How it works |
|---|---|
| **Memory across sessions** | The agent reads plans, decisions, and conclusions from your files and picks up where you left off |
| **Work rhythm** | Each session, day, and week follows the same cycle: Opening, Work, Closing |
| **Knowledge base** | You capture conclusions as you work, not "someday" |
| **Freedom to switch agents** | You keep your files, so you can switch agents without losing what you have built up |

## Get started

You need Git, Node.js, GitHub CLI (`gh`), Claude Code (or another agent), and at least 4 GiB of available RAM.

```bash
mkdir -p ~/IWE && cd ~/IWE
gh repo fork iwesys/IWE --clone
cd IWE
bash setup.sh
```

> **Your copy of the template on GitHub is public.** Do not push personal plans, notes, or settings from the `IWE` folder. Setup creates a separate private repository for them. Need a private copy of the template? See the [Setup Guide, §1.2b](docs/SETUP-GUIDE.md).

After setup:

```bash
cd ~/IWE
claude
```

Tell the agent: **"Let us run our first strategy session."** It helps you set goals, make your first plan, and configure your environment.

| Your situation | Where to go |
|---|---|
| You already have Git, Node.js, and Claude Code | [Quick Start](docs/QUICK-START.md): 15 minutes to your first session |
| You are starting with a clean computer | [Full setup](docs/SETUP-GUIDE.md): 30-60 minutes |
| You use another agent (Codex, Kimi Code, Hermes) or an operating system other than macOS | [Portability](docs/PORTABILITY.md) |
| You are new to IWE | [Beginner's Guide](docs/onboarding/onboarding-guide.md): no technical jargon |

---

## Why use IWE?

AI assistants answer questions well, but most people still face the same problems:

- **Context is scattered.** Decisions and plans sit in different tools. Another agent or a new session cannot see them.
- **Knowledge does not accumulate.** A month after finishing a course or solving a problem, you can no longer reconstruct your reasoning.
- **AI thinks for you.** You get an answer, but you do not build your own competence.
- **There is no system.** Your plans are in notes, tasks are in your head, and knowledge is in chats. You cannot tell where your time goes.

IWE works like an IDE for thinking. It brings knowledge, planning, and AI agents into one environment.

| IDE (for code) | IWE (for thinking) |
|---|---|
| Editor: you write code | Exocortex: you capture knowledge |
| Compiler: checks syntax | Principles: check whether decisions are sound |
| Linter: improves quality | ArchGate: assesses architecture decisions |

**Main principle: an Exoskeleton, not a prosthesis.** IWE strengthens your thinking rather than replacing it. See [principles-vs-skills.md](docs/principles-vs-skills.md) for details.

## What it looks like in practice

- In the morning, the Strategist creates a DayPlan, sends a Telegram notification, and saves the file in your repository.
- You open VS Code and run `claude`. The agent already knows the plan and suggests starting with the top priority.
- As you work, the agent records useful conclusions in the knowledge base.
- At session Closing, the agent records the result and updates the plan. Your next session picks up where you left off.
- On Monday, the Strategist drafts a WeekPlan. You discuss it together in a strategy session.

## Key concepts

| Concept | What it means |
|---|---|
| **Exocortex** | Your external Memory: files with plans, context, and conclusions that the agent reads in every session. It grows with you |
| **ORZ** | Opening → Work → Closing. A routine for every session, day, and week. At Opening, the agent checks the plan. During Work, it captures knowledge. At Closing, it records the result. Without Opening, work goes unplanned. Without Closing, the result gets lost |
| **Pack** | The formalized knowledge base for your Domain and the single authoritative source for its knowledge. See [LEARNING-PATH.md](docs/LEARNING-PATH.md) for details |
| **ArchGate** | An Assessment of an architecture decision against 7 Characteristics, instead of "this seems good to me" |
| **Strategist** | An AI agent that creates DayPlans and WeekPlans and tracks Progress. If you do not use it, IWE still works and you plan manually |



### 5 repository families

Your Exocortex spans several repositories with clear boundaries: code, Domain knowledge, and personal data stay separate. `setup.sh` creates a minimal set: your strategy repository and 3 base repositories for principles. You create the rest as needed.

| Family | What it stores | Example name |
|---|---|---|
| Base (`ZP`/`FPF`/`SPF`/`FMT-*`) | Ready-to-use Platform principles and formats | `ZP`, `FPF` |
| `PACK-*` | Formalized Domain knowledge (authoritative source) | `PACK-my-domain` |
| `DS-*` | Code, plans, and courses derived from a Pack | `DS-strategy` |
| `PD-*` | One type of personal data, with no code | `PD-persona`, `PD-metrics` |
| `MC-*` | Data for agents, such as conversations and internal logs, that people do not usually read | `MC-sessions` |

Data Domain map and rationale: [ADR-004](docs/adr/ADR-004-data-domain-map.md).

---

## Who it is for

IWE is for anyone who does intellectual work and wants to work with AI without becoming dependent on it:

- **Entrepreneurs and managers:** from weekly Planning to formalizing knowledge in your Domain.
- **Engineers and developers:** the agent remembers the codebase, technical debt, and Roadmap between sessions.
- **Researchers and analysts:** turn scattered notes into a structured knowledge base.

## Use cases

### Work projects

| Use case | What happens | Learn more |
|----------|---------------|-----------|
| **Product development** | The agent knows the Architecture, technical debt, and Roadmap. Each session picks up where the previous one ends | [SC.013](docs/use-cases/USE-CASES.md#sc013-work-session-with-claude-code), [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |
| **Maintaining documentation** | Knowledge goes into the Pack as you work. There is no need to write the docs later | [SC.004](docs/use-cases/USE-CASES.md#sc004-knowledge-capture-and-extraction), [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |
| **Project coordination** | The Strategist helps you plan and track Progress with the WeekPlan, DayPlan, and Work Product Registry | [SC.001](docs/use-cases/USE-CASES.md#sc001-day-planning), [SC.002](docs/use-cases/USE-CASES.md#sc002-week-planning-and-review) |
| **Review and Refactoring** | ArchGate assesses decisions against 7 Characteristics | [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |

### Personal development

| Use case | What happens | Learn more |
|----------|---------------|-----------|
| **Taking a course** | The agent helps you capture key ideas, checks your Understanding with questions, and connects new ideas to what you already know | [SC.003](docs/use-cases/USE-CASES.md#sc003-learning-and-development) |
| **Writing articles** | Creative Pipeline: note → draft → Seed → publication. You track each Step | [SC.005](docs/use-cases/USE-CASES.md#sc005-content-publishing) |
| **Strategizing** | In a weekly session, you review the past week, plan the next one, and check against your goals. The Strategist prepares a draft. You make the decisions | [SC.011](docs/use-cases/USE-CASES.md#sc011-strategizing) |
| **Building a knowledge base** | After six months, you have a formalized knowledge base for your Domain, not just a collection of notes | [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |

Full catalog of 15 use cases: **[USE-CASES.md](docs/use-cases/USE-CASES.md)**.

---

## What goes where

| Folder or file | What it contains | Can you edit it? |
|---|---|---|
| `extensions/`, `params.yaml` | Your additions to Protocols and your settings | Yes. Updates leave them alone |
| `CLAUDE.md`, `AGENTS.md` | Agent instructions: Claude Code reads the first file, and Codex and Kimi read the second | Only your own sections. The Platform updates the rest |
| `memory/` | The agent's initial Memory: Protocols, Distinctions, and references | No. The Platform updates it |
| `.claude/`, `.codex/` | Skills, rules, and protective checks for Claude Code and Codex | No. You can add your own Skill in `.claude/skills/` |
| `roles/` | Background Roles: Strategist, Extractor, Synchronizer, Auditor | No |
| `docs/` | Documentation | No |
| `setup.sh`, `update.sh`, `setup/`, `scripts/` | Platform setup, update, and utility Scripts | No |
| `seed/`, `templates/`, `pack-templates/` | Starter files that setup uses to create your strategy repository and Packs | No |
| `guide-kit/` | Tools for assembling a personal guide from your notes | No |
| `sessions/` | Shared agent session log (`00-index.md`) | Yes. Updates do not overwrite the log |
| `exocortex/hindsight/` | Files for running Hindsight, an optional local Memory store ([instructions](docs/hindsight-setup.md)) | No |

The remaining files (`translation/` and the Manifest files in the root) support Template releases and translation.

## Customization

IWE updates like a software distribution: you get Platform updates and keep your settings.

**Extensions (`extensions/`)** add your own blocks to Protocols:

```bash
# Add Reflection at the end of the day
echo "## Daily Reflection
- What was difficult?
- What would I do differently?
- What did I do well?" > extensions/day-close.after.md
```

**Parameters (`params.yaml`)** turn Protocol Steps on and off:

```yaml
reflection_enabled: true    # Enable Reflection
video_check: false          # Disable the video check
multiplier_enabled: true    # IWE multiplier
```

**Updates:** `bash update.sh` updates the Platform and preserves your `extensions/`, `params.yaml`, and edits to `CLAUDE.md` through a three-way merge.


---

## Documentation

| Document | What it covers |
|----------|-----------|
| **[Beginner's Guide](docs/onboarding/onboarding-guide.md)** | What IWE is, why it exists, and what it contains, without technical jargon |
| **[Quick Start](docs/QUICK-START.md)** | 15 minutes from `git clone` to your first session if you already have Git and Claude Code |
| **[SETUP-GUIDE.md](docs/SETUP-GUIDE.md)** | Step-by-step setup on a clean computer: Requirements, modes (core/full), Verification, and troubleshooting |
| **[LEARNING-PATH.md](docs/LEARNING-PATH.md)** | How to learn IWE: Architecture, principles, Protocols, Pack, and Roles |
| **[DATA-POLICY.md](docs/DATA-POLICY.md)** | What data the Platform collects about you, where it stores the data, and how to delete it |
| **[DATA-RESIDENCY.md](docs/DATA-RESIDENCY.md)** | Where you can and cannot send the data you bring into IWE, such as health, calendar, and work time data |
| **[IWE-HELP.md](docs/IWE-HELP.md)** | Quick help and answers to common questions |
| **[principles-vs-skills.md](docs/principles-vs-skills.md)** | Why principles matter more than Skills |
| **[CHANGELOG.md](CHANGELOG.md)** | Template Change history |

All documents by section: **[documentation index](docs/README.md)**.

---

## FAQ

<details>
<summary><b>Do I need an Anthropic subscription?</b></summary>

For a full setup with Claude Code, Claude Pro ($20/month) is recommended. For fewer usage restrictions, you can upgrade to Claude Max (about $100/month). The minimal setup (`setup.sh --core`) works with any AI CLI. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) for details.

</details>

<details>
<summary><b>Does IWE work with AI agents other than Claude?</b></summary>

Yes. IWE supports four agents out of the box:
- **Claude Code:** full support. It reads `CLAUDE.md`, and all Skills and protective checks work.
- **Codex** (OpenAI): reads `AGENTS.md`. It loads Skills marked for Codex, including Day Open and Day Close, from `.agents/skills`. It loads protective checks from `.codex/` in the workspace after you grant two permissions. See [CHATGPT-CODEX-SETUP.md](docs/CHATGPT-CODEX-SETUP.md) for details.
- **Kimi Code** (VS Code): reads `AGENTS.md` automatically when you open the repository. Customize it through `extensions/` or `AGENTS-agent-blocks.md` and add Skills through `extra_skill_dirs` ([KIMI-SETUP.md](docs/KIMI-SETUP.md)). The Template does not configure protective checks for Kimi.
- **Hermes Agent:** connect Aisystant MCP in the Hermes settings. Hermes receives the instructions automatically.

For a comparison of what works in Claude Code, Codex, and Kimi Code, see the table in the "First day with a new agent" section of [AGENT-VENDOR-SETUP.md](docs/AGENT-VENDOR-SETUP.md). Other agents (Cursor, Copilot, Gemini) require adaptation: see [PORTABILITY.md](docs/PORTABILITY.md).

</details>

<details>
<summary><b>Does IWE work on Linux and Windows?</b></summary>

Standard workflows work on macOS and Linux. Strategist automation uses launchd on macOS and systemd on Linux. The cloud option uses GitHub Actions. On Windows, individual features such as the Strategist lock have passed tests in Git Bash with native Python (#1030). However, `session-guard.sh` and session opening require WSL2. They fail immediately in native Git Bash because they rely on Unix locking through `fcntl` (#1032). Full setup and updates on Windows still need testing. See the Windows section of [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) and [PLATFORM-COMPAT.md](docs/PLATFORM-COMPAT.md) for details.

</details>

<details>
<summary><b>The agent sometimes says PreToolUse hook did not respond before its timeout. What went wrong?</b></summary>

Your computer is probably low on available RAM. See the "Something not working?" section of [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) for a fix.

</details>

<details>
<summary><b>What if my computer is off or asleep?</b></summary>

The cloud scheduler (GitHub Actions) works even when your computer is off. Local agents keep the computer awake while they run (macOS: `caffeinate`, Linux: `systemd-inhibit`). On laptops, consider setting up automatic wake and preventing sleep. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

</details>

<details>
<summary><b>Is my data safe?</b></summary>

IWE protects data in three places: locally, on GitHub (private repositories), and on the Platform (each user's data stays isolated). See [DATA-POLICY.md](docs/DATA-POLICY.md) for details.

</details>

<details>
<summary><b>How does IWE differ from Obsidian, Notion, or Logseq?</b></summary>

Obsidian stores notes. IWE provides a **workspace** with Protocols, AI agents, and knowledge formalization. To work with notes in Obsidian, open the separate governance repository (`DS-strategy`) as a vault. Open that folder only. IWE does not support using its root (`~/IWE`) as an Obsidian vault. The root contains very large Markdown files such as `FPF/FPF-Spec.md`, which cause Obsidian to show a blank screen. Use VS Code to browse the entire workspace.

</details>

<details>
<summary><b>Do I need to know how to code?</b></summary>

No. The Template comes configured. Run `setup.sh` to install it, then work with the agent in natural language.

</details>

<details>
<summary><b>How do I set my Strategizing day?</b></summary>

In `memory/day-rhythm-config.yaml`, change `strategy_day: sunday` to the day you want. See [LEARNING-PATH.md](docs/LEARNING-PATH.md) for details.

</details>

<details>
<summary><b>Did the repository get cloned into ~ instead of ~/IWE?</b></summary>

Run all setup commands in the same terminal. A new terminal starts in `~`. Remove the cloned folder from `~`, run `cd ~/IWE`, and try again. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) for details.

</details>


Practical reference: [Learning Path Quick Reference](docs/learning-path/11-quick-reference.md).

---

## IWE community

- [GitHub Discussions](https://github.com/iwesys/IWE/discussions): ask questions, share ideas, or show your setup.
- [Issues](https://github.com/iwesys/IWE/issues): report bugs and request Features.
- **Private Telegram community for practitioners:** review Work Products, share setup experience, and get direct support. Join through the **"IWE for Practitioners"** seminar (5,000 rubles) in the [@aist_me_bot](https://t.me/aist_me_bot) bot.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

**For IWE developers (T4+):** start with [Getting Started as a Developer](docs/developer/). In 10 minutes, you can learn how the development pipeline works (6 stations, double output) and complete your first task.

## License

MIT

