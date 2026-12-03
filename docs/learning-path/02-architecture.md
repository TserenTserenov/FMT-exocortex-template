# 2. Architecture: Perimeters and Spaces

> Path to your own AI environment, chapter 2 of 11. [Table of Contents](../LEARNING-PATH.md)

## 2.1. Four System Perimeters

IWE does not exist in isolation — it is part of a 4-perimeter system. Each perimeter corresponds to its own level in the principles hierarchy (§ 3.1):

```
L1: Ecosystem    — the full system: platform + community + all user IWEs
  L2: Platform   — infrastructure and services (bot, MCP, Knowledge Index)
    L3: Template — this template (CLAUDE.md + memory/ + Strategist + seed/)
      L4: Personal IWE — your instance (configured, with personal Packs and data)
```

| Perimeter | What it means for you | Example | How it updates |
|-----------|----------------------|---------|----------------|
| **L1: Ecosystem** | Community, seminars, content | systemsworld.club, Telegram channels | You participate |
| **L2: Platform** | Services you connect to | Bot @aist_me_bot, Knowledge Index | Updated by the developer |
| **L3: Template** | The template your IWE was created from | This repo (IWE) | `update.sh` — Platform-space |
| **L4: Personal IWE** | Your work, plans, knowledge | ~/IWE/CLAUDE.md, DS-strategy/ | Only you (User-space) |

**Where to learn more:**
- `DS-ecosystem-development/11-platform-contours.md` — full architectural model (ecosystem governance repository, created locally on deployment, not published to GitHub)

## 2.2. From Template to Workspace

### IWE Repository Structure

```
IWE/
│
├── CLAUDE.md                        # Rules for Claude Code
├── README.md                        # Quick start
├── REPO-TYPE.md                     # Repository type (Format)
├── update.sh                        # Update from upstream
│
├── memory/                          # Working memory (<=10 files)
│   ├── MEMORY.md                    # ★ PERSONAL: tasks, navigation
│   └── *.md                         # PLATFORM: protocols, SOTA, checklists
│
├── docs/                            # Reference documentation
│   └── LEARNING-PATH.md             # Path to your own AI environment: table of contents, chapters — in learning-path/
│
├── roles/                          # Roles (extension point)
│   └── strategist/                  # Strategist: prompts + scripts + launchd
│
├── seed/                            # Seeds → separate repos after setup
│   └── strategy/                    # → DS-strategy/
│
└── .claude/                         # Claude Code configuration
    ├── hooks/                       # WakaTime heartbeat
    └── skills/                      # /setup-wakatime
```

### Four Zones

| Zone | What | update.sh | User |
|------|------|-----------|------|
| **PLATFORM** | `CLAUDE.md` (§1-7), `memory/protocol-*.md`, `roles/`, `docs/`, `.claude/` | Updates | Does not touch |
| **USER-SPACE** | `CLAUDE.md` § "My Rules" (section `<!-- USER-SPACE -->`) | **Does not touch** | Own rules, distinctions |
| **CONFIG** | `memory/day-rhythm-config.yaml` | Does not touch | Configures parameters |
| **PERSONAL** | `memory/MEMORY.md`, AUTHOR-ONLY zones in protocols | Does not touch | Edits |
| **SEED** | `seed/strategy/` | N/A | After setup → separate repo DS-strategy/ |

> **USER-SPACE** — section "8. My Rules" at the end of CLAUDE.md. Add your own rules, distinctions, and lessons only here — they are preserved on update. Everything above (§1-7) is platform content and updates via `update.sh`.
> **AUTHOR-ONLY zones** — blocks inside PLATFORM files marked with `<!-- AUTHOR-ONLY -->` markers. They are preserved by update.sh. Details: [CLAUDE.md §7](../../CLAUDE.md).

### What setup.sh Does

1. Forks the template → your GitHub account
2. Substitutes 7 placeholders (`{{GITHUB_USER}}`, `{{WORKSPACE_DIR}}`, etc.)
3. Copies `CLAUDE.md` → workspace root directory
4. Copies `memory/*.md` → `~/.claude/projects/.../memory/`
5. Creates `DS-strategy/` from `seed/strategy/` (separate private repo)
6. Installs launchd agents for the Strategist

### Workspace After Setup

```
~/IWE/
├── CLAUDE.md                          # read every session (auto)
├── DS-strategy/                       # ★ daily: plans, inbox, strategy
│   ├── current/DayPlan, WeekPlan      # Strategist writes, you read
│   ├── inbox/WP-*.md                  # task contexts
│   └── docs/Strategy.md              # your strategy
├── IWE/            # DO NOT touch (updates via update.sh)
├── PACK-{domain}/                     # when you create it: domain knowledge
└── DS-{projects}/                     # when you create it: code, tools
```

## 2.3. What the Platform Delivers Through the Template (Standard)

Through the template and updates you receive a ready-made methodology:

| Component | What it is | Files |
|-----------|-----------|-------|
| **Protocols** | Opening → Work → Closing: how to run a session | `memory/protocol-*.md` |
| **Memory** | Distinctions, SOTA, roles, checklists, navigation | `memory/*.md` |
| **Strategist** | 7 automatic planning scenarios | `roles/strategist/prompts/` |
| **Tools** | WakaTime hook, Claude Code skills | `.claude/hooks/`, `.claude/skills/` |
| **Rules** | Repository architecture, processes, gates | `CLAUDE.md` |

All of this updates via `update.sh` — you receive improvements without losing personal content.

## 2.4. What Accumulates for You (Personal)

Your data lives separately and **is never touched by updates**:

| Layer | What | Where | How it grows |
|-------|------|-------|-------------|
| **Fleeting notes** | Fleeting notes | `DS-strategy/inbox/fleeting-notes.md` | Bot: ".text" |
| **Captures** | Captured knowledge | `DS-strategy/inbox/captures.md` | Claude: Capture-to-Pack |
| **Memory** | Tasks, lessons, navigation | `MEMORY.md` | Claude updates every session |
| **Configuration** | Behavior parameters | `memory/day-rhythm-config.yaml` | You configure |
| **AUTHOR-ONLY zones** | Your protocol extensions | `memory/protocol-*.md` | You add |
| **Pack entities** | Formalized knowledge | `PACK-{domain}/` | Extractor formalizes captures |
| **Content** | Posts, courses | `DS-{projects}/` | You create |

### Three Customization Patterns (L3 → L4)

| Pattern | Mechanism | Example | Purpose |
|---------|-----------|---------|---------|
| **Config** | yaml file with parameters | `strategy_day: saturday` | Agent behavior settings |
| **AUTHOR-ONLY zones** | HTML markers in protocols | Checks for specific systems | Extending protocols without conflicts with update.sh |
| **Placeholders** | `{{WORKSPACE_DIR}}` etc. | Paths, GitHub username | Auto-substitution during setup |

More about AUTHOR-ONLY zones: [CLAUDE.md §7](../../CLAUDE.md).

## 2.5. Updates: update.sh

**One command:** `cd ~/IWE/IWE && bash update.sh`

The script downloads the update manifest from GitHub, compares sha256 of local files against upstream, shows a preview, and applies after confirmation:

| Step | What it does | Result |
|------|-------------|--------|
| 0. Self-update | Checks whether a new version of update.sh exists | Script is always current |
| 1. Manifest | Downloads `update-manifest.json` from GitHub | List of files to update |
| 2. Comparison | sha256 of local files vs remote | List of new and changed files |
| 3. Preview | Shows: new files, updated files, untouched files | You decide: apply or not |
| 4. Apply | Downloads and replaces files, substitutes variables | Platform files updated |
| 5. Platform-space | Copies CLAUDE.md → workspace, memory/ → ~/.claude/ | Live files updated |
| 6. Roles | Reinstalls roles if their files changed | Agents updated |

**What is NOT touched:**

```
CLAUDE.md § "My Rules"     <- USER-SPACE section (your rules and distinctions)
MEMORY.md                  <- Your Work Product table
DS-strategy/               <- Your plans, inbox/, docs/
PACK-{domain}/             <- Your domain knowledge
.secrets/, .mcp.json       <- Keys and configuration
.claude/settings.local.json <- Your permissions
```

**Your own rules:** add them to the "8. My Rules" section at the end of CLAUDE.md (after the `<!-- USER-SPACE -->` marker). This section is preserved on update. Rules in `<repo>/CLAUDE.md` of specific repos are not touched at all.

**Additional modes:**
- `bash update.sh --check` — only show whether updates are available (without applying)
- `bash update.sh --yes` — apply without confirmation

**Cumulative update model:**

Changes in the template accumulate. You can update once a day, once a week, or once a month — one command `bash update.sh` applies everything accumulated in that period. CHANGELOG.md will show what changed.

**Telegram notifications:**

Every morning at 7:28 the bot @aist_me_bot sends a digest of changes from the last 24 hours (if any occurred). Subscribe to the updates channel to stay informed. A notification is information. The decision to update is always yours.

**Three ways to update:**
1. Terminal: `bash update.sh`
2. AI CLI: tell your AI *"update my exocortex"*
3. Check without applying: `bash update.sh --check`

## 2.6. Optional Services

The template (L3) recommends, but does not require. Each service is configured separately:

| Service | Type | Setup | Role | Output |
|---------|------|-------|------|--------|
| WakaTime | Tool | `/setup-wakatime` | Work observability | Metrics by project and category |
| Digital Twin | Data | Bot → `/twin` | Personalization of responses and plans | Goals, self-assessment, context |
| systemsworld.club | Ecosystem | Registration | Community, seminars | Access to materials |
| Git + GitHub | Infrastructure | `setup.sh` (auto) | Versioning, agents | Repositories, CI |
| Marp | Tool | VS Code extension + CLI | Markdown → slides | Sliduments (PDF/HTML) |
| Cloud Scheduler | Automation | `setup/optional/setup-cloud-scheduler.sh` | IWE runs 24/7 when Mac is off | Backup, health check, notifications |

**Cloud Scheduler — IWE cloud automation:** A GitHub Actions workflow runs backup and health check daily at 04:00 MSK — even when Mac is off. Base tier ($0/month, no LLM). Optional: Telegram notifications with a report. Setup: `bash setup/optional/setup-cloud-scheduler.sh`. Details: `setup/optional/README.md`, scenario [DP.SC.019](../../../PACK-digital-platform/pack/digital-platform/08-service-clauses/DP.SC.019-autonomous-cloud-runtime.md).

**Health Check setup (extended):** By default the health check monitors only the strategy repo. For multi-repo monitoring:
1. GitHub → Settings → Variables → Actions → add `HEALTH_CHECK_REPOS` — comma-separated list of your repos (`owner/repo, owner/repo2`)
2. (Optional) Add `BOT_HEALTH_URL` — bot health endpoint URL to check availability
3. (Optional) Add Secrets: `TELEGRAM_BOT_TOKEN` + `TELEGRAM_CHAT_ID` for Telegram notifications
4. PAT (`STRATEGY_REPO_TOKEN`) must have access to all listed repos

Manual run: `gh workflow run cloud-scheduler.yml --field task=health-check`. Report: commits (24h + 7d by repo), DayPlan, WeekPlan, backup (<48h), sessions, bot status, Work Product statistics, traffic light.

**Marp — presentation preparation:** Marp converts Markdown files into slides (PDF, HTML, PPTX). Workflow: write `.md` with `---` separator → preview in VS Code (Marp extension) → export `marp --pdf slides.md`. Sliduments (MIM.WP.001) are text-based, so Markdown + Git = versions, diffs, edits via Claude Code. Setup: `npm install -g @marp-team/marp-cli` + VS Code → Extensions → "Marp for VS Code".

**IntegrationGate rule:** Before adding a new tool to your IWE: (1) type, (2) perimeter (L2/L3/L4), (3) roles, (4) outputs, (5) processes.

---

← [1. What Is IWE](01-what-is-iwe.md) · [Table of Contents](../LEARNING-PATH.md) · [3. Thinking Foundation](03-thinking-foundation.md) →

