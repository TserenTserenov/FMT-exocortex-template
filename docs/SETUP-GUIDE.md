# IWE Installation: A Step-by-Step Guide

> This guide takes you from a clean computer to a working IWE setup in 30–60 minutes.
> It covers macOS and Linux. On Windows, some commands work in Git Bash, but sessions require WSL2. See the limitations below.
> Not sure what to change for your platform? → **[PORTABILITY.md](PORTABILITY.md)**
>
> **Source of truth:** `DP.IWE.002` (Pack). If this file and the Pack disagree, follow the Pack.
> Via Aisystant MCP: `knowledge_search("IWE template installation")`.
>
> **Need the short version?** → [QUICK-START.md](QUICK-START.md) (15 minutes if Git, Node.js, and the CLI are already installed). This guide covers a full installation from scratch.

## Where You Are and Where You Are Going

The Platform provides access by tier (`DP.ARCH.002`), from T0 (no account) to T4 (Creation, IWE). If you already use the bot, you are at T1–T3. This guide takes you to **T4**, where you get a personal workspace with AI agents.

| Tier | What you get | How to get there |
|-----|---------|-------------|
| **T1: Start** | @aist_me_bot: knowledge base search and marathons | `/start` in Telegram |
| **T2: Learning** | + Programs, guides, and schedules | Subscribe to a program |
| **T3: Personalization** | + Personalized answers and a Digital Twin | `/twin` in the bot |
| **T4: Creation (IWE)** | + Claude Code, Strategist, Git, and your own knowledge bases | **This guide** |

> You keep everything you build up at T1–T3: your Digital Twin, Profile, and Progress. T4 adds capabilities without replacing the ones you already have.

## What You Get

- **Claude Code** — an AI assistant that knows your goals, tasks, and methodology. It keeps context between sessions
- **Strategist** (AI agent) — prepares a daily plan each morning and a weekly summary on Sundays
- **Extractor** (AI agent, optional later) — extracts Knowledge from sessions into the knowledge base
- **Synchronizer** (optional later) — schedules agents and sends Telegram notifications
- **DS-strategy** — your personal strategy hub, in a private GitHub repository
- **Personal Guide** — an optional development path built from your goals and context
- **Telegram notes** — send a thought to the bot and it goes into your planning system

### Stage Map

| Stage | What | Time | First installation |
|------|-----|-------|---------------------|
| **0** | Preparation (Git, Node, Claude Code) | 15–20 min | **Required** |
| **1** | Install IWE | ~5 min | **Required** |
| **2** | First strategy session | ~30 min | **Required** |
| **2a** | Personal Guide | 10–20 min | Can wait |
| **3** | Telegram notes | 5 min | Can wait |
| **4** | WakaTime (time tracking) | 10 min | Can wait |
| **5** | Google Calendar | 10 min | Can wait |
| **6** | Video Integration | 5 min | Can wait |
| **7** | Agent Workspace (agent data) | 10 min | When you have more than 2 agents |

> **Minimum to get started:** Stages 0 → 1 → 2. Add the rest at any time. Ask Claude *“Set up my calendar”* or *“Connect my video recordings.”*
>
> **Kimi as a second agent:** To use Kimi Code in IWE alongside Claude, see [`docs/KIMI-SETUP.md`](KIMI-SETUP.md).

## How to Open a Terminal

Run all commands in this guide in a **terminal**, a program where you enter text commands.

**macOS:**
- Press `Cmd + Space` (Spotlight) → type `Terminal` → press Enter
- Or: Finder → Applications → Utilities → Terminal

**Windows:**
- Install [Git for Windows](https://git-scm.com/download/win) using the default options
- Open **Git Bash**: Start → type `Git Bash` → press Enter. Sessions require WSL2. See [§ 0.0 “Windows: Git Bash and WSL2”](#00-windows-git-bash-and-wsl2)

**Linux:**
- `Ctrl + Alt + T` (on most distributions)

> The terminal shows a line like `username@computer:~$`. This is the prompt. Type a command and press Enter.

## Stage 0: Preparation (15–20 min)

If you already have Git, Node.js, GitHub CLI, and Claude Code CLI, skip to [Stage 1](#stage-1-install-iwe-5-min).

> **⚠ Network restrictions (Russia and similar regions).** Some downloads below (GitHub, npm, Homebrew) may not be available directly. Common alternatives include a VPN, a system proxy, or `torify <command>` for a single command, such as `torify curl ...` or `torify git clone ...`. For `npm` and `brew`, `torify` may not be enough. These tools often need their own proxy or package registry settings. If a step fails, check for network restrictions before troubleshooting the error.

### 0.0 Windows: Git Bash and WSL2

Git Bash works for some preparation commands and Scripts. In native Git Bash, `session-guard.sh` stops before Opening because the Unix `fcntl` lock is unavailable. Run IWE inside **WSL2** to work with sessions. Full installation and updates on Windows do not yet have end-to-end test coverage.

> **Commits in Git Bash.** If the `session-open-gate.sh` Hook blocks commits, a person can temporarily skip the check by setting `session_open_gate_skip_until: YYYY-MM-DD` in `params.yaml` (up to 30 days ahead; see `params.yaml.example` and `docs/PLATFORM-COMPAT.md`). A person sets the key, not an agent. An agent with write access can extend it, so review `params.yaml` and `.iwe-runtime/session-open-gate-skip.log` periodically.

1. **Git for Windows** — download it from [git-scm.com](https://git-scm.com/download/win) and install it using the default options. It includes **Git Bash** for individual preparation commands.
2. **Native Git Bash for individual commands:** Set up the Windows tools as shown below. For sessions, skip these installers and complete Stages 0 and 1 inside the WSL2 Linux terminal. This includes installing Node.js, GitHub CLI, and Claude Code CLI and running `setup.sh`.
   - Node.js — use the LTS installer from [nodejs.org](https://nodejs.org/).
   - GitHub CLI — use the installer from [cli.github.com](https://cli.github.com/) or run `winget install --id GitHub.cli` from regular PowerShell for a system-wide installation.
   - Claude Code CLI — run `npm install -g @anthropic-ai/claude-code`, the same command as on macOS or Linux. Git Bash can run `npm` if Node.js is on `PATH`.
3. **Automatic Claude Code Hooks** run `.sh` files through the system shell. Having `bash` on `PATH` does not replace WSL2 for Hooks that call `session-guard.sh`.
4. **Local automation (Strategist and Extractor without human input)** — Windows does not have `launchd` or `systemd`. The closest equivalent is Windows Task Scheduler. See the example in [“Automatic Wake and Sleep Prevention”](#automatic-wake-and-sleep-prevention) below. GitHub Actions provides a simpler cloud option with no local tasks. It works independently of your OS, and you do not need to leave your computer on.
5. **For sessions, install WSL2** (`wsl --install` in PowerShell as administrator) and follow the installation steps in the WSL2 Linux terminal. This path does not yet have confirmed end-to-end test coverage on Windows.

> **Test coverage.** CI on `windows-latest` checks the Strategist lock in Git Bash (#1030) and checks that `session-guard.sh` stops early without writing to canonical state (#1032). Full installation and updates in Git Bash and the end-to-end WSL2 path remain untested.

### 0.1 Homebrew (macOS Only)

Homebrew is a package manager for macOS. It lets you install the other tools with one command each. Skip this step if you already have it.

In the terminal:
```bash
# Check whether Homebrew is installed
brew --version

# Install if needed
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

After installation, Homebrew may ask you to run a command to set up `PATH`. Copy and run it.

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

### 0.4 GitHub CLI and Account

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
# Select: GitHub.com → HTTPS → Login with a web browser
# When the browser opens, sign in to your GitHub account
```

Check:
```bash
gh auth status
# Expected: ✓ Logged in to github.com as <username>
```

**If you cannot sign in through the browser** (`Login with a web browser`), choose `Paste an authentication token` instead. This option does not open a browser. `gh` waits for an existing token:

1. Open `https://github.com/settings/tokens` in your browser.
2. Create a **classic** token. Select the separate `Tokens (classic)` tab or link if the page opens on fine-grained tokens. Grant at least `repo` and `workflow` so the Template fork can push `.github/workflows`. A classic token is simpler for this setup because the required permissions are clear. Do not limit it to specific repositories: `setup.sh` creates new ones.
3. Copy the token and paste it into the terminal when `gh auth login` prompts you.
4. Run `gh auth status` as shown above to check.

### 0.5 Claude Code CLI

Claude Code is an AI agent that runs in the terminal or in VS Code. It reads files, runs commands, and helps you plan and write code.

Claude Code requires an Anthropic subscription. Start with **Claude Pro** ($20/month). If you need higher limits, use **Claude Max** (~$100/month).

In the terminal:
```bash
# Install
npm install -g @anthropic-ai/claude-code

# Check
claude --version
```

The first time you run Claude Code, it asks you to sign in to your Anthropic account. Follow the instructions in the terminal.

### 0.5b Cost Optimization: Choose a Model

Claude Code lets you choose a model for each task. Choosing the right model saves subscription usage:

| Model | Verification class | When to use it | Cost |
|--------|-------------------|-------------------|-----------|
| **Opus** | open-loop, problem-framing | Architecture, complex code, strategy, Changes across multiple systems | High |
| **Sonnet** | closed-loop | Routine tasks, single-file edits, content writing | Medium |
| **Haiku** | trivial | Renaming, link updates, Formatting, finding files, cron agents | Low |

To switch models in Claude Code, enter `/model` and choose a model. Use Haiku for automated tasks such as Strategist and Extractor runs. It uses about 80% less of your allowance than Opus.

> **How this works in two scenarios:**
> - **Use a different model for the whole session:** During Opening, Claude identifies the Verification class. If the task is trivial or closed-loop and the current model is more than you need, Claude says: *“I recommend switching to [Haiku/Sonnet] with `/model`. I cannot switch automatically.”* You switch the model yourself.
> - **Delegate a single task within a session:** If a trivial task comes up mid-session, Claude delegates it to a sub-agent on a cheaper model. The main session continues. Delegation only goes to a cheaper model (Opus → Sonnet/Haiku, Sonnet → Haiku). To switch up, use `/model`.
>
> **Tip:** On Claude Pro ($20/month), use Haiku for routine work such as morning plans, file searches, and trivial edits. Save Opus for Architecture decisions and complex code.

### 0.6 VS Code (Recommended)

VS Code is a graphical code editor. You can see your repositories, files, terminal, and AI assistant in one window and edit repositories from different projects in one session. **Without VS Code**, you can still work in the terminal, but you do not get the same visual overview.

- Download and install VS Code: [code.visualstudio.com](https://code.visualstudio.com/)
- Open VS Code → press `Cmd+Shift+X` (macOS) or `Ctrl+Shift+X` (Windows/Linux) → search for “Claude Code” → select Install

If you use Obsidian, open only the `DS-strategy` governance repository as a
vault. The IWE root (`~/IWE`) is not supported as an Obsidian vault. Large
technical Markdown files such as `FPF/FPF-Spec.md` can stall the indexer and
leave a blank screen. Open the full workspace in VS Code. Do not link
technical repositories into the governance vault with symbolic links.

## Stage 1: Install IWE (~5 min)

### 1.1 Create a Workspace Directory

Create **one directory** on your computer for all current and future repositories. Clone all repositories there, including `IWE/`, `DS-strategy/`, `PACK-{domain}/`, and `DS-{projects}/`. `CLAUDE.md` also goes at the root of this directory. The default is `~/IWE`:

```bash
mkdir -p ~/IWE
cd ~/IWE
```

> **Important:** You can use any directory name, but keep all repositories in one place. Claude Code relies on this layout. We recommend `~/IWE`.

### 1.2 Fork the Template and Run Setup

In the terminal:

```bash
# Make sure you are in the workspace directory
cd ~/IWE

# Fork the Template to your GitHub account and clone it
gh repo fork iwesys/IWE --clone
cd IWE

# Run setup
bash setup.sh
```

> **Preview without running setup:** `bash setup.sh --dry-run`

The Script prompts you for:

| Prompt | What to enter | Example |
|--------|-----------|--------|
| GitHub username | Your GitHub username | `ivan-petrov` |
| Workspace directory | Your workspace directory | Press Enter to use the detected directory |
| Claude CLI path | Path to `claude` | Press Enter to use the detected path |
| Strategist launch hour (UTC) | The hour when the Strategist starts | `4` (= 7:00 MSK, 8:00 in Almaty) |
| Timezone description | A time label | `7:00 MSK` |

The Script performs six steps:
1. Fills in your details in the files: name, paths, and time zone
2. Installs `CLAUDE.md`, the rules for Claude Code
3. Installs `memory/`, the working Memory for Claude Code
4. Configures permissions (`.claude/settings.local.json`) and displays MCP connection instructions
5. Sets up automatic Strategist runs (`launchd` on macOS)
6. Creates `DS-strategy/`, your private strategy repository on GitHub

### 1.2b Fork Visibility and Personal Data

`gh repo fork` creates a **public** fork. GitHub does not let you make a fork of a public repository private. Keep the following in mind:

- `IWE/` contains Platform files: methodology, Scripts, and samples. Anyone can see what you commit and push from this directory;
- keep personal data **outside** this directory. `memory/` lives in Claude Code Memory (`~/.claude/projects/<slug>/memory`), and the workspace directory links to it. `extensions/` and `params.yaml` live in the workspace directory. Your strategy and Memory Backup live in the separate private `DS-strategy` repository;
- the `memory/` and `extensions/` directories inside the Template clone contain Platform samples, not your personal data. Do not personalize them or push personal context to the fork.

**Need a private Template repository?** It cannot be a fork. Make a private copy and keep the original as `upstream`:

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

What the code shows about private copies (no full test run on a private copy):

| Part | What happens |
|-------|----------------|
| `update.sh` | Fetches updates from the hard-coded original address (`UPSTREAM-CONST`), not from your fork or copy. Switching to a copy does not change the update source. One exception: the rollback check in the release channel runs `git fetch origin <release commit>` in your clone. If the copy lacks that commit, automatic application with `--yes` stops. An interactive run still works |
| `scripts/fmt-critical-alert.sh` | The copy has no parent, so the Script checks **its own** issue list, which is empty. In this case, “0 (✅ clean)” means “nothing to check,” not “no problems.” If the issue tracker is off, the Script exits with “cannot check.” Set `IWE_FMT_REPO=iwesys/IWE` as an environment variable or a line in `.exocortex.env` to check issues in the original repository |
| Connecting the Template directory to knowledge search (MCP) | Not tested here |

### 1.3 Check the Installation

In the terminal:
```bash
# This file should exist
ls ~/IWE/CLAUDE.md

# There should be at least 10 Memory files
ls ~/.claude/projects/*/memory/

# The strategy hub should exist
ls ~/IWE/DS-strategy/

# The Strategist should be scheduled (macOS)
launchctl list | grep strategist
```

If every check passes, check the MCP connection (1.3b) and continue to Stage 2. You can install the additional Roles (1.4) later.

### 1.3b Connect MCP Servers

MCP (Model Context Protocol) gives Claude Code access to the Platform knowledge base and your personal repositories. Through MCP, Claude can see documents, guides, your Digital Twin, and your own Pack repositories: domain knowledge bases you build over time.

> **Why:** Documentation and Pack entities such as DP.IWE.001 and DP.ARCH.001 refer to PACK-digital-platform as the source of truth. With MCP, Claude can find these entities on request and work directly with your personal repositories. Without MCP, these entities are available only as files on GitHub.

> The steps below apply to Claude Code through `claude.ai`. For other agents, such as Hermes, see Step 6 in `AGENT-VENDOR-SETUP.md`.

**Connect:**

1. Open https://claude.ai/settings/connectors
2. Add the Aisystant MCP server: `https://mcp.aisystant.com/mcp`
3. Restart Claude Code

**How it works:** Claude Code connects to Aisystant MCP through claude.ai connectors. The server brings together the knowledge and Digital Twin backends and provides tools such as `knowledge_search`, `knowledge_get_document`, `knowledge_feedback`, and `dt_read_digital_twin`.

#### Check the Connection

Open Claude Code in the Exocortex directory and enter `/mcp`. The servers should show as Connected. Then ask:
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
| The URL shows “Not found” in a browser | This is expected. MCP uses POST (JSON-RPC), not GET. Check with `/mcp` in Claude Code |
| Aisystant MCP shows a connection error | Check your internet connection |
| `--validate` shows errors | Follow the prompts. Add missing keys to `.exocortex.env` |

> **Tip:** `setup.sh --validate` checks all categories at once: environment Configuration, required files, extensions, and MCP availability.

### 1.3c Connect Your Repositories to Personal Search (Optional)

Step 1.3b gives Claude access to the Platform knowledge base. Search does not include your own repositories (notes, Packs, and work projects) until you connect them separately.

**How to connect:** Tell the agent “Connect my GitHub.” It calls `github_connect` and gives you a GitHub sign-in link. If you do not have the `aisystant-knowledge` GitHub App, the page and the agent give you a second link after sign-in. Follow it to GitHub, choose your account and repositories, and select Install. The selected repositories connect immediately. You do not need to sign in again or configure anything else. The Platform indexes only what you explicitly select.

If your organization administrator already installs the app for the organization, you do not need to install it again. After you sign in, the agent shows the organization repositories, and you choose which ones to connect. To add a repository later, open the installed app settings on GitHub (Settings → Applications → `aisystant-knowledge` → Configure). The repository connects automatically within a minute or two.

> **Privacy:** The contents of selected repositories, including private ones, leave your computer and GitHub. The Platform stores them on its server as a search index. This allows search by meaning, not just by keyword. Do not connect a repository unless you agree to this.

Indexing starts automatically after installation. The first pass is usually quick but can take longer for large repositories. After that, each push triggers reindexing without using your local computer.

### 1.4 Install Additional Roles (Later)

`setup.sh` installs only the Strategist. Install the Extractor and Synchronizer separately once you know the basic cycle:

In the terminal:
```bash
cd ~/IWE/IWE

# Extractor: extract Knowledge from sessions and check the inbox every 3 hours
bash roles/extractor/install.sh
# The inbox check runs headless and requires a separate one-time subscription sign-in:
bash roles/extractor/scripts/connect.sh

# Synchronizer: central scheduler for agent schedules, notifications, and code scans
bash roles/synchronizer/install.sh
```

> **Recommendation:** Install the Extractor and Synchronizer after you learn the basic cycle with the Strategist. See [roles/extractor/README.md](../roles/extractor/README.md) and [roles/synchronizer/README.md](../roles/synchronizer/README.md).

> **Important:** Installing the Synchronizer replaces the Strategist’s separate `launchd` agents with a single scheduler. All Roles then run on a schedule from one place.

## Something Not Working?

**The agent periodically reports `PreToolUse hook did not respond before its timeout`:**
The agent process is low on RAM. This does not indicate a fault in the Template Hooks (issue [#461](https://github.com/iwesys/IWE/issues/461)). Keep at least 4 GiB of memory available while running Claude Code or another agent with IWE. Shared servers with multiple users often run short. Check the “Available memory” section:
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

## Restore on a New Device (from an Exocortex Backup)

If IWE already runs on another device, do **not** initialize Memory from scratch. `day-close.sh --backup` and the `memory-exocortex-sync.sh` Hook keep a Memory mirror in `DS-strategy/exocortex/`. The mirror goes to GitHub with the governance repository. `restore-from-exocortex.sh` restores it.

**Steps on the new device:**

```bash
# 1. Complete Stage 0 as usual (binaries, gh auth, Claude CLI)
# 2. Create the workspace and clone the Template and governance repository (which contains exocortex/)
mkdir -p ~/IWE && cd ~/IWE
gh repo fork iwesys/IWE --clone
git clone https://github.com/<your-username>/DS-strategy.git

# 3. Restore Memory from the Backup instead of initializing from scratch
bash ~/IWE/IWE/scripts/restore-from-exocortex.sh ~/IWE/DS-strategy
#    --dry-run  — preview without making changes
#    --force    — overwrite a nonempty memory/

# 4. Restart Claude Code to use the restored Memory
```

The Script copies `exocortex/*.md|*.yaml` to auto-memory (`~/.claude/projects/<slug>-IWE/memory/`) and `exocortex/CLAUDE.md` to `~/IWE/CLAUDE.md`. It also creates the `~/IWE/memory → auto-memory` symlink. To avoid accidentally overwriting a working installation, it leaves a nonempty `memory/` alone unless you pass `--force`.

## Stage 2: First Strategy Session (~30 min)

This is the most important step: set your goals and make your first plan.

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

> **“Let us run the first strategy session.”**

Claude reads `CLAUDE.md` and `memory/` and guides you through:

1. **Organize existing material** — Claude groups your projects, notes, and commitments from other chats and checks the grouping with you. This step is short if you have no material. A large amount of material may call for a separate conversation
2. **Set goals** — Who do you want to be in a year? What do you want to learn?
3. **Identify Dissatisfactions** — What holds you back? Where is the gap between your current and desired state?
4. **Draft the first WeekPlan** — Set specific tasks and budgets for the week, starting with existing commitments
5. **Record Work Products in WP-REGISTRY.md and WeekPlan** — Work Products from the session appear in the Registry and plan

**Result:** A completed `DS-strategy/docs/Strategy.md`, `Dissatisfactions.md`, and your first `WeekPlan` in `DS-strategy/current/`.

### Personal Guide (Up to 60 min, Experimental and Optional)

IWE works without this step. Skip it until you need a Personal Guide.
`/personal-guide-start` does not ask clarifying questions about your goal. It
first asks for permission to access storage and looks for an existing
repository, whether connected or not (`DS-personal-development`,
`DS-personal-guide`, or `personal-guide`). It does not create a duplicate. If
it confirms that none exists, it creates an external **private** GitHub
repository called `DS-personal-guide` (`private: true`) in the account you
choose. If you do not need server-side generation yet, it creates
`DS-personal-development` instead. The command does not move an existing
public repository or a repository that belongs to someone else, and it does
not change its visibility. The full creation flow works only in local IWE.
In a browser, the command stops and asks you to continue on your computer.
Run it only if you agree to this external effect.

Before running it, make sure you have an active Intelligence Engineering
subscription, GitHub connected in Aisystant MCP, and access to
`create_repository` and `github_status`. A separate command,
`/personal-guide-render`, fills in the six files. It also requires
Memory.Derived and the `personal_write` Operation. If the server-side renderer
or these Operations are unavailable, setup does not finish. A private GitHub
repository may already exist without the six completed files. Do not treat
this as a finished Personal Guide.

If the command does not appear, check for
`.claude/skills/personal-guide-start/SKILL.md` and restart Claude Code. If
the command appears but the server Operations are unavailable, do not rerun
it without checking. Restore the GitHub and Aisystant MCP connections and
the renderer first.

## Stage 3: Set Up Telegram Notes (5 min, Optional)

To send thoughts to the planning system directly from Telegram:

1. Find **@aist_me_bot** in Telegram
2. Select `/start`
3. Sign in with your MIM account. Telegram notes are available to MIM participants (see https://aisystant.com for terms)

**How to send notes:**
- Type `.My thought about architecture` (a period followed by text)
- Or forward or reply to any message with `.`

The note goes to `DS-strategy/inbox/fleeting-notes.md` and waits for your decision. Notes do not get reviewed automatically in the evening. When you are ready, choose one of three ways to review them: open the “Note Review” section of the daily plan (the short review in Day Open lists the notes awaiting a decision); ask Claude Code “Review my notes using `roles/strategist/prompts/note-review.md`” in a session (the agent follows all the steps); or run `bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review` in the terminal (no chat, only `✅proposed` labels and suggestions). The Strategist suggests where each note belongs: task → plan, Knowledge → captures, idea → discussion. It can remove a note from the inbox and archive it only when you tell it to in a live session.

## Stage 4: WakaTime — Time Tracking (10 min, Optional)

WakaTime automatically tracks work time by project, language, and category.

Start Claude Code in VS Code or the terminal and enter:

> **/setup-wakatime**

Claude guides you through setting up:
1. wakatime-cli
2. An API key (get one at [wakatime.com/settings/api-key](https://wakatime.com/settings/api-key))
3. Hooks for Claude Code
4. Desktop App (optional)

After setup, the morning plan and weekly report automatically include WakaTime data.

> **Privacy:** WakaTime is a SaaS Service (wakatime.com, AWS servers in the US). It sends work **metadata** to the server: project names, file names, languages, branches, and activity time. It does **not** send file contents. The CLI is open source ([github.com/wakatime/wakatime-cli](https://github.com/wakatime/wakatime-cli)). The Desktop App is closed source and requests Accessibility permission, which lets it see active windows. If the metadata is sensitive, use the self-hosted alternative [Wakapi](https://github.com/muety/wakapi). `wakatime-cli` supports a custom `api_url` in `~/.wakatime.cfg`.

## Stage 5: Google Calendar — Daily Events in Day Open (10 min, Optional)

Connect Google Calendar to see the day’s events in your morning plan, create events from Claude Code, and prepare for meetings.

### Your Own Calendars for the Secretary

On a computer with IWE and a browser, create a [Google client for a desktop application](https://developers.google.com/workspace/calendar/api/quickstart/python#authorize_credentials_for_a_desktop_application), enable the Calendar API for the project, and download the client file. Keep it outside the repository.

Run the setup Script and the calendar reader from the same up-to-date IWE version. Create a separate Python environment or use an existing IWE environment. In the command, provide the path to your file and one `--calendar` argument per calendar name. To include your primary calendar, add `--include-primary`. You can also use that option on its own.

```bash
python3 -m venv .iwe-runtime/calendar-venv
source .iwe-runtime/calendar-venv/bin/activate
python3 -m pip install 'google-auth-oauthlib>=1.6,<2' 'ruamel.yaml>=0.18,<0.19' pyyaml
bash setup/optional/setup-calendar.sh --choose-calendars \
  --client-secrets /path/to/desktop-client.json \
  --calendar "My Meetings" --calendar "Work Deadlines"
```

In the browser, sign in to the intended Google account and allow the app to read and create calendars. When you run setup again, it uses an existing calendar if you own it and it is the only one with that name. If Google has two matches or someone else owns a calendar with that name, choose a different name.

Each time you run setup, specify the full set of calendars IWE may read. The Script checks the selected calendars before saving the credentials with that list. The new access credentials and read scope take effect together. If setup stops before saving, the reader keeps using the previous credentials file.

If setup stops, run it again with the same credentials file and sign in to the same Google account. The Script remembers the account before saving the credentials and reuses any calendars it already created. If Google does not confirm creation, the Script checks the calendar list first. If the calendar is missing, check in Google before running the command again with `--retry-unconfirmed`. To set up a different account, use separate credentials and Configuration files.

If Google stops refreshing access, rerun setup with `--reauthorize` and sign in to the same account.

After setup, check that the selected calendars appear in Google. Add a test meeting and ask the Secretary to show it. To check the reader separately, run `bash scripts/server-calendar.sh --json --tz Asia/Nicosia` with your own time zone.

Setup saves credentials in `~/.secrets/google-calendar` and updates the calendar list in `.iwe-runtime/day-rhythm-config.yaml`. The list in the credentials file sets the maximum read scope. The Configuration file can narrow it. An empty list in the Configuration file leaves only the calendars confirmed in the credentials file. If another IWE program supplies its own Configuration file, check it against your selection. If the reader cannot find a compatible set of sources, it reports the problem.

When upgrading from an older version of the calendar selector, rerun setup with the full set of calendars. For a separate test, provide both paths with `--credentials-file` and `--config`. Pass the same credentials file to the reader through `IWE_GOOGLE_CALENDAR_CREDENTIALS_FILE` and pass the Configuration path as the last argument.

### Connect Calendar Tools to Claude Code

### What You Get

- **Day Open** shows the day’s events in a table, along with open slots for work
- **Create events** — ask Claude Code to “Schedule a call for Wednesday at 11:00”
- **Prepare for meetings** — Claude retrieves context from related Work Products

### Setup (~1 min)

Run this command from the Template root:

```bash
bash setup/optional/setup-calendar.sh
```

The Script:
1. Writes OAuth credentials (Shared App IWE) to `.secrets/`
2. Creates `.mcp.json` with Calendar MCP settings
3. Opens the browser → sign in to your Google account → select “Allow”
4. Prompts you to restart Claude Code and check: **“Show me today’s events”**

> **⚠ Google may show “This app isn't verified.”** This is expected for the unverified app. Select “Advanced” → “Go to IWE (unsafe).” The warning disappears after Google verifies the app.

### Multiple Accounts

You can connect multiple Google accounts, such as work and personal:

```
Claude, connect another Google Calendar account
```

Each account gets a nickname (`personal`, `work`) that you can use to refer to it.

### Privacy

The Integration processes calendar data through the Google Calendar API and stores OAuth tokens locally. It sends event contents to the Claude API to generate the daily plan. You can exclude confidential events (`visibility=private`) from the display.

## Stage 6: Video Integration — Link Recordings to Work Products (5 min, Optional)

If you record meetings in Zoom, Telemost, or Google Meet, Claude can scan recording directories and link videos to Work Products.

### What You Get

- **Day Open** shows new recordings and links to their Work Products
- **Strategy Session** includes a weekly Review of all unprocessed videos
- **Transcription** → automatic captures and ideas for posts (optional, requires whisper)

### Setup

1. Open `memory/day-rhythm-config.yaml`
2. In the `video` section, specify your directories:

```yaml
video:
  enabled: true
  directories:
    - ~/Documents/Zoom
    - ~/Documents/Telemost
    # Add your recording directories
```

3. Check by asking **“Show me my video recordings”**. Claude runs `video-scan.sh`

### Where to Find the Directories

| App | Typical path (macOS) |
|------------|----------------------|
| Zoom | `~/Documents/Zoom` |
| Yandex Telemost | `~/Documents/Telemost` or `~/Videozapisi Telemost` (transliterated examples; use the actual path on your Mac) |
| Google Meet | Recordings are in Google Drive, not on your local disk |
| OBS | Set the path in OBS → Settings → Output |

### Link to Work Products

The Script links videos to Work Products by file name:
- `WP-73-...mp4` → links to WP-73
- `2026-03-14-...mp4` → links by date using calendar events
- Other recordings → prompts you to link them manually

### Transcription (Optional)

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

## Stage 7: Agent Workspace — Separate Storage for Agent Data (10 min, Optional)

### Read Before You Decide

This is a **deliberate choice**, not a required step. Two questions help you decide:

**1. Do you have autonomous agents?**

If you are new to IWE and only use Claude Code interactively, **you do not need this**. The scheduler keeps all reports in `DS-strategy/current/` and `DS-strategy/archive/`. That is enough to get started.

**2. Do your agents generate more than 10 files a week?**

When the Scheduler, Scout, Extractor, and other agents run daily, they create dozens of files: scheduler reports, bot QA reports, findings, and draft plans. These automatic commits clutter the `DS-strategy` Git history, which should contain only **human decisions**, such as plans and approved captures.

### What Agent Workspace Adds

| Without Agent Workspace | With Agent Workspace |
|---------------------|------------------|
| Everything goes in `DS-strategy` | Machine output goes in a separate repository |
| Git history mixes decisions and machine output | Git history keeps decisions separate |
| 1 repository | 2 repositories |
| Easier to start | Scales as agent activity grows |

### Setup

```bash
bash setup/optional/setup-agent-workspace.sh
```

The Script creates a private GitHub repository, `DS-agent-workspace`, with a structure for each agent type. Scheduler Scripts such as `daily-report.sh` check for `DS-agent-workspace/.git` and start writing to the new repository automatically.

### When to Add It

**Recommended path:**
1. Start without Agent Workspace (Stages 0–2)
2. Connect the Scheduler (`launchd`). Reports go to `DS-strategy`
3. When you get more than five automatic commits per day, create Agent Workspace

## Automatic Wake and Sleep Prevention

Agents run on a schedule. If your laptop is asleep, tasks wait until it wakes. Schedule the laptop to wake so your plan is ready before you get up.

**macOS:**

```bash
# Wake at 3:55 every day (5 minutes before the Strategist)
sudo pmset repeat wakeorpoweron MTWRFSU 03:55:00

# IMPORTANT: Optimized Battery Charging can switch the Mac to its battery
# profile even when it is plugged in. The Mac can still sleep on this profile.
# To prevent this:
sudo pmset -b sleep 0      # Prevent sleep on the battery profile
sudo pmset -b standby 0    # Prevent deep standby

# Check: pmset -g custom (sleep=0 in both profiles)
# Cancel scheduled wake: sudo pmset repeat cancel
# Restore sleep: sudo pmset -b sleep 1 && sudo pmset -b standby 1
```

> **How it works:** The Mac wakes at 3:55, the scheduler starts at 4:00, and the plan is ready at about 4:20. The Scripts use `caffeinate -diu` to keep the Mac awake automatically, including on the battery profile.
>
> **Charge Limit (recommended):** Use a fixed limit instead of Optimized Battery Charging (System Settings → Battery → Charge Limit → 80%). This protects the battery without unexpected power-profile switches.

**Linux:**

```bash
# Wake with rtcwake (one-time wake, typically scheduled in cron)
sudo rtcwake -m no -t $(date -d "tomorrow 03:55" +%s)

# Or use a systemd timer for a recurring schedule
# /etc/systemd/system/exocortex-wake.timer
# [Timer]
# OnCalendar=*-*-* 03:55:00
# WakeSystem=true
# Persistent=true

# Prevent sleep (Scripts do this automatically with systemd-inhibit)
# Check manually: systemd-inhibit --list
```

**Windows (WSL):**

```powershell
# Wake with Task Scheduler
schtasks /create /tn "ExocortexWake" /tr "wsl ~/IWE/scripts/scheduler.sh dispatch" /sc daily /st 04:00
# Prevent sleep: powercfg /change standby-timeout-ac 0
```

> **General rule:** `strategist.sh` and `scheduler.sh` automatically prevent sleep while they run (macOS: `caffeinate -diu`, Linux: `systemd-inhibit`). On laptops, you only need to configure **scheduled wake** and **OS-level sleep prevention**.

## What Happens Next (Automatically)

After installation, the system runs on its own:

| Time | Agent | What happens | Where the result goes |
|-------|-------|---------------|---------------|
| **Morning (Tue–Sun)** | Strategist | Collects yesterday’s commits and makes the daily plan | `DS-strategy/current/DayPlan YYYY-MM-DD.md` |
| **Morning (Mon)** | Strategist | Drafts the weekly plan and the session agenda | `DS-strategy/current/WeekPlan W{N}.md` |
| **Every 3 hours** | Extractor* | Checks the inbox (notes and captures) and proposes Knowledge for a Pack | `DS-strategy/inbox/extraction-reports/` |
| **Midnight (00:00)** | Synchronizer* | Runs Code Scan to review Changes in downstream repositories | `DS-strategy/current/CodeScan YYYY-MM-DD.md` |
| **Overnight (Sun → Mon)** | Strategist | Runs Week Review to summarize the week | `DS-strategy/current/WeekReport W{N} YYYY-MM-DD.md` |
| **Morning (06:00)** | Synchronizer* | Produces a daily report on overnight tasks | `DS-agent-workspace/scheduler/reports/` (or `DS-strategy/current/` without Agent Workspace) |

> *The Extractor and Synchronizer run only if you install them (Stage 1.4).*

The system does not review Telegram notes automatically. Start the review yourself from the “Note Review” section of the daily plan, ask Claude Code to review the notes in a session, or run `note-review` in the terminal as shown below.

### Run Manually (If Needed)

In the terminal:
```bash
# Generate the daily plan now
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh day-plan

# Run an interactive strategy session
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh strategy-session

# Review notes: the terminal run only adds labels and suggestions.
# Archive and clear notes only on request in a Claude Code session.
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review

# Summarize the week
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh week-review

# Extractor: extract Knowledge from the current session (use the assembled runtime copy, not the raw file in FMT)
bash "$IWE_RUNTIME/roles/extractor/scripts/extractor.sh" session-close

# Extractor: check the inbox
bash "$IWE_RUNTIME/roles/extractor/scripts/extractor.sh" inbox-check

# Synchronizer: show the status of all tasks
bash ~/IWE/IWE/roles/synchronizer/scripts/scheduler.sh status
```

## Daily Work: Three Phases (ORZ)

Each Claude Code session goes through three Phases:

### Opening (Automatic)
You assign a task. Claude checks whether it is in the weekly plan. If not, Claude proposes adding it (WP Gate). Claude states the Role, Method, and Assessment.

### Work
Claude carries out the task. At each Work milestone (a subtask, pattern, or decision), Claude captures Knowledge: *“Capture: [what] → [where].”*

### Closing
Say **“Close the session”**. Claude commits, pushes, updates Memory, and makes a Backup.

## Updates

Updates to the Exocortex Template bring new Protocols, improved prompts, Skills, Scripts, and Fixes.

In the terminal:
```bash
cd ~/IWE/IWE
bash update.sh
```

The Script downloads the update Manifest from GitHub, compares it with your files, and shows what is new or changed. It applies the updates after you confirm. `update.sh` updates itself on every run.

**What updates (platform-space):**
`CLAUDE.md` (§1–7), `memory/` (Protocols and reference files), Role prompts and Scripts, Hooks, Skills, and setup Scripts. If Role Scripts change, the updater reinstalls the `launchd` agents automatically.

**What the updater preserves (user-space):**
- `CLAUDE.md` — a three-way merge preserves your edits in any section
- `extensions/` — your Protocol extensions
- `params.yaml` — your Protocol parameters
- `MEMORY.md` — your working Memory (Work Products and lessons)
- `DS-strategy/` — plans, strategy, and inbox
- `.secrets/`, `.mcp.json` — keys and Integration Configuration
- `.claude/settings.local.json` — personal permissions
- `personal/` — your files


> Preview available updates without applying them: `bash update.sh --check`

## Security and Privacy

> Full data policy: [DATA-POLICY.md](DATA-POLICY.md) | Canonical description: [DP.D.035](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/01-domain-contract/DP.D.035-data-policy.md)

IWE runs mostly on your computer. Here is what you need to know about security.

### What Stays Local

| Component | Where it lives | Where it goes |
|-----------|-------------|------------------------|
| `CLAUDE.md`, `memory/` | Local files | Only into Claude’s context during work |
| `DS-strategy` | Private GitHub repository | GitHub only (private) |
| Launch agents (Strategist and others) | Local Bash Scripts | Nowhere |
| Git repositories | Local files and GitHub | GitHub only |

### What Goes to External Servers

| Component | Destination | Data |
|-----------|------|-------------|
| **Claude Code** | Anthropic API (US) | Prompts and file contents included in context. [Privacy Policy](https://www.anthropic.com/privacy) |
| **WakaTime** (optional) | wakatime.com (US) | Metadata: project names, file names, languages, and time. **No** file contents |
| **Aisystant MCP** (knowledge base search) | Platform server (mcp.aisystant.com), OpenRouter (query embedding) | Search query text. It does not send your file contents unless you connect your own repositories (see §1.3c) |
| **Aisystant MCP** (if you connect your own repositories, §1.3c) | Platform server (mcp.aisystant.com), OpenRouter (content embedding) | Contents of connected repositories, including private ones, go to the server to build the personal search index |
| **GitHub** | github.com (US) | Repository contents |

### Mac Security Recommendations

Before you start, check the following:

1. **Firewall** — turn it on in `System Settings → Network → Firewall`
2. **FileVault** — enable disk Encryption in `System Settings → Privacy & Security → FileVault`
3. **SIP** (System Integrity Protection) — leave it enabled. Check with `csrutil status` in Terminal
4. **.gitignore** — in each code repository, exclude `.env`, `*.key`, `*.pem`, and `credentials.json`
5. **Secrets** — keep API keys in a Git-ignored `.env` file or a password manager, **never** in code

### What to Avoid Installing

- Browsers from jurisdictions that mandate access to data. Check the privacy policy
- Closed-source extensions with broad file system access
- Electron apps with unclear telemetry practices. Check them with `Little Snitch` or `LuLu` (an open-source firewall)

### Self-Hosted Alternatives

If you work with sensitive data, consider:

| SaaS | Self-hosted alternative |
|------|------------------------|
| WakaTime | [Wakapi](https://github.com/muety/wakapi) — a full replacement on your own server |
| GitHub | [Gitea](https://gitea.io/) or [GitLab Self-Managed](https://about.gitlab.com/install/) |

## Frequently Asked Questions

**Do I need an Anthropic subscription?**
Yes. Claude Code requires an Anthropic subscription. Start with **Claude Pro** ($20/month). If you need higher limits, use **Claude Max** (~$100/month).

**Can I use Qwen, Perplexity, ChatGPT in chat mode, or another chatbot?**
No. Chatbots and search assistants such as Qwen chat, Perplexity, routerai.ru, and standard ChatGPT **do not work for this setup**. They cannot read or write files on your computer or run terminal commands. The Exocortex requires an **agentic AI assistant** that can use the file system, run commands, and keep context between sessions.

**What are the alternatives to Claude Code?**

| Alternative | What it is | Price | Models |
|---|---|---|---|
| **Cursor** | AI IDE (replaces VS Code) | From $20/month | Claude, GPT, and its own models |
| **GitHub Copilot** (Agent mode) | VS Code extension | From $10/month | Claude, GPT |
| **Cline / Roo Code** | VS Code extension (open source) | Free + API key | Any model (Claude, GPT, Gemini) |
| **Aider** | CLI tool (open source) | Free + API key | Any model |

> **Model requirements:** The Exocortex needs a model that can follow multi-step Protocols, work with 5–10 files at once, and edit reliably. Recommended models: **Claude Opus/Sonnet**, **GPT-4o/o1**, and **Gemini 2.5 Pro**. Less capable models such as Qwen, Llama, and Mistral may lose context or skip Protocol Steps. They can handle ordinary coding but are less reliable for running the Exocortex.

**Does it work on Windows?**
Partially. Some commands work in Git Bash (included with [Git for Windows](https://git-scm.com/download/win)), but `session-guard.sh` and sessions require WSL2. See [§ 0.0 “Windows: Git Bash and WSL2”](#00-windows-git-bash-and-wsl2). Full installation and updates on Windows remain untested.

**Can I use IWE without the Strategist?**
Yes. The Strategist automates morning plans and Reviews. Claude Code, `CLAUDE.md`, and `memory/` still work without it. You make your plans manually.

**What is a Pack?**
A Pack is a domain knowledge base. Create one once you have enough captures. Start by working with `captures.md` through the Extractor.

**How do I check MCP?**
Enter `/mcp` in Claude Code. The servers should show as Connected. Ask “Find documents about principles.” If that does not work, run `bash IWE/setup.sh --validate` to identify the problem. See step 1.3b for details.

**Is my data safe?**
`DS-strategy` is a private repository. `MEMORY.md` is a local file. IWE does not publish anything without your knowledge. To see what goes to external servers such as the Claude API, WakaTime, and GitHub, read [Security and Privacy](#security-and-privacy).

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

# Remove repositories (optional)
rm -rf ~/IWE/IWE
rm -rf ~/IWE/DS-strategy
```

## Next Steps

| When | What | How |
|-------|-----|-----|
| After the first week | Run a Monday strategy session | Claude suggests it |
| After two weeks | Create your first Pack (personal knowledge base) | `claude` → “Help me create my first Pack” |
| As your use grows | Set up the Extractor (automatic Knowledge Extraction) | See [roles/extractor/README.md](../roles/extractor/README.md) |
| Optional | Connect the Synchronizer (Telegram notifications) | See [roles/synchronizer/README.md](../roles/synchronizer/README.md) |

## Additional Resources

**In this repository:**

| Document | What it covers |
|----------|-------------|
| [LEARNING-PATH.md](LEARNING-PATH.md) | The full IWE learning path: principles, Protocols, agents, Pack, and SOTA |
| [IWE-HELP.md](IWE-HELP.md) | Quick reference (FAQ and glossary) with the same information as the bot |
| [principles-vs-skills.md](principles-vs-skills.md) | Why Skills are not enough: principles and the generative hierarchy |

**In the Pack (through Aisystant MCP `knowledge_search`):**

| Entity | What it covers |
|----------|-------------|
| `DP.IWE.001` | What IWE is and why it exists, five architectural views (Systems, descriptions, Roles, Methods, and Work Products), tiers, and IWE perimeters |
| `DP.IWE.002` | Template and installation: prerequisites, cost, Roles, ORZ, FAQ, and security |
| `DP.EXOCORTEX.001` | Modular Exocortex: three layers, template-sync, standard/personal |
| `DP.ARCH.002` | Tiers T0–T4 + TM1–TM3 + TA1–TA4 + TD1: what each tier offers |
| `DP.ROLE.001` | Full Registry of AI Roles (21 Roles) |

> **Need help?** Ask @aist_me_bot. It searches the Platform knowledge base (Pack).
> **Technical problem?** Open an issue: [github.com/aisystant/IWE/issues](https://github.com/iwesys/IWE/issues)

