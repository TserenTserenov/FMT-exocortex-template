---
scope: IWE
status: active
title: Connecting a New AI Agent to IWE (Vendor-Agnostic)
updated: 2026-12-08
---

# Connecting a New AI Agent to IWE

> Who this is for: a pilot who wants to connect an AI agent from **any** vendor to their fork of `IWE`. This includes Claude Code, Kimi Code, Codex, Hermes, a ChatGPT extension, or any other CLI or IDE agent that works with files and does not yet have a dedicated guide.
> Two cases: **you are replacing your primary agent** (for example, your Claude account is blocked) — start with [Switching from Claude to another agent](#switching-from-claude-to-another-agent); **you are adding an agent alongside one that already works** — go straight to Step 1.
> Time: approximately 15–30 minutes, depending on whether the agent supports MCP out of the box.
> Live-tested on 28 July 2026 with four agents running at once (Claude, Kimi, Codex, and Hermes). They coordinate on shared files without conflicts.

**The agent itself**, not just a person, can read this document and complete the setup on its own. The instructions assume no prior knowledge of any particular vendor.

## Switching from Claude to another agent

Your notes, plans, Work Products, rules, and skills live in your IWE folder on disk and in your Repositories. They stay in place when you switch agents. Only the program that works with them changes. You lose only the conversations stored by the vendor, for example on claude.ai.

**Step A. Choose a new agent.** You need an agent that can see and edit files in a folder.

| Agent | How it learns the IWE rules | Where to find details |
|---|---|---|
| Codex (OpenAI): app or VS Code extension | Reads `AGENTS.md` | Step 1 below. To connect the knowledge base, see `docs/CHATGPT-CODEX-SETUP.md`, “Connecting to Codex” |
| Kimi Code | Reads `AGENTS.md` and loads skills through `extra_skill_dirs` | `docs/KIMI-SETUP.md` |
| Hermes | Gets instructions through MCP (`get_instructions`); does not read Repository files on its own | `docs/PORTABILITY.md`, Hermes section |
| Other agents that work with files (Qwen Code, Cursor, Cherry Studio, and others) | Varies; check with Step 1 | Steps 1, 5, and 6 below |
| Anthropic models through an API intermediary such as OpenRouter, in one of the agents above | Follows the behavior of the agent you choose | Works, but per-token billing costs noticeably more than a subscription |

If you need AI right now, including for advice while you set up the new agent, use the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/). Sign in with a MIM account that has a MIM subscription. This chat connects to the IWE knowledge base. To give it access to your materials, type “Connect my GitHub.” It provides a GitHub sign-in link and, if needed, a second link to install the `aisystant-knowledge` app. In the app, you choose which Repositories to share. See `docs/SETUP-GUIDE.md`, section 1.3c, for details. The browser version cannot see folders on your computer or run commands or skills. It sees only what you have already pushed to GitHub and what the service has indexed. Your plan limits the model and request budget. This is enough for advice and step-by-step help with the switch.

**Step B. Open the IWE folder with the new agent without making changes.** Agents such as Codex and Kimi Code work with files on your computer, so they need the folder that contains your Environment. If you use IWE through a desktop program, open the folder you already have. If you work only in the claude.ai chat and keep your records in GitHub, ask the agent to clone your Repository or the Repositories that make up your Environment, then open the cloned folder. If you are using the browser version for now, you do not need to clone anything. Start with this request: “Read `AGENTS.md` and `CLAUDE.md` in the root folder. Do not change anything. Explain how you will work here.” Use Step 1 below to verify the result.

**Step C. Make it your primary agent.** Once the agent answers the request from Step B and you are satisfied with its explanation, ask it to complete Steps 1, 5, and 6 of this document. Tell it explicitly that it is now your primary agent. Steps 2–4 (file coordination and attribution) are only necessary when several agents work in parallel.

**First day with the new agent.** IWE support by agent as of 1 December 2026:

| Capability | Claude Code | Codex | Kimi Code |
|---|---|---|---|
| Shared IWE rules | Yes | Yes, from `AGENTS.md` | Yes, from `AGENTS.md` |
| Accumulated Memory (`memory/`) | Yes, reads it automatically | Reads the index at the start of the Session, as instructed in `AGENTS.md`. Can add to Memory after you run the first-day command (tested on 8 December 2026 with a small sample Memory) | Does not load automatically; ask it to read `memory/MEMORY.md` |
| IWE Skills | All | Automatically loads Skills that list `codex` in the `runs_on` header (Step 5) | Available after you configure `extra_skill_dirs` (`docs/KIMI-SETUP.md`) |
| Safeguards: block irreversible commands and reads of secrets, protect Platform files, and allow commits only in an open Session | Yes | Yes, after you grant two permissions. For the readiness check, see “Safeguards” in `docs/CHATGPT-CODEX-SETUP.md` | Available after you run the setup command, but do not check MCP calls or SQL involving personal data. See “Safeguards” in `docs/KIMI-SETUP.md` |
| Own name in the Session Guard (Day Open and Day Close markers) | Yes | Yes, from `.codex/config.toml` | Uses its own name only if you run `export IWE_AGENT=kimi` in the terminal before starting it. Otherwise, the Session Guard treats it as Claude Code. Kimi has no conversation ID, so the `day-close` Skill does not clear its Day Close marker (step 10d). Clear it yourself: `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-close --agent kimi` (if Kimi runs without `IWE_AGENT=kimi`, replace `kimi` with `claude-code`). Clear the Day Open marker the same way, with `day-open`. While a day marker remains, the Kimi commit check allows commits without a Work Product Session. See `docs/KIMI-SETUP.md` for details |
| Day Open and Day Close | Yes | The Skills run to completion and set and clear their own day markers (live test on 30 November 2026 in a separate test installation). There is no clean Day Close yet: the closing verification found omissions in that test | No live test yet |
| Closing verification by someone who did not perform the closing | A helper with a clean context | Fallback: `scripts/close_verify_fallback.py`. A second installed agent from a different vendor performs the check. If the checking agent is from the same vendor, the verdict flags weak independence when `--closer` identifies the agent that performs the closing, as in the `day-close` Skill command | Same fallback, not yet live-tested |
| Scheduled Roles (strategist, extractor) | Yes | No. By default, the Roles call the `claude` program. Switching to Codex with `AI_CLI` is untested | No, for the same reason |

On the first day:
- **Codex: enable safeguards first.** Grant the two permissions and run the readiness check in the “Safeguards” section of `docs/CHATGPT-CODEX-SETUP.md`. Without these permissions, Codex skips the checks without warning. Then ask it to run `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" whoami`. Expect `agent: codex`.
- **Codex reads your Memory, so it sends it to OpenAI.** Review `memory/MEMORY.md` and the records it links to. Move anything the new vendor does not need to see out of `memory/`. Claude Code also loses access to those records.
- **Codex: grant write access to Memory.** The Memory folder sits outside the workspace, so Codex can only read it without this permission. From the workspace folder, run `bash IWE/setup/install-codex-memory.sh --workspace .` in a regular terminal, then restart Codex. The command adds one path to the workspace `.codex/config.toml`. After that, Codex can change any file in the Memory folder, including Protocol files. If you already have custom sandbox settings, the command does not grant access. It reports “Memory access was not granted” and shows what your file needs to contain. Once that configuration is in place, everything is ready, even if the command reports the same message the next time. This only works in a trusted project. After you run the command, IWE updates treat the Configuration file as yours and do not replace it.
- **Day Open and Day Close.** In Codex, say “Run Day Open” or “Run Day Close.” Codex has the `day-open` and `day-close` Skills. In Kimi and other agents, use a text request: “Read `.claude/skills/day-open/SKILL.md` and follow its steps in order. Do not skip anything. At the end, list the steps you completed.” For Day Close, use the same request with `.claude/skills/day-close/SKILL.md`.
- **Kimi: enable safeguards** with the command in the “Safeguards” section of `docs/KIMI-SETUP.md`. The installation does not enable them on its own.
- **If safeguards are not available, check changes yourself.** This applies to other agents and to Kimi if you do not run the setup command. Before every push, ask the agent to show the list of changed files. Do not let it delete files or edit `.claude/hooks/`, `.codex/`, or `.claude/settings.json` without your explicit approval.
- **If the agent skips a step, add a rule in `extensions/`** rather than just fixing the omission once.

**Step D. Verify Day Open and Day Close independently for the first week.** A different model follows instructions differently and may skip steps it considers optional. Someone who did not run the day routine should check it. If you have one agent, connect the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) to your GitHub by typing “Connect my GitHub” in the chat. Run Day Close with your new primary agent. After it pushes the records to GitHub, tell the browser version: “Read the Day Close Protocol and my records for today. Check whether every step in the Protocol is complete. Do not change anything. List any missed steps or discrepancies.” The browser version only sees the results you push, not the work on your computer. If you have a second agent from a different vendor, open it in the same folder and give it the same task. For example, Codex runs Day Close and Kimi checks it. Add rules for any omissions you find to the new agent’s `extensions/` rules.

## What you get

- The new agent reads `AGENTS.md` when it opens the Repository and applies the shared IWE rules.
- If it edits Repository files at the same time as other agents, it coordinates through the shared local lock gateway without overwriting their changes.
- Commit attribution shows which agent made each change.

## Step 1. Read AGENTS.md

The `AGENTS.md` file in the Repository root contains the minimum shared rules for any agent that works with files. It does not depend on a particular vendor. Most modern CLI agents (Claude Code, Codex, Kimi, and Cline) read it automatically when they open the directory. No separate setup is necessary.

**Check:** Open the Repository with the new agent and ask it directly: “Did you read AGENTS.md in the Repository root? List three rules from it.” If the agent cannot answer, check whether it automatically reads instruction files in the Repository root. Some vendors require a separate setting. Search the agent documentation for “project instructions,” “system prompt from file,” or “AGENTS.md support.”

### 1.1. If the agent does not load instructions automatically (tested on Hermes)

Some agents, including Hermes, do not read `AGENTS.md` automatically and have no setting for it. They consistently answer “no” to the check above. There is no need to look for a hidden flag. Instead, start with this explicit request:

> “Read `AGENTS.md` in the Repository root and follow its rules. Confirm that you read the file and list three rules from it.”

The agent usually follows the instructions for the rest of the Session without reminders. It does not forget the instructions within that Session; it just does not know to read them on its own. If the Repository contains several `AGENTS.md` files, the more specific file, deeper in the directory tree, takes precedence. The same rule applies to agents that load instructions automatically.

## Step 2. Decide whether you need file coordination

You need coordination if another agent or a person might work on the same Repository files at the same time. This includes a person working alongside Claude or several CLI agents working in parallel.

If the agent works alone and never shares files with others, skip Steps 3–4 and go straight to Step 5.

## Step 3. Connect the agent to the local lock gateway

IWE uses a local MCP server (`DS-MCP/local-gateway`) that runs a shared file lock manager. Any agent that supports MCP (Model Context Protocol) as a client can connect to it.

### 3.1. Check whether the agent supports MCP as a client

Check the agent documentation or ask the agent: “Can you connect to external MCP servers as a client and pass Environment variables when you start the server?”

If so, the agent usually provides a subcommand such as `<agent> mcp add` or a Configuration file (`config.toml`, `config.yaml`, or `settings.json`) where you add an MCP server entry.

### 3.2. Find the local gateway launch command

If your Repository’s `.mcp.json` already has an `iwe-local-gateway` entry, someone has already connected the gateway. Copy `command` and `args` from that entry. This is the fastest option.

If the entry is missing, the gateway is probably not installed. It is not part of the Template itself. It is a separate dependency with its own Release cycle. Install it:

```bash
bash setup/optional/setup-local-gateway.sh
```

The Script clones the gateway at a pinned version, builds it, starts the daemon, and prints a `command`/`args`/`env` block ready to paste into `.mcp.json`. Use that block in Step 3.3 below. The command for `proxy.js` in that block is `node <absolute-path-to-your-IWE>/DS-MCP/local-gateway/dist/proxy.js`.

**Important:** In the printed block, `env.IWE_AGENT_ID` identifies the agent that runs the Script, or `claude-code` by default. When you register the **second and subsequent** agents, replace this value with a unique name for each one (see Step 3.3 below). If different agents share an `IWE_AGENT_ID`, lock coordination fails silently.

### 3.3. Register the agent with a unique IWE_AGENT_ID

Each agent gets a unique identifier through the `IWE_AGENT_ID` Environment variable. The local gateway uses it to tell which agent holds a lock on a file. Use a short name without spaces, such as `codex`, `hermes`, `kimikode`, or `chatgpt`.

**General registration syntax (replace the placeholders for your agent):**

```
<agent-command> mcp add iwe-local-gateway --env IWE_AGENT_ID=<unique-agent-name> -- node <path-to-proxy.js>
```

**Three tested examples** (the syntax varies by agent, but the principle is the same):

```bash
# Codex (standard --env flag for stdio MCP servers)
codex mcp add iwe-local-gateway --env IWE_AGENT_ID=codex -- node /path/to/IWE/DS-MCP/local-gateway/dist/proxy.js

# Hermes (separate --command/--args/--env flags)
hermes mcp add iwe-local-gateway --command node --args /path/to/IWE/DS-MCP/local-gateway/dist/proxy.js --env IWE_AGENT_ID=hermes

# Kimi (uses MCP client configuration, not a CLI subcommand; see docs/KIMI-SETUP.md)
```

If your agent has neither an `mcp add` CLI subcommand nor a Configuration file for MCP clients, it **does not support MCP as a client** and cannot coordinate through the local gateway. For file coordination, stop after Step 1 (reading AGENTS.md). Tell the user directly rather than inventing a workaround.

### 3.4. Verify registration

```bash
<agent> mcp list
```

The output should include `iwe-local-gateway`. If the agent can call MCP tools directly from chat, try calling `gateway_status`. If no agent currently holds a file lock, the response should include `locks: []`, an empty list of active locks.

## Step 4. Set up commit attribution

Add a trailer in this format to the agent’s Configuration, or use a flag when making a commit:

```
Co-Authored-By: <Agent name> <noreply@vendor-domain>
```

For example:
- `Co-Authored-By: Codex <noreply@openai.com>`
- `Co-Authored-By: Hermes <noreply@aisystant.com>`
- `Co-Authored-By: Kimi <noreply@moonshot.cn>`

If you are unsure of the vendor’s domain, use the official domain of the agent’s product. On the first real commit, check that the email address does not look like a spam address or cause errors in the Repository’s Git Hooks.

## Step 5. Point the agent to IWE Skills (optional)

If the agent can discover additional instructions or Skills, similar to how Claude Code uses `.claude/skills/`, point it to `.claude/skills/` in your Repository. For an example, see how Kimi uses `extra_skill_dirs` in `~/.kimi/config.toml` in `docs/KIMI-SETUP.md`.

If the agent has no such mechanism, skip this step. It does not block the rest of the agent’s work.

**Codex.** Codex reads Skills only from `.agents/skills` in the IWE workspace. Template installation and updates automatically create one link there for each Skill that lists `codex` in its `runs_on` header. There are no copies: edit each Skill in one place, in `.claude/skills`. Codex does not get Skills that depend on a Claude Code-only capability unless they have a fallback. Closing verification by a helper with a clean context has a fallback (`scripts/close_verify_fallback.py`), so Codex gets `run-protocol` and `day-close` (live tests on 26 and 30 November 2026). Week and month closing Skills become available after their own live tests.

To rebuild links manually, for example after editing `runs_on` in your own Skill:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

Run the command from the Template folder. In the output, `link` means the Script creates a link; `unlink` means it removes a link; `CONFLICT` means your own file or folder already occupies the link location and the Script leaves it alone; `REFUSED` means the system does not allow the Script to create the link. The last case can occur on Windows without Developer Mode. Enable it (Settings → Privacy & security → For developers) and run the command again. There is no copy mode. The Script manages links in `.agents/skills` that point to Skill folders in `.claude/skills`. Do not put your own link there. The next update removes it and prints an `unlink` line. The Script does not distribute a Skill if its own folder links to a location outside `.claude/skills`.

**DeepSeek Harness.** If DeepSeek Harness is installed and `~/.dsh/profiles` exists, Template installation and updates create the same links in `.dsh/skills` in the IWE workspace. DeepSeek Harness gets the same set of Skills as Codex. Both the desktop app and the DSH CLI read this folder according to the DSH documentation. The desktop app passes a live test. Open the IWE workspace itself in DSH. It looks for Skills in the nearest folder with `.git` at or above the open folder. If there is no `.git`, it looks in the open folder itself. According to the DSH documentation, if a Skill appears in both `.dsh/skills` and `.agents/skills`, DSH shows it only once. To rebuild the links manually, run `bash setup/install-dsh-skills.sh --workspace ~/IWE` from the Template folder.

### Moving IWE Skills to Codex: step-by-step instructions (version 2)

These instructions are for anyone who already has IWE and Codex on the same computer, either in the ChatGPT app with Codex or in the VS Code extension. You do not need Claude. Version 2 applies to the Template that includes `scripts/skill_links.py` and `scripts/close_verify_fallback.py`. When the steps change, the version number increases and `CHANGELOG.md` gets a new entry.

**Step 1. Open Terminal.** Press Cmd+Space, type `Terminal`, and press Enter. A window opens with a blinking cursor. In VS Code, use Terminal → New Terminal. Paste this command into the window and press Enter:

```bash
cd ~/IWE/IWE
```

If the prompt returns without a message, the command succeeds. If you see “No such file or directory,” your Template is in a different folder. Change to the folder where it is installed.

**Step 2. Create the Skill links.** Paste this command into the same window and press Enter:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

The terminal prints lines such as `link: <skill name>`, followed by a summary such as `skill links: 34 new, 0 kept, 0 removed, 0 conflicts, 0 refused`. The step succeeds if the summary shows `0 conflicts` and `0 refused`. Otherwise, see the explanation of `CONFLICT` and `REFUSED` above.

**Step 3. Check that the links exist.** Paste this command into the same window and press Enter:

```bash
ls ~/IWE/.agents/skills
```

The output lists the Skill names. It should include `think`, `archgate`, `decompose`, `run-protocol`, `wp-new`, `day-open`, and `day-close`. It is normal for the Template author’s Skills and the untested closing Skills (`week-close`, `month-close`) to be absent.

**Step 4. Go to the IWE workspace and start Codex.** Paste the first command into the same window and press Enter:

```bash
cd ~/IWE
```

Then paste the second command and press Enter again:

```bash
codex
```

Codex opens with an input field at the bottom. If you see “command not found,” the `codex` command is not available in Terminal. Open Codex from the ChatGPT app and select your IWE workspace. If you work in VS Code, open the IWE folder (File → Open Folder), then open the Codex panel on the left. Paste this request into the input field and press Enter:

```text
Read the Skill at .agents/skills/think/SKILL.md and use it to decide whether to store program settings in a file or a database. Show the steps of the method.
```

The step succeeds if the answer has five headings in this order: Abduction, Deduction, Induction, Audit, Decide. If the headings are missing, check the Codex version by running this command in Terminal, not in Codex:

```bash
codex --version
```

Include the version and the Codex response in an issue in the Template Repository.

**Step 5. Close the Session without Claude.** Codex does not have the helper with a clean context that the `run-protocol` Skill launches. Instead, another agent performs the final closing check in a separate process through `scripts/close_verify_fallback.py`. You need a second agent already connected to IWE, for example Kimi. In the Codex window, ask: “Close the Session using the run-protocol Skill.” Codex reads the “Fallback” paragraph in Step 4 of the Skill and runs the check. The step succeeds if Codex shows a verdict with `pass` or a list of findings with `fail` and skips nothing silently. If the program returns exit code `23`, Codex is blocking network access or the launch of a second agent. Grant the required permission in the Codex window or close the Session from a regular Terminal. The same paragraph in the Skill explains the other exit codes.

**Kimi Code in Terminal (optional).** Kimi Code reads `.claude/skills` on its own. To make it see only the shared Skills, start it from `~/IWE` in Terminal with this command:

```bash
kimi --skills-dir .agents/skills
```

Kimi opens with an input field. This method is untested with the Kimi Code extension in VS Code.

**Not tested in version 2:** Windows (requires Developer Mode; see above), Codex versions other than 0.169, the Kimi Code extension in VS Code, and week and month closing (`week-close`, `month-close`) in Codex.

## Step 6. Connect to Aisystant MCP (non-Claude agents)

> Claude Code connects to the Aisystant knowledge base through `claude.ai` connectors (`docs/SETUP-GUIDE.md`, Step 1.3b). It has a separate setup page in the browser. Other agents, such as Hermes, connect directly through their own MCP client, without `claude.ai`. This step covers those agents. For ready-to-use, step-by-step prompts for ChatGPT (including work accounts on Business or Enterprise) and local Codex, see `docs/CHATGPT-CODEX-SETUP.md`.

### 6.1. Check the MCP Configuration

If your Repository’s `.mcp.json` already has an `iwe-knowledge` entry, the installer (`setup.sh`) creates it automatically during setup. Open the file and check `url` and `headers`:

- If you see `Authorization: Bearer ...`, authorization already uses a previously issued access pass (`IWE_ICT_TOKEN`; the bot no longer issues new passes). You do not need a browser. Go to Step 6.3.
- If there is no header, the server uses OAuth2. Authorization takes place the first time the agent actually calls the server, not during `setup.sh`.

### 6.2. OAuth2 authorization: what to check

When the agent’s MCP client first calls `iwe-knowledge`, the server requests OAuth2 authorization. This opens your system’s **default browser**, which might not be the one you normally use.

**Before connecting the agent, make sure you are signed in to your Aisystant account in the default browser.** If you are not, sign in first or temporarily switch the system default to a browser where you are already signed in. Otherwise, authorization opens in a browser Session that is signed out or uses someone else’s account. You then need to sign in and try again.

### 6.3. Check that MCP tools are available

Ask the agent directly: “Which MCP tools can you access? Are any of them for searching the knowledge base?” Adjust the wording to how your agent names its tools. If it supports direct tool calls, ask it to search the knowledge base and check that it returns actual documents rather than a connection error.

### 6.4. Troubleshooting

| Problem | Solution |
|----------|---------|
| The browser does not open automatically (headless or remote Session) | Copy the authorization URL from the agent output and open it manually on any device with a browser and internet access |
| Authorization succeeds, but for the wrong account | Sign out of the other Aisystant account in the default browser and repeat Step 6.2 |
| The agent does not support MCP as a client | The agent cannot use the knowledge base through this route. See Step 3.1; the same limitation applies here |

## Verify the connection (smoke test)

### Codex calls Kimi or Claude as a Peer partner

This step applies only when Codex launches `kimi-peer-adapter.sh` or
`claude-peer-adapter.sh` as a child process. Running Kimi or Claude on its own
does not require changes to the Codex sandbox.

By default, the local Codex sandbox blocks outbound network access and writes
outside the workspace. Both restrictions matter: Kimi writes its state to
`~/.kimi`, Claude writes to `~/.claude` and `~/.claude.json`, and both clients call
their APIs. These permissions are sufficient for Kimi. For Claude on macOS, they
may be necessary but not sufficient: Claude may store its current credentials
in Keychain, which the sandboxed child process cannot access. In your user
`~/.codex/config.toml`, keep the root keys before the first TOML section and add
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

If you grant Codex access to Memory with `setup/install-codex-memory.sh`, add
the path to the Memory folder to this list as well. The command prints the path.
Then run the command again so it removes the section it added. The list in the
project settings replaces this list; it does not merge with it.

Replace `<HOME_DIR>` with your actual home directory. TOML does not expand
`$HOME`, so the literal string `"$HOME/.kimi"` does not work here. Keep existing
root keys such as `model` and `model_reasoning_effort` above
`[sandbox_workspace_write]`. Otherwise, TOML treats them as keys in that section.

**Make the security decision explicitly:** In Codex 0.146.0,
`sandbox_workspace_write.network_access = true` enables outbound network access
for all commands in that sandbox. This version does not accept
`[features.network_proxy]`. Do not copy settings from a newer schema without
checking them against the installed binary. The specific risk is that any command
in the sandbox, not just a call to Kimi or Claude, gets unrestricted outbound
network access. A tool that the agent calls inside the sandbox can send data to
any external host. If that level of access is unacceptable, run the peer Session
in a separate trusted terminal instead of loosening the sandbox.

If Claude responds with `Not logged in · Please run /login` inside the sandbox,
do not start the sign-in process again automatically. First, call the same
adapter from a regular terminal. On macOS, this typically means the isolated
process cannot reach Keychain, not that the credentials are gone. Until your
installed Codex offers a narrowly scoped Keychain permission, the standard
Codex→Claude route is a trusted external runner or a separate terminal that
receives the same minimal text projection. Do not enable `danger-full-access`
just to work around this issue.

After saving, fully restart Codex or VS Code and check the Configuration:

```bash
codex debug models
codex doctor
```

Then make a short live call to Kimi through the adapter. Test Claude inside the
sandbox first. If Keychain access fails, retry from a trusted terminal.
Successful Configuration checks do not replace actual responses from Kimi
and Claude.

Run these checks on a small real task:

1. **The agent sees AGENTS.md** — ask it directly, as described in Step 1.
2. **If you set up gateway coordination** — `<agent> mcp list` shows `iwe-local-gateway`.
3. **Make a real file edit with a lock** (only if you set up coordination):
   - Ask the agent to call `acquire_file_lock` on a test file, make a small edit, commit with the correct trailer, and call `release_file_lock`.
   - Check the commit with `git log -1 --format="%H %s%n%b"`. It should contain `Co-Authored-By` with the correct name and domain.
   - Check that the agent releases the lock. A call to `gateway_status` should show `locks: []` again.

If any of these checks fail, do not add the agent to file coordination until you find the cause. An agent that commits without attribution or leaves locks behind creates confusion for the other agents in the Repository.

## How this differs from orchestrating an agent as a Peer partner

Do not confuse this setup with an adapter wrapper (`*-peer-adapter.sh`). With the wrapper, one agent calls another in headless mode as a subordinate Peer partner within a peer Session. One writes, the other critiques, and the first agent controls the entire dialogue. In that scenario, the calling agent orchestrates the called agent. The two agents do not coordinate as independent MCP clients on equal terms through file locks. The setup in this document makes the new agent an independent participant in the Repository, not a subordinate process of another agent.

## If something does not work

1. Check that the path to `proxy.js` in the registration command is absolute and matches the actual location of your `DS-MCP/local-gateway` clone.
2. Check that `IWE_AGENT_ID` in the registration command is unique. Compare it against the IDs of already connected agents using `<agent> mcp list` for each one.
3. If the agent does not support MCP as a client, it cannot participate in file coordination. Stop at Step 1 (AGENTS.md).
4. Check the output of `gateway_status`. A stuck lock (`locks` remains nonempty for a long time) usually means the previous agent did not call `release_file_lock` after committing.
5. If a gateway tool call returns “connect ECONNREFUSED” or a similar error, the daemon is usually not running. Rerun `bash setup/optional/setup-local-gateway.sh`. The Script checks the daemon and starts it if necessary.

## Related documents

- `AGENTS.md` — shared rules for all agents.
- `setup/optional/setup-local-gateway.sh` — installs the gateway: clones it, builds it, and starts the daemon.
- `docs/KIMI-SETUP.md` — Kimi Code setup details and a worked example for Step 5.
- `docs/CHATGPT-CODEX-SETUP.md` — ready-to-use prompts for connecting ChatGPT and Codex to Aisystant MCP (Step 6).
- `docs/inter-agent-handoff.md` — how to transfer context between agents without a shared gateway.
- `memory/agent-vendor-connect-pattern.md` — a short technical card for the same pattern. It serves as a reference for agent Memory, not as step-by-step instructions for a person.

