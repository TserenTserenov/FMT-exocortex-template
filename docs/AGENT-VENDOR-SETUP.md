---
scope: IWE
status: active
title: Connecting a new AI agent to IWE (vendor-agnostic)
updated: 2026-12-08
---

# Connecting a new AI agent to IWE

> Who this is for: a pilot who wants to connect an AI agent from **any** vendor to their fork of `IWE`. This includes Claude Code, Kimi Code, Codex, Hermes, a ChatGPT extension, or any other CLI or IDE agent that works with files and does not yet have its own guide.
> Two cases: **you are replacing your primary agent** (for example, because your Claude account is blocked) — start with [“Switching from Claude to another agent”](#switching-from-claude-to-another-agent); **you are adding an agent** alongside one that already works — go straight to Step 1.
> Time: about 15–30 minutes, depending on whether the agent supports MCP out of the box.
> Live test (28 July 2026): four different agents (Claude, Kimi, Codex, and Hermes) work on shared files at the same time without conflicts.

**The agent itself**, not just a person, can read this document and complete setup without assuming any prior knowledge of the vendor.

## Switching from Claude to another agent

Your notes, plans, Work Products, rules, and Skills stay in your IWE folder and repositories when you switch agents. Only the program that works with them changes. The only thing you lose is the conversation history stored by the vendor, for example on claude.ai.

**Step A. Choose a new agent.** You need an agent that can read and edit files in a folder.

| Agent | How it learns the IWE rules | Where to find details |
|---|---|---|
| Codex (OpenAI): app or VS Code extension | Reads `AGENTS.md` | Step 1 below. To connect the knowledge base, see “Connecting to Codex” in `docs/CHATGPT-CODEX-SETUP.md` |
| Kimi Code | Reads `AGENTS.md` and finds Skills through `extra_skill_dirs` | `docs/KIMI-SETUP.md` |
| Hermes | Gets instructions through MCP (`get_instructions`). Does not read repository files on its own | Hermes section in `docs/PORTABILITY.md` |
| Other agents that work with files (Qwen Code, Cursor, Cherry Studio, etc.) | Varies by agent. Check with Step 1 | Steps 1, 5, and 6 below |
| Anthropic models through an API intermediary (such as OpenRouter) in one of the agents above | Follows the behavior of the agent you choose | Works, but per-token billing costs noticeably more than a subscription |

If you need AI right away, including for advice while you set up a new agent, use the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) and sign in with a MIM account with a MIM subscription. This chat connects to the IWE knowledge base. To let it see your materials, enter “Connect my GitHub.” It provides a GitHub sign-in link and, if needed, a second link to install the `aisystant-knowledge` app, where you choose which repositories to share. See Section 1.3c of `docs/SETUP-GUIDE.md` for details. The chat cannot see folders on your computer or run commands or Skills. It only sees material that you push to GitHub and that the service indexes. Your plan limits the model and query budget. This is enough for advice and step-by-step help with the switch.

**Step B. Open the IWE folder with the new agent without making edits.** Agents that work with local files, such as Codex and Kimi Code, need the folder that contains your Environment. If you use IWE through a program on your computer, open your existing folder. If you only work in the claude.ai chat and keep your records in GitHub, ask the agent to clone your repository or the repositories that make up your Environment. Then open the cloned folder. If you are staying with the browser version for now, you do not need to clone anything. Start by asking: “Read `AGENTS.md` and `CLAUDE.md` at the repository root. Do not change anything. Explain how you will work here.” Use Step 1 below to check the answer.

**Step C. Make it your primary agent.** If the response from Step B meets your expectations, ask the agent to complete Steps 1, 5, and 6 of this document. Tell it explicitly that it is now your primary agent. You only need Steps 2–4 (file coordination and attribution) if several agents work in parallel.

**First day with the new agent.** IWE features by agent (status as of 1 December 2026):

| Feature | Claude Code | Codex | Kimi Code |
|---|---|---|---|
| Common IWE rules | Yes | Yes, from `AGENTS.md` | Yes, from `AGENTS.md` |
| Accumulated Memory (`memory/`) | Yes, reads it on its own | Reads the index at the start of the session as instructed by `AGENTS.md`. Can add to Memory after you run the first-day command below (verified on 8 December 2026 with a small test Memory) | Does not load it automatically. Ask it to read `memory/MEMORY.md` |
| IWE Skills | All | Automatically loads Skills whose frontmatter lists `codex` in `runs_on` (Step 5) | After you configure `extra_skill_dirs` (`docs/KIMI-SETUP.md`) |
| Safety checks: block irreversible commands and reads of secrets, protect Platform files, and allow commits only in an open session | Yes | Yes, after you grant two permissions. See “Safety checks” in `docs/CHATGPT-CODEX-SETUP.md` for the readiness check | After you run the setup command, except for checks on MCP calls and on SQL involving personal data. See “Safety checks” in `docs/KIMI-SETUP.md` |
| Own name in the session guard (Day Open and Day Close markers) | Yes | Yes, from `.codex/config.toml` | The guard only uses the Kimi name if you set `export IWE_AGENT=kimi` in the terminal before launch. Otherwise, it treats Kimi as Claude Code. Kimi does not have a conversation ID, so the `day-close` Skill does not clear its own Day Close marker (Step 10d). Clear it yourself: `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-close --agent kimi` (if Kimi runs without `IWE_AGENT=kimi`, replace `kimi` with `claude-code`). Clear the Day Open marker the same way, using `day-open`. While a day marker remains active, Kimi's commit check allows commits without a Work Product session. See `docs/KIMI-SETUP.md` for details |
| Day Open and Day Close | Yes | Runs both Skills to completion and sets and clears its own day markers (live test on 30 November 2026 in a separate test installation). A clean close is still unverified: the closing review in that test finds omissions | No live test yet |
| Closing review by an agent that does not perform the close | Helper with a fresh context | Fallback via `scripts/close_verify_fallback.py`: a second installed agent from another vendor performs the review. If the reviewer is from the same vendor, the script marks the verdict as having weak independence when `--closer` identifies the closing agent, as in the `day-close` Skill command | Same fallback, no live test yet |
| Scheduled Roles (strategist, extractor) | Yes | No. By default, the Roles call `claude`. Replacing it with Codex through the `AI_CLI` variable is untested | No, for the same reason |

On the first day:
- **Codex: enable the safety checks first.** Grant the two permissions and run the readiness check in “Safety checks” in `docs/CHATGPT-CODEX-SETUP.md`. Without the permissions, Codex skips the checks without warning. Then ask it to run `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" whoami`. Expect `agent: codex`.
- **Codex reads your Memory, so OpenAI receives it.** Review `memory/MEMORY.md` and the records it links to. Move anything the new vendor does not need to see out of `memory/`. Claude Code also loses access to the records you move.
- **Codex: let it add to Memory.** The Memory folder is outside the workspace. Without permission, Codex can only read it. From the workspace, run `bash IWE/setup/install-codex-memory.sh --workspace .` in a regular terminal and restart Codex. The command adds one path to the workspace's `.codex/config.toml`. Codex can then edit any file in the Memory folder, including Protocol files. If you already have custom sandbox settings, the command does not grant access. It reports that it did not grant Memory access and shows what your file needs to contain. If those settings are already present, no action is needed, even if the command reports the same thing the next time. The settings only apply in a trusted project. After you run this command, IWE updates treat the Configuration file as yours and do not replace it.
- **Day Open and Day Close.** In Codex, ask “Run Day Open” or “Run Day Close.” The `day-open` and `day-close` Skills are already available. In Kimi and other agents, ask: “Read `.claude/skills/day-open/SKILL.md` and follow each step in order without skipping any. List the steps you complete at the end.” For Day Close, use the same request with `.claude/skills/day-close/SKILL.md`.
- **Kimi: enable the safety checks** with the command in “Safety checks” in `docs/KIMI-SETUP.md`. Installation alone does not enable them.
- **If there are no safety checks (other agents, or Kimi without the setup command), review changes yourself.** Before every push, ask the agent to list the changed files. Do not let it delete files or edit `.claude/hooks/`, `.codex/`, or `.claude/settings.json` without your explicit approval.
- **If the agent skips a step, update its rules** (`extensions/`) instead of only fixing the current run.

**Step D. Get an independent check of Day Open and Day Close for the first week.** A different model may follow instructions differently and skip items it treats as optional. Have someone or something other than the agent that runs the Protocol check it. If you only have one agent, connect the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) to your GitHub account by entering “Connect my GitHub.” Use the new primary agent to run Day Close. After it pushes the records to GitHub, ask the browser version: “Read the Day Close Protocol and my records for today. Check whether the agent completed every step. Do not change anything. List any missing steps and discrepancies.” The browser version only sees the result you push, not the work on your computer. If you have a second agent from another vendor (for example, Codex runs Day Close and Kimi reviews it), open the second agent in the same folder and give it the same task. Record any omissions in the new agent's rules (`extensions/`).

## What you get

- The new agent reads `AGENTS.md` and applies the common IWE rules when it opens the repository.
- If the agent edits repository files at the same time as other agents, it coordinates with them through a shared local file-locking gateway and does not overwrite their changes.
- The agent's commits carry the correct attribution, so you can see which agent makes each change.

## Step 1. Read AGENTS.md

The `AGENTS.md` file at the repository root sets the minimum rules for any agent that works with files. It does not depend on a specific vendor. Most modern CLI agents (Claude Code, Codex, Kimi, Cline) read it automatically when they open the directory. They do not need separate setup.

**Check:** Open the repository with the new agent and ask it directly: “Did you read AGENTS.md at the repository root? List three rules from it.” If the agent cannot answer, check whether it supports loading instruction files from the repository root automatically. Some vendors require a separate setting. Search the agent's documentation for “project instructions,” “system prompt from file,” or “AGENTS.md support.”

### 1.1. If the agent does not load the file automatically (verified with Hermes)

Some agents, such as Hermes, do not automatically read `AGENTS.md` and have no setting for it. The check above consistently returns “no” for these agents. Do not look for a hidden flag. Instead, explicitly ask the agent in your first message:

> “Read `AGENTS.md` at the repository root and follow its rules. Confirm that you read the file and list three rules from it.”

The agent usually follows the rules for the rest of the session without reminders. The issue is getting it to read the file in the first place, not getting it to remember the instructions. If the repository tree contains multiple `AGENTS.md` files, the more specific file deeper in the directory tree takes precedence, just as it does for agents that load the files automatically.

## Step 2. Decide whether you need file coordination

You need it if another agent or a person may work on the same repository files at the same time. Examples include a person and Claude, or several CLI agents running in parallel.

If the agent works alone and never shares files with another agent or person, skip Steps 3–4 and go straight to Step 5.

## Step 3. Connect the agent to the local file-locking gateway

IWE uses a local MCP server (`DS-MCP/local-gateway`) that hosts a shared file lock manager. Any agent that supports MCP (Model Context Protocol) as a client can connect to it.

### 3.1. Check whether the agent supports MCP as a client

Consult the agent's documentation or ask the agent directly: “Can you connect to external MCP servers as a client, and can you pass environment variables when starting a server?”

If it can, the agent usually provides a subcommand such as `<agent> mcp add` or a Configuration file (`config.toml`, `config.yaml`, or `settings.json`) where you can add an MCP server entry.

### 3.2. Find the local gateway launch command

If the repository's `.mcp.json` already contains an `iwe-local-gateway` entry, someone already connects the gateway. The quickest option is to copy `command` and `args` from that entry.

If there is no entry yet, the gateway is probably not installed. It is a separate dependency with its own Release cycle and is not part of the Template. Install it:

```bash
bash setup/optional/setup-local-gateway.sh
```

The Script clones the gateway at a pinned version, builds it, starts the daemon, and prints a `command`/`args`/`env` block for `.mcp.json`. Use that block in Step 3.3 below. The command and path for `proxy.js` in this block take the form `node <absolute-path-to-your-IWE>/DS-MCP/local-gateway/dist/proxy.js`.

**Important:** The printed block sets `env.IWE_AGENT_ID` to the agent that runs the Script, or `claude-code` by default. When you register the **second and any subsequent agents**, set this value to a unique name for each agent (see Step 3.3 below). If two agents share an `IWE_AGENT_ID`, lock coordination fails without warning.

### 3.3. Register the agent with a unique IWE_AGENT_ID

Each agent needs a unique identifier in the `IWE_AGENT_ID` environment variable. The local gateway uses this value to identify which agent holds a file lock. Use a short name without spaces, such as `codex`, `hermes`, `kimikode`, or `chatgpt`.

**General registration syntax (replace the placeholders for your agent):**

```
<agent-command> mcp add iwe-local-gateway --env IWE_AGENT_ID=<unique-agent-name> -- node <path-to-proxy.js>
```

**Three tested examples** (the registration syntax differs by agent, but the principle is the same):

```bash
# Codex (standard --env flag for stdio MCP servers)
codex mcp add iwe-local-gateway --env IWE_AGENT_ID=codex -- node /path/to/IWE/DS-MCP/local-gateway/dist/proxy.js

# Hermes (separate --command/--args/--env flags)
hermes mcp add iwe-local-gateway --command node --args /path/to/IWE/DS-MCP/local-gateway/dist/proxy.js --env IWE_AGENT_ID=hermes

# Kimi (use the MCP client configuration, not a CLI subcommand; see docs/KIMI-SETUP.md)
```

If the agent has neither an `mcp add` CLI subcommand nor an MCP client Configuration file, it **does not support MCP as a client**. You cannot configure file coordination through the local gateway. In this case, the agent can only complete Step 1 (reading AGENTS.md). Tell the user directly that file coordination is unavailable. Do not invent a workaround.

### 3.4. Check registration

```bash
<agent> mcp list
```

The output should include `iwe-local-gateway`. If the agent can call MCP tools directly from its chat, try calling `gateway_status`. If no one holds a file lock, the response should show `locks: []` (an empty list of active locks).

## Step 4. Configure commit attribution

Add a trailer in this format to the agent's Configuration or use a flag when you commit:

```
Co-Authored-By: <Agent Name> <noreply@vendor-domain>
```

For example:
- `Co-Authored-By: Codex <noreply@openai.com>`
- `Co-Authored-By: Hermes <noreply@aisystant.com>`
- `Co-Authored-By: Kimi <noreply@moonshot.cn>`

If you are unsure of the correct vendor domain, use the official domain of the agent's product. On the first real commit, check that the email does not look like a spam address and that the repository's Git Hooks accept it.

## Step 5. Point the agent to IWE Skills (optional)

If the agent has a way to discover additional instructions or Skills, like Claude Code's `.claude/skills/`, point it to `.claude/skills/` in your repository. Follow the same approach as Kimi, which uses `extra_skill_dirs` in `~/.kimi/config.toml` (see `docs/KIMI-SETUP.md`).

If the agent does not have such a mechanism, skip this step. The agent can still do the rest of its work.

**Codex.** Codex only reads Skills from `.agents/skills` in the IWE workspace. When you install or update the Template, it creates a link there for each Skill whose frontmatter lists `codex` in `runs_on`. There are no copies: edit each Skill in one place, in `.claude/skills`. Codex does not get Skills that need Claude Code-specific features unless they have a fallback. The closing review by a helper with a fresh context has a fallback (`scripts/close_verify_fallback.py`). Codex gets the `run-protocol` and `day-close` Skills (live tests on 26 and 30 November 2026). Week and month closing Skills follow after their own live tests.

To rebuild the links manually, for example after editing `runs_on` in your own Skill:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

Run the command from the Template folder. In the output, `link` means the Script creates a link, `unlink` means it removes one, `CONFLICT` means your own file or folder occupies the link location and the Script leaves it alone, and `REFUSED` means the system does not allow the Script to create the link. The last case can occur on Windows without Developer Mode. Enable it (Settings → Privacy & security → For developers) and repeat the command. There is no copy mode. The Script manages links in `.agents/skills` that point to Skill folders in `.claude/skills`. Do not add your own link there: the next update removes it and reports `unlink`. The Script does not link Skills whose folders point outside `.claude/skills`.

### Moving IWE Skills to Codex: step-by-step instructions (version 2)

Use these instructions if you already have IWE and Codex on the same computer (the ChatGPT app with Codex or the VS Code extension). You do not need Claude. Version 2 applies to Templates that include `scripts/skill_links.py` and `scripts/close_verify_fallback.py`. When the steps change, the version number increases and `CHANGELOG.md` gets an entry.

**Step 1. Open Terminal.** Press Cmd+Space, type `Terminal`, and press Enter. A window opens with a blinking prompt. In VS Code, select Terminal → New Terminal. Paste this command into the window and press Enter:

```bash
cd ~/IWE/IWE
```

If the prompt returns without a message, the command succeeds. “No such file or directory” means your Template is in a different folder. Change to the folder where you install it.

**Step 2. Create the Skill links.** Paste this command into the same window and press Enter:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

The output shows lines like `link: <skill name>`, followed by a summary such as `skill links: 34 new, 0 kept, 0 removed, 0 conflicts, 0 refused`. The step succeeds if the summary shows `0 conflicts` and `0 refused`. Otherwise, see the explanations of `CONFLICT` and `REFUSED` above.

**Step 3. Check that the links exist.** Paste this command into the same window and press Enter:

```bash
ls ~/IWE/.agents/skills
```

The output lists Skill names. It should include `think`, `archgate`, `decompose`, `run-protocol`, `wp-new`, `day-open`, and `day-close`. It is normal for the Template author's Skills and unverified closing Skills (`week-close`, `month-close`) to be absent.

**Step 4. Go to the IWE workspace and launch Codex.** Paste the first command into the same window and press Enter:

```bash
cd ~/IWE
```

Then enter the second command and press Enter again:

```bash
codex
```

Codex opens with an input field at the bottom. “command not found” means Terminal cannot find the `codex` command. Open Codex from the ChatGPT app and select the IWE workspace there. If you use VS Code, open the IWE folder (File → Open Folder) and open the Codex panel on the left. Paste this task into the input field and press Enter:

```text
Read the Skill at .agents/skills/think/SKILL.md and use it to decide whether to store application settings in a file or in a database. Show each stage of the Method.
```

The step succeeds if the answer has five headings in this order: Abduction, Deduction, Induction, Audit, Decide. If the headings are missing, check the Codex version by running this command in Terminal, not in Codex:

```bash
codex --version
```

Include the version and the Codex response in an issue in the Template repository.

**Step 5. Close a session without Claude.** Codex does not have the helper with a fresh context that the `run-protocol` Skill launches. Instead, another agent runs the final closing review in a separate process through `scripts/close_verify_fallback.py`. You need a second agent that already connects to IWE, such as Kimi. In the Codex window, ask: “Close the session using the run-protocol Skill.” Codex reads the “Fallback” paragraph in Step 4 of the Skill and runs the check. The step succeeds if Codex shows a `pass` verdict or a list of findings (`fail`) without silently skipping anything. If the program returns exit code `23`, Codex blocks network access or prevents the second agent from launching. Approve the action in the Codex window or close the session from a regular Terminal. The same paragraph in the Skill explains the other exit codes.

**Kimi Code in Terminal (optional).** Kimi Code reads `.claude/skills` on its own. To show it only the shared Skills, run this command in Terminal from `~/IWE`:

```bash
kimi --skills-dir .agents/skills
```

Kimi opens with an input field. This method is untested with the Kimi Code VS Code extension.

**What version 2 does not cover in testing:** Windows (requires Developer Mode, as described above), Codex versions other than 0.169, the Kimi Code VS Code extension, and week and month closing (`week-close`, `month-close`) in Codex.

## Step 6. Connect to Aisystant MCP (agents other than Claude)

> Claude Code connects to the Aisystant knowledge base through connectors on `claude.ai` (`docs/SETUP-GUIDE.md`, Step 1.3b). It uses a separate browser setup page. Other agents, such as Hermes, connect directly through their own MCP clients, without `claude.ai`. This step covers those agents. For ready-to-use, step-by-step prompts for ChatGPT (including Business and Enterprise work accounts) and local Codex, see `docs/CHATGPT-CODEX-SETUP.md`.

### 6.1. Check the MCP Configuration

If the repository's `.mcp.json` already has an `iwe-knowledge` entry, the installer (`setup.sh`) creates it automatically during setup. Open the file and check `url` and `headers`:

- If you see `Authorization: Bearer ...`, the agent uses a previously issued token (`IWE_ICT_TOKEN`; the bot no longer issues new tokens). You do not need a browser. Go to Step 6.3.
- If there is no such header, the server uses OAuth2. Authorization takes place on the agent's first actual request, not during `setup.sh`.

### 6.2. OAuth2 authorization: check the default browser

When the agent's MCP client first contacts `iwe-knowledge`, the server requests OAuth2 authorization. This opens your system's **default browser**, which may not be the one you normally use.

**Before connecting the agent, check that you are already signed in to your Aisystant account in the default browser.** If you are not, sign in first or temporarily set the browser where you are already signed in as the default for this step. Otherwise, authorization opens in a browser session with no account or the wrong account, and you must retry after signing in.

### 6.3. Check that the MCP tools are available

Ask the agent directly: “Which MCP tools can you access? Do any of them search or work with the knowledge base?” Adapt the question to the agent's terminology. If the agent supports direct tool calls, ask it to search the knowledge base and check that it returns actual documents rather than a connection error.

### 6.4. Troubleshooting

| Problem | Solution |
|----------|---------|
| The browser does not open automatically (headless or remote session) | Copy the authorization URL from the agent's output and open it manually on any device with a browser and internet access |
| Authorization succeeds under the wrong account | Sign out of the wrong Aisystant account in the default browser and repeat Step 6.2 |
| The agent does not support MCP as a client | The agent cannot connect to the knowledge base this way. The same technical limitation applies as in Step 3.1 |

## Check the connection (smoke test)

### Codex calls Kimi or Claude as a Peer partner

You only need this step when Codex launches `kimi-peer-adapter.sh` or
`claude-peer-adapter.sh` as a child process. Running Kimi or Claude on its own
does not require changes to the Codex sandbox.

By default, the local Codex sandbox blocks outbound network access and writes
outside the workspace. Both restrictions matter: Kimi writes state to
`~/.kimi`, Claude writes to `~/.claude` and `~/.claude.json`, and both clients
call their respective APIs. These permissions are sufficient for Kimi, but
Claude on macOS may need more. Its active authorization may reside in Keychain,
which the sandboxed child process cannot access. In your user-level
`~/.codex/config.toml`, keep top-level keys before the first TOML section and add
the permissions:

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

If you grant Codex access to Memory with `setup/install-codex-memory.sh`, add the
Memory folder path to this list too. The command prints that path. Then run the
command again. The list in the project settings replaces this list rather than
merging with it, so the command removes the section it adds.

Replace `<HOME_DIR>` with your actual home directory. TOML does not expand
`$HOME`, so a literal `"$HOME/.kimi"` does not work here. Keep existing top-level
keys `model` and `model_reasoning_effort` above `[sandbox_workspace_write]`.
Otherwise, TOML treats them as part of the wrong section.

**Make the security decision explicitly:** In Codex 0.146.0,
`sandbox_workspace_write.network_access = true` enables outbound network access
for all commands in the sandbox. This version does not accept
`[features.network_proxy]`. Do not copy settings from a newer schema without
checking them against the installed binary. The risk is that any command in
the sandbox, not just the Kimi or Claude call, gets outbound network access.
A tool the agent calls inside the sandbox can send data to any external host.
If that level of access is unacceptable, run the peer session from a separate
trusted terminal instead of loosening the sandbox.

If Claude responds with `Not logged in · Please run /login` inside the sandbox,
do not start the sign-in flow again automatically. First, call the same adapter
from a regular terminal. On macOS, this message often means the isolated
process cannot access Keychain, not that Claude loses authorization. Until the
installed version of Codex supports a narrowly scoped Keychain permission, the
standard Codex-to-Claude route uses a trusted external runner or a separate
terminal with the same minimal text Projection. Do not enable `danger-full-access`
just for this workaround.

After saving, fully restart Codex or VS Code and check the Configuration:

```bash
codex debug models
codex doctor
```

Then make a short live call to Kimi through the adapter. Test Claude inside the
sandbox first. If Keychain access fails, retry in a trusted terminal. Successful
Configuration checks do not replace actual responses from Kimi and Claude.

Run these checks on a small real task:

1. **The agent reads AGENTS.md** — ask the agent directly, as described in Step 1.
2. **If you configure coordination through the gateway** — `<agent> mcp list` shows `iwe-local-gateway`.
3. **Make a real edit with a file lock** (only if you configure coordination):
   - Ask the agent to call `acquire_file_lock` on a test file, make a small edit, commit with the correct trailer, and call `release_file_lock`.
   - Check the commit with `git log -1 --format="%H %s%n%b"`. It should contain `Co-Authored-By` with the correct name and domain.
   - Check that the agent releases the lock. Calling `gateway_status` should show `locks: []` again.

If any of these checks fail, do not add the agent to shared file coordination until you understand why. An agent that commits without attribution or does not release locks causes confusion for other agents in the repository.

## How this differs from orchestrating an agent as a Peer partner

Do not confuse this setup with the adapter wrapper (`*-peer-adapter.sh`). In that setup, one agent calls another headlessly as a subordinate Peer partner in a peer session. One agent writes, the other critiques, and the first agent controls the entire conversation. These are not two independent MCP clients coordinating as equals through file locks. The setup in this document makes the new agent an independent participant in the repository, not a child process of another agent.

## If something does not work

1. Check that the path to `proxy.js` in the registration command is absolute and matches the actual location of your `DS-MCP/local-gateway` clone.
2. Check that the `IWE_AGENT_ID` in the registration command is unique. Use `<agent> mcp list` for each agent that already connects to the gateway.
3. If the agent does not support MCP as a client, it cannot coordinate files through the gateway. Stop at Step 1 (AGENTS.md).
4. Check the output of `gateway_status`. If a lock remains active for a long time (`locks` is not empty), the previous agent may not have called `release_file_lock` after committing.
5. An error such as “connect ECONNREFUSED” when calling a gateway tool usually means the daemon is not running. Run `bash setup/optional/setup-local-gateway.sh` again. It checks the daemon and starts it if needed.

## Related documents

- `AGENTS.md` — common rules for all agents.
- `setup/optional/setup-local-gateway.sh` — gateway installation (clones the repository, builds the gateway, and starts the daemon).
- `docs/KIMI-SETUP.md` — Kimi Code connection details (a detailed example of Step 5).
- `docs/CHATGPT-CODEX-SETUP.md` — ready-to-use prompts for connecting ChatGPT and Codex to Aisystant MCP (Step 6).
- `docs/inter-agent-handoff.md` — passing context between agents without a shared gateway.
- `memory/agent-vendor-connect-pattern.md` — a short technical reference for the same pattern (for agent Memory, not step-by-step instructions for a person).

