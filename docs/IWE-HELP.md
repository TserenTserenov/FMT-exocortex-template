# IWE: Bot Reference

> A quick reference on the Intellectual Work Environment (IWE) for bot searches and answers.
> Full setup: [SETUP-GUIDE.md](SETUP-GUIDE.md)
> Not using macOS or Claude Code? → **[PORTABILITY.md](PORTABILITY.md)**
>
> **Source of truth:** Platform Pack entities (available through the `iwe-knowledge` Gateway):
> - `DP.IWE.001` — what IWE is, why it exists, and how it is structured
> - `DP.IWE.002` — Template and setup, prerequisites, FAQ, and security
> - `DP.EXOCORTEX.001` — Exocortex Architecture (3 layers, Modules)
> - `DP.ARCH.002` — tiers T0-T4 + TM1-TM3 + TA1-TA4 + TD1
> - `DP.ROLE.001` — AI Role Registry

---

## What is IWE?

IWE stands for Intellectual Work Environment. Five views describe it (FPF A.7: **Role → Method → Work Product**):

| View | What it covers | Examples |
|------|----------------|----------|
| **Systems** | Programs with 4D boundaries | Claude Code, Telegram bot, MCP servers, WakaTime, Git, Exocortex (files), Neon DB |
| **Descriptions** | Knowledge that Systems load | FPF/SPF/ZP, Pack entities, Role prompts, Exocortex contents |
| **Roles** | The function, not the Role Performer | Strategist (R1) ← Claude, Extractor (R2), Synchronizer (R8), User ← Human |
| **Methods** | Procedures for doing the work | ORZ Protocol, Capture-to-Pack, ArchGate, KE, Note-Review |
| **Work Products** | What the work produces | DS-strategy, Pack documents, DS projects, Digital Twin events |

Full architectural model: [learning path, chapter 1, § 1.2](learning-path/01-what-is-iwe.md). Source of truth: `DP.IWE.001` (through the Gateway: `knowledge_search("IWE Architecture")`).

---

## Setup requirements

### Required
- macOS, Linux, or Windows (use Git Bash on Windows; WSL is not required. Setup on a Windows machine remains unverified. See [SETUP-GUIDE.md § Windows](SETUP-GUIDE.md#00-windows-without-wsl))
- Git, a GitHub account, and GitHub CLI (`gh`)
- Node.js v18+ and npm
- Claude Code CLI (`npm install -g @anthropic-ai/claude-code`)
- Anthropic subscription: **Claude Pro** ($20/month) is the recommended starting point. If you need to work without message count limits, use **Claude Max** (about $100/month).

### Optional
- VS Code (recommended) or any other editor with a terminal. Claude Code is a CLI and runs in any terminal, including Terminal.app and iTerm2. VS Code puts the editor, terminal, and Claude Code extension in one window
- Telegram (@aist_me_bot) for notes
- WakaTime to track work time

---

## How to install IWE

**Setup time: 30–60 minutes**, depending on your experience with the terminal.

For step-by-step instructions on opening a terminal, installing all dependencies, and troubleshooting, see **[SETUP-GUIDE.md](SETUP-GUIDE.md)**.

After setup, you have:
- A fork of the Exocortex Template in your GitHub account
- CLAUDE.md and memory/ configured for you
- A Strategist (AI agent) that runs automatically on a schedule
- DS-strategy, a private Repository for planning

---

## Knowledge access (MCP)

MCP (Model Context Protocol) lets Claude Code connect to the Platform knowledge base. One Gateway server brings together all backends:

| Server | What it provides | Tools |
|--------|------------------|-------|
| **iwe-knowledge** (Gateway: `mcp.aisystant.com/mcp`) | Search across Pack Repositories, guides, and DS (about 5,400 documents), plus access to the Digital Twin | `knowledge_search`, `knowledge_get_document`, `knowledge_list_sources`, `dt_read_digital_twin`, `dt_write_digital_twin`, `dt_describe_by_path` |
| **method-library** (open Method Library: `open.aisystant.com/mcp`, no sign-in; connected by default) | Finds a Method that addresses a difficulty and returns its Method Library Card | `search`, `read`, `record_outcome` |

> Method Library: The library server and its semantic search provider (OpenAI) receive the text of each Method search query. Do not include names or personal information. At the end of a conversation about a Method Library Card, submit an anonymous outcome without the conversation text. To decide whether to use the library or opt out, see SETUP-GUIDE §1.3b, “Method Library.”
>
> While the library has an entry in `.mcp.json`, the `iwe-knowledge` entry includes the `X-IWE-Method-Library: direct` header. The Gateway does not serve its own copy of the library, even if the client does not allow the direct connection or the connection is disabled. To restore access through the Gateway, run `python3 IWE/scripts/method-library-connection.py decline --workspace .` (this removes the entry and the header).

> Search the guides: `knowledge_search("query", source_type="guides")`.

Connect MCP at https://claude.ai/settings/connectors (see SETUP-GUIDE §1.3b). To verify the connection, run `/mcp` in Claude Code. The servers should show Connected. Ask “Find documents about principles” to have Claude use `knowledge_search`.

---

## Three Roles in IWE

> The Exocortex Template includes **3 Roles** you can use right away: Strategist, Extractor, and Synchronizer. The Platform supports 21 Roles. Add more as your System develops.
> Full Role Registry: `DP.ROLE.001` (through the Gateway: `knowledge_search("agent role registry")`).

### Strategist (R1)
Handles planning and Reflection. Every morning from Tuesday through Sunday, the Strategist creates a day plan from the previous day's commits. On Monday, it prepares for the weekly Session. It does not review Telegram notes automatically. To review notes, use the “Note-Review” section of the day plan, ask Claude Code to “review the notes” in a Session, or run the `note-review` command below.

Run manually (in a terminal or the integrated terminal in VS Code):
```bash
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh day-plan
# Note-Review: the terminal only marks notes as ✅proposed and makes suggestions. Archive only in a Claude Code session when you ask.
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review
```

### Extractor (R2)
Extracts Knowledge into Pack Repositories. It runs in four scenarios: session-close (when a Session ends), on-demand (when requested), inbox-check (every 3 hours), and knowledge-audit (to check completeness).

It always proposes changes and never writes without human approval.

Install in a terminal: `bash ~/IWE/IWE/roles/extractor/install.sh`

### Synchronizer (R8)
Acts as the central dispatcher (Bash, not AI). It manages schedules for all Roles, sends Telegram notifications, and runs a nightly code Review.

Install in a terminal: `bash ~/IWE/IWE/roles/synchronizer/install.sh`

---

## ORZ Protocol (daily work)

Each Claude Code Session has three stages:

**Opening.** Give Claude a task. Claude checks the WP Gate: Is the task in the week plan? If not, Claude suggests adding it. Claude announces the Role, Method, and Assessment.

**Work.** Claude performs the task. At Work milestones, Claude captures Knowledge: “Capture: [what] → [where].”

**Closing.** Say “close the session.” Claude commits, pushes, updates Memory, and creates a Backup.

---

## Memory (3 layers)

| Layer | File | When it loads |
|-------|------|---------------|
| Working Memory | `memory/MEMORY.md` | Always (automatic context) |
| Rules | `CLAUDE.md` | Always (automatic context) |
| Reference Memory | `memory/*.md` | On request |

MEMORY.md holds personal information: current tasks and the week's Work Products. Claude updates it in each Session.
`DS-strategy/docs/WP-REGISTRY.md` is the full Registry of Work Products, newest first (DP.WP.015). Claude updates it during Closing when a status changes.
The other memory/*.md files belong to the Platform. Run `update.sh` to update them from upstream.

---

## Updating IWE

```bash
cd ~/IWE/IWE
bash update.sh          # apply updates
bash update.sh --check  # check without applying updates
```

For GitHub requests, the updater tries a nonempty `GH_TOKEN` first, then `GITHUB_TOKEN`,
then an authenticated `gh` session. It uses anonymous `curl` only if none of these
authentication methods is available. If an explicit token or `gh` fails, the updater
stops without falling back to anonymous access. It does not pass the token value as a
process argument or print it in trace output. For requests with a token, `CURL_OPTS`
accepts only `--insecure` and numeric timeout and retry options. The updater blocks
tracing, extra headers, configuration options, and output files before making the
network request. It also disables the user's `.curlrc` for that request.

The updater changes CLAUDE.md, memory/ (except MEMORY.md), Role prompts, and Scripts.
It leaves MEMORY.md, DS-strategy/, routing.md, and personal settings unchanged.

---

## Telegram notes

The @aist_me_bot bot accepts notes in two formats:
- `.Note text` (a period followed by text)
- `.` + a reply to or forward of a message

Notes go to `DS-strategy/inbox/fleeting-notes.md` and wait for your decision. Note-Review runs manually, not automatically in the evening. You can review notes in three ways: use the “Note-Review” section of the day plan for a quick review during Day Open; ask Claude Code to “review the notes” in a Session to follow all the steps in `roles/strategist/prompts/note-review.md` (Claude archives notes only when you ask); or run `bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review` in a terminal (it only marks notes as `✅proposed` and makes suggestions, without archiving).

---

## Common problems

**Claude Code does not start** — Check your Anthropic subscription and run `claude --version`. Start with Pro ($20/month). Switch to Max (about $100/month) if needed.

**The Strategist does not create a plan** — On macOS, run `launchctl list | grep strategist`. On Linux, run `systemctl --user list-timers | grep strategist`. If the Strategist does not appear, run `bash roles/strategist/install.sh`.

**MEMORY.md does not load** — Check the path: `~/.claude/projects/-Users-<username>-IWE/memory/MEMORY.md`. The directory name is the workspace path with hyphens in place of path separators.

**DS-strategy does not exist** — Create it manually: `mkdir -p ~/IWE/DS-strategy/{current,inbox,docs,archive} && cd ~/IWE/DS-strategy && git init`.

**Telegram notes do not arrive** — Check your subscription in @aist_me_bot. Use a period followed by text (`.My note`).

**MCP does not work (Claude does not search the knowledge base)** — Check the connection with `/mcp` in Claude Code. The servers should show Connected. If they do not appear, add them at https://claude.ai/settings/connectors (see SETUP-GUIDE §1.3b).

**How to set up Telegram notifications** — Create `~/.config/aist/env`:
```bash
export TELEGRAM_BOT_TOKEN="your-token"
export TELEGRAM_CHAT_ID="your-id"
```

---

## Glossary

| Term | Meaning |
|------|---------|
| IWE | Intellectual Work Environment |
| Exocortex | The IWE Memory Subsystem (CLAUDE.md + MEMORY.md + memory/) |
| Pack | A Domain knowledge base (the source of truth for a Domain) |
| DS-strategy | A personal strategy hub (a private Repository) |
| WP Gate | A check: Is the task in the week plan? |
| ORZ | Opening → Work → Closing (the three stages of a Session) |
| Capture | Recording Knowledge as you work |
| Platform-space | Standard files that update from upstream |
| User-space | Personal files that updates never overwrite |
| Routing | The Knowledge routing table (where to put each Capture) |
| Marp | A tool for creating slides from Markdown. Workflow: `.md` → preview (VS Code) → PDF/HTML (`marp --pdf`). Use it to create Sliduments |
| MCP | Model Context Protocol, which gives Claude Code access to external knowledge bases |
| iwe-knowledge | Gateway MCP server (`mcp.aisystant.com/mcp`): search across Packs, guides, and DS, plus access to the Digital Twin |
| method-library | Open Method Library (`open.aisystant.com/mcp`): search and access Method Library Cards without signing in |

---

---

## Creating a Pack (Domain knowledge base)

A Pack is a Repository of formalized Domain Knowledge. It is the source of truth: put everything Claude needs to know about the Domain here.

**When you need a Pack:**
- You regularly work in the same Domain
- You want Claude to know your Domain's terms and patterns
- You want to stop repeating the same context in every Session

**How to create one:** Enter `/pack-new` in Claude Code.

The Skill guides you through choosing the Domain, naming the Pack, setting up its structure, and creating a Roadmap for adding Knowledge.

**After you create the Pack**, use `/ke` (Knowledge Extraction) to add Knowledge as you work.

For details, see [PACK-CREATION.md](PACK-CREATION.md).

---

## Additional materials

**In this Repository:**
- [SETUP-GUIDE.md](SETUP-GUIDE.md) — step-by-step setup, from scratch to a working IWE
- [LEARNING-PATH.md](LEARNING-PATH.md) — the complete learning path: principles, Protocols, agents, Packs, and SoTA
- [PACK-CREATION.md](PACK-CREATION.md) — creating a Pack: Domain, name, structure, and content
- [principles-vs-skills.md](principles-vs-skills.md) — why Skills alone are not enough: principles and the generative hierarchy

**In the Pack (through the Gateway's `knowledge_search`):**
- `DP.IWE.001` — what IWE is, why it exists, its five architectural views, and how it compares with Exocortexes, agents, and second brains
- `DP.IWE.002` — Template and setup: prerequisites, cost, Roles, ORZ, FAQ, and security
- `DP.EXOCORTEX.001` — Modular Exocortex: 3 layers, template-sync, and standard versus personal files
- `DP.ARCH.002` — tiers T0-T4 + TM1-TM3 + TA1-TA4 + TD1: what is available at each tier
- `DP.ROLE.001` — full AI Role Registry (21 Roles)

