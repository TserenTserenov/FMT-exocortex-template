# IWE Setup: Step-by-Step Guide

> This guide takes you from a clean computer to a working IWE in 30–60 minutes.
> It covers macOS and Linux. On Windows, some commands work in Git Bash, but sessions require WSL2. See the limitations below.
> Not sure what to change for your platform? → **[PORTABILITY.md](PORTABILITY.md)**
>
> **Source of truth:** `DP.IWE.002` (Pack). If this guide differs from the Pack, follow the Pack.
> Through Aisystant MCP: `knowledge_search("IWE template setup")`.
>
> **Need the short version?** → [QUICK-START.md](QUICK-START.md) (15 minutes if Git, Node.js, and the CLI are already installed). This guide covers setup from scratch.

## Where you are now and where you are going

The platform provides access in tiers (`DP.ARCH.002`), from T0 (no account) to T4 (Creation, IWE). If you already use the bot, you are on T1–T3. This guide takes you to **T4**, where you get a personal workspace with AI agents.

| Tier | What you get | How to get there |
|------|--------------|------------------|
| **T1: Getting Started** | Platform Telegram bot: knowledge base search and learning marathons | `/start` in Telegram |
| **T2: Learning** | Adds programs, guides, and a schedule | Subscribe to a program |
| **T3: Personalization** | Adds personalized answers and a digital twin | `/twin` in the bot |
| **T4: Creation (IWE)** | Adds Claude Code, the Strategist, Git, and your own knowledge bases | **Follow this guide** |

> You keep everything you build up on T1–T3, including your digital twin, profile, and progress. T4 adds capabilities without replacing the ones you already have.

## What you get

- **Claude Code** — an AI assistant that knows your goals, tasks, and methodology. It retains context between sessions
- **Strategist** (AI agent) — prepares your DayPlan each morning and summarizes the week on Sundays
- **Extractor** (AI agent, install later) — extracts knowledge from sessions and adds it to the knowledge base
- **Synchronizer** (install later) — schedules agents and sends Telegram notifications
- **DS-strategy** — your personal strategy hub (a private GitHub repository)
- **Personal guide** — an optional development path based on your goals and context
- **Notes via Telegram** — send a thought to the bot and it goes into your planning system

### Setup at a glance

| Phase | What you do | Time | First-time setup |
|-------|-------------|------|------------------|
| **0** | Prepare Git, Node.js, and Claude Code | 15–20 min | **Required** |
| **1** | Install IWE | ~5 min | **Required** |
| **2** | Run your first strategy session | ~30 min | **Required** |
| **2a** | Set up a personal guide | 10–20 min | Can wait |
| **3** | Set up notes via Telegram | 5 min | Can wait |
| **4** | Set up WakaTime (time tracking) | 10 min | Can wait |
| **5** | Set up Google Calendar | 10 min | Can wait |
| **6** | Set up video integration | 5 min | Can wait |
| **7** | Set up Agent Workspace (agent data) | 10 min | When you have more than two agents |

> **Minimum to get started:** Phases 0 → 1 → 2. You can add everything else at any time. Ask Claude *“Set up my calendar”* or *“Connect my video recordings.”*
>
> **Kimi as a second agent:** To use Kimi Code alongside Claude in IWE, see [`docs/KIMI-SETUP.md`](KIMI-SETUP.md).

## How to open a terminal

Run all commands in this guide in a **terminal**, an application where you enter text commands.

**macOS:**
- Press `Cmd + Space` (Spotlight) → type `Terminal` → press Enter
- Or go to Finder → Applications → Utilities → Terminal

**Windows:**
- Install [Git for Windows](https://git-scm.com/download/win). The default options work
- Open **Git Bash**: open Start → type `Git Bash` → press Enter. Sessions require WSL2. See [§ 0.0 “Windows: Git Bash and WSL2”](#00-windows-git-bash-and-wsl2)

**Linux:**
- Press `Ctrl + Alt + T` (on most distributions)

> The terminal shows a prompt such as `username@computer:~$`. Type a command and press Enter.

## Phase 0: Preparation (15–20 min)

If Git, Node.js, GitHub CLI, and Claude Code CLI are already installed, skip to [Phase 1](#phase-1-install-iwe-5-min).

> **⚠ Network restrictions (Russia and similar regions).** Some downloads below (GitHub, npm, Homebrew) may not be available directly. Common options include a VPN, a system proxy, or `torify <command>` for a single command, such as `torify curl ...` or `torify git clone ...`. For `npm` and `brew`, `torify` is not always enough. You may need to configure the package manager's proxy or registry. If a step fails, check for network restrictions before troubleshooting the error.

### 0.0 Windows: Git Bash and WSL2

Git Bash works for some preparation commands and scripts. In native Git Bash, `session-guard.sh` refuses to open a session because the Unix `fcntl` lock is unavailable. Run IWE inside **WSL2** to work with sessions. Full installation and updates on Windows have not passed an end-to-end test.

> **Commits in Git Bash.** If the `session-open-gate.sh` hook blocks commits, a person can temporarily disable the check using `session_open_gate_skip_until: YYYY-MM-DD` in `params.yaml`. The date must be no more than 30 days ahead. See `params.yaml.example` and `docs/PLATFORM-COMPAT.md` for details. A person, not an agent, sets this key. An agent with write access can extend it, so periodically check `params.yaml` and `.iwe-runtime/session-open-gate-skip.log`.

1. **Git for Windows** — download it from [git-scm.com](https://git-scm.com/download/win) and install it with the default options. It includes **Git Bash** for some preparation commands.
2. **Native Git Bash for individual commands:** install the Windows tools as described below. For sessions, skip these installers and complete Phases 0 and 1 in the WSL2 Linux terminal. This includes installing Node.js, GitHub CLI, and Claude Code CLI and running `setup.sh`.
   - Node.js — use the LTS installer from [nodejs.org](https://nodejs.org/).
   - GitHub CLI — use the installer from [cli.github.com](https://cli.github.com/) or run `winget install --id GitHub.cli` in regular PowerShell to install it system-wide.
   - Claude Code CLI — run `npm install -g @anthropic-ai/claude-code`, just as on macOS and Linux. Git Bash can run `npm` if Node.js is on `PATH`.
3. **Automatic Claude Code hooks** run `.sh` files through the system shell. Having `bash` on `PATH` does not replace WSL2 for hooks that call `session-guard.sh`.
4. **Local automation (Strategist or Extractor without human input):** Windows does not have `launchd` or `systemd`. The closest equivalent is Windows Task Scheduler. See the example in [“Automatic wake and sleep prevention”](#automatic-wake-and-sleep-prevention). GitHub Actions is a simpler cloud option if you do not want to set up local tasks. It works independently of your OS, and you do not need to leave your computer on.
5. **For sessions, install WSL2** by running `wsl --install` in PowerShell as an administrator. Then follow the setup steps in the WSL2 Linux terminal. This path still needs end-to-end verification on Windows.

> **What CI verifies.** CI on `windows-latest` checks the Strategist lock in Git Bash (#1030) and verifies that `session-guard.sh` refuses early without writing to canonical state (#1032). Full installation and updates through Git Bash and the complete WSL2 setup remain untested.

### 0.1 Homebrew (macOS only)

Homebrew is a package manager for macOS. It lets you install the other tools with one command each. If you already have it, skip this step.

In the terminal:
```bash
# Check whether Homebrew is installed
brew --version

# Install if needed
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

After installation, Homebrew may ask you to run a command to update `PATH`. Copy and run it.

### 0.2 Git

Git is a version control system. It tracks file changes and lets you sync your work through GitHub.

In the terminal:
```bash
# Check the installed version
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
# Check the installed versions
node --version    # must be v18 or later
npm --version

# Install
# macOS:
brew install node
# Linux:
# curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash - && sudo apt install -y nodejs
```

### 0.4 GitHub CLI and account

GitHub CLI (`gh`) lets you work with GitHub from the terminal. The installer uses it to create repositories and copy the template.

**GitHub account:** If you do not have one, sign up at [github.com](https://github.com/signup).

In the terminal:
```bash
# Check the installed version
gh --version

# Install
# macOS:
brew install gh
# Linux:
# https://cli.github.com/ has installation instructions
```

Sign in to GitHub once:
```bash
gh auth login
# Select GitHub.com → HTTPS → Login with a web browser
# Sign in to your GitHub account when the browser opens
```

Verify:
```bash
gh auth status
# Expected: ✓ Logged in to github.com as <username>
```

**If browser sign-in does not work** (`Login with a web browser`), select `Paste an authentication token` instead. This option does not open a browser. `gh` waits for you to provide a token:

1. Open `https://github.com/settings/tokens` in your browser.
2. Create a **classic** token. Select the separate `Tokens (classic)` tab or link; the page opens on fine-grained tokens by default. Grant at least `repo` and `workflow`. The `workflow` scope lets you push `.github/workflows` to the forked template. A classic token makes the required scopes easier to select for this setup. Do not restrict the token to specific repositories because `setup.sh` creates new ones.
3. Copy the token and paste it into the terminal when `gh auth login` prompts you.
4. Verify with `gh auth status` as above.

### 0.5 Claude Code CLI

Claude Code is an AI agent that runs in the terminal or in VS Code. It reads files, runs commands, and helps you plan and write code.

It requires an Anthropic subscription. Start with **Claude Pro** ($20/month). If you need more capacity, consider **Claude Max** (~$100/month).

In the terminal:
```bash
# Install
npm install -g @anthropic-ai/claude-code

# Check the installed version
claude --version
```

The first time you run Claude Code, it prompts you to sign in to your Anthropic account. Follow the instructions in the terminal.

### 0.5b Cost optimization: choosing a model

Claude Code lets you choose a model for each task. Choosing the right model saves your subscription allowance:

| Model | Verification class | When to use it | Cost |
|-------|--------------------|----------------|------|
| **Opus** | open-loop, problem-framing | Architecture, complex code, strategy, changes across systems | High |
| **Sonnet** | closed-loop | Routine tasks, single-file edits, writing content | Medium |
| **Haiku** | trivial | Renaming, updating links, formatting, finding files, cron agents | Low |

To switch models in Claude Code, enter `/model` and select a model. Use Haiku for automated tasks such as the Strategist and Extractor. It uses about 80% less of your allowance than Opus.

> **How it works: two scenarios**
> - **Use a different model for the whole session:** At the start of the session, Claude identifies the verification class. If the task is trivial or closed-loop and the current model is more powerful than needed, Claude says: *“I recommend switching to [Haiku/Sonnet] through `/model`. I cannot switch automatically.”* You switch models yourself.
> - **Use a different model for one task within a session:** If a trivial task comes up, Claude delegates it to a subagent on a cheaper model without interrupting the main session. It delegates only to cheaper models (Opus → Sonnet or Haiku, Sonnet → Haiku). To switch to a more powerful model, use `/model`.
>
> **Tip:** On Claude Pro ($20/month), use Haiku for routine work such as morning plans, file searches, and trivial edits. Save Opus for architecture decisions and complex code.

### 0.6 VS Code (recommended)

VS Code is a graphical code editor. It puts your repositories, files, terminal, and AI assistant in one window. You can edit repositories from different projects in the same Claude Code session. **Without VS Code**, you can still work in the terminal, but you do not get the same visual overview.

- Download and install VS Code from [code.visualstudio.com](https://code.visualstudio.com/)
- Open VS Code → press `Cmd+Shift+X` (macOS) or `Ctrl+Shift+X` (Windows/Linux) → search for “Claude Code” → select Install

If you use Obsidian, open only the separate governance repository `DS-strategy` as a vault. IWE does not support opening its root (`~/IWE`) as an Obsidian vault. Large technical Markdown files such as `FPF/FPF-Spec.md` can hang the indexer and leave a blank screen. Open the full workspace in VS Code. Do not symlink technical repositories into the governance vault.

## Phase 1: Install IWE (~5 min)

### 1.1 Create a workspace directory

Create **one directory** on your computer for all current and future repositories. Clone all repositories into this directory, including `IWE/`, `DS-strategy/`, `PACK-{domain}/`, and `DS-{projects}/`. `CLAUDE.md` also goes at the root. The default directory is `~/IWE`:

```bash
mkdir -p ~/IWE
cd ~/IWE
```

> **Important:** You can use any directory name, but keep all repositories together. Claude Code relies on this structure. We recommend `~/IWE`.

### 1.2 Fork the template and run the installer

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

The script prompts you for:

| Prompt | What to enter | Example |
|--------|---------------|---------|
| GitHub username | Your GitHub username | `ivan-petrov` |
| Workspace directory | Your workspace directory | Press Enter to use the detected directory |
| Claude CLI path | Path to `claude` | Press Enter to use the detected path |
| Strategist launch hour (UTC) | The hour when the Strategist starts | `4` (7 a.m. Moscow time, 8 a.m. Almaty time) |
| Timezone description | A description of the local time | `7:00 MSK` |

The script performs six steps:
1. Inserts your details into the files (name, paths, and time zone).
2. Installs `CLAUDE.md`, the rules for Claude Code.
3. Installs `memory/`, the working memory for Claude Code.
4. Configures permissions (`.claude/settings.local.json`) and prints instructions for connecting MCP.
5. Schedules the Strategist to run automatically (`launchd` on macOS).
6. Creates `DS-strategy/`, your private strategy repository on GitHub.

### 1.2b Fork visibility and personal data

`gh repo fork` creates a **public** fork. GitHub does not let you make a fork of a public repository private. This means:

- `IWE/` contains platform files: methodology, scripts, and examples. Anyone can see what you commit and push from this directory.
- Personal data stays **outside** this directory. Your `memory/` lives in Claude Code's memory (`~/.claude/projects/<slug>/memory`), and the workspace links to it. Your `extensions/` and `params.yaml` live in the workspace. Your strategy and memory backup live in the separate private `DS-strategy` repository.
- The `memory/` and `extensions/` directories in the template clone are platform examples, not your data. Do not edit them for personal use or push personal context to the fork.

**Need a private template repository?** It cannot be a fork. Make a private copy and keep the original as `upstream`:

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

What to expect with a private copy (based on code review; the full setup remains untested with a private copy):

| Component | Behavior |
|-----------|----------|
| `update.sh` | Gets updates from the hard-coded address of the original (`UPSTREAM-CONST`), not from your fork or copy. Switching to a copy does not change the update source. One exception: on the release channel, the rollback check runs `git fetch origin <release-commit>` in your clone. If your copy lacks that commit, automatic updates with `--yes` stop, but interactive updates still work |
| `scripts/fmt-critical-alert.sh` | A copy has no parent, so the script checks **its own** issue list, which is empty. In this case, “0 (✅ clean)” means there is nothing to check, not that there are no problems. If the issue tracker is off, the script exits with “cannot check.” Set `IWE_FMT_REPO=iwesys/IWE` as an environment variable or in `.exocortex.env` to check issues in the original repository |
| Connecting the template directory to knowledge search (MCP) | Untested with a private copy |

### 1.3 Verify the installation

In the terminal:
```bash
# This file must exist
ls ~/IWE/CLAUDE.md

# Expect 10 or more memory files
ls ~/.claude/projects/*/memory/

# The strategy hub must exist
ls ~/IWE/DS-strategy/

# The Strategist must be scheduled (macOS)
launchctl list | grep strategist
```

If everything is in place, verify the MCP connection (1.3b) and continue to Phase 2. You can install the additional roles (1.4) later.

### 1.3b Connect the MCP servers

MCP (Model Context Protocol) gives Claude Code access to the platform knowledge base and your personal repositories. Through MCP, Claude can see documents, guides, your digital twin, and your own Pack repositories, the domain knowledge bases you build over time.

> **Why connect:** The documentation and Pack entities (`DP.IWE.001`, `DP.ARCH.001`, and others) point to the source of truth in PACK-digital-platform. Once you connect MCP, Claude can find these entities on request and work directly with your personal repositories. Without MCP, these entities are available only as files on GitHub.

> The steps below are for Claude Code (through `claude.ai`). For other agents, such as Hermes, see Step 6 of `AGENT-VENDOR-SETUP.md`.

**Connect:**

1. Open https://claude.ai/settings/connectors
2. Add the Aisystant MCP server: `https://mcp.aisystant.com/mcp`
3. Restart Claude Code

#### Method Library (connected by default)

The installer adds a second server to `.mcp.json`: `method-library`, the open Method Library (`https://open.aisystant.com/mcp`, with no sign-in or subscription required). The assistant uses it to find a method that addresses a difficulty and read the Method Library Card. This supports skills such as finding a method, lightweight onboarding, and the DEP Extraction Method. Claude Code asks once for permission to use the new project connection.

- **Where your data goes:** The method search query goes to the library server and its semantic search provider (OpenAI). Do not include names or personal information. The server sees your computer's network address and the time of the request. The assistant tells you this before the first search in a conversation.
- **Your decision** is stored in `.claude/state/method-library.json` (`not_asked` / `accepted` / `declined`). If you have not decided, the IWE updater asks, with “yes” as the default. In noninteractive mode (`update.sh --yes`), it does not add the connection and prints the command instead.
- **Decline:** Run `python3 IWE/scripts/method-library-connection.py decline --workspace .` from the workspace directory, remove the `method-library` entry from `.mcp.json`, or set `method_library: false` in `params.yaml`. The updater does not restore the connection.
- **Connect later:** Run `python3 IWE/scripts/method-library-connection.py accept --workspace .`
- When the library is connected, the `iwe-knowledge` entry includes the header `X-IWE-Method-Library: direct`. This tells the gateway not to duplicate the library tools. The header reflects the entry in `.mcp.json`, not whether the client actually starts the server. If you deny Claude Code permission to connect or turn off the server in `/mcp`, the gateway still does not provide its copy of the library. To use the library through the gateway, run `decline` to remove the direct connection. This removes both the entry and the header.

**How it works:** Claude Code connects to Aisystant MCP through claude.ai connectors. The server aggregates the backends (`knowledge` and `digital-twin`) and provides tools such as `knowledge_search`, `knowledge_get_document`, `knowledge_feedback`, and `dt_read_digital_twin`.

#### Verify the connection

Open Claude Code in the exocortex directory and enter `/mcp`. The servers should show Connected. Then ask:
> Find documents about principles

Claude should use `knowledge_search("principles")` and return a list of documents from the knowledge base.

**Diagnostics:**

```bash
# Check the entire installation: environment, files, extensions, and MCP availability
bash IWE/setup.sh --validate
```

| Problem | Solution |
|---------|----------|
| `/mcp` shows no servers | Repeat steps 1–3 for claude.ai connectors |
| The URL shows “Not found” in your browser | This is expected. MCP uses POST (JSON-RPC), not GET. Check with `/mcp` in Claude Code |
| Aisystant MCP shows a connection error | Check your internet connection |
| `--validate` reports errors | Follow the prompts. Add missing keys to `.exocortex.env` |

> **Tip:** `setup.sh --validate` checks **all** categories at once: environment configuration, required files, extensions, and MCP availability.

### 1.3c Connect your repositories to personal search (optional)

The steps in 1.3b give Claude access to the platform knowledge base. Your own repositories, such as notes, Packs, and work projects, are not automatically included. Connect them separately.

**How to connect:** Tell the agent, “Connect my GitHub account.” It calls `github_connect` and gives you a GitHub sign-in link. If you do not already have the `aisystant-knowledge` GitHub App installed, both the page and the agent give you a second link after sign-in. Follow it to install the app. On GitHub, select your account and repositories, then select Install. The selected repositories connect right away. You do not need to sign in again or configure anything else. The app indexes only the repositories you explicitly select.

If the organization administrator has already installed the app, you do not need to install it. After sign-in, the agent shows the organization's repositories and you choose which ones to connect. To add a repository later, open the installed app's settings in GitHub (Settings → Applications → `aisystant-knowledge` → Configure). The repository connects automatically within a minute or two.

> **Privacy:** The contents of selected repositories, including private ones, leave your machine and GitHub. The platform server stores them as a search index so you can search by meaning, not just by keywords. Do not connect a repository unless you are comfortable with this.

Indexing starts automatically after installation. The first pass is usually quick but may take longer for large repositories. After that, each push triggers reindexing without involving your local machine.

### 1.4 Install additional roles (later)

`setup.sh` installs only the Strategist. Install the Extractor and Synchronizer separately once you are comfortable with the basic cycle:

In the terminal:
```bash
cd ~/IWE/IWE

# Extractor: extract knowledge from sessions and check the inbox every three hours
bash roles/extractor/install.sh
# The inbox check runs headless and needs a separate one-time subscription sign-in:
bash roles/extractor/scripts/connect.sh

# Synchronizer: central scheduler for agent schedules, notifications, and code scans
bash roles/synchronizer/install.sh
```

> **Recommendation:** Install the Extractor and Synchronizer later, once you are comfortable with the basic cycle with the Strategist. See [roles/extractor/README.md](../roles/extractor/README.md) and [roles/synchronizer/README.md](../roles/synchronizer/README.md).

> **Important:** The Synchronizer replaces the Strategist's separate `launchd` agents with a single scheduler. It runs all scheduled roles from one place.

## Troubleshooting

**The agent periodically reports `PreToolUse hook did not respond before its timeout`:**
The agent process is running low on available memory. This is not a failure in the template hooks (issue [#461](https://github.com/iwesys/IWE/issues/461)). Claude Code or another agent needs at least 4 GiB of free memory while it runs in IWE. Shared servers with multiple users often have less. Check the “Available memory” section of the audit:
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

**The installer did not create DS-strategy:**
```bash
cd ~/IWE
mkdir -p DS-strategy/{current,inbox,docs,archive/wp-contexts,exocortex}
cd DS-strategy && git init && git add -A && git commit -m "Initial"
gh repo create $(gh api user -q .login)/DS-strategy --private --source=. --push
```

## Restore IWE on a new device from an exocortex backup

If IWE is already set up on another device, you **do not** need to initialize memory from scratch. `day-close.sh --backup` and the `memory-exocortex-sync.sh` hook keep a copy of memory in `DS-strategy/exocortex/`. This copy goes to GitHub with the governance repository. `restore-from-exocortex.sh` restores it.

**On the new device:**

```bash
# 1. Complete Phase 0 as usual: install the tools and run gh auth
# 2. Create the workspace and clone the template and governance repository, which contains exocortex/
mkdir -p ~/IWE && cd ~/IWE
gh repo fork iwesys/IWE --clone
git clone https://github.com/<your-username>/DS-strategy.git

# 3. Restore memory from the backup instead of initializing it from scratch
bash ~/IWE/IWE/scripts/restore-from-exocortex.sh ~/IWE/DS-strategy
#    --dry-run  — preview without changes
#    --force    — overwrite an existing nonempty memory/ directory

# 4. Restart Claude Code to load the restored memory
```

The script copies `exocortex/*.md|*.yaml` to auto-memory (`~/.claude/projects/<slug>-IWE/memory/`) and `exocortex/CLAUDE.md` to `~/IWE/CLAUDE.md`. It creates the `~/IWE/memory` symlink to auto-memory. To protect a working installation, it leaves a nonempty `memory/` directory untouched unless you pass `--force`.

## Phase 2: Your first strategy session (~30 min)

This is the most important step. You define your goals and create your first plan.

**Option A — through VS Code (recommended):**
1. Open VS Code.
2. Select `File → Open Folder` and choose `~/IWE`.
3. Open the Claude Code panel: press `Cmd+Shift+P` (macOS) or `Ctrl+Shift+P` (Windows), type “Claude Code: Open,” and press Enter.

**Option B — through the terminal:**
```bash
cd ~/IWE
claude
```

Tell Claude:

> **“Let us run my first strategy session.”**

Claude reads `CLAUDE.md` and `memory/` and guides you through:

1. **Organize what you already have** — Claude groups your projects, notes, and agreements from other chats and reviews the groups with you. This is quick if you have no material of your own. A large amount of material may take a separate conversation.
2. **Define your goals** — Who do you want to be in a year? What do you want to learn?
3. **Identify dissatisfactions** — What is in your way? Where is the gap between your current and desired situation?
4. **Create your first WeekPlan** — Identify concrete tasks and budgets for the week, starting with commitments you have already made.
5. **Record work products in WP-REGISTRY.md and WeekPlan** — Add the session's work products to the registry and the plan.

**Result:** A completed `DS-strategy/docs/Strategy.md` and `Dissatisfactions.md`, plus your first `WeekPlan` in `DS-strategy/current/`.

### Personal guide (up to 60 min, experimental and optional)

IWE works without this step. Skip it until you need a personal guide. The `/personal-guide-start` command does not ask questions about your goal first. It asks for consent to access storage, then looks for an existing repository (`DS-personal-development`, `DS-personal-guide`, or `personal-guide`), whether connected or not. It does not create a second repository. If you confirm that none exists, it creates an external **private** GitHub repository named `DS-personal-guide` (`private: true`) in the account you choose. If you do not need server-side generation yet, it creates `DS-personal-development` instead. It does not move a public repository or one that belongs to someone else, or change its visibility. The full creation flow works only in local IWE. In the browser, the command stops and asks you to continue on your computer. Run it only if you agree to this change on GitHub.

Before running the command, you need an active subscription, a GitHub connection in Aisystant MCP, and access to `create_repository` and `github_status`. The separate `/personal-guide-render` command fills in the six files. It also requires the Derived layer of Memory and the `personal_write` operation. If the server-side renderer or these operations are unavailable, setup remains incomplete. GitHub may already contain a private repository without the six completed files. Do not treat this as a finished personal guide.

If the command does not appear, check for `.claude/skills/personal-guide-start/SKILL.md` and restart Claude Code. If the command appears but the server-side operations are unavailable, do not keep retrying. Restore the GitHub and Aisystant MCP connection and the renderer first.

## Phase 3: Set up notes via Telegram (5 min, optional)

To send thoughts directly from Telegram to your planning system:

1. Find **@aist_me_bot** in Telegram.
2. Select `/start`.
3. Sign in to your account. Bot notes require the subscription (see https://aisystant.com for terms).

**How to send notes:**
- Type `.My thought about architecture` (a dot followed by your text).
- Or forward a message with `.` or reply to a message with `.`.

The note goes to `DS-strategy/inbox/fleeting-notes.md` and waits for your decision. IWE does not review notes automatically in the evening. When you are ready, review them in one of three ways: open the “Note review” section in your DayPlan (the short review in Day Open lists notes awaiting a decision); ask Claude Code, “Review my notes using `roles/strategist/prompts/note-review.md`” (the agent follows all the steps); or run `bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review` in the terminal (it runs without a chat and only marks notes `✅proposed` and makes suggestions). The Strategist suggests where each note goes: tasks to the plan, knowledge to captures, and ideas to discussion. It removes and archives a note only when you tell it to in a live session.

## Phase 4: WakaTime — time tracking (10 min, optional)

WakaTime automatically tracks work time by project, language, and category.

Start Claude Code in VS Code or the terminal and enter:

> **/setup-wakatime**

Claude guides you through setting up:
1. `wakatime-cli`
2. An API key from [wakatime.com/settings/api-key](https://wakatime.com/settings/api-key)
3. Hooks for Claude Code
4. The desktop app (optional)

After setup, IWE automatically includes WakaTime data in your morning DayPlan and WeekReport.

> **Privacy:** WakaTime is a SaaS service (wakatime.com, AWS servers in the US). It receives work **metadata**: project names, file names, languages, branches, and activity times. It does **not** receive file contents. The CLI is open source ([github.com/wakatime/wakatime-cli](https://github.com/wakatime/wakatime-cli)). The desktop app is closed source and requests Accessibility permission, which lets it see active windows. If your metadata is sensitive, use the self-hosted alternative [Wakapi](https://github.com/muety/wakapi). `wakatime-cli` supports a custom `api_url` in `~/.wakatime.cfg`.

## Phase 5: Google Calendar — today's events in Day Open (10 min, optional)

Connect Google Calendar to see today's events in your morning plan, create events from Claude Code, and prepare for meetings.

### Your calendars for the Secretary

On the computer where you run IWE, use a browser to create a [Google OAuth client for a desktop application](https://developers.google.com/workspace/calendar/api/quickstart/python#authorize_credentials_for_a_desktop_application). Enable the Calendar API for that project and download the client file. Keep it outside the repository.

Run the setup program and calendar reader from the same up-to-date version of IWE. Create a separate Python environment or use your existing IWE environment. In the command, specify the path to your client file and one `--calendar` argument for each calendar name. To include the primary calendar, add `--include-primary`. You can also use this option on its own.

```bash
python3 -m venv .iwe-runtime/calendar-venv
source .iwe-runtime/calendar-venv/bin/activate
python3 -m pip install 'google-auth-oauthlib>=1.6,<2' 'ruamel.yaml>=0.18,<0.19' pyyaml
bash setup/optional/setup-calendar.sh --choose-calendars \
  --client-secrets /path/to/desktop-client.json \
  --calendar "My Meetings" --calendar "Work Deadlines"
```

Sign in to the intended Google account in your browser and allow the application to read and create calendars. When you run setup again, it reuses a calendar you own if exactly one calendar matches the name. If Google has two matches or someone else's calendar uses that name, choose a different name.

Each time you run setup, specify the full set of calendars IWE can read. After it verifies the selected calendars, the program saves access credentials together with that list. The new credentials and read limit take effect together. If setup stops before saving, the reader continues to use the previous credentials file.

If setup stops, run it again with the same credentials file and sign in to the same Google account. The program remembers the account before it saves the credentials and reuses calendars it already created. If Google did not confirm creation, the program checks the list first. If the calendar is missing, check in Google before retrying with `--retry-unconfirmed`. To set up a different account, use separate credentials and configuration files.

If Google stops renewing access, rerun setup with `--reauthorize` and sign in to the same account.

After setup, verify that the selected calendars appear in Google. Add a test meeting and ask the Secretary to show it. You can also test the calendar reader separately with `bash scripts/server-calendar.sh --json --tz Asia/Nicosia`, replacing the time zone with your own.

Setup saves access credentials in `~/.secrets/google-calendar` and updates the calendar list in `.iwe-runtime/day-rhythm-config.yaml`. The list in the credentials file limits what the reader can read. The configuration file can narrow this list. An empty list in the configuration leaves only the calendars confirmed in the credentials file. If another IWE program passes its own configuration file, check it against your selection. The reader reports when it cannot find a consistent set of sources.

When upgrading from an older version of the calendar selection program, rerun setup with your full set of calendars. For a separate test, set both paths with `--credentials-file` and `--config`. Pass the same credentials file to the reader through `IWE_GOOGLE_CALENDAR_CREDENTIALS_FILE` and pass the configuration path as the final argument.

### Connect calendar tools to Claude Code

### What you get

- **Day Open** shows a table of today's events and free time for work
- **Event creation** — ask “Schedule a call for Wednesday at 11 a.m.” directly in Claude Code
- **Meeting preparation** — Claude pulls context from related work products

### Setup (~1 min)

Run this command from the template root:

```bash
bash setup/optional/setup-calendar.sh
```

The script:
1. Writes OAuth credentials (IWE Shared App) to `.secrets/`.
2. Creates `.mcp.json` with the Calendar MCP settings.
3. Opens a browser. Sign in to your Google account and select Allow.
4. After authorization, restart Claude Code and ask: **“Show my events for today.”**

> **⚠ Google may show “This app isn't verified.”** To continue with this app, select “Advanced” → “Go to IWE (unsafe).” The warning disappears once Google verifies the app.

### Multiple accounts

You can connect multiple Google accounts, such as work and personal:

```text
Claude, connect another Google Calendar account
```

Each account gets a nickname, such as `personal` or `work`, so you can refer to it.

### Privacy

IWE processes calendar data through the Google Calendar API. OAuth tokens stay on your computer. IWE sends event contents to the Claude API to generate your DayPlan. You can exclude private events (`visibility=private`) from the display.

## Phase 6: Video integration — link recordings to work products (5 min, optional)

If you record meetings in Zoom, Telemost, or Google Meet, Claude can scan your recording directories and link videos to work products.

### What you get

- **Day Open** shows new video recordings and their related work products
- **Strategy Session** includes a weekly review of all unprocessed videos
- **Transcription** can automatically generate captures and post ideas (optional, requires whisper)

### Setup

1. Open `memory/day-rhythm-config.yaml`.
2. List your recording directories in the `video` section:

```yaml
video:
  enabled: true
  directories:
    - ~/Documents/Zoom
    - ~/Documents/Telemost
    # Add your video recording directories
```

3. To verify, ask **“Show my video recordings.”** Claude runs `video-scan.sh`.

### Where to find recording directories

| Application | Typical path (macOS) |
|-------------|----------------------|
| Zoom | `~/Documents/Zoom` |
| Yandex Telemost | `~/Documents/Telemost` or `~/Videozapisi Telemost` |
| Google Meet | Recordings are in Google Drive, not on your computer |
| OBS | Set the path in OBS → Settings → Output |

### Link recordings to work products

The script uses the file name to link videos to work products:
- `WP-73-...mp4` → links to WP-73
- `2026-03-14-...mp4` → links by date by matching a calendar event
- For other names, the script suggests linking the recording manually

### Transcription (optional)

For automatic transcription, install [whisper](https://github.com/openai/whisper):

```bash
pip install openai-whisper
```

Then enable it in the configuration:

```yaml
video:
  auto_transcribe:
    enabled: true
```

## Phase 7: Agent Workspace — separate storage for agent data (10 min, optional)

### Before you decide

This step is **optional**. Two questions help you decide:

**1. Do you run autonomous agents?**

If you are new to IWE and use only Claude Code in interactive mode, **you do not need this**. `DS-strategy/current/` and `DS-strategy/archive/` are enough for all scheduler reports.

**2. Do your agents generate more than 10 files per week?**

When the Scheduler, Scout, Extractor, and other agents run daily, they create dozens of files: scheduler reports, bot QA reports, findings, and draft plans. These automatic commits clutter the Git history of DS-strategy, which should record only **human decisions**, such as plans and approved captures.

### What Agent Workspace provides

| Without Agent Workspace | With Agent Workspace |
|-------------------------|----------------------|
| Everything in DS-strategy | Agent output stored separately |
| Mixed Git history | A Git history of decisions only |
| 1 repository | 2 repositories |
| Easier to start | Scales to more agent output |

### Setup

```bash
bash setup/optional/setup-agent-workspace.sh
```

The script creates a private GitHub repository, `DS-agent-workspace`, with a directory structure for each agent type. Scheduler scripts such as `daily-report.sh` automatically start writing there when they detect `DS-agent-workspace/.git`.

### When to set it up

**Recommended path:**
1. Start without Agent Workspace (Phases 0–2).
2. Set up the Scheduler (`launchd`). Reports go to DS-strategy.
3. Create Agent Workspace when you have more than five automatic commits per day.

## Automatic wake and sleep prevention

Agents run on a schedule. If your laptop is asleep, tasks wait for it to wake up. Set a wake schedule so your plan is ready before you get up.

**macOS:**

```bash
# Wake daily at 3:55 a.m., five minutes before the Strategist runs
sudo pmset repeat wakeorpoweron MTWRFSU 03:55:00

# IMPORTANT: Optimized Battery Charging may switch a plugged-in laptop
# to the battery power profile. On that profile, the Mac can sleep
# even with the cable connected. To prevent this:
sudo pmset -b sleep 0      # disable sleep on the battery power profile
sudo pmset -b standby 0    # disable deep standby

# Verify: pmset -g custom (sleep=0 in both profiles)
# Cancel scheduled wake: sudo pmset repeat cancel
# Restore sleep: sudo pmset -b sleep 1 && sudo pmset -b standby 1
```

> **How it works:** The Mac wakes at 3:55 a.m., the scheduler starts at 4 a.m., and the plan is ready around 4:20 a.m. The scripts use `caffeinate -diu` to keep the Mac awake while they run, including on the battery power profile.
>
> **Charge Limit (recommended):** Instead of Optimized Battery Charging, set a fixed limit (System Settings → Battery → Charge Limit → 80%). This protects the battery without unpredictable switches between power profiles.

**Linux:**

```bash
# Wake with rtcwake (one time, typically run from cron)
sudo rtcwake -m no -t $(date -d "tomorrow 03:55" +%s)

# Or use a systemd timer for a recurring schedule
# /etc/systemd/system/exocortex-wake.timer
# [Timer]
# OnCalendar=*-*-* 03:55:00
# WakeSystem=true
# Persistent=true

# The scripts use systemd-inhibit to prevent sleep automatically
# Verify manually: systemd-inhibit --list
```

**Windows (WSL):**

```powershell
# Wake through Task Scheduler
schtasks /create /tn "ExocortexWake" /tr "wsl ~/IWE/scripts/scheduler.sh dispatch" /sc daily /st 04:00
# Prevent sleep: powercfg /change standby-timeout-ac 0
```

> **General rule:** `strategist.sh` and `scheduler.sh` prevent sleep while they run (`caffeinate -diu` on macOS and `systemd-inhibit` on Linux). On laptops, you only need to configure **scheduled wake** and **OS-level sleep prevention**.

## What runs automatically after setup

After installation, the system runs on its own:

| When | Agent | What it does | Where to find the result |
|------|-------|--------------|--------------------------|
| **Morning (Tue–Sun)** | Strategist | Reviews yesterday's commits and creates a DayPlan | `DS-strategy/current/DayPlan YYYY-MM-DD.md` |
| **Morning (Mon)** | Strategist | Drafts the WeekPlan and the session agenda | `DS-strategy/current/WeekPlan W{N}.md` |
| **Every three hours** | Extractor* | Checks the inbox (notes and captures) and proposes knowledge for the Pack | `DS-strategy/inbox/extraction-reports/` |
| **Midnight** | Synchronizer* | Runs a code scan to review changes in downstream repositories | `DS-strategy/current/CodeScan YYYY-MM-DD.md` |
| **Sunday night into Monday** | Strategist | Runs Week Review and summarizes the week | `DS-strategy/current/WeekReport W{N} YYYY-MM-DD.md` |
| **Morning (6 a.m.)** | Synchronizer* | Produces a daily report summarizing overnight tasks | `DS-agent-workspace/scheduler/reports/` (or `DS-strategy/current/` without Agent Workspace) |

> *The Extractor and Synchronizer run only if you install them (Phase 1.4).*

Review of Telegram notes is not part of this schedule. Start it yourself in the “Note review” section of the DayPlan, ask Claude Code to review notes in a session, or run `note-review` in the terminal (see “Run manually” below).

### Run manually (if needed)

In the terminal:
```bash
# Create a DayPlan now
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh day-plan

# Run an interactive strategy session
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh strategy-session

# Review notes: the terminal only marks notes and makes suggestions
# Archiving and clearing notes require your approval in a Claude Code session
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review

# Summarize the week
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh week-review

# Extractor: extract knowledge from the current session using the assembled runtime copy, not the raw file in FMT
bash "$IWE_RUNTIME/roles/extractor/scripts/extractor.sh" session-close

# Extractor: check the inbox
bash "$IWE_RUNTIME/roles/extractor/scripts/extractor.sh" inbox-check

# Synchronizer: show the status of all tasks
bash ~/IWE/IWE/roles/synchronizer/scripts/scheduler.sh status
```

## Daily work: three phases (ORZ)

Each Claude Code session follows three phases:

### Opening (automatic)
Give Claude a task. It checks whether the task is in your WeekPlan. If not, it suggests adding it (WP Gate). It announces the role, method, and estimate.

### Work
Claude performs the task. At each milestone, such as a subtask, pattern, or decision, it captures knowledge: *“Capture: [what] → [where].”*

### Closing
Say **“Close the session.”** Claude commits and pushes changes, updates memory, and creates a backup.

## Updates

Updates to the exocortex template provide new protocols, improved prompts, skills, scripts, and fixes.

In the terminal:
```bash
cd ~/IWE/IWE
bash update.sh
```

The script downloads the update manifest from GitHub, compares it with your files, and shows what is new or changed. It applies updates after you confirm. `update.sh` also updates itself each time it runs.

**What updates (platform-space):**
`CLAUDE.md` (§1–7), `memory/` (protocols and references), role prompts and scripts, hooks, skills, and setup scripts. If role scripts change, the updater automatically reinstalls the `launchd` agents.

**What stays yours (user-space):**
- `CLAUDE.md` — a three-way merge preserves your changes in any section
- `extensions/` — your protocol extensions
- `params.yaml` — your protocol parameters
- `MEMORY.md` — your working memory, including work products and lessons
- `DS-strategy/` — your plans, strategy, and inbox
- `.secrets/`, `.mcp.json` — your keys and integration configuration
- `.claude/settings.local.json` — your personal permissions
- `personal/` — your files


> Preview available updates without applying them: `bash update.sh --check`

## Security and privacy

> Full data policy: [DATA-POLICY.md](DATA-POLICY.md) | Canonical description: [DP.D.035](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/01-domain-contract/DP.D.035-data-policy.md)

IWE runs primarily on your computer. Here is what to know about security.

### What stays local

| Component | Where it is stored | Where it goes |
|-----------|--------------------|---------------|
| `CLAUDE.md`, `memory/` | Local files | Only into Claude's context when you work |
| DS-strategy | Private GitHub repository | Only to GitHub (private) |
| Launch agents (Strategist and others) | Local Bash scripts | Nowhere |
| Git repositories | Locally and on GitHub | Only to GitHub |

### What goes to external servers

| Component | Where it goes | What it sends |
|-----------|---------------|---------------|
| **Claude Code** | Anthropic API (US) | Prompts and the contents of files in context. [Privacy Policy](https://www.anthropic.com/privacy) |
| **WakaTime** (optional) | wakatime.com (US) | Metadata: project names, file names, languages, and activity times. **Not** file contents |
| **Aisystant MCP** (knowledge base search) | Platform server (mcp.aisystant.com), OpenRouter (query embeddings) | Search query text. The contents of your files are not sent unless you connect your repositories (see §1.3c) |
| **Method Library** (`method-library`, connected by default, §1.3b) | Library server (open.aisystant.com), OpenAI (semantic search) | Method search query text. Do not include names or personal information. At the end of a conversation about a card, the library receives an anonymous outcome (selected answers, not the conversation text). The server sees your network address and the time of the request |
| **Aisystant MCP** (with your repositories connected, §1.3c) | Platform server (mcp.aisystant.com), OpenRouter (content embeddings) | Contents of connected repositories, including private ones, to build your personal search index |
| **GitHub** | github.com (US) | Repository contents |

### Mac security recommendations

Before you start:

1. **Firewall** — enable it in `System Settings → Network → Firewall`.
2. **FileVault** — enable disk encryption in `System Settings → Privacy & Security → FileVault`.
3. **SIP** (System Integrity Protection) — keep it enabled. Run `csrutil status` in Terminal to check.
4. **.gitignore** — in each code repository, exclude `.env`, `*.key`, `*.pem`, and `credentials.json`.
5. **Secrets** — keep API keys in a Git-ignored `.env` file or a password manager, **never** in source code.

### What not to install

- Browsers from jurisdictions that mandate access to data. Check the privacy policy
- Closed-source extensions with broad access to the file system
- Electron apps with unclear telemetry. Check what they send with `Little Snitch` or `LuLu` (an open-source firewall)

### Self-hosted alternatives

If you work with sensitive data, consider these options:

| SaaS | Self-hosted alternative |
|------|-------------------------|
| WakaTime | [Wakapi](https://github.com/muety/wakapi) — equivalent features on your own server |
| GitHub | [Gitea](https://gitea.io/) or [GitLab Self-Managed](https://about.gitlab.com/install/) |

## Frequently asked questions

**Do I need an Anthropic subscription?**
Yes. Claude Code requires an Anthropic subscription. Start with **Claude Pro** ($20/month). If you need more capacity, consider **Claude Max** (~$100/month).

**Can I use Qwen, Perplexity, ChatGPT (chat), or other chatbots?**
No. Chatbots and search assistants such as Qwen Chat, Perplexity, and standard ChatGPT do **not** work for this setup. They cannot read and write files on your computer or run terminal commands. The exocortex requires an **agentic AI assistant** that works with your file system, runs commands, and retains context between sessions.

**What are the alternatives to Claude Code?**

| Alternative | What it is | Price | Models |
|-------------|------------|-------|--------|
| **Cursor** | AI IDE (replaces VS Code) | From $20/month | Claude, GPT, and Cursor models |
| **GitHub Copilot** (Agent mode) | VS Code extension | From $10/month | Claude, GPT |
| **Cline / Roo Code** | Open-source VS Code extension | Free + API key | Any, including Claude, GPT, and Gemini |
| **Aider** | Open-source CLI tool | Free + API key | Any |

> **Model requirements:** The exocortex needs a model that can follow multistep protocols, work with 5–10 files at a time, and edit reliably. Recommended models: **Claude Opus/Sonnet**, **GPT-4o/o1**, and **Gemini 2.5 Pro**. Less capable models such as Qwen, Llama, and Mistral may lose context or skip protocol steps. They can work for routine coding but are unreliable for managing the exocortex.

**Does it work on Windows?**
Partly. Some commands work in Git Bash (included in [Git for Windows](https://git-scm.com/download/win)), but `session-guard.sh` and sessions require WSL2. See [§ 0.0 “Windows: Git Bash and WSL2”](#00-windows-git-bash-and-wsl2). The full setup and update process on Windows remains untested.

**Can I work without the Strategist?**
Yes. The Strategist automates morning plans and reviews. Claude Code, `CLAUDE.md`, and `memory/` work without it. You plan manually.

**What is a Pack?**
A Pack is a domain knowledge base. Create one after you accumulate enough captures. Start by working with `captures.md` through the Extractor.

**How do I check MCP?**
Enter `/mcp` in Claude Code. The servers should show Connected. Ask, “Find documents about principles.” If that does not work, run `bash IWE/setup.sh --validate` to see what failed. See step 1.3b.

**Is my data safe?**
DS-strategy is a private repository. `MEMORY.md` is a local file. IWE does not publish anything without your knowledge. For details on what goes to external servers such as the Claude API, WakaTime, and GitHub, see [Security and privacy](#security-and-privacy).

**How do I uninstall IWE?**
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

# Remove local repositories (optional)
rm -rf ~/IWE/IWE
rm -rf ~/IWE/DS-strategy
```

## Next steps

| When | What | How |
|------|------|-----|
| After the first week | Run a strategy session (Monday) | Claude suggests it |
| After two weeks | Create your first Pack (personal knowledge base) | Run `claude` and ask, “Help me create my first Pack” |
| As your use grows | Set up the Extractor (automatic knowledge extraction) | See [roles/extractor/README.md](../roles/extractor/README.md) |
| If needed | Set up the Synchronizer (Telegram notifications) | See [roles/synchronizer/README.md](../roles/synchronizer/README.md) |

## Additional resources

**In this repository:**

| Document | What it covers |
|----------|----------------|
| [LEARNING-PATH.md](LEARNING-PATH.md) | The full IWE learning path: principles, protocols, agents, Packs, and state of the art |
| [IWE-HELP.md](IWE-HELP.md) | Quick reference (FAQ and glossary) with the same information the bot provides |
| [principles-vs-skills.md](principles-vs-skills.md) | Why skills alone are not enough: principles and the generative hierarchy |

**In the Pack (through Aisystant MCP `knowledge_search`):**

| Entity | What it covers |
|--------|----------------|
| `DP.IWE.001` | What IWE is and why it matters; five architecture views (systems, descriptions, roles, methods, and work products); tiers and perimeters |
| `DP.IWE.002` | IWE Template &amp; Setup: prerequisites, costs, roles, Work Rhythm (ORZ), FAQ, and security |
| `DP.EXOCORTEX.001` | Modular Exocortex: three layers, template sync, and standard and personal components |
| `DP.ARCH.002` | Tiers T0–T4, TM1–TM3, TA1–TA4, and TD1: what is available at each level |
| `DP.ROLE.001` | The complete registry of AI roles (21 roles) |

> **Need help?** Ask the platform Telegram bot (Phase 3). It searches the platform knowledge base (Pack).
> **Technical problem?** Open an issue: [github.com/aisystant/IWE/issues](https://github.com/iwesys/IWE/issues)

