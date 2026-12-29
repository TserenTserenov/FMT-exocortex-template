# Quick start: from zero to your first session in 15 minutes

> **Who this is for:** You already have Git, Node.js, GitHub CLI, and Claude Code CLI installed.
> If any are missing, start with [Phase 0 of the SETUP-GUIDE](SETUP-GUIDE.md).
> Not using macOS or Claude Code? → **[PORTABILITY.md](PORTABILITY.md)**

---

## 1. Fork and install (5 min)

> A **terminal** is a program where you enter text commands.
> - **macOS:** `Cmd + Space` → type `Terminal` → press Enter. Or go to Finder → Applications → Utilities → Terminal.
> - **Windows:** Install [WSL](https://learn.microsoft.com/en-us/windows/wsl/install) first. Then open Start → type `Ubuntu` → press Enter.

The `~/IWE` folder is your workspace. It contains all your IWE repositories. Open this folder in VS Code.

```bash
mkdir -p ~/IWE && cd ~/IWE
gh repo fork iwesys/IWE --clone
cd IWE
bash setup.sh
```

The script asks for:

- **GitHub username** — your username on GitHub. It appears in the top-right corner of github.com after you sign in. Example: `ivan_petrov`
- **Time zone** — enter a value such as `Europe/Moscow` (Moscow), `Europe/Minsk` (Minsk), `Asia/Novosibirsk` (Novosibirsk), or `Asia/Yekaterinburg` (Yekaterinburg). If you do not know your time zone, ask AI.

Press Enter for the remaining questions.

If anything is unclear, open claude.ai in another browser window and ask.

**Check the installation:**
```bash
ls ~/IWE/CLAUDE.md && echo "OK: CLAUDE.md is in place"
ls ~/IWE/DS-strategy/ && echo "OK: DS-strategy is ready"
```

---

## 2. Open Claude Code (1 min)

**Recommended: VS Code**

1. Install [VS Code](https://code.visualstudio.com) if you do not already have it.
2. In VS Code, press `Cmd+Shift+X` (macOS) or `Ctrl+Shift+X` (Windows). Find and install the **Claude Code** extension from Anthropic.
3. Select `File → Open Folder` and choose `~/IWE`.
4. Press `Cmd+Shift+P` (macOS) or `Ctrl+Shift+P` (Windows), type **Claude Code: Open**, and press Enter.

The Claude chat panel opens on the right. This is where you work with Claude.

**Alternative: terminal**
```bash
cd ~/IWE
claude
```

---

## 3. Run your first session (10–30 min)

**Make sure VS Code is open with the ~/IWE folder:**

1. Start VS Code.
2. Select `File → Open Folder` and choose `~/IWE`. On macOS and Linux, `~` means your home folder. On Windows, enter `C:\Users\your-name\IWE`.
3. If you do not see the Claude Code panel, press `Cmd+Shift+P`, type **Claude Code: Open**, and press Enter.
4. The chat panel opens at the bottom or on the right. Use its input field to talk to Claude.

In the chat input field, type:

> **Let us run our first strategy session**

You can also enter `/strategy-session` or say “let us do some strategizing,” “strategy session,” or “start a strategy session.”

If Claude asks for permission to read files, click **Allow**. Claude needs to read the settings and notes in `~/IWE`.

Claude reads CLAUDE.md and memory/, then guides you through these steps, pausing after each one:

1. **Organize what you already have** — if you add your projects and notes, Claude groups them and asks whether it understood them correctly. If you have no notes, this step takes one line.
2. **Goals** — who do you want to be in a year? What do you want to learn?
3. **Dissatisfactions** — what is getting in the way? Where is the gap?
4. **First WeekPlan** — list tasks for the week and allocate time to them, starting with existing commitments.
5. **Update MEMORY.md** — add the work products to the table.
6. **Finish** — save a record of the session.

The more material you bring, the longer the first step takes. If you have a lot of material, Claude suggests organizing it in a separate conversation.

**Result:** Completed files in `DS-strategy/`:
- `docs/Strategy.md` — your strategy
- `docs/Dissatisfactions.md` — your dissatisfactions
- `current/WeekPlan W{N}...md` — your WeekPlan

> **For T4+ developers:** Start at `docs/developer/`. In 10 minutes, you can understand the IWE development pipeline and complete your first task.

---

## 4. Start working

Tomorrow morning, Claude acts as the strategist and prepares a DayPlan for you. Or ask now:

> **Open the day**

Claude gathers information from all your repositories, your calendar, and your notes, then proposes a plan.

Each work session follows the **ORZ** protocol:

| Phase | What happens | What you do |
|--------|---------------|------------|
| **Opening** | Claude checks the plan and identifies the task | Name the task, then agree on an approach with Claude |
| **Work** | Claude captures valuable knowledge as you work | Work as usual |
| **Closing** | Claude records the result and updates the plan | Say “close the session” |

---

## 5. Continue from your phone (Remote Control)

Your computer session does not have to end when you step away from your desk.

**Connect:**
1. In the terminal where Claude Code is already running, enter `/remote-control`. Or start a session with `claude --remote-control`.
2. A link and a QR code appear. Scan the code with the Claude app on your phone or open the link in a browser.
3. If you sign in to claude.ai with the same account, the app may offer to open the running session without a scan.

**What you get:** Your phone gives you a remote view of the same session, with the same repositories, memory, and history. It mirrors the session rather than creating a copy. If the process stops on your computer, there is nothing to connect to.

**When to use it:** Step away from your desk in the middle of a task and use your phone to check progress, agree on the next step, or give Claude further direction.

**Important limitation:** You need a Claude Max plan, and your computer must stay on and awake, even when the laptop lid is closed. Use an “always on” power setting if needed.

**To work from your phone without your computer** (for example, if you use a new device, your computer is off, or you only need one repository), use **claude.ai/code** instead of Remote Control. It works with the standard Pro plan but does not carry over your accumulated memory and supports only one repository per session. Details → [BROWSER-CI-TEMPLATE.md](BROWSER-CI-TEMPLATE.md).

---

## What is next

| When | What to do | How |
|-------|-----------|-----|
| **Right away** | Try a method on one of your own tasks | Send Claude `/onboarding` or ask “Where do I start?” In one conversation, you work through your task using a method from the Method Library and get a before-and-after summary. |
| **Right away, if needed** | Continue your session from your phone | [Section 5 above](#5-continue-from-your-phone-remote-control) — Remote Control (requires Claude Max) |
| **After a day** | Connect your Telegram notes | Use the platform's Telegram bot ([how to find it](SETUP-GUIDE.md)). You need your own account. Send `.note text`. |
| **After a week** | Connect WakaTime for time tracking | Tell Claude: `/setup-wakatime` |
| **Once you are comfortable** | Set up the background assistants: the Extractor (adds knowledge to the knowledge base) and the Synchronizer (handles scheduling and notifications) | `bash roles/extractor/install.sh` |
| **When you want to go deeper** | Explore the IWE architecture | [LEARNING-PATH.md](LEARNING-PATH.md) |

---

> **Stuck?** Send Claude `/help` or see [IWE-HELP.md](IWE-HELP.md).
> **Full setup** from scratch, including Git, Node.js, and VS Code: [SETUP-GUIDE.md](SETUP-GUIDE.md).
> **Using a browser (claude.ai) without VS Code?** IWE works there too. Paste the instruction template from [BROWSER-CI-TEMPLATE.md](BROWSER-CI-TEMPLATE.md).
> **What is IWE for?** Ask Claude: “What is IWE for?”

