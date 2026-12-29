---
scope: IWE
status: active
title: Connect a New AI Agent to IWE (Vendor-Agnostic)
updated: 2026-12-08
---

# Connect a New AI Agent to IWE

> Who this is for: a pilot who wants to connect an AI agent from **any** vendor to their fork of `IWE`. This includes Claude Code, Kimi Code, Codex, Hermes, a ChatGPT extension, or any other CLI or IDE agent that works with files and does not yet have its own guide.
> Two cases: if you are **replacing your primary agent** (for example, because your Claude account is blocked), start with [Switch from Claude to another agent](#switch-from-claude-to-another-agent). If you are **adding an agent alongside one already in use**, go straight to step 1.
> Time: about 15–30 minutes, depending on whether the agent supports MCP out of the box.
> A live test on 28 July 2026 ran four agents at once (Claude, Kimi, Codex, and Hermes). They coordinated changes to shared files without conflicts.

**The agent itself**, not just a person, can read this document and complete the setup. The instructions assume no prior knowledge of any specific vendor.

## Switch from Claude to another agent

Your notes, plans, work products, rules, and skills live in your local IWE folder and in your repositories. They stay in place when you switch agents. The only thing that changes is the program that works with them. You lose only the conversations stored by the vendor, for example on claude.ai.

**Step A. Choose a new agent.** Pick an agent that can read and edit files in a folder.

| Agent | How it learns the IWE rules | Where to find details |
|---|---|---|
| Codex (OpenAI): app or VS Code extension | Reads `AGENTS.md` | Step 1 below. To connect the knowledge base, see “Connect to Codex” in `docs/CHATGPT-CODEX-SETUP.md`. |
| Kimi Code | Reads `AGENTS.md` and finds skills through `extra_skill_dirs` | `docs/KIMI-SETUP.md` |
| Hermes | Gets instructions through MCP (`get_instructions`); does not read repository files on its own | The Hermes section of `docs/PORTABILITY.md` |
| Other agents that work with files (Qwen Code, Cursor, Cherry Studio, and others) | Varies by agent; check with step 1 | Steps 1, 5, and 6 below |
| Anthropic models through an API intermediary (such as OpenRouter) in one of the agents above | Depends on the agent you choose | This works, but per-token billing costs considerably more than the subscription. |

If you need AI right away, including for advice while you set up the new agent, sign in to the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) with your own account. You need an active subscription. The chat connects to the IWE knowledge base. To give it access to your materials, type “Connect my GitHub.” It gives you a link to sign in to GitHub and, if needed, a second link to install the `aisystant-knowledge` app, where you choose which repositories to connect. See section 1.3c of `docs/SETUP-GUIDE.md`. The chat cannot see your local folder or run commands or skills. It sees only what you have pushed to GitHub and what has been indexed. Your plan limits the model and request budget. This is enough for advice and step-by-step help with the switch.

**Step B. Open your IWE folder with the new agent without making changes.** Agents such as Codex and Kimi Code work with files on your computer, so they need the folder that contains your environment. If you already use IWE through a desktop program, open the folder you already have. If you worked only in the claude.ai chat and kept your records on GitHub, ask the agent to clone your repository or repositories, then open the cloned folder. If you are using only the browser version for now, you do not need to clone anything. Your first request: “Read `AGENTS.md` and `CLAUDE.md` in the repository root. Do not change anything. Explain how you will work here.” Use step 1 below to check the result.

**Step C. Make it your primary agent.** Once the agent answers the request from step B and you are satisfied with its explanation, ask it to complete steps 1, 5, and 6 of this document. Tell it explicitly that it is now your primary agent. You need steps 2–4 (file coordination and attribution) only if several agents work in parallel.

**Your first day with the new agent.** What each agent supports in IWE (as of 1 December 2026):

| Capability | Claude Code | Codex | Kimi Code |
|---|---|---|---|
| Common IWE rules | Yes | Yes, from `AGENTS.md` | Yes, from `AGENTS.md` |
| Existing memory (`memory/`) | Yes, reads it automatically | Reads the index at the start of the session, as instructed in `AGENTS.md`. It can add to memory after you run the first-day command below (tested on 8 December 2026 with a small sample memory). | Does not load it automatically. Ask it to read `memory/MEMORY.md`. |
| IWE skills | All | Skills whose frontmatter lists `codex` in `runs_on`. They are linked automatically (step 5). | After you configure `extra_skill_dirs` (`docs/KIMI-SETUP.md`). |
| Safety checks: block irreversible commands and reads of secrets, protect platform files, and allow commits only in an open session | Yes | Yes, after you grant two approvals. See “Safety Checks” in `docs/CHATGPT-CODEX-SETUP.md` for the readiness check. | After you run the setup command. Does not check MCP calls or SQL involving personal data. See “Safety Checks” in `docs/KIMI-SETUP.md`. |
| Its own name in the session guard (Day Open and Day Close markers) | Yes | Yes, from `.codex/config.toml` | Only if you set `export IWE_AGENT=kimi` in the terminal before launch. Otherwise, the guard treats it as Claude Code. The skills set and clear the day marker through a safety check tied to the conversation. Without the safety checks, the skill stops and continues only when you tell it to. Clear any marker left by an older version yourself: `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-close --agent kimi` (use `day-open` for Day Open). See `docs/KIMI-SETUP.md` for details. |
| Day Open and Day Close | Yes | The skills run to completion and set and clear Codex's own day marker (live test on a separate installation on 30 November 2026). A clean close has not yet been verified: the closing check found missed steps in that test. | Not tested live. |
| Closing check by a verifier that did not perform the close | Assistant with a fresh context | The fallback `scripts/close_verify_fallback.py` uses a second installed agent from another vendor. If the verifier uses the same vendor, the verdict indicates weak independence, provided the caller identifies the closing agent with `--closer`, as the `day-close` skill does. | Same fallback; not tested live. |
| Scheduled roles (strategist, extractor) | Yes | No. By default, the roles call `claude`. Setting `AI_CLI` to use Codex has not been tested. | No, for the same reason. |

On your first day:
- **Codex: enable the safety checks first.** Grant the two approvals and run the readiness check in “Safety Checks” in `docs/CHATGPT-CODEX-SETUP.md`. Without the approvals, Codex does not run the checks or warn you. Then ask it to run `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" whoami`. Expect `agent: codex`.
- **When Codex reads your memory, it sends that content to OpenAI.** Review `memory/MEMORY.md` and the records it links to. Move anything the new vendor should not see out of `memory/`. Claude Code also loses access to the records you move.
- **Codex: grant write access to memory.** The memory folder is outside the workspace, so without permission Codex can only read it. From the workspace, run `bash IWE/setup/install-codex-memory.sh --workspace .` in a regular terminal and restart Codex. The command adds one path to the workspace's `.codex/config.toml`. Codex can then change any file in the memory folder, including protocol files. If you already have custom sandbox settings, the command does not grant access. It reports that it did not enable memory access and shows what your file needs to contain. Once those settings are in place, access is configured even if the command reports the same thing on a later run. This works only in a trusted project. After you run the command, IWE updates treat the configuration file as yours and do not replace it.
- **Day Open and Day Close.** In Codex, say “Run Day Open” or “Run Day Close.” The `day-open` and `day-close` skills are already linked. In Kimi and other agents, use a text request: “Read `.claude/skills/day-open/SKILL.md` and follow its steps in order without skipping any. At the end, list the steps you completed.” For Day Close, use `.claude/skills/day-close/SKILL.md` instead.
- **Kimi: enable the safety checks** with the command in “Safety Checks” in `docs/KIMI-SETUP.md`. The installation does not enable them.
- **If there are no safety checks (other agents, or Kimi without that command), check changes yourself.** Before every push, ask the agent to show you the list of changed files. Do not let it delete files or edit `.claude/hooks/`, `.codex/`, or `.claude/settings.json` without your approval.
- **If an agent skips a step, add it to the agent's rules** (`extensions/`) instead of just correcting it once.

**Step D. Independently verify Day Open and Day Close for the first week.** A different model may follow the instructions differently and skip steps it considers optional. Use a verifier that did not run the procedure. If you have one agent, connect the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) to your GitHub account by typing “Connect my GitHub” in the chat. Have your new primary agent run Day Close. Once it pushes the records to GitHub, ask the browser version: “Read the Day Close protocol and my records for today. Check whether I completed every step in the protocol. Do not change anything. List any missed steps and discrepancies.” It sees only what you pushed, not the work on your computer. If you have a second agent from another vendor (for example, Codex ran Day Close and Kimi checks it), open the second agent in the same folder and give it the same request. Add any missed steps to the new agent's rules (`extensions/`).

## What you get

- When the new agent opens the repository, it reads `AGENTS.md` and applies the common IWE rules.
- If the agent edits repository files at the same time as other agents, it coordinates with them through a shared local locking gateway so it does not overwrite their changes.
- The agent's commits have the correct attribution, so you can see which agent changed what.

## Step 1. Read AGENTS.md

The `AGENTS.md` file at the repository root contains the minimum rules that apply to any agent that works with files, regardless of vendor. Most modern CLI agents (Claude Code, Codex, Kimi, and Cline) read it automatically when they open the directory. No extra configuration is necessary.

**Check:** Open the repository with the new agent and ask it directly: “Did you read AGENTS.md at the repository root? List three rules from it.” If the agent cannot answer, check whether it can automatically read instruction files at the repository root. Some vendors require a separate setting. Search the agent documentation for “project instructions,” “system prompt from file,” or “AGENTS.md support.”

### 1.1. If the agent does not load the file automatically (tested with Hermes)

Some agents, including Hermes, do not read `AGENTS.md` automatically and have no setting to do so. The check above consistently returns “no.” There is no need to look for a hidden flag. Instead, give the agent this explicit instruction in your first message:

> “Read `AGENTS.md` at the repository root and follow its rules. Confirm that you read it and list three rules from it.”

The agent usually follows the rules for the rest of the session without further reminders. It remembers the instruction within the session; what it does not know in a new session is that you need it to read the file. If the repository tree contains several `AGENTS.md` files, the more specific one (deeper in the directory tree) takes precedence, just as it does for agents that load these files automatically.

## Step 2. Decide whether you need file coordination

You need it if another agent can work on the same repository files at the same time. This includes a person working alongside Claude or several CLI agents working in parallel.

You do not need it if the agent works alone and never shares files with others. In that case, skip steps 3–4 and go straight to step 5.

## Step 3. Connect the agent to the local locking gateway

IWE uses a local MCP server (`DS-MCP/local-gateway`) that runs a shared file lock manager. Any agent with MCP (Model Context Protocol) client support can connect to it.

### 3.1. Check whether the agent supports MCP as a client

Check the agent's documentation or ask it directly: “Can you connect to external MCP servers as a client, and can you pass environment variables when you start the server?”

If so, the agent usually has a subcommand such as `<agent> mcp add` or a configuration file (`config.toml`, `config.yaml`, or `settings.json`) where you can add an MCP server entry.

### 3.2. Find the command that starts the local gateway

If your repository's `.mcp.json` already has an `iwe-local-gateway` entry, someone has already set up the gateway. Copy `command` and `args` from that entry.

If there is no entry, the gateway is probably not installed. The template does not bundle it. It is a separate dependency with its own release cycle. Install it:

```bash
bash setup/optional/setup-local-gateway.sh
```

The script clones the gateway at a pinned version, builds it, starts the daemon, and prints a `command`/`args`/`env` block ready to paste into `.mcp.json`. Use it in step 3.3 below. The command in that block points to `proxy.js` as follows: `node <absolute-path-to-your-IWE>/DS-MCP/local-gateway/dist/proxy.js`.

**Important:** The printed block sets `env.IWE_AGENT_ID` to the name of the agent that ran the script, or to `claude-code` by default. When you register a **second or subsequent agent**, replace this value with a unique name for each agent (see step 3.3 below). If two agents share an `IWE_AGENT_ID`, lock coordination fails without warning.

### 3.3. Register the agent with a unique IWE_AGENT_ID

Each agent gets a unique identifier through the `IWE_AGENT_ID` environment variable. The local gateway uses it to tell which agent holds a file lock. Use a short name without spaces, such as `codex`, `hermes`, `kimikode`, or `chatgpt`.

**General registration syntax (replace the placeholders for your agent):**

```
<agent-command> mcp add iwe-local-gateway --env IWE_AGENT_ID=<unique-agent-name> -- node <path-to-proxy.js>
```

**Three tested examples** (registration syntax varies by agent, but the principle is the same):

```bash
# Codex (standard --env flag for stdio MCP servers)
codex mcp add iwe-local-gateway --env IWE_AGENT_ID=codex -- node /path/to/IWE/DS-MCP/local-gateway/dist/proxy.js

# Hermes (separate --command/--args/--env flags)
hermes mcp add iwe-local-gateway --command node --args /path/to/IWE/DS-MCP/local-gateway/dist/proxy.js --env IWE_AGENT_ID=hermes

# Kimi (use the MCP client configuration, not a CLI subcommand; see docs/KIMI-SETUP.md)
```

If the agent has neither an `mcp add` subcommand nor an MCP client configuration file, it **does not support MCP as a client**. You cannot configure it to coordinate through the local gateway. The agent can still complete step 1 (read AGENTS.md), but it cannot coordinate file access. Tell the user directly rather than inventing a workaround.

### 3.4. Check the registration

```bash
<agent> mcp list
```

The output should include `iwe-local-gateway`. If the agent can call MCP tools directly from chat, try calling `gateway_status`. It should return `locks: []` (an empty list of active locks) if no agent currently holds a file lock.

## Step 4. Set up the commit attribution line

Add a trailer in the following format to the agent's configuration, or use a flag when committing:

```
Co-Authored-By: <Agent name> <noreply@vendor-domain>
```

For example:
- `Co-Authored-By: Codex <noreply@openai.com>`
- `Co-Authored-By: Hermes <noreply@aisystant.com>`
- `Co-Authored-By: Kimi <noreply@moonshot.cn>`

If you are not sure which vendor domain to use, use the official domain for the agent's product. On the first real commit, check that the email address does not look like spam and that the repository's git hooks accept it.

## Step 5. Point the agent to IWE skills (optional)

If the agent has its own way to discover additional instructions or skills, like `.claude/skills/` in Claude Code, point it to `.claude/skills/` in your repository. For an example, see the Kimi setup (`extra_skill_dirs` in `~/.kimi/config.toml`, described in `docs/KIMI-SETUP.md`).

If the agent has no such mechanism, skip this step. It does not block the agent's other work.

**Codex.** Codex reads skills only from `.agents/skills` in the IWE workspace. Template installation and updates create one link there for each skill that lists `codex` in `runs_on` in its frontmatter. There are no copies. Edit each skill in one place: `.claude/skills`. Codex does not get skills that require Claude Code features unless those skills have a fallback. The closing check normally uses an Assistant with a fresh context, and it has a fallback (`scripts/close_verify_fallback.py`). Codex gets the `run-protocol` and `day-close` skills (tested live on 26 and 30 November 2026). It gets the week and month closing skills once each passes a live test.

To rebuild links manually, for example after editing `runs_on` in one of your skills:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

Run the command from the template folder. In the output, `link` means the script created a link, and `unlink` means it removed one. `CONFLICT` means a file or folder of yours occupies the link's location, so the script leaves it alone. `REFUSED` means the system did not allow the script to create the link. This can happen on Windows when Developer Mode is off. Turn it on (Settings → Privacy & security → For developers) and run the command again. There is no copy mode. The script manages links from `.agents/skills` to skill folders in `.claude/skills`. Do not add your own link there. The next update removes it and prints `unlink`. The script does not link to a skill folder that itself points outside `.claude/skills`.

**Old skill copies instead of links.** If you previously copied skill folders to `.agents/skills`, a `CONFLICT` line for each copy tells you whether it matches the skill in `.claude/skills` (`same as`) or differs (`differs from`). The `HINT` line lists these copies. The script leaves them alone because they may contain your changes. To replace copies with links:

1. Check how the copy differs: `diff -r ~/IWE/.agents/skills/day-close ~/IWE/.claude/skills/day-close`. If the copy contains your changes, move them to your own skill (or move your rules to `extensions/`) before replacing it.
2. Run a dry run to see what changes without modifying anything: `python3 scripts/skill_links.py --workspace ~/IWE --adopt day-close --dry-run`. Repeat `--adopt` for multiple copies, or use `--adopt-all` for all of them.
3. Run the same command without `--dry-run`. The script moves each selected copy in full to `~/IWE/.backups/skill-copies/codex-<timestamp>/<name>` and puts a link in its place. It leaves other copies unchanged. The `ADOPTED` line names the backup folder.
4. To restore a copy, remove the link and move the folder back: `rm ~/IWE/.agents/skills/day-close && mv ~/IWE/.backups/skill-copies/codex-<timestamp>/day-close ~/IWE/.agents/skills/`.

For Kimi Code, use `--agent kimi` (the folder is `.kimi-code/skills`). The script never moves files or links that point elsewhere. If `.backups` is a link, the script refuses to move the copy. If it cannot create the link, it restores the copy to its original location. It marks any copy it cannot read with `cannot be compared with`. Compare that copy yourself. The script does not list or change copies of skills that are no longer available to the agent because it was removed from `runs_on`. The agent still sees those copies. Delete them yourself if you no longer need them.

**DeepSeek Harness.** If DeepSeek Harness is installed (the `~/.dsh/profiles` folder exists), template installation and updates create the same type of links in `.dsh/skills` in the IWE workspace, for the same set of skills as Codex. Both the desktop app and the DSH CLI read this folder, according to the DSH documentation. The desktop app was tested live. Open the IWE workspace itself in DSH. It looks for skills in the nearest folder with `.git`, or in the opened folder itself if there is no `.git`. According to the DSH documentation, if a skill appears in both `.dsh/skills` and `.agents/skills`, DSH lists it only once. To rebuild the links manually, run `bash setup/install-dsh-skills.sh --workspace ~/IWE` from the template folder.

### Bring IWE skills into Codex: step-by-step instructions (version 2)

Use these instructions if you already have IWE and Codex on the same computer, either through the ChatGPT app with Codex or the VS Code extension. You do not need Claude. Version 2 applies to the template that includes `scripts/skill_links.py` and `scripts/close_verify_fallback.py`. When the steps change, the version number increases and an entry appears in `CHANGELOG.md`.

**Step 1. Open Terminal.** Press Cmd+Space, type `Terminal`, and press Enter. A window opens with a blinking prompt. In VS Code, use Terminal → New Terminal. Paste this command into the window and press Enter:

```bash
cd ~/IWE/IWE
```

If the prompt returns without a message, the command succeeded. If you see “No such file or directory,” your template is in a different folder. Go to the folder where you installed it.

**Step 2. Create the skill links.** Paste the command into the same window and press Enter:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

The command prints lines such as `link: <skill name>` and ends with a summary such as `skill links: 34 new, 0 kept, 0 removed, 0 conflicts, 0 refused`. The step succeeds if the summary shows `0 conflicts` and `0 refused`. Otherwise, see the explanations of `CONFLICT` and `REFUSED` above.

**Step 3. Check that the links are in place.** Paste the command into the same window and press Enter:

```bash
ls ~/IWE/.agents/skills
```

The command lists the skill names. Expect `think`, `archgate`, `decompose`, `run-protocol`, `wp-new`, `day-open`, and `day-close`. The template author's skills and the closing skills that have not yet been tested (`week-close`, `month-close`) are not listed. This is expected.

**Step 4. Go to the IWE workspace and start Codex.** Paste the first command into the same window and press Enter:

```bash
cd ~/IWE
```

Then paste the second command and press Enter again:

```bash
codex
```

Codex opens with an input field at the bottom. If you see “command not found,” the `codex` command is not available in Terminal. Open Codex from the ChatGPT app and select your IWE workspace. If you use VS Code, open the IWE folder (File → Open Folder) and open the Codex panel on the left. Paste this task into the input field and press Enter:

```text
Read the skill at .agents/skills/think/SKILL.md and use it to decide whether to store the application's settings in a file or in a database. Show the phases of the method.
```

The step succeeds if the reply contains five headings in this order: Abduction, Deduction, Induction, Audit, Decide. If the headings are missing, find the Codex version by running this command in Terminal, not in Codex:

```bash
codex --version
```

Include the version and the Codex reply when you file an issue in the template repository.

**Step 5. Close a session without Claude.** Codex does not have the fresh-context Assistant that the `run-protocol` skill normally starts. At the last step of the close, another agent runs the closing check in a separate process through `scripts/close_verify_fallback.py`. You need a second agent already connected to IWE, such as Kimi. Ask Codex in its window: “Close the session using the run-protocol skill.” Codex reads the “Fallback” paragraph in step 4 of the skill and runs the check. The step succeeds if Codex shows a `pass` verdict or a list of findings (`fail`) and does not silently skip anything. If the script returns code `23`, Codex blocked network access or blocked the second agent from starting. Approve the request in the Codex window or close the session from a regular Terminal. The same paragraph in the skill explains the other codes.

**Kimi Code in Terminal (optional).** Kimi Code reads `.claude/skills` on its own. To make it see only the shared skills, run this command in Terminal from `~/IWE`:

```bash
kimi --skills-dir .agents/skills
```

Kimi opens with an input field. This method has not been tested with the Kimi Code extension in VS Code.

**Not tested in version 2:** Windows (requires Developer Mode; see above), Codex versions other than 0.169, the Kimi Code extension in VS Code, and week and month closing (`week-close`, `month-close`) in Codex.

## Step 6. Connect to Aisystant MCP (agents other than Claude)

> Claude Code connects to the Aisystant knowledge base through `claude.ai` connectors (`docs/SETUP-GUIDE.md`, step 1.3b). It has a separate setup page in the browser. Other agents, such as Hermes, connect directly through their own MCP client without `claude.ai`. This step is for those agents. For ready-to-use, step-by-step prompts for ChatGPT (including work Business or Enterprise accounts) and local Codex, see `docs/CHATGPT-CODEX-SETUP.md`.

### 6.1. Check the MCP configuration

If your repository's `.mcp.json` already has an `iwe-knowledge` entry, the installer (`setup.sh`) created it during setup. Open the file and check `url` and `headers`:

- If it contains `Authorization: Bearer ...`, authorization already uses a previously issued access pass (`IWE_ICT_TOKEN`). The bot no longer issues new passes. You do not need a browser. Go to step 6.3.
- If there is no header, the server uses OAuth2. Authorization takes place when the agent first calls the server, not when you run `setup.sh`.

### 6.2. OAuth2 authorization: what to check

When the agent's MCP client first calls `iwe-knowledge`, the server requests OAuth2 authorization. This opens your system's **default browser**. That is the browser your operating system sets as the default, not necessarily the one you normally use.

**Before connecting the agent, make sure you are already signed in to your Aisystant account in the default browser.** If not, sign in first or temporarily switch your default to a browser where you are already signed in. Otherwise, the authorization page opens with no active session or with another person's session, and you need to try again after signing in.

### 6.3. Check that the MCP tools are available

Ask the agent directly, using whatever wording it uses for its tools: “Which MCP tools can you access? Are any of them for knowledge or the knowledge base?” If the agent can call tools directly, ask it to search the knowledge base and check that it returns real documents rather than a connection error.

### 6.4. Troubleshooting

| Problem | Solution |
|----------|---------|
| The browser does not open automatically (headless or remote session) | Copy the authorization URL from the agent's output and open it manually on any device with a browser and internet access. |
| Authorization succeeds with the wrong account | Sign out of the other Aisystant account in the default browser and repeat step 6.2. |
| The agent does not support MCP as a client | The agent cannot connect to the knowledge base this way. The same limitation applies here as in step 3.1. |

## Verify the connection (smoke test)

### Codex calls Kimi or Claude as a peer partner

You need this step only when Codex starts `kimi-peer-adapter.sh` or `claude-peer-adapter.sh` as a child process. Running Kimi or Claude on its own does not require changes to the Codex sandbox.

By default, the local Codex sandbox blocks outbound network access and writes outside the workspace. Both restrictions matter: Kimi writes state to `~/.kimi`, Claude writes to `~/.claude` and `~/.claude.json`, and both clients call their APIs. The permissions below are enough for Kimi. For Claude on macOS, they may be necessary but not sufficient: Claude may store its active sign-in credentials in Keychain, which a sandboxed child process cannot access. In your user-level `~/.codex/config.toml`, keep the top-level keys before the first TOML section and add these permissions:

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

If you used `setup/install-codex-memory.sh` to give Codex access to memory, add the path to the memory folder to this list as well. The command prints the path. Run the command again after adding it. The list in the project settings replaces this list rather than merging with it, so the command removes the section it added.

Replace `<HOME_DIR>` with your actual home directory. TOML does not expand `$HOME`, so a literal `"$HOME/.kimi"` does not work here. Keep existing top-level keys `model` and `model_reasoning_effort` above `[sandbox_workspace_write]`. Otherwise, TOML treats them as part of that section.

**Make the security decision explicitly.** In Codex 0.146.0, `sandbox_workspace_write.network_access = true` enables outbound network access for all commands in that sandbox. This version does not accept `[features.network_proxy]`. Do not copy settings from a newer schema without checking them against the installed binary. The risk is that any command in the sandbox, not just a Kimi or Claude call, gets outbound network access. A tool the agent calls in the sandbox can send data to any external host. If that is unacceptable, run the peer session from a separate trusted terminal instead of relaxing the sandbox.

If Claude responds with `Not logged in · Please run /login` inside the sandbox, do not automatically sign in again. Call the same adapter from a regular terminal first. On macOS, this usually means the sandboxed process cannot access Keychain, not that Claude has lost its sign-in state. If your installed Codex does not offer a narrowly scoped Keychain permission, use a trusted external runner or a separate terminal for Codex→Claude calls, with the same minimal text projection. Do not enable `danger-full-access` just to get around this limitation.

After saving, fully restart Codex or VS Code and check the configuration:

```bash
codex debug models
codex doctor
```

Then make a short live call to Kimi through the adapter. Test Claude inside the sandbox first. If Keychain access fails, repeat the call from a trusted terminal. Successful configuration commands do not replace actual responses from Kimi and Claude.

Use a small real task to run these checks:

1. **The agent can read AGENTS.md** — ask it directly, as in step 1.
2. **If you configured coordination through the gateway** — `<agent> mcp list` shows `iwe-local-gateway`.
3. **Edit a real file under a lock** (only if you configured coordination):
   - Ask the agent to call `acquire_file_lock` on a test file, make a small edit, commit it with the correct trailer, and call `release_file_lock`.
   - Check the commit with `git log -1 --format="%H %s%n%b"`. It should contain `Co-Authored-By` with the correct name and domain.
   - Check that the agent released the lock: call `gateway_status` again and expect `locks: []`.

If any of these checks fail, do not let the agent participate in file coordination until you find the cause. An agent that commits without attribution or leaves locks in place makes it harder for other agents to work in the repository.

## How this differs from orchestrating an agent as a peer partner

This setup is not the same as using an adapter wrapper (`*-peer-adapter.sh`) for one agent to call another as a headless subordinate peer partner in a peer session. In that scenario, one agent writes, the other critiques, and the first agent controls the whole conversation. The calling agent orchestrates the other agent. They are not two independent MCP clients coordinating as equals through locks. The setup in this document makes the new agent an independent participant in the repository, not a subprocess of another agent.

## If something does not work

1. Check that the path to `proxy.js` in the registration command is absolute and matches the actual location of your `DS-MCP/local-gateway` clone.
2. Check that the `IWE_AGENT_ID` in the registration command is unique. Run `<agent> mcp list` for each connected agent to check for duplicates.
3. If the agent does not support MCP as a client, it cannot coordinate file access. Stop at step 1 (AGENTS.md).
4. Check the output of `gateway_status`. A lock that persists for a long time (`locks` is not empty) usually means the previous agent did not call `release_file_lock` after committing.
5. If a gateway tool call returns `connect ECONNREFUSED` or a similar error, the daemon is probably not running. Run `bash setup/optional/setup-local-gateway.sh` again. The script checks the daemon and starts it if needed.

## Related documents

- `AGENTS.md` — common rules for all agents.
- `setup/optional/setup-local-gateway.sh` — gateway installation (clone, build, and start the daemon).
- `docs/KIMI-SETUP.md` — Kimi Code setup, with a detailed example for step 5.
- `docs/CHATGPT-CODEX-SETUP.md` — ready-to-use prompts for connecting ChatGPT and Codex to Aisystant MCP (step 6).
- `docs/inter-agent-handoff.md` — pass context between agents without a shared gateway.
- `memory/agent-vendor-connect-pattern.md` — a short technical card for the same pattern. It is a reference for agent memory, not a step-by-step guide for people.

