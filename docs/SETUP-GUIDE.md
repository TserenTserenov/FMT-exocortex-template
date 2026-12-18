# Installing IWE: A step-by-step guide

> This guide takes you from a fresh computer to a working IWE setup in 30–60 minutes.
> It covers macOS and Linux. On Windows, some commands work in Git Bash, but sessions require WSL2. See the limitations below.
> Not sure what to change for your platform? → **[PORTABILITY.md](PORTABILITY.md)**
>
> **Source of truth:** `DP.IWE.002` (Pack). If this file conflicts with the Pack, follow the Pack.
> Through Aisystant MCP: `knowledge_search("installing IWE from a template")`.
>
> **Need the short version?** → [QUICK-START.md](QUICK-START.md) (15 minutes if Git, Node.js, and the CLI are already installed). This guide covers the full installation from scratch.

## Where you are and where you are going

The Platform grants access by tier (`DP.ARCH.002`), from T0 (no account) to T4 (Creation, IWE). If you already use the bot, you are at T1–T3. This guide takes you to **T4**, where you get a personal workspace with AI agents.

| Tier | What you get | How to get there |
|-----|---------|-------------|
| **T1: Start** | @aist_me_bot: knowledge base search, marathons | `/start` in Telegram |
| **T2: Learning** | + Programs, guides, schedule | Subscribe to a program |
| **T3: Personalization** | + Personalized answers, Digital Twin | `/twin` in the bot |
| **T4: Creation (IWE)** | + Claude Code, Strategist, Git, your own knowledge bases | **This guide** |

> You keep everything you build up at T1–T3: your Digital Twin, profile, and Progress. T4 adds capabilities without replacing the ones you already have.

## What you get

- **Claude Code** — an AI assistant that knows your goals, tasks, and methodology. It retains context across Sessions.
- **Strategist** (AI agent) — prepares a day plan each morning and a weekly summary on Sundays.
- **Extractor** (AI agent, optional later) — captures Knowledge from Sessions and adds it to the knowledge base.
- **Synchronizer** (optional later) — manages agent schedules and Telegram notifications.
- **DS-strategy** — your personal strategy hub, a private GitHub Repository.
- **Personal Guide** — an optional development path based on your goals and context.
- **Notes via Telegram** — send a thought to the bot, and it goes into your planning System.

### Stage map

| Stage | What | Time | First installation |
|------|-----|-------|---------------------|
| **0** | Preparation (Git, Node, Claude Code) | 15–20 min | **Required** |
| **1** | Install IWE | ~5 min | **Required** |
| **2** | First Strategy Session | ~30 min | **Required** |
| **2a** | Personal Guide | 10–20 min | Can wait |
| **3** | Notes via Telegram | 5 min | Can wait |
| **4** | WakaTime (time tracking) | 10 min | Can wait |
| **5** | Google Calendar | 10 min | Can wait |
| **6** | Video Integration | 5 min | Can wait |
| **7** | Agent Workspace (agent data) | 10 min | When you have more than 2 agents |

> **Minimum to get started:** Stages 0 → 1 → 2. Add the rest at any time. Ask Claude to *“set up my calendar”* or *“connect my video recordings”*.
>
> **Kimi as a second agent:** If you want to use Kimi Code alongside Claude in IWE, see [`docs/KIMI-SETUP.md`](KIMI-SETUP.md).

## How to open a terminal

Run every command in this guide in a **terminal**, a program where you enter text commands.

**macOS:**
- Press `Cmd + Space` (Spotlight) → type `Terminal` → press Enter
- Or: Finder → Applications → Utilities → Terminal

**Windows:**
- Install [Git for Windows](https://git-scm.com/download/win) using the default options
- Open **Git Bash**: Start → type `Git Bash` → press Enter. Sessions require WSL2. For details, see [§ 0.0 “Windows: Git Bash and WSL2”](#00-windows-git-bash-and-wsl2)

**Linux:**
- `Ctrl + Alt + T` (on most distributions)

> The terminal shows a line like `username@computer:~$`. This is the command prompt. Type a command and press Enter.

## Stage 0: Preparation (15–20 min)

If Git, Node.js, GitHub CLI, and Claude Code CLI are already installed, skip to [Stage 1](#stage-1-install-iwe-5-min).

> **⚠ Network restrictions (Russia and regions with similar restrictions).** Some downloads below (GitHub, npm, Homebrew) may not be directly accessible. Common workarounds include a VPN, a system proxy, or `torify <command>` for an individual command, such as `torify curl ...` or `torify git clone ...`. For `npm` and `brew`, `torify` is not always enough. You may need to configure the package manager's proxy or registry separately. If a step fails, check whether network restrictions are the cause before troubleshooting the error.

### 0.0 Windows: Git Bash and WSL2

Git Bash works for individual preparation commands and some Scripts. `session-guard.sh` stops before opening a Session in native Git Bash because its Unix `fcntl` lock is unavailable. To work with Sessions, run IWE inside **WSL2**. The full installation and update process on Windows does not yet have end-to-end test coverage.

> **Commits in Git Bash.** If the `session-open-gate.sh` Hook blocks commits, a person can temporarily disable the check by setting `session_open_gate_skip_until: YYYY-MM-DD` in `params.yaml` (no more than 30 days ahead; see `params.yaml.example` and `docs/PLATFORM-COMPAT.md`). A person sets this key, not an agent. An agent with write access can extend it, so check `params.yaml` and `.iwe-runtime/session-open-gate-skip.log` periodically.

1. **Git for Windows** — download it from [git-scm.com](https://git-scm.com/download/win) and install it using the default options. It includes **Git Bash** for individual preparation commands.
2. **Native Git Bash for individual commands:** Set up the Windows tools as described below. For Sessions, skip these installers. Complete Stages 0 and 1 in the WSL2 Linux terminal, including installing Node.js, GitHub CLI, and Claude Code CLI, and running `setup.sh`.
   - Node.js — use the LTS installer from [nodejs.org](https://nodejs.org/).
   - GitHub CLI — use the installer from [cli.github.com](https://cli.github.com/) or run `winget install --id GitHub.cli`. You can run this command from a regular PowerShell window. It installs GitHub CLI system-wide.
   - Claude Code CLI — use the same `npm install -g @anthropic-ai/claude-code` command as on macOS and Linux. Git Bash can run `npm` if Node.js is on `PATH`.
3. **Automatic Claude Code Hooks** invoke `.sh` files through the system shell. Having `bash` on `PATH` does not replace WSL2 for Hooks that call `session-guard.sh`.
4. **Local automation (unattended Strategist and Extractor)** — Windows does not have `launchd` or `systemd`. The closest equivalent is Windows Task Scheduler. See the example in [“Automatic wake and sleep prevention”](#automatic-wake-and-sleep-prevention) below. A simpler option is to use GitHub Actions in the cloud. It works regardless of your OS, and you do not need to leave your computer on.
5. **For Sessions, install WSL2** (`wsl --install` in an administrator PowerShell window) and follow the installation steps in the WSL2 Linux terminal. This route is not yet verified end to end on Windows.

> **What CI verifies.** On `windows-latest`, CI checks the Strategist lock in Git Bash (#1030) and confirms that `session-guard.sh` stops early without writing to canonical state (#1032). CI does not yet verify the full installation and update process in Git Bash or the end-to-end WSL2 route.

### 0.1 Homebrew (macOS only)

Homebrew is a package manager for macOS. It lets you install the other tools with one command each. Skip this step if you already have it.

In the terminal:
```bash
# Check whether Homebrew is installed
brew --version

# Install it if needed
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

After installation, Homebrew may prompt you to run a command to set up `PATH`. Copy and run it.

### 0.2 Git

Git is a version control System. It keeps a history of file Changes and lets you sync your work through GitHub.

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
# See https://cli.github.com/ for installation instructions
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

**If you cannot sign in through the browser** (`Login with a web browser`), select `Paste an authentication token` instead. This option does not open a browser. `gh` waits for you to paste a token:

1. Open `https://github.com/settings/tokens` in your browser.
2. Create a **classic** token with at least the `repo` and `workflow` scopes. Use the separate `Tokens (classic)` tab or link because the page opens on fine-grained tokens by default. The `workflow` scope lets the forked Template push `.github/workflows`. A classic token is simpler here because the required scopes are clear. Do not restrict the token to specific Repositories: `setup.sh` creates new ones.
3. Copy the token and paste it into the terminal when `gh auth login` prompts you.
4. Run `gh auth status` again to verify.

### 0.5 Claude Code CLI

Claude Code is an AI agent that runs in your terminal or in VS Code. It reads files, runs commands, and helps you plan and write code.

It requires an Anthropic subscription. Start with **Claude Pro** ($20/month). If you need higher limits, use **Claude Max** (~$100/month).

In the terminal:
```bash
# Install
npm install -g @anthropic-ai/claude-code

# Check
claude --version
```

The first time you launch Claude Code, it prompts you to sign in to your Anthropic account. Follow the instructions in the terminal.

### 0.5b Cost Optimization: Choose a model

Claude Code lets you choose a model for each task. Choosing the right model preserves your subscription allowance:

| Model | Verification class | When to use it | Cost |
|--------|-------------------|-------------------|-----------|
| **Opus** | open-loop, problem-framing | Architecture, complex code, strategy, changes across multiple Systems | High |
| **Sonnet** | closed-loop | Routine tasks, single-file edits, content writing | Medium |
| **Haiku** | trivial | Renaming, link updates, Formatting, finding a file, cron agents | Low |

To switch models in Claude Code, enter `/model` and select a model. Use Haiku for automatic tasks such as the Strategist and Extractor. It uses about 80% less of your allowance than Opus.

> **How this works in two scenarios:**
> - **Use a different model for the whole Session:** At Opening, Claude determines the Verification class. If the task is trivial or closed-loop and the current model exceeds what the task needs, Claude says: *“I recommend switching to [Haiku/Sonnet] through `/model`. I cannot switch automatically.”* You make the switch.
> - **Use a different model for one task in a Session:** If a trivial task comes up mid-Session, Claude delegates it to a sub-agent on a cheaper model. The main Session continues. Delegation only goes down (Opus → Sonnet/Haiku, Sonnet → Haiku). To switch up, use `/model`.
>
> **Tip:** On Claude Pro ($20/month), use Haiku for routine tasks such as morning plans, file searches, and simple edits. Save Opus for Architecture decisions and complex code.

### 0.6 VS Code (recommended)

VS Code is a graphical code editor. It lets you work with Claude Code and see your Repositories, files, terminal, and AI assistant in one window. You can edit Repositories from different projects in the same Session. **Without VS Code**, you can still work in the terminal, but you do not get that visual overview.

- Download and install VS Code: [code.visualstudio.com](https://code.visualstudio.com/)
- Open VS Code → press `Cmd+Shift+X` (macOS) or `Ctrl+Shift+X` (Windows/Linux) → search for “Claude Code” → click Install

If you use Obsidian, open only the separate governance Repository
`DS-strategy` as a vault. The IWE root (`~/IWE`) does not work as an Obsidian
vault: large technical Markdown files such as `FPF/FPF-Spec.md` can hang
the indexer and leave a blank screen. Open the full workspace in VS Code.
Do not link technical Repositories into the governance vault with symlinks.

## Stage 1: Install IWE (~5 min)

### 1.1 Create a workspace folder

Create **one folder** on your computer for all your current and future Repositories. Clone every Repository into it: `IWE/`, `DS-strategy/`, `PACK-{domain}/`, `DS-{projects}/`, and so on. `CLAUDE.md` also goes at the root of this folder. The default is `~/IWE`:

```bash
mkdir -p ~/IWE
cd ~/IWE
```

> **Important:** You can choose any folder name, but keep all Repositories in one place. Claude Code relies on this structure. We recommend `~/IWE`.

### 1.2 Fork the Template and run the installer

In the terminal:

```bash
# Make sure you are in the workspace folder
cd ~/IWE

# Fork the Template to your GitHub account and clone it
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
| Workspace directory | Workspace folder | Press Enter to use the detected folder |
| Claude CLI path | Path to the Claude CLI | Press Enter to use the detected path |
| Strategist launch hour (UTC) | Hour when the Strategist starts | `4` (= 7:00 MSK, 8:00 Almaty) |
| Timezone description | Time zone label | `7:00 MSK` |

The Script performs six steps:
1. Inserts your details in all relevant files (name, paths, time zone)
2. Installs `CLAUDE.md`, the rules for Claude Code
3. Installs `memory/`, the working Memory for Claude Code
4. Configures permissions (`.claude/settings.local.json`) and prints MCP connection instructions
5. Schedules the Strategist to run automatically (`launchd` on macOS)
6. Creates `DS-strategy/`, your private strategy Repository on GitHub

### 1.2b Fork visibility and personal data

`gh repo fork` creates a **public** fork. GitHub does not let you make a fork of a public Repository private. Therefore:

- `IWE/` contains Platform files: methodology, Scripts, and examples. Anyone can see what you commit there and push.
- Store personal data **outside** this directory. Claude Code stores `memory/` in `~/.claude/projects/<slug>/memory`, and the workspace links to it. `extensions/` and `params.yaml` live in the workspace. Your strategy and Memory Backup live in the separate private Repository `DS-strategy`.
- The `memory/` and `extensions/` directories inside the Template clone are Platform examples, not your personal data. Do not customize them in place or push personal context to the fork.

**Need a private copy of the Template?** It cannot be a fork. Create a private duplicate and keep the original as `upstream`:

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

What the code shows about private copies (no full test on a private copy):

| Component | What happens |
|-------|----------------|
| `update.sh` | It gets updates from the hard-coded address of the original (`UPSTREAM-CONST`), not from your fork or copy. Switching to a copy does not change the update source. One exception: on the release channel, the rollback check runs `git fetch origin <release-commit>` in your clone. If the copy does not have that commit, automatic application with `--yes` stops, but interactive mode still works. |
| `scripts/fmt-critical-alert.sh` | A copy has no parent, so the Script checks **its own** issue list, which is empty. In this case, `0 (✅ clean)` means “nothing to check,” not “no problems.” If the issue tracker is disabled, the Script exits with `cannot check`. Set `IWE_FMT_REPO=iwesys/IWE` as an Environment variable or as a line in `.exocortex.env` to check the original Repository's issues. |
| Connecting the Template directory to knowledge search (MCP) | This setup has not been verified. |

### 1.3 Verify the installation

In the terminal:
```bash
# Check that CLAUDE.md exists
ls ~/IWE/CLAUDE.md

# Check that there are at least 10 Memory files
ls ~/.claude/projects/*/memory/

# Check that the strategy hub exists
ls ~/IWE/DS-strategy/

# Check that the Strategist is scheduled (macOS)
launchctl list | grep strategist
```

If all checks pass, verify the MCP connection (1.3b) and go to Stage 2. You can install additional Roles (1.4) later.

### 1.3b Connect the MCP servers

MCP (Model Context Protocol) gives Claude Code access to the Platform knowledge base and your personal Repositories. Through MCP, Claude can access documents, guides, the Digital Twin, and your own Pack Repositories, the Domain knowledge bases you build over time.

> **Why:** Documentation and Pack entities (`DP.IWE.001`, `DP.ARCH.001`, and others) refer to the source of truth in PACK-digital-platform. With MCP connected, Claude can look up those entities and work with your personal Repositories directly. Without MCP, the entities are available only as files on GitHub.

> The steps below cover Claude Code through `claude.ai`. For other agents such as Hermes, see `AGENT-VENDOR-SETUP.md`, Step 6.

**Connect:**

1. Open https://claude.ai/settings/connectors
2. Add the MCP server (Aisystant MCP): `https://mcp.aisystant.com/mcp`
3. Restart Claude Code

**How it works:** Claude Code connects to Aisystant MCP through claude.ai connectors. The server combines the knowledge and digital-twin backends and provides tools such as `knowledge_search`, `knowledge_get_document`, `knowledge_feedback`, and `dt_read_digital_twin`.

#### Verify the connection

Open Claude Code in the exocortex folder and enter `/mcp`. The servers should show a status of Connected. Then ask:
> Find documents about principles

Claude should call `knowledge_search("principles")` and return a list of documents from the knowledge base.

**Diagnostics:**

```bash
# Check the full installation (environment, files, extensions, MCP availability)
bash IWE/setup.sh --validate
```

| Problem | Solution |
|----------|---------|
| `/mcp` shows no servers | Repeat steps 1–3 (claude.ai connectors). |
| The URL shows “Not found” in a browser | This is expected. MCP uses POST (JSON-RPC), not GET. Check with `/mcp` in Claude Code. |
| Aisystant MCP shows a connection error | Check your internet connection. |
| `--validate` reports errors | Follow the prompts. Add missing keys to `.exocortex.env`. |

> **Tip:** `setup.sh --validate` checks all categories at once: Environment Configuration, required files, extensions, and MCP availability.

### 1.3c Connect your Repositories to personal search (optional)

Step 1.3b gives Claude access to the Platform knowledge base. It does not add your own Repositories, such as notes, Packs, and work projects. Connect those separately.

**How to connect:** Tell the agent “connect my GitHub account.” It calls `github_connect` and gives you a GitHub sign-in link. If you do not have the `aisystant-knowledge` GitHub App installed, the page and the agent provide a second link after sign-in. Follow it to GitHub, select your account and Repositories, and click Install. The selected Repositories connect immediately. You do not need to sign in again or configure anything else. The app indexes only the Repositories you explicitly select.

If an administrator already installs the app for your organization, you do not need to install it again. After you sign in, the agent shows the organization's Repositories, and you choose which to connect. To add one of your own Repositories later, open the installed app's settings on GitHub (Settings → Applications → `aisystant-knowledge` → Configure). The Repository connects automatically within a minute or two.

> **Privacy:** Content from selected Repositories, including private ones, leaves your computer and GitHub. The Platform server stores it as a search index so that you can search by meaning, not just by keyword. Do not connect a Repository if you are not comfortable with this.

Indexing starts automatically after installation. The first pass is usually quick, but large Repositories may take longer. After that, each push triggers reindexing without involving your computer.

### 1.4 Install additional Roles (later)

`setup.sh` installs only the Strategist. Install the Extractor and Synchronizer separately once you are comfortable with the basic cycle:

In the terminal:
```bash
cd ~/IWE/IWE

# Extractor: capture Knowledge from Sessions and check the inbox every 3 hours
bash roles/extractor/install.sh
# The inbox check runs headless. Sign in to the subscription separately once:
bash roles/extractor/scripts/connect.sh

# Synchronizer: central scheduler for agent schedules, notifications, and code scans
bash roles/synchronizer/install.sh
```

> **Recommendation:** Wait until you are comfortable with the basic Strategist cycle before installing the Extractor and Synchronizer. See [roles/extractor/README.md](../roles/extractor/README.md) and [roles/synchronizer/README.md](../roles/synchronizer/README.md).

> **Important:** If you install the Synchronizer, it replaces the Strategist's separate `launchd` agents with one scheduler. All Roles then run on schedules managed in one place.

## Something not working?

**The agent occasionally reports `PreToolUse hook did not respond before its timeout`:**
The agent process is running short of RAM. This is not a fault in the Template Hooks (issue [#461](https://github.com/iwesys/IWE/issues/461)). You need at least 4 GiB of free Memory while running Claude Code or another agent on top of IWE. Shared servers with several users often have less. Check the “Available memory” section for the current amount:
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

## Restore on a new device from an exocortex Backup

If you already use IWE on one device, you **do not need** to initialize Memory from scratch on the new device. `day-close.sh --backup` and the `memory-exocortex-sync.sh` Hook keep a mirror of Memory in `DS-strategy/exocortex/`. The mirror goes to GitHub with the governance Repository. `restore-from-exocortex.sh` restores it.

**Steps on the new device:**

```bash
# 1. Complete Stage 0 as usual (binaries, gh auth, Claude CLI)
# 2. Create the workspace and clone the Template and governance Repository (which contains exocortex/)
mkdir -p ~/IWE && cd ~/IWE
gh repo fork iwesys/IWE --clone
git clone https://github.com/<your-username>/DS-strategy.git

# 3. Restore Memory from the Backup instead of initializing from scratch
bash ~/IWE/IWE/scripts/restore-from-exocortex.sh ~/IWE/DS-strategy
#    --dry-run  — preview without changes
#    --force    — overwrite a populated memory/ directory

# 4. Restart Claude Code to use the restored Memory
```

The Script copies `exocortex/*.md|*.yaml` to auto-memory (`~/.claude/projects/<slug>-IWE/memory/`) and `exocortex/CLAUDE.md` to `~/IWE/CLAUDE.md`. It creates a symlink from `~/IWE/memory` to auto-memory. It leaves a nonempty `memory/` alone unless you use `--force`, so you do not accidentally overwrite a working installation.

## Stage 2: First Strategy Session (~30 min)

This is the most important step. Set your goals and create your first plan.

**Option A — VS Code (recommended):**
1. Open VS Code.
2. Select `File → Open Folder` → choose `~/IWE`.
3. Open the Claude Code panel: press `Cmd+Shift+P` (macOS) or `Ctrl+Shift+P` (Windows) → type `Claude Code: Open` → press Enter.

**Option B — terminal:**
```bash
cd ~/IWE
claude
```

Tell Claude:

> **“Let us run the first Strategy Session.”**

Claude reads `CLAUDE.md` and `memory/` and guides you through:

1. **Organize what you already have** — Claude groups your projects, notes, and agreements from other chats and reviews them with you. This is quick if you have nothing to bring in. If you have a lot of material, it can take a separate conversation.
2. **Define goals** — Who do you want to be in a year? What do you want to learn?
3. **Identify Dissatisfactions** — What holds you back? What is the gap between where you are and where you want to be?
4. **Create your first WeekPlan** — List concrete tasks and budgets for the week, starting with existing commitments.
5. **Record Work Products in WP-REGISTRY.md and WeekPlan** — Add the Work Products from the Session to the Registry and the plan.

**Result:** Completed `DS-strategy/docs/Strategy.md` and `Dissatisfactions.md`, plus your first `WeekPlan` in `DS-strategy/current/`.

### Personal Guide (up to 60 min, experimental and optional)

IWE does not require this step. The safe choice is to skip it unless you
specifically need a public guide. The `/personal-guide-start` command does not ask
clarifying questions. Its first action is to create or reuse an external
**public** GitHub Repository, `DS-personal-guide` (`private: false`). Run it
only if you explicitly agree to that effect.

Before you start, make sure you have an active Intelligence Engineering
subscription, GitHub connected to Aisystant MCP, and access to the
`create_repository` and `github_status` Operations. A separate command,
`/personal-guide-render`, populates the six files. It also requires Derived Memory
and the `personal_write` Operation. If the server-side renderer or these
Operations are unavailable, setup does not finish. You may end up with a
public Repository on GitHub but without the six completed files.
Do not treat this as a finished Personal Guide.

If the command does not appear, check that
`.claude/skills/personal-guide-start/SKILL.md` exists and restart Claude Code. If
the command appears but the server Operations are unavailable, do not retry it
blindly. Restore the GitHub and Aisystant MCP connection and the renderer first.

## Stage 3: Set up notes via Telegram (5 min, optional)

To send thoughts to your planning System directly from Telegram:

1. Find **@aist_me_bot** in Telegram.
2. Select `/start`.
3. Sign in with your MIM account. Notes from the bot are available to MIM participants. See https://aisystant.com for the terms.

**How to send notes:**
- Type `.My thought about architecture` (a period followed by text).
- Or forward a message or reply to one with `.`.

The note goes into `DS-strategy/inbox/fleeting-notes.md` and waits for your decision. Notes do not go through automatic evening Review. When you are ready, review them in one of three ways: open the “Note Review” section in the day plan (the short review in Day Open lists the notes that need a decision); ask in a Claude Code Session, “Review my notes using `roles/strategist/prompts/note-review.md`” (the agent follows every Step); or run `bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review` in the terminal (no chat, only `✅proposed` markers and suggestions). The Strategist suggests where each note belongs: task → plan, Knowledge → captures, idea → discussion. It removes notes from the inbox and archives them only when you tell it to in a live Session.

## Stage 4: WakaTime — time tracking (10 min, optional)

WakaTime tracks work time automatically by project, language, and category.

Launch Claude Code in VS Code or the terminal and enter:

> **/setup-wakatime**

Claude guides you through setting up:
1. wakatime-cli
2. An API key (get it at [wakatime.com/settings/api-key](https://wakatime.com/settings/api-key))
3. Claude Code Hooks
4. Desktop App (optional)

After setup, the morning day plan and weekly report include WakaTime data automatically.

> **Privacy:** WakaTime is a SaaS Service (wakatime.com, AWS servers in the US). It sends work **metadata** to the server: project names, file names, languages, branches, and activity times. It **does not** send file contents. The CLI is open source ([github.com/wakatime/wakatime-cli](https://github.com/wakatime/wakatime-cli)). The Desktop App is closed source and asks for Accessibility permission, which lets it see active windows. If the metadata is sensitive, use the self-hosted [Wakapi](https://github.com/muety/wakapi) alternative. wakatime-cli supports a custom `api_url` in `~/.wakatime.cfg`.

## Stage 5: Google Calendar — today's events in Day Open (10 min, optional)

Connect Google Calendar to see today's events in the morning plan, create events from Claude Code, and prepare for meetings.

### Your own calendars for the Secretary

On a computer with IWE and a browser, create a [Google desktop application client](https://developers.google.com/workspace/calendar/api/quickstart/python#authorize_credentials_for_a_desktop_application), enable the Calendar API for that project, and download the client file. Keep the file outside the Repository.

Run the setup utility and the calendar reader from the same updated version of IWE. Create a separate Python Environment or use an existing IWE Environment. In the command, pass the path to your client file and one `--calendar` argument for each selected calendar name. To include your primary calendar, add `--include-primary`. You can also use this option on its own.

```bash
python3 -m venv .iwe-runtime/calendar-venv
source .iwe-runtime/calendar-venv/bin/activate
python3 -m pip install 'google-auth-oauthlib>=1.6,<2' 'ruamel.yaml>=0.18,<0.19' pyyaml
bash setup/optional/setup-calendar.sh --choose-calendars \
  --client-secrets /path/to/desktop-client.json \
  --calendar "My Meetings" --calendar "Work Deadlines"
```

In the browser, sign in to the Google account you want to use and allow the app to read and create calendars. When you run setup again, it reuses a calendar you own if the name has exactly one match. If Google shows two matches or someone else's calendar uses the name, choose a different name.

On each run, specify the full set of calendars that IWE can read. The utility verifies the selected calendars, then saves the access credentials and the list together. The new credentials and read limit take effect together. If setup stops before saving, the reader continues using the previous credentials file.

If setup stops, run it again with the same credentials file and sign in to the same Google account. The utility remembers the account before saving the credentials and reuses calendars it already creates. If Google does not confirm calendar creation, the utility checks the list first. If the calendar is missing, check Google yourself before rerunning the command with `--retry-unconfirmed`. To set up a different account, use separate credentials and Configuration files.

If Google stops refreshing access, repeat setup with `--reauthorize` and sign in to the same account.

After setup, verify that the selected calendars appear in Google. Add a test meeting and ask the Secretary to show it. To test the reader directly, run `bash scripts/server-calendar.sh --json --tz Asia/Nicosia` with your own time zone.

Setup saves the credentials in `~/.secrets/google-calendar` and updates the calendar list in `.iwe-runtime/day-rhythm-config.yaml`. The list in the credentials file sets the read limit. The Configuration file can narrow that list. An empty list in the Configuration leaves only the calendars confirmed in the credentials file. If another IWE program passes its own Configuration file, check it against your selection. If there are no matching calendar sources, the reader reports this.

When upgrading from an earlier version of the calendar selection utility, run setup again with the full set of calendars. For a separate test, specify both paths using `--credentials-file` and `--config`. Pass the same credentials file to the reader through `IWE_GOOGLE_CALENDAR_CREDENTIALS_FILE` and the Configuration path as the final argument.

### Connect calendar tools to Claude Code

### What you get

- **Day Open** shows a table of today's events and your available work slots.
- **Create events** — ask “schedule a call for Wednesday at 11:00” directly in Claude Code.
- **Prepare for meetings** — Claude retrieves context from related Work Products.

### Setup (~1 min)

Run this command from the Template root:

```bash
bash setup/optional/setup-calendar.sh
```

The Script:
1. Writes OAuth credentials (Shared App IWE) to `.secrets/`.
2. Creates `.mcp.json` with the Calendar MCP Configuration.
3. Opens a browser. Sign in to your Google account and click “Allow.”
4. Prompts you to restart Claude Code. Then verify by asking **“show my events for today”**.

> **⚠ Google may show “This app is not verified.”** This is expected. Click “Advanced” → “Go to IWE (unsafe).” The warning disappears once Google verifies the app.

### Multiple accounts

You can connect multiple Google accounts (work and personal):

```
Claude, connect another Google Calendar account
```

Each account gets a nickname, such as `personal` or `work`, so you can refer to it.

### Privacy

The Integration processes calendar data through the Google Calendar API and stores OAuth tokens locally. It sends event content to the Claude API to generate the day plan. You can hide confidential events (`visibility=private`).

## Stage 6: Video Integration — connect recordings to Work Products (5 min, optional)

If you record meetings in Zoom, Telemost, or Google Meet, Claude can scan your recording folders and link videos to Work Products.

### What you get

- **Day Open** shows new video recordings and links them to Work Products.
- **Strategy Session** includes a weekly Review of all unprocessed videos.
- **Transcription** → automatic captures and ideas for posts (optional, requires whisper).

### Setup

1. Open `memory/day-rhythm-config.yaml`.
2. In the `video` section, specify your folders:

```yaml
video:
  enabled: true
  directories:
    - ~/Documents/Zoom
    - ~/Documents/Telemost
    # Add your video recording folders
```

3. Ask **“show my video recordings”** to verify. Claude runs `video-scan.sh`.

### Where to find the folders

| App | Typical location (macOS) |
|------------|----------------------|
| Zoom | `~/Documents/Zoom` |
| Yandex Telemost | `~/Documents/Telemost` or `~/Videozapisi Telemost` (transliterated examples; use the actual folder name on your computer) |
| Google Meet | Recordings in Google Drive (not local) |
| OBS | Set in OBS → Settings → Output |

### Link recordings to Work Products

The Script links videos to Work Products by file name:
- `WP-73-...mp4` → links to WP-73
- `2026-03-14-...mp4` → links by date using calendar matches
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

This is a **deliberate choice**, not a required Step. Two questions help you decide:

**1. Do you have autonomous agents?**

If you are new to IWE and only use Claude Code interactively, **you do not need this**. The scheduler stores all reports in `DS-strategy/current/` and `DS-strategy/archive/`. That is enough.

**2. Do your agents generate more than 10 files per week?**

When the Scheduler, Scout, Extractor, and other agents run daily, they create dozens of files: scheduler reports, bot QA reports, findings, and draft plans. These automatic commits clutter the Git history of DS-strategy, which should contain only **human decisions**, such as plans and approved captures.

### What Agent Workspace gives you

| Without Agent Workspace | With Agent Workspace |
|---------------------|------------------|
| Everything in DS-strategy | Separate storage for agent output |
| Mixed Git history | Clean decision history |
| 1 Repository | 2 Repositories |
| Easier to start | Easier to scale |

### Setup

```bash
bash setup/optional/setup-agent-workspace.sh
```

The Script creates a private GitHub Repository called `DS-agent-workspace` with a structure for each agent type. Scheduler Scripts such as `daily-report.sh` check for `DS-agent-workspace/.git` and start writing there automatically when it exists.

### When to add it

**Recommended path:**
1. Start without Agent Workspace (Stages 0–2).
2. Set up the Scheduler (`launchd`). Reports go into DS-strategy.
3. Once you exceed five automatic commits per day, create Agent Workspace.

## Automatic wake and sleep prevention

Agents run on a schedule. If your laptop is asleep, tasks wait until it wakes. Set up automatic wake so the plan is ready before you get up.

**macOS:**

```bash
# Wake at 3:55 every day (5 minutes before the Strategist starts)
sudo pmset repeat wakeorpoweron MTWRFSU 03:55:00

# IMPORTANT: When the laptop is plugged in, Optimized Battery Charging can
# switch it to the battery power profile. With that profile, the Mac sleeps
# even while plugged in. To prevent this:
sudo pmset -b sleep 0      # Prevent sleep on the battery power profile
sudo pmset -b standby 0    # Prevent deep standby

# Check: pmset -g custom (sleep=0 in both profiles)
# Cancel wake: sudo pmset repeat cancel
# Restore sleep: sudo pmset -b sleep 1 && sudo pmset -b standby 1
```

> **How it works:** The Mac wakes at 3:55, the scheduler starts at 4:00, and the plan is ready around 4:20. The Scripts keep the Mac awake with `caffeinate -diu`, even on the battery power profile.
>
> **Charge Limit (recommended):** Set a fixed charge limit instead of using Optimized Battery Charging (System Settings → Battery → Charge Limit → 80%). This protects the battery without unexpected power profile changes.

**Linux:**

```bash
# Wake with rtcwake (one-time, typically run from cron)
sudo rtcwake -m no -t $(date -d "tomorrow 03:55" +%s)

# Or use a systemd timer (recurring schedule)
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

> **General rule:** `strategist.sh` and `scheduler.sh` automatically prevent sleep while they run (macOS: `caffeinate -diu`; Linux: `systemd-inhibit`). On a laptop, configure only **wake** and **OS-level sleep prevention**.

## What happens next (automatically)

After installation, the System runs on its own:

| Time | Agent | What happens | Where the result goes |
|-------|-------|---------------|---------------|
| **Morning (Tue–Sun)** | Strategist | Collects yesterday's commits and creates the day plan | `DS-strategy/current/DayPlan YYYY-MM-DD.md` |
| **Morning (Mon)** | Strategist | Drafts the week plan and prepares the Session agenda | `DS-strategy/current/WeekPlan W{N}.md` |
| **Every 3 hours** | Extractor* | Checks the inbox (notes and captures) and suggests Knowledge to add to a Pack | `DS-strategy/inbox/extraction-reports/` |
| **Night (00:00)** | Synchronizer* | Runs Code Scan to review changes in downstream Repositories | `DS-strategy/current/CodeScan YYYY-MM-DD.md` |
| **Overnight (Sun → Mon)** | Strategist | Runs Week Review to summarize the week | `DS-strategy/current/WeekReport W{N} YYYY-MM-DD.md` |
| **Morning (06:00)** | Synchronizer* | Produces a Daily Report summarizing overnight tasks | `DS-agent-workspace/scheduler/reports/` (or `DS-strategy/current/` without Agent Workspace) |

> *The Extractor and Synchronizer run only if you install them (Stage 1.4).*

Telegram Note Review does not run automatically. Start it from the “Note Review” section of the day plan, ask Claude Code to review your notes in a Session, or run `note-review` from the terminal as shown below under “Run tasks manually.”

### Run tasks manually (if needed)

In the terminal:
```bash
# Create the day plan now
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh day-plan

# Run an interactive Strategy Session
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh strategy-session

# Note Review: the terminal only marks notes and suggests actions.
# Archiving and cleanup require your instruction in a Claude Code Session.
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh note-review

# Summarize the week
bash ~/IWE/IWE/roles/strategist/scripts/strategist.sh week-review

# Extractor: capture Knowledge from the current Session (use the built runtime copy, not the raw file in FMT)
bash "$IWE_RUNTIME/roles/extractor/scripts/extractor.sh" session-close

# Extractor: check the inbox
bash "$IWE_RUNTIME/roles/extractor/scripts/extractor.sh" inbox-check

# Synchronizer: show the status of all tasks
bash ~/IWE/IWE/roles/synchronizer/scripts/scheduler.sh status
```

## Daily work: three phases (ORZ)

Every Claude Code Session goes through three phases:

### Opening (automatic)
You give Claude a task. Claude checks whether the task is in the week plan. If not, it suggests adding it (WP Gate). It announces the Role, Method, and Assessment.

### Work
Claude performs the task. At each Work milestone (subtask, pattern, or decision), it captures Knowledge: *“Capture: [what] → [where]”*.

### Closing
Say **“close the session”**. Claude commits, pushes, updates Memory, and creates a Backup.

## Updates

Updates to the exocortex Template bring new Protocols, improved prompts, Skills, Scripts, and Fixes.

In the terminal:
```bash
cd ~/IWE/IWE
bash update.sh
```

The Script downloads the update Manifest from GitHub, compares it with your files, and shows what is new or different. It applies changes only after you confirm. `update.sh` updates itself every time it runs.

**What updates (platform-space):**
CLAUDE.md (§1–7), memory/ (Protocols and reference files), Role prompts and Scripts, Hooks, Skills, and setup Scripts. If a Role Script changes, the updater automatically reinstalls its `launchd` agents.

**What stays intact (user-space):**
- CLAUDE.md — a three-way merge preserves your edits in every section.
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

IWE runs mostly locally. Here is what you need to know about security.

### What stays local

| Component | Where it is stored | Does it go anywhere else? |
|-----------|-------------|------------------------|
| CLAUDE.md, memory/ | Local files | Only as part of Claude's working context |
| DS-strategy | Private GitHub Repository | Only to GitHub (private) |
| Launch agents (Strategist and others) | Local Bash Scripts | No |
| Git Repositories | Local and GitHub | Only to GitHub |

### What goes to external servers

| Component | Destination | Data |
|-----------|------|-------------|
| **Claude Code** | Anthropic API (US) | Prompts and file contents included in context. [Privacy Policy](https://www.anthropic.com/privacy) |
| **WakaTime** (optional) | wakatime.com (US) | Metadata: project and file names, languages, and times. **Not** file contents. |
| **Aisystant MCP** (knowledge base search) | Platform server (mcp.aisystant.com), OpenRouter (query embedding) | Search query text. This mode does not send your file contents unless you connect your Repositories (see §1.3c). |
| **Aisystant MCP** (with your own Repositories connected, §1.3c) | Platform server (mcp.aisystant.com), OpenRouter (content embedding) | Contents of connected Repositories, including private ones. The server uses the contents to build your personal search index. |
| **GitHub** | github.com (US) | Repository contents |

### Mac security recommendations

Before you start, check the following:

1. **Firewall** — turn it on in `System Settings → Network → Firewall`.
2. **FileVault** — enable disk Encryption in `System Settings → Privacy & Security → FileVault`.
3. **SIP** (System Integrity Protection) — leave it enabled. Check with `csrutil status` in Terminal.
4. **.gitignore** — exclude `.env`, `*.key`, `*.pem`, and `credentials.json` in every code Repository.
5. **Secrets** — store API keys in an `.env` file that Git ignores or in a password manager, **never** in code.

### What not to install

- Browsers from jurisdictions that can compel data access (check the Privacy Policy)
- Closed-source extensions with broad file system access
- Electron apps with unclear telemetry (check them with `Little Snitch` or `LuLu`, an open-source firewall)

### Self-hosted alternatives

If you work with sensitive data, consider:

| SaaS | Self-hosted alternative |
|------|------------------------|
| WakaTime | [Wakapi](https://github.com/muety/wakapi) — a full replacement on your own server |
| GitHub | [Gitea](https://gitea.io/) or [GitLab Self-Managed](https://about.gitlab.com/install/) |

## Frequently asked questions

**Do I need an Anthropic subscription?**
Yes. Claude Code requires an Anthropic subscription. Start with **Claude Pro** ($20/month). Use **Claude Max** (~$100/month) if you need higher limits.

**Can I use Qwen, Perplexity, ChatGPT (chat), or another chatbot?**
No. Chatbots and search assistants such as Qwen Chat, Perplexity, routerai.ru, and standard ChatGPT chat **do not work for this setup**. They cannot read or write files on your computer or run terminal commands. The exocortex requires an **agentic AI assistant** that can work with your file system, run commands, and retain context across Sessions.

**What are the alternatives to Claude Code?**

| Alternative | What it is | Price | Models |
|---|---|---|---|
| **Cursor** | AI IDE (replaces VS Code) | From $20/month | Claude, GPT, Cursor's own models |
| **GitHub Copilot** (Agent mode) | VS Code extension | From $10/month | Claude, GPT |
| **Cline / Roo Code** | Open-source VS Code extension | Free + API key | Any (Claude, GPT, Gemini) |
| **Aider** | Open-source CLI tool | Free + API key | Any |

> **Model requirements:** The exocortex needs a model that can follow multi-step Protocols, work with 5–10 files at once, and edit reliably. Recommended models: **Claude Opus/Sonnet**, **GPT-4o/o1**, and **Gemini 2.5 Pro**. Less capable models such as Qwen, Llama, and Mistral may lose context or skip steps. They can handle ordinary coding but are less reliable for managing the exocortex.

**Does it work on Windows?**
Partly. Individual commands work in Git Bash (included in [Git for Windows](https://git-scm.com/download/win)), but `session-guard.sh` and Sessions require WSL2. See [§ 0.0 “Windows: Git Bash and WSL2”](#00-windows-git-bash-and-wsl2). The full installation and update process on Windows is not yet verified.

**Can I work without the Strategist?**
Yes. The Strategist automates morning plans and Reviews. Claude Code, CLAUDE.md, and memory/ still work without it. You plan manually.

**What is a Pack?**
A Pack is a Domain knowledge base. Create one once you have enough captures. Start by working with `captures.md` through the Extractor.

**How do I check MCP?**
Enter `/mcp` in Claude Code. The servers should show a status of Connected. Ask “Find documents about principles.” If it does not work, run `bash IWE/setup.sh --validate` to see what fails. See step 1.3b for details.

**Is my data safe?**
DS-strategy is a private Repository. MEMORY.md is a local file. IWE does not publish anything without your knowledge. For details on what goes to external servers such as the Claude API, WakaTime, and GitHub, see [Security and privacy](#security-and-privacy).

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

# Remove Repositories (optional)
rm -rf ~/IWE/IWE
rm -rf ~/IWE/DS-strategy
```

## Next steps

| When | What | How |
|-------|-----|-----|
| After the first week | Run a Strategy Session (Monday) | Claude suggests it. |
| After two weeks | Create your first Pack (personal knowledge base) | `claude` → “Help me create my first Pack.” |
| As your setup grows | Set up the Extractor (automatic Knowledge extraction) | See [roles/extractor/README.md](../roles/extractor/README.md). |
| If you want | Set up the Synchronizer (Telegram notifications) | See [roles/synchronizer/README.md](../roles/synchronizer/README.md). |

## Additional resources

**In this Repository:**

| Document | What it covers |
|----------|-------------|
| [LEARNING-PATH.md](LEARNING-PATH.md) | The full IWE learning path: principles, Protocols, agents, Packs, and SOTA |
| [IWE-HELP.md](IWE-HELP.md) | Quick reference (FAQ and glossary) with the same information the bot provides |
| [principles-vs-skills.md](principles-vs-skills.md) | Why Skills alone are not enough: principles and the generative hierarchy |

**In the Pack (through Aisystant MCP `knowledge_search`):**

| Entity | What it covers |
|----------|-------------|
| `DP.IWE.001` | What IWE is and why it matters; five Architecture views (Systems, descriptions, Roles, Methods, Work Products); tiers and IWE perimeters |
| `DP.IWE.002` | Template and installation: prerequisites, cost, Roles, ORZ, FAQ, and security |
| `DP.EXOCORTEX.001` | Modular Exocortex: three layers, template-sync, and standard/personal |
| `DP.ARCH.002` | Tiers T0–T4, TM1–TM3, TA1–TA4, and TD1: what each tier provides |
| `DP.ROLE.001` | Full AI Role Registry (21 Roles) |

> **Need help?** Ask @aist_me_bot. It searches the Platform knowledge base (Pack).
> **Technical problem?** Open an issue: [github.com/aisystant/IWE/issues](https://github.com/iwesys/IWE/issues)

