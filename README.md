# IWE — Intellectual Work Environment


[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.43.2-blue.svg)](CHANGELOG.md)
[![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux%20%7C%20Windows%20(partial)-lightgrey.svg)](docs/PLATFORM-COMPAT.md)

<img src="docs/assets/orz-cycle.svg" alt="Open, Work, Close: the same cycle at every scale - session, day, week" width="100%">

> A workspace for intellectual work with AI agents. Your repositories hold your knowledge, plans, and findings so you do not lose them between sessions. IWE works with Claude Code, Codex, Kimi Code, and Hermes.

**[Quick Start](docs/QUICK-START.md)** · **[Beginner's Guide](docs/onboarding/onboarding-guide.md)** · **[Learning Path](docs/LEARNING-PATH.md)** · **[Use Cases](docs/use-cases/USE-CASES.md)** · **[Documentation](docs/README.md)**

| What you get | How it works |
|---|---|
| **Memory across sessions** | The agent reads plans, decisions, and findings from your files and picks up where you left off |
| **Work rhythm** | Sessions, days, and weeks follow the same cycle: Opening, Work, Closing |
| **Knowledge base** | You capture findings as you work instead of putting them off |
| **Freedom to choose your agent** | You keep your files, so you can switch agents without losing what you have accumulated |

## Get started

You need Git, Node.js, GitHub CLI (`gh`), Claude Code or another agent, and at least 4 GiB of available RAM.

```bash
mkdir -p ~/IWE && cd ~/IWE
gh repo fork iwesys/IWE --clone
cd IWE
bash setup.sh
```

> **Your copy of the template on GitHub is public.** Do not push personal plans, notes, or settings from the `IWE` directory. Setup creates a separate private repository for them. If you need a private copy of the template, see the [setup guide, §1.2b](docs/SETUP-GUIDE.md).

After setup:

```bash
cd ~/IWE
claude
```

Tell the agent: **“Let us run our first strategy session.”** The agent helps you define your goals, draft your first plan, and set up your environment.

| Your situation | Where to go |
|---|---|
| You already have Git, Node.js, and Claude Code | [Quick Start](docs/QUICK-START.md): 15 minutes to your first session |
| You are starting with a clean machine | [Full Setup](docs/SETUP-GUIDE.md): 30–60 minutes |
| You use another agent (Codex, Kimi Code, Hermes) or an operating system other than macOS | [Portability](docs/PORTABILITY.md) |
| You are new to IWE | [Beginner's Guide](docs/onboarding/onboarding-guide.md): no technical jargon |

---

## Why use IWE?

AI assistants answer questions well, but most people still run into the same problems:

- **Context is scattered.** Decisions and plans live in different tools. The next session or a different agent cannot see them.
- **Knowledge does not accumulate.** A month after finishing a course or solving a problem, you can no longer reconstruct your thinking.
- **AI thinks for you.** You get an answer, but you do not build your own competency.
- **There is no system.** Plans live in notes, tasks stay in your head, and knowledge sits in chats. You cannot tell where your time goes.

IWE works like an IDE for thinking: it brings knowledge, Planning, and AI agents into one environment.

| IDE (for code) | IWE (for thinking) |
|---|---|
| Editor: write code | Exocortex: capture knowledge |
| Compiler: checks syntax | Principles: check whether decisions are sound |
| Linter: improves quality | Architecture Gate: assesses architecture decisions |

**Main principle: an Exoskeleton, not a prosthesis.** IWE supports your thinking instead of replacing it. See [principles-vs-skills.md](docs/principles-vs-skills.md).

## What this looks like in practice

- In the morning, the Strategist prepares a DayPlan: you get a Telegram notification and a DayPlan file in your repository.
- Open VS Code and run `claude`. The agent already knows the plan and suggests starting with the top priority.
- As you work, the agent records useful findings in the knowledge base.
- During session Closing, the agent records the result and updates the plan. The next session picks up where you left off.
- On Monday, the Strategist drafts a WeekPlan, and you discuss it in a strategy session.

## Key concepts

| Concept | What it means |
|---|---|
| **Exocortex** | Your external memory: files with plans, context, and findings that the agent reads in every session. It grows with you |
| **ORZ** | Opening → Work → Closing. Every session, day, and week follows this routine. During Opening, the agent checks the plan. During Work, it captures knowledge. During Closing, it records the result. Without Opening, work has no plan. Without Closing, you lose the result |
| **Pack** | The formalized knowledge base for your Domain. It is the single authoritative source of Domain knowledge. See [LEARNING-PATH.md](docs/LEARNING-PATH.md) |
| **Architecture Gate** | An Assessment of an architecture decision against seven Characteristics instead of relying on “this seems good to me” |
| **Strategist** | An AI agent that prepares the DayPlan and WeekPlan and tracks Progress. IWE also works without it: you plan manually |



### 5 repository families

Your Exocortex spans several repositories with clear boundaries. Code, Domain knowledge, and personal data stay separate. `setup.sh` creates a minimal starting set: your strategy repository and three Base repositories that contain principles. Add the others as needed.

| Family | What it stores | Example name |
|---|---|---|
| Base (`ZP`/`FPF`/`SPF`/`FMT-*`) | Platform principles and formats, ready to use | `ZP`, `FPF` |
| `PACK-*` | Formalized Domain knowledge (the authoritative source) | `PACK-my-domain` |
| `DS-*` | Code, plans, and courses derived from a Pack | `DS-strategy` |
| `PD-*` | Personal data of a single type (no code) | `PD-persona`, `PD-metrics` |
| `MC-*` | Data for agents, such as conversations and operational logs. People do not usually read it | `MC-sessions` |

Data domain map and rationale: [ADR-004](docs/adr/ADR-004-data-domain-map.md).

---

## Who it is for

IWE is for anyone who does intellectual work and wants to work with AI without becoming dependent on it:

- **Entrepreneurs and managers:** from weekly Planning to formalizing knowledge in your Domain.
- **Engineers and developers:** the agent remembers the codebase, technical debt, and Roadmap across sessions.
- **Researchers and analysts:** turn scattered notes into a structured knowledge base.

## Use cases

### Work projects

| Use case | What happens | Learn more |
|----------|---------------|-----------|
| **Product development** | The agent knows the Architecture, technical debt, and Roadmap. Each session picks up where the last one left off | [SC.013](docs/use-cases/USE-CASES.md#sc013-work-session-with-claude-code), [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |
| **Maintaining documentation** | Capture knowledge in the Pack as you work. There is no need to write the documentation later | [SC.004](docs/use-cases/USE-CASES.md#sc004-knowledge-capture-and-extraction), [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |
| **Project coordination** | Use a WeekPlan, a DayPlan, and a WP-Registry. The Strategist helps you plan and track Progress | [SC.001](docs/use-cases/USE-CASES.md#sc001-day-planning), [SC.002](docs/use-cases/USE-CASES.md#sc002-week-planning-and-review) |
| **Review and Refactoring** | The Architecture Gate assesses decisions against seven Characteristics | [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |

### Personal development

| Use case | What happens | Learn more |
|----------|---------------|-----------|
| **Taking a course** | The agent helps you capture key ideas, asks questions to check your Understanding, and connects new ideas to what you already know | [SC.003](docs/use-cases/USE-CASES.md#sc003-learning-and-development) |
| **Writing articles** | The Creative Pipeline tracks each Step: note → draft → Seed → publication | [SC.005](docs/use-cases/USE-CASES.md#sc005-content-publishing) |
| **Strategizing** | In a weekly session, review the past week, plan the next one, and check your goals. The Strategist prepares a draft. You make the decisions | [SC.011](docs/use-cases/USE-CASES.md#sc011-strategizing) |
| **Building a knowledge base** | After six months, you have a formalized Domain knowledge base, not just a collection of notes | [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |

Full catalog of 15 use cases: **[USE-CASES.md](docs/use-cases/USE-CASES.md)**.

---

## Where things live

| Directory or file | What it contains | Can you edit it? |
|---|---|---|
| `extensions/`, `params.yaml` | Your additions to Protocols and your settings | Yes. Updates leave them alone |
| `CLAUDE.md`, `AGENTS.md` | Agent instructions. Claude Code reads the first file. Codex and Kimi read the second | Only your own sections. The Platform updates the rest |
| `memory/` | The agent's initial Memory: Protocols, Distinctions, and reference material | No. The Platform updates it |
| `.claude/`, `.codex/` | Skills, rules, and safety checks for Claude Code and Codex | No. You can add your own Skill in `.claude/skills/` |
| `roles/` | Background Roles: Strategist, Extractor, Synchronizer, Auditor | No |
| `docs/` | Documentation | No |
| `setup.sh`, `update.sh`, `setup/`, `scripts/` | Platform setup, update, and maintenance Scripts | No |
| `seed/`, `templates/`, `pack-templates/` | Templates that setup uses to create your strategy repository and Packs | No |
| `guide-kit/` | Tools for assembling a personal guide from your own notes | No |
| `sessions/` | Log of shared agent sessions (`00-index.md`) | Yes. Updates do not overwrite the log |
| `exocortex/hindsight/` | Scripts for starting the optional local Hindsight memory store ([instructions](docs/hindsight-setup.md)) | No |

The remaining files (`translation/` and the Manifest files at the root) support Template Releases and translation.

## Customization

IWE updates like a software distribution: you get Platform updates without losing your settings.

**Extensions (`extensions/`)** let you add your own blocks to Protocols:

```bash
# Add reflection at the end of the day
echo "## Daily Reflection
- What was difficult?
- What would I do differently?
- What went well?" > extensions/day-close.after.md
```

**Parameters (`params.yaml`)** turn Protocol Steps on and off:

```yaml
reflection_enabled: true    # Enable Reflection
video_check: false          # Disable the video check
multiplier_enabled: true    # IWE multiplier
```

**Updates:** `bash update.sh` updates the Platform and keeps your `extensions/`, `params.yaml`, and edits to `CLAUDE.md` through a three-way merge.


---

## Documentation

| Document | What it covers |
|----------|-----------|
| **[Beginner's Guide](docs/onboarding/onboarding-guide.md)** | What IWE is, why it matters, and what it contains, without technical jargon |
| **[Quick Start](docs/QUICK-START.md)** | 15 minutes from `git clone` to your first session if you already have Git and Claude Code |
| **[SETUP-GUIDE.md](docs/SETUP-GUIDE.md)** | Step-by-step setup on a clean machine: requirements, modes (core/full), how to verify setup, and how to fix common problems |
| **[LEARNING-PATH.md](docs/LEARNING-PATH.md)** | The IWE Learning Path: Architecture, principles, Protocols, Packs, and Roles |
| **[DATA-POLICY.md](docs/DATA-POLICY.md)** | What data the Platform collects about you, where it stores the data, and how to delete it |
| **[DATA-RESIDENCY.md](docs/DATA-RESIDENCY.md)** | Where you can and cannot send the data you bring into IWE, such as health, calendar, and work-time data |
| **[IWE-HELP.md](docs/IWE-HELP.md)** | Quick help and frequently asked questions |
| **[principles-vs-skills.md](docs/principles-vs-skills.md)** | Why principles matter more than Skills |
| **[CHANGELOG.md](CHANGELOG.md)** | Template change history |

All documents by section: **[documentation index](docs/README.md)**.

---

## FAQ

<details>
<summary><b>Do I need an Anthropic subscription?</b></summary>

Claude Pro ($20/month) is the recommended plan for a full setup with Claude Code. For higher usage limits, you can upgrade to Claude Max (about $100/month). The minimal setup (`setup.sh --core`) works with any AI CLI. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

</details>

<details>
<summary><b>Does IWE work with AI agents other than Claude?</b></summary>

Yes. IWE supports four agents out of the box:
- **Claude Code:** full support. It reads `CLAUDE.md` and runs all Skills and safety checks.
- **Codex** (OpenAI): reads `AGENTS.md`. It loads Skills marked for Codex, including Day Open and Day Close, through `.agents/skills`. It loads safety checks from `.codex/` in the working directory after you grant two permissions. See [CHATGPT-CODEX-SETUP.md](docs/CHATGPT-CODEX-SETUP.md).
- **Kimi Code** (VS Code): reads `AGENTS.md` automatically when you open the repository. Customize it through `extensions/` or `AGENTS-agent-blocks.md`, and load Skills through `extra_skill_dirs` ([KIMI-SETUP.md](docs/KIMI-SETUP.md)). The Template does not enable safety checks for Kimi.
- **Hermes Agent:** connect Aisystant MCP in the Hermes settings to load the instructions automatically.

To see which IWE features work with Claude Code, Codex, and Kimi Code, see the table in the “First day with a new agent” section of [AGENT-VENDOR-SETUP.md](docs/AGENT-VENDOR-SETUP.md). Other agents (Cursor, Copilot, Gemini) require adaptation: [PORTABILITY.md](docs/PORTABILITY.md).

</details>

<details>
<summary><b>Does IWE work on Linux and Windows?</b></summary>

Standard workflows run on macOS and Linux. Strategist automation uses launchd on macOS and systemd on Linux. The cloud option runs through GitHub Actions. On Windows, some components pass testing in Git Bash with native Python, including Strategist locking (#1030). However, `session-guard.sh` and session opening require WSL2. They fail early in native Git Bash because they rely on Unix `fcntl` locking (#1032). A full setup and update on Windows still need testing. See the Windows section of [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) and [PLATFORM-COMPAT.md](docs/PLATFORM-COMPAT.md).

</details>

<details>
<summary><b>The agent sometimes says PreToolUse hook did not respond before its timeout. What went wrong?</b></summary>

The most likely cause is insufficient RAM. See the troubleshooting section of [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

</details>

<details>
<summary><b>What if my computer is off or asleep?</b></summary>

The cloud scheduler (GitHub Actions) runs even when your computer is off. Local agents keep the computer awake while they run (macOS: `caffeinate`, Linux: `systemd-inhibit`). On a laptop, consider setting it to wake automatically and stay awake. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

</details>

<details>
<summary><b>Is my data safe?</b></summary>

IWE protects data in three places: on your computer, on GitHub through private repositories, and on the Platform through per-user data isolation. See [DATA-POLICY.md](docs/DATA-POLICY.md).

</details>

<details>
<summary><b>How does IWE differ from Obsidian, Notion, or Logseq?</b></summary>

Obsidian stores notes. IWE provides a **workspace** with Protocols, AI agents, and Knowledge Formalization (Pack). To use Obsidian for notes, open the separate governance repository (`DS-strategy`) as your vault. Do not use the IWE root (`~/IWE`) as an Obsidian vault. It contains very large Markdown files, such as `FPF/FPF-Spec.md`, that cause Obsidian to show a blank screen. Use VS Code to browse the whole workspace.

</details>

<details>
<summary><b>Do I need to write code?</b></summary>

No. The Template comes configured. Run `setup.sh` to install it, then talk to the agent in natural language.

</details>

<details>
<summary><b>How do I choose a day for Strategizing?</b></summary>

In `memory/day-rhythm-config.yaml`, replace `strategy_day: sunday` with the day you want. See [LEARNING-PATH.md](docs/LEARNING-PATH.md).

</details>

<details>
<summary><b>Did the repository clone into ~ instead of ~/IWE?</b></summary>

Run all setup commands in the same terminal. A new terminal starts in `~`. Delete the cloned directory from `~` and try again after running `cd ~/IWE`. See [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

</details>


Practical reference: [Learning Path Quick Reference](docs/learning-path/11-quick-reference.md).

---

## IWE community

- [GitHub Discussions](https://github.com/iwesys/IWE/discussions): ask questions, share ideas, or show your setup.
- [Issues](https://github.com/iwesys/IWE/issues): report bugs and request features.
- **Private Telegram community for Practitioners:** discuss Work Products, share setup experience, and get direct support. Join through the **“IWE for Practitioners”** seminar (RUB 5,000) in the [@aist_me_bot](https://t.me/aist_me_bot) bot.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

**For IWE team developers (T4+):** start with [Getting Started as a Developer](docs/developer/). In 10 minutes, learn how the development pipeline works (six stations, double output) and complete your first task.

## License

MIT

