# IWE — Intellectual Work Environment

[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.42.2-blue.svg)](CHANGELOG.md)
[![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux%20%7C%20Windows%20(partial)-lightgrey.svg)](docs/PLATFORM-COMPAT.md)

<img src="docs/assets/orz-cycle.svg" alt="Open, Work, Close: the same cycle at every scale - session, day, week" width="100%">

> A working environment for intellectual work with AI agents. Your knowledge, plans, and conclusions are stored in your own repositories and are not lost between sessions. Works with Claude Code, Codex, Kimi Code, and Hermes.


## Get Started

You need Git, Node.js, GitHub CLI, Claude Code (or another agent), and at least 4 GiB of free RAM.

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

Tell the agent: **"Let's run the first strategic session"**. It will help define goals, build the first plan, and configure the environment.

| Your situation | Where to go |
|---|---|
| Git, Node.js, and Claude Code are already installed | [Quick Start](docs/QUICK-START.md), 15 minutes to your first session |
| Clean machine | [Full Installation](docs/SETUP-GUIDE.md), 30–60 minutes |
| Different agent (Codex, Kimi Code, Hermes) or not macOS | [Portability](docs/PORTABILITY.md) |
| Hearing about IWE for the first time | [Onboarding Guide](docs/onboarding/onboarding-guide.md), no technical jargon |

---

## Why This Exists

AI assistants answer questions well, but most people run into the same problems:

- **Context is scattered.** Decisions and plans live in different tools, and the next session or a different agent cannot see them.
- **Knowledge does not accumulate.** A month after a course or a solved problem, you can no longer reconstruct your chain of reasoning.
- **The AI thinks for you.** You got an answer, but you did not become more competent.
- **No system.** Plans in notes, tasks in your head, knowledge in chats — and it is unclear where the time goes.

IWE is structured like an IDE, but for thinking: knowledge, planning, and AI agents are brought together into one environment.

| IDE (for code) | IWE (for thinking) |
|---|---|
| Editor: you write code | Modular Exocortex: you capture knowledge |
| Compiler: checks syntax | Principles: verify correctness of decisions |
| Linter: improves quality | ArchGate: evaluates architectural decisions |

**Core principle: exoskeleton, not prosthetic.** IWE amplifies your thinking; it does not replace it. See: [principles-vs-skills.md](docs/principles-vs-skills.md).

## What This Looks Like in Practice

- In the morning, the Strategist builds a day plan: a Telegram notification and a DayPlan file in the repository.
- You open VS Code, run `claude`, and the agent already knows the plan and suggests starting with the most important task.
- During work, the agent records valuable conclusions into the knowledge base.
- At session closing, the result is captured, the plan is updated, and the next session starts from the same point.
- On Monday, the Strategist prepares a draft week plan, and you discuss it in a strategic session.

## Key Concepts

| Concept | What it is |
|---|---|
| **Modular Exocortex** | Your external Memory: files with plans, context, and conclusions that the agent reads in every session. Grows with you |
| **Work Rhythm (ORZ)** | Opening → Work → Closing. The ritual of every session, day, and week: at Opening the agent checks the plan, during Work it records knowledge, at Closing it captures the result. Without Opening, work is unplanned; without Closing, the result is lost |
| **Pack** | The formalized knowledge base of your domain — the single source of truth for domain knowledge. See: [LEARNING-PATH.md](docs/LEARNING-PATH.md) |
| **ArchGate** | Evaluation of an architectural decision against 7 characteristics, instead of "I think this is fine" |
| **Strategist** | An AI agent that builds day and week plans and tracks Progress. Without it, IWE still works — you plan manually |



### 5 Repository Families

Your Modular Exocortex does not live in a single repository. It lives in a set of repositories with clear boundaries: code, domain knowledge, and personal data do not mix. `setup.sh` creates a minimal starting point (your strategic repository and 3 base principles repositories); the rest are created as needed.

| Family | What it stores | Example name |
|---|---|---|
| Base (`ZP`/`FPF`/`SPF`/`FMT-*`) | Platform principles and formats, delivered ready-made | `ZP`, `FPF` |
| `PACK-*` | Formalized domain knowledge (single source of truth) | `PACK-my-domain` |
| `DS-*` | Code, plans, courses, and other artifacts derived from Pack | `DS-strategy` |
| `PD-*` | Personal data of one type (no code) | `PD-persona`, `PD-metrics` |
| `MC-*` | Data for agents (dialogues, service logs) — people rarely read these | `MC-sessions` |

Data domain map and rationale: [ADR-004](docs/adr/ADR-004-data-domain-map.md).

---

## Who This Is For

For anyone who does intellectual work and wants symbiosis with AI rather than dependence on it:

- **Entrepreneurs and managers:** from weekly planning to formalizing knowledge of their domain.
- **Engineers and developers:** the agent remembers the codebase, technical debt, and roadmap between sessions.
- **Researchers and analysts:** scattered notes become a structured knowledge base.

## Use Cases

### Work Projects

| Scenario | What happens | Details |
|----------|---------------|-----------|
| **Product development** | The agent knows the architecture, technical debt, and roadmap. Each session continues from the previous one | [SC.013](docs/use-cases/USE-CASES.md#sc013-work-session-with-claude-code), [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |
| **Documentation** | Knowledge goes into Pack during work — no need to "write docs later" | [SC.004](docs/use-cases/USE-CASES.md#sc004-knowledge-capture-and-extraction), [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |
| **Project coordination** | Week plan, day plan, Work Product registry: the Strategist helps plan and track Progress | [SC.001](docs/use-cases/USE-CASES.md#sc001-day-planning), [SC.002](docs/use-cases/USE-CASES.md#sc002-week-planning-and-review) |
| **Review and Refactoring** | ArchGate evaluates decisions against 7 characteristics | [SC.015](docs/use-cases/USE-CASES.md#sc015-system-development-ds) |

### Personal Development

| Scenario | What happens | Details |
|----------|---------------|-----------|
| **Taking a course** | The agent helps capture key ideas, checks understanding with questions, and connects new material to what you already know | [SC.003](docs/use-cases/USE-CASES.md#sc003-learning-and-development) |
| **Writing articles** | Creative Pipeline: Fleeting note → draft → Seed → publication; every step is tracked | [SC.005](docs/use-cases/USE-CASES.md#sc005-content-publishing) |
| **Strategizing** | Weekly session: Review of the past week, plan for the new one, check against goals. The Strategist prepares a draft; decisions are yours | [SC.011](docs/use-cases/USE-CASES.md#sc011-strategizing) |
| **Building a knowledge base** | After six months you have a formalized domain knowledge base, not a collection of notes | [SC.014](docs/use-cases/USE-CASES.md#sc014-knowledge-formalization-pack) |

Full catalog of 15 use cases: **[USE-CASES.md](docs/use-cases/USE-CASES.md)**.

---

## What Lives Where

| Folder or file | Contents | Editable? |
|---|---|---|
| `extensions/`, `params.yaml` | Your additions to protocols and settings | Yes — updates do not touch them |
| `CLAUDE.md`, `AGENTS.md` | Agent instructions: Claude Code reads the first, Codex and Kimi Code read the second | Only your own sections — the rest is updated by the platform |
| `memory/` | Agent starting Memory: protocols, Distinctions, reference materials | No — updated by the platform |
| `.claude/`, `.codex/` | Skills, rules, and guard checks for Claude Code and Codex | No; you can add your own Skill to `.claude/skills/` |
| `roles/` | Background roles: Strategist, Extractor, Synchronizer, Auditor | No |
| `docs/` | Documentation | No |
| `setup.sh`, `update.sh`, `setup/`, `scripts/` | Installation, update, and platform service scripts | No |
| `seed/`, `templates/`, `pack-templates/` | Seeds from which the installation creates your strategy repository and Packs | No |
| `guide-kit/` | Tools for assembling a personal guide from your own notes | No |
| `sessions/` | Log of joint agent sessions (`00-index.md`) | Yes — updates do not overwrite the log |
| `shared/rubrics/` | Mastery stage assessment scale for the `/diagnose` Skill | No |
| `exocortex/hindsight/` | Launch of the optional local Hindsight Memory store ([instructions](docs/hindsight-setup.md)) | No |

Everything else (`translation/`, manifest files in the root) supports template Release and translation.

## Customization

IWE updates like a distribution: you receive platform updates and do not lose your settings.

**Extensions (`extensions/`)** add your own blocks to protocols:

```bash
# Add end-of-day reflection
echo "## Day Reflection
- What was difficult?
- What would I do differently?
- What deserves credit?" > extensions/day-close.after.md
```

**Parameters (`params.yaml`)** enable and disable protocol steps:

```yaml
reflection_enabled: true    # Enable reflection
video_check: false          # Disable video check
multiplier_enabled: true    # IWE Multiplier
```

**Updates:** `bash update.sh` updates the platform and preserves your `extensions/`, `params.yaml`, and edits in `CLAUDE.md` (three-way merge).


---

## Documentation

| Document | Contents |
|----------|-----------|
| **[Onboarding Guide](docs/onboarding/onboarding-guide.md)** | What it is, why it exists, and what it consists of — no technical jargon |
| **[Quick Start](docs/QUICK-START.md)** | 15 minutes from `git clone` to your first session, if Git and Claude Code are already installed |
| **[SETUP-GUIDE.md](docs/SETUP-GUIDE.md)** | Step-by-step installation from a clean machine: requirements, modes (core/full), verification, common issue resolution |
| **[LEARNING-PATH.md](docs/LEARNING-PATH.md)** | The IWE learning path: Architecture, principles, protocols, Pack, roles |
| **[DATA-POLICY.md](docs/DATA-POLICY.md)** | What data the platform collects about you, where it is stored, and how to delete it |
| **[DATA-RESIDENCY.md](docs/DATA-RESIDENCY.md)** | Where data you bring into IWE (health, calendar, working hours) can and cannot be sent |
| **[IWE-HELP.md](docs/IWE-HELP.md)** | Quick reference and Q&A |
| **[principles-vs-skills.md](docs/principles-vs-skills.md)** | Why principles matter more than Skills |
| **[CHANGELOG.md](CHANGELOG.md)** | Template change history |

All documents by section: **[documentation table of contents](docs/README.md)**.

---

## FAQ

**Q: Do I need an Anthropic subscription?**
A: For a full installation with Claude Code, Claude Pro ($20/month) is recommended. For unrestricted work, you can upgrade to Claude Max (around $100/month). The minimal installation (`setup.sh --core`) works with any AI CLI. See: [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

**Q: Does it work with AI agents other than Claude?**
A: Yes, four agents are supported out of the box:
- **Claude Code:** full support; reads `CLAUDE.md`; all Skills and guard checks work.
- **Codex** (OpenAI): reads `AGENTS.md`. Skills flagged for Codex (including Day Open and Day Close) are delivered via `.agents/skills`; guard checks are taken from `.codex/` in the working folder after two user approvals. See: [CHATGPT-CODEX-SETUP.md](docs/CHATGPT-CODEX-SETUP.md).
- **Kimi Code** (VS Code): reads `AGENTS.md` automatically when the repository is opened. Customize via `extensions/` or `AGENTS-agent-blocks.md`; Skills are connected through `extra_skill_dirs` ([KIMI-SETUP.md](docs/KIMI-SETUP.md)); the template does not connect guard checks to Kimi Code.
- **Hermes Agent:** connect the aisystant MCP in Hermes settings and it will receive instructions automatically.

What parts of IWE work in Claude Code, Codex, and Kimi Code: see the table in [AGENT-VENDOR-SETUP.md](docs/AGENT-VENDOR-SETUP.md), section "First day with a new agent". Other agents (Cursor, Copilot, Gemini) require adaptation: [PORTABILITY.md](docs/PORTABILITY.md).

**Q: Does it work on Linux and Windows?**
A: On macOS and Linux, standard scenarios work; Strategist automation uses launchd and systemd respectively, and the cloud variant runs via GitHub Actions. On Windows, individual parts have been verified in Git Bash with native Python (the Strategist lock, #1030), but `session-guard.sh` and session opening require WSL2: in native Git Bash they fail upfront due to the Unix `fcntl` lock (#1032). Full installation and update on Windows have not yet been verified. See: [SETUP-GUIDE.md](docs/SETUP-GUIDE.md) § Windows and [PLATFORM-COMPAT.md](docs/PLATFORM-COMPAT.md).

**Q: The agent occasionally prints `PreToolUse hook did not respond before its timeout`. What is broken?**
A: Most likely there is not enough RAM. Solution: [SETUP-GUIDE.md](docs/SETUP-GUIDE.md), section "Something is not working?".

**Q: What if the computer is off or sleeping?**
A: The cloud scheduler (GitHub Actions) works even when the computer is off. Local agents prevent the computer from sleeping while they are working (macOS: `caffeinate`, Linux: `systemd-inhibit`). For laptops, it is worth configuring automatic wake and sleep prevention: see [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).

**Q: Is my data safe?**
A: Three protection zones: local, GitHub (private repositories), and platform (data isolation per user). See: [DATA-POLICY.md](docs/DATA-POLICY.md).

**Q: How is IWE different from Obsidian, Notion, or Logseq?**
A: Obsidian stores notes. IWE provides a **working environment** with protocols, AI agents, and knowledge formalization. For notes, you can open a separate governance repository (`DS-strategy`) in Obsidian — use that folder as the vault. Using the IWE root (`~/IWE`) as an Obsidian vault is not supported: it contains very large Markdown files (for example, `FPF/FPF-Spec.md`) and Obsidian shows a white screen. The full working folder is best viewed in VS Code.

**Q: Do I need to know how to program?**
A: No. The template is already configured, installation runs through `setup.sh`, and you interact with the agent in natural language.

**Q: How do I configure the Strategizing day?**
A: In `memory/day-rhythm-config.yaml`, replace `strategy_day: sunday` with the day you need. See: [LEARNING-PATH.md](docs/LEARNING-PATH.md).

**Q: The clone landed in `~` instead of `~/IWE`?**
A: All installation commands must be run in the same terminal window: a new terminal starts from `~`. Delete the folder from `~` and repeat with `cd ~/IWE`. See: [SETUP-GUIDE.md](docs/SETUP-GUIDE.md).


Practical reference: [learning path quick reference](docs/learning-path/11-quick-reference.md).

---

## IWE Community

- [GitHub Discussions](https://github.com/iwesys/IWE/discussions): questions, ideas, show your setup.
- [Issues](https://github.com/iwesys/IWE/issues): bugs and feature requests.
- **Closed practitioners community on Telegram:** Work Product Reviews, setup experience, direct support. Entry through the Workshop **"IWE for Practitioners"** (5000₽) via the bot [@aist_me_bot](https://t.me/aist_me_bot).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

**IWE team developers (level T4+):** single entry point — [Where to start as a developer](docs/developer/). In 10 minutes you will understand the development pipeline (6 stations, double output) and complete your first task.

## License

MIT

