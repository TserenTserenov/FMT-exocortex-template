---
scope: IWE
status: active
title: Connecting a New AI Agent to IWE (Vendor-Agnostic)
updated: 2026-12-08
---

# Connecting a New AI Agent to IWE

> Who this is for: a pilot who wants to connect an AI agent from **any** vendor to their fork of `IWE`. This includes Claude Code, Kimi Code, Codex, Hermes, a ChatGPT extension, or any other CLI or IDE agent that works with files and does not yet have its own guide.
> Two cases: if you **replace your primary agent** (for example, because your Claude account is blocked), start with [Switching from Claude to Another Agent](#switching-from-claude-to-another-agent). If you **add an agent alongside an existing one**, go straight to Step 1.
> Time: about 15–30 minutes, depending on whether the agent supports MCP out of the box.
> Live test on 28 July 2026: four agents (Claude, Kimi, Codex, and Hermes) worked on shared files at the same time without conflicts.

This guide gives **the agent itself**, not just the person, enough information to complete the setup without assuming any prior knowledge about the vendor.

## Switching from Claude to Another Agent

Your notes, plans, Work Products, rules, and Skills stay in your local IWE folder and in your repositories. When you switch agents, only the program that works with them changes. You lose access only to conversations that the vendor stores, for example on claude.ai.

**Step A. Choose a new agent.** Choose an agent that can read and edit files in a folder.

| Agent | How it learns the IWE rules | Where to find details |
|---|---|---|
| Codex (OpenAI): app or VS Code extension | Reads `AGENTS.md` | Step 1 below. To connect the knowledge base, see `docs/CHATGPT-CODEX-SETUP.md`, “Connecting to Codex.” |
| Kimi Code | Reads `AGENTS.md` and discovers Skills through `extra_skill_dirs` | `docs/KIMI-SETUP.md` |
| Hermes | Gets instructions through MCP (`get_instructions`). It does not read repository files on its own. | `docs/PORTABILITY.md`, Hermes section |
| Other agents that work with files (Qwen Code, Cursor, Cherry Studio, and others) | Varies. Check in Step 1. | Steps 1, 5, and 6 below |
| Anthropic models through an API intermediary (such as OpenRouter) in one of the agents above | Same as the agent you choose | This works, but per-token billing costs noticeably more than a subscription. |

If you need AI right away, including for advice while you set up the new agent, sign in to the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) with a MIM account and subscription. The chat connects to the IWE knowledge base. To give it access to your materials, type “Connect my GitHub.” It gives you a GitHub sign-in link and, if needed, a second link to install the `aisystant-knowledge` app, where you choose which repositories to connect. See section 1.3c of `docs/SETUP-GUIDE.md` for details. The chat cannot see folders on your computer or run commands or Skills. It sees only content that you have pushed to GitHub and that the service has indexed. Your plan limits the available model and request budget. The browser version is enough for advice and step-by-step help with the switch.

**Step B. Open the IWE folder with the new agent without making changes.** Agents that work with files, such as Codex and Kimi Code, need the local folder that contains your IWE Environment. If you use IWE through a desktop program, the folder already exists. Open it. If you only use the claude.ai chat and keep your records in GitHub, ask the agent to clone your repository or repositories, then open the cloned folder. If you are using only the browser version for now, you do not need to clone anything. Start with this request: “Read `AGENTS.md` and `CLAUDE.md` at the root. Do not change anything. Explain how you plan to work here.” Use Step 1 below to verify the setup.

**Step C. Make it your primary agent.** If the agent answers the request from Step B and you are satisfied with its explanation, ask it to follow Steps 1, 5, and 6 of this guide. Tell it explicitly that it is now your primary agent. You only need Steps 2–4 (file coordination and attribution) if several agents work in parallel.

**First day with the new agent.** IWE capabilities by agent, as of 1 December 2026:

| Capability | Claude Code | Codex | Kimi Code |
|---|---|---|---|
| Common IWE rules | Yes | Yes, from `AGENTS.md` | Yes, from `AGENTS.md` |
| Accumulated Memory (`memory/`) | Yes, reads it automatically | Reads the pointer at the start of a Session, as instructed in `AGENTS.md`. It can add to Memory after you run the first-day command below (tested on a small sample on 8 December 2026). | Does not load it automatically. Ask it to read `memory/MEMORY.md`. |
| IWE Skills | All | Automatically loads Skills that list `codex` in the `runs_on` header field (Step 5). | Available after you configure `extra_skill_dirs` (`docs/KIMI-SETUP.md`). |
| Safety checks: block irreversible commands and reads of secrets, protect Platform files, and allow commits only in an open Session | Yes | Yes, after you grant two permissions. For the readiness check, see “Safety Checks” in `docs/CHATGPT-CODEX-SETUP.md`. | Available after you run the setup command. Does not check MCP calls or SQL involving personal data. See “Safety Checks” in `docs/KIMI-SETUP.md`. |
| Own name in the Session Guard (Day Open and Day Close markers) | Yes | Yes, from `.codex/config.toml` | Only if you set `export IWE_AGENT=kimi` in the terminal before starting Kimi. Otherwise, the Session Guard treats it as Claude Code. Kimi has no conversation ID, so the `day-close` Skill does not clear Kimi’s Day Close marker (step 10d). Clear it yourself: `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-close --agent kimi`. If Kimi runs without `IWE_AGENT=kimi`, use `claude-code` instead of `kimi`. Clear the Day Open marker the same way, using `day-open`. While a day marker remains, Kimi’s commit check allows commits without a Work Product Session. See `docs/KIMI-SETUP.md` for details. |
| Day Open and Day Close | Yes | The Skills run to completion and set and clear Codex’s own day markers (live test on a separate installation on 30 November 2026). A clean Day Close is not yet confirmed: the verification in that test found missed steps. | No live test yet. |
| Close verification by a Verifier that did not run the close | Uses a helper with a fresh context. | Uses the fallback `scripts/close_verify_fallback.py`: a second installed agent from another vendor verifies the close. When the `--closer` argument names the agent that ran the close, as in the `day-close` command, a same-vendor Verifier produces a verdict marked as weakly independent. | Uses the same fallback. No live test yet. |
| Scheduled Roles (strategist, extractor) | Yes | No. The Roles call `claude` by default. Pointing `AI_CLI` to Codex is untested. | No, for the same reason. |

On the first day:
- **Codex: enable the safety checks first.** Grant the two permissions and run the readiness check in “Safety Checks” in `docs/CHATGPT-CODEX-SETUP.md`. Without the permissions, Codex skips the checks without warning. Then ask it to run `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" whoami`. Expect `agent: codex`.
- **When Codex reads your Memory, it sends that content to OpenAI.** Review `memory/MEMORY.md` and the records it links to. Move anything the new vendor does not need to see out of `memory/`. Claude Code also loses access to those records.
- **Codex: allow it to add to Memory.** The Memory folder is outside the workspace, so Codex has read-only access unless you grant write permission. From the workspace, run `bash IWE/setup/install-codex-memory.sh --workspace .` in a regular terminal and restart Codex. The command adds one path to the workspace’s `.codex/config.toml`. Codex can then edit any file in the Memory folder, including Protocol files. If you already have custom sandbox settings, the command does not grant access. It reports “Memory access was not enabled” and shows what your file needs to contain. If your file already contains the required settings, no change is needed, even if the command reports the same message again. This works only in a trusted project. After you run the command, IWE updates treat the Configuration file as yours and do not replace it.
- **Day Open and Day Close.** In Codex, say “Run Day Open” or “Run Day Close.” Codex already has the `day-open` and `day-close` Skills. In Kimi and other agents, say “Read `.claude/skills/day-open/SKILL.md` and follow its steps in order. Do not skip any. At the end, list the steps you completed.” For Day Close, use `.claude/skills/day-close/SKILL.md` instead.
- **Kimi: enable the safety checks** with the command in “Safety Checks” in `docs/KIMI-SETUP.md`. Installation does not enable them.
- **If safety checks are not available or enabled (other agents, or Kimi without the command), review changes yourself.** Before each push, ask the agent to show which files changed. Do not let it delete files or edit `.claude/hooks/`, `.codex/`, or `.claude/settings.json` without your explicit approval.
- **If the agent skips a step, add a rule for it** in `extensions/` rather than just fixing the current instance.

**Step D. Verify Day Open and Day Close independently during the first week.** A different model follows instructions differently and may skip steps it considers optional. Use a Verifier that did not run the steps. If you have only one agent, connect the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) to your GitHub account by typing “Connect my GitHub” in the chat. Run Day Close with your new primary agent. After it pushes the records to GitHub, tell the browser version: “Read the Day Close Protocol and my records for today. Check whether I completed every step in the Protocol. Do not change anything. List any missed steps or discrepancies.” The browser version sees only what you push, not the work on your computer. If you have a second agent from a different vendor, open it in the same folder and give it the same request. For example, let Codex run Day Close and Kimi verify it. Record any missed steps in the new agent’s rules in `extensions/`.

## What You Get

- The new agent reads `AGENTS.md` when it opens the repository and applies the common IWE rules.
- If the agent edits repository files at the same time as other agents, it coordinates through a shared Local Lock Gateway so that it does not overwrite their changes.
- The agent’s commits show who changed what.

## Step 1. Read AGENTS.md

The `AGENTS.md` file at the repository root contains the minimum rules that all agents working with files must follow, regardless of vendor. Most modern CLI agents (Claude Code, Codex, Kimi, and Cline) read it automatically when they open the directory. They need no extra setup.

**Check:** Open the repository with the new agent and ask it directly: “Did you read `AGENTS.md` at the repository root? List three rules from it.” If the agent cannot answer, check whether it can automatically read instruction files at the repository root. Some vendors require a separate setting. Search the agent’s documentation for “project instructions,” “system prompt from file,” or “AGENTS.md support.”

### 1.1. If the Agent Does Not Load Instructions Automatically (Tested with Hermes)

Some agents, including Hermes, never read `AGENTS.md` automatically and have no setting for it. They consistently answer “no” to the check above. Do not look for a hidden flag. Instead, give the agent this first message:

> Read `AGENTS.md` at the repository root and follow its rules. Confirm that you read the file and list three rules from it.

The agent usually follows the rules for the rest of the Session without reminders. It retains the instructions within the Session, but you need to ask it to read the file again in a new Session. If the repository contains multiple `AGENTS.md` files, the more specific file deeper in the directory tree takes precedence, just as it does for agents that load instructions automatically.

## Step 2. Decide Whether You Need File Coordination

Use file coordination if another person or agent might work on the same repository files at the same time. This includes a person working alongside Claude or several CLI agents working in parallel.

If the agent works alone and never shares files with others, skip Steps 3–4 and go straight to Step 5.

## Step 3. Connect the Agent to the Local Lock Gateway

IWE uses a local MCP server (`DS-MCP/local-gateway`) to manage shared file locks. Any agent that supports MCP (Model Context Protocol) as a client can connect to it.

### 3.1. Check Whether the Agent Supports MCP as a Client

Check the agent’s documentation or ask the agent: “Can you connect to external MCP servers as a client? Can you pass environment variables when you start a server?”

If so, the agent usually provides a subcommand such as `<agent> mcp add` or a Configuration file (`config.toml`, `config.yaml`, or `settings.json`) where you can add an MCP server entry.

### 3.2. Find the Local Lock Gateway Startup Command

If your repository’s `.mcp.json` already contains an `iwe-local-gateway` entry, copy `command` and `args` from that entry. This is the quickest option.

If the entry is missing, the gateway is probably not installed. It is a separate dependency with its own release cycle, not a built-in part of the Template. Install it:

```bash
bash setup/optional/setup-local-gateway.sh
```

The Script clones the gateway at a pinned version, builds it, starts the daemon, and prints a `command`/`args`/`env` block for `.mcp.json`. Use it in Step 3.3 below. The block points to `proxy.js` with `node <absolute-path-to-your-IWE>/DS-MCP/local-gateway/dist/proxy.js`.

**Important:** The printed block sets `env.IWE_AGENT_ID` to the agent that runs the Script (or to `claude-code` by default). When you register **a second or subsequent agent**, replace this value with a unique name for each agent (see Step 3.3 below). If two agents share the same `IWE_AGENT_ID`, lock coordination fails without warning.

### 3.3. Register the Agent with a Unique IWE_AGENT_ID

Set each agent’s unique identifier through the `IWE_AGENT_ID` environment variable. The Local Lock Gateway uses it to tell which agent holds a file lock. Use a short name without spaces, such as `codex`, `hermes`, `kimikode`, or `chatgpt`.

**General registration syntax (replace the placeholders for your agent):**

```
<agent-command> mcp add iwe-local-gateway --env IWE_AGENT_ID=<unique-agent-name> -- node <path-to-proxy.js>
```

**Three tested examples** (the registration syntax varies, but the principle is the same):

```bash
# Codex (standard --env flag for stdio MCP servers)
codex mcp add iwe-local-gateway --env IWE_AGENT_ID=codex -- node /path/to/IWE/DS-MCP/local-gateway/dist/proxy.js

# Hermes (separate --command/--args/--env flags)
hermes mcp add iwe-local-gateway --command node --args /path/to/IWE/DS-MCP/local-gateway/dist/proxy.js --env IWE_AGENT_ID=hermes

# Kimi (uses the MCP client Configuration file rather than a CLI subcommand; see docs/KIMI-SETUP.md)
```

If your agent has neither an `mcp add` subcommand nor an MCP client Configuration file, it **does not support MCP as a client**. You cannot configure it to coordinate files through the Local Lock Gateway. Limit setup to Step 1 (reading AGENTS.md). Tell the user about the limitation rather than inventing a workaround.

### 3.4. Verify Registration

```bash
<agent> mcp list
```

Look for `iwe-local-gateway` in the output. If the agent can call MCP tools directly from chat, call `gateway_status`. If no agent holds a file lock, the response includes `locks: []`, an empty list of active locks.

## Step 4. Configure Commit Attribution

Add this trailer in the agent’s Configuration or pass it with a flag when committing:

```
Co-Authored-By: <Agent name> <noreply@vendor-domain>
```

For example:
- `Co-Authored-By: Codex <noreply@openai.com>`
- `Co-Authored-By: Hermes <noreply@aisystant.com>`
- `Co-Authored-By: Kimi <noreply@moonshot.cn>`

If you are not sure which vendor domain to use, use the agent product’s official domain. On the first real commit, check that the email address does not look like spam or cause errors in the repository’s Git Hooks.

## Step 5. Point the Agent to IWE Skills (Optional)

If the agent has a way to discover extra instructions or Skills, similar to Claude Code’s `.claude/skills/`, point it to your repository’s `.claude/skills/` directory. For an example, see how Kimi uses `extra_skill_dirs` in `~/.kimi/config.toml` in `docs/KIMI-SETUP.md`.

If the agent has no such mechanism, skip this step. The agent can still do the rest of its work.

**Codex.** Codex only reads Skills from `.agents/skills` in the IWE workspace. When you install or update the Template, it creates one symlink there for each Skill that lists `codex` in the `runs_on` header field. It does not create copies. Edit each Skill in one place: `.claude/skills`. Codex does not get Skills that depend on Claude Code-only capabilities until they have a fallback. Close verification by a helper with a fresh context has a fallback (`scripts/close_verify_fallback.py`), so Codex gets `run-protocol` and `day-close` (live tests on 26 and 30 November 2026). Codex gets Week Close and Month Close only after they pass their own live tests.

To rebuild the symlinks manually, for example after editing `runs_on` in your own Skill:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

Run the command from the Template folder. In the output, `link` means the Script creates a symlink, and `unlink` means it removes one. `CONFLICT` means your file or folder already occupies the target location; the Script leaves it alone. `REFUSED` means the operating system prevents symlink creation. This can happen on Windows when Developer Mode is off. Go to Settings → Privacy & security → For developers, turn it on, and run the command again. The Script has no copy mode. It manages symlinks from `.agents/skills` to Skill folders in `.claude/skills`. Do not add your own symlink there: the next update removes it and reports `unlink`. The Script does not publish a Skill if its folder is itself a symlink that points outside `.claude/skills`.

**Old Skill copies instead of symlinks (request #1878).** If you previously copied Skill folders into `.agents/skills`, a `CONFLICT` line reports whether each copy matches the Skill in `.claude/skills` (`same as`) or differs from it (`differs from`). The `HINT` line lists those copies. The Script leaves them in place because they may contain your edits. To replace the copies with symlinks:

1. Check the differences: `diff -r ~/IWE/.agents/skills/day-close ~/IWE/.claude/skills/day-close`. If the copy contains your edits, move them into your own Skill (or into `extensions/` for your own rules) before replacing the copy.
2. Run a dry run to preview the changes without making them: `python3 scripts/skill_links.py --workspace ~/IWE --adopt day-close --dry-run`. Repeat `--adopt` to select several copies, or use `--adopt-all` to select all of them.
3. Run the same command without `--dry-run`. The Script moves each selected copy in full to `~/IWE/.backups/skill-copies/codex-<timestamp>/<name>` and creates a symlink in its place. It leaves the other copies unchanged. The `ADOPTED` line shows the Backup folder.
4. To restore a copy, remove the symlink and move the folder back: `rm ~/IWE/.agents/skills/day-close && mv ~/IWE/.backups/skill-copies/codex-<timestamp>/day-close ~/IWE/.agents/skills/`.

For Kimi Code, follow the same process with `--agent kimi` (folder `.kimi-code/skills`). The Script never moves files or symlinks that point elsewhere. It refuses to move a copy if `.backups` is a symlink. If it cannot create the new symlink, it puts the copy back. If it cannot read a copy, it reports `cannot be compared with`. Compare that copy yourself. The Script does not report or touch copies of Skills that no longer list the agent in `runs_on`. The agent still sees those copies. Remove them yourself if you no longer need them.

**DeepSeek Harness.** If DeepSeek Harness is installed (`~/.dsh/profiles` exists), the Template installer and updater create symlinks in `.dsh/skills` in the IWE workspace. They link the same set of Skills as for Codex. The DSH documentation says both the desktop app and the CLI read this folder. A live test confirms this for the desktop app. Open the IWE workspace itself in DSH. DSH searches for Skills relative to the nearest directory with `.git` at or above the folder you open. If it finds no `.git`, it uses the open folder itself. According to the DSH documentation, if a Skill appears in both `.dsh/skills` and `.agents/skills`, DSH shows it once. To rebuild the symlinks manually, run `bash setup/install-dsh-skills.sh --workspace ~/IWE` from the Template folder.

### Moving IWE Skills to Codex: Step-by-Step Instructions (Version 2)

These instructions are for people who already have IWE and Codex on the same computer, either in the ChatGPT app or as a VS Code extension. You do not need Claude. Version 2 applies to Templates that contain `scripts/skill_links.py` and `scripts/close_verify_fallback.py`. When the steps change, the version number increases and `CHANGELOG.md` gets a new entry.

**Step 1. Open Terminal.** Press Cmd+Space, type `Terminal`, and press Enter. A window opens with a blinking prompt. In VS Code, use Terminal → New Terminal. Paste this command into the window and press Enter:

```bash
cd ~/IWE/IWE
```

If the prompt returns without a message, the command succeeds. “No such file or directory” means the Template is in a different folder. Change to the folder where you installed it.

**Step 2. Create the Skill symlinks.** In the same window, paste this command and press Enter:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

The output includes lines such as `link: <skill name>` and ends with a summary such as `skill links: 34 new, 0 kept, 0 removed, 0 conflicts, 0 refused`. The step succeeds if the summary shows `0 conflicts` and `0 refused`. Otherwise, see the descriptions of `CONFLICT` and `REFUSED` above.

**Step 3. Check that the symlinks exist.** In the same window, paste this command and press Enter:

```bash
ls ~/IWE/.agents/skills
```

The list should include `think`, `archgate`, `decompose`, `run-protocol`, `wp-new`, `day-open`, and `day-close`. It is normal for the Template author’s Skills and the untested `week-close` and `month-close` Skills to be absent.

**Step 4. Go to the IWE workspace and start Codex.** In the same window, paste the first command and press Enter:

```bash
cd ~/IWE
```

Then paste the second command and press Enter again:

```bash
codex
```

Codex opens with an input field at the bottom. If you see “command not found,” the `codex` command is not available in Terminal. Open Codex from the ChatGPT app and select the IWE workspace there. In VS Code, open the IWE folder (File → Open Folder) and open the Codex panel on the left. Paste this request into the input field and press Enter:

```text
Read the Skill in .agents/skills/think/SKILL.md and use it to decide whether to store a program's settings in a file or in a database. Show the steps of the Method.
```

The step succeeds if the answer has five headings in this order: Abduction, Deduction, Induction, Audit, Decide. If the headings are missing, check the Codex version by running this command in Terminal, not in Codex:

```bash
codex --version
```

Include the version and the Codex response when you file an issue in the Template repository.

**Step 5. Close a Session without Claude.** Codex does not have the helper with a fresh context that `run-protocol` starts. At the final step of the close, a second agent verifies the result in a separate process through `scripts/close_verify_fallback.py`. You need a second agent already connected to IWE, such as Kimi. In Codex, say “Close the Session using the `run-protocol` Skill.” Codex reads the “Fallback” paragraph in Step 4 of the Skill and runs the check. The step succeeds if Codex shows a `pass` verdict or a `fail` verdict with a list of findings, without silently skipping anything. Exit code `23` means Codex blocks network access or prevents the second agent from starting. Grant permission in Codex or close the Session from a regular terminal. The same paragraph in the Skill explains the other exit codes.

**Kimi Code in the terminal (optional).** Kimi Code reads `.claude/skills` on its own. To limit it to shared Skills, run this command in Terminal from `~/IWE`:

```bash
kimi --skills-dir .agents/skills
```

Kimi opens with an input field. This setup is untested with the Kimi Code extension in VS Code.

**Untested in Version 2:** Windows (requires Developer Mode, see above), Codex versions other than 0.169, the Kimi Code extension in VS Code, and Week Close and Month Close (`week-close`, `month-close`) in Codex.

## Step 6. Connect to Aisystant MCP (Agents Other Than Claude)

> Claude Code connects to the Aisystant knowledge base through `claude.ai` connectors (`docs/SETUP-GUIDE.md`, Step 1.3b), which have their own browser setup page. Other agents, such as Hermes, connect directly through their own MCP client without `claude.ai`. This step covers those agents. For ready-to-use, step-by-step prompts for ChatGPT (including workplace Business or Enterprise accounts) and local Codex, see `docs/CHATGPT-CODEX-SETUP.md`.

### 6.1. Check the MCP Configuration

If your repository’s `.mcp.json` already has an `iwe-knowledge` entry, the installer (`setup.sh`) creates it during setup. Open the file and check `url` and `headers`:

- If you see `Authorization: Bearer ...`, authorization uses a previously issued pass (`IWE_ICT_TOKEN`). The bot no longer issues new passes. You do not need a browser. Go to Step 6.3.
- If there is no header, the server uses OAuth2. Authorization happens on the agent’s first actual request to the server, not during `setup.sh`.

### 6.2. OAuth2 Authorization: What to Check

When the agent’s MCP client first contacts `iwe-knowledge`, the server requests OAuth2 authorization. This opens your system’s **default browser**, which is not necessarily the browser you usually use.

**Before you connect the agent, make sure you are signed in to your Aisystant account in the default browser.** If not, sign in first or temporarily switch your default browser to one where you are already signed in. Otherwise, authorization opens with no active Session or with the wrong account, and you need to try again after signing in.

### 6.3. Verify That MCP Tools Are Available

Ask the agent directly, using the terms it uses for tools: “Which MCP tools can you access? Do any of them search the knowledge base?” If the agent can call tools directly, ask it to search the knowledge base. Check that it returns actual documents, not a connection error.

### 6.4. Troubleshooting

| Problem | Solution |
|----------|---------|
| The browser does not open automatically (headless or remote Session) | Copy the authorization URL from the agent’s output and open it manually on any device with a browser and internet access. |
| Authorization succeeds under the wrong account | Sign out of the other Aisystant account in your default browser and repeat Step 6.2. |
| The agent does not support MCP as a client | The agent cannot connect to the knowledge base this way. See Step 3.1. The same limitation applies here. |

## Verify the Connection (Smoke Test)

### Codex Calls Kimi or Claude as a Peer Partner

You only need this step when Codex starts `kimi-peer-adapter.sh` or
`claude-peer-adapter.sh` as a child process. You do not need to change the Codex
sandbox to run Kimi or Claude on its own.

By default, the local Codex sandbox blocks outbound network access and writes
outside the workspace. Both restrictions matter. Kimi writes state to
`~/.kimi`. Claude writes state to `~/.claude` and `~/.claude.json`. Both clients
call their own APIs. These permissions are sufficient for Kimi, but Claude on
macOS may also need access to the Keychain. It can store existing credentials
there, where a sandboxed child process cannot access them. In your user
`~/.codex/config.toml`, keep root-level keys above the first TOML section and add
these permissions:

```toml
approval_policy = "on-request"
sandbox_mode = "workspace-write"

[sandbox_workspace_write]
network_access = true
writable_roots = [
  "<HOME_DIR>/.kimi",
  "<HOME_DIR>/.claude",
  "<HOME_DIR>/.claude.json"
]
```

If you use `setup/install-codex-memory.sh` to give Codex access to Memory, add
the Memory folder path to this list too. The command prints the path. Then run
the command again so that it removes the section it added to the project
settings. The project list replaces this list rather than merging with it.

Replace `<HOME_DIR>` with the actual home directory. TOML does not expand
`$HOME`, so the literal `"$HOME/.kimi"` does not work here. Keep existing
root-level keys such as `model` and `model_reasoning_effort` above
`[sandbox_workspace_write]`. Otherwise, TOML treats them as keys in that section.

**Make an explicit security decision:** In Codex 0.146.0,
`sandbox_workspace_write.network_access = true` grants outbound network access
to all commands in the sandbox. This version does not accept
`[features.network_proxy]`. Do not copy settings from a newer schema without
checking them against the installed binary. Any command in the sandbox, not
just a call to Kimi or Claude, can use the outbound network. An agent tool
running in the sandbox can send data to any external host. If that level of
network access is unacceptable, run the peer Session from a separate trusted
terminal instead of weakening the sandbox.

If Claude responds with `Not logged in · Please run /login` inside the sandbox,
do not start sign-in again automatically. First run the same adapter from a
regular terminal. On macOS, this message typically means the sandboxed process
cannot access the Keychain, not that the credentials are gone. Unless the
installed Codex version offers scoped Keychain access, use a trusted external
executor or a separate terminal for Codex-to-Claude calls, with the same
minimal text Projection. Do not enable `danger-full-access` just to work around
this issue.

After saving the Configuration, fully restart Codex or VS Code and check the
settings:

```bash
codex debug models
codex doctor
```

Then make a short live call to Kimi through the adapter. Test Claude inside the
sandbox first. If the Keychain blocks access, try again from a trusted terminal.
Successful Configuration checks do not replace actual responses from Kimi and
Claude.

Run these checks on a small real task:

1. **The agent can see AGENTS.md.** Ask the agent directly as described in Step 1.
2. **If you configured gateway coordination,** `<agent> mcp list` shows `iwe-local-gateway`.
3. **Make an actual file edit under a lock** (only if you configured coordination):
   - Ask the agent to call `acquire_file_lock` on a test file, make a small edit, commit with the correct trailer, and call `release_file_lock`.
   - Check the commit with `git log -1 --format="%H %s%n%b"`. It should contain `Co-Authored-By` with the correct name and domain.
   - Check that the agent releases the lock. A `gateway_status` call should show `locks: []` again.

If any check fails, do not use the agent for coordinated file work until you find the cause. An agent that commits without attribution or fails to release locks creates confusion for other agents in the repository.

## How This Differs from Orchestrating an Agent as a Peer Partner

Do not confuse this setup with a wrapper adapter (`*-peer-adapter.sh`), where one agent calls another as a subordinate Peer partner in a headless process during a peer Session. One agent drafts, the other critiques, and the first agent controls the conversation. In that scenario, the calling agent orchestrates the called agent. They are not independent MCP clients coordinating as equals through file locks. The setup in this guide makes the new agent an independent participant in the repository, not a child process of another agent.

## If Something Does Not Work

1. Check that the path to `proxy.js` in the registration command is absolute and matches the location of your `DS-MCP/local-gateway` clone.
2. Check that `IWE_AGENT_ID` in the registration command is unique. Run `<agent> mcp list` for each agent you already connected.
3. If the agent does not support MCP as a client, it cannot participate in file coordination. Use only Step 1 (AGENTS.md).
4. Check the `gateway_status` output. A stale lock (`locks` remains nonempty for a long time) usually means the previous agent did not call `release_file_lock` after committing.
5. An error such as “connect ECONNREFUSED” when calling gateway tools usually means the daemon is not running. Run `bash setup/optional/setup-local-gateway.sh` again. The Script checks the daemon and starts it if necessary.

## Related Documents

- `AGENTS.md` — common rules for all agents.
- `setup/optional/setup-local-gateway.sh` — gateway installation: clone, build, and start the daemon.
- `docs/KIMI-SETUP.md` — Kimi Code setup details, including a full example of Step 5.
- `docs/CHATGPT-CODEX-SETUP.md` — ready-to-use prompts for connecting ChatGPT and Codex to Aisystant MCP (Step 6).
- `docs/inter-agent-handoff.md` — passing context between agents without a shared gateway.
- `memory/agent-vendor-connect-pattern.md` — a short technical reference for the same pattern, written for agent Memory rather than as a step-by-step guide for people.

