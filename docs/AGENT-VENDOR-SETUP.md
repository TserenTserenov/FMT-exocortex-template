---
scope: IWE
status: active
title: Connecting a New AI Agent to IWE (Vendor-Agnostic)
updated: 2026-12-08
---

# Connecting a New AI Agent to IWE

> Who this is for: a pilot who wants to connect **any** vendor's AI agent to their fork of `IWE`. This includes Claude Code, Kimi Code, Codex, Hermes, a ChatGPT extension, or any other CLI or IDE agent that works with files and does not yet have its own guide.
> Two cases: **If you are replacing your primary agent** (for example, because your Claude account is blocked), start with [Switching from Claude to another agent](#switching-from-claude-to-another-agent). **If you are adding an agent** alongside one that already works, go straight to Step 1.
> Time: about 15–30 minutes, depending on whether the agent supports MCP out of the box.
> Live test (28 July 2026): four agents (Claude, Kimi, Codex, and Hermes) worked simultaneously on shared files without conflicts.

**The agent itself**, not just a person, can read this document and complete the setup without assuming anything about a particular vendor.

## Switching from Claude to another agent

Your notes, plans, Work Products, rules, and Skills are in your local IWE folder and your Repositories. They stay where they are when you switch agents. Only the program that works with them changes. You lose only the conversations stored by the vendor, for example on claude.ai.

**Step A. Choose a new agent.** Choose an agent that can see and edit files in a folder.

| Agent | How it learns the IWE rules | Where to find details |
|---|---|---|
| Codex (OpenAI): app or VS Code extension | Reads `AGENTS.md` | Step 1 below. To connect the knowledge base, see "Connecting to Codex" in `docs/CHATGPT-CODEX-SETUP.md`. |
| Kimi Code | Reads `AGENTS.md` and loads Skills through `extra_skill_dirs` | `docs/KIMI-SETUP.md` |
| Hermes | Receives instructions through MCP (`get_instructions`); does not read Repository files on its own | The Hermes section of `docs/PORTABILITY.md` |
| Other agents that work with files (Qwen Code, Cursor, Cherry Studio, and others) | Varies. Check using Step 1. | Steps 1, 5, and 6 below |
| Anthropic models through an API intermediary (such as OpenRouter) in one of the agents above | Same as the selected agent | This works, but per-token billing costs noticeably more than a subscription. |

If you need AI right away, including for advice while you set up the new agent, open the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) and sign in with a MIM account that has a MIM subscription. This chat connects to the IWE knowledge base. To give it access to your materials, type "Connect my GitHub." It gives you a GitHub sign-in link and, if needed, a second link to install the `aisystant-knowledge` app, where you choose the Repositories yourself. See Section 1.3c of `docs/SETUP-GUIDE.md` for details. The browser version cannot see the folder on your computer or run commands or Skills. It sees only what you have pushed to GitHub and what has been indexed. Your plan limits the model and query budget. This is enough for advice and step-by-step help with the switch.

**Step B. Open the IWE folder with the new agent without editing anything.** Agents that work with files, such as Codex and Kimi Code, need the folder that contains your Environment. If you use IWE through a program on your computer, the folder already exists. Open it. If you work only in the claude.ai chat and store your records on GitHub, ask the agent to clone your Repository or the Repositories that make up your Environment, then open the cloned folder. If you are using only the browser version for now, you do not need to clone anything. Start with this request: "Read `AGENTS.md` and `CLAUDE.md` at the root. Do not change anything. Explain how you will work here." Use Step 1 below to check the result.

**Step C. Make it your primary agent.** Once the agent answers the request in Step B and you are satisfied with its explanation, ask it to follow Steps 1, 5, and 6 of this document. Tell it explicitly that it is now your primary agent. You need Steps 2–4 (file coordination and attribution) only if several agents work in parallel.

**Your first day with the new agent.** IWE support by agent (as of 1 December 2026):

| Capability | Claude Code | Codex | Kimi Code |
|---|---|---|---|
| Shared IWE rules | Yes | Yes, from `AGENTS.md` | Yes, from `AGENTS.md` |
| Existing Memory (`memory/`) | Yes, reads it automatically | Reads the index at the start of the Session, as specified in `AGENTS.md`. It can add to Memory after you run the first-day command below (tested on a small sample on 8 December 2026). | Does not load it automatically. Ask it to read `memory/MEMORY.md`. |
| IWE Skills | All | Skills with `codex` in the `runs_on` list in their frontmatter are available automatically (Step 5). | Available after you configure `extra_skill_dirs` (`docs/KIMI-SETUP.md`). |
| Safety checks: block irreversible commands and reads of secrets, protect Platform files, and allow commits only in an open Session | Yes | Yes, after you grant two permissions. For the readiness check, see "Safety Checks" in `docs/CHATGPT-CODEX-SETUP.md`. | Available after you run the setup command. It does not check MCP calls or SQL involving personal data. See "Safety Checks" in `docs/KIMI-SETUP.md`. |
| Own name in the session guard (Day Open and Day Close markers) | Yes | Yes, from `.codex/config.toml` | Only if you set `export IWE_AGENT=kimi` in the terminal before launching Kimi. Otherwise, the guard treats it as Claude Code. The Skills set and clear the day marker through a safety check tied to the conversation. Without the safety checks, the Skill stops and waits for your approval. Clear any marker left by a previous version yourself: `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-close --agent kimi` (use `day-open` for Day Open). See `docs/KIMI-SETUP.md` for details. |
| Day Open and Day Close | Yes | Both Skills run to completion and set or clear the agent's own day marker (live run on a separate test installation on 30 November 2026). There is no verified clean close yet: the close verification in that run found missed steps. | No live test yet. |
| Close verification by a Verifier that did not perform the close | Assistant with a clean context | Fallback: `scripts/close_verify_fallback.py`. A second installed agent from a different vendor performs the check. If the Verifier is from the same vendor, the verdict flags weak independence when `--closer` identifies the agent that performed the close, as it does in the `day-close` Skill command. | Same fallback; no live test yet. |
| Scheduled Roles (strategist, extractor) | Yes | No. The Roles call `claude` by default. Using `AI_CLI` to switch to Codex is untested. | No, for the same reason. |

On your first day:
- **Codex: enable the safety checks first.** Grant the two permissions and run the readiness check in the "Safety Checks" section of `docs/CHATGPT-CODEX-SETUP.md`. Without the permissions, Codex skips the checks without warning. Then ask it to run `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" whoami`. Expect `agent: codex`.
- **When Codex reads your Memory, it sends that content to OpenAI.** Review `memory/MEMORY.md` and the entries it links to. Move anything the new vendor does not need to see out of `memory/`. Claude Code will also stop seeing those entries.
- **Codex: allow it to add to Memory.** The Memory folder is outside the workspace, so Codex can only read it without permission. From the workspace, run `bash IWE/setup/install-codex-memory.sh --workspace .` in a regular terminal and restart Codex. The command adds one path to the workspace's `.codex/config.toml`. Codex can then edit any file in the Memory folder, including Protocol files. If you already have custom sandbox settings, the command does not grant access. It reports that it did not grant Memory access and shows what your file needs to contain. Once your file contains those settings, access works even if the command reports the same thing on a later run. This works only in a trusted project. After this command runs, IWE updates treat the Configuration file as yours and do not replace it.
- **Day Open and Day Close.** In Codex, say "Run Day Open" or "Run Day Close." The `day-open` and `day-close` Skills are already available. In Kimi and other agents, give a written instruction: "Read `.claude/skills/day-open/SKILL.md` and follow its steps in order without skipping any. At the end, list the steps you completed." For Day Close, use the same instruction with `.claude/skills/day-close/SKILL.md`.
- **Kimi: enable the safety checks** with the command in the "Safety Checks" section of `docs/KIMI-SETUP.md`. The installation does not enable them on its own.
- **If there are no safety checks, supervise the agent yourself.** This applies to other agents and to Kimi if you do not run the command. Before each push, ask the agent to show the list of changed files. Do not allow it to delete files or edit `.claude/hooks/`, `.codex/`, or `.claude/settings.json` without your explicit approval.
- **If the agent skips a Step, add it to the agent's rules** (`extensions/`) instead of just correcting it once.

**Step D. Verify Day Open and Day Close independently during the first week.** A different model follows instructions differently and may skip items it treats as optional. The Verifier must not be the agent that ran Day Open or Day Close. If you have only one agent, connect the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) to your GitHub account by typing "Connect my GitHub" in the chat. Run Day Close with the new primary agent. After it pushes the records to GitHub, tell the browser version: "Read the Day Close Protocol and my records for today. Check whether every Step in the Protocol is complete. Do not change anything. List any missed items or discrepancies." The browser version sees only the pushed result, not the work on your computer. If you have a second agent from a different vendor, open it in the same folder and give it the same task. For example, Codex can run Day Close and Kimi can verify it. Record any missed steps in the new agent's rules (`extensions/`).

## What you get

- The new agent reads `AGENTS.md` when it opens the Repository and applies the shared IWE rules.
- If the agent edits Repository files at the same time as other agents, it coordinates with them through a shared local file-lock gateway without overwriting their edits.
- The agent's commits have the correct attribution, so you can see which agent changed what.

## Step 1. Read AGENTS.md

The `AGENTS.md` file at the root of the Repository defines the minimum shared rules for any agent that works with files. It is vendor-agnostic. Most modern CLI agents, including Claude Code, Codex, Kimi, and Cline, read it automatically when they open the directory. They do not need additional setup.

**Check:** Open the Repository with the new agent and ask it directly: "Did you read AGENTS.md at the Repository root? List three rules from it." If the agent cannot answer, check whether it automatically reads instruction files at the Repository root. Some vendors provide a separate setting. Search the agent documentation for "project instructions," "system prompt from file," or "AGENTS.md support."

### 1.1. If the agent does not load instructions automatically (tested on Hermes)

Some agents, such as Hermes, do not read `AGENTS.md` automatically and have no setting to enable it. The check above consistently returns "no." Do not look for a hidden flag. Instead, start your first message with an explicit request:

> "Read `AGENTS.md` at the Repository root and follow its rules. Confirm that you read the file and list three rules from it."

The agent usually follows the rules for the rest of the Session without further reminders. The instruction stays in context. What does not carry over is the need to ask the agent to read it in the first place. If the Repository contains several `AGENTS.md` files, the more specific file deeper in the directory tree takes precedence, just as it does for agents that load the files automatically.

## Step 2. Decide whether you need file coordination

You need coordination if another agent or person can work on the same Repository files at the same time. Examples include a person working alongside Claude or several CLI agents running in parallel.

If the agent works alone and never shares files with anyone else, skip Steps 3–4 and go straight to Step 5.

## Step 3. Connect the agent to the local file-lock gateway

IWE uses a local MCP server (`DS-MCP/local-gateway`) that runs a shared file-lock manager. Any agent that supports MCP (Model Context Protocol) as a client can connect to it.

### 3.1. Check whether the agent supports MCP as a client

Check the agent documentation or ask the agent directly: "Can you connect to external MCP servers as a client? Can you pass environment variables when you start the server?"

If yes, the agent usually has a subcommand such as `<agent> mcp add` or a Configuration file (`config.toml`, `config.yaml`, or `settings.json`) where you can add an MCP server entry.

### 3.2. Find the command that starts the local gateway

If `.mcp.json` in your Repository already contains an `iwe-local-gateway` entry, copy `command` and `args` from it. This is the fastest route.

If there is no entry, the gateway is probably not installed. The Template does not bundle it. It is a separate dependency with its own version lifecycle. Install it:

```bash
bash setup/optional/setup-local-gateway.sh
```

The Script clones the gateway at a pinned version, builds it, starts the daemon, and prints a `command`/`args`/`env` block ready to paste into `.mcp.json`. Use it in Step 3.3 below. The command that points to `proxy.js` in this block is `node <absolute-path-to-your-IWE>/DS-MCP/local-gateway/dist/proxy.js`.

**Important:** In the printed block, `env.IWE_AGENT_ID` identifies the agent on whose behalf you run the Script. The default is `claude-code`. When you register the **second and any additional agents**, replace this value with a unique name for each one (see Step 3.3 below). Reusing the same `IWE_AGENT_ID` for different agents silently breaks lock coordination.

### 3.3. Register the agent with a unique IWE_AGENT_ID

Each agent gets a unique identifier through the `IWE_AGENT_ID` environment variable. The local gateway uses it to tell which agent holds a lock on a file. Use a short name without spaces, such as `codex`, `hermes`, `kimikode`, or `chatgpt`.

**General registration syntax (replace the placeholders for your agent):**

```
<agent-command> mcp add iwe-local-gateway --env IWE_AGENT_ID=<unique-agent-name> -- node <path-to-proxy.js>
```

**Three tested examples** (different agents use different registration syntax, but the principle is the same):

```bash
# Codex (standard --env flag for stdio MCP servers)
codex mcp add iwe-local-gateway --env IWE_AGENT_ID=codex -- node /path/to/IWE/DS-MCP/local-gateway/dist/proxy.js

# Hermes (separate --command/--args/--env flags)
hermes mcp add iwe-local-gateway --command node --args /path/to/IWE/DS-MCP/local-gateway/dist/proxy.js --env IWE_AGENT_ID=hermes

# Kimi (uses the MCP client Configuration, not a CLI subcommand; see docs/KIMI-SETUP.md)
```

If the agent has neither an `mcp add` CLI subcommand nor an MCP client Configuration file, it **does not support MCP as a client**. You cannot configure file coordination through the local gateway for that agent. Follow Step 1 only: the agent can read `AGENTS.md` but cannot coordinate access to files. Tell the user directly. Do not invent a workaround.

### 3.4. Verify registration

```bash
<agent> mcp list
```

The output should include `iwe-local-gateway`. If the agent can call MCP tools directly from chat, try calling `gateway_status`. If no agent holds a file lock, the response should include `locks: []` (an empty list of active locks).

## Step 4. Set up the commit attribution line

Add a trailer in this format to the agent Configuration, or use a flag when committing:

```
Co-Authored-By: <Agent Name> <noreply@vendor-domain>
```

For example:
- `Co-Authored-By: Codex <noreply@openai.com>`
- `Co-Authored-By: Hermes <noreply@aisystant.com>`
- `Co-Authored-By: Kimi <noreply@moonshot.cn>`

If you are unsure of the vendor domain, use the official domain of the agent product. On the first real commit, check that the email address does not look like spam and does not trigger errors in the Repository's Git Hooks.

## Step 5. Point the agent to IWE Skills (optional)

If the agent has its own way to discover additional instructions or Skills, like `.claude/skills/` in Claude Code, point it to `.claude/skills/` in your Repository. For an example, see `extra_skill_dirs` in `~/.kimi/config.toml` in `docs/KIMI-SETUP.md`.

If the agent has no Skill discovery mechanism, skip this Step. It does not block other work.

**Codex.** Codex reads Skills only from `.agents/skills` in the IWE workspace. The Template installer and updater add one symbolic link there for each Skill whose frontmatter lists `codex` in `runs_on`. There are no copies: edit the Skill in one place, in `.claude/skills`. Codex does not receive Skills that require a Claude Code-only Capability unless they have a fallback. Close verification by an Assistant with a clean context has a fallback (`scripts/close_verify_fallback.py`), so Codex receives `run-protocol` and `day-close` (live tests on 26 and 30 November 2026). Codex receives Week Close and month close only after their own live tests.

To rebuild the links manually, for example after editing `runs_on` in your own Skill:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

Run this command from the Template folder. In the output, `link` means the Script adds a link, `unlink` means it removes a link, `CONFLICT` means your file or folder occupies the link location (the Script leaves it untouched), and `REFUSED` means the system does not allow the link. Windows can refuse links when Developer Mode is off. Turn it on (Settings → Privacy & security → For developers) and run the command again. There is no copy mode. The Script manages symbolic links from `.agents/skills` to Skill folders in `.claude/skills`. Do not add your own link there. The next update removes it and prints `unlink`. The Script does not distribute a Skill if its folder is itself a symbolic link to a location outside `.claude/skills`.

**Old Skill copies instead of links (request #1878).** If you previously copied Skill folders into `.agents/skills`, each `CONFLICT` line reports whether a copy matches the Skill in `.claude/skills` (`same as`) or differs from it (`differs from`). The `HINT` line lists these copies. The Script leaves them untouched because they may contain your edits. To replace copies with links:

1. Check how the copy differs: `diff -r ~/IWE/.agents/skills/day-close ~/IWE/.claude/skills/day-close`. If the copy contains your edits, move them into your Skill before replacing the copy. Put your own rules in `extensions/`.
2. Run a dry run to see what the Script does without changing anything: `python3 scripts/skill_links.py --workspace ~/IWE --adopt day-close --dry-run`. Repeat `--adopt` to select several copies, or use `--adopt-all` to select all of them.
3. Run the same command without `--dry-run`. The Script moves each selected copy in full to `~/IWE/.backups/skill-copies/codex-<timestamp>/<name>` and puts a symbolic link in its place. It leaves other copies untouched. The `ADOPTED` line shows the Backup folder.
4. To restore the copy, remove the link and move the folder back: `rm ~/IWE/.agents/skills/day-close && mv ~/IWE/.backups/skill-copies/codex-<timestamp>/day-close ~/IWE/.agents/skills/`.

For Kimi Code, use `--agent kimi` (the folder is `.kimi-code/skills`). The Script never moves files or symbolic links that point elsewhere. If `.backups` is a symbolic link, the Script refuses to move the copy. If it cannot create a link, it restores the copy to its original location. It labels any copy it cannot read as `cannot be compared with`. Compare it yourself. The Script does not list or change copies of Skills that no longer target the agent because you removed it from `runs_on`. The agent still sees those copies. Remove them yourself if you no longer need them.

**DeepSeek Harness.** If DeepSeek Harness is installed (`~/.dsh/profiles` exists), the Template installer and updater add the same symbolic links to `.dsh/skills` in the IWE workspace. DSH gets the same set of Skills as Codex. Both the desktop app and the DSH CLI read this folder, according to the DSH documentation. A live test confirms this for the desktop app. Open the IWE workspace itself in DSH. It looks for Skills in the nearest directory with a `.git` entry, or in the open directory if there is no `.git` entry. According to the DSH documentation, if a Skill appears in both `.dsh/skills` and `.agents/skills`, DSH lists it once. To rebuild the links manually, run `bash setup/install-dsh-skills.sh --workspace ~/IWE` from the Template folder.

### Bringing IWE Skills into Codex: step-by-step instructions (version 2)

Use these instructions if you already have IWE and Codex on the same computer, either through the ChatGPT app with Codex or the VS Code extension. You do not need Claude. Version 2 applies to Templates that contain `scripts/skill_links.py` and `scripts/close_verify_fallback.py`. When the steps change, the version number increases and `CHANGELOG.md` gets an entry.

**Step 1. Open Terminal.** Press Cmd+Space, type `Terminal`, and press Enter. A window opens with a blinking prompt. In VS Code, select Terminal → New Terminal. Paste this command into the window and press Enter:

```bash
cd ~/IWE/IWE
```

If the prompt returns without a message, the command succeeds. If you see "No such file or directory," the Template is in a different folder. Change to the folder where you installed it.

**Step 2. Create the links to the Skills.** In the same window, paste this command and press Enter:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

The terminal prints lines like `link: <skill name>` and ends with a summary such as `skill links: 34 new, 0 kept, 0 removed, 0 conflicts, 0 refused`. This Step passes if the summary contains `0 conflicts` and `0 refused`. Otherwise, see the explanations of `CONFLICT` and `REFUSED` above.

**Step 3. Check that the links exist.** In the same window, paste this command and press Enter:

```bash
ls ~/IWE/.agents/skills
```

The list should include `think`, `archgate`, `decompose`, `run-protocol`, `wp-new`, `day-open`, and `day-close`. It is normal for the Template author's Skills and the untested close Skills (`week-close`, `month-close`) to be absent.

**Step 4. Go to the IWE workspace and start Codex.** In the same window, paste the first command and press Enter:

```bash
cd ~/IWE
```

Then paste the second command and press Enter again:

```bash
codex
```

Codex opens with an input field at the bottom. If you see "command not found," the `codex` command is not available in Terminal. Open Codex from the ChatGPT app and select the IWE workspace. If you use VS Code, open the IWE folder (File → Open Folder) and open the Codex panel on the left. Paste this task into the input field and press Enter:

```text
Read the Skill at .agents/skills/think/SKILL.md and use it to decide whether to store a program's settings in a file or a database. Show the stages of the Method.
```

This Step passes if the response contains five headings in this order: Abduction, Deduction, Induction, Audit, Decide. If the headings are missing, check the Codex version. Paste this command into Terminal, not into Codex:

```bash
codex --version
```

Attach the version and the Codex response to an issue in the Template Repository.

**Step 5. Close a Session without Claude.** Codex does not have the Assistant with a clean context that `run-protocol` normally starts. Instead, a second agent runs the final close verification in a separate process through `scripts/close_verify_fallback.py`. The second agent, for example Kimi, must already be connected to IWE. In the Codex window, ask: "Close this Session using the run-protocol Skill." Codex reads the "Fallback" paragraph in Step 4 of the Skill and runs the check. This Step passes if Codex shows a verdict of `pass` or lists findings with `fail`, without silently skipping anything. If the Script returns code `23`, Codex blocks network access or the launch of the second agent. Grant the required permission in Codex or close the Session from a regular terminal. The same paragraph in the Skill explains the other return codes.

**Kimi Code in Terminal (optional).** Kimi Code reads `.claude/skills` automatically. To limit it to shared Skills, run this command in Terminal from `~/IWE`:

```bash
kimi --skills-dir .agents/skills
```

Kimi opens with an input field. This method is untested with the Kimi Code extension for VS Code.

**Not tested in version 2:** Windows (requires Developer Mode; see above), Codex versions other than 0.169, the Kimi Code extension for VS Code, and Week Close and month close (`week-close`, `month-close`) in Codex.

## Step 6. Connect to Aisystant MCP (agents other than Claude)

> Claude Code connects to the Aisystant knowledge base through `claude.ai` connectors (`docs/SETUP-GUIDE.md`, Step 1.3b), with a separate setup page in the browser. Other agents, such as Hermes, connect directly through their own MCP clients without using `claude.ai`. This Step covers those agents. See `docs/CHATGPT-CODEX-SETUP.md` for ready-to-use, step-by-step prompts for ChatGPT, including Business and Enterprise work accounts, and for local Codex.

### 6.1. Check the MCP Configuration

If `.mcp.json` in your Repository already contains an `iwe-knowledge` entry, the installer (`setup.sh`) adds it during setup. Open the file and check `url` and `headers`:

- If it contains `Authorization: Bearer ...`, a previously issued access pass (`IWE_ICT_TOKEN`) already provides authorization. The bot no longer issues new passes. You do not need a browser. Go to Step 6.3.
- If the header is absent, the server uses OAuth2. Authorization takes place on the agent's first actual request to the server, not while `setup.sh` runs.

### 6.2. OAuth2 authorization: what to check

When the agent's MCP client first contacts `iwe-knowledge`, the server requests OAuth2 authorization. This opens the system's **default browser**, which may not be the browser you usually use.

**Before connecting the agent, make sure you are signed in to your Aisystant account in the default browser.** If not, sign in first or temporarily set the browser where you are already signed in as the default. Otherwise, authorization opens in a browser Session where you are not signed in or are signed in to the wrong account. You then need to try again after signing in.

### 6.3. Check that the MCP tools are available

Ask the agent directly: "Which MCP tools are available to you? Are any of them for the knowledge base?" Adapt the wording to the tool names your agent uses. If the agent can call tools directly, ask it to search the knowledge base and check that it returns actual documents rather than a connection error.

### 6.4. Troubleshooting

| Problem | Solution |
|----------|---------|
| The browser does not open automatically (headless or remote Session) | Copy the authorization URL from the agent output and open it manually on any device with a browser and internet access. |
| Authorization succeeds but uses the wrong account | Sign out of the wrong Aisystant account in the default browser and repeat Step 6.2. |
| The agent does not support MCP as a client | The agent cannot connect to the knowledge base this way. See Step 3.1. The same limitation applies here. |

## Connection check (smoke test)

### Codex calls Kimi or Claude as a Peer partner

Use this Step only when Codex launches `kimi-peer-adapter.sh` or
`claude-peer-adapter.sh` as a child process. Running Kimi or Claude on its own
does not require changes to the Codex sandbox.

By default, the local Codex sandbox blocks outbound network access and writes
outside the workspace. Both limits matter: Kimi writes state to
`~/.kimi`, Claude writes to `~/.claude` and `~/.claude.json`, and both clients
contact their APIs. These permissions are sufficient for Kimi, but Claude on
macOS may also need access to a credential in Keychain, which the sandboxed child
process cannot reach. In your user-level `~/.codex/config.toml`, keep the
top-level keys above the first TOML section and add these permissions:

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

If you use `setup/install-codex-memory.sh` to grant Codex access to Memory,
add the Memory folder path to this list as well. The command prints that path.
Then run the command again. The list in the project settings replaces this one
rather than merging with it, so the command removes the section it added.

Replace `<HOME_DIR>` with your actual home directory. TOML does not expand
`$HOME`, so a literal `"$HOME/.kimi"` does not work here. Keep the existing
top-level keys `model` and `model_reasoning_effort` above
`[sandbox_workspace_write]`. Otherwise, TOML treats them as part of that section.

**Make the security decision explicitly:** in Codex 0.146.0,
`sandbox_workspace_write.network_access = true` grants full outbound network
access to commands inside this sandbox. This version does not accept
`[features.network_proxy]`. Do not copy settings from a newer schema without
checking them against the installed binary. The risk is that any command
inside the sandbox, not just a Kimi or Claude call, gets full outbound network
access. A tool the agent calls inside the sandbox can send data to any external
host. If broad network access is unacceptable, run the peer Session from a
separate trusted terminal instead of relaxing the sandbox.

If Claude replies `Not logged in · Please run /login` inside the sandbox, do not
automatically sign in again. First, call the same adapter from a regular terminal.
On macOS, this usually means the isolated process cannot access Keychain, not
that your authorization has expired. Until the installed Codex version offers
a narrow Keychain permission, the standard Codex→Claude path is to use an
external trusted runner or a separate terminal with the same minimal text
Projection. Do not enable `danger-full-access` just to work around this limitation.

After saving, fully restart Codex or VS Code and check the Configuration:

```bash
codex debug models
codex doctor
```

Then make a short live call to Kimi through the adapter. Test Claude inside the
sandbox first. If Keychain access fails, repeat the test from a trusted terminal.
Successful Configuration checks do not replace actual responses from Kimi and Claude.

Run these checks on a small real task:

1. **The agent sees AGENTS.md.** Ask it directly, as described in the check in Step 1.
2. **If gateway coordination is configured,** `<agent> mcp list` shows `iwe-local-gateway`.
3. **Make a real edit with a file lock** (only if you configured coordination):
   - Ask the agent to call `acquire_file_lock` on a test file, make a small edit, commit it with the correct trailer, and call `release_file_lock`.
   - Check the commit: `git log -1 --format="%H %s%n%b"` should show `Co-Authored-By` with the correct name and domain.
   - Check that the agent releases the lock: `gateway_status` should show `locks: []` again.

If any of these checks fail, do not let the agent join file coordination until you identify the cause. Commits without attribution and locks that stay in place confuse the other agents in the Repository.

## How this differs from orchestrating an agent as a Peer partner

Do not confuse this setup with a wrapper adapter (`*-peer-adapter.sh`). In a peer Session, one agent calls another in headless mode as a subordinate Peer partner: one writes, the other critiques, and the first agent controls the exchange. In that scenario, the calling agent orchestrates the called agent. In this guide, two independent MCP clients coordinate as equals through file locks. This setup makes the new agent an independent participant in the Repository, not a child process of another agent.

## If something does not work

1. Check that the path to `proxy.js` in the registration command is absolute and points to your actual clone of `DS-MCP/local-gateway`.
2. Check that the `IWE_AGENT_ID` in the registration command is unique and does not match any connected agent. Run `<agent> mcp list` for each agent that already connects.
3. If the agent does not support MCP as a client, it cannot coordinate file access. Follow Step 1 (`AGENTS.md`) only.
4. Check the output of `gateway_status`. If `locks` stays nonempty for a long time, the previous agent usually did not call `release_file_lock` after committing.
5. If a gateway tool returns `connect ECONNREFUSED` or a similar error, the daemon is usually not running. Rerun `bash setup/optional/setup-local-gateway.sh`. The Script checks the daemon and starts it if needed.

## Related documents

- `AGENTS.md` — shared rules for all agents.
- `setup/optional/setup-local-gateway.sh` — installs the gateway: clones it, builds it, and starts the daemon.
- `docs/KIMI-SETUP.md` — Kimi Code setup details, including a detailed example of Step 5.
- `docs/CHATGPT-CODEX-SETUP.md` — ready-to-use prompts for connecting ChatGPT and Codex to Aisystant MCP (Step 6).
- `docs/inter-agent-handoff.md` — context handoff between agents without a shared gateway.
- `memory/agent-vendor-connect-pattern.md` — a short technical reference on the same pattern, for agent Memory rather than step-by-step setup.

