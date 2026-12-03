# 11. Quick Reference

> IWE learning path, chapter 11 of 11. [Table of Contents](../LEARNING-PATH.md)

> **FAQ Architecture:** Practical questions ("how to do") — here. Domain questions ("what is", "why") — [DP.IWE.002 §11](../../../PACK-digital-platform/pack/digital-platform/02-domain-entities/DP.IWE.002-iwe-template-and-setup.md#11-frequently-asked-questions-faq) (source of truth for the bot).

## Protocols and Workflow

| Question | Answer | Where |
|----------|--------|-------|
| Where do I record knowledge? | Pack (domain), CLAUDE.md (rule), memory/ (lesson) | [CLAUDE.md](../../CLAUDE.md) § 2 |
| Can I skip the WP Gate? | Only if ≤15 min, research, or emergency bug fix | [CLAUDE.md](../../CLAUDE.md) § 2 |
| How do I propose a solution? | Start with ArchGate (7 characteristics, veto filter with no aggregate score) | [CLAUDE.md](../../CLAUDE.md) § 5 |
| How do I close a session? | Close Protocol (15 steps) | § 5.1c |
| Why does a pending Work Product not appear in the plan? | Check the activation condition in WP-REGISTRY (date/dep/on-demand) | § 5.5 |
| What do I do with old pending Work Products? | Dormant Review during strategizing: archive or assign a condition | § 5.5 |
| How do I change the strategizing day? | `strategy_day: saturday` in `memory/day-rhythm-config.yaml` | § 5.5 |
| Why is there no DayPlan on Monday? | On strategy_day the daily plan is embedded in the WeekPlan | § 5.1, 5.5 |

## Repositories and Structure

| Question | Answer | Where |
|----------|--------|-------|
| What type is this repo? | See `REPO-TYPE.md` in the repo | `<repo>/REPO-TYPE.md` |
| Is this a system or an episteme? | Distinction #1 | [hard-distinctions.md](../../memory/hard-distinctions.md) |
| How do I create a DS project? | `gh repo create DS-my-project --private` + CLAUDE.md | § 4.4 |
| What is S2R? | Format for project repos (3×3 matrix) | § 4.3 |
| How do I configure CLAUDE.md for a new repo? | Type + linked Packs + repo-specific rules | § 5.4 |

## Knowledge and Pack

| Question | Answer | Where |
|----------|--------|-------|
| Which SOTA applies? | Priority trio | [sota-reference.md](../../memory/sota-reference.md) |
| Where is domain knowledge? | Pack repositories or Knowledge MCP | § 6.5 |
| How do I create a Pack? | 11 SPF stages | § 6.2 |
| What does a Pack entity ID mean? | `CONTEXT.TYPE.NNN` | § 4.5 |

## Navigation and Tools

| Question | Answer | Where |
|----------|--------|-------|
| Which perimeter am I in? | L4 (Personal IWE), if T4+. L2 (Platform), if T1–T3 | § 2.1 |
| Where do I add a tool? | IntegrationGate: identify the perimeter | § 8.4 |
| How do I update the template? | `bash update.sh` | § 2.5 |
| Where is my strategy? | `DS-strategy/docs/Strategy.md` | § 5.5 |
| How do I set up WakaTime? | `/setup-wakatime` in Claude Code | § 2.6 |
| Where is my Digital Twin? | Bot → `/twin` | § 2.6 |
| How do I join the club? | [systemsworld.club](https://systemsworld.club) | § 2.6 |
| What are FPF, SPF, ZP? | Three principle levels: ZP → FPF → SPF → Pack. Each generates the next | § 3.1 |
| What can the bot do? | Marathon, Feed, Consultation, Notes, /twin, /profile | [DP.IWE.002 §11](../../../PACK-digital-platform/pack/digital-platform/02-domain-entities/DP.IWE.002-iwe-template-and-setup.md#bot-and-profile) |
| What is my tier? | `/twin` or `/profile` in the bot. T0–T4, determined automatically | [DP.IWE.002 §11](../../../PACK-digital-platform/pack/digital-platform/02-domain-entities/DP.IWE.002-iwe-template-and-setup.md#bot-and-profile) |
| How do I use notes? | `.text` in the bot → accumulate → Note-Review → routing | [DP.IWE.002 §11](../../../PACK-digital-platform/pack/digital-platform/02-domain-entities/DP.IWE.002-iwe-template-and-setup.md#notes) |
| How do I set up IWE on Windows? | Git Bash (installed with Git for Windows) + VS Code — WSL is not required but remains an option | § 11 "Windows: Git Bash or WSL?" |

## Common Problems and Solutions

### "Claude loses context between sessions"

**What happens.** You describe a task in detail in the chat — Claude understands and works. A new session starts and it is as if nothing happened.

**Why.** Claude Code does not "remember" the chat. Only what is written to files persists between sessions: MEMORY.md, CLAUDE.md, memory/*.md, Work Product files in inbox/. If information existed only in the chat, it is gone.

**What to do.**
1. **WP file = persistent task memory.** When a Work Product is created through WP Gate, Claude writes the context to `DS-strategy/inbox/WP-{N}-slug.md`. In the next session it reads this file and restores the context.
2. **If the WP file was not created** — the task was likely assessed as ≤2h and ≤1 session. Say: *"Create a context file for this task."* Or add a rule to `<repo>/CLAUDE.md`: *"Always create a WP file when adding a Work Product."*
3. **Bulk task intake** (from Obsidian, notes, backlog): create one Work Product "Triage tasks from [source]". The result is a set of WP files in inbox/ with full context for each task. Sort them by dissatisfactions at a strategy session later.

**Key point:** Claude does not lose context — it does not write context unless told where to put it. The Close Protocol (§ 5.1) + WP files solve this problem.

### "Obsidian shows a white screen when opening IWE"

**What happens.** Obsidian tries to index the entire `~/IWE`, including large technical Markdown files. For example, `FPF/FPF-Spec.md` can occupy many megabytes and the interface freezes on a white screen.

**What to do.** Open only a separate governance repository (`DS-strategy`) as the vault in Obsidian. The `~/IWE` root is not supported as a vault. Use VS Code to view the entire workspace. Do not add large technical repositories to the Obsidian vault via a symlink.

### "Pack is not used during work"

**What happens.** You placed knowledge in a Pack repository. But during work Claude does not see it and does not take it into account.

**Why.** Claude automatically sees only 3 things: MEMORY.md, CLAUDE.md, memory/*.md. Pack repositories are files on disk that Claude does not read without an explicit command.

**Three ways to connect a Pack** (from simple to powerful):

| Method | When | What to do |
|--------|------|------------|
| **1. Direct link** | Pack <50 files | Add the Pack path to `memory/navigation.md`. When setting a task say: *"Context: see Pack-X/entity-Y.md"* |
| **2. Index in CLAUDE.md** | Pack 50–100 files | Add a list of key Pack entities to `<repo>/CLAUDE.md` or `memory/navigation.md` |
| **3. Gateway MCP** | Pack >100 files | Configure knowledge search via Gateway for your Packs (DP.IWE.002 § 7.1). Claude will be able to search the entire base |

**Practical minimum:** Add a section with links to your Packs in `memory/navigation.md`:
```
## My Pack Repositories
| Pack | Path | Topic |
|------|------|-------|
| PACK-my-domain | ~/IWE/PACK-my-domain/ | Key entities of my domain |
```

### "I do not understand what gets recorded where"

**One-line rule:** if Claude must see it **every** session — MEMORY.md or CLAUDE.md. Everything else is files Claude reads on request.

| What | Where | Why there |
|------|-------|-----------|
| Week task list (Work Products) | `MEMORY.md` | Claude sees it every session, checks via WP Gate |
| Rules for all projects | `~/IWE/CLAUDE.md` | Claude sees it every session |
| Rules for one project | `<repo>/CLAUDE.md` | Claude sees it when working in that repo |
| Reference material (terms, checklists) | `memory/*.md` | Claude reads on trigger (§ 5.2) |
| Details of each task | `DS-strategy/inbox/WP-*.md` | Claude reads when opening a task (Ritual, step 3) |
| Domain knowledge | Pack repositories | Claude reads on explicit request or via MCP |
| Strategy, dissatisfactions | `DS-strategy/docs/` | Strategist (R1) uses during planning |

**Where memory/ is physically located:** `~/.claude/projects/{workspace-hash}/memory/`. This is a hidden Claude Code folder. Backup → `DS-strategy/exocortex/`.

### "Work Products are not created automatically"

WP Gate **must** fire on every task. If it does not fire, check:

1. **Is CLAUDE.md in place?** The file `~/IWE/CLAUDE.md` must exist and contain the "Session Stages — ORZ" section.
2. **Is MEMORY.md in place?** `~/.claude/projects/{workspace-hash}/memory/MEMORY.md` must contain the "Current Week Work Products" table.
3. **Is protocol-open.md in place?** `memory/protocol-open.md` next to MEMORY.md.
4. **Is the task >15 min?** Tasks ≤15 min are exempt from WP Gate.
5. **Which model?** Opus follows protocols more reliably. Sonnet may skip steps. Opus is recommended for first sessions. Haiku is for trivial tasks only (renaming, formatting, search) and cron agents.

If everything is in place but WP Gate still does not fire — check that CLAUDE.md contains the line: *"WP Gate: For ANY task → Opening Protocol."*

### "What can I change in CLAUDE.md, and what should I not change?"

| Zone | Can I change? | Examples |
|------|---------------|---------|
| **Your own rules** | Yes, freely | "Always write commits in English", "Use pytest" |
| **MEMORY.md** | Yes, this is your data | Tasks, statuses, notes |
| **memory/*.md** | With care | Adding lessons is fine. Changing protocols — only with understanding of consequences |
| **Root CLAUDE.md** (standard) | With a caveat | update.sh will overwrite the standard part. Add your own additions to the end of sections |

**Safe pattern:** Add your rules to `<repo>/CLAUDE.md` (not affected by update.sh).

### "Why is the folder structure designed this way?"

```
DS-strategy/
├── docs/        ← Long-lived (strategy, dissatisfactions) — changes rarely
├── current/     ← Current (week/day plan) — changes daily
├── inbox/       ← Incoming (task contexts, notes) — processed and moved out
├── drafts/      ← Drafts (posts, ideas) — TTL ≤7 days
├── archive/     ← Closed (completed plans) — for retrospective
└── exocortex/   ← Backup of memory/ — safety net
```

The **Inbox → Processing → Archive** pattern: incoming items are processed → result goes to docs/ or Pack → original is archived. Nothing accumulates without control.

You can change the structure, but preserve the "active / incoming / closed" separation — without it the inbox will grow without bound.

### "What can the strategist do?"

Main scenarios:

| # | Scenario | Trigger | What it does | Result |
|---|----------|---------|--------------|--------|
| 1 | **Day Open** | Morning (trigger) | 7 steps: yesterday → plan → self-development → pomodoros → IWE → world → record | DayPlan |
| 2 | **Day Close** | Evening (trigger) | Results → what was learned → recognition → setup for tomorrow | Updated DayPlan |
| 3 | session-prep | Monday morning (auto) | Analysis of last week + MAPSTRATEGIC from all repos | Draft WeekPlan |
| 3b | strategy-session | Manual | Interactive review of dissatisfactions → priorities | Approved WeekPlan |
| 4 | week-review | Sunday evening (auto) | WakaTime metrics + what was done + lessons | "Results W{N}" section in WeekPlan |
| 5 | add-wp | Manual | Add a new task to the plan (4 locations) | Updated WeekPlan + WP file |
| 6 | note-review | On demand | Classify notes → Pack/inbox/archive | Routed notes |

**The strategist cannot:** write code, access Pack without MCP, deploy. It plans, reflects, and routes.

### "How do I work with IWE on two devices (laptop + desktop)?"

**What happens.** You have two computers (possibly on different operating systems). You need an identical environment and the ability to switch between them.

**Architecture.** IWE consists of layers with different synchronization mechanisms:

| # | Layer | Mechanism | Cross-OS |
|---|-------|-----------|---------|
| 1 | Repos (code, Pack, DS) | git push/pull | Yes |
| 2 | Exocortex (CLAUDE.md, memory/) | git backup in DS-strategy → restore on the second device | Yes |
| 3 | Claude Code config (.claude/) | Part in git (exocortex backup), part local | Yes (JSON) |
| 4 | VS Code | Settings Sync (built-in, via GitHub) | Yes |
| 5 | MCP servers | Config template + envsubst (paths differ between OS) | Template + platform-specific |
| 6 | Secrets (.env, API keys) | Password manager (1Password CLI / Bitwarden CLI) | Yes |
| 7 | Cron/LaunchAgents | macOS: plist. Linux: systemd/cron. Setup script in repo | Different formats |
| 8 | Packages (brew, apt) | Brewfile (macOS) + Linux equivalent | Setup script |

**Critical rule: Push before switch.** Before switching to another device — push all dirty repos. Check:

```bash
for repo in ~/IWE/*/; do
  [ -d "$repo/.git" ] && git -C "$repo" status --porcelain | grep -q . && echo "DIRTY: $repo"
done
```

**Cross-OS notes:**
- **Paths:** Use `~/IWE/` (tilde is cross-platform) or the `$IWE_HOME` variable
- **Symlinks:** `memory/` → `.claude/...` — each device runs its own `setup.sh` to create symlinks
- **LaunchAgents vs systemd:** Templates for both are stored in the repo; `setup.sh` installs the correct one
- **MCP paths:** `claude_desktop_config.json` contains absolute paths — use a template + envsubst or platform-specific configs
- **Line endings:** `.gitattributes` with `* text=auto`

**Bootstrapping a new device:**

```bash
git clone <all-repos> ~/IWE/
cd ~/IWE && ./setup.sh   # creates symlinks, installs packages, configures cron
```

`setup.sh` detects the OS (`uname`) and performs the required actions. It lives in DS-ecosystem-development (local governance repo) or a dotfiles repo.

**Where:** § 2.2 (from template to workspace), § 5.2 (memory)

### "Windows: Git Bash or WSL?"

**What happens.** You are on Windows. Claude Code is installed, but it is unclear which terminal to use — Git Bash (MINGW64) or WSL.

**Answer (revised 23.07, updated 11.10 — issue #1180): Git Bash is sufficient for a basic installation and everyday work with hooks. For `session-guard.sh` and peer sessions WSL2 is required** — the script uses `flock`/`fcntl` semaphores that are unavailable in native Git Bash (MINGW64). IWE consists of bash scripts + Node.js. The MCP server that actually appears in the template's `.mcp.json` (`iwe-knowledge`, HTTP at `mcp.aisystant.com`) is a remote service and does not care which terminal launched Claude Code on the client. The only real bash dependency is Claude Code hooks (pre/post-commit etc.) that call `.sh` files via the system shell: they work if `bash` (the one installed with Git for Windows) is on the system `PATH`. Details → [SETUP-GUIDE.md § Windows](../SETUP-GUIDE.md#00-windows-without-wsl).

**When to use WSL instead:** you need automation without a permanently open window (cron-like local scheduling is not natively available on bare Windows; WSL with `systemd` configured gives a full `cron`/`launchd` equivalent) **or** you prefer a full Linux environment for other reasons. For scheduling without local automation there is a simpler path — the cloud option via GitHub Actions (not tied to the OS).

**If you want WSL:**
1. Install WSL: `wsl --install` in PowerShell (as administrator)
2. Inside WSL: `mkdir -p ~/IWE && cd ~/IWE` — all repositories must be in the WSL filesystem, **not** under `/mnt/c/`
3. VS Code: install the "WSL" extension (ms-vscode-remote.remote-wsl)
4. Open VS Code: `code .` from the WSL terminal → VS Code connects to WSL
5. Terminal in VS Code (Ctrl+`) → verify it is WSL (bash/zsh), not PowerShell/MINGW64
6. Claude Code: `npm install -g @anthropic-ai/claude-code` inside WSL
7. `cd ~/IWE && claude` — ready

**Why keep files in WSL and not on the Windows drive (if you chose WSL)?** The WSL filesystem (`~/`) is 5–10 times faster than accessing `/mnt/c/` (the Windows drive through WSL). Watch scripts, git operations, and MCP indexing on `/mnt/c/` run critically slowly.

**An honest caveat.** Neither path has been tested live on Windows by this team (the template CI matrix runs only `ubuntu-latest`/`macos-latest`; there is no Windows runner). If you encounter a specific breakage in Git Bash — not a general "something is wrong" but a reproducible symptom — open an issue in IWE. That is more valuable than guessing in advance.

### "I do not understand what to record in notes"

**What happens.** You see the notes feature in the bot (`.text`), but you do not know what to record there. Everyday tasks? Ideas? Everything?

**Rule:** notes = incoming stream for intellectual work (inbox). Record:
- **Thoughts and ideas** — things that occur to you during the day that you do not want to lose
- **Observations from reading** — noticed something useful in a book or article → `.text`
- **Questions for review** — did not understand something in a course → `.why is a meta-meta-model needed?`
- **Captures** — knowledge that needs to be formalized in a Pack

**Do not record:**
- Everyday tasks ("buy oil") — use to-do apps for those (Todoist, Apple Reminders)
- Exact quotes without your own interpretation — a quote without a thought is dead text

**Note states:** `.text` → bot saves → accumulates → Note-Review (manually: "Review notes" section in the day plan, request "review notes" in a Claude Code session, or `bash roles/strategist/scripts/strategist.sh note-review` from the terminal, annotations and suggestions only) → proposal for where to route: Pack (knowledge), Work Product (task), or archive (no longer relevant); the decision is yours.

### "The bot's answers are not what I am asking"

**What happens.** You ask the bot a question and the answer is either off-topic, too superficial, or gets cut off.

**Three causes and solutions:**

| Cause | How to recognize | What to do |
|-------|-----------------|------------|
| **Question outside the knowledge base** | The bot answers in general terms without citing specific documents | The bot knows what is in the knowledge base (Gateway iwe-knowledge). Ask more precisely: "What does course X say about Y?" instead of the abstract "tell me about Y" |
| **Long answer is truncated** | Text cuts off mid-sentence | Telegram limits message length. Ask: "continue" or "give a brief version" |
| **Context is lost** | The bot does not remember what you asked a minute ago | Each question in Consultation mode is a separate request. Formulate the question in full, without references to "as I already said" |

**If the answer is completely inadequate** — give it a 👎. This triggers automatic classification (feedback_triage) and the problem is included in the developer report.

## Recommended Learning Sequence

### Day 1: Orientation (1.5 hours)
1. System perimeters (§ 2.1) — 10 min
2. From template to workspace (§ 2.2) — 15 min
3. 3 repository types (§ 4.1) — 15 min
4. Principle hierarchy (§ 3.1) — 15 min
5. 5 key distinctions from § 3.2: #1 (system ≠ episteme), #2 (method ≠ tool), #5 (role ≠ agent ≠ tool), #11 (process ≠ service ≠ scenario), #22 (platform ≠ template ≠ personal) — 15 min

### Day 2: Work Protocols (2 hours)
1. ORZ fractal: Day + Session (§ 5.1) — 20 min
2. Session Open: WP Gate + Ritual (§ 5.1b) — 15 min
3. Three-layer memory (§ 5.2) — 10 min
4. Capture-to-Pack (§ 5.3) — 10 min
5. Distinctions — key 10 of 30+ (§ 3.2) — 20 min
6. Strategist, planning, and Activation Gate (§ 5.5) — 15 min

### Day 3: Tools and Agents (1.5 hours)
1. CLAUDE.md: how to configure (§ 5.4) — 15 min
2. Agents (§ 7.2) — 15 min
3. ArchGate (§ 8.1) — 15 min
4. Checklists (§ 8.3) — 10 min

### Day 4: Pack and SOTA (1 hour)
1. What is a Pack (§ 6.1) — 10 min
2. Knowledge MCP (§ 6.5) — 10 min
3. SOTA practices (§ 8.2) — 15 min
4. Quick Reference (§ 11) — 5 min

### Next: As needed
- Creating a Pack → § 6.2 + § 10.1
- DS projects → § 4.4
- Ontology → § 6.6
- Platform and bot → § 9
- Growth → § 10

---

← [10. Growth and Development](10-growth.md) · [Table of Contents](../LEARNING-PATH.md)
