# Installing IWE: A Step-by-Step Guide

> This guide takes you from a clean computer to a working IWE setup in 30–60 minutes.
> It covers macOS and Linux. On Windows, Git Bash supports some commands, but sessions require WSL2. See the limitations below.
> Not sure what to change for your platform? → **[PORTABILITY.md](PORTABILITY.md)**
>
> **Source of truth:** `DP.IWE.002` (Pack). If this file and the Pack disagree, follow the Pack.
> Through Aisystant MCP: `knowledge_search("IWE template installation")`.
>
> **Need the short version?** → [QUICK-START.md](QUICK-START.md) (15 minutes if Git, Node.js, and the CLI are already installed). This guide covers the full setup from scratch.

## Where you are and where you are going

The Platform grants access by tier (`DP.ARCH.002`), from T0 (no account) to T4 (Creation, IWE). If you already use the bot, you are at T1–T3. This guide takes you to **T4**, where you get a personal workspace with AI agents.

| Tier | What you get | How to get access |
|-----|---------|-------------|
| **T1: Start** | @aist_me_bot: knowledge base search and marathons | `/start` in Telegram |
| **T2: Learning** | + Programs, guides, and a schedule | Subscribe to a program |
| **T3: Personalization** | + Personalized answers and a Digital Twin | `/twin` in the bot |
| **T4: Creation (IWE)** | + Claude Code, Strategist, Git, and your own knowledge bases | **This guide** |

> You keep everything you build up at T1–T3 (Digital Twin, Profile, and Progress). T4 adds capabilities without replacing the ones you already have.

## What you get

- **Claude Code** — an AI assistant that knows your goals, tasks, and methodology. It retains context across sessions
- **Strategist** (AI agent) — prepares a Day Plan every morning and a weekly summary on Sundays
- **Extractor** (AI agent, optional later) — extracts Knowledge from sessions and adds it to the knowledge base
- **Synchronizer** (optional later) — schedules agents and sends Telegram notifications
- **DS-strategy** — your personal strategy hub (a private GitHub Repository)
- **Personal Guide** — an optional development path based on your goals and context
- **Notes through Telegram** — send a thought to the bot, and it goes into your planning system

### Stage map

| Stage | What | Time | First installation |
|------|-----|-------|---------------------|
| **0** | Preparation (Git, Node, Claude Code) | 15–20 min | **Required** |
| **1** | Install IWE | ~5 min | **Required** |
| **2** | First Strategy Session | ~30 min | **Required** |
| **2a** | Personal Guide | 10–20 min | Can wait |
| **3** | Notes through Telegram | 5 min | Can wait |
| **4** | WakaTime (time tracking) | 10 min | Can wait |
| **5** | Google Calendar | 10 min | Can wait |
| **6** | Video integration | 5 min | Can wait |
| **7** | Agent Workspace (agent data) | 10 min | When you have >2 agents |

> **Minimum to get started:** Stages 0 → 1 → 2. Add the rest at any time. Ask Claude to *“set up my calendar”* or *“connect my video recordings”*.
>
> **Kimi as a second agent:** To use Kimi Code alongside Claude in IWE, follow [`docs/KIMI-SETUP.md`](KIMI-SETUP.md).

## How to open a terminal

Run all commands in this guide in a **terminal**, a program where you enter text commands.

**macOS:**
- Press `Cmd + Space` (Spotlight) → type `Terminal` → press Enter
- Or: Finder → Applications → Utilities → Terminal

**Windows:**
- Install [Git for Windows](https://git-scm.com/download/win) (the default options are fine)
- Open **Git Bash**: Start → type `Git Bash` → press Enter. Sessions require WSL2. See [§ 0.0 “Windows: Git Bash and WSL2”](#00-windows-git-bash-and-wsl2)

**Linux:**
- `Ctrl + Alt + T` (on most distributions)

> In the terminal, you see a line like `username@computer:~$`. This is the prompt. Type a command and press Enter.

## Stage 0: Preparation (15–20 min)

If you already have Git, Node.js, GitHub CLI, and Claude Code CLI, skip to [Stage 1](#stage-1-install-iwe-5-min).

> **⚠ Network restrictions (Russia and similar regions).** Some downloads below (GitHub, npm, Homebrew) may not be directly available. Common options include a VPN, a system proxy, or `torify <command>` for a single command, such as `torify curl ...` or `torify git clone ...`. For `npm` or `brew`, `torify` may not be enough. You may need to configure the package manager's proxy or registry separately. If a step fails, check for network restrictions before troubleshooting the command.

### 0.0 Windows: Git Bash and WSL2

Git Bash supports some preparation commands and scripts. In native Git Bash, `session-guard.sh` stops before opening a session because the Unix lock it uses, `fcntl`, is unavailable. Run IWE inside **WSL2** for sessions. Full installation and updates on Windows do not yet have end-to-end test coverage.

> **Commits in Git Bash.** If the `session-open-gate.sh` Hook blocks commits, a person can temporarily skip the check with `session_open_gate_skip_until: YYYY-MM-DD` in `params.yaml` (up to 30 days ahead; see `params.yaml.example` and `docs/PLATFORM-COMPAT.md`). A person sets this key, not an agent. An agent with write access can extend it, so check `params.yaml` and `.iwe-runtime/session-open-gate-skip.log` periodically.

1. **Git for Windows** — download it from [git-scm.com](https://git-scm.com/download/win) and install it (the default options are fine). It includes **Git Bash** for some preparation commands.
2. **Native Git Bash for individual commands:** Install the Windows tools as described below. For sessions, skip these installers and complete Stages 0 and 1 in the WSL2 Linux terminal. This includes installing Node.js, GitHub CLI, and Claude Code CLI and running `setup.sh`.
   - Node.js — use the LTS installer from [nodejs.org](https://nodejs.org/).
   - GitHub CLI — use the installer from [cli.github.com](https://cli.github.com/) or run `winget install --id GitHub.cli` (you can run it from regular PowerShell; it installs system-wide).
   - Claude Code CLI — use the same `npm install -g @anthropic-ai/claude-code` command as on macOS and Linux. Git Bash can run `npm` if Node.js is on PATH.
3. **Automatic Claude Code Hooks** invoke `.sh` files through the system shell. Having `bash` on `PATH` does not replace WSL2 for Hooks that call `session-guard.sh`.
4. **Local automation (Strategist and Extractor without human input)** — Windows does not have `launchd` or `systemd`. The closest equivalent is Windows Task Scheduler. See the example under [“Automatic wake and sleep prevention”](#automatic-wake-and-sleep-prevention) below. A simpler option is to run the tasks in the cloud through GitHub Actions. It works regardless of OS and does not require a computer to stay on.
5. **For sessions, install WSL2** (`wsl --install` in PowerShell as administrator) and follow the installation steps in the WSL2 Linux terminal. The full WSL2 setup on Windows still needs end-to-end verification.

> **Test coverage.** CI on `windows-latest` checks the Strategist lock in Git Bash (#1030) and verifies that `session-guard.sh` stops early without writing to the canonical state (#1032). It does not yet cover full installation or updates in Git Bash, or the end-to-end WSL2 setup.

### 0.1 Homebrew (macOS only)

Homebrew is a package manager for macOS. Use it to install the remaining tools with one command each. If you already have it, skip this step.

In the terminal:
```bash
# Check whether Homebrew is installed
brew --version

# Install it if needed
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

After installation, Homebrew may ask you to run a command to update PATH. Copy and run that command.

### 0.2 Git

Git is a version control system. It keeps a history of file changes and lets you sync your work through GitHub.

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
node --version    # must be v18+
npm --version

# Install
# macOS:
brew install node
# Linux:
# curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash - && sudo apt install -y nodejs
```

### 0.4 GitHub CLI and account

GitHub CLI (`gh`) lets you work with GitHub from the terminal. The installer uses it to create Repositories and copy the Template.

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
# Select: GitHub.com → HTTPS → Login with a web browser
# When the browser opens, sign in to your GitHub account
```

Verify:
```bash
gh auth status
# Expected output: ✓ Logged in to github.com as <username>
```

**If browser sign-in does not work** (`Login with a web browser`), select `Paste an authentication token` instead. This option does not open a browser. `gh` waits for you to supply a token:

1. Open `https://github.com/settings/tokens` in your browser.
2. Create a **classic** token. Select the separate `Tokens (classic)` tab or link, since the page opens to fine-grained tokens by default. Grant at least `repo` and `workflow`. The fork needs `workflow` to push `.github/workflows`. A classic token is simpler here because the required scopes are clear. Do not restrict the token to specific Repositories: `setup.sh` creates new ones.
3. Copy the token and paste it into the terminal when `gh auth login` prompts you.
4. Verify with `gh auth status` as above.

### 0.5 Claude Code CLI

Claude Code is an AI agent that runs in the terminal or in VS Code. It reads files, runs commands, and helps you plan and write code.

It requires an Anthropic subscription. Start with **Claude Pro** ($20/month). If you need higher usage limits, consider **Claude Max** (~$100/month).

In the terminal:
```bash
# Install
npm install -g @anthropic-ai/claude-code

# Check
claude --version
```

When you first run Claude Code, it asks you to sign in to your Anthropic account. Follow the terminal instructions.

### 0.5b Reducing cost: Choose a model

Claude Code lets you choose a model for each task. The right model helps you stay within your subscription limits:

| Model | Verification class | When to use it | Cost |
|--------|-------------------|-------------------|-----------|
| **Opus** | open-loop, problem-framing | Architecture, complex code, strategy, changes across multiple systems | High |
| **Sonnet** | closed-loop | Routine tasks, single-file edits, content writing | Medium |
| **Haiku** | trivial | Renaming, updating links, Formatting, finding files, cron agents | Low |

To switch models in Claude Code, run `/model` and select a model. For automated tasks (Strategist, Extractor), use Haiku. It consumes about 80% less of your allowance than Opus.

> **How it works — two scenarios:**
> - **Use a different model for the whole session:** At Opening, Claude determines the Verification class. If the task is trivial or closed-loop and the current model is more powerful than needed, Claude says: *“I recommend switching to [Haiku/Sonnet] using `/model`. I cannot switch automatically.”* You make the switch.
> - **Handle a single task within a session:** If a trivial task comes up during the session, Claude delegates it to a sub-agent on a cheaper model. The main session continues. Delegation only goes down (Opus → Sonnet/Haiku, Sonnet → Haiku). To switch up, use `/model`.
>
> **Tip:** On Claude Pro ($20/month), use Haiku for routine work such as morning plans, file searches, and trivial edits. Reserve Opus for Architecture decisions and complex code.

### 0.6 VS Code (recommended)

VS Code is a graphical code editor. It shows your Repositories, files, terminal, and AI assistant in one window. With Claude Code, you can edit Repositories from different projects in the same session. **Without VS Code**, you can still use the terminal, but you do not get the same visual overview.

- Download and install it from [code.visualstudio.com](https://code.visualstudio.com/)
- Open VS Code → press `Cmd+Shift+X` (macOS) or `Ctrl+Shift+X` (Windows/Linux) → search for “Claude Code” → click Install

If you use Obsidian, open only the separate `DS-strategy` governance Repository
as a vault. The IWE root (`~/IWE`) does not support use as an Obsidian vault:
large technical Markdown files such as `FPF/FPF-Spec.md` can stall the indexer
and leave a blank screen. Open the full workspace in VS Code. Do not use
symbolic links to add technical Repositories to the governance vault.

## Stage 1: Install IWE (~5 min)

### 1.1 Create a workspace folder

Create **one folder** on your computer for all current and future Repositories. Clone them all into this folder: `IWE/`, `DS-strategy/`, `PACK-{domain}/`, `DS-{projects}/`, and others. `CLAUDE.md` also goes at the root of this folder. The default is `~/IWE`:

```bash
mkdir -p ~/IWE
cd ~/IWE
```

> **Important:** You can use any name, but keep all Repositories in one place. Claude Code relies on this structure. We recommend `~/IWE`.

### 1.2 Fork the Template and run setup

In the terminal:

```bash
# Make sure you are in the workspace folder
cd ~/IWE

# Fork the template to your GitHub account and clone it
gh repo fork iwesys/IWE --clone
cd IWE

# Run the installer
bash setup.sh
```

> **Preview without making changes:** `bash setup.sh --dry-run`

The Script prompts you for:

| Prompt | What to enter | Example |
|--------|-----------|--------|
| GitHub username | Your GitHub username | `ivan-petrov` |
| Workspace directory | Workspace folder | Press Enter (detected automatically) |
| Claude CLI path | Path to Claude | Press Enter (detected automatically) |
| Strategist launch hour (UTC) | Hour when the Strategist starts | `4` (= 07:00 MSK, 08:00 Almaty in the source example) |
| Timezone description | Description of the time | `7:00 MSK` |

The Script runs six steps:
1. Inserts your details into the files (name, paths, and time zone)
2. Installs `CLAUDE.md`, the rules for Claude Code
3. Installs `memory/`, the working Memory for Claude Code
4. Configures permissions (`.claude/settings.local.json`) and prints instructions for connecting MCP
5. Schedules the Strategist to run automatically (using launchd on macOS)
6. Creates `DS-strategy/`, your private strategy Repository on GitHub

### 1.2b Fork visibility and personal data

`gh repo fork` creates a **public** fork. GitHub does not let you make a fork of a public Repository private. As a result:

- `IWE/` contains Platform files (methodology, Scripts, and examples). Anyone can see what you commit and push from there;
- personal data stays **outside** this directory. Claude Code stores `memory/` in `~/.claude/projects/<slug>/memory`, and the workspace links to it. `extensions/` and `params.yaml` live in the workspace. The strategy and Memory Backup live in a separate private Repository, `DS-strategy`;
- the `memory/` and `extensions/` directories inside the Template clone are Platform samples, not your personal data. Do not edit them to add personal settings or push personal context to the fork.

**Need a private Template Repository?** It cannot be a fork. Create a private duplicate and keep the original as `upstream`:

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

What the code indicates about a private copy (no full test run on a private copy):

| Part | What happens |
|-------|----------------|
| `update.sh` | The Script pulls updates from the hard-coded address of the original (`UPSTREAM-CONST`), not from your fork or copy. Switching to a copy does not change the update source. One exception: on the release channel, the rollback check runs `git fetch origin <release-commit>` in your clone. If the copy does not contain that commit, automatic application with `--yes` stops, but an interactive run works |
| `scripts/fmt-critical-alert.sh` | The copy has no parent, so the Script checks **its own** issue list, which is empty. In this case, `0 (✅ clean)` means there is nothing to check, not that there are no problems. If the issue tracker is off, the Script exits with “cannot check”. Set `IWE_FMT_REPO=iwesys/IWE` as an environment variable or an entry in `.exocortex.env` to check issues in the original |
| Connecting the Template directory to knowledge search (MCP) | Not tested with a private copy |

### 1.3 Verify the installation

In the terminal:
```bash
# This file should exist
ls ~/IWE/CLAUDE.md

# There should be 10 or more memory files
ls ~/.claude/projects/*/memory/

# The strategy hub should exist
ls ~/IWE/DS-strategy/

# The Strategist should be scheduled (macOS)
launchctl list | grep strategist
```

If everything is in place, verify the MCP connection (1.3b) and move on to Stage 2. You can install additional Roles (1.4) later.

### 1.3b Connect MCP servers

MCP (Model Context Protocol) gives Claude Code access to the Platform knowledge base and your personal Repositories. Through MCP, Claude can see documents, guides, the Digital Twin, and your own Pack Repositories. These Packs are domain knowledge bases you build over time.

> **Why:** Documentation and Pack entities (DP.IWE.001, DP.ARCH.001, and others) point to the source of truth in PACK-digital-platform. With MCP, Claude can find those entities on request and work directly with your personal Repositories. Without MCP, the entities are available only as files on GitHub.

> The steps below cover Claude Code (through `claude.ai`). For other agents, such as Hermes, see Step 6 in `AGENT-VENDOR-SETUP.md`.

**Connect:**

1. Open https://claude.ai/settings/connectors
2. Add the Aisystant MCP server: `https://mcp.aisystant.com/mcp`
3. Restart Claude Code

#### Method Library (connected by default)

Setup adds a second server to `.mcp.json`: the open Method Library, `method-library` (`https://open.aisystant.com/mcp`, no sign-in or subscription required). The assistant uses it to find a Method for a difficulty and read the Method Library Card. Examples include the “find a method” Skill, lightweight Onboarding, and reviewing Dissatisfactions. Claude Code asks once for permission to add the project connection.

- **Where data goes:** The Library server and its semantic search provider (OpenAI) receive the Method search query. Do not send names or personal information. The server sees your computer's network address and the time of the request. The assistant tells you this before the first search in a conversation.
- **Your decision** is stored in `.claude/state/method-library.json` (`not_asked` / `accepted` / `declined`). If there is no decision on file, the IWE update asks you (the default is “yes”). In non-interactive mode (`update.sh --yes`), it does not add the connection and prints the command instead.
- **Decline:** Run `python3 IWE/scripts/method-library-connection.py decline --workspace .` from the workspace, remove the `method-library` entry from `.mcp.json`, or set `method_library: false` in `params.yaml`. Updates do not restore a declined connection.
- **Connect later:** `python3 IWE/scripts/method-library-connection.py accept --workspace .`
- When the Library is connected, the `iwe-knowledge` entry includes the `X-IWE-Method-Library: direct` header. The gateway does not duplicate the Library tools. The header follows the entry in `.mcp.json`, not whether the client starts the server. If you deny Claude Code permission to connect or turn off the server in `/mcp`, the gateway still does not provide its copy of the Library. To use the Library through the gateway, decline the direct connection with `decline`. This removes both the entry and the header.

**How it works:** Claude Code connects to Aisystant MCP through claude.ai connectors. The server aggregates the backends (knowledge, digital-twin) and provides tools such as `knowledge_search`, `knowledge_get_document`, `knowledge_feedback`, and `dt_read_digital_twin`.

#### Verify the connection

Open Claude Code in the exocortex folder and enter `/mcp`. The servers should show Connected. Then ask:
> Find documents about principles

Claude should use `knowledge_search("principles")` and return a list of documents from the knowledge base.

**Troubleshooting:**

```bash
# Check the full installation (environment, files, extensions, MCP availability)
bash IWE/setup.sh --validate
```

| Problem | Solution |
|----------|---------|
| `/mcp` shows no servers | Repeat steps 1–3 (claude.ai connectors) |
| The URL opens to “Not found” in a browser | This is expected. MCP uses POST (JSON-RPC), not GET. Check with `/mcp` in Claude Code |
| Aisystant MCP shows a connection error | Check your internet connection |
| `--validate` reports errors | Follow the prompts. Add missing keys to `.exocortex.env` |

> **Tip:** `setup.sh --validate` checks all categories at once: environment Configuration, required files, extensions, and MCP availability.

### 1.3c Connect your Repositories to personal search (optional)

The steps in 1.3b give Claude access to the Platform knowledge base. That search does not automatically include your own Repositories (notes, Packs, and work projects). Connect them separately.

**To connect:** Tell the agent, “Connect my GitHub.” It calls `github_connect` and gives you a GitHub sign-in link. If you do not already have the `aisystant-knowledge` GitHub App, the page and the agent give you a second link after sign-in. Follow it to GitHub, select your account and Repositories, and click Install. The selected Repositories connect immediately. You do not need to sign in again or change any other settings. Only the Repositories you explicitly select enter the index.

If an administrator already installs the app for your organization, you do not need to install it. After sign-in, the agent shows the organization's Repositories, and you choose which ones to connect. To add a Repository later, open the installed app settings on GitHub (Settings → Applications → `aisystant-knowledge` → Configure). The Repository connects automatically within a minute or two.

> **Privacy:** The contents of selected Repositories, including private ones, leave your machine and GitHub. The Platform server stores them as a search index so it can search by meaning, not just by keyword. Connect a Repository only if you are comfortable with this.

Indexing starts automatically after installation. The first pass is usually quick, but large Repositories may take longer. After that, each push triggers reindexing automatically, even when your computer is off.

### 1.4 Install additional Roles (later)

`setup.sh` installs only the Strategist. Install the Extractor and Synchronizer separately once you are comfortable with the basic cycle:

In the terminal:
```bash
cd ~/IWE/IWE

# Extractor: extract knowledge from sessions and check the inbox every three hours
bash roles/extractor/install.sh
# The inbox check runs headlessly. Sign in to the subscription separately once:
bash roles/extractor/scripts/connect.sh

# Synchronizer: central scheduler for agent schedules, notifications, and code scans
bash roles/synchronizer/install.sh
```

> **Recommendation:** Install the Extractor and Synchronizer later, once you are comfortable with the basic cycle with the Strategist. See [roles/extractor/README.md](../roles/extractor/README.md) and [roles/synchronizer/README.md](../roles/synchronizer/README.md).

> **Important:** Installing the Synchronizer replaces the Strategist's separate launchd agents with a single scheduler. It runs all Roles on schedule from one place.

## Something not working?

**The agent periodically reports `PreToolUse hook did not respond before its timeout`:**
The agent process runs short of RAM. The Template Hooks are not broken (issue [#461](https://github.com/iwesys/IWE/issues/461)). Keep at least 4 GiB of free RAM while Claude Code or another agent runs with IWE. Shared servers with multiple users often have less. Check the “Available memory” section for the current value:
```bash
bash scripts/iwe-audit.sh
```

**`CLAUDE.md` is missing:**
```bash
cp ~/IWE/IWE/CLAUDE.md ~/IWE/CLAUDE.md
```

**Memory is missing:**
```bash
# Determine the slug
echo $HOME/IWE | tr '/' '-'
# Example output: -Users-ivan-IWE

# Create the directory and copy the files
mkdir -p ~/.claude/projects/-Users-ivan-IWE/memory
cp ~/IWE/IWE/memory/*.md ~/.claude/projects/-Users-ivan-IWE/memory/
```

**The launchd agent is not loaded:**
```bash
cd ~/IWE/IWE/roles/strategist
bash install.sh
```

**DS-strategy is missing:**
```bash
cd ~/IWE
mkdir -p DS-strategy/{current,inbox,docs,archive/wp-contexts,exocortex}
cd DS-strategy && git init && git add -A && git commit -m "Initial"
gh repo create $(gh api user -q .login)/DS-strategy --private --source=. --push
```

## Restore on a new device (from an exocortex Backup)

If IWE is already set up on one device, you **do not need** to initialize Memory from scratch on the new one. `day-close.sh --backup` and the `memory-exocortex-sync.sh` Hook keep a mirror of Memory in `DS-strategy/exocortex/`. This mirror goes to GitHub with the governance Repository. `restore-from-exocortex.sh` restores it.

**Steps on the new device:**

```bash
# 1. Complete Stage 0 (binaries, gh auth, Claude CLI) as usual
# 2. Create the workspace and clone the template and governance repository (which contains exocortex/)
mkdir -p ~/IWE && cd ~/IWE
gh repo fork iwesys/IWE --clone
git clone https://github.com/<your-username>/DS-strategy.git

# 3. Restore memory from the backup instead of initializing it from scratch
bash ~/IWE/IWE/scripts/restore-from-exocortex.sh ~/IWE/DS-strategy
#    --dry-run  — preview without changes
#    --force    — overwrite an existing non-empty memory/

# 4. Restart Claude Code to use the restored memory
```

The Script copies `exocortex/*.md|*.yaml` to auto-memory (`~/.claude/projects/<slug>-IWE/memory/`) and `exocortex/CLAUDE.md` to `~/IWE/CLAUDE.md`. It links `~/IWE/memory` to auto-memory. It leaves a non-empty `memory/` untouched unless you pass `--force`, which protects an existing installation from accidental overwrite.

## Stage 2: First Strategy Session (~30 min)

This is the most important step: you set your goals and build your first plan.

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

> **“Let us run the first Strategy Session.”**

Claude reads CLAUDE.md and memory/ and walks you through:

1. **Organizing what you already have** — Claude groups your projects, notes, and agreements from other chats and reviews them with you. This step is short if you have no material of your own. If you have a lot, it may take a separate conversation
2. **Setting goals** — Who do you want to be in a year? What do you want to learn?
3. **Dissatisfactions** — What gets in the way? Where is the gap between your current and desired state?
4. **First WeekPlan** — Concrete tasks for the week with budgets, starting with commitments you already make
5. **Recording Work Products in WP-REGISTRY.md and WeekPlan** — Work Products from the session appear in the Registry and the plan

**Result:** Completed `DS-strategy/docs/Strategy.md` and `Dissatisfactions.md`, and your first `WeekPlan` in `DS-strategy/current/`.

### Personal Guide (up to 60 min, experimental and optional)

IWE does not need this step. The safe choice is to skip it until you need a
Personal Guide. `/personal-guide-start` does not ask clarifying questions about
your goals. It first asks for consent to access storage and looks for an existing
Repository, whether connected or not (`DS-personal-development`,
`DS-personal-guide`, or `personal-guide`). It does not create a second one. If it
confirms that none exists, it creates an external **private** GitHub Repository
named `DS-personal-guide` (`private: true`, or `DS-personal-development` if you
do not need server-side assembly yet) in the account you choose. It does not move
an existing public Repository or one that belongs to someone else, or change its
visibility. The full creation flow works only in local IWE. In the browser, the
command stops and asks you to continue on your computer. Run it only if you
consent to this external change.

Before running it, you need an active Intelligence Engineering subscription,
GitHub connected in Aisystant MCP, and access to the `create_repository` and
`github_status` Operations. A separate command, `/personal-guide-render`, fills
in the six files. It also needs Derived Memory and the `personal_write`
Operation. If the server-side renderer or these Operations are unavailable,
initial setup does not finish. You may already have a private Repository in
GitHub without the six completed files. Do not treat it as a complete Personal
Guide.

If the command does not appear, check for
`.claude/skills/personal-guide-start/SKILL.md` and restart Claude Code. If the
command appears but the server Operations are unavailable, do not rerun it
blindly. First restore the GitHub/Aisystant MCP connection and the renderer.

## Stage 3: Set up notes through Telegram (5 min, optional)

To send thoughts straight from Telegram to your planning system:

1. Find **@aist_me_bot** in Telegram
2. Tap `/start`
3. Sign in with your MIM account. Bot notes are available to MIM participants (see https://aisystant.com for terms)

**To send notes:**
- Type `.My thought about architecture` (a period followed by text)
- Or forward a message with `.` or reply to a message with `.`

The note goes to `DS-strategy/inbox/fleeting-notes.md` and waits for your decision. No automatic evening review runs. When you are ready, use one of three options: open the “Note Review” section of the Day Plan (a short review during Day Open lists notes awaiting a decision); ask in a Claude Code session, “Review my notes using `roles/strategist/prompts/note-review.md`” (the agent follows every step); or run `bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review` in the terminal (no chat, only `✅ proposed` markers and suggestions). The Strategist suggests where each note belongs: task → plan, Knowledge → captures, idea → discussion. It can move a note from the inbox to the archive only when you tell it to in a live session.

## Stage 4: WakaTime — time tracking (10 min, optional)

WakaTime automatically tracks work time by project, language, and category.

Start Claude Code in VS Code or the terminal and enter:

> **/setup-wakatime**

Claude walks you through setting up:
1. wakatime-cli
2. An API key (get one from [wakatime.com/settings/api-key](https://wakatime.com/settings/api-key))
3. Claude Code Hooks
4. The desktop app (optional)

After setup, WakaTime data appears automatically in the morning Day Plan and the weekly report.

> **Privacy:** WakaTime is a SaaS Service (wakatime.com, AWS servers in the US). It sends work **metadata** to the server: project and file names, languages, branches, and activity times. It does **not** send file contents. The CLI is open source ([github.com/wakatime/wakatime-cli](https://github.com/wakatime/wakatime-cli)). The desktop app is closed source and requests Accessibility permission so it can see active windows. If this metadata is sensitive, use the self-hosted alternative [Wakapi](https://github.com/muety/wakapi). wakatime-cli supports a custom `api_url` in `~/.wakatime.cfg`.

## Stage 5: Google Calendar — daily events in Day Open (10 min, optional)

Connect Google Calendar to see the day's events in your morning plan, create events from Claude Code, and prepare for meetings.

### Your own calendars for the Secretary

On the computer where you use IWE, open a browser and create a [Google desktop application client](https://developers.google.com/workspace/calendar/api/quickstart/python#authorize_credentials_for_a_desktop_application). Enable the Calendar API for that project and download the client file. Keep it outside the Repository.

Run the setup program and the calendar reader from the same up-to-date version of IWE. Create a separate Python Environment or use your existing IWE Environment. Pass the path to your client file and one `--calendar` argument per calendar name. To include the primary calendar, add `--include-primary`. You can use that option on its own.

```bash
python3 -m venv .iwe-runtime/calendar-venv
source .iwe-runtime/calendar-venv/bin/activate
python3 -m pip install 'google-auth-oauthlib>=1.6,<2' 'ruamel.yaml>=0.18,<0.19' pyyaml
bash setup/optional/setup-calendar.sh --choose-calendars \
  --client-secrets /path/to/desktop-client.json \
  --calendar "My meetings" --calendar "Work deadlines"
```

In the browser, sign in to the intended Google account and allow the app to read and create calendars. On a later run, the program reuses a calendar you already own if its name uniquely matches. If Google shows two matches, or if someone else's calendar uses the name, choose a different name.

On every run, specify the full set of calendars IWE can read. The program verifies the selected calendars, then saves the credentials with the list. The new credentials and read scope take effect together. If setup stops before saving, the reader continues to use the previous credentials file.

If setup stops, run it again with the same credentials file and sign in to the same Google account. The program remembers the account before saving credentials and reuses any calendars it already creates. If Google does not confirm creation, the program checks the list first. If the calendar is missing, check in Google before rerunning the command with `--retry-unconfirmed`. Use separate credentials and Configuration files to set up another account.

If Google stops renewing access, rerun setup with `--reauthorize` and sign in to the same account.

After setup, verify that the selected calendars appear in Google. Add a test meeting and ask the Secretary to show it. To verify the calendar reader separately, run `bash scripts/server-calendar.sh --json --tz Asia/Nicosia` with your own time zone.

Setup saves credentials in `~/.secrets/google-calendar` and updates the calendar list in `.iwe-runtime/day-rhythm-config.yaml`. The list in the credentials file sets the maximum read scope. The Configuration file can narrow that list. If the Configuration list is empty, the reader uses only the calendars confirmed in the credentials file. If another IWE program supplies its own Configuration file, check it against your selection. If no sources agree, the reader reports it.

If you are upgrading from an earlier version of the calendar selection program, rerun setup with the full set of calendars. For a separate test, specify both paths with `--credentials-file` and `--config`. Pass the same credentials file to the reader through `IWE_GOOGLE_CALENDAR_CREDENTIALS_FILE` and give the Configuration path as the final argument.

### Connect calendar tools to Claude Code

### What you get

- **Day Open** shows a table of the day's events and free slots for work
- **Create events** — ask Claude Code to “schedule a call for Wednesday at 11:00”
- **Prepare for meetings** — Claude pulls in context from related Work Products

### Setup (~1 min)

From the Template root, run:

```bash
bash setup/optional/setup-calendar.sh
```

The Script:
1. Saves OAuth credentials for the IWE Shared App in `.secrets/`
2. Creates `.mcp.json` with the Calendar MCP settings
3. Opens the browser → sign in with your Google account → click “Allow”
4. Prompts you to restart Claude Code and verify the connection by asking: **“Show my events for today.”**

> **⚠ Google may show “This app isn't verified”.** This is expected. Click “Advanced” → “Go to IWE (unsafe)”. The warning disappears once Google verifies the app.

### Multiple accounts

You can connect multiple Google accounts (work and personal):

```
Claude, connect another Google Calendar account
```

Each account gets a nickname (`personal`, `work`) so you can refer to it.

### Privacy

The Integration processes calendar data through the Google Calendar API and stores OAuth tokens locally. It sends event contents to the Claude API to generate the Day Plan. You can exclude confidential events (visibility=private) from display.

## Stage 6: Video integration — link recordings to Work Products (5 min, optional)

If you record meetings (Zoom, Yandex Telemost, Google Meet), Claude can scan recording folders and link videos to Work Products.

### What you get

- **Day Open** shows new recordings with links to Work Products
- **Strategy Session** includes a weekly review of all unprocessed recordings
- **Transcription** → automatic captures and post ideas (optional; requires whisper)

### Setup

1. Open `memory/day-rhythm-config.yaml`
2. List your folders in the `video` section:

```yaml
video:
  enabled: true
  directories:
    - ~/Documents/Zoom
    - ~/Documents/Telemost
    # Add your recording folders
```

3. Verify by asking **“Show my video recordings.”** Claude runs `video-scan.sh`

### Where to find recording folders

| App | Typical path (macOS) |
|------------|----------------------|
| Zoom | `~/Documents/Zoom` |
| Yandex Telemost | `~/Documents/Telemost` or `~/Videozapisi Telemost` |
| Google Meet | Recordings in Google Drive (not local) |
| OBS | Set in OBS → Settings → Output |

### Link recordings to Work Products

The Script links recordings to Work Products by filename:
- `WP-73-...mp4` → links to WP-73
- `2026-03-14-...mp4` → uses the date to find a match in the calendar
- Other files → prompts you to link them manually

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

### Read before deciding

This is a **deliberate choice**, not a required step. Two questions help you decide:

**1. Do you have autonomous agents?**

If you are new to IWE and use Claude Code only in interactive mode, **you do not need this**. `DS-strategy/current/` and `DS-strategy/archive/` hold all scheduler reports. That is enough.

**2. Do your agents generate >10 files per week?**

When Scheduler, Scout, Extractor, and other agents run daily, they generate dozens of files: scheduler reports, bot QA reports, findings, and draft plans. These automatic commits clutter the Git history of DS-strategy, which should contain only **human decisions** such as plans and approved captures.

### What Agent Workspace provides

| Without Agent Workspace | With Agent Workspace |
|---------------------|------------------|
| Everything in DS-strategy | Separate machine output |
| Mixed Git history | Clean decision history |
| 1 Repository | 2 Repositories |
| Easier to start | Scales as usage grows |

### Setup

```bash
bash setup/optional/setup-agent-workspace.sh
```

The Script creates a private GitHub Repository called `DS-agent-workspace`, with a structure for each agent type. Scheduler Scripts such as `daily-report.sh` check for `DS-agent-workspace/.git` and write to it automatically when it exists.

### When to add it

**Recommended path:**
1. Start without Agent Workspace (Stages 0–2)
2. Connect Scheduler (launchd). Reports go to DS-strategy
3. When automatic commits exceed five per day, create Agent Workspace

## Automatic wake and sleep prevention

Agents start on a schedule. If the laptop is asleep, tasks wait until it wakes. Set up automatic wake so your plan is ready before you get up.

**macOS:**

```bash
# Wake daily at 3:55 (five minutes before the Strategist)
sudo pmset repeat wakeorpoweron MTWRFSU 03:55:00

# IMPORTANT: Optimized Battery Charging can switch the Mac to the
# battery profile while plugged in. The Mac can sleep on that
# profile even with the cable connected. To prevent this:
sudo pmset -b sleep 0      # Prevent sleep on the battery profile
sudo pmset -b standby 0    # Prevent deep standby

# Check: pmset -g custom (sleep=0 in both profiles)
# Cancel scheduled wake: sudo pmset repeat cancel
# Restore sleep: sudo pmset -b sleep 1 && sudo pmset -b standby 1
```

> **How it works:** The Mac wakes at 03:55. The scheduler starts at 04:00. The plan is ready around 04:20. The Scripts keep the Mac awake automatically with `caffeinate -diu`, which also works on the battery profile.
>
> **Charge Limit (recommended):** Instead of Optimized Battery Charging, set a fixed limit (System Settings → Battery → Charge Limit → 80%). This protects the battery without unpredictable profile switches.

**Linux:**

```bash
# Wake with rtcwake (one-time schedule, usually run from cron)
sudo rtcwake -m no -t $(date -d "tomorrow 03:55" +%s)

# Or use a systemd timer (recurring schedule)
# /etc/systemd/system/exocortex-wake.timer
# [Timer]
# OnCalendar=*-*-* 03:55:00
# WakeSystem=true
# Persistent=true

# Prevent sleep (the scripts do this automatically with systemd-inhibit)
# Check manually: systemd-inhibit --list
```

**Windows (WSL):**

```powershell
# Wake through Task Scheduler
schtasks /create /tn "ExocortexWake" /tr "wsl ~/IWE/scripts/scheduler.sh dispatch" /sc daily /st 04:00
# Prevent sleep: powercfg /change standby-timeout-ac 0
```

> **General rule:** `strategist.sh` and `scheduler.sh` automatically prevent sleep while they run (macOS: `caffeinate -diu`; Linux: `systemd-inhibit`). On laptops, you only need to configure **wake** and **OS-level sleep prevention**.

## What happens next (automatically)

After installation, the system runs on its own:

| Time | Agent | What happens | Where to find the result |
|-------|-------|---------------|---------------|
| **Morning (Tue–Sun)** | Strategist | Collects the previous day's commits and prepares the Day Plan | `DS-strategy/current/DayPlan YYYY-MM-DD.md` |
| **Morning (Mon)** | Strategist | Drafts the WeekPlan and the session agenda | `DS-strategy/current/WeekPlan W{N}.md` |
| **Every three hours** | Extractor* | Checks the inbox (notes, captures) and suggests Knowledge to add to Packs | `DS-strategy/inbox/extraction-reports/` |
| **Midnight (00:00)** | Synchronizer* | Code scan: reviews changes in downstream Repositories | `DS-strategy/current/CodeScan YYYY-MM-DD.md` |
| **Overnight (Sun → Mon)** | Strategist | Week Review: summarizes the week | `DS-strategy/current/WeekReport W{N} YYYY-MM-DD.md` |
| **Morning (06:00)** | Synchronizer* | Daily report: summarizes overnight tasks | `DS-agent-workspace/scheduler/reports/` (or `DS-strategy/current/` without Agent Workspace) |

> *The Extractor and Synchronizer run only if you install them (Stage 1.4).*

Telegram Note Review is not on this list because it does not run automatically. Start it yourself from the “Note Review” section of the Day Plan, by asking for a review in a Claude Code session, or with the `note-review` terminal command (see “Run manually” below).

### Run manually (if needed)

In the terminal:
```bash
# Generate the Day Plan now
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh day-plan

# Strategy Session (interactive)
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh strategy-session

# Note Review: the terminal only marks notes and suggests actions.
# Archiving and clearing the inbox require your instruction in a Claude Code session.
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review

# Weekly summary
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh week-review

# Extractor: extract knowledge from the current session (use the built runtime copy, not the raw file in FMT)
bash "$IWE_RUNTIME/roles/extractor/scripts/extractor.sh" session-close

# Extractor: check the inbox
bash "$IWE_RUNTIME/roles/extractor/scripts/extractor.sh" inbox-check

# Synchronizer: show the status of all tasks
bash ~/IWE/IWE/roles/synchronizer/scripts/scheduler.sh status
```

## Daily work: three phases of Work Rhythm (ORZ)

Every Claude Code Session goes through three phases:

### Opening (automatic)
Give Claude a task. Claude checks whether it is in the WeekPlan. If not, it offers to add it (WP Gate). Claude announces the Role, Method, and estimate.

### Work
Claude completes the task. At each Work milestone (subtask, pattern, or decision), it captures Knowledge: *“Capture: [what] → [where]”*.

### Closing
Say **“Close the session.”** Claude commits, pushes, updates Memory, and makes a Backup.

## Updates

Exocortex Template updates deliver new Protocols, better Prompts, Skills, Scripts, and Fixes.

In the terminal:
```bash
cd ~/IWE/IWE
bash update.sh
```

The Script downloads the update Manifest from GitHub, compares it with your files, and previews what is new or changed. It applies the update after you confirm. Self-update: `update.sh` updates itself each time it runs.

**What updates (platform-space):**
CLAUDE.md (§1–7), memory/ (Protocols and reference material), Role Prompts and Scripts, Hooks, Skills, and setup Scripts. If Role Scripts change, the updater reinstalls the launchd agents automatically.

**What stays yours (user-space):**
- CLAUDE.md — a three-way merge preserves your edits in any section
- extensions/ — your Protocol extensions
- params.yaml — your Protocol parameters
- MEMORY.md — your working Memory (Work Products and lessons)
- DS-strategy/ — plans, strategy, and inbox
- .secrets/, .mcp.json — keys and Integration Configuration
- .claude/settings.local.json — your personal permissions
- personal/ — your files


> Preview available updates without applying them: `bash update.sh --check`

## Security and privacy

> Full data policy: [DATA-POLICY.md](DATA-POLICY.md) | Canonical description: [DP.D.035](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/01-domain-contract/DP.D.035-data-policy.md)

IWE works primarily on your computer. Here is what you need to know about security.

### What stays local

| Component | Where it lives | Where it goes |
|-----------|-------------|------------------------|
| CLAUDE.md, memory/ | Local files | Not sent separately. Claude uses them in its context while working |
| DS-strategy | Private GitHub Repository | GitHub only (private) |
| Launch agents (Strategist and others) | Local bash Scripts | Nowhere |
| Git Repositories | Local files and GitHub | GitHub only |

### What goes to external servers

| Component | Destination | Data |
|-----------|------|-------------|
| **Claude Code** | Anthropic API (US) | Prompts and file contents in context. [Privacy Policy](https://www.anthropic.com/privacy) |
| **WakaTime** (optional) | wakatime.com (US) | Metadata: project and file names, languages, and time. **No** file contents |
| **Aisystant MCP** (knowledge base search) | Platform server (mcp.aisystant.com), OpenRouter (query embedding) | Search query text. It does not send your file contents unless you connect your Repositories (see §1.3c) |
| **Method Library** (`method-library`, connected by default, §1.3b) | Library server (open.aisystant.com), OpenAI (semantic search) | Method search query text. Do not send names or personal information. At the end of a conversation about a Method Library Card, it sends an anonymous summary (selected answers, not the conversation text). The server sees the network address and time |
| **Aisystant MCP** (if you connect your Repositories, §1.3c) | Platform server (mcp.aisystant.com), OpenRouter (content embedding) | Contents of connected Repositories, including private ones, to build your personal search index |
| **GitHub** | github.com (US) | Repository contents |

### Mac security recommendations

Before you start:

1. **Firewall** — enable it in `System Settings → Network → Firewall`
2. **FileVault** — enable disk Encryption in `System Settings → Privacy & Security → FileVault`
3. **SIP** (System Integrity Protection) — keep it on. Check with `csrutil status` in Terminal
4. **.gitignore** — in every code Repository, exclude `.env`, `*.key`, `*.pem`, and `credentials.json`
5. **Secrets** — keep API keys in `.env` (excluded from Git) or in a password manager. **Never** put them in code

### What to avoid installing

- Browsers from jurisdictions that mandate access to data (check the privacy policy)
- Closed-source extensions with broad access to the file system
- Electron apps with unclear telemetry. Check them with `Little Snitch` or `LuLu` (an open-source firewall)

### Self-hosted alternatives

If you work with sensitive data, consider these options:

| SaaS | Self-hosted alternative |
|------|------------------------|
| WakaTime | [Wakapi](https://github.com/muety/wakapi) — equivalent functionality on your own server |
| GitHub | [Gitea](https://gitea.io/) or [GitLab Self-Managed](https://about.gitlab.com/install/) |

## Frequently asked questions

**Do I need an Anthropic subscription?**
Yes. Claude Code requires an Anthropic subscription. Start with **Claude Pro** ($20/month). If you need more capacity, consider **Claude Max** (~$100/month).

**Can I use Qwen, Perplexity, ChatGPT (chat), or another chatbot?**
No. Chatbots and search assistants such as Qwen Chat, Perplexity, routerai.ru, and regular ChatGPT **are not suitable**. They cannot read or write files on your computer or run terminal commands. The exocortex needs an **agentic AI assistant** that works with the file system, runs commands, and retains context across sessions.

**What alternatives to Claude Code are available?**

| Alternative | What it is | Price | Models |
|---|---|---|---|
| **Cursor** | AI-powered IDE (replaces VS Code) | From $20/month | Claude, GPT, and Cursor's own models |
| **GitHub Copilot** (Agent mode) | VS Code extension | From $10/month | Claude, GPT |
| **Cline / Roo Code** | VS Code extension (open source) | Free + API key | Any supported model (Claude, GPT, Gemini) |
| **Aider** | CLI tool (open source) | Free + API key | Any supported model |

> **Model requirements:** The exocortex needs a model that can follow multi-step Protocols, work with 5–10 files at once, and edit files reliably. Recommended models are **Claude Opus/Sonnet**, **GPT-4o/o1**, and **Gemini 2.5 Pro**. Less capable models (Qwen, Llama, Mistral) can lose context or skip Protocol steps. They can handle ordinary coding but are not reliable for running the exocortex.

**Does it work on Windows?**
Partly. Some commands work in Git Bash (included with [Git for Windows](https://git-scm.com/download/win)), but `session-guard.sh` and sessions require WSL2. See [§ 0.0 “Windows: Git Bash and WSL2”](#00-windows-git-bash-and-wsl2). Full installation and updates on Windows still need end-to-end verification.

**Can I use it without the Strategist?**
Yes. The Strategist automates morning plans and Reviews. Claude Code, CLAUDE.md, and memory/ all work without it. You plan manually.

**What is a Pack?**
A Pack is a domain knowledge base. Create one once you have enough captures. Start by working with `captures.md` through the Extractor.

**How do I verify MCP?**
Run `/mcp` in Claude Code. The servers should show Connected. Ask, “Find documents about principles.” If it does not work, run `bash IWE/setup.sh --validate` to see what fails. See Step 1.3b for details.

**Is my data safe?**
DS-strategy is a private Repository. MEMORY.md is a local file. IWE does not publish anything without your knowledge. For what goes to external servers (Claude API, WakaTime, GitHub), see [Security and privacy](#security-and-privacy).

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
| After two weeks | Create your first Pack (a personal knowledge base) | `claude` → “Help me create my first Pack” |
| As your setup grows | Set up the Extractor (automatic Knowledge extraction) | See [roles/extractor/README.md](../roles/extractor/README.md) |
| Optional | Connect the Synchronizer (Telegram notifications) | See [roles/synchronizer/README.md](../roles/synchronizer/README.md) |

## Further reading

**In this Repository:**

| Document | What it covers |
|----------|-------------|
| [LEARNING-PATH.md](LEARNING-PATH.md) | The full path to learning IWE: principles, Protocols, agents, Packs, and SOTA |
| [IWE-HELP.md](IWE-HELP.md) | Quick reference (FAQ and glossary) with the same information as the bot |
| [principles-vs-skills.md](principles-vs-skills.md) | Why Skills are not enough: principles and the generative hierarchy |

**In the Pack (through Aisystant MCP `knowledge_search`):**

| Entity | What it covers |
|----------|-------------|
| `DP.IWE.001` | What IWE is and why it exists, five Architecture views (Systems, descriptions, Roles, Methods, and Work Products), tiers, and perimeters |
| `DP.IWE.002` | Template and installation: prerequisites, costs, Roles, Work Rhythm (ORZ), FAQ, and security |
| `DP.EXOCORTEX.001` | Modular Exocortex: three layers, template-sync, and standard/personal |
| `DP.ARCH.002` | Tiers T0–T4 + TM1–TM3 + TA1–TA4 + TD1: what each tier provides |
| `DP.ROLE.001` | Full Registry of AI Roles (21 Roles) |

> **Need help?** Ask @aist_me_bot. It searches the Platform knowledge base (Pack).
> **Technical problem?** Open an issue: [github.com/aisystant/IWE/issues](https://github.com/iwesys/IWE/issues)

