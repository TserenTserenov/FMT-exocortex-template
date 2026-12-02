---
scope: IWE
status: active
title: Connecting a New AI Agent to IWE (Vendor-Agnostic)
updated: 2026-12-01
---

# Connecting a New AI Agent to IWE

> Audience: a practitioner who wants to connect **any** vendor's AI agent to their fork of `IWE` — Claude Code, Kimi Code, Codex, Hermes, a ChatGPT extension, or any other file-based CLI/IDE agent not yet covered by a dedicated guide.
> Two cases: **the primary agent is being replaced** (for example, the Claude account is blocked) — start with [«Moving from Claude to Another Agent»](#moving-from-claude-to-another-agent); **an agent is being added alongside an existing one** — go straight to Step 1.
> Time: ~15–30 minutes depending on whether the agent supports MCP out of the box.
> Live-tested (28.07.2026) with 4 different agents simultaneously (Claude, Kimi, Codex, Hermes) — coordination on shared files with no conflicts.

This document is written so that **the agent itself** (not only a human) can read it and complete the connection independently — without assumptions about what is "already known" about a specific vendor.

## Moving from Claude to Another Agent

Your notes, plans, Work Products, rules, and Skills are stored in the IWE folder on disk and in your repositories. When you switch agents, they stay in place: only the program that works with them changes. What is lost is only the conversation history stored with the vendor (for example, on claude.ai).

**Step A. Choose a new agent.** You need an agent that can see files in the folder and edit them.

| Agent | How it learns IWE rules | Details |
|---|---|---|
| Codex (OpenAI): app or VS Code extension | reads `AGENTS.md` | Step 1 below; knowledge base connection — `docs/CHATGPT-CODEX-SETUP.md`, section "Connecting to Codex" |
| Kimi Code | reads `AGENTS.md`, Skills — via `extra_skill_dirs` | `docs/KIMI-SETUP.md` |
| Hermes | receives instructions via MCP (`get_instructions`), does not read repository files directly | `docs/PORTABILITY.md`, Hermes section |
| Other file-based agents (Qwen Code, Cursor, Cherry Studio, etc.) | varies: check with Step 1 | Steps 1, 5, 6 below |
| Anthropic models via an API proxy (e.g. OpenRouter) inside one of the agents above | same as the chosen agent | Works, but token-based billing is significantly more expensive than a subscription |

If you need an AI right now — including for consultation while the new agent is not yet set up — use the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) with your MIM account (MIM subscription required). This is a chat connected to the IWE knowledge base. To let it see your materials, write "connect my GitHub" in the chat: it will provide a GitHub sign-in link, and if needed a second link to install the `aisystant-knowledge` app, where you choose which repositories to share (details: `docs/SETUP-GUIDE.md`, section 1.3c). It cannot see the folder on your computer, cannot run commands or Skills, and can only see what has already been pushed to GitHub and indexed; the model and request budget there are limited by the subscription tier. For consultations and step-by-step help with the migration, this is sufficient.

**Step B. Open the IWE folder in the new agent without making changes.** File-based agents (Codex, Kimi Code, etc.) work with files on your computer, so they need the environment folder. If you used IWE through a desktop application, the folder already exists — open it. If you worked only in the claude.ai chat and your records are in GitHub, ask the agent to clone your environment repository (or repositories) and open the cloned folder. If you are currently using only the browser version, cloning is not required. First request: "Read `AGENTS.md` and `CLAUDE.md` in the root, do not change anything, and explain how you will work here." Verification — Step 1 below.

**Step C. Make it the primary agent.** When the agent has responded to the request in Step B and its explanation satisfies you, ask it to complete Steps 1, 5, and 6 of this document, and explicitly state that it is now the primary agent. Steps 2–4 (file coordination and attribution) are only needed when multiple agents are working in parallel.

**First day with the new agent.** What IWE features work with each agent (status as of 01.12.2026):

| Feature | Claude Code | Codex | Kimi Code |
|---|---|---|---|
| General IWE rules | yes | yes, from `AGENTS.md` | yes, from `AGENTS.md` |
| IWE Skills | all | those whose header lists `codex` in `runs_on`; linked automatically (Step 5) | after configuring `extra_skill_dirs` (`docs/KIMI-SETUP.md`) |
| Protective checks: block irreversible commands and secrets reads, protect platform files, commit only in an open Session | yes | yes, after two of your approvals; readiness check — `docs/CHATGPT-CODEX-SETUP.md`, "Protective checks" | the Template does not connect them to Kimi; there is a Session-guard check script (`scripts/kimi-standalone-preflight.sh`) that the agent runs itself |
| Own name in the Session guard (Day Opening and Closing marks) | yes | yes, from `.codex/config.toml` | name is set only if you export `IWE_AGENT=kimi` in the terminal before launch; otherwise the guard treats it as Claude Code. Kimi has no conversation number, so the `day-close` Skill does not remove its own Day Closing mark (step 10d); remove it manually: `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-close --agent kimi` (if Kimi ran without `IWE_AGENT=kimi`, replace `kimi` with `claude-code` in the command) |
| Day Opening and Closing | yes | Skills run to completion, the own Day mark is set and removed (live run on 30.11.2026 on a separate test installation); a full clean Day Close has not yet occurred — the closing verification in that test found gaps | not verified with a live run |
| Closing verification by a reviewer who did not perform the close | assistant with a clean context | fallback path `scripts/close_verify_fallback.py`: a second installed agent from a different vendor performs the check; if the same vendor's agent performs the check, the verdict is flagged as weakly independent (when the closer is specified via the `--closer` parameter, as in the `day-close` Skill command) | same fallback path, not verified with a live run |
| Scheduled roles (strategist, extractor) | yes | no: by default roles invoke the `claude` binary; replacing the binary with `AI_CLI` for Codex has not been tested | no, for the same reason |

Therefore on the first day:
- **Codex: enable protective checks first** — two approvals and the readiness check from `docs/CHATGPT-CODEX-SETUP.md`, section "Protective checks." Without the approvals, Codex does not run the checks and does not warn you. Then ask it to run `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" whoami`: the expected output is `agent: codex`.
- **Day Opening and Closing.** In Codex: "Run Day Opening" and "Run Day Closing" — the `day-open` and `day-close` Skills are connected for it. In Kimi and other agents — in plain text: "Read `.claude/skills/day-open/SKILL.md` and execute its steps in order, skipping nothing; list which steps you completed at the end." Same for Closing, using `.claude/skills/day-close/SKILL.md`.
- **Where protective checks are absent (Kimi and other agents), monitor yourself.** Before each commit, ask the agent to show the list of changed files, and do not allow it to delete files or edit `.claude/hooks/`, `.codex/`, or `.claude/settings.json` without your explicit permission.
- **If the agent skipped a step, add it to the agent's rules** (`extensions/`), not only as a one-time correction.

**Step D. For the first week, independently re-verify Day Opening and Closing.** A different model follows instructions differently and may skip steps it considered optional. The reviewer must be someone who did not perform the Day. If you have only one agent, connect the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) to your GitHub (write "connect my GitHub" in the chat); close the Day with the new primary agent; once it has pushed the records to GitHub, write to the browser version: "Read the Day Closing protocol and my records for today, check whether all protocol steps were completed, do not change anything, and list any skipped items and discrepancies." It can only see the pushed result, not work on your computer. If you have a second agent from a different vendor (for example, Codex closed the Day and Kimi verifies it), open it in the same folder with the same task. Record any found gaps in the new agent's rules (`extensions/`).

## What You Get

- When the new agent opens the repository, it will read `AGENTS.md` and apply the general IWE rules.
- If the agent edits repository files simultaneously with other agents, it will coordinate with them through the shared local lock gateway without overwriting others' changes.
- The agent's commits will have correct attribution (it is visible which agent changed what).

## Step 1. Read AGENTS.md

The `AGENTS.md` file in the repository root is the shared minimum set of rules for any file-based agent (not vendor-specific). Most modern CLI agents (Claude Code, Codex, Kimi, Cline) read it automatically when the directory is opened — no separate configuration is needed.

**Verification:** open the repository with the new agent and ask it directly — "did you read AGENTS.md in the repository root? List 3 rules from it." If the agent cannot answer — check whether it supports automatic reading of instruction files in the repo root (for some vendors this is a separate setting — see the agent's documentation under "project instructions," "system prompt from file," "AGENTS.md support").

### 1.1. If Auto-loading Is Not Available (verified on Hermes)

Some agents (for example, Hermes) do not read `AGENTS.md` automatically at all — and there is no separate setting to enable this. The check above will consistently return "no" for them; this is not a reason to look for a hidden flag. Instead — ask the agent explicitly as the first message:

> "Read the file `AGENTS.md` in the repository root and follow the rules stated there. Confirm that the file has been read and list 3 rules from it."

After this, the agent normally behaves correctly for the rest of the Session without further reminders — the instruction itself is not forgotten, only the fact that it needed to be explicitly requested. If there are multiple `AGENTS.md` files in the repository tree, the more specific one (deeper in the directory tree) takes priority, the same as for any agent with auto-loading.

## Step 2. Determine Whether File Coordination Is Needed

Coordination is needed if another agent (a human + Claude, or multiple CLI agents in parallel) may work on the same repository files at the same time as this agent.

It is not needed if the agent works solo and never overlaps with others on the same files — in that case you can skip Steps 3–4 and go straight to Step 5.

## Step 3. Connect the Agent to the Local Lock Gateway

IWE uses a local MCP server (`DS-MCP/local-gateway`) that maintains a shared file lock manager. Any agent that supports MCP (Model Context Protocol) as a client can connect to it.

### 3.1. Check Whether the Agent Supports an MCP Client

Ask the agent's documentation or the agent itself: "do you support connecting to external MCP servers as a client, and can you pass environment variables when starting the server?"

If yes — the agent usually has a subcommand such as `<agent> mcp add` or a configuration file (`config.toml`, `config.yaml`, `settings.json`) where a new MCP server entry is added.

### 3.2. Find the Local Gateway Start Command

If your repository's `.mcp.json` already contains an `iwe-local-gateway` entry (someone connected the gateway earlier) — copy the `command` and `args` from there; that is the fastest path.

If the entry does not yet exist — the gateway itself is most likely not installed either (it is not included in the Template directly; it is a separate dependency with its own version lifecycle). Install it:

```bash
bash setup/optional/setup-local-gateway.sh
```

The script clones the gateway at a pinned version, builds it, starts the daemon, and prints a ready `command`/`args`/`env` block to paste into `.mcp.json` — use it in Step 3.3 below. The path to `proxy.js` in this block is `node <absolute-path-to-your-IWE>/DS-MCP/local-gateway/dist/proxy.js`.

**Important:** `env.IWE_AGENT_ID` in the printed block is set to the agent that ran the script (or `claude-code` by default). When registering the **second and subsequent** agents — replace this value with a unique name for each (see Step 3.3 below); identical `IWE_AGENT_ID` values for different agents silently break lock coordination.

### 3.3. Register the Agent with a Unique IWE_AGENT_ID

Each agent receives its own unique identifier via the `IWE_AGENT_ID` environment variable — the local gateway uses it to distinguish which agent holds the lock on a file. The identifier is a short name without spaces (for example `codex`, `hermes`, `kimikode`, `chatgpt`).

**General registration syntax (replace placeholders for the specific agent):**

```
<agent-command> mcp add iwe-local-gateway --env IWE_AGENT_ID=<unique-agent-name> -- node <path-to-proxy.js>
```

**Three live-verified examples** (different agents, different registration syntax — the general principle is the same):

```bash
# Codex (standard --env flag for stdio MCP servers)
codex mcp add iwe-local-gateway --env IWE_AGENT_ID=codex -- node /path/to/IWE/DS-MCP/local-gateway/dist/proxy.js

# Hermes (separate --command/--args/--env flags)
hermes mcp add iwe-local-gateway --command node --args /path/to/IWE/DS-MCP/local-gateway/dist/proxy.js --env IWE_AGENT_ID=hermes

# Kimi (via MCP client config, not a CLI subcommand — see docs/KIMI-SETUP.md)
```

If your agent has neither a CLI `mcp add` subcommand nor a config file for MCP clients — it **does not support MCP as a client**, and coordination through the local gateway cannot be configured for it by technical means. In that case, the agent can participate in the connection only at the level of Step 1 (reading AGENTS.md), without file coordination — inform the user of this directly; do not invent a workaround.

### 3.4. Verify Registration

```bash
<agent> mcp list
```

The output should include an `iwe-local-gateway` entry. If the agent supports direct MCP tool calls from the chat — try calling `gateway_status`; the response should return `locks: []` (an empty list of active locks) if no one is currently holding a file lock.

## Step 4. Configure the Commit Attribution Line

Add to the agent's configuration (or use a flag at commit time) a trailer of the form:

```
Co-Authored-By: <Agent name> <noreply@vendor-domain>
```

For example:
- `Co-Authored-By: Codex <noreply@openai.com>`
- `Co-Authored-By: Hermes <noreply@aisystant.com>`
- `Co-Authored-By: Kimi <noreply@moonshot.cn>`

If you are unsure of the correct vendor domain — use the official domain of the agent's product; on the first real commit, verify that the email does not look like a spam address and does not trigger errors from the repository's git hooks.

## Step 5. Point the Agent to IWE Skills (Optional)

If the agent has its own mechanism for discovering additional instructions/Skills (analogous to `.claude/skills/` in Claude Code) — point it to the `.claude/skills/` path of your repository, similarly to how it is done for Kimi (`extra_skill_dirs` in `~/.kimi/config.toml`, see `docs/KIMI-SETUP.md`).

If no such mechanism exists — skip this step; it does not block the agent's other work.

**Codex.** Codex reads Skills only from the `.agents/skills` folder in the IWE working directory. Installing and updating the Template automatically places a symlink there for each Skill whose header includes `codex` in the `runs_on` list. There are no copies: a Skill is edited in one place, inside `.claude/skills`. Skills that require a Claude Code-only capability are not given to Codex until they have a fallback path. The closing verification by an assistant with a clean context has such a fallback path (`scripts/close_verify_fallback.py`): the `run-protocol` and `day-close` Skills are available to Codex (live runs on 26.11 and 30.11.2026); Week Close and Month Close Skills will be added after their own live runs.

To rebuild the symlinks manually (for example, after editing `runs_on` in a custom Skill):

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

Run the command from the Template folder. Output: `link` — symlink created, `unlink` — symlink removed, `CONFLICT` — a file or folder you own is in the symlink's place (the script does not touch it), `REFUSED` — the OS did not allow creating the symlink. The last case occurs on Windows without Developer Mode enabled: enable it (Settings → Privacy & Security → For Developers) and re-run the command. There is no copy mode. The symlinks in `.agents/skills` pointing to Skill folders in `.claude/skills` are managed by the script: do not place your own symlink there — it will be removed on the next update (shown as `unlink` in the output). A Skill whose folder itself symlinks outside `.claude/skills` is not distributed by the script.

### Transferring IWE Skills to Codex: Step-by-Step Instructions (Version 2)

For a user who already has IWE installed and Codex on the same computer (the ChatGPT app with Codex or the VS Code extension). Claude is not required. Version 2 applies to the Template that includes `scripts/skill_links.py` and `scripts/close_verify_fallback.py`; when steps change, the version number increments and a line is added to `CHANGELOG.md`.

**Step 1. Open Terminal.** Press Cmd+Space, type `Terminal`, press Enter. A window with a blinking input prompt will open. In VS Code the same applies: menu "Terminal" → "New Terminal". Paste the command into this window and press Enter:

```bash
cd ~/IWE/IWE
```

There is no error if the input prompt simply returns. The message "No such file or directory" means the Template is in a different folder: navigate to the folder where it is installed.

**Step 2. Create the Skill symlinks.** In the same window, paste the command and press Enter:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

Lines of the form `link: <skill name>` will scroll by; the last line will read something like `skill links: 34 new, 0 kept, 0 removed, 0 conflicts, 0 refused`. The step succeeded if that line shows `0 conflicts` and `0 refused`. Otherwise, see the `CONFLICT` and `REFUSED` explanations above.

**Step 3. Verify the symlinks are in place.** In the same window, paste the command and press Enter:

```bash
ls ~/IWE/.agents/skills
```

A list of Skill names will appear. It must include `think`, `archgate`, `decompose`, `run-protocol`, `wp-new`, `day-open`, `day-close`. Template-author Skills and not-yet-verified closing Skills (`week-close`, `month-close`) will not be there — that is expected.

**Step 4. Navigate to the IWE working folder and start Codex.** In the same window, paste the first command and press Enter:

```bash
cd ~/IWE
```

Then the second, press Enter again:

```bash
codex
```

The Codex window with an input field at the bottom will appear. "command not found" means the `codex` command is not available in Terminal: open Codex from the ChatGPT app and select the IWE working folder there. If you use VS Code, open the IWE folder (menu "File" → "Open Folder") and open the Codex panel on the left. Paste the following task into the input field and press Enter:

```text
Read the Skill .agents/skills/think/SKILL.md and execute it for the following task: decide whether to store program settings in a file or a database. Show the method stages.
```

The step succeeded if the response contains five headings in order: Abduction, Deduction, Induction, Audit, Decide. If the headings are absent, check the Codex version by pasting this command into Terminal (not into Codex):

```bash
codex --version
```

and attach the version and Codex's response to a request in the Template.

**Step 5. Closing a Session without Claude.** Codex does not have a clean-context assistant invoked by the `run-protocol` Skill. Therefore, on the last step of the closing sequence, a second agent runs the verification as a separate process via `scripts/close_verify_fallback.py`: you need a second agent already connected to IWE (for example, Kimi). Ask Codex in its window: "close the Session using the run-protocol Skill." Codex will read the "Fallback path" paragraph in Step 4 of the Skill and start the check itself. The step succeeded if Codex displayed a verdict containing the word `pass` or a list of remarks (`fail`) without silently skipping anything. If the script returned exit code `23`, Codex blocked network access or running another agent: grant that permission in its window, or run the closing from a regular Terminal. Other exit codes are explained in the same paragraph of the Skill.

**Kimi Code in Terminal (optional).** Kimi Code reads the `.claude/skills` folder directly. To make it see only the shared Skills, run it in Terminal from the `~/IWE` folder with this command:

```bash
kimi --skills-dir .agents/skills
```

A Kimi window with an input field will open. The Kimi Code extension for VS Code has not been tested with this method.

**What is not verified in Version 2:** Windows (Developer Mode required, see above), Codex versions other than 0.169, Kimi Code in the VS Code extension, Week Close and Month Close (`week-close`, `month-close`) in Codex.

## Step 6. Connecting to Aisystant MCP (Non-Claude Agents)

> Claude Code connects to the Aisystant knowledge base via `claude.ai` connectors (`docs/SETUP-GUIDE.md`, step 1.3b) — it has a separate browser settings page. Other agents (Hermes, etc.) connect differently: directly through their own MCP client, without `claude.ai`. This step covers those agents. Ready-made step-by-step prompts for ChatGPT (including a working Business/Enterprise account) and for local Codex are in `docs/CHATGPT-CODEX-SETUP.md`.

### 6.1. Check the MCP Config

If your repository's `.mcp.json` already has an `iwe-knowledge` entry — it was created automatically by the installer (`setup.sh`) during installation. Open the file and examine the `url` and `headers` fields:

- If there is an `Authorization: Bearer ...` header — authorization is already configured (this is typically the path for the T3/T4 tier via `IWE_ICT_TOKEN`); a browser is not needed; go to Step 6.3.
- If there is no header — the server uses OAuth2; authorization will occur on the agent's first real request to it (not during `setup.sh`).

### 6.2. OAuth2 Authorization: What to Watch For

When the agent's MCP client first contacts the `iwe-knowledge` server, the server responds with an OAuth2 authorization request — this will open the **default system browser** (the one set as default in the OS, not necessarily the one you normally use).

**Before connecting the agent — make sure you are already signed in to your Aisystant account in the default browser.** If not — either sign in beforehand, or temporarily change the default browser to one where you are already signed in, for the duration of this step. Otherwise the authorization will open on an empty or wrong Session, and you will need to repeat the attempt after signing in.

### 6.3. Verify That MCP Tools Are Available

Ask the agent directly (the exact wording depends on how your agent refers to available tools): "which MCP tools are available to you? Is there anything related to knowledge/knowledge base?" If the agent supports direct tool calls — ask it to run a knowledge base search and check whether real documents are returned, not a connection error.

### 6.4. Troubleshooting

| Problem | Solution |
|----------|---------|
| Browser did not open automatically (headless/remote session) | Copy the authorization URL from the agent's output and open it manually on any device with a browser and internet access |
| Authorization succeeded but with the wrong account | Sign out of the wrong Aisystant account in the default browser, then repeat Step 6.2 |
| Agent does not support an MCP client at all | Knowledge base coordination via this path is not technically possible — see Step 3.1; the same limitation applies here |

## Connection Verification (Smoke Test)

### Codex Calling Kimi or Claude as a Peer

This step is only needed when Codex runs `kimi-peer-adapter.sh` or
`claude-peer-adapter.sh` as a child process. Normal standalone use of Kimi and
Claude does not require any changes to the Codex sandbox.

By default, the local Codex sandbox blocks outbound network access and writes
outside the working directory. Both restrictions are significant: Kimi writes
state to `~/.kimi`, Claude writes to `~/.claude` and `~/.claude.json`, and both
clients contact their APIs. These permissions are sufficient for Kimi, but on
macOS they may be only necessary for Claude: its active authorization may be
stored in the Keychain, which is inaccessible to a child process inside the
sandbox. In the user-level `~/.codex/config.toml`, keep the root keys before
the first TOML section and add the permissions:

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

Replace `<HOME_DIR>` with your actual home directory. TOML does not expand
`$HOME`, so the literal `"$HOME/.kimi"` does not work here. Existing root keys
`model` and `model_reasoning_effort` must remain above
`[sandbox_workspace_write]`; otherwise TOML will assign them to the wrong
section.

**This is an explicit security decision:** in Codex 0.146.0,
`sandbox_workspace_write.network_access = true` opens outbound network access
for all commands inside this sandbox. This version does not accept
`[features.network_proxy]`; do not copy settings from a newer schema without
verifying them against the installed binary. The specific risk: any command
inside the sandbox (not only the Kimi/Claude call itself) gets full outbound
network access — a tool invoked by the agent inside this sandbox can technically
send data to an arbitrary external host. If broad network access is not
acceptable, run the peer session from a separate trusted terminal instead of
relaxing the sandbox.

If Claude inside the sandbox responds with `Not logged in · Please run /login`,
do not trigger a re-login automatically. First, call the same adapter from a
regular terminal: on macOS this is a typical sign that the Keychain is
inaccessible from an isolated process, not that authorization has been lost. Until
the installed Codex provides a narrow Keychain permission, the canonical
Codex→Claude path is an external trusted executor or a separate terminal with the
same minimal text Projection. Do not enable `danger-full-access` solely for this
workaround.

After saving, fully restart Codex/VS Code and verify the configuration:

```bash
codex debug models
codex doctor
```

Then run a short live call to Kimi via the adapter. Test Claude inside the
sandbox first; if a Keychain error occurs, repeat from a trusted terminal.
Successful configuration commands do not substitute for actual Kimi and Claude
responses.

Run on a real small task:

1. **The agent sees AGENTS.md** — ask the agent directly; see the check in Step 1.
2. **If gateway coordination is configured** — `<agent> mcp list` shows `iwe-local-gateway`.
3. **A real file edit with a lock** (only if coordination was configured):
   - Ask the agent to call `acquire_file_lock` on any test file, make a small edit, commit with the correct trailer, and call `release_file_lock`.
   - Check the commit: `git log -1 --format="%H %s%n%b"` — it must contain `Co-Authored-By` with the correct name and domain.
   - Verify the lock was released: a call to `gateway_status` should again show `locks: []`.

If any of this does not work — do not connect the agent to file coordination until you have identified the cause; an agent that commits without attribution or does not release locks creates confusion for the other agents in the repository.

## Difference from "Orchestrating an Agent as a Peer"

Do not confuse this connection with a wrapper adapter (`*-peer-adapter.sh`), where one agent calls another headless as a subordinate peer inside a peer session (one writes, the other critiques, and the entire dialogue is controlled by the first agent). That is a different scenario — the calling agent orchestrates the called one, rather than two independent MCP clients coordinating as equals through locks. The connection described in this document makes the new agent an independent participant in the repository, not a subordinate process of another agent.

## If Something Does Not Work

1. Verify that the path to `proxy.js` in the registration command is absolute and matches the actual location of your `DS-MCP/local-gateway` clone.
2. Verify that `IWE_AGENT_ID` in the registration command is unique and does not match any already-connected agent (`<agent> mcp list` for each already-connected agent).
3. If the agent does not support an MCP client at all — file coordination is technically impossible for it; limit the connection to Step 1 (AGENTS.md).
4. Check the `gateway_status` output — a stuck lock (`locks` is non-empty after a long time) usually means the previous agent did not call `release_file_lock` after the commit.
5. An error like "connect ECONNREFUSED" or similar when calling gateway tools usually means the daemon is not running — re-run `bash setup/optional/setup-local-gateway.sh`; it checks and starts the daemon automatically if needed.

## Related Documents

- `AGENTS.md` — general rules for all agents.
- `setup/optional/setup-local-gateway.sh` — installing the gateway itself (clone, build, start daemon).
- `docs/KIMI-SETUP.md` — specifics of connecting Kimi Code (detailed example for Step 5).
- `docs/CHATGPT-CODEX-SETUP.md` — ready-made prompts for connecting ChatGPT and Codex to Aisystant MCP (Step 6).
- `docs/inter-agent-handoff.md` — passing context between agents without a shared gateway.
- `memory/agent-vendor-connect-pattern.md` — a concise technical card for the same pattern (reference format for agent Memory, not a step-by-step guide for a human).

