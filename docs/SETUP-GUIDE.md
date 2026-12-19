# Installing IWE: A Step-by-Step Guide

> This guide takes you from a clean computer to a working IWE setup in 30–60 minutes.
> It applies to macOS and Linux. On Windows, some commands work in Git Bash, but sessions require WSL2. See the limitations below.
> Not sure what to change for your platform? → **[PORTABILITY.md](PORTABILITY.md)**
>
> **Source of truth:** `DP.IWE.002` (Pack). If this file and the Pack disagree, the Pack takes precedence.
> Via Aisystant MCP: `knowledge_search("IWE template installation")`.
>
> **Need the short version?** → [QUICK-START.md](QUICK-START.md) (15 minutes if Git, Node.js, and the CLI are already installed). This guide covers the full installation from scratch.

## Where you are and where you are going

The platform grants access by tier (`DP.ARCH.002`), from T0 (no account) to T4 (Creation, IWE). If you already use the bot, you are at T1–T3. This guide takes you to **T4**, where you get a personal workspace with AI agents.

| Tier | What you get | How to get there |
|-----|---------|-------------|
| **T1: Start** | @aist_me_bot: knowledge base search and marathons | `/start` in Telegram |
| **T2: Learning** | + Programs, guides, and schedule | Subscribe to a program |
| **T3: Personalization** | + Personalized answers and a Digital Twin | `/twin` in the bot |
| **T4: Creation (IWE)** | + Claude Code, Strategist, Git, and your own knowledge bases | **This guide** |

> You keep everything you build up at T1–T3: your Digital Twin, profile, and progress. T4 adds capabilities without replacing the existing ones.

## What you get

- **Claude Code** — an AI assistant that knows your goals, tasks, and methodology. It retains context between sessions
- **Strategist** (AI agent) — prepares a day plan every morning and a weekly summary on Sundays
- **Extractor** (AI agent, available later) — extracts knowledge from sessions and adds it to the knowledge base
- **Synchronizer** (available later) — schedules agents and sends Telegram notifications
- **DS-strategy** — your personal strategy hub, a private GitHub repository
- **Personal Guide** — an optional development path based on your goals and context
- **Telegram notes** — send a thought to the bot and it goes into your planning system

### Installation stages

| Stage | What | Time | On first installation |
|------|-----|-------|---------------------|
| **0** | Preparation (Git, Node, Claude Code) | 15–20 min | **Required** |
| **1** | IWE installation | ~5 min | **Required** |
| **2** | First strategy session | ~30 min | **Required** |
| **2a** | Personal Guide | 10–20 min | Can wait |
| **3** | Telegram notes | 5 min | Can wait |
| **4** | WakaTime (time tracking) | 10 min | Can wait |
| **5** | Google Calendar | 10 min | Can wait |
| **6** | Video integration | 5 min | Can wait |
| **7** | Agent Workspace (agent data) | 10 min | When you have more than two agents |

> **Minimum to get started:** Stages 0 → 1 → 2. You can add everything else at any time. Ask Claude to *“set up the calendar”* or *“connect my video recordings.”*
>
> **Kimi as a second agent:** If you want to use Kimi Code alongside Claude in IWE, see [`docs/KIMI-SETUP.md`](KIMI-SETUP.md).

## How to open a terminal

Run all commands in this guide in a **terminal**, an application where you enter text commands.

**macOS:**
- Press `Cmd + Space` (Spotlight) → type `Terminal` → press Enter
- Or: Finder → Applications → Utilities → Terminal

**Windows:**
- Install [Git for Windows](https://git-scm.com/download/win) (the default options are fine)
- Open **Git Bash**: Start → type `Git Bash` → press Enter. Sessions require WSL2. For details, see [§ 0.0 “Windows: Git Bash and WSL2”](#00-windows-git-bash-and-wsl2)

**Linux:**
- `Ctrl + Alt + T` (on most distributions)

> The terminal shows a line such as `username@computer:~$`. This is the command prompt. Type a command and press Enter.

## Stage 0: Preparation (15–20 min)

If you already have Git, Node.js, GitHub CLI, and Claude Code CLI, go to [Stage 1](#stage-1-install-iwe-5-min).

> **⚠ Network restrictions (Russia and similar regions).** Some downloads below (GitHub, npm, Homebrew) may not be directly accessible. Common options include a VPN, a system proxy, or `torify <command>` for a single command, such as `torify curl ...` or `torify git clone ...`. For `npm` and `brew`, `torify` is not always enough. You often need to configure the package manager’s proxy or registry separately. If a step fails, check for network restrictions before troubleshooting the error.

### 0.0 Windows: Git Bash and WSL2

Git Bash works for some preparation commands and scripts. In native Git Bash, `session-guard.sh` stops before opening a session because its Unix `fcntl` lock is unavailable. To work with sessions, run IWE inside **WSL2**. No end-to-end test has verified a full Windows installation and update yet.

> **Commits in Git Bash.** If the `session-open-gate.sh` hook blocks commits, a person can temporarily disable the check with `session_open_gate_skip_until: YYYY-MM-DD` in `params.yaml` (up to 30 days ahead; see `params.yaml.example` and `docs/PLATFORM-COMPAT.md`). A person sets this key, not an agent. An agent with write access can extend it, so periodically check `params.yaml` and `.iwe-runtime/session-open-gate-skip.log`.

1. **Git for Windows** — download it from [git-scm.com](https://git-scm.com/download/win) and install it. The default options are fine. It includes **Git Bash** for some preparation commands.
2. **Native Git Bash for individual commands:** Set up the Windows tools as described below. For sessions, skip these installers and complete Stages 0 and 1 inside the WSL2 Linux terminal. This includes installing Node.js, GitHub CLI, and Claude Code CLI, and running `setup.sh`.
   - Node.js — use the LTS installer from [nodejs.org](https://nodejs.org/).
   - GitHub CLI — use the installer from [cli.github.com](https://cli.github.com/) or run `winget install --id GitHub.cli` from a regular PowerShell window to install it system-wide.
   - Claude Code CLI — use `npm install -g @anthropic-ai/claude-code`, as on macOS and Linux. Git Bash can run `npm` if Node.js is on PATH.
3. **Automatic Claude Code hooks** call `.sh` files through the system shell. Having `bash` in `PATH` does not replace WSL2 for hooks that call `session-guard.sh`.
4. **Local automation (Strategist and Extractor without human involvement)** — Windows does not have `launchd` or `systemd`. The closest equivalent is Windows Task Scheduler. See the example in [“Automatic wake and sleep prevention”](#automatic-wake-and-sleep-prevention) below. A simpler option is to run tasks in the cloud through GitHub Actions. It works regardless of your OS and does not require your computer to stay on.
5. **For sessions, install WSL2** (`wsl --install` in PowerShell as administrator) and follow the installation steps inside the WSL2 Linux terminal. This path has not yet passed an end-to-end test on Windows.

> **Test coverage.** CI on `windows-latest` tests the Strategist lock in Git Bash (#1030) and checks that `session-guard.sh` stops early without writing to canonical state (#1032). It does not yet test full installation and updates through Git Bash or the end-to-end WSL2 path.

### 0.1 Homebrew (macOS only)

Homebrew is a package manager for macOS. It lets you install the other tools with one command each. Skip this step if you already have it.

In the terminal:
```bash
# Check whether Homebrew is installed
brew --version

# Install if missing
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

After installation, Homebrew may ask you to run a command to set PATH. Copy and run it.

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
node --version    # Must be v18+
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
# Check
gh --version

# Install
# macOS:
brew install gh
# Linux:
# https://cli.github.com/ — installation instructions
```

Sign in to GitHub (one-time setup):
```bash
gh auth login
# Select: GitHub.com → HTTPS → Login with a web browser
# The browser opens → sign in to your GitHub account
```

Check your sign-in status:
```bash
gh auth status
# Expected: ✓ Logged in to github.com as <username>
```

**If you cannot sign in through the browser** (`Login with a web browser`), choose `Paste an authentication token` instead. This option does not open a browser. `gh` waits for you to paste a token:

1. Open `https://github.com/settings/tokens` in your browser.
2. Create a **classic** token with at least the `repo` and `workflow` scopes. Select the separate `Tokens (classic)` tab or link because the page opens on fine-grained tokens by default. The `workflow` scope lets you push changes to `.github/workflows` in the template fork. A classic token is simpler for this setup because the required scopes are clear. Do not restrict the token to specific repositories: `setup.sh` creates new ones.
3. Copy the token and paste it into the terminal when `gh auth login` prompts you.
4. Check with `gh auth status` as above.

### 0.5 Claude Code CLI

Claude Code is an AI agent that runs in the terminal or in VS Code. It reads files, runs commands, and helps you plan and write code.

It requires an Anthropic subscription. Start with **Claude Pro** ($20/month). If you need higher usage limits, choose **Claude Max** (~$100/month).

In the terminal:
```bash
# Install
npm install -g @anthropic-ai/claude-code

# Check
claude --version
```

On first launch, Claude Code asks you to sign in to your Anthropic account. Follow the terminal instructions.

### 0.5b Cost optimization: Choose a model

Claude Code lets you choose a model for each task. Choose the right model to make the most of your subscription allowance:

| Model | Verification class | When to use it | Cost |
|--------|-------------------|-------------------|-----------|
| **Opus** | open-loop, problem-framing | Architecture, complex code, strategy, changes across multiple systems | High |
| **Sonnet** | closed-loop | Routine tasks, single-file edits, content writing | Medium |
| **Haiku** | trivial | Renaming, updating links, formatting, finding files, cron agents | Low |

To switch models in Claude Code, enter `/model` and select one. Use Haiku for automated tasks such as Strategist and Extractor runs. It uses about 80% less of your allowance than Opus.

> **How it works — two scenarios:**
> - **Use a different model for the whole session:** During Opening, Claude identifies the verification class. If the task is trivial or closed-loop and the current model is more capable than necessary, Claude says: *“I recommend switching to [Haiku/Sonnet] with `/model`. I cannot switch automatically.”* You make the switch yourself.
> - **Handle a separate task within a session:** If a trivial task comes up mid-session, Claude delegates it to a sub-agent on a cheaper model. The main session continues. Delegation only goes down (Opus→Sonnet/Haiku, Sonnet→Haiku). To switch up, use `/model`.
>
> **Tip:** On Claude Pro ($20/month), use Haiku for routine tasks such as morning plans, file searches, and trivial edits. Reserve Opus for architectural decisions and complex code.

### 0.6 VS Code (recommended)

VS Code is a graphical code editor. It puts your repositories, files, terminal, and AI assistant in one window. You can edit repositories from different projects in a single Claude Code session. **Without VS Code**, you can still work in the terminal, but you do not see everything at a glance.

- Download and install: [code.visualstudio.com](https://code.visualstudio.com/)
- Open VS Code → press `Cmd+Shift+X` (macOS) or `Ctrl+Shift+X` (Windows/Linux) → search for “Claude Code” → select Install

If you use Obsidian, open only the separate `DS-strategy` governance
repository as a vault. IWE does not support opening its root (`~/IWE`) as an
Obsidian vault. Large technical Markdown files such as `FPF/FPF-Spec.md` can
freeze the indexer and leave a blank screen. Open the full workspace in
VS Code. Do not link technical repositories into the governance vault with
symbolic links.

## Stage 1: Install IWE (~5 min)

### 1.1 Create a workspace directory

Create **one directory** on your computer for all current and future repositories. Clone every repository into it: `IWE/`, `DS-strategy/`, `PACK-{domain}/`, `DS-{projects}/`, and others. `CLAUDE.md` also goes at the root of this directory. The default is `~/IWE`:

```bash
mkdir -p ~/IWE
cd ~/IWE
```

> **Important:** You can choose any name, but keep all repositories in one place. Claude Code relies on this structure. We recommend `~/IWE`.

### 1.2 Fork the template and run setup

In the terminal:

```bash
# Make sure you are in the workspace directory
cd ~/IWE

# Fork the template to your GitHub account and clone it
gh repo fork iwesys/IWE --clone
cd IWE

# Run setup
bash setup.sh
```

> **Preview without making changes:** `bash setup.sh --dry-run`

The script asks:

| Prompt | What to enter | Example |
|--------|-----------|--------|
| GitHub username | Your GitHub username | `ivan-petrov` |
| Workspace directory | Your workspace directory | Press Enter to use the detected directory |
| Claude CLI path | Path to claude | Press Enter to use the detected path |
| Strategist launch hour (UTC) | Hour when the Strategist runs | `4` (= 7:00 MSK, 8:00 in Almaty) |
| Timezone description | Local time description | `7:00 MSK` |

The script performs six steps:
1. Inserts your details into the files (name, paths, time zone)
2. Installs `CLAUDE.md`, the rules for Claude Code
3. Installs `memory/`, the working memory for Claude Code
4. Configures permissions (`.claude/settings.local.json`) and displays MCP connection instructions
5. Configures automatic Strategist runs (launchd on macOS)
6. Creates `DS-strategy/`, your private strategy repository on GitHub

### 1.2b Fork visibility and personal data

`gh repo fork` creates a **public** fork. GitHub does not let you make a fork of a public repository private. As a result:

- `IWE/` contains platform files (methodology, scripts, examples). Anyone can see what you commit there and push to GitHub;
- personal data stays **outside** that directory. `memory/` points to Claude Code’s memory (`~/.claude/projects/<slug>/memory`) from your workspace directory. `extensions/` and `params.yaml` live in the workspace directory. Your strategy and memory backup live in the separate private `DS-strategy` repository;
- the `memory/` and `extensions/` directories inside the template clone contain platform examples, not your data. Do not customize them in place or push personal context to the fork.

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

What code review shows about private copies (no full run on a private copy yet):

| Part | What happens |
|-------|----------------|
| `update.sh` | Fetches updates from the hard-coded original repository (`UPSTREAM-CONST`), not from your fork or copy. Switching to a copy does not change the update source. One exception: on the release channel, the rollback check runs `git fetch origin <release-commit>` in your clone. If the copy does not have that commit, automatic application with `--yes` stops. An interactive run still works |
| `scripts/fmt-critical-alert.sh` | A copy has no parent repository, so the script checks the copy’s **own** issue list, which is empty. In this case, “0 (✅ clean)” means “nothing to check,” not “no problems.” If the issue tracker is off, the script exits with “cannot check.” Set `IWE_FMT_REPO=iwesys/IWE` as an environment variable or a line in `.exocortex.env` to make the script check the original repository’s issues |
| Connecting the template directory to knowledge search (MCP) | Not tested here |

### 1.3 Check the installation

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

If everything is in place, check the MCP connection (1.3b) and go to Stage 2. You can install additional roles (1.4) later.

### 1.3b Connect MCP servers

MCP (Model Context Protocol) gives Claude Code access to the platform knowledge base and your personal repositories. Through MCP, Claude can see documents, guides, your Digital Twin, and your own Pack repositories: domain knowledge bases that you build over time.

> **Why:** The documentation and Pack entities (`DP.IWE.001`, `DP.ARCH.001`, and others) point to PACK-digital-platform as the source of truth. With MCP, Claude can look up these entities on request and work directly with your personal repositories. Without MCP, you can access the entities only as files on GitHub.

> The steps below apply to Claude Code via `claude.ai`. For other agents, such as Hermes, see Step 6 in `AGENT-VENDOR-SETUP.md`.

**Connect:**

1. Open https://claude.ai/settings/connectors
2. Add the MCP server (Aisystant MCP): `https://mcp.aisystant.com/mcp`
3. Restart Claude Code

**How it works:** Claude Code connects to Aisystant MCP through claude.ai connectors. The server brings together the backends (knowledge and digital-twin) and provides tools such as `knowledge_search`, `knowledge_get_document`, `knowledge_feedback`, and `dt_read_digital_twin`.

#### Check the connection

Open Claude Code in the exocortex directory and enter `/mcp`. The servers should show the status Connected. Then ask:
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
| Opening the URL in a browser shows “Not found” | This is expected. MCP uses POST (JSON-RPC), not GET. Check with `/mcp` in Claude Code |
| Aisystant MCP reports a connection error | Check your internet connection |
| `--validate` reports errors | Follow the prompts. Add missing keys to `.exocortex.env` |

> **Tip:** `setup.sh --validate` checks ALL categories in one run: environment configuration, required files, extensions, and MCP availability.

### 1.3c Connect your repositories to personal search (optional)

Step 1.3b gives Claude access to the platform knowledge base. It does not automatically include your repositories (notes, Packs, and work projects). Connect those separately.

**How to connect:** Ask the agent to “connect my GitHub.” It calls `github_connect` and gives you a GitHub sign-in link. If you do not yet have the `aisystant-knowledge` GitHub App installed, the page and the agent give you a second link after you sign in. Follow it to GitHub, select your account and repositories, and select Install. The repositories connect immediately. You do not need to sign in again or configure anything else. The platform indexes only the repositories you explicitly select.

If an organization administrator already installs the app for your organization, you do not need to install it again. After you sign in, the agent shows the organization’s repositories, and you choose which ones to connect. You can add a repository later in the installed app settings on GitHub (Settings → Applications → `aisystant-knowledge` → Configure). It connects automatically within a minute or two.

> **Privacy:** The contents of selected repositories, including private ones, leave your computer and GitHub. The platform stores them on its server as a search index. This lets you search by meaning, not just by keywords. Do not connect a repository unless you are comfortable with this.

Indexing starts automatically after installation. The first pass is usually quick but can take longer for large repositories. After that, each push triggers reindexing without involving your computer.

### 1.4 Install additional roles (later)

Setup.sh installs only the Strategist. Install the Extractor and Synchronizer separately once you are comfortable with the basic cycle:

In the terminal:
```bash
cd ~/IWE/IWE

# Extractor: extract knowledge from sessions and check the inbox every three hours
bash roles/extractor/install.sh
# The inbox check runs headless. Sign in to the subscription separately once:
bash roles/extractor/scripts/connect.sh

# Synchronizer: central scheduler for agent schedules, notifications, and code-scan
bash roles/synchronizer/install.sh
```

> **Recommendation:** Install the Extractor and Synchronizer later, once you are comfortable with the basic Strategist cycle. For details, see [roles/extractor/README.md](../roles/extractor/README.md) and [roles/synchronizer/README.md](../roles/synchronizer/README.md).

> **Important:** If you install the Synchronizer, it replaces the individual Strategist launchd agents with one scheduler. It runs all roles on schedule from one place.

## Something not working?

**The agent occasionally reports `PreToolUse hook did not respond before its timeout`:**
The agent process is short on RAM. This does not indicate a broken template hook (issue [#461](https://github.com/iwesys/IWE/issues/461)). Keep at least 4 GiB of memory available while Claude Code or another agent runs with IWE. Shared servers with multiple users often have less. Check the “Available memory” section for the current level:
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

## Restore on a new device (from an exocortex backup)

If you already have IWE on one device, you **do not need** to initialize memory from scratch on the new one. `day-close.sh --backup` and the `memory-exocortex-sync.sh` hook keep a mirror of your memory in `DS-strategy/exocortex/`. The mirror goes to GitHub with the governance repository. `restore-from-exocortex.sh` restores it.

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
#    --force    — overwrite a non-empty memory/

# 4. Restart Claude Code to use the restored memory
```

The script copies `exocortex/*.md|*.yaml` into auto-memory (`~/.claude/projects/<slug>-IWE/memory/`), copies `exocortex/CLAUDE.md` to `~/IWE/CLAUDE.md`, and links `~/IWE/memory` to auto-memory. It leaves a non-empty `memory/` alone unless you specify `--force`, protecting a working installation from accidental overwrites.

## Stage 2: First strategy session (~30 min)

This is the most important step. Set your goals and create your first plan.

**Option A — VS Code (recommended):**
1. Open VS Code
2. `File → Open Folder` → choose `~/IWE`
3. Open the Claude Code panel: press `Cmd+Shift+P` (macOS) or `Ctrl+Shift+P` (Windows) → type “Claude Code: Open” → press Enter

**Option B — terminal:**
```bash
cd ~/IWE
claude
```

Tell Claude:

> **“Let us run the first strategy session.”**

Claude reads CLAUDE.md and memory/ and walks you through:

1. **Organize what you already have** — Claude groups your projects, notes, and agreements from other chats and reviews them with you. If you have no material of your own, this step is short. If you have a lot, it may take a separate conversation
2. **Set goals** — Who do you want to be in a year? What do you want to learn?
3. **Identify Dissatisfactions** — What gets in the way? Where is the gap between your current and desired state?
4. **Create your first WeekPlan** — Set specific tasks and budgets for the week, starting with existing commitments
5. **Record Work Products in WP-REGISTRY.md and WeekPlan** — Claude adds the Work Products from the session to the registry and the plan

**Result:** Completed `DS-strategy/docs/Strategy.md` and `Dissatisfactions.md`, plus your first `WeekPlan` in `DS-strategy/current/`.

### Personal Guide (up to 60 min, experimental and optional)

IWE does not require this step. Skip it until you need a Personal Guide.
The `/personal-guide-start` command does not ask clarifying questions about
your goal. It first looks for an already connected `DS-personal-guide`
repository. If it cannot find one, it creates an external **private** GitHub
repository named `DS-personal-guide` (`private: true`) in the account you choose.
It does not move an existing public repository or one you do not own, and it
does not change its visibility. The full creation process works only in local
IWE. In the browser, the command stops and asks you to continue on your computer.
Run it only if you consent to this external change.

Before you run it, make sure you have an active Intelligence Engineering
subscription, GitHub connected in Aisystant MCP, and access to the
`create_repository` and `github_status` operations. A separate command,
`/personal-guide-render`, fills in the six files. It also requires
Memory.Derived and the `personal_write` operation. If the server-side renderer
or those operations are unavailable, setup does not finish. GitHub may already
contain a private repository without the six completed files. Do not treat
that repository as a finished Personal Guide.

If the command itself does not appear, check for
`.claude/skills/personal-guide-start/SKILL.md` and restart Claude Code. If the
command appears but the server operations are unavailable, do not retry it
without checking. Restore the GitHub and Aisystant MCP connection and the
renderer first.

## Stage 3: Set up Telegram notes (5 min, optional)

To send thoughts to your planning system directly from Telegram:

1. Find **@aist_me_bot** in Telegram
2. Select `/start`
3. Sign in with your MIM account. Bot notes are available to MIM participants. See https://aisystant.com for eligibility

**How to send notes:**
- Type `.My thought about architecture` (a period followed by text)
- Or forward a message or reply to it with `.`

The note goes into `DS-strategy/inbox/fleeting-notes.md` and waits for your decision. No automatic evening review runs. When you are ready, review the notes in one of three ways: open “Note Review” in the day plan (the short review in Day Open lists notes waiting for a decision); ask in a Claude Code session, “Review my notes using the instructions in `roles/strategist/prompts/note-review.md`” (the agent follows all the steps); or run `bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review` in the terminal (no chat: only `✅proposed` labels and suggestions). The Strategist suggests where each note belongs: task → plan, knowledge → captures, idea → discussion. It removes a note from the inbox and archives it only when you explicitly ask in a live session.

## Stage 4: WakaTime — time tracking (10 min, optional)

WakaTime automatically tracks work time by project, language, and category.

Start Claude Code in VS Code or the terminal and enter:

> **/setup-wakatime**

Claude walks you through the setup:
1. wakatime-cli
2. API key (get it at [wakatime.com/settings/api-key](https://wakatime.com/settings/api-key))
3. Claude Code hooks
4. Desktop App (optional)

After setup, WakaTime data automatically appears in the morning day plan and the weekly report.

> **Privacy:** WakaTime is a SaaS service (wakatime.com, AWS servers in the US). It sends work **metadata** to the server: project names, file names, languages, branches, and activity time. It does **NOT** send file contents. The CLI is open source ([github.com/wakatime/wakatime-cli](https://github.com/wakatime/wakatime-cli)). The Desktop App is closed source and requests Accessibility permission, which lets it see active windows. If the metadata is sensitive, use the self-hosted alternative [Wakapi](https://github.com/muety/wakapi). wakatime-cli supports a custom `api_url` in `~/.wakatime.cfg`.

## Stage 5: Google Calendar — today’s events in Day Open (10 min, optional)

Connect Google Calendar to see today’s events in the morning plan, create events from Claude Code, and prepare for meetings.

### Your own calendars for the Secretary

On a computer with IWE and a browser, create a [Google desktop application client](https://developers.google.com/workspace/calendar/api/quickstart/python#authorize_credentials_for_a_desktop_application), enable the Calendar API for that project, and download the client file. Keep it outside the repository.

Run the setup program and the calendar reader from the same up-to-date version of IWE. Create a separate Python environment or use your existing IWE environment. In the command, specify the path to your client file and one `--calendar` argument for each calendar name you choose. Add `--include-primary` for your primary calendar. You can also use this option on its own.

```bash
python3 -m venv .iwe-runtime/calendar-venv
source .iwe-runtime/calendar-venv/bin/activate
python3 -m pip install 'google-auth-oauthlib>=1.6,<2' 'ruamel.yaml>=0.18,<0.19' pyyaml
bash setup/optional/setup-calendar.sh --choose-calendars \
  --client-secrets /path/to/desktop-client.json \
  --calendar "My meetings" --calendar "Work deadlines"
```

In the browser, sign in to the right Google account and allow the app to read and create calendars. On later runs, the program reuses a calendar if you already own it and the name matches uniquely. If Google lists two matches or someone else owns a calendar with that name, choose a different name.

On every run, specify the full set of calendars IWE can read. The program checks the selected calendars before saving the credentials and the list together. The new credentials and read limit take effect together. If setup stops before saving, the reader continues to use the previous credentials file.

If setup stops, run it again with the same credentials file and sign in to the same Google account. The program remembers the account before it saves credentials and reuses calendars it already created. If Google does not confirm creation, the program checks the list first. If the calendar is missing, check in Google before you repeat the command with `--retry-unconfirmed`. To set up a different account, use separate credentials and configuration files.

If Google stops refreshing access, repeat setup with `--reauthorize` and sign in to the same account.

After setup, confirm that the selected calendars appear in Google. Add a test meeting and ask the Secretary to show it. To test the reader directly, run `bash scripts/server-calendar.sh --json --tz Asia/Nicosia`, substituting your time zone.

Setup saves credentials in `~/.secrets/google-calendar` and updates the calendar list in `.iwe-runtime/day-rhythm-config.yaml`. The list in the credentials file limits what the reader can access. The configuration file can narrow that list. An empty list in the configuration leaves only the calendars confirmed in the credentials file. If another IWE program passes its own configuration file, check that it matches your choices. The reader reports when it cannot find compatible sources.

If you upgrade from an earlier version of the calendar selection tool, rerun setup with the full set of calendars. For a separate test, specify both paths with `--credentials-file` and `--config`. Pass the same credentials file to the reader through `IWE_GOOGLE_CALENDAR_CREDENTIALS_FILE` and the configuration path as the final argument.

### Connect calendar tools to Claude Code

### What you get

- **Day Open** shows today’s events in a table, along with free work slots
- **Create events** — ask Claude Code directly to “schedule a call for Wednesday at 11:00”
- **Prepare for meetings** — Claude pulls in context from related Work Products

### Setup (~1 min)

From the template root, run:

```bash
bash setup/optional/setup-calendar.sh
```

The script:
1. Writes OAuth credentials (IWE Shared App) to `.secrets/`
2. Creates `.mcp.json` with Calendar MCP settings
3. Opens your browser → sign in to your Google account → select “Allow”
4. Prompts you to restart Claude Code and check the connection: **“Show my events for today.”**

> **⚠ Google may show “This app is not verified.”** This is expected. Select “Advanced” → “Go to IWE (unsafe).” Google stops showing this warning once it verifies the app.

### Multiple accounts

You can connect multiple Google accounts (work and personal):

```
Claude, connect another Google Calendar account
```

Each account gets a nickname (`personal`, `work`) so you can refer to it.

### Privacy

The integration uses the Google Calendar API to process calendar data. It stores OAuth tokens locally and sends event contents to the Claude API to generate the day plan. You can hide confidential events (visibility=private).

## Stage 6: Video integration — link recordings to Work Products (5 min, optional)

If you record meetings in Zoom, Telemost, or Google Meet, Claude can scan recording folders and link videos to Work Products.

### What you get

- **Day Open** shows new video recordings and their linked Work Products
- **Strategy session** — a weekly review of all unprocessed videos
- **Transcription** → automatic captures and ideas for posts (optional; requires whisper)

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

3. Check by asking **“Show my video recordings.”** Claude runs `video-scan.sh`

### Where to find recording folders

| App | Typical path (macOS) |
|------------|----------------------|
| Zoom | `~/Documents/Zoom` |
| Yandex Telemost | `~/Documents/Telemost` or `~/Videozapisi Telemost` |
| Google Meet | Recordings in Google Drive (not local) |
| OBS | Set the path in OBS → Settings → Output |

### Link recordings to Work Products

The script links videos to Work Products by file name:
- `WP-73-...mp4` → links to WP-73
- `2026-03-14-...mp4` → links by date (matches against the calendar)
- Other files → the script suggests linking them manually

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

## Stage 7: Agent Workspace — separate storage for agent data (10 min, optional)

### Before you decide

This is a **deliberate choice**, not a required step. Ask yourself two questions:

**1. Do you have autonomous agents?**

If you are new to IWE and use Claude Code only in interactive mode, **you do not need this**. All scheduler reports go into `DS-strategy/current/` and `DS-strategy/archive/`. That is enough.

**2. Do agents generate more than 10 files a week?**

When Scheduler, Scout, Extractor, and other agents run daily, they create dozens of files: scheduler reports, bot QA reports, findings, and draft plans. These automatic commits clutter the Git history of DS-strategy, which should contain only **human decisions** such as plans and approved captures.

### What Agent Workspace gives you

| Without Agent Workspace | With Agent Workspace |
|---------------------|------------------|
| Everything in DS-strategy | Separate storage for machine-generated output |
| Mixed Git history | Clean decision history |
| 1 repository | 2 repositories |
| Simpler to start | Scales as agent output grows |

### Setup

```bash
bash setup/optional/setup-agent-workspace.sh
```

The script creates a private `DS-agent-workspace` GitHub repository with a structure for each agent type. Scheduler scripts such as `daily-report.sh` automatically start writing there when they detect `DS-agent-workspace/.git`.

### When to set it up

**Recommended path:**
1. Start without Agent Workspace (Stages 0–2)
2. Set up Scheduler (launchd). Reports go to DS-strategy
3. When you get more than five automatic commits per day, create Agent Workspace

## Automatic wake and sleep prevention

Agents run on a schedule. If your laptop is asleep, tasks wait for it to wake. Set an automatic wake time so your plan is ready before you get up.

**macOS:**

```bash
# Wake at 3:55 every day (five minutes before the Strategist)
sudo pmset repeat wakeorpoweron MTWRFSU 03:55:00

# IMPORTANT: When the laptop is plugged in, Optimized Battery Charging can
# switch it to the battery power profile. The Mac can then sleep even with
# the cable connected. Solution:
sudo pmset -b sleep 0      # Prevent sleep on the battery power profile
sudo pmset -b standby 0    # Prevent deep standby

# Check: pmset -g custom (sleep=0 in both profiles)
# Cancel scheduled wake: sudo pmset repeat cancel
# Restore sleep: sudo pmset -b sleep 1 && sudo pmset -b standby 1
```

> **How it works:** The Mac wakes at 3:55, the scheduler starts at 4:00, and the plan is ready by about 4:20. The scripts automatically keep the Mac awake with `caffeinate -diu`, including on the battery power profile.
>
> **Charge Limit (recommended):** Instead of Optimized Battery Charging, set a fixed limit (System Settings → Battery → Charge Limit → 80%). This protects the battery without unpredictable power profile changes.

**Linux:**

```bash
# Wake with rtcwake (one-time, usually from cron)
sudo rtcwake -m no -t $(date -d "tomorrow 03:55" +%s)

# Or use a systemd timer (recurring schedule)
# /etc/systemd/system/exocortex-wake.timer
# [Timer]
# OnCalendar=*-*-* 03:55:00
# WakeSystem=true
# Persistent=true

# Prevent sleep (the scripts do this automatically with systemd-inhibit)
# Manual check: systemd-inhibit --list
```

**Windows (WSL):**

```powershell
# Wake through Task Scheduler
schtasks /create /tn "ExocortexWake" /tr "wsl ~/IWE/scripts/scheduler.sh dispatch" /sc daily /st 04:00
# Prevent sleep: powercfg /change standby-timeout-ac 0
```

> **General rule:** `strategist.sh` and `scheduler.sh` automatically prevent sleep while they run (macOS: `caffeinate -diu`, Linux: `systemd-inhibit`). On laptops, you only need to configure **wake** and **OS-level sleep prevention**.

## What happens next (automatically)

After setup, the system runs on its own:

| Time | Agent | What happens | Where to find the result |
|-------|-------|---------------|---------------|
| **Morning (Tue–Sun)** | Strategist | Collects yesterday’s commits and creates a day plan | `DS-strategy/current/DayPlan YYYY-MM-DD.md` |
| **Morning (Mon)** | Strategist | Drafts the weekly plan and prepares the session agenda | `DS-strategy/current/WeekPlan W{N}.md` |
| **Every three hours** | Extractor* | Checks the inbox (notes, captures) and suggests knowledge to add to a Pack | `DS-strategy/inbox/extraction-reports/` |
| **Night (00:00)** | Synchronizer* | Code-scan reviews changes in downstream repositories | `DS-strategy/current/CodeScan YYYY-MM-DD.md` |
| **Night (Sun→Mon)** | Strategist | Week Review summarizes the week | `DS-strategy/current/WeekReport W{N} YYYY-MM-DD.md` |
| **Morning (06:00)** | Synchronizer* | Daily report summarizes overnight tasks | `DS-agent-workspace/scheduler/reports/` (or `DS-strategy/current/` without Agent Workspace) |

> *The Extractor and Synchronizer run only if you install them (Stage 1.4).*

Telegram note review does not run automatically. Start it yourself from the “Note Review” section in the day plan, by asking Claude Code to review your notes in a session, or by running `note-review` in the terminal (see “Run tasks manually” below).

### Run tasks manually (if needed)

In the terminal:
```bash
# Generate a day plan now
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh day-plan

# Strategy session (interactive)
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh strategy-session

# Note review: terminal output contains only labels and suggestions.
# Archive and clear notes only on your request in a Claude Code session.
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review

# Weekly summary
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh week-review

# Extractor: extract knowledge from the current session (use the assembled runtime copy, not the raw file in FMT)
bash "$IWE_RUNTIME/roles/extractor/scripts/extractor.sh" session-close

# Extractor: check the inbox
bash "$IWE_RUNTIME/roles/extractor/scripts/extractor.sh" inbox-check

# Synchronizer: status of all tasks
bash ~/IWE/IWE/roles/synchronizer/scripts/scheduler.sh status
```

## Daily work: Work Rhythm (ORZ)

Each Claude Code session has three stages:

### Opening (automatic)
Give Claude a task. Claude checks whether it is in the weekly plan. If not, it suggests adding it (WP Gate). It states the role, method, and estimate.

### Work
Claude performs the task. At each Work milestone (a subtask, pattern, or decision), it captures knowledge: *“Capture: [what] → [where].”*

### Closing
Say **“close the session”**. Claude commits, pushes, updates memory, and makes a backup.

## Updates

Exocortex template updates include new protocols, improved prompts, skills, scripts, and fixes.

In the terminal:
```bash
cd ~/IWE/IWE
bash update.sh
```

The script downloads the update manifest from GitHub, compares it with your files, shows a preview of additions and changes, and applies the update after you confirm. Self-update: `update.sh` updates itself every time it runs.

**What updates (platform-space):**
CLAUDE.md (§1–7), memory/ (protocols and reference materials), role prompts and scripts, hooks, skills, and setup scripts. If role scripts change, the updater automatically reinstalls their launchd agents.

**What stays intact (user-space):**
- CLAUDE.md — a three-way merge preserves your edits in any section
- extensions/ — your protocol extensions
- params.yaml — your protocol settings
- MEMORY.md — your working memory (Work Products and lessons)
- DS-strategy/ — plans, strategy, and inbox
- .secrets/, .mcp.json — integration keys and configuration
- .claude/settings.local.json — personal permissions
- personal/ — your files


> Preview available updates without applying them: `bash update.sh --check`

## Security and privacy

> Full data policy: [DATA-POLICY.md](DATA-POLICY.md) | Canonical description: [DP.D.035](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/01-domain-contract/DP.D.035-data-policy.md)

IWE runs mostly locally. Here is what you need to know about security.

### What stays local

| Component | Where it lives | Does it go anywhere else? |
|-----------|-------------|------------------------|
| CLAUDE.md, memory/ | Local files | No separate transfer. Claude uses them as context while working |
| DS-strategy | Private GitHub repository | Only to GitHub (private) |
| Launch agents (Strategist and others) | Local bash scripts | No |
| Git repositories | Local and GitHub | Only to GitHub |

### What goes to external servers

| Component | Destination | Data |
|-----------|------|-------------|
| **Claude Code** | Anthropic API (US) | Prompts and file contents included in context. [Privacy Policy](https://www.anthropic.com/privacy) |
| **WakaTime** (optional) | wakatime.com (US) | Metadata: project names, file names, languages, and time. **NOT** file contents |
| **Aisystant MCP** (knowledge base search) | Platform server (mcp.aisystant.com), OpenRouter (query embedding) | Search query text. This mode does not send your file contents. Connecting your repositories uses a separate mode (see §1.3c) |
| **Aisystant MCP** (with your repositories connected, §1.3c) | Platform server (mcp.aisystant.com), OpenRouter (content embedding) | Contents of connected repositories, including private ones. The platform uses them to build your personal search index |
| **GitHub** | github.com (US) | Repository contents |

### Mac security recommendations

Before you start:

1. **Firewall** — make sure it is on: `System Settings → Network → Firewall`
2. **FileVault** — check disk encryption: `System Settings → Privacy & Security → FileVault`
3. **SIP** (System Integrity Protection) — keep it enabled. Check with `csrutil status` in Terminal
4. **.gitignore** — exclude `.env`, `*.key`, `*.pem`, and `credentials.json` in every code repository
5. **Secrets** — keep API keys in `.env` (excluded by Git) or in a password manager, **never** in code

### What to avoid installing

- Browsers from jurisdictions that compel access to data (check the privacy policy)
- Closed-source extensions with broad file system access
- Electron apps with unclear telemetry. Check them with `Little Snitch` or `LuLu` (an open-source firewall)

### Self-hosted alternatives

If you work with sensitive data, consider:

| SaaS | Self-hosted alternative |
|------|------------------------|
| WakaTime | [Wakapi](https://github.com/muety/wakapi) — a full alternative that runs on your own server |
| GitHub | [Gitea](https://gitea.io/) or [GitLab Self-Managed](https://about.gitlab.com/install/) |

## Frequently asked questions

**Do I need an Anthropic subscription?**
Yes, Claude Code requires an Anthropic subscription. Start with **Claude Pro** ($20/month). Choose **Claude Max** (~$100/month) if you need it.

**Can I use Qwen, Perplexity, ChatGPT (chat), or other chatbots?**
No. Chatbots and search assistants (Qwen chat, Perplexity, routerai.ru, and standard ChatGPT) **do not work for this setup**. They cannot read or write files on your computer or run terminal commands. The exocortex requires an **agentic AI assistant** that works with the file system, runs commands, and retains context between sessions.

**What are the alternatives to Claude Code?**

| Alternative | What it is | Price | Models |
|---|---|---|---|
| **Cursor** | AI IDE (VS Code replacement) | From $20/month | Claude, GPT, proprietary models |
| **GitHub Copilot** (Agent mode) | VS Code extension | From $10/month | Claude, GPT |
| **Cline / Roo Code** | VS Code extension (open source) | Free + API key | Any (Claude, GPT, Gemini) |
| **Aider** | CLI tool (open source) | Free + API key | Any |

> **Model choice matters:** The exocortex requires a model that can follow multistep protocols, work with 5–10 files at once, and edit reliably. Recommended models: **Claude Opus/Sonnet**, **GPT-4o/o1**, and **Gemini 2.5 Pro**. Less capable models (Qwen, Llama, Mistral) may lose context or skip protocol steps. They work for ordinary coding but do not reliably manage the exocortex.

**Does it work on Windows?**
Partly. Some commands work in Git Bash (from [Git for Windows](https://git-scm.com/download/win)), but `session-guard.sh` and sessions require WSL2. See [§ 0.0 “Windows: Git Bash and WSL2”](#00-windows-git-bash-and-wsl2). No test has verified the full Windows installation and update process yet.

**Can I work without the Strategist?**
Yes. The Strategist automates morning plans and reviews. Claude Code + CLAUDE.md + memory/ still work without it. You plan manually.

**What is a Pack?**
A Pack is a domain knowledge base. Create one later, once you have enough captures. Start by working with `captures.md` through the Extractor.

**How do I check MCP?**
Use `/mcp` in Claude Code. The servers should show Connected. Ask “Find documents about principles.” If it does not work, run `bash IWE/setup.sh --validate` to see what failed. See step 1.3b for details.

**Is my data safe?**
DS-strategy is a private repository. MEMORY.md is a local file. IWE does not publish anything without your knowledge. See [Security and privacy](#security-and-privacy) for details on what goes to external servers such as the Claude API, WakaTime, and GitHub.

**How do I uninstall it?**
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

# Remove repositories (optional)
rm -rf ~/IWE/IWE
rm -rf ~/IWE/DS-strategy
```

## Next steps

| When | What | How |
|-------|-----|-----|
| After the first week | Run a strategy session (Mon) | Claude suggests it |
| After two weeks | Create your first Pack (personal knowledge base) | `claude` → “Help me create my first Pack” |
| As your work grows | Set up the Extractor (automatic knowledge extraction) | See [roles/extractor/README.md](../roles/extractor/README.md) |
| If you want | Set up the Synchronizer (Telegram notifications) | See [roles/synchronizer/README.md](../roles/synchronizer/README.md) |

## Additional resources

**In this repository:**

| Document | What it covers |
|----------|-------------|
| [LEARNING-PATH.md](LEARNING-PATH.md) | Full IWE learning path: principles, protocols, agents, Pack, SOTA |
| [IWE-HELP.md](IWE-HELP.md) | Quick reference (FAQ and glossary), with the same information as the bot |
| [principles-vs-skills.md](principles-vs-skills.md) | Why skills are not enough: principles and the generative hierarchy |

**In the Pack (via Aisystant MCP `knowledge_search`):**

| Entity | What it covers |
|----------|-------------|
| `DP.IWE.001` | What IWE is, why it exists, its five architectural views (systems, descriptions, roles, methods, Work Products), tiers, and perimeters |
| `DP.IWE.002` | Template and installation: prerequisites, cost, roles, Work Rhythm (ORZ), FAQ, and security |
| `DP.EXOCORTEX.001` | Modular Exocortex: three layers, template-sync, and standard/personal |
| `DP.ARCH.002` | Tiers T0–T4 + TM1–TM3 + TA1–TA4 + TD1: what each tier offers |
| `DP.ROLE.001` | Full AI role registry (21 roles) |

> **Need help?** Ask @aist_me_bot. It searches the platform knowledge base (Pack).
> **Technical problem?** Open an issue: [github.com/aisystant/IWE/issues](https://github.com/iwesys/IWE/issues)

