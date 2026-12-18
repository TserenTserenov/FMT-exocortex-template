# Installing IWE: A Step-by-Step Guide

> This guide takes you from a clean computer to a working IWE setup in 30–60 minutes.
> It covers macOS and Linux. On Windows, some commands work in Git Bash, but sessions require WSL2. See the limitations below.
> Not sure what to change for your platform? → **[PORTABILITY.md](PORTABILITY.md)**
>
> **Source of truth:** `DP.IWE.002` (Pack). If this file and the Pack disagree, follow the Pack.
> Via Aisystant MCP: `knowledge_search("IWE template installation")`.
>
> **Need the short version?** → [QUICK-START.md](QUICK-START.md) (15 minutes if Git, Node.js, and the CLI are already installed). This guide covers the full installation from scratch.

## Where you are and where you are going

The Platform provides access by tier (`DP.ARCH.002), from T0 (no account) to T4 (Creation, IWE). If you already use the bot, you are on T1–T3. This guide takes you to **T4**, where you get a personal workspace with AI agents.

| Tier | What you get | How to get access |
|-----|---------|-------------|
| **T1: Start** | @aist_me_bot: knowledge base search and marathons | `/start` in Telegram |
| **T2: Learning** | + Programs, guides, and a schedule | Subscribe to a program |
| **T3: Personalization** | + Personalized answers and a Digital Twin | `/twin` in the bot |
| **T4: Creation (IWE)** | + Claude Code, Strategist, Git, and your own knowledge bases | **This guide** |

> You keep everything you build up on T1–T3: your Digital Twin, profile, and progress. T4 adds capabilities without replacing the existing ones.

## What you get

- **Claude Code** — an AI assistant that knows your goals, tasks, and methodology. It retains context between sessions
- **Strategist** (AI agent) — prepares your day plan every morning and summarizes the week on Sundays
- **Extractor** (AI agent, add later) — extracts knowledge from sessions into a knowledge base
- **Synchronizer** (add later) — schedules agents and sends Telegram notifications
- **DS-strategy** — your personal strategy hub (a private GitHub repository)
- **Personal Guide** — an optional Development Trajectory based on your goals and context
- **Telegram notes** — send a thought to the bot and it goes into your planning system

### Stage map

| Stage | What | Time | First installation |
|------|-----|-------|---------------------|
| **0** | Preparation (Git, Node, Claude Code) | 15–20 min | **Required** |
| **1** | IWE installation | ~5 min | **Required** |
| **2** | First Strategy Session | ~30 min | **Required** |
| **2a** | Personal Guide | 10–20 min | Can wait |
| **3** | Telegram notes | 5 min | Can wait |
| **4** | WakaTime (time tracking) | 10 min | Can wait |
| **5** | Google Calendar | 10 min | Can wait |
| **6** | Video integration | 5 min | Can wait |
| **7** | Agent Workspace (agent data) | 10 min | When you have more than 2 agents |

> **Minimum to get started:** Stages 0 → 1 → 2. Add the rest at any time. Ask Claude to *“set up my calendar”* or *“connect my video recordings.”*
>
> **Kimi as a second agent:** To use both Claude and Kimi Code in IWE, follow [`docs/KIMI-SETUP.md`](KIMI-SETUP.md).

## How to open a terminal

Run all commands in this guide in a **terminal**, an application where you enter text commands.

**macOS:**
- Press `Cmd + Space` (Spotlight) → type `Terminal` → press Enter
- Or: Finder → Applications → Utilities → Terminal

**Windows:**
- Install [Git for Windows](https://git-scm.com/download/win). The default options are fine
- Open **Git Bash**: Start → type `Git Bash` → press Enter. Sessions require WSL2. See [§ 0.0 “Windows: Git Bash and WSL2”](#00-windows-git-bash-and-wsl2)

**Linux:**
- Press `Ctrl + Alt + T` on most distributions

> The terminal displays a prompt such as `username@computer:~$`. Type the command and press Enter.

## Stage 0: Preparation (15–20 min)

If Git, Node.js, GitHub CLI, and Claude Code CLI are already installed, go to [Stage 1](#stage-1-iwe-installation-5-min).

> **⚠ Network restrictions (Russia and similar regions).** Some downloads below (GitHub, npm, Homebrew) may not be directly accessible. Common workarounds include a VPN, a system proxy, or `torify <command>` for an individual command, such as `torify curl ...` or `torify git clone ...`. For `npm` and `brew`, `torify` may not be enough. You often need to configure the package manager's proxy or registry separately. If a step fails, check for network restrictions before troubleshooting the error.

### 0.0 Windows: Git Bash and WSL2

Git Bash works for some preparation commands and Scripts. In native Git Bash, `session-guard.sh` refuses to open a Session because its Unix `fcntl` lock is unavailable. Run IWE inside **WSL2** for Sessions. No end-to-end test covers full installation and updates on Windows yet.

> **Commits in Git Bash.** If the `session-open-gate.sh` Hook blocks commits, a person can temporarily skip the check by setting `session_open_gate_skip_until: YYYY-MM-DD` in `params.yaml` (up to 30 days ahead; see `params.yaml.example` and `docs/PLATFORM-COMPAT.md`). A person sets the key, not an agent. An agent with write access can extend it, so check `params.yaml` and `.iwe-runtime/session-open-gate-skip.log` periodically.

1. **Git for Windows** — download it from [git-scm.com](https://git-scm.com/download/win) and install it with the default options. It includes **Git Bash** for individual preparation commands.
2. **Native Git Bash for individual commands:** Use the options below to install the Windows tools. For Sessions, skip these installers and complete Stages 0 and 1 inside the WSL2 Linux terminal. This includes installing Node.js, GitHub CLI, and Claude Code CLI, and running `setup.sh`.
   - Node.js — use the LTS installer from [nodejs.org](https://nodejs.org/).
   - GitHub CLI — use the installer from [cli.github.com](https://cli.github.com/) or run `winget install --id GitHub.cli` from standard PowerShell to install it system-wide.
   - Claude Code CLI — run `npm install -g @anthropic-ai/claude-code`, as on macOS/Linux. Git Bash can run `npm` if Node.js is on `PATH`.
3. **Automatic Claude Code Hooks** call `.sh` files through the system shell. Having `bash` on `PATH` does not replace WSL2 for Hooks that call `session-guard.sh`.
4. **Local automation (Strategist/Extractor without human involvement)** — Windows has no `launchd` or `systemd`. The closest equivalent is Windows Task Scheduler (see the example under [“Automatic wake and sleep prevention”](#automatic-wake-and-sleep-prevention) below). A simpler option uses GitHub Actions in the cloud. It works independently of your OS and does not require your computer to stay on.
5. **Install WSL2 for Sessions** (`wsl --install` from an administrator PowerShell) and run the installation steps inside the WSL2 Linux terminal. This Windows path still needs end-to-end verification.

> **Test coverage.** CI on `windows-latest` checks the Strategist lock in Git Bash (#1030) and verifies that `session-guard.sh` refuses early without writing to canonical state (#1032). CI does not yet cover full installation and updates through Git Bash or the end-to-end WSL2 path.

### 0.1 Homebrew (macOS only)

Homebrew is a package manager for macOS. It lets you install the other tools with one command each. Skip this step if you already have it.

In the terminal:
```bash
# Check whether Homebrew is installed
brew --version

# Install it if needed
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

After installation, Homebrew may ask you to run a command to update `PATH`. Copy and run it.

### 0.2 Git

Git is a version control system. It tracks changes to files and lets you sync work through GitHub.

In the terminal:
```bash
# Check
git --version

# Install
# macOS:
xcode-select --install
# Linux:
# sudo apt install git
```

### 0.3 Node.js and npm

Node.js is a JavaScript runtime. You need it to install Claude Code CLI. npm is the Node.js package manager and comes with Node.js.

In the terminal:
```bash
# Check
node --version    # Must be v18+
npm --version

# Install
# macOS:
brew install node
# Linux:
# curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash - && sudo apt install -y nodejs
```

### 0.4 GitHub CLI and account

GitHub CLI (`gh`) lets you work with GitHub from the terminal. The installer uses it to create repositories and copy the Template.

**GitHub account:** If you do not have one, sign up at [github.com](https://github.com/signup).

In the terminal:
```bash
# Check
gh --version

# Install
# macOS:
brew install gh
# Linux:
# https://cli.github.com/ — installation instructions
```

Sign in to GitHub once:
```bash
gh auth login
# Choose: GitHub.com → HTTPS → Login with a web browser
# The browser opens. Sign in to your GitHub account
```

Check:
```bash
gh auth status
# Expected: ✓ Logged in to github.com as <username>
```

**If you cannot sign in through the browser** (`Login with a web browser`), choose `Paste an authentication token` instead. This option does not open a browser. `gh` waits for you to paste a token:

1. Open `https://github.com/settings/tokens` in a browser.
2. Create a **classic** token under `Tokens (classic)`. This is a separate tab or link. The page opens on fine-grained tokens by default. Grant at least `repo` and `workflow` so the forked Template can push `.github/workflows`. A classic token is simpler here because the required scopes are clear. Do not restrict the token to specific repositories: `setup.sh` creates new ones.
3. Copy the token and paste it when `gh auth login` prompts you.
4. Check again with `gh auth status`.

### 0.5 Claude Code CLI

Claude Code is an AI agent that runs in a terminal or in VS Code. It reads files, runs commands, and helps you plan and write code.

It requires an Anthropic subscription. Start with **Claude Pro** ($20/month). If you need more usage, consider **Claude Max** (~$100/month).

In the terminal:
```bash
# Install
npm install -g @anthropic-ai/claude-code

# Check
claude --version
```

The first time you run Claude Code, it asks you to sign in to your Anthropic account. Follow the instructions in the terminal.

### 0.5b Cost optimization: model selection

Claude Code lets you choose a model for each task. Choosing the right one saves your subscription quota:

| Model | Verification class | When to use it | Cost |
|--------|-------------------|-------------------|-----------|
| **Opus** | open-loop, problem-framing | Architecture, complex code, strategy, and changes across Systems | High |
| **Sonnet** | closed-loop | Routine tasks, single-file edits, and content writing | Medium |
| **Haiku** | trivial | Renaming, updating links, Formatting, finding files, and cron agents | Low |

To switch models in Claude Code, run `/model` and choose a model. Use Haiku for automated tasks (Strategist, Extractor). It uses about 80% less of your quota than Opus.

> **How it works — two scenarios:**
> - **A different model for the whole Session:** At Opening, Claude determines the verification class. If the task is trivial or closed-loop and the current model is more than it needs, Claude says: *“I recommend switching to [Haiku/Sonnet] with `/model`. I cannot switch models automatically.”* You make the switch yourself.
> - **A separate task within a Session:** If a trivial task comes up during a Session, Claude delegates it to a sub-agent on a cheaper model. The main Session continues. Delegation only goes down (Opus → Sonnet/Haiku, Sonnet → Haiku). To switch up, use `/model`.
>
> **Tip:** On Claude Pro ($20/month), use Haiku for routine work: morning plans, file searches, and trivial edits. Save Opus for Architecture decisions and complex code.

### 0.6 VS Code (recommended)

VS Code is a graphical code editor. With Claude Code in VS Code, you can see your repositories, files, terminal, and AI assistant in one window. You can edit repositories from different projects in the same Session. **Without VS Code**, you can work in the terminal, but you do not get the same visual overview.

- Download and install: [code.visualstudio.com](https://code.visualstudio.com/)
- Open VS Code → press `Cmd+Shift+X` (macOS) or `Ctrl+Shift+X` (Windows/Linux) → find “Claude Code” → click Install

If you use Obsidian, open only the `DS-strategy` governance repository as a vault. The IWE root (`~/IWE`) does not work as an Obsidian vault. Large technical Markdown files such as `FPF/FPF-Spec.md` can freeze the indexer and leave a blank screen. Open the full workspace in VS Code. Do not add technical repositories to the governance vault through symbolic links.

## Stage 1: IWE installation (~5 min)

### 1.1 Create a workspace directory

Create **one directory** on your computer for all current and future repositories. Clone repositories such as `IWE/`, `DS-strategy/`, `PACK-{domain}/`, and `DS-{projects}/` into it. `CLAUDE.md` also goes at the root of this directory. The default is `~/IWE`:

```bash
mkdir -p ~/IWE
cd ~/IWE
```

> **Important:** You can use any directory name, but keep all repositories together. Claude Code relies on this structure. We recommend `~/IWE`.

### 1.2 Fork the Template and run the installer

In the terminal:

```bash
# Make sure you are in the workspace directory
cd ~/IWE

# Fork the template to your GitHub account and clone it
gh repo fork iwesys/IWE --clone
cd IWE

# Run the installer
bash setup.sh
```

> **Preview without making changes:** `bash setup.sh --dry-run`

The Script asks for:

| Prompt | What to enter | Example |
|--------|-----------|--------|
| GitHub username | Your GitHub username | `ivan-petrov` |
| Workspace directory | Your workspace directory | Press Enter to use the detected directory |
| Claude CLI path | Path to `claude` | Press Enter to use the detected path |
| Strategist launch hour (UTC) | Hour to start the Strategist | `4` (= 7:00 MSK, 8:00 Almaty) |
| Timezone description | Time label | `7:00 MSK` |

The Script performs 6 steps:
1. Inserts your details into the files: name, paths, and time zone
2. Installs `CLAUDE.md`, the rules for Claude Code
3. Installs `memory/`, the working Memory for Claude Code
4. Configures permissions (`.claude/settings.local.json`) and displays MCP connection instructions
5. Schedules the Strategist to run automatically (`launchd` on macOS)
6. Creates `DS-strategy/`, your private strategy repository on GitHub

### 1.2b Fork visibility and personal data

`gh repo fork` creates a **public** fork. GitHub does not let you make a fork of a public repository private. As a result:

- `IWE/` contains Platform files: methodology, Scripts, and examples. Anyone can see what you commit and push from this directory;
- personal data stays **outside** this directory. Claude Code stores `memory/` in `~/.claude/projects/<slug>/memory`, and the workspace has a link to it. The workspace also contains `extensions/` and `params.yaml`. Your strategy and Memory Backup go in the separate private repository `DS-strategy`;
- the `memory/` and `extensions/` directories inside the Template clone are Platform examples, not your data. Do not customize them with personal data or push personal context to the fork.

**Need a private Template repository?** It cannot be a fork. Make a private duplicate and keep the original as `upstream`:

```bash
git clone --bare https://github.com/iwesys/IWE.git
cd IWE.git
gh repo create IWE --private
git push --mirror "https://github.com/<your-username>/IWE.git"
cd .. && rm -rf IWE.git
git clone "https://github.com/<your-username>/IWE.git"
cd IWE
git remote add upstream https://github.com/iwesys/IWE.git
```

What the code shows about private duplicates (no full test run on a private duplicate yet):

| Part | What happens |
|-------|----------------|
| `update.sh` | The Script gets updates from the hard-coded original address (`UPSTREAM-CONST`), not from your fork or duplicate. Switching to a duplicate does not change the update source. One exception: on the release channel, the rollback check runs `git fetch origin <release-commit>` in your clone. If the duplicate does not have that commit, automatic application with `--yes` stops. The interactive run still works |
| `scripts/fmt-critical-alert.sh` | The duplicate has no parent, so the Script checks **its own** empty issue list. In this case, `0 (✅ clean)` means there is nothing to check, not that there are no problems. If the issue tracker is disabled, the Script exits with `cannot check`. Set `IWE_FMT_REPO=iwesys/IWE` as an environment variable or in `.exocortex.env` to check the original repository's issues |
| Connecting the Template directory to knowledge search (MCP) | No test covers this case here |

### 1.3 Check the installation

In the terminal:
```bash
# Check that the file exists
ls ~/IWE/CLAUDE.md

# Expect 10 or more memory files
ls ~/.claude/projects/*/memory/

# Check that the strategy hub exists
ls ~/IWE/DS-strategy/

# Check that the Strategist is scheduled (macOS)
launchctl list | grep strategist
```

If everything is in place, check the MCP connection (1.3b) and continue to Stage 2. You can install additional Roles (1.4) later.

### 1.3b Connect the MCP servers

MCP (Model Context Protocol) gives Claude Code access to the Platform knowledge base and your personal repositories. It lets Claude see documents, guides, your Digital Twin, and the Pack repositories you build over time as domain knowledge bases.

> **Why connect:** Documentation and Pack entities (`DP.IWE.001`, `DP.ARCH.001`, and others) point to the source of truth in PACK-digital-platform. With MCP connected, Claude can look up these entities on request and work directly with your personal repositories. Without MCP, the entities are available only as files on GitHub.

> The instructions below cover Claude Code through `claude.ai`. For other agents such as Hermes, see `AGENT-VENDOR-SETUP.md`, Step 6.

**Connect:**

1. Open https://claude.ai/settings/connectors
2. Add the Aisystant MCP server: `https://mcp.aisystant.com/mcp`
3. Restart Claude Code

**How it works:** Claude Code connects to Aisystant MCP through the claude.ai connectors. The server aggregates the backends (`knowledge`, `digital-twin`) and provides tools such as `knowledge_search`, `knowledge_get_document`, `knowledge_feedback`, and `dt_read_digital_twin`.

#### Check the connection

Open Claude Code in the exocortex directory and enter `/mcp`. The servers should show `Connected`. Then ask:
> Find documents about principles

Claude should use `knowledge_search("principles")` and return a list of documents from the knowledge base.

**Diagnostics:**

```bash
# Validate the full installation: env, files, extensions, and MCP availability
bash IWE/setup.sh --validate
```

| Problem | Solution |
|----------|---------|
| `/mcp` shows no servers | Repeat steps 1–3 (claude.ai connectors) |
| Opening the URL in a browser shows “Not found” | This is expected. MCP uses POST (JSON-RPC), not GET. Check with `/mcp` in Claude Code |
| Aisystant MCP shows a connection error | Check your internet connection |
| `--validate` reports errors | Follow the prompts. Add missing keys to `.exocortex.env` |

> **Tip:** `setup.sh --validate` checks all categories at once: environment configuration, required files, extensions, and MCP availability.

### 1.3c Connect your repositories to personal search (optional)

Step 1.3b gives Claude access to the Platform knowledge base. Your own repositories, such as notes, Packs, and work projects, do not appear in that search automatically. Connect them separately.

**How to connect:** Ask the agent to “connect my GitHub.” It calls `github_connect` and gives you a GitHub sign-in link. If you do not have the `aisystant-knowledge` GitHub App installed, the page and the agent give you a second link after sign-in. Follow it to GitHub, select your account and repositories, and click Install. The selected repositories connect immediately. You do not need to sign in again or make any additional changes. The app indexes only the repositories you explicitly select.

If your organization administrator already installed the app, you do not need to install it again. After sign-in, the agent shows the organization's repositories and you choose which ones to connect. To add a repository later, open the installed app settings on GitHub (Settings → Applications → `aisystant-knowledge` → Configure). The repository connects automatically within a minute or two.

> **Privacy:** The contents of selected repositories, including private ones, leave your computer and GitHub. The Platform server stores them as a search index. This makes it possible to search by meaning, not just by keyword. If you do not want the Platform to store a repository's contents this way, do not connect it.

Indexing starts automatically after installation. The first pass is usually quick, but large repositories may take longer. After that, every push triggers reindexing without using your local computer.

### 1.4 Install additional Roles (later)

The installer sets up only the Strategist. Install the Extractor and Synchronizer separately once you are comfortable with the basic cycle:

In the terminal:
```bash
cd ~/IWE/IWE

# Extractor: extract Knowledge from Sessions and check the inbox every 3 hours
bash roles/extractor/install.sh
# The inbox check runs headless and requires a separate one-time subscription sign-in:
bash roles/extractor/scripts/connect.sh

# Synchronizer: central scheduler for agent schedules, notifications, and code scans
bash roles/synchronizer/install.sh
```

> **Recommendation:** Install the Extractor and Synchronizer later, once you are comfortable with the basic cycle with the Strategist. See [roles/extractor/README.md](../roles/extractor/README.md) and [roles/synchronizer/README.md](../roles/synchronizer/README.md).

> **Important:** If you install the Synchronizer, it replaces the Strategist's separate `launchd` agents with one scheduler. All Roles run on a schedule from the same place.

## Troubleshooting

**The agent sometimes reports `PreToolUse hook did not respond before its timeout`:**
The agent process is short on RAM. This does not mean the Template Hooks are broken (issue [#461](https://github.com/iwesys/IWE/issues/461)). Keep at least 4 GiB of RAM free while Claude Code or another agent runs on IWE. Shared servers with multiple users often have less. Check the “Available memory” section:
```bash
bash scripts/iwe-audit.sh
```

**`CLAUDE.md` is missing:**
```bash
cp ~/IWE/IWE/CLAUDE.md ~/IWE/CLAUDE.md
```

**Memory is missing:**
```bash
# Find the slug
echo $HOME/IWE | tr '/' '-'
# Example output: -Users-ivan-IWE

# Create the directory and copy the files
mkdir -p ~/.claude/projects/-Users-ivan-IWE/memory
cp ~/IWE/IWE/memory/*.md ~/.claude/projects/-Users-ivan-IWE/memory/
```

**The `launchd` agent is not loaded:**
```bash
cd ~/IWE/IWE/roles/strategist
bash install.sh
```

**`DS-strategy` is missing:**
```bash
cd ~/IWE
mkdir -p DS-strategy/{current,inbox,docs,archive/wp-contexts,exocortex}
cd DS-strategy && git init && git add -A && git commit -m "Initial"
gh repo create $(gh api user -q .login)/DS-strategy --private --source=. --push
```

## Restore on a new device (from an exocortex Backup)

If IWE is already set up on one device, you **do not need** to initialize Memory from scratch on a new one. `day-close.sh --backup` and the `memory-exocortex-sync.sh` Hook mirror Memory in `DS-strategy/exocortex/`. The mirror goes to GitHub with the governance repository. `restore-from-exocortex.sh` restores it.

**Steps on the new device:**

```bash
# 1. Complete Stage 0 as usual (binaries, gh auth, Claude CLI)
# 2. Create the workspace and clone the template and governance repository (which contains exocortex/)
mkdir -p ~/IWE && cd ~/IWE
gh repo fork iwesys/IWE --clone
git clone https://github.com/<your-username>/DS-strategy.git

# 3. Restore memory from the backup instead of initializing it from scratch
bash ~/IWE/IWE/scripts/restore-from-exocortex.sh ~/IWE/DS-strategy
#    --dry-run  — preview without changes
#    --force    — overwrite an existing nonempty memory/

# 4. Restart Claude Code. Your memory is in place
```

The Script copies `exocortex/*.md|*.yaml` to auto-memory (`~/.claude/projects/<slug>-IWE/memory/`) and `exocortex/CLAUDE.md` to `~/IWE/CLAUDE.md`. It creates the `~/IWE/memory → auto-memory` symbolic link. It leaves a nonempty `memory/` untouched unless you pass `--force`, protecting a working installation from accidental overwrite.

## Stage 2: First Strategy Session (~30 min)

This is the most important Step: you define your goals and create your first plan.

**Option A — VS Code (recommended):**
1. Open VS Code
2. Select `File → Open Folder` → choose `~/IWE`
3. Open the Claude Code panel: press `Cmd+Shift+P` (macOS) or `Ctrl+Shift+P` (Windows) → type “Claude Code: Open” → press Enter

**Option B — terminal:**
```bash
cd ~/IWE
claude
```

Tell Claude:

> **“Let us run the first Strategy Session”**

Claude reads `CLAUDE.md` and `memory/` and takes you through:

1. **Organizing what you already have** — Claude groups your projects, notes, and commitments from other chats and checks the grouping with you. This is quick if you have no material of your own. If you have a lot, it can take a separate conversation
2. **Defining goals** — Who do you want to be in a year? What do you want to learn?
3. **Dissatisfactions** — What gets in the way? Where is the gap between your current situation and what you want?
4. **First WeekPlan** — Identify concrete tasks and budgets for the week, starting with existing commitments
5. **Registering in WP-REGISTRY.md and WeekPlan** — Work Products from the Session appear in the Registry and plan

**Result:** Completed `DS-strategy/docs/Strategy.md` and `Dissatisfactions.md`, plus your first `WeekPlan` in `DS-strategy/current/`.

### Personal Guide (up to 60 min, experimental and optional)

IWE does not require this Step. The safe choice is to skip it unless you specifically want a public guide. The `/personal-guide-start` command does not ask clarifying questions. Its first action creates or reuses an external **public** GitHub repository named `DS-personal-guide` (`private: false`). Run it only if you intend that external effect.

Before you run it, you need an active Intelligence Engineering subscription, a GitHub connection in Aisystant MCP, and access to `create_repository` and `github_status`. A separate command, `/personal-guide-render`, fills in the six files. That command also requires Derived Memory and the `personal_write` operation. If the server-side renderer or these operations are unavailable, setup does not finish. GitHub may already contain a public repository without the six completed files. Do not treat this as a finished Personal Guide.

If the command does not appear, check for `.claude/skills/personal-guide-start/SKILL.md` and restart Claude Code. If the command appears but the server operations are unavailable, do not rerun it blindly. Restore the GitHub/Aisystant MCP connection and the renderer first.

## Stage 3: Set up Telegram notes (5 min, optional)

To send thoughts straight from Telegram to your planning system:

1. Find **@aist_me_bot** in Telegram
2. Select `/start`
3. Sign in with your MIM account. Bot notes are available to MIM participants. See https://aisystant.com for the terms

**How to send notes:**
- Type `.My thought about architecture` (a period followed by text)
- Or forward a message or reply to it with `.`

The note goes to `DS-strategy/inbox/fleeting-notes.md` and waits for your decision. There is no automatic evening Review. When you are ready, choose one of three options: open the “Note Review” section in the day plan (the quick Review in Day Open lists notes awaiting a decision); ask in Claude Code, “Review my notes using `roles/strategist/prompts/note-review.md`” (the agent follows all Steps); or run `bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review` in the terminal (no chat, only `✅proposed` markers and suggestions). The Strategist suggests where each note belongs: task → plan, Knowledge → captures, idea → discussion. It removes a note from the inbox and archives it only when you ask in a live Session.

## Stage 4: WakaTime — time tracking (10 min, optional)

WakaTime automatically tracks work time by project, language, and category.

Start Claude Code in VS Code or the terminal and enter:

> **/setup-wakatime**

Claude guides you through setting up:
1. wakatime-cli
2. An API key (get one at [wakatime.com/settings/api-key](https://wakatime.com/settings/api-key))
3. Hooks for Claude Code
4. The Desktop App (optional)

After setup, WakaTime data appears automatically in the morning day plan and the weekly report.

> **Privacy:** WakaTime is a SaaS Service (wakatime.com, AWS servers in the US). It sends work **metadata** to the server: project names, filenames, languages, branches, and activity times. It does **not** send file contents. The CLI is open source ([github.com/wakatime/wakatime-cli](https://github.com/wakatime/wakatime-cli)). The Desktop App is closed source and requests Accessibility permission, which lets it see active windows. If the metadata is sensitive, use the self-hosted alternative [Wakapi](https://github.com/muety/wakapi). wakatime-cli supports a custom `api_url` in `~/.wakatime.cfg`.

## Stage 5: Google Calendar — daily events in Day Open (10 min, optional)

Connect Google Calendar to see the day's events in the morning plan, create events from Claude Code, and prepare for meetings.

### Your own calendars for the Secretary

On a computer with IWE and a browser, create a [Google desktop app client](https://developers.google.com/workspace/calendar/api/quickstart/python#authorize_credentials_for_a_desktop_application), enable the Calendar API for its project, and download the client file. Store the file outside the Repository.

Install the dependencies in the Python Environment that runs IWE. In the command, enter the path to your file and pass one `--calendar` argument per calendar name.

```bash
python3 -m pip install 'google-auth-oauthlib>=1.6,<2' 'ruamel.yaml>=0.18,<0.19' pyyaml
bash setup/optional/setup-calendar.sh --choose-calendars \
  --client-secrets /path/to/desktop-client.json \
  --calendar "My meetings" --calendar "Work deadlines"
```

In the browser, sign in to the intended Google account and allow the app to read and create calendars. When you run setup again, it reuses a calendar you own if there is exactly one match for its name. If Google has two matches or someone else's calendar uses that name, choose another name.

If Google does not confirm creation, run setup again. The program checks the calendar list first. If the calendar still does not appear, check in Google before retrying with `--retry-unconfirmed`.

If Google stops renewing access, run setup again with `--reauthorize` and sign in to the same account.

After setup, check that the selected calendars appear in Google. Add a test meeting and ask the Secretary to show it. To test read access separately, run `bash scripts/server-calendar.sh --json --tz Asia/Nicosia`, using your own time zone.

Setup saves credentials in `~/.secrets/google-calendar` and updates the calendar list in `.iwe-runtime/day-rhythm-config.yaml`. For a separate test, set both paths with `--credentials-file` and `--config`. Pass the same credentials file to the reader through `IWE_GOOGLE_CALENDAR_CREDENTIALS_FILE` and give it the Configuration path as the final argument.

### Connect calendar tools to Claude Code

### What you get

- **Day Open** shows a table of the day's events and free slots for work
- **Event creation** — ask Claude Code directly to “schedule a call for Wednesday at 11:00”
- **Meeting preparation** — Claude pulls context from related Work Products

### Setup (~1 min)

Run one command from the Template root:

```bash
bash setup/optional/setup-calendar.sh
```

The Script:
1. Writes OAuth credentials for the IWE Shared App to `.secrets/`
2. Creates `.mcp.json` with the Calendar MCP Configuration
3. Opens the browser → sign in to your Google account → click “Allow”
4. Prompts you to restart Claude Code and check: **“Show me my events for today”**

> **⚠ Google may display “This app isn't verified”.** This is expected. Click “Advanced” → “Go to IWE (unsafe)”. The warning disappears after Google verifies the app.

### Multiple accounts

You can connect more than one Google account, such as work and personal:

```
Claude, connect another Google Calendar account
```

Each account gets a nickname such as `personal` or `work`, so you can refer to it by name.

### Privacy

The Integration uses the Google Calendar API. OAuth tokens stay on your computer. Event contents go to the Claude API to generate the day plan. You can hide confidential events (`visibility=private`).

## Stage 6: Video integration — link recordings to Work Products (5 min, optional)

If you record meetings in Zoom, Telemost, or Google Meet, Claude can scan recording directories and link videos to Work Products.

### What you get

- **Day Open** shows new video recordings and their linked Work Products
- **Strategy Session** includes a weekly Review of all unprocessed videos
- **Transcription** produces automatic captures and post ideas (optional, requires whisper)

### Setup

1. Open `memory/day-rhythm-config.yaml`
2. In the `video` section, specify your directories:

```yaml
video:
  enabled: true
  directories:
    - ~/Documents/Zoom
    - ~/Documents/Telemost
    # Add your video recording directories
```

3. Check: **“Show me my video recordings”** — Claude runs `video-scan.sh`

### Where to find recording directories

| Application | Typical path (macOS) |
|------------|----------------------|
| Zoom | `~/Documents/Zoom` |
| Yandex Telemost | `~/Documents/Telemost` or `~/Videozapisi Telemost` (transliterated examples; use your actual path) |
| Google Meet | Recordings are in Google Drive, not on your computer |
| OBS | Set the path in OBS → Settings → Output |

### Link recordings to Work Products

The Script links videos to Work Products based on the filename:
- `WP-73-...mp4` → links to WP-73
- `2026-03-14-...mp4` → links by date using your calendar
- Other files → the Script prompts you to link them manually

### Transcription (optional)

For automatic transcription, install [whisper](https://github.com/openai/whisper):

```bash
pip install openai-whisper
```

Then enable it in the Configuration:

```yaml
video:
  auto_transcribe:
    enabled: true
```

## Stage 7: Agent Workspace — separate storage for agent data (10 min, optional)

### Read this before deciding

This is a **choice**, not a required Step. Two questions help you decide:

**1. Do you have autonomous agents?**

If you are new to IWE and use Claude Code only in interactive mode, **you do not need this**. The scheduler stores all its reports in `DS-strategy/current/` and `DS-strategy/archive/`. That is enough.

**2. Do your agents generate more than 10 files a week?**

When the Scheduler, Scout, Extractor, and other agents run daily, they produce dozens of files: scheduler reports, bot QA reports, findings, and draft plans. Automatic commits clutter the Git history of DS-strategy, which should contain only **human decisions**, such as plans and approved captures.

### What Agent Workspace gives you

| Without Agent Workspace | With Agent Workspace |
|---------------------|------------------|
| Everything in DS-strategy | Separate machine output |
| Git history mixes decisions and machine output | Clean decision history |
| 1 repository | 2 repositories |
| Easier to start | Easier to scale |

### Setup

```bash
bash setup/optional/setup-agent-workspace.sh
```

The Script creates a private GitHub repository, `DS-agent-workspace`, with a structure for each agent type. Scheduler Scripts such as `daily-report.sh` look for `DS-agent-workspace/.git` and start writing there automatically once it exists.

### When to set it up

**Recommended path:**
1. Start without Agent Workspace (Stages 0–2)
2. Connect the Scheduler (`launchd`). Reports go to DS-strategy
3. When automatic commits exceed 5 per day, create Agent Workspace

## Automatic wake and sleep prevention

Agents run on a schedule. If your laptop is asleep, tasks wait until it wakes. Schedule it to wake automatically so your plan is ready before you get up.

**macOS:**

```bash
# Wake at 03:55 every day (5 minutes before the Strategist)
sudo pmset repeat wakeorpoweron MTWRFSU 03:55:00

# IMPORTANT: Optimized Battery Charging can switch a plugged-in laptop
# to the battery power profile. With that profile, the Mac can go to sleep
# even while plugged in. To prevent this:
sudo pmset -b sleep 0      # Disable sleep on the battery profile
sudo pmset -b standby 0    # Disable deep standby

# Check: pmset -g custom (sleep=0 in both profiles)
# Cancel scheduled wake: sudo pmset repeat cancel
# Restore sleep: sudo pmset -b sleep 1 && sudo pmset -b standby 1
```

> **How it works:** The Mac wakes at 03:55, the scheduler starts at 04:00, and the plan is ready around 04:20. The Scripts keep the Mac awake with `caffeinate -diu`, which also works on the battery profile.
>
> **Charge Limit (recommended):** Use a fixed limit instead of Optimized Battery Charging (System Settings → Battery → Charge Limit → 80%). This protects the battery without unexpected power profile changes.

**Linux:**

```bash
# Wake with rtcwake (one-time, usually set from cron)
sudo rtcwake -m no -t $(date -d "tomorrow 03:55" +%s)

# Or use a systemd timer (recurring schedule)
# /etc/systemd/system/exocortex-wake.timer
# [Timer]
# OnCalendar=*-*-* 03:55:00
# WakeSystem=true
# Persistent=true

# Sleep prevention (scripts handle this automatically with systemd-inhibit)
# Manual check: systemd-inhibit --list
```

**Windows (WSL):**

```powershell
# Wake through Task Scheduler
schtasks /create /tn "ExocortexWake" /tr "wsl ~/IWE/scripts/scheduler.sh dispatch" /sc daily /st 04:00
# Prevent sleep: powercfg /change standby-timeout-ac 0
```

> **General rule:** `strategist.sh` and `scheduler.sh` automatically prevent sleep while they run (macOS: `caffeinate -diu`, Linux: `systemd-inhibit`). On laptops, you only need to configure **scheduled wake** and **OS-level sleep prevention**.

## What happens next (automatically)

After installation, the System runs on its own:

| Time | Agent | What happens | Where to find the result |
|-------|-------|---------------|---------------|
| **Morning (Tue–Sun)** | Strategist | Collects yesterday's commits and prepares the day plan | `DS-strategy/current/DayPlan YYYY-MM-DD.md` |
| **Morning (Mon)** | Strategist | Drafts the weekly plan and Session agenda | `DS-strategy/current/WeekPlan W{N}.md` |
| **Every 3 hours** | Extractor* | Checks the inbox for notes and captures, then proposes Knowledge for the Pack | `DS-strategy/inbox/extraction-reports/` |
| **Night (00:00)** | Synchronizer* | Code scan: reviews changes in downstream repositories | `DS-strategy/current/CodeScan YYYY-MM-DD.md` |
| **Night (Sun → Mon)** | Strategist | Week Review: summarizes the week | `DS-strategy/current/WeekReport W{N} YYYY-MM-DD.md` |
| **Morning (06:00)** | Synchronizer* | Daily report: summarizes overnight tasks | `DS-agent-workspace/scheduler/reports/` (or `DS-strategy/current/` without Agent Workspace) |

> *The Extractor and Synchronizer run only if you install them (Stage 1.4).*

Telegram Note Review does not run automatically. Start it yourself: open “Note Review” in the day plan, ask Claude Code to review the notes in a Session, or run `note-review` in the terminal (see “Run manually” below).

### Run manually (if needed)

In the terminal:
```bash
# Generate the day plan now
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh day-plan

# Run a Strategy Session (interactive)
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh strategy-session

# Review notes: the terminal only marks notes and suggests actions.
# Archive and clear notes on request in a Claude Code session.
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review

# Summarize the week
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh week-review

# Extractor: extract knowledge from the current session (built runtime copy, not the raw file in FMT)
bash "$IWE_RUNTIME/roles/extractor/scripts/extractor.sh" session-close

# Extractor: check the inbox
bash "$IWE_RUNTIME/roles/extractor/scripts/extractor.sh" inbox-check

# Synchronizer: show the status of all tasks
bash ~/IWE/IWE/roles/synchronizer/scripts/scheduler.sh status
```

## Daily work: three phases (ORZ)

Every Claude Code Session goes through three phases:

### Opening (automatic)
You give Claude a task. Claude checks whether it is in the weekly plan. If not, it suggests adding it (WP Gate). It announces the Role, Method, and estimate.

### Work
Claude performs the task. At each Work milestone, such as a subtask, pattern, or decision, it captures Knowledge: *“Capture: [what] → [where]”*.

### Closing
Say **“close the session”**. Claude commits, pushes, updates Memory, and makes a Backup.

## Updates

Updates to the exocortex Template bring new Protocols, improved prompts, Skills, Scripts, and Fixes.

In the terminal:
```bash
cd ~/IWE/IWE
bash update.sh
```

The Script downloads the update Manifest from GitHub, compares it with your files, and previews what is new or different. It applies changes after you confirm. `update.sh` updates itself each time it runs.

**What the update changes (platform-space):**
CLAUDE.md (§1–7), memory/ (Protocols and references), Role prompts and Scripts, Hooks, Skills, and setup Scripts. If Role Scripts change, the updater reinstalls the `launchd` agents automatically.

**What it does NOT overwrite (user-space):**
- CLAUDE.md — the three-way merge preserves your edits in any section
- extensions/ — your Protocol extensions
- params.yaml — your Protocol parameters
- MEMORY.md — your working Memory (Work Products and lessons)
- DS-strategy/ — plans, strategy, and inbox
- .secrets/, .mcp.json — keys and Integration Configuration
- .claude/settings.local.json — personal permissions
- personal/ — your files


> Check for updates without applying them: `bash update.sh --check`

## Security and privacy

> Full data policy: [DATA-POLICY.md](DATA-POLICY.md) | Canonical description: [DP.D.035](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/01-domain-contract/DP.D.035-data-policy.md)

IWE runs mostly on your computer. Here is what you need to know about security.

### What stays local

| Component | Where it lives | Does it go anywhere else? |
|-----------|-------------|------------------------|
| CLAUDE.md, memory/ | Local files | No separate upload; Claude includes relevant content in its working context |
| DS-strategy | Private GitHub repository | Only to GitHub (private) |
| Launch agents (Strategist and others) | Local Bash Scripts | No |
| Git repositories | Local + GitHub | Only to GitHub |

### What goes to external servers

| Component | Destination | Data |
|-----------|------|-------------|
| **Claude Code** | Anthropic API (US) | Prompts and file contents included in context. [Privacy Policy](https://www.anthropic.com/privacy) |
| **WakaTime** (optional) | wakatime.com (US) | Metadata: project names, filenames, languages, and time. **Not** file contents |
| **Aisystant MCP** (Platform knowledge base search) | Platform server (mcp.aisystant.com), OpenRouter (query embeddings) | Search query text. This mode does not send your file contents unless you connect your repositories (see §1.3c) |
| **Aisystant MCP** (with your repositories connected, §1.3c) | Platform server (mcp.aisystant.com), OpenRouter (content embeddings) | Contents of connected repositories, including private ones, go to the server to build your personal search index |
| **GitHub** | github.com (US) | Repository contents |

### Mac security recommendations

Before you start:

1. **Firewall** — turn it on in `System Settings → Network → Firewall`
2. **FileVault** — enable disk Encryption in `System Settings → Privacy & Security → FileVault`
3. **SIP** (System Integrity Protection) — leave it enabled. Check with `csrutil status` in Terminal
4. **.gitignore** — exclude `.env`, `*.key`, `*.pem`, and `credentials.json` from every code repository
5. **Secrets** — store API keys in an ignored `.env` file or a password manager, **never** in code

### What not to install

- Browsers from jurisdictions that compel access to data. Check the privacy policy
- Closed-source extensions with broad filesystem access
- Electron apps with unclear telemetry. Check with `Little Snitch` or `LuLu`, an open-source firewall

### Self-hosted alternatives

If you work with sensitive data, consider:

| SaaS | Self-hosted alternative |
|------|------------------------|
| WakaTime | [Wakapi](https://github.com/muety/wakapi) — a full alternative on your own server |
| GitHub | [Gitea](https://gitea.io/) or [GitLab Self-Managed](https://about.gitlab.com/install/) |

## Frequently asked questions

**Do I need an Anthropic subscription?**
Yes, Claude Code requires an Anthropic subscription. Start with **Claude Pro** ($20/month). If you need more, consider **Claude Max** (~$100/month).

**Can I use Qwen, Perplexity, ChatGPT (chat), or another chatbot?**
No. Chatbots and search assistants such as Qwen Chat, Perplexity, routerai.ru, and standard ChatGPT **do not work for this setup**. They cannot read and write files on your computer or run terminal commands. The exocortex requires an **agentic AI assistant** that works with the filesystem, runs commands, and retains context between Sessions.

**What alternatives to Claude Code are available?**

| Alternative | What it is | Price | Models |
|---|---|---|---|
| **Cursor** | AI IDE (replaces VS Code) | From $20/month | Claude, GPT, proprietary models |
| **GitHub Copilot** (Agent mode) | VS Code extension | From $10/month | Claude, GPT |
| **Cline / Roo Code** | VS Code extension (open source) | Free + API key | Any (Claude, GPT, Gemini) |
| **Aider** | CLI tool (open source) | Free + API key | Any |

> **Important model considerations:** The exocortex requires complex agent behavior: following multi-step Protocols, working with 5–10 files at once, and editing reliably. Recommended models: **Claude Opus/Sonnet**, **GPT-4o/o1**, and **Gemini 2.5 Pro**. Less capable models such as Qwen, Llama, and Mistral can lose context and skip Protocol steps. They work for ordinary coding but are unreliable for managing the exocortex.

**Does it work on Windows?**
Partly. Some commands work in Git Bash (from [Git for Windows](https://git-scm.com/download/win)), but `session-guard.sh` and Sessions require WSL2. See [§ 0.0 “Windows: Git Bash and WSL2”](#00-windows-git-bash-and-wsl2). The full Windows installation and update path still needs testing.

**Can I use IWE without the Strategist?**
Yes. The Strategist automates morning plans and Reviews. Claude Code, CLAUDE.md, and memory/ all work without it. You plan manually.

**What is a Pack?**
A Pack is a domain knowledge base. Create one later, when you have enough captures. Start by working with `captures.md` through the Extractor.

**How do I check MCP?**
Run `/mcp` in Claude Code. The servers should show `Connected`. Ask: “Find documents about principles”. If that does not work, run `bash IWE/setup.sh --validate` to identify the problem. See step 1.3b.

**Is my data safe?**
DS-strategy is a private repository. MEMORY.md is a local file. IWE does not publish anything without your knowledge. For details on what goes to external servers such as the Claude API, WakaTime, and GitHub, see [Security and privacy](#security-and-privacy).

**How do I uninstall?**
```bash
# Remove launchd agents
launchctl unload ~/Library/LaunchAgents/com.strategist.morning.plist 2>/dev/null
launchctl unload ~/Library/LaunchAgents/com.strategist.weekreview.plist 2>/dev/null
launchctl unload ~/Library/LaunchAgents/com.extractor.inbox-check.plist 2>/dev/null
launchctl unload ~/Library/LaunchAgents/com.exocortex.scheduler.plist 2>/dev/null
rm ~/Library/LaunchAgents/com.strategist.*.plist 2>/dev/null
rm ~/Library/LaunchAgents/com.extractor.*.plist 2>/dev/null
rm ~/Library/LaunchAgents/com.exocortex.*.plist 2>/dev/null

# Remove files
rm ~/IWE/CLAUDE.md
rm -rf ~/.claude/projects/*/memory/
rm -rf ~/.local/state/exocortex/

# Repositories (optional)
rm -rf ~/IWE/IWE
rm -rf ~/IWE/DS-strategy
```

## Next steps

| When | What | How |
|-------|-----|-----|
| After the first week | Run a Strategy Session (Mon) | Claude suggests it |
| After 2 weeks | Create your first Pack (personal knowledge base) | `claude` → “Help me create my first Pack” |
| As your work grows | Set up the Extractor (automatic Knowledge extraction) | See [roles/extractor/README.md](../roles/extractor/README.md) |
| Optional | Connect the Synchronizer (Telegram notifications) | See [roles/synchronizer/README.md](../roles/synchronizer/README.md) |

## Additional materials

**In this repository:**

| Document | What it covers |
|----------|-------------|
| [LEARNING-PATH.md](LEARNING-PATH.md) | The full IWE learning path: principles, Protocols, agents, Pack, and SoTA |
| [IWE-HELP.md](IWE-HELP.md) | A quick reference (FAQ and glossary) with the same information as the bot |
| [principles-vs-skills.md](principles-vs-skills.md) | Why Skills are not enough: principles and the generative hierarchy |

**In the Pack (via Aisystant MCP `knowledge_search`):**

| Entity | What it covers |
|----------|-------------|
| `DP.IWE.001` | What IWE is and why it exists, five architectural views (Systems, descriptions, Roles, Methods, and Work Products), tiers, and perimeters |
| `DP.IWE.002` | Template and installation: prerequisites, cost, Roles, ORZ, FAQ, and security |
| `DP.EXOCORTEX.001` | Modular Exocortex: 3 layers, template-sync, and standard/personal |
| `DP.ARCH.002` | Platform Tiers T0–T4 + TM1–TM3 + TA1–TA4 + TD1: what is available at each tier |
| `DP.ROLE.001` | Full Registry of AI Roles (21 Roles) |

> **Need help?** Ask @aist_me_bot. It searches the Platform knowledge base (Pack).
> **Technical problem?** Open an issue: [github.com/aisystant/IWE/issues](https://github.com/iwesys/IWE/issues)

