# IWE: Bot Reference

> A quick reference on the Intellectual Work Environment (IWE) for bot search and responses.
> Full installation guide: [SETUP-GUIDE.md](SETUP-GUIDE.md)
> Not on macOS or not using Claude Code? → **[PORTABILITY.md](PORTABILITY.md)**
>
> **Source-of-truth:** Pack entities of the Platform (available through Gateway `iwe-knowledge`):
> - `DP.IWE.001` — what IWE is, why it exists, Architecture
> - `DP.IWE.002` — Template and installation, prerequisites, FAQ, security
> - `DP.EXOCORTEX.001` — Modular Exocortex Architecture (3 layers, modules)
> - `DP.ARCH.002` — tiers T0–T4 + TM1–TM3 + TA1–TA4 + TD1
> - `DP.ROLE.001` — AI role registry

---

## What IWE Is

IWE (Intellectual Work Environment) is an intellectual work environment. It is described through five views (FPF A.7: **Role → Method → Work Product**):

| View | What | Examples |
|------|------|---------|
| **Systems** | Programs with 4D boundaries | Claude Code, Telegram bot, MCP servers, WakaTime, Git, Exocortex (files), Neon DB |
| **Descriptions** | Knowledge loaded into systems | FPF/SPF/ZP, Pack entities, role prompts, Exocortex content |
| **Roles** | Function, not performer | Strategist (R1) ← Claude, Extractor (R2), Synchronizer (R8), User ← Human |
| **Methods** | "How to do" procedures | ORZ protocol, Capture-to-Pack, ArchGate, KE, Note-Review |
| **Work Products** | What is produced | DS-strategy, Pack documents, DS projects, Digital Twin events |

Full architectural model: [learning path, chapter 1, § 1.2](learning-path/01-what-is-iwe.md). Source-of-truth: `DP.IWE.001` (through Gateway: `knowledge_search("IWE architecture")`).

---

## What You Need for Installation

### Required
- macOS, Linux, or Windows (through Git Bash — WSL is not required; not tested on real Windows hardware, see [SETUP-GUIDE.md § Windows](SETUP-GUIDE.md#00-windows-without-wsl))
- Git + GitHub account + GitHub CLI (`gh`)
- Node.js v18+ and npm
- Claude Code CLI (`npm install -g @anthropic-ai/claude-code`)
- Anthropic subscription: **Claude Pro** ($20/month) — recommended for getting started. If needed — **Claude Max** (~$100/month) for work without message limits.

### Optional
- VS Code (recommended) or any other editor with a terminal. Claude Code is a CLI and works in any terminal (Terminal.app, iTerm2, etc.). VS Code is convenient: editor + terminal + Claude Code extension in one window.
- Telegram (@aist_me_bot) — for notes
- WakaTime — work time tracking

---

## How to Install IWE

**Installation time: 30–60 minutes** (depends on experience with the terminal).

A detailed step-by-step guide (including how to open a terminal, install all dependencies, and what to do if something goes wrong): **[SETUP-GUIDE.md](SETUP-GUIDE.md)**

Installation results:
- A fork of the Exocortex Template in your GitHub
- CLAUDE.md and memory/ — configured for you
- Strategist (AI agent) — on an automatic schedule
- DS-strategy — a private repository for planning

---

## Knowledge Access (MCP)

MCP (Model Context Protocol) is the Protocol through which Claude Code connects to the Platform knowledge base. A single Gateway server aggregates all backends:

| Server | What it provides | Tools |
|--------|-----------------|-------|
| **iwe-knowledge** (Gateway: `mcp.aisystant.com/mcp`) | Search across Pack repositories, guides, DS (~5400 documents) + Digital Twin | `knowledge_search`, `knowledge_get_document`, `knowledge_list_sources`, `dt_read_digital_twin`, `dt_write_digital_twin`, `dt_describe_by_path` |

> Search across guides: `knowledge_search("query", source_type="guides")`.

MCP connects through https://claude.ai/settings/connectors (see SETUP-GUIDE §1.3b). Check: `/mcp` in Claude Code → servers Connected. Ask "Find documents about principles" — Claude uses `knowledge_search`.

---

## Three Roles in IWE

> The Exocortex Template includes **3 roles** available immediately: Strategist, Extractor, Synchronizer. The Platform supports 21 roles — they are activated as the system develops.
> Full role registry: `DP.ROLE.001` (through Gateway: `knowledge_search("agent role registry")`).

### Strategist (R1)
Planning and Reflection. Every morning (Tue–Sun) it generates a day plan from yesterday's commits. Monday is preparation for the weekly session. Notes from Telegram are not processed automatically: processing happens manually (the "Note Review" section in the day plan, the request "process notes" in a Claude Code session, or the `note-review` command below).

Manual run (in the terminal or the VS Code integrated terminal):
```bash
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh day-plan
# Note review: from the terminal — only the ✅proposed markers and suggestions; archiving only in a Claude Code session, at your word
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review
```

### Extractor (R2)
Knowledge extraction into Pack repositories. 4 scenarios: session-close (on session close), on-demand (on request), inbox-check (every 3 hours), knowledge-audit (completeness audit).

Always proposes, never writes without approval (human-in-the-loop).

Installation (in the terminal): `bash ~/IWE/IWE/roles/extractor/install.sh`

### Synchronizer (R8)
Central dispatcher (bash, not AI). Manages the schedule of all roles, sends notifications to Telegram, performs a nightly code review.

Installation (in the terminal): `bash ~/IWE/IWE/roles/synchronizer/install.sh`

---

## ORZ Protocol (Daily Work)

Every session in Claude Code has three phases:

**Opening.** You give a task → Claude checks the WP Gate (is it in the week plan?). If not — it offers to add it. It announces the Role, Method, and estimate.

**Work.** Claude performs the task. At Work milestones it captures knowledge: "Capture: [what] → [where]".

**Closing.** Say "close" → Claude commits, pushes, updates Memory, creates a Backup.

---

## Memory (3 Layers)

| Layer | File | When loaded |
|-------|------|-------------|
| Operational | `memory/MEMORY.md` | Always (auto-context) |
| Rules | `CLAUDE.md` | Always (auto-context) |
| Reference | `memory/*.md` | On request |

MEMORY.md — personal (current tasks, weekly Work Products). Edited every session.
`DS-strategy/docs/WP-REGISTRY.md` — the full registry of all Work Products from most recent to first (DP.WP.015). Updated on Close when status changes.
Other `memory/*.md` — Platform files. Updated from upstream through `update.sh`.

---

## Updating IWE

```bash
cd ~/IWE/IWE
bash update.sh          # update
bash update.sh --check  # check without applying
```

For GitHub requests, the updater first uses a non-empty `GH_TOKEN`, then
`GITHUB_TOKEN`, then an authenticated `gh`, and only without explicit
authorization — anonymous `curl`. An error from an explicit token or `gh`
stops the update without falling back to anonymous access; the token value
is not passed in process arguments and is not printed in the trace. For a
request with a token, `CURL_OPTS` accepts only `--insecure` and numeric
timeout/retry parameters; trace flags, additional headers, configuration,
and output files are blocked before the network request; the user's
`.curlrc` is disabled for such a request.

Updated: CLAUDE.md, memory/ (except MEMORY.md), role prompts, scripts.
Not touched: MEMORY.md, DS-strategy/, routing.md, personal settings.

---

## Telegram Notes

The @aist_me_bot bot accepts notes:
- `.Note text` (period + text)
- `.` + reply to or forward of a message

Notes go to `DS-strategy/inbox/fleeting-notes.md` and wait for your decision. Note-Review happens manually; it does not run automatically in the evening. Three ways: the "Note Review" section in the day plan (a mini-review during Day Opening); the request "process notes" in a Claude Code session (all steps per `roles/strategist/prompts/note-review.md`, archiving only at your word); the command `bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review` in the terminal (only `✅proposed` markers and suggestions, no archiving).

---

## Common Problems

**Claude Code does not start** — check your Anthropic subscription and `claude --version`. You can start with the Pro plan ($20/month). If needed — Max (~$100/month).

**Strategist does not generate a plan** — macOS: `launchctl list | grep strategist`. Linux: `systemctl --user list-timers | grep strategist`. If missing — `bash roles/strategist/install.sh`.

**MEMORY.md does not load** — check the path: `~/.claude/projects/-Users-<username>-IWE/memory/MEMORY.md`. The directory name equals the path to the workspace with hyphens.

**DS-strategy not created** — manually: `mkdir -p ~/IWE/DS-strategy/{current,inbox,docs,archive} && cd ~/IWE/DS-strategy && git init`.

**Notes do not arrive from Telegram** — check your subscription in @aist_me_bot. Format: period + text (`.My note`).

**MCP does not work (Claude does not search the knowledge base)** — check the connection: `/mcp` in Claude Code. Servers must show Connected. If they are missing — add them through https://claude.ai/settings/connectors (see SETUP-GUIDE §1.3b).

**How to configure Telegram notifications** — create `~/.config/aist/env`:
```bash
export TELEGRAM_BOT_TOKEN="your-token"
export TELEGRAM_CHAT_ID="your-id"
```

---

## Glossary

| Term | Meaning |
|------|---------|
| IWE | Intellectual Work Environment |
| Exocortex | IWE Memory subsystem (CLAUDE.md + MEMORY.md + memory/) |
| Pack | Domain knowledge base (source-of-truth for a domain) |
| DS-strategy | Personal strategic hub (private repository) |
| WP Gate | Check: is the task in the week plan? |
| ORZ | Opening → Work → Closing (three session phases) |
| Capture | Knowledge capture during work |
| Platform-space | Standard files, updated from upstream |
| User-space | Personal files, never overwritten |
| Routing | Knowledge routing table (where to place captures) |
| Marp | Tool for creating slides from Markdown. Workflow: `.md` → preview (VS Code) → PDF/HTML (`marp --pdf`). Used for Sliduments |
| MCP | Model Context Protocol — Claude Code access to external knowledge bases |
| iwe-knowledge | Gateway MCP server (`mcp.aisystant.com/mcp`): search across Pack, guides, DS + Digital Twin |

---

---

## Creating a Pack (Domain Knowledge Base)

A Pack is a repository with formalized domain knowledge. It is the source-of-truth: everything Claude needs to know about the domain lives here.

**When you need a Pack:**
- You work regularly in one area
- You want Claude to know the terms and patterns of your area
- You are tired of repeating context in every session

**How to create one:** type `/pack-new` in Claude Code.

The Skill will guide you through: choosing a domain → Pack name → structure → content roadmap.

**After creating a Pack**, populate it through `/ke` (Knowledge Extraction) — capture knowledge as you work.

Details: [PACK-CREATION.md](PACK-CREATION.md)

---

## Additional Materials

**In this repository:**
- [SETUP-GUIDE.md](SETUP-GUIDE.md) — step-by-step installation (from zero to a working IWE)
- [LEARNING-PATH.md](LEARNING-PATH.md) — full learning path: principles, protocols, agents, Pack, SOTA
- [PACK-CREATION.md](PACK-CREATION.md) — creating a Pack: domain, name, structure, content
- [principles-vs-skills.md](principles-vs-skills.md) — why skills are not enough: principles and the generative hierarchy

**In Pack (through Gateway `knowledge_search`):**
- `DP.IWE.001` — what IWE is, why it exists, 5 architectural views, comparisons (vs Exocortex, vs agents, vs second brain)
- `DP.IWE.002` — Template and installation: prerequisites, cost, roles, ORZ, FAQ, security
- `DP.EXOCORTEX.001` — Modular Exocortex: 3 layers, template-sync, standard/personal
- `DP.ARCH.002` — tiers T0–T4 + TM1–TM3 + TA1–TA4 + TD1: what is available at each level
- `DP.ROLE.001` — full AI role registry (21 roles)

