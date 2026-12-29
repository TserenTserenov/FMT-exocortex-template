# IWE: Bot Reference

> Quick reference on the Intellectual Work Environment (IWE) for bot searches and answers.
> Full setup: [SETUP-GUIDE.md](SETUP-GUIDE.md)
> Not using macOS or Claude Code? → **[PORTABILITY.md](PORTABILITY.md)**
>
> **Source of truth:** Platform Pack entities (available through the `iwe-knowledge` Gateway):
> - `DP.IWE.001` — what IWE is, why it exists, and how it is organized
> - `DP.IWE.002` — IWE Template & Setup, prerequisites, FAQ, and security
> - `DP.EXOCORTEX.001` — exocortex architecture (3 layers and modules)
> - `DP.ARCH.002` — Platform Tiers: T0-T4 + TM1-TM3 + TA1-TA4 + TD1
> - `DP.ROLE.001` — AI role registry

---

## What is IWE?

IWE stands for Intellectual Work Environment. Five kinds describe it (FPF A.7: **role → method → work product**):

| Kind | What it covers | Examples |
|------|----------------|----------|
| **Systems** | Programs with 4D boundaries | Claude Code, Telegram bot, MCP servers, WakaTime, Git, exocortex (files), Neon DB |
| **Descriptions** | Knowledge that systems load | FPF/SPF/ZP, Pack entities, role prompts, exocortex contents |
| **Roles** | Functions, not their performers | Strategist (R1) ← Claude, Extractor (R2), Synchronizer (R8), User ← human |
| **Methods** | Procedures that explain how to do something | ORZ Protocol, Capture-to-Pack, ArchGate, KE, Note-Review |
| **Work products** | What the methods produce | DS-strategy, Pack documents, DS projects, digital twin events |

Full architecture model: [learning path, chapter 1, § 1.2](learning-path/01-what-is-iwe.md). Source of truth: `DP.IWE.001` (through the Gateway: `knowledge_search("IWE architecture")`).

---

## What you need to install IWE

### Required
- macOS, Linux, or Windows (use Git Bash; WSL is optional. The setup has not been tested on a Windows machine. See [SETUP-GUIDE.md § Windows](SETUP-GUIDE.md#00-windows-without-wsl).)
- Git, a GitHub account, and GitHub CLI (`gh`)
- Node.js v18+ and npm
- Claude Code CLI (`npm install -g @anthropic-ai/claude-code`)
- An Anthropic subscription: **Claude Pro** ($20/month) is the recommended starting point. If you need to work without message limits, use **Claude Max** (about $100/month).

### Optional
- VS Code (recommended) or another editor with a terminal. Claude Code runs in any terminal, including Terminal.app and iTerm2. VS Code puts the editor, terminal, and Claude Code extension in one window.
- Telegram (the platform bot) for notes
- WakaTime for tracking work time

---

## How to install IWE

**Setup time: 30–60 minutes**, depending on your terminal experience.

For step-by-step instructions, including how to open a terminal, install dependencies, and troubleshoot problems, see **[SETUP-GUIDE.md](SETUP-GUIDE.md)**.

After setup, you have:
- A fork of the exocortex template in your GitHub account
- CLAUDE.md and memory/ configured for you
- A Strategist AI agent that runs on a schedule
- DS-strategy, a private repository for planning

---

## Knowledge Access (MCP)

MCP (Model Context Protocol) lets Claude Code connect to the platform knowledge base. One Gateway server brings the backends together:

| Server | What it provides | Tools |
|--------|------------------|-------|
| **iwe-knowledge** (Gateway: `mcp.aisystant.com/mcp`) | Search across Pack repositories, guides, and DS (about 5,400 documents), plus digital twin access | `knowledge_search`, `knowledge_get_document`, `knowledge_list_sources`, `dt_read_digital_twin`, `dt_write_digital_twin`, `dt_describe_by_path` |
| **method-library** (open Method Library: `open.aisystant.com/mcp`; no sign-in required; connected by default) | Find a method for a problem and retrieve its Method Library Card | `search`, `read`, `record_outcome` |

> Method Library: The method search sends your query text to the library server and its semantic search provider (OpenAI). Do not include names or personal details. At the end of a conversation about a card, the library receives an anonymous outcome without the conversation text. For opt-out instructions and how the decision works, see SETUP-GUIDE §1.3b, “Method Library.”
>
> As long as `.mcp.json` lists the library, the `iwe-knowledge` entry includes the `X-IWE-Method-Library: direct` header. The Gateway does not serve its own copy of the library, even if the client does not allow the direct connection or has it disabled. To restore access to the library through the Gateway, run `python3 IWE/scripts/method-library-connection.py decline --workspace .`. This removes the entry and the header.

> To search the guides: `knowledge_search("query", source_type="guides")`.

Connect MCP through https://claude.ai/settings/connectors (see SETUP-GUIDE §1.3b). To verify the connection, run `/mcp` in Claude Code. The servers should show **Connected**. Ask “Find documents about principles.” Claude uses `knowledge_search`.

---

## Three roles in IWE

> The exocortex template includes **3 roles** you can use right away: Strategist, Extractor, and Synchronizer. The platform supports 21 roles. Add them as your system develops.
> Full role registry: `DP.ROLE.001` (through the Gateway: `knowledge_search("agent role registry")`).

### Strategist (R1)
Handles planning and reflection. Every morning from Tuesday through Sunday, the Strategist builds the DayPlan from the previous day's commits. On Monday, it prepares for the weekly session. The Strategist does not review Telegram notes automatically. To review them, use the “Note Review” section of the DayPlan, ask Claude Code to “review my notes,” or run `note-review` as shown below.

Run manually in a terminal or the VS Code integrated terminal:
```bash
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh day-plan
# Note Review: the terminal only marks notes as ✅proposed and makes suggestions. Archive only in a Claude Code session, on your instruction.
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review
```

### Extractor (R2)
Extracts knowledge for Pack repositories. It runs in 4 scenarios: session-close (when a session closes), on-demand (when you ask), inbox-check (every 3 hours), and knowledge-audit (a completeness audit).

It always proposes changes and never writes without your approval (human-in-the-loop).

To install from a terminal: `bash ~/IWE/IWE/roles/extractor/install.sh`

### Synchronizer (R8)
Acts as the central dispatcher. It uses bash, not AI. It manages all role schedules, sends Telegram notifications, and runs a nightly code review.

To install from a terminal: `bash ~/IWE/IWE/roles/synchronizer/install.sh`

---

## ORZ Protocol (daily work)

Each Claude Code session has three phases:

**Opening.** Give Claude a task. Claude uses WP Gate to check whether the task is in the WeekPlan. If not, it offers to add it. Claude announces the role, method, and estimate.

**Work.** Claude carries out the task. At work milestones, it captures knowledge: “Capture: [what] → [where].”

**Closing.** Say “close the session.” Claude commits and pushes changes, updates memory, and creates a backup.

---

## Memory (3 Layers)

| Layer | File | When it loads |
|-------|------|---------------|
| Working Memory | `memory/MEMORY.md` | Always (automatic context) |
| Rules | `CLAUDE.md` | Always (automatic context) |
| Reference Memory | `memory/*.md` | On request |

MEMORY.md contains personal information, such as current tasks and the week's work products. Update it each session.
`DS-strategy/docs/WP-REGISTRY.md` is the complete WP-Registry, from newest to oldest (DP.WP.015). Update it at Closing when a status changes.
The remaining memory/*.md files belong to the platform. `update.sh` updates them from upstream.

---

## Updating IWE

```bash
cd ~/IWE/IWE
bash update.sh          # update
bash update.sh --check  # check without applying updates
```

For GitHub requests, the updater tries a nonempty `GH_TOKEN` first, then
`GITHUB_TOKEN`, then a signed-in `gh` session. It uses anonymous `curl`
only when no explicit authentication is available. If a request using an
explicit token or `gh` fails, the updater stops instead of falling back
to anonymous access. It does not pass the token value in process arguments
or print it in traces. For requests that use a token, `CURL_OPTS` accepts
only `--insecure` and numeric timeout and retry options. The updater blocks
tracing, extra headers, configuration options, and output files before it
makes the network request. It also disables the user's `.curlrc` for these
requests.

The updater changes CLAUDE.md, memory/ (except MEMORY.md), role prompts, and scripts.
It leaves MEMORY.md, DS-strategy/, routing.md, and personal settings untouched.

---

## Telegram Notes

The platform's Telegram bot ([how to find it](SETUP-GUIDE.md)) accepts notes in two formats:
- `.Note text` (a period followed by text)
- `.` in a reply to a message or with a forwarded message

Notes go to `DS-strategy/inbox/fleeting-notes.md` and wait for your decision. Note-Review is manual and does not run automatically in the evening. There are three ways to start it: use the “Note Review” section of the DayPlan for a quick review during Day Open; ask Claude Code to “review my notes” to go through all the steps in `roles/strategist/prompts/note-review.md`, with archiving only on your instruction; or run `bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review` in a terminal to mark notes as `✅proposed` and get suggestions without archiving anything.

---

## Common problems

**Claude Code does not start** — Check your Anthropic subscription and run `claude --version`. Start with Pro ($20/month). Use Max (about $100/month) if needed.

**The Strategist does not build a plan** — On macOS, run `launchctl list | grep strategist`. On Linux, run `systemctl --user list-timers | grep strategist`. If the Strategist is not listed, run `bash roles/strategist/install.sh`.

**MEMORY.md does not load** — Check the path: `~/.claude/projects/-Users-<username>-IWE/memory/MEMORY.md`. The directory name represents the workspace path with hyphens in place of slashes.

**DS-strategy is missing** — Create it manually: `mkdir -p ~/IWE/DS-strategy/{current,inbox,docs,archive} && cd ~/IWE/DS-strategy && git init`.

**Notes do not arrive from Telegram** — Check your subscription in the platform's Telegram bot. Use a period followed by text (`.My note`).

**MCP does not work (Claude does not search the knowledge base)** — Run `/mcp` in Claude Code. The servers should show **Connected**. If they are missing, add them through https://claude.ai/settings/connectors (see SETUP-GUIDE §1.3b).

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
| Exocortex | IWE memory subsystem (CLAUDE.md + MEMORY.md + memory/) |
| Pack | Domain knowledge base (the source of truth for the domain) |
| DS-strategy | Personal strategy hub (private repository) |
| WP Gate | Check that asks whether a task is in the WeekPlan |
| ORZ | Opening → Work → Closing (the three session phases) |
| Capture | Recording knowledge as you work |
| Platform-space | Standard files that update from upstream |
| User-space | Personal files that updates never overwrite |
| Routing | Knowledge routing table that shows where to put captures |
| Marp | Tool for creating slides from Markdown. Workflow: `.md` → preview (VS Code) → PDF/HTML (`marp --pdf`). Use it to create slide decks designed to be read as documents. |
| MCP | Model Context Protocol, which gives Claude Code access to external knowledge bases |
| iwe-knowledge | MCP Gateway server (`mcp.aisystant.com/mcp`) for searching Pack repositories, guides, and DS and accessing the digital twin |
| method-library | Open Method Library (`open.aisystant.com/mcp`) with search and Method Library Cards. No sign-in required. |

---

---

## Creating a Pack (domain knowledge base)

A Pack is a repository of formalized domain knowledge. It is the source of truth for everything Claude needs to know about the domain.

**When you need a Pack:**
- You work in the same domain regularly.
- You want Claude to know your domain's terms and patterns.
- You want to stop repeating the same context in every session.

**How to create a Pack:** Enter `/pack-new` in Claude Code.

The skill guides you through choosing a domain, naming the Pack, setting up its structure, and planning what to add.

**After you create the Pack,** use `/ke` (Knowledge Extraction) to capture knowledge as you work.

For details, see [PACK-CREATION.md](PACK-CREATION.md).

---

## Additional resources

**In this repository:**
- [SETUP-GUIDE.md](SETUP-GUIDE.md) — step-by-step setup from scratch to a working IWE
- [LEARNING-PATH.md](LEARNING-PATH.md) — full learning path: principles, protocols, agents, Pack, and the state of the art (SOTA)
- [PACK-CREATION.md](PACK-CREATION.md) — how to create a Pack: domain, name, structure, and content
- [principles-vs-skills.md](principles-vs-skills.md) — why skills alone are not enough: principles and the generative hierarchy

**In the Pack (use `knowledge_search` through the Gateway):**
- `DP.IWE.001` — what IWE is, why it exists, the 5 architecture kinds, and how IWE compares with an exocortex, agents, and a second brain
- `DP.IWE.002` — IWE Template & Setup: prerequisites, cost, roles, ORZ, FAQ, and security
- `DP.EXOCORTEX.001` — Modular Exocortex: 3 layers, template-sync, and standard vs. personal files
- `DP.ARCH.002` — Platform Tiers: T0-T4 + TM1-TM3 + TA1-TA4 + TD1, and what each tier offers
- `DP.ROLE.001` — full AI role registry (21 roles)

