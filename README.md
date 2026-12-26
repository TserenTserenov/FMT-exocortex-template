# IWE — Intellectual Work Environment


[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.43.2-blue.svg)](CHANGELOG.md)
[![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux%20%7C%20Windows%20(partial)-lightgrey.svg)](docs/PLATFORM-COMPAT.md)

<img src="docs/assets/orz-cycle.svg" alt="Open, Work, Close: the same cycle at every scale - session, day, week" width="100%">

> A workspace for intellectual work with AI agents. Your repositories hold your knowledge, plans, and conclusions so you do not lose them between sessions. IWE works with Claude Code, Codex, Kimi Code, and Hermes.

**[Quick Start](docs/QUICK-START.md)** · **[Beginner's Guide](docs/onboarding/onboarding-guide.md)** · **[Learning Path](docs/LEARNING-PATH.md)** · **[Use Cases](docs/use-cases/USE-CASES.md)** · **[Documentation](docs/README.md)**

| What you get | How it works |
|---|---|
| **Memory across sessions** | The agent reads plans, decisions, and conclusions from your files and picks up where you left off |
| **Work Rhythm** | Each session, day, and week follows the same cycle: Opening, Work, Closing |
| **Knowledge base** | You capture conclusions as you work, not "someday later" |
| **Freedom to choose your agent** | You keep your files, so you can switch agents without losing what you have built |

## Get started

You need Git, Node.js, GitHub CLI (`gh`), Claude Code (or another agent), and at least 4 GiB of free RAM.

```bash
mkdir -p ~/IWE && cd ~/IWE
gh repo fork iwesys/IWE --clone
cd IWE
bash setup.sh
```

After setup:

```bash
cd ~/IWE
claude
```

Tell the agent: **"Let us run our first strategy session."** The agent helps you define your goals, create your first plan, and configure your environment.

| Your situation | Where to start |
|---|---|
| You already have Git, Node.js, and Claude Code | [Quick Start](docs/QUICK-START.md): 15 minutes to your first session |
| You are starting with a clean computer | [Full Setup](docs/SETUP-GUIDE.md): 30–60 minutes |
| You use another agent (Codex, Kimi Code, Hermes) or an operating system other than macOS | [Portability](docs/PORTABILITY.md) |
| You are new to IWE | [Beginner's Guide](docs/onboarding/onboarding-guide.md): no technical jargon |

---

## Why use IWE?

AI assistants answer questions well, but most people still face the same problems:

- **Context is scattered.** Decisions and plans sit in different tools. The next session or another agent cannot see them.
- **Knowledge does not accumulate.** A month after finishing a course or solving a problem, you can no longer retrace your thinking.
- **AI thinks for you.** You get an answer without getting better at the task.
- **There is no system.** Plans sit in notes, tasks stay in your head, and knowledge gets buried in chats. You cannot tell where your time goes.

IWE works like an IDE for thinking: it brings knowledge, Planning, and AI agents into one Environment.

| IDE (for code) | IWE (for thinking) |
|---|---|
| Editor: you write code | Exocortex: you capture knowledge |
| Compiler: checks syntax | Principles: check whether decisions are sound |
| Linter: improves quality | ArchGate: assesses Architecture decisions |

**The main principle: an Exoskeleton, not a prosthesis.** IWE strengthens your thinking instead of replacing it. See [principles-vs-skills.md](docs/principles-vs-skills.md) for details.

## How it works in practice

- In the morning, the Strategist creates a DayPlan, saves it in the Repository, and sends a Telegram notification.
- You open VS Code and run `claude`. The agent already knows the plan and suggests starting with the top priority.
- As you work, the agent records useful conclusions in the knowledge base.
- At session Closing, the agent records the result and updates the plan. The next session picks up where you leave off.
- On Monday, the Strategist drafts the WeekPlan, and you discuss it in a strategy session.

## Key concepts

| Concept | What it means |
|---|---|
| **Exocortex** | Your external Memory: files with plans, context, and conclusions that the agent reads in every session. It grows with you |
| **ORZ** | Opening → Work → Closing. This ritual applies to every session, day, and week. At Opening, the agent checks the plan. During Work, it captures knowledge. At Closing, it records the result. Without Opening, there is no plan. Without Closing, the result gets lost |
| **Pack** | The formalized knowledge base for your Domain and the single authoritative source of Domain knowledge. See [LEARNING-PATH.md](docs/LEARNING-PATH.md) for details |
| **ArchGate** | Assesses an Architecture decision against 7 Characteristics instead of relying on "this looks good to me" |
| **Strategist** | An AI agent that creates DayPlans and WeekPlans and tracks Progress. IWE also works without it: you can plan manually |



### 5 Repository families

Your Exocortex spans a set of repositories with clear boundaries. Code, Domain knowledge, and personal data stay separate. `setup.sh` creates a minimal set: your strategy Repository and 3 Base repositories for principles. Add other repositories as needed.

| Family | What it holds | Example name |
|---|---|---|
| Base (`ZP`/`FPF`/`SPF`/`FMT-*`) | Platform principles and formats, ready to use | `ZP`, `FPF` |
| `PACK-*` | Formalized Domain knowledge (the authoritative source) | `PACK-my-domain` |
| `DS-*` | Code, plans, and courses derived from a Pack | `DS-strategy` |
| `PD-*` | One type of personal data (no code) | `PD-persona`, `PD-metrics` |
| `MC-*` | Data for agents, such as conversations and operational logs. People do not usually read it | `MC-sessions` |

Data Domain map and rationale: [ADR-004](docs/adr/ADR-004-data-domain-map.md).

---

## Who it is for

IWE is for anyone who does intellectual work and wants to work with AI without becoming dependent on it:

- **Entrepreneurs and leaders:** from weekly Planning to formalizing knowledge in your Domain.
- **Engineers and developers:** the agent remembers your codebase, technical debt, and Roadmap across sessions.
- **Researchers and analysts:** turn scattered notes into a structured knowledge base.

## Use cases

### Work projects

| Use case | What happens | Details |
|----------|---------------|-----------|
| **Product development** | The agent knows the Architecture, technical debt, and Roadmap. Each session picks up where the previous one ends | [SC.013](docs/use-cases/USE-CASES.md#sc013-work-session-with-claude-code), [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |
| **Maintaining documentation** | You capture knowledge in the Pack as you work, so you do not need to "write the docs later" | [SC.004](docs/use-cases/USE-CASES.md#sc004-knowledge-capture-and-extraction), [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |
| **Project coordination** | The Strategist helps you plan and track Progress using the WeekPlan, DayPlan, and WP-Registry | [SC.001](docs/use-cases/USE-CASES.md#sc001-day-planning), [SC.002](docs/use-cases/USE-CASES.md#sc002-week-planning-and-review) |
| **Review and Refactoring** | ArchGate assesses decisions against 7 Characteristics | [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |

### Personal development

| Use case | What happens | Details |
|----------|---------------|-----------|
| **Taking a course** | The agent helps you capture key ideas, checks your Understanding with questions, and connects new material to what you already know | [SC.003](docs/use-cases/USE-CASES.md#sc003-learning-and-development) |
| **Writing articles** | The Creative Pipeline tracks each Step: note → draft → Seed → publication | [SC.005](docs/use-cases/USE-CASES.md#sc005-content-publishing) |
| **Strategizing** | In a weekly session, you review the previous week, plan the next one, and check the plan against your goals. The Strategist prepares a draft. You make the decisions | [SC.011](docs/use-cases/USE-CASES.md#sc011-strategizing) |
| **Building a knowledge base** | After six months, you have a formalized knowledge base for your Domain, not just a collection of notes | [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |

Full catalog of 15 use cases: **[USE-CASES.md](docs/use-cases/USE-CASES.md)**.

---

## Where things live

| Folder or file | What it contains | Can you edit it? |
|---|---|---|
| `extensions/`, `params.yaml` | Your additions to Protocols and your settings | Yes. Updates leave them alone |
| `CLAUDE.md`, `AGENTS.md` | Instructions for agents: Claude Code reads the first file, and Codex and Kimi read the second | Only your own sections. The Platform updates the rest |
| `memory/` | The agent's initial Memory: Protocols, Distinctions, and reference material | No. The Platform updates it |
| `.claude/`, `.codex/` | Skills, rules, and safety checks for Claude Code and Codex | No. You can add your own Skill in `.claude/skills/` |
| `roles/` | Background Roles: Strategist, Extractor, Synchronizer, and Auditor | No |
| `docs/` | Documentation | No |
| `setup.sh`, `update.sh`, `setup/`, `scripts/` | Setup, updates, and Platform utility Scripts | No |
| `seed/`, `templates/`, `pack-templates/` | Starter files that setup uses to create your strategy Repository and Packs | No |
| `guide-kit/` | Tools for building a personal guide from your notes | No |
| `sessions/` | Log of joint agent sessions (`00-index.md`) | Yes. Updates do not overwrite the log |
| `exocortex/hindsight/` | Runs the optional local Memory store, Hindsight ([setup instructions](docs/hindsight-setup.md)) | No |

The remaining files, including `translation/` and the Manifest files at the root, support Template Releases and translation.

## Customization

IWE updates like a software distribution: you receive Platform updates without losing your settings.

**Extensions (`extensions/`)** add your own blocks to Protocols:

```bash
# Add a Reflection at the end of the day
echo "## Daily Reflection
- What was difficult?
- What would I do differently?
- What went well?" > extensions/day-close.after.md
```

**Parameters (`params.yaml`)** turn Protocol Steps on and off:

```yaml
reflection_enabled: true    # Enable Reflection
video_check: false          # Disable the video check
multiplier_enabled: true    # IWE Multiplier
```

**Updates:** `bash update.sh` updates the Platform and preserves your `extensions/`, `params.yaml`, and edits to `CLAUDE.md` through a three-way merge.


---

## Documentation

| Document | What it covers |
|----------|-----------|
| **[Beginner's Guide](docs/onboarding/onboarding-guide.md)** | What IWE is, why it exists, and what it includes, without technical jargon |
| **[Quick Start](docs/QUICK-START.md)** | 15 minutes from `git clone` to your first session if you already have Git and Claude Code |
| **[SETUP-GUIDE.md](docs/SETUP-GUIDE.md)** | Step-by-step setup from a clean computer: requirements, setup modes (core/full), checks, and troubleshooting |
| **[LEARNING-PATH.md](docs/LEARNING-PATH.md)** | How to learn IWE: Architecture, principles, Protocols, Packs, and Roles |
| **[DATA-POLICY.md](docs/DATA-POLICY.md)** | What data the Platform collects about you, where it stores it, and how to delete it |
| **[DATA-RESIDENCY.md](docs/DATA-RESIDENCY.md)** | Where you can and cannot send data you bring into IWE, such as health, calendar, and work time data |
| **[IWE-HELP.md](docs/IWE-HELP.md)** | Quick reference and answers to common questions |
| **[principles-vs-skills.md](docs/principles-vs-skills.md)** | Why principles matter more than Skills |
| **[CHANGELOG.md](CHANGELOG.md)** | Template change history |

Browse all documents by section: **[documentation table of contents](docs/README.md)**.

---

## FAQ

<details>
<summary><b>Do I need an Anthropic Subscription?</b></summary>

We recommend Claude Pro ($20/month) for a full setup with Claude Code. For fewer usage limits, you can upgrade to Claude Max (around $100/month). The minimal setup (`setup.sh --core`) works with any AI CLI. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) for details.

</details>

<details>
<summary><b>Does IWE work with AI agents other than Claude?</b></summary>

Yes. IWE supports four agents out of the box:
- **Claude Code:** full support. It reads `CLAUDE.md` and runs all Skills and safety checks.
- **Codex** (OpenAI): reads `AGENTS.md`. It loads Skills marked for Codex, including Day Open and Day Close, from `.agents/skills`. It loads safety checks from `.codex/` in the workspace after you grant both permissions. See [CHATGPT-CODEX-SETUP.md](docs/CHATGPT-CODEX-SETUP.md) for details.
- **Kimi Code** (VS Code): automatically reads `AGENTS.md` when you open the Repository. Customize it through `extensions/` or `AGENTS-agent-blocks.md` and load Skills through `extra_skill_dirs` ([KIMI-SETUP.md](docs/KIMI-SETUP.md)). The Template does not configure safety checks for Kimi.
- **Hermes Agent:** connect Aisystant MCP in the Hermes settings to load the instructions automatically.

For a comparison of IWE support in Claude Code, Codex, and Kimi Code, see the table in the "First day with a new agent" section of [AGENT-VENDOR-SETUP.md](docs/AGENT-VENDOR-SETUP.md). Other agents (Cursor, Copilot, Gemini) need adaptation. See [PORTABILITY.md](docs/PORTABILITY.md).

</details>

<details>
<summary><b>Does IWE work on Linux and Windows?</b></summary>

Standard use cases work on macOS and Linux. Strategist automation uses launchd on macOS and systemd on Linux. The cloud option uses GitHub Actions. On Windows, testing covers some components in Git Bash with native Python, including the Strategist lock (#1030). However, `session-guard.sh` and session Opening require WSL2. In native Git Bash, they fail early because they rely on Unix `fcntl` locking (#1032). Full setup and updates on Windows still need testing. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) § Windows and [PLATFORM-COMPAT.md](docs/PLATFORM-COMPAT.md).

</details>

<details>
<summary><b>The agent sometimes says PreToolUse hook did not respond before its timeout. What is wrong?</b></summary>

The most likely cause is insufficient RAM. See the "Something not working?" section of [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) for a fix.

</details>

<details>
<summary><b>What if my computer is off or asleep?</b></summary>

The cloud scheduler (GitHub Actions) runs even when your computer is off. Local agents keep the computer awake while they work (macOS: `caffeinate`, Linux: `systemd-inhibit`). On laptops, consider configuring automatic wake and preventing sleep. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

</details>

<details>
<summary><b>Is my data safe?</b></summary>

IWE protects data in three places: locally, on GitHub through private repositories, and on the Platform through per-user data isolation. See [DATA-POLICY.md](docs/DATA-POLICY.md) for details.

</details>

<details>
<summary><b>How does IWE differ from Obsidian, Notion, or Logseq?</b></summary>

Obsidian stores notes. IWE provides a **workspace** with Protocols, AI agents, and Knowledge Formalization. For notes, you can open the separate governance Repository (`DS-strategy`) in Obsidian. Open that folder as your vault. Obsidian does not support the IWE root (`~/IWE`) as a vault: it contains very large Markdown files, such as `FPF/FPF-Spec.md`, which cause Obsidian to show a white screen. Use VS Code to browse the entire workspace.

</details>

<details>
<summary><b>Do I need to write code?</b></summary>

No. The Template comes preconfigured. Run `setup.sh` to install it, then work with the agent in natural language.

</details>

<details>
<summary><b>How do I set my Strategizing day?</b></summary>

In `memory/day-rhythm-config.yaml`, replace `strategy_day: sunday` with the setting for your preferred day. See [LEARNING-PATH.md](docs/LEARNING-PATH.md) for details.

</details>

<details>
<summary><b>Did the Repository clone into ~ instead of ~/IWE?</b></summary>

Run all setup commands in the same terminal. A new terminal starts in `~`. Remove the cloned folder from `~`, then run `cd ~/IWE` and clone again. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) for details.

</details>


Practical reference: [Learning Path Quick Reference](docs/learning-path/11-quick-reference.md).

---

## IWE community

- [GitHub Discussions](https://github.com/iwesys/IWE/discussions): ask questions, share ideas, and show your setup.
- [Issues](https://github.com/iwesys/IWE/issues): report bugs and request Features.
- **Private Telegram community for Practitioners:** review Work Products, share setup experience, and get direct support. Join through the **"IWE for Practitioners"** seminar (5,000 RUB) in the [@aist_me_bot](https://t.me/aist_me_bot) bot.

## Contributing to development

See [CONTRIBUTING.md](CONTRIBUTING.md).

**For IWE team developers (T4+):** start with [Developer Getting Started](docs/developer/). In 10 minutes, you can learn how the development pipeline works (6 stations, double output) and complete your first task.

## License

MIT

