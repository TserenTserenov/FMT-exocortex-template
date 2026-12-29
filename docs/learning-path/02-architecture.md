# 2. Architecture: Perimeters and Spaces

> IWE Learning Path, chapter 2 of 11. [Table of Contents](../LEARNING-PATH.md)

## 2.1. Four System Perimeters

IWE is part of a system with four perimeters. Each perimeter corresponds to a level in the hierarchy of principles (§ 3.1):

```
L1: Ecosystem    — the whole system: platform + community + all users' IWE instances
  L2: Platform   — infrastructure and services (bot, MCP, Knowledge Index)
    L3: Template — this template (CLAUDE.md + memory/ + Strategist + seed/)
      L4: Personal IWE — your configured instance, with your own packs and data
```

| Perimeter | What it means for you | Example | How it stays current |
|-----------|-----------------------|---------|----------------------|
| **L1: Ecosystem** | Community, seminars, content | systemsworld.club, Telegram channels | You take part |
| **L2: Platform** | Services you connect to | Telegram bot, Knowledge Index | The developer updates it |
| **L3: Template** | The template you use to create your IWE | This repository (IWE) | `update.sh` updates Platform-space |
| **L4: Personal IWE** | Your work, plans, and knowledge | ~/IWE/CLAUDE.md, DS-strategy/ | Only you make changes (User-space) |

**Where to learn more:**
- `DS-ecosystem-development/11-platform-contours.md` — the full architecture model. Setup creates this ecosystem governance repository locally during deployment and does not publish it to GitHub.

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
├── memory/                          # Working memory (≤10 files)
│   ├── MEMORY.md                    # ★ PERSONAL: tasks, navigation
│   └── *.md                         # PLATFORM: protocols, SOTA, checklists
│
├── docs/                            # Reference documentation
│   └── LEARNING-PATH.md             # Learning path: table of contents; chapters in learning-path/
│
├── roles/                           # Roles (extension point)
│   └── strategist/                  # Strategist: prompts + scripts + launchd
│
├── seed/                            # Starter files → separate repositories after setup
│   └── strategy/                    # → DS-strategy/
│
└── .claude/                         # Claude Code configuration
    ├── hooks/                       # WakaTime heartbeat
    └── skills/                      # /setup-wakatime
```

### Four Zones

| Zone | Contents | update.sh | What you do |
|------|----------|-----------|-------------|
| **PLATFORM** | `CLAUDE.md` (§§ 1–7), `memory/protocol-*.md`, `roles/`, `docs/`, `.claude/` | Updates | Leave unchanged |
| **USER-SPACE** | “My Rules” in `CLAUDE.md` (the `<!-- USER-SPACE -->` section) | **Leaves unchanged** | Add your own rules and distinctions |
| **CONFIG** | `memory/day-rhythm-config.yaml` | Leaves unchanged | Set parameters |
| **PERSONAL** | `memory/MEMORY.md`, AUTHOR-ONLY zones in protocols | Leaves unchanged | Edit as needed |
| **SEED** | `seed/strategy/` | N/A | Use the separate DS-strategy/ repository after setup |

> **USER-SPACE** is the “8. My Rules” section at the end of CLAUDE.md. Add your own rules, distinctions, and lessons only here. Updates preserve them. Everything above this section (§§ 1–7) belongs to the platform, and `update.sh` updates it.
> **AUTHOR-ONLY zones** are blocks inside PLATFORM files marked with `<!-- AUTHOR-ONLY -->` markers. `update.sh` preserves them. See [CLAUDE.md §7](../../CLAUDE.md).

### What setup.sh Does

1. Forks the template to your GitHub account.
2. Replaces 7 placeholders, including `{{GITHUB_USER}}` and `{{WORKSPACE_DIR}}`.
3. Copies `CLAUDE.md` to the workspace root.
4. Copies `memory/*.md` to `~/.claude/projects/.../memory/`.
5. Creates `DS-strategy/` from `seed/strategy/` as a separate private repository.
6. Installs launchd agents for the Strategist.

### Workspace After Setup

```
~/IWE/
├── CLAUDE.md                          # Claude Code reads this automatically in every session
├── DS-strategy/                       # ★ daily use: plans, inbox, strategy
│   ├── current/DayPlan, WeekPlan      # The Strategist writes; you read
│   ├── inbox/WP-*.md                  # Task context
│   └── docs/Strategy.md               # Your strategy
├── IWE/            # Do NOT edit (update.sh updates this)
├── PACK-{domain}/                     # When you create it: domain knowledge
└── DS-{projects}/                     # When you create them: code and tools
```

## 2.3. What the Platform Provides Through the Template (Standard)

The template and its updates give you a ready-to-use methodology:

| Component | What it provides | Files |
|-----------|------------------|-------|
| **Protocols** | Open → Work → Close: how to run a session | `memory/protocol-*.md` |
| **Memory** | Distinctions, SOTA, roles, checklists, and navigation | `memory/*.md` |
| **Strategist** | 7 automated planning scenarios | `roles/strategist/prompts/` |
| **Tools** | WakaTime hook and Claude Code skills | `.claude/hooks/`, `.claude/skills/` |
| **Rules** | Repository architecture, processes, and gates | `CLAUDE.md` |

`update.sh` delivers improvements to all of these without overwriting your personal data.

## 2.4. What You Build Up Over Time (Personal)

Your data stays separate, and **updates never change it**:

| Layer | Contents | Location | How it grows |
|-------|----------|----------|--------------|
| **Fleeting Notes** | Fleeting Notes | `DS-strategy/inbox/fleeting-notes.md` | Send `.text` to the bot |
| **Captures** | Captured knowledge | `DS-strategy/inbox/captures.md` | Claude uses Capture-to-Pack |
| **Memory** | Tasks, lessons, and navigation | `MEMORY.md` | Claude updates it every session |
| **Configuration** | Settings that control behavior | `memory/day-rhythm-config.yaml` | You configure it |
| **AUTHOR-ONLY zones** | Your protocol extensions | `memory/protocol-*.md` | You add them |
| **Pack entities** | Formalized knowledge | `PACK-{domain}/` | The Extractor formalizes captures |
| **Content** | Posts and courses | `DS-{projects}/` | You create it |

### Three Customization Patterns (L3 → L4)

| Pattern | Mechanism | Example | Purpose |
|---------|-----------|---------|---------|
| **Configuration** | YAML file with parameters | `strategy_day: saturday` | Configure agent behavior |
| **AUTHOR-ONLY zones** | HTML markers in protocols | Checks for specific systems | Extend protocols without conflicts with update.sh |
| **Placeholders** | `{{WORKSPACE_DIR}}` and others | Paths and GitHub username | Fill in values automatically during setup |

For more on AUTHOR-ONLY zones, see [CLAUDE.md §7](../../CLAUDE.md).

## 2.5. Updates: update.sh

**One command:** `cd ~/IWE/IWE && bash update.sh`

The script downloads the update manifest from GitHub, compares the SHA-256 hashes of local files with their upstream counterparts, shows a preview, and applies the update after you confirm:

| Step | What it does | Result |
|------|--------------|--------|
| 0. Self-update | Checks for a newer version of update.sh | The script stays current |
| 1. Manifest | Downloads `update-manifest.json` from GitHub | List of files to update |
| 2. Comparison | Compares local and upstream SHA-256 hashes | List of new and changed files |
| 3. Preview | Shows which files are new, which will change, and which will stay untouched | You decide whether to apply the update |
| 4. Apply | Downloads and replaces files and substitutes variable values | Platform files are up to date |
| 5. Platform-space | Copies CLAUDE.md to the workspace and memory/ to ~/.claude/ | The files in use are up to date |
| 6. Roles | Reinstalls roles if their files change | Agents are up to date |

**What updates do NOT change:**

```
CLAUDE.md § "My Rules"       ← USER-SPACE section (your rules and distinctions)
MEMORY.md                    ← Your work product table
DS-strategy/                 ← Your plans, inbox/, docs/
PACK-{domain}/               ← Your domain knowledge
.secrets/, .mcp.json         ← Keys and configuration
.claude/settings.local.json  ← Your permissions
```

**Your own rules:** Add them to “8. My Rules” at the end of CLAUDE.md, after the `<!-- USER-SPACE -->` marker. Updates preserve this section and leave rules in each repository’s `<repo>/CLAUDE.md` untouched.

**Additional modes:**
- `bash update.sh --check` — check whether updates are available without applying them
- `bash update.sh --yes` — apply updates without asking for confirmation

**Cumulative updates:**

Template changes accumulate. You can update daily, weekly, or monthly. One `bash update.sh` command applies all changes since your last update. CHANGELOG.md shows what changed.

**Telegram notifications:**

Every morning at 7:28 a.m., the platform’s Telegram bot sends a digest if there were changes in the past 24 hours. Subscribe to the updates channel to get the notifications. They are for information only. You decide whether to update.

**Three ways to use the updater:**
1. Update from the terminal: `bash update.sh`
2. Update through an AI CLI: tell your AI *“Update my exocortex”*
3. Check without applying: `bash update.sh --check`

## 2.6. Optional Services

The template (L3) recommends these services but does not require them. Set up each one separately:

| Service | Type | Setup | Role | Product |
|---------|------|-------|------|---------|
| WakaTime | Tool | `/setup-wakatime` | Work observability | Metrics by project and category |
| Digital Twin | Data | Bot → `/twin` | Personalizes responses and plans | Goals, self-assessment, and context |
| systemsworld.club | Ecosystem | Registration | Community and seminars | Access to materials |
| Git + GitHub | Infrastructure | `setup.sh` (automatic) | Version control and agents | Repositories and CI |
| Marp | Tool | VS Code extension + CLI | Markdown → slides | Slide documents (PDF/HTML) |
| Cloud Scheduler | Automation | `setup/optional/setup-cloud-scheduler.sh` | Keeps IWE running 24/7 even when your Mac is off | Backup, health check, and notifications |

**Cloud Scheduler — IWE cloud automation:** A GitHub Actions workflow runs a backup and a health check daily at 4 a.m. MSK, even when your Mac is off. The basic tier costs $0 per month and does not use an LLM. You can also receive reports through Telegram notifications. To install it, run `bash setup/optional/setup-cloud-scheduler.sh`. See `setup/optional/README.md` and the scenario [DP.SC.019](../../../PACK-digital-platform/pack/digital-platform/08-service-clauses/DP.SC.019-autonomous-cloud-runtime.md).

**Advanced Health Check setup:** By default, the health check monitors only the strategy repository. To monitor multiple repositories:
1. In GitHub, go to Settings → Variables → Actions and add `HEALTH_CHECK_REPOS`, a comma-separated list of your repositories (`owner/repo, owner/repo2`).
2. (Optional) Add `BOT_HEALTH_URL`, the URL of the bot’s health endpoint, to check whether the bot is available.
3. (Optional) Add `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID` as secrets for Telegram notifications.
4. Grant the personal access token (`STRATEGY_REPO_TOKEN`) access to all listed repositories.

Run it manually with `gh workflow run cloud-scheduler.yml --field task=health-check`. The report covers commits per repository over the past 24 hours and 7 days, DayPlan, WeekPlan, backup status (<48 hours), sessions, bot status, work product statistics, and a traffic-light status indicator.

**Marp — presentation preparation:** Marp turns Markdown files into slides (PDF, HTML, PPTX). Write a `.md` file with `---` between slides, preview it in VS Code with the Marp extension, and export it with `marp --pdf slides.md`. Slide documents (MIM.WP.001) are text files, so Markdown and Git let you track versions, compare changes, and edit them with Claude Code. To install Marp, run `npm install -g @marp-team/marp-cli` and install “Marp for VS Code” from VS Code → Extensions.

**IntegrationGate rule:** Before adding a tool to your IWE, identify its (1) type, (2) perimeter (L2/L3/L4), (3) roles, (4) products, and (5) processes.

---

← [1. What Is IWE?](01-what-is-iwe.md) · [Table of Contents](../LEARNING-PATH.md) · [3. Foundations of Thinking](03-thinking-foundation.md) →

