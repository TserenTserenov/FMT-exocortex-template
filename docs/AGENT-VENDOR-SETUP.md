---
scope: IWE
status: active
title: Connecting a New AI Agent to IWE (Vendor-Agnostic)
updated: 2026-12-08
---

# Connecting a new AI agent to IWE

> Who this is for: anyone who wants to connect **any** vendor's AI agent to their fork of `IWE`. This includes Claude Code, Kimi Code, Codex, Hermes, a ChatGPT extension, or any other file-based CLI or IDE agent without a dedicated guide.
> Two cases: **If you are replacing your primary agent** (for example, because your Claude account is blocked), start with [Moving from Claude to another agent](#moving-from-claude-to-another-agent). **If you are adding an agent alongside an existing one**, go straight to Step 1.
> Time: about 15–30 minutes, depending on whether the agent supports MCP out of the box.
> A live test on 28 July 2026 ran four agents at once (Claude, Kimi, Codex, and Hermes). They coordinated changes to shared files without conflicts.

**The agent itself**, not just the person using it, can read this document and complete the setup without assuming any prior knowledge of the vendor.

## Moving from Claude to another agent

Your notes, plans, work products, rules, and skills live in the IWE folder on your computer and in your repositories. They stay where they are when you switch agents. Only the program that works with them changes. You lose only the conversations stored by the vendor, for example on claude.ai.

**Step A. Choose a new agent.** You need an agent that can see and edit files in a folder.

| Agent | How it learns the IWE rules | Where to find details |
|---|---|---|
| Codex (OpenAI): app or VS Code extension | Reads `AGENTS.md` | Step 1 below. To connect the knowledge base, see `docs/CHATGPT-CODEX-SETUP.md`, “Connecting to Codex” |
| Kimi Code | Reads `AGENTS.md` and loads skills through `extra_skill_dirs` | `docs/KIMI-SETUP.md` |
| Hermes | Receives instructions through MCP (`get_instructions`); does not read repository files on its own | `docs/PORTABILITY.md`, Hermes section |
| Other file-based agents (Qwen Code, Cursor, Cherry Studio, and others) | Varies by agent; check with Step 1 | Steps 1, 5, and 6 below |
| Anthropic models through an API provider such as OpenRouter, in one of the agents above | Uses the chosen agent's mechanism | This works, but per-token billing costs noticeably more than the subscription |

If you need AI right away, including for advice while you set up the new agent, use the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/). Sign in with your account. You need an active subscription. This chat connects to the IWE knowledge base. To give it access to your materials, type “Connect my GitHub.” It gives you a GitHub sign-in link and, if needed, a second link to install the `aisystant-knowledge` app. You choose which repositories the app can access. For details, see `docs/SETUP-GUIDE.md`, section 1.3c. The chat cannot see folders on your computer or run commands or skills. It sees only content already pushed to GitHub and indexed. Your plan limits the model and query budget. This is enough for advice and step-by-step help with the move.

**Step B. Open the IWE folder in the new agent without making changes.** File-based agents such as Codex and Kimi Code work with files on your computer, so they need the folder that contains your environment. If you already use IWE through a program on your computer, open the existing folder. If you only used the claude.ai chat and kept your records in GitHub, ask the agent to clone your repository or environment repositories, then open the cloned folder. If you are using only the browser version for now, you do not need to clone anything. Start with: “Read `AGENTS.md` and `CLAUDE.md` at the root. Do not change anything. Explain how you will work here.” Use Step 1 below to check the answer.

**Step C. Make it your primary agent.** Once the agent responds to Step B and you are satisfied with its explanation, ask it to complete Steps 1, 5, and 6 of this document. Tell it explicitly that it is now your primary agent. You only need Steps 2–4, which cover file coordination and attribution, if multiple agents work in parallel.

**Your first day with the new agent.** IWE support by agent (as of 1 December 2026):

| Capability | Claude Code | Codex | Kimi Code |
|---|---|---|---|
| Shared IWE rules | Yes | Yes, from `AGENTS.md` | Yes, from `AGENTS.md` |
| Existing memory (`memory/`) | Reads it automatically | Reads the index at the start of the session, as specified in `AGENTS.md`. It can add to memory after you run the first-day command below. A test on 8 December 2026 confirmed this with a small sample memory. | Does not load it automatically. Ask it to read `memory/MEMORY.md`. |
| IWE skills | All skills | Automatically loads skills that list `codex` in the `runs_on` field of their header (Step 5) | Loads them after you configure `extra_skill_dirs` (`docs/KIMI-SETUP.md`) |
| Safety checks: block irreversible commands and reads of secrets, protect platform files, and allow commits only in an open session | Yes | Yes, after you grant two permissions. For the readiness check, see “Safety checks” in `docs/CHATGPT-CODEX-SETUP.md`. | Yes, after you run the setup command, except for checks on MCP calls and SQL involving personal data. See “Safety checks” in `docs/KIMI-SETUP.md`. |
| Own name in the session guard (day-opening and day-closing markers) | Yes | Yes, from `.codex/config.toml` | Yes, based on the Kimi process that launches the command. On Windows or when launching from inside Claude Code, set the name before launch: `export IWE_AGENT=kimi`. Otherwise, the session guard identifies it as Claude Code. Skills set and clear the day marker through a safety check tied to the conversation. Without the safety checks enabled, the skill stops and continues only when you tell it to. To clear a marker left by an older version, run `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-close --agent kimi` yourself (use `day-open` for day opening). See `docs/KIMI-SETUP.md` for details. |
| Day opening and closing | Yes | The skills run to completion and set and clear the agent's own day marker. A live run on a separate test installation confirmed this on 30 November 2026. A clean close is still unconfirmed: the closing review found omissions in that run. | No live test yet |
| Closing review by a verifier that did not perform the close | A helper with a fresh context | Fallback: `scripts/close_verify_fallback.py`. A second installed agent from a different vendor performs the review. If the verifier is from the same vendor, the verdict flags weak independence when `--closer` identifies the agent that performed the close, as in the `day-close` skill command. | Same fallback; no live test yet |
| Scheduled roles (strategist, extractor) | Yes | No. By default, the roles call `claude`. Using `AI_CLI` to switch to Codex remains untested. | No, for the same reason |

On the first day:
- **Codex: enable the safety checks first.** Grant the two permissions and run the readiness check in “Safety checks” in `docs/CHATGPT-CODEX-SETUP.md`. Without the permissions, Codex skips the checks without warning. Then ask it to run `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" whoami`. Expect `agent: codex`.
- **When Codex reads your memory, it sends the contents to OpenAI.** Review `memory/MEMORY.md` and the records it links to. Move anything the new vendor does not need to see out of `memory/`. Claude Code also stops seeing those records.
- **Codex: allow it to add to memory.** The memory directory is outside the workspace. Without permission, Codex can only read it. From the workspace, run `bash IWE/setup/install-codex-memory.sh --workspace .` in a regular terminal, then restart Codex. The command adds one path to the workspace's `.codex/config.toml`. After that, Codex can edit any file in the memory directory, including protocol files. If you already have custom sandbox settings, the command grants no access. It reports that it did not enable memory access and shows what your file needs to contain. If the file already contains those settings, no further change is needed, even if the command prints the same message next time. This works only in a trusted project. After you run the command, IWE updates treat the configuration file as yours and do not replace it.
- **Open and close the day.** In Codex, say “Open the day” or “Close the day.” It already has the `day-open` and `day-close` skills. In Kimi or another agent, say: “Read `.claude/skills/day-open/SKILL.md` and follow its steps in order without skipping any. At the end, list the steps you completed.” For closing, use the same prompt with `.claude/skills/day-close/SKILL.md`.
- **Kimi: enable the safety checks** with the command in “Safety checks” in `docs/KIMI-SETUP.md`. Installation alone does not enable them.
- **Monitor agents yourself where safety checks are unavailable** (other agents, or Kimi without the setup command). Before every push, ask the agent to show the list of changed files. Do not let it delete files or edit `.claude/hooks/`, `.codex/`, or `.claude/settings.json` without your explicit approval.
- **If the agent skips a step, record it in the agent's rules** (`extensions/`) rather than fixing it only once.

**Step D. For the first week, have someone else check day opening and closing.** Another model may interpret the instructions differently and skip steps it considers optional. Use a verifier that did not perform the opening or closing. If you have only one agent, connect the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) to your GitHub by typing “Connect my GitHub” in the chat. Close the day with your new primary agent. Once it pushes your records to GitHub, ask the browser version: “Read the day-closing protocol and my records for today. Check whether every step in the protocol is complete. Do not change anything. List any missed steps and discrepancies.” It sees only the result you pushed, not the work on your computer. If you have a second agent from another vendor (for example, Codex closes the day and Kimi checks it), open it in the same folder and give it the same task. Record any omissions in the new agent's rules (`extensions/`).

## What you get

- When the new agent opens the repository, it reads `AGENTS.md` and applies the shared IWE rules.
- If the new agent edits repository files at the same time as other agents, it coordinates with them through a shared local lock gateway instead of overwriting their changes.
- The agent's commits include attribution, so you can see which agent changed what.

## Step 1. Read AGENTS.md

The `AGENTS.md` file at the repository root contains the minimum shared rules for any file-based agent. It is not specific to one vendor. Most modern CLI agents, including Claude Code, Codex, Kimi, and Cline, read it automatically when they open the directory. They need no separate setup.

**Check:** Open the repository in the new agent and ask it directly: “Did you read AGENTS.md at the repository root? List three rules from it.” If the agent cannot answer, check whether it can automatically read instruction files at the repository root. Some vendors require a separate setting. Search the agent's documentation for “project instructions,” “system prompt from file,” or “AGENTS.md support.”

### 1.1. If the agent does not load instructions automatically (verified with Hermes)

Some agents, including Hermes, do not read `AGENTS.md` automatically and have no setting to enable it. They will consistently answer “no” to the check above. There is no need to look for a hidden flag. Instead, give the agent this instruction in your first message:

> “Read `AGENTS.md` at the repository root and follow its rules. Confirm that you read the file and list three rules from it.”

The agent usually follows the rules for the rest of the session without reminders. It remembers the instructions within the session; what it does not remember is that you need to ask it to read them in the first place. If the repository contains multiple `AGENTS.md` files, the more specific file, deeper in the directory tree, takes precedence, just as it does for agents that load the files automatically.

## Step 2. Decide whether you need file coordination

You need it if another agent may work on the same repository files at the same time. This includes a person and Claude working together or several CLI agents working in parallel.

If the agent works alone and never shares files with another editor, skip Steps 3–4 and go straight to Step 5.

## Step 3. Connect the agent to the local lock gateway

IWE uses a local MCP server (`DS-MCP/local-gateway`) that runs a shared file lock manager. Any agent that supports MCP (Model Context Protocol) as a client can connect to it.

### 3.1. Check whether the agent supports MCP as a client

Check the agent's documentation or ask the agent: “Can you connect to external MCP servers as a client, and can you pass environment variables when launching a server?”

If so, the agent usually has a subcommand such as `<agent> mcp add` or a configuration file (`config.toml`, `config.yaml`, or `settings.json`) where you can add a server entry.

### 3.2. Find the command that launches the local gateway

If your repository's `.mcp.json` already contains an `iwe-local-gateway` entry, copy `command` and `args` from it. This is the fastest option.

If there is no entry, the gateway is probably not installed. The template does not include it directly. It is a separate dependency with its own release cycle. Install it:

```bash
bash setup/optional/setup-local-gateway.sh
```

The script clones the gateway at a pinned version, builds it, starts the daemon, and prints a `command`/`args`/`env` block ready to paste into `.mcp.json`. Use it in Step 3.3 below. The block points to `proxy.js` as `node <absolute-path-to-your-IWE>/DS-MCP/local-gateway/dist/proxy.js`.

**Important:** The printed block sets `env.IWE_AGENT_ID` to the agent that ran the script, or to `claude-code` by default. When you register **a second or subsequent agent**, replace this value with a unique name for each agent (see Step 3.3 below). If different agents share an `IWE_AGENT_ID`, lock coordination fails silently.

### 3.3. Register the agent with a unique IWE_AGENT_ID

Give each agent a unique identifier through the `IWE_AGENT_ID` environment variable. The local gateway uses it to tell which agent holds a file lock. Use a short name without spaces, such as `codex`, `hermes`, `kimikode`, or `chatgpt`.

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

# Kimi (uses the MCP client configuration, not a CLI subcommand; see docs/KIMI-SETUP.md)
```

If the agent has neither an `mcp add` CLI subcommand nor a configuration file for MCP clients, it **does not support MCP as a client**. You cannot configure coordination through the local gateway for that agent. In this case, limit the setup to Step 1 (reading `AGENTS.md`), without file coordination. Tell the user directly rather than inventing a workaround.

### 3.4. Check the registration

```bash
<agent> mcp list
```

The output should include `iwe-local-gateway`. If the agent supports calling MCP tools directly from the chat, try calling `gateway_status`. It should return `locks: []` (an empty list of active locks) if no agent holds a file lock.

## Step 4. Configure the commit attribution line

Add a Git trailer in the following format to the agent's configuration, or use a commit flag:

```
Co-Authored-By: <Agent Name> <noreply@vendor-domain>
```

For example:
- `Co-Authored-By: Codex <noreply@openai.com>`
- `Co-Authored-By: Hermes <noreply@aisystant.com>`
- `Co-Authored-By: Kimi <noreply@moonshot.cn>`

If you are not sure which domain to use, use the official domain of the agent's product. On the first real commit, check that the email address does not look like spam and does not cause errors in the repository's Git hooks.

## Step 5. Point the agent to IWE skills (optional)

If the agent can discover additional instructions or skills through a mechanism similar to Claude Code's `.claude/skills/`, point it to `.claude/skills/` in your repository. Kimi uses `extra_skill_dirs` in `~/.kimi/config.toml` for this. See `docs/KIMI-SETUP.md`.

If the agent does not have a discovery mechanism, skip this step. It can still do the rest of its work.

**Codex.** Codex reads skills only from `.agents/skills` in the IWE workspace. The template installer and updater create one symbolic link there for each skill that lists `codex` under `runs_on` in its header. They do not create copies. Edit each skill in one place, under `.claude/skills`. Codex does not receive skills that depend on a Claude Code-only capability unless they have a fallback. For closing reviews that use a helper with a fresh context, the fallback is `scripts/close_verify_fallback.py`. Codex receives `run-protocol` and `day-close`, which passed live trials on 26 and 30 November 2026. It receives the week- and month-closing skills once each has its own live trial.

To rebuild the links manually, for example after editing `runs_on` in your own skill:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

Run this command from the template folder. In the output, `link` means the script created a link, `unlink` means it removed one, `CONFLICT` means your own file or folder already occupies that location and the script leaves it alone, and `REFUSED` means the system did not allow the link. This can happen on Windows without Developer Mode. Turn it on (Settings → Privacy & security → For developers) and run the command again. There is no copy mode. The script manages links in `.agents/skills` that point to skill folders in `.claude/skills`. Do not add your own links there: the next update removes them and prints `unlink`. The script does not link a skill if its folder is itself a link to a location outside `.claude/skills`.

**Old skill copies instead of links (issue #1878).** If you previously copied skill folders into `.agents/skills`, the `CONFLICT` line tells you whether each copy matches the skill in `.claude/skills` (`same as`) or differs from it (`differs from`). The `HINT` line lists those copies. The script leaves them alone because they may contain your edits. To replace copies with links:

1. Check what differs: `diff -r ~/IWE/.agents/skills/day-close ~/IWE/.claude/skills/day-close`. If the copy contains your edits, move them into your own skill before replacing the copy. Put your own rules in `extensions/`.
2. Preview the changes without applying them: `python3 scripts/skill_links.py --workspace ~/IWE --adopt day-close --dry-run`. Use `--adopt` more than once to select several copies, or `--adopt-all` to select all of them.
3. Run the same command without `--dry-run`. The script moves each selected copy in full to `~/IWE/.backups/skill-copies/codex-<timestamp>/<name>` and puts a link in its place. It leaves the other copies unchanged. The `ADOPTED` line gives the backup folder.
4. To restore a copy, remove the link and move the folder back: `rm ~/IWE/.agents/skills/day-close && mv ~/IWE/.backups/skill-copies/codex-<timestamp>/day-close ~/IWE/.agents/skills/`.

For Kimi Code, use the same process with `--agent kimi` (the folder is `.kimi-code/skills`). The script never moves files or links that point elsewhere. It refuses the move if `.backups` is a link. If it cannot create a link, it restores the copy to its original location. If it cannot read a copy, it reports `cannot be compared with`; compare it yourself. The script neither lists nor touches copies of skills that no longer list the agent in `runs_on`. The agent still sees such copies. Remove them yourself if you no longer need them.

**DeepSeek Harness.** If DeepSeek Harness is installed (the `~/.dsh/profiles` folder exists), the template installer and updater create the same links under `.dsh/skills` in the IWE workspace. DeepSeek Harness gets the same set of skills as Codex. According to the DSH documentation, both the desktop app and the CLI read this folder. A live test confirmed this for the desktop app. Open the IWE workspace itself in DSH. It looks for skills in the nearest enclosing folder that contains `.git`, or in the open folder itself if there is no `.git` folder. According to the DSH documentation, if a skill exists in both `.dsh/skills` and `.agents/skills`, DSH shows it only once. To rebuild the links manually, run `bash setup/install-dsh-skills.sh --workspace ~/IWE` from the template folder.

### Move IWE skills to Codex: step-by-step instructions (version 2)

Use these instructions if IWE and Codex are already installed on the same computer, either through the ChatGPT app with Codex or the VS Code extension. You do not need Claude. Version 2 applies to templates that contain `scripts/skill_links.py` and `scripts/close_verify_fallback.py`. When the steps change, the version number increases and `CHANGELOG.md` gets an entry.

**Step 1. Open Terminal.** Press Cmd+Space, type `Terminal`, and press Enter. A window opens with a blinking prompt. In VS Code, select Terminal → New Terminal. Paste this command into the window and press Enter:

```bash
cd ~/IWE/IWE
```

If the prompt returns without a message, the command succeeded. If you see “No such file or directory,” the template is in a different folder. Change to the folder where you installed it.

**Step 2. Create the skill links.** Paste this command into the same window and press Enter:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

The output shows lines such as `link: <skill name>`, followed by a summary such as `skill links: 34 new, 0 kept, 0 removed, 0 conflicts, 0 refused`. The step succeeds if the summary shows `0 conflicts` and `0 refused`. Otherwise, see the explanations of `CONFLICT` and `REFUSED` above.

**Step 3. Check that the links exist.** Paste this command into the same window and press Enter:

```bash
ls ~/IWE/.agents/skills
```

The list should include `think`, `archgate`, `decompose`, `run-protocol`, `wp-new`, `day-open`, and `day-close`. The template author's skills and the untested closing skills (`week-close` and `month-close`) do not appear. This is expected.

**Step 4. Change to the IWE workspace and start Codex.** Paste the first command into the same window and press Enter:

```bash
cd ~/IWE
```

Then paste the second command and press Enter again:

```bash
codex
```

Codex opens with an input field at the bottom. If you see “command not found,” the `codex` command is unavailable in Terminal. Open Codex from the ChatGPT app and select the IWE workspace. In VS Code, open the IWE folder (File → Open Folder), then open the Codex panel on the left. Paste this task into the input field and press Enter:

```text
Read the skill at .agents/skills/think/SKILL.md and use it to decide whether to store application settings in a file or a database. Show the steps of the method.
```

The step succeeds if the response has five headings in this order: Abduction, Deduction, Induction, Audit, Decide. If they are missing, check the Codex version by pasting this command into Terminal, not Codex:

```bash
codex --version
```

Include the version and the Codex response when you file an issue against the template.

**Step 5. Close the session without Claude.** Codex does not have the helper with a fresh context that `run-protocol` normally starts. Instead, at the final step of closing, a second agent runs the review in a separate process through `scripts/close_verify_fallback.py`. You need a second agent already connected to IWE, such as Kimi. In the Codex window, ask: “Close the session using the run-protocol skill.” Codex reads the “Fallback” paragraph in Step 4 of the skill and runs the check. The step succeeds if Codex shows a `pass` verdict or lists findings with `fail` and does not silently skip anything. If the script returns exit code `23`, Codex blocked network access or the launch of the second agent. Grant permission in the Codex window, or close the session from a regular terminal. The same paragraph in the skill explains the other exit codes.

**Kimi Code in Terminal (optional).** Kimi Code reads `.claude/skills` on its own. To make it see only the shared skills, run this command in Terminal from `~/IWE`:

```bash
kimi --skills-dir .agents/skills
```

Kimi opens with an input field. This procedure remains untested with the Kimi Code extension for VS Code.

**Not tested in version 2:** Windows (requires Developer Mode; see above), Codex versions other than 0.169, the Kimi Code extension for VS Code, and week and month closing (`week-close`, `month-close`) in Codex.

## Step 6. Connect to Aisystant MCP (non-Claude agents)

> Claude Code connects to the Aisystant knowledge base through `claude.ai` connectors (`docs/SETUP-GUIDE.md`, Step 1.3b). It has a separate browser setup page. Other agents, such as Hermes, connect directly through their own MCP client without `claude.ai`. This step covers those agents. For ready-to-use, step-by-step prompts for ChatGPT (including Business or Enterprise work accounts) and local Codex, see `docs/CHATGPT-CODEX-SETUP.md`.

### 6.1. Check the MCP configuration

If your repository's `.mcp.json` already has an `iwe-knowledge` entry, the installer (`setup.sh`) created it automatically during setup. Open the file and check `url` and `headers`:

- If you see `Authorization: Bearer ...`, authorization already uses a previously issued access token (`IWE_ICT_TOKEN`). The bot no longer issues new tokens of this type. You do not need a browser. Go to Step 6.3.
- If the header is absent, the server uses OAuth2. Authorization takes place when the agent first calls the server, not while `setup.sh` runs.

### 6.2. OAuth2 authorization: what to check

When the agent's MCP client first calls the `iwe-knowledge` server, the server requests OAuth2 authorization. This opens your **default browser**, as configured in your operating system. It may not be the browser you normally use.

**Before connecting the agent, make sure you are signed in to your Aisystant account in the default browser.** If you are not, either sign in first or temporarily switch the default browser to one where you are already signed in. Otherwise, the authorization page opens in a browser session with no account signed in or with the wrong account, and you need to try again after signing in.

### 6.3. Check that MCP tools are available

Ask the agent directly: “Which MCP tools can you access? Do any of them search or otherwise work with the knowledge base?” Adjust the wording to match how your agent names its tools. If the agent supports direct tool calls, ask it to search the knowledge base and check that it returns real documents rather than a connection error.

### 6.4. Troubleshooting

| Problem | Solution |
|----------|---------|
| The browser does not open automatically (headless or remote session) | Copy the authorization URL from the agent's output and open it manually on any device with a browser and internet access. |
| Authorization succeeds under the wrong account | Sign out of the other Aisystant account in your default browser and repeat Step 6.2. |
| The agent does not support MCP as a client | The agent cannot connect to the knowledge base this way. The same limitation applies as in Step 3.1. |

## Verify the connection (smoke test)

### Codex calls Kimi or Claude as a peer partner

You need this step only when Codex launches `kimi-peer-adapter.sh` or `claude-peer-adapter.sh` as a child process. Running Kimi or Claude directly does not require changes to the Codex sandbox.

By default, the local Codex sandbox blocks outbound network access and writes outside the workspace. Both restrictions matter. Kimi writes state to `~/.kimi`, Claude writes to `~/.claude` and `~/.claude.json`, and both clients call their own APIs. The permissions below are sufficient for Kimi, but they may not be enough for Claude on macOS. Claude's active sign-in may be stored in Keychain, which the sandboxed child process cannot access. In your user-level `~/.codex/config.toml`, keep the root keys before the first TOML section and add these permissions:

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

If you granted Codex memory access through `setup/install-codex-memory.sh`, add the memory folder path to this list as well. The script prints the path. Then run the script again. The project configuration's list replaces this one rather than merging with it, so the script removes the section it previously added.

Replace `<HOME_DIR>` with your actual home directory. TOML does not expand `$HOME`, so a literal `"$HOME/.kimi"` does not work here. Keep existing root keys such as `model` and `model_reasoning_effort` above `[sandbox_workspace_write]`. Otherwise, TOML treats them as part of that section.

**Make an explicit security decision:** In Codex 0.146.0, `sandbox_workspace_write.network_access = true` enables outbound network access for all commands in this sandbox. This version does not accept `[features.network_proxy]`. Do not copy settings from a newer schema without checking them against the installed binary. The specific risk is that any sandboxed command, not just the Kimi or Claude call, gets outbound network access. A tool the agent calls inside the sandbox could send data to any external host. If that level of access is unacceptable, run the peer session from a separate trusted terminal instead of loosening the sandbox.

If Claude responds with `Not logged in · Please run /login` inside the sandbox, do not automatically sign in again. First, call the same adapter from a regular terminal. On macOS, this message often means the sandboxed process cannot access Keychain, not that your sign-in has expired. Until your installed Codex version offers a narrowly scoped Keychain permission, use a trusted external runner or a separate terminal for Codex-to-Claude calls and pass the same minimal text projection. Do not enable `danger-full-access` just to work around this.

After saving, fully restart Codex or VS Code and check the configuration:

```bash
codex debug models
codex doctor
```

Then make a short live call to Kimi through the adapter. Test Claude inside the sandbox first. If Keychain access fails, try again from a trusted terminal. Successful configuration checks do not replace actual responses from Kimi and Claude.

Use a small real task to run these checks:

1. **The agent sees AGENTS.md.** Ask it directly, as in Step 1.
2. **If you configured gateway coordination,** `<agent> mcp list` shows `iwe-local-gateway`.
3. **Edit a file under a lock** (only if you configured coordination):
   - Ask the agent to call `acquire_file_lock` on a test file, make a small edit, commit with the correct trailer, and call `release_file_lock`.
   - Check the commit with `git log -1 --format="%H %s%n%b"`. It should contain `Co-Authored-By` with the correct name and domain.
   - Check that the agent released the lock: `gateway_status` should show `locks: []` again.

If any check fails, do not add the agent to file coordination until you understand the cause. An agent that commits without attribution or leaves locks in place disrupts other agents working in the repository.

## How this differs from orchestrating an agent as a peer partner

Do not confuse this setup with the adapter wrapper (`*-peer-adapter.sh`). In that setup, one agent calls another in headless mode as a subordinate peer partner within a peer session. One writes, the other critiques, and the first agent controls the conversation. The calling agent orchestrates the other agent. It is not a pair of independent MCP clients coordinating as equals through file locks. The setup in this document makes the new agent an independent participant in the repository, not a child process of another agent.

## If something does not work

1. Check that the path to `proxy.js` in the registration command is absolute and matches the location of your `DS-MCP/local-gateway` clone.
2. Check that `IWE_AGENT_ID` in the registration command is unique. Run `<agent> mcp list` for each connected agent to check for duplicates.
3. If the agent does not support MCP as a client, it cannot take part in file coordination. Limit setup to Step 1 (`AGENTS.md`).
4. Check `gateway_status`. If `locks` stays nonempty for a long time, the previous agent may not have called `release_file_lock` after committing.
5. If a gateway tool returns `connect ECONNREFUSED` or a similar error, the daemon is probably not running. Run `bash setup/optional/setup-local-gateway.sh` again. It checks the daemon and starts it if needed.

## Related documents

- `AGENTS.md` — shared rules for all agents.
- `setup/optional/setup-local-gateway.sh` — installs the gateway by cloning it, building it, and starting the daemon.
- `docs/KIMI-SETUP.md` — Kimi Code setup details, including a detailed example of Step 5.
- `docs/CHATGPT-CODEX-SETUP.md` — ready-to-use prompts for connecting ChatGPT and Codex to Aisystant MCP (Step 6).
- `docs/inter-agent-handoff.md` — handing off context between agents without a shared gateway.
- `memory/agent-vendor-connect-pattern.md` — a short technical reference for the same pattern, intended for agent memory rather than as a step-by-step guide for people.

