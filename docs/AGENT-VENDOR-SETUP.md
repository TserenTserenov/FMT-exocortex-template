---
scope: IWE
status: active
title: Connecting a New AI Agent to IWE (Vendor-Agnostic)
updated: 2026-12-01
---

# Connecting a New AI Agent to IWE

> Audience: a Practitioner who wants to connect **any** vendor AI agent to their fork of `IWE` — Claude Code, Kimi Code, Codex, Hermes, a ChatGPT extension, or any other file-based CLI/IDE agent not yet covered by a dedicated guide.
> Two cases: **the primary agent is being replaced** (for example, the Claude account is blocked) — start with the section [«Migrating from Claude to Another Agent»](#migrating-from-claude-to-another-agent); **an agent is being added alongside an already-working one** — go straight to Step 1.
> Time: ~15–30 minutes depending on whether the agent supports MCP out of the box.
> Live-tested (28.07.2026) with 4 different agents simultaneously (Claude, Kimi, Codex, Hermes) — coordination on shared files without conflicts.

This document is written so that **the agent itself** (not only the person) can read it and complete the connection independently — without assumptions about what is «already known» about a specific vendor.

## Migrating from Claude to Another Agent

Your notes, plans, Work Products, rules, and Skills are stored in the IWE folder on disk and in your repositories. When you switch agents, they stay in place: only the program that works with them changes. What is lost is only the conversation history stored at the vendor (for example, on the claude.ai website).

**Step A. Choose a new agent.** You need an agent that can see files in the folder and edit them.

| Agent | How it learns IWE rules | Details |
|---|---|---|
| Codex (OpenAI): application or VS Code extension | reads `AGENTS.md` | Step 1 below; knowledge base connection — `docs/CHATGPT-CODEX-SETUP.md`, section «Connecting to Codex» |
| Kimi Code | reads `AGENTS.md`, Skills — via `extra_skill_dirs` | `docs/KIMI-SETUP.md` |
| Hermes | receives instructions via MCP (`get_instructions`), does not read repository files directly | `docs/PORTABILITY.md`, Hermes section |
| Other file-based agents (Qwen Code, Cursor, Cherry Studio, etc.) | varies — check with Step 1 | Steps 1, 5, 6 below |
| Anthropic models via an API proxy (e.g. OpenRouter) inside one of the agents above | same as the chosen agent | Works, but token-based billing is noticeably more expensive than a subscription |

If you need an AI right now — including for a consultation while the new agent is not yet configured — use the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) with your MIM account login (with a MIM subscription). This is a chat connected to the IWE knowledge base. To let it see your materials, write «connect my GitHub» in the chat: it will give you a GitHub login link and, if necessary, a second link to install the `aisystant-knowledge` application, where you choose the repositories yourself (see `docs/SETUP-GUIDE.md`, section 1.3c for details). It cannot see the folder on your computer, cannot run commands or Skills, and can only see what has already been pushed to GitHub and indexed; the model and request budget there are limited by the subscription tier. For consultations and step-by-step migration assistance this is sufficient.

**Step B. Open the IWE folder with the new agent, without making edits.** File-based agents (Codex, Kimi Code, etc.) work with files on your computer, so they need the Environment folder. If you were using IWE through a program on your computer, the folder already exists — open it. If you were working only in the claude.ai chat and your records were in GitHub, ask the agent to clone your repository (or Environment repositories) and open the cloned folder. If you are using only the browser version for now, cloning is not needed. First request: «Read `AGENTS.md` and `CLAUDE.md` in the root, do not change anything, and explain how you will work here». Verification — Step 1 below.

**Step C. Make it the primary agent.** When the agent has responded to the request from Step B and its explanation satisfies you, ask it to complete Steps 1, 5, and 6 of this document, and explicitly state that it is now the primary agent. Steps 2–4 (file coordination and attribution) are only needed if multiple agents work in parallel.

**First day with the new agent.** What from IWE works with each agent (status as of 01.12.2026):

| Capability | Claude Code | Codex | Kimi Code |
|---|---|---|---|
| General IWE rules | yes | yes, from `AGENTS.md` | yes, from `AGENTS.md` |
| IWE Skills | all | those whose header has `codex` in `runs_on`; linked automatically (Step 5) | after configuring `extra_skill_dirs` (`docs/KIMI-SETUP.md`) |
| Protective checks: blocking irreversible commands and secrets reads, protecting platform files, committing only in an open Session | yes | yes, after two of your approvals; readiness check — `docs/CHATGPT-CODEX-SETUP.md`, «Protective Checks» | after your connection command, without MCP call checks and SQL checks with personal data — `docs/KIMI-SETUP.md`, «Protective Checks» |
| Own name in the Session guard (day-open and day-close marks) | yes | yes, from `.codex/config.toml` | name — only if `export IWE_AGENT=kimi` is set in the terminal before launch; otherwise the guard treats it as Claude Code. Kimi has no conversation number, so the `day-close` Skill does not remove its own day-close mark (step 10d); remove it yourself: `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-close --agent kimi` (if Kimi ran without `IWE_AGENT=kimi`, replace `kimi` with `claude-code` in the command). The day-open mark is removed the same way, with `day-open`; while a day mark is active, Kimi's commit check skips the check for a commit without a Work Product Session — see `docs/KIMI-SETUP.md` for details |
| Day Opening and Closing | yes | Skills run to completion, the agent's own day mark is set and removed (live run on 30.11.2026 on a separate test installation); a clean closing has not yet occurred — the closing verification in that run found gaps | not verified with a live run |
| Closing verification by a verifier that did not perform the closing | assistant with a clean context | fallback path `scripts/close_verify_fallback.py`: the check is done by a second installed agent from a different vendor; if the verifier is from the same vendor, the verdict is marked with weak independence (when the closer is specified with the `--closer` parameter, as in the `day-close` Skill command) | same fallback path, not verified with a live run |
| Scheduled roles (strategist, extractor) | yes | no: roles invoke the `claude` program by default; substituting the program via the `AI_CLI` variable with Codex has not been tested | no, for the same reason |

Therefore, on the first day:
- **Codex: enable protective checks first** — two approvals and the readiness check from `docs/CHATGPT-CODEX-SETUP.md`, section «Protective Checks». Without the approvals, Codex does not run the checks and does not warn about this. Then ask it to run `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" whoami`: the expected output is `agent: codex`.
- **Day Opening and Closing.** In Codex: «Run Day Opening» and «Run Day Closing» — the `day-open` and `day-close` Skills are connected for it. In Kimi and other agents — in plain text: «Read `.claude/skills/day-open/SKILL.md` and execute its steps in order, skipping nothing; at the end list the steps you completed». The same for Closing, with `.claude/skills/day-close/SKILL.md`.
- **Kimi: connect the protective checks** using the command from `docs/KIMI-SETUP.md`, section «Protective Checks»; the installation does not connect them on its own.
- **Where protective checks are absent (other agents, Kimi without this command), monitor yourself.** Before every push, ask the agent to show the list of changed files and do not allow it to delete files or edit `.claude/hooks/`, `.codex/`, or `.claude/settings.json` without your explicit word.
- **If the agent skipped a step, write it into the agent's rules** (`extensions/`), do not only fix it this one time.

**Step D. Verify Day Opening and Closing independently during the first week.** A different model follows instructions differently and may skip steps it considered optional. The verifier must be someone who did not perform the day. If you have only one agent, connect the browser version at [iwe.system-school.ru](https://iwe.system-school.ru/) to your GitHub (write «connect my GitHub» in the chat); close the day with the new primary agent; once it has pushed the records to GitHub, write to the browser version: «Read the day-closing protocol and my records for today, check whether all protocol steps were completed, do not change anything, and list the skipped items and discrepancies». It sees only the pushed result, not the work on your computer. If you have a second agent from a different vendor (for example, the day was closed by Codex and the verification is done by Kimi), open it in the same folder with the same task. Record found gaps in the new agent's rules (`extensions/`).

## What You Will Get

- When the new agent opens the repository it will read `AGENTS.md` and apply the general IWE rules.
- If the agent edits repository files simultaneously with other agents, it will coordinate with them through the shared local lock gateway without overwriting each other's changes.
- The agent's commits will have correct attribution (it is visible which agent changed what).

## Step 1. Read AGENTS.md

The `AGENTS.md` file in the repository root is the shared minimum set of rules for any file-based agent (not vendor-specific). Most modern CLI agents (Claude Code, Codex, Kimi, Cline) read it automatically when the directory is opened — no separate configuration is needed.

**Verification:** open the repository with the new agent and ask it directly — «did you read AGENTS.md in the repository root? List 3 rules from it». If the agent cannot answer, check whether it supports automatic reading of instruction files in the repository root (for some vendors this is a separate setting — see the agent's documentation for the keywords «project instructions», «system prompt from file», «AGENTS.md support»).

### 1.1. If Auto-Loading Is Not Available (verified on Hermes)

Some agents (for example Hermes) do not read `AGENTS.md` automatically at all — and there is no separate setting for this. The verification above will consistently return «no» for them; this is not a reason to look for a hidden flag. Instead — ask the agent explicitly in the first message:

> «Read the file `AGENTS.md` in the repository root and follow the rules stated there. Confirm that the file has been read and list 3 rules from it.»

After this the agent usually behaves normally for the rest of the Session, without repeated reminders — the instruction itself is not forgotten, only the fact that it needed to be explicitly requested. If the repository tree contains multiple `AGENTS.md` files — the more specific one (deeper in the directory tree) takes priority, as with any agent that supports auto-loading.

## Step 2. Determine Whether File Coordination Is Needed

Coordination is needed if another agent (a person + Claude, or multiple CLI agents in parallel) may work on the same repository files simultaneously with this agent.

Coordination is not needed if the agent works solo and never overlaps with others on the same files — in that case you can skip Steps 3–4 and go directly to Step 5.

## Step 3. Connect the Agent to the Local Lock Gateway

IWE uses a local MCP server (`DS-MCP/local-gateway`) that maintains a shared file lock manager. Any agent that supports MCP (Model Context Protocol) as a client can connect to it.

### 3.1. Check Whether the Agent Supports an MCP Client

Ask the agent's documentation or ask the agent directly: «do you support connecting to external MCP servers as a client, and can you pass environment variables when starting a server?»

If yes — the agent usually has a subcommand of the form `<agent> mcp add` or a configuration file (`config.toml`, `config.yaml`, `settings.json`) where a new MCP server entry is added.

### 3.2. Find the Local Gateway Launch Command

If the `.mcp.json` file of your repository already has an `iwe-local-gateway` entry (someone connected the gateway earlier) — copy the `command` and `args` from it; that is the fastest path.

If the entry does not yet exist — the gateway itself is most likely also not installed (it is not part of the template directly; it is a separate dependency with its own version lifecycle). Install it:

```bash
bash setup/optional/setup-local-gateway.sh
```

The script clones the gateway at a pinned version, builds it, starts the daemon, and prints a ready-to-use `command`/`args`/`env` block for insertion into `.mcp.json` — use it in Step 3.3 below. The path to `proxy.js` in this block is `node <absolute-path-to-your-IWE>/DS-MCP/local-gateway/dist/proxy.js`.

**Important:** `env.IWE_AGENT_ID` in the printed block is set to the agent that ran the script (or `claude-code` by default). When registering the **second and subsequent** agents — replace this value with a unique name for each (see Step 3.3 below); identical `IWE_AGENT_ID` values across different agents silently breaks lock coordination.

### 3.3. Register the Agent with a Unique IWE_AGENT_ID

Each agent gets its own unique identifier through the environment variable `IWE_AGENT_ID` — the local gateway uses it to distinguish which agent holds a lock on a file. The identifier is a short name without spaces (for example `codex`, `hermes`, `kimikode`, `chatgpt`).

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

If your agent has neither an `mcp add` CLI subcommand nor a config file for MCP clients — it **does not support MCP as a client**, and coordination through the local gateway cannot be configured for it by technical means. In that case the agent can participate in the connection only at the level of Step 1 (reading AGENTS.md), without file coordination — state this directly to the user; do not invent a workaround.

### 3.4. Verify Registration

```bash
<agent> mcp list
```

The output should contain an `iwe-local-gateway` entry. If the agent supports direct MCP tool calls from the chat — try calling `gateway_status`; the response should return `locks: []` (an empty list of active locks), if no one is currently holding a file lock.

## Step 4. Configure the Commit Attribution Line

Add to the agent's configuration (or use a flag when committing) a trailer of the form:

```
Co-Authored-By: <Agent Name> <noreply@vendor-domain>
```

For example:
- `Co-Authored-By: Codex <noreply@openai.com>`
- `Co-Authored-By: Hermes <noreply@aisystant.com>`
- `Co-Authored-By: Kimi <noreply@moonshot.cn>`

If you are unsure of the correct vendor domain — use the official domain of the agent's product; on the first real commit, verify that the email does not look like a spam address and does not trigger errors from the repository's git hooks.

## Step 5. Point the Agent to IWE Skills (Optional)

If the agent has its own mechanism for finding additional instructions/Skills (analogous to `.claude/skills/` in Claude Code) — point it to the `.claude/skills/` path of your repository, in the same way it is done for Kimi (`extra_skill_dirs` in `~/.kimi/config.toml`, see `docs/KIMI-SETUP.md`).

If no such mechanism exists — skip this step; it does not block the rest of the agent's work.

**Codex.** Codex reads Skills only from the `.agents/skills` folder of the IWE working directory. Template installation and updates automatically place one symlink per Skill whose header lists `codex` in `runs_on`. There are no copies: a Skill is edited in one place, in `.claude/skills`. Skills that require Claude Code-only capabilities are not available to Codex until they have a fallback path. The closing verification by an assistant with a clean context has such a fallback path (`scripts/close_verify_fallback.py`): the `run-protocol` and `day-close` Skills are available to Codex (live runs on 26.11 and 30.11.2026); week and month closings become available after their own live run.

To rebuild the symlinks manually (for example, after editing `runs_on` in your own Skill):

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

Run the command from the template folder. Output meanings: `link` — symlink created; `unlink` — symlink removed; `CONFLICT` — your own file or folder is at that location (the script does not touch it); `REFUSED` — the OS did not allow the symlink to be created. The last case occurs on Windows without Developer Mode enabled: enable it (Settings → Privacy and Security → For Developers) and run the command again. There is no copy mode. The program manages symlinks in `.agents/skills` pointing to Skill folders in `.claude/skills`: do not place your own symlink there — it will be removed on the next update (the output will show an `unlink` line). A Skill whose folder itself symlinks outside `.claude/skills` is not distributed by the program.

### Linking IWE Skills into Codex: Step-by-Step Instructions (Version 2)

For a person who already has IWE installed and has Codex on the same computer (the ChatGPT application with Codex or the VS Code extension). Claude is not needed. Version 2 applies to templates that include `scripts/skill_links.py` and `scripts/close_verify_fallback.py`; when steps change, the version number increments and a line appears in `CHANGELOG.md`.

**Step 1. Open Terminal.** Press Cmd+Space, type `Terminal`, press Enter. A window with a blinking input line will open. In VS Code the same: menu «Terminal» → «New Terminal». Paste the command into this window and press Enter:

```bash
cd ~/IWE/IWE
```

There is no error if the input line simply returns. The response «No such file or directory» means the template is in a different folder: navigate to wherever it is installed on your machine.

**Step 2. Create the Skill symlinks.** In the same window, paste the command and press Enter:

```bash
python3 scripts/skill_links.py --workspace ~/IWE
```

Lines of the form `link: <skill name>` will scroll past; the last line will read something like `skill links: 34 new, 0 kept, 0 removed, 0 conflicts, 0 refused`. The step passed if it shows `0 conflicts` and `0 refused`. Otherwise see the `CONFLICT` and `REFUSED` explanations above.

**Step 3. Verify the symlinks are in place.** In the same window, paste the command and press Enter:

```bash
ls ~/IWE/.agents/skills
```

A list of Skill names will appear. It must include `think`, `archgate`, `decompose`, `run-protocol`, `wp-new`, `day-open`, `day-close`. Template-author Skills and not-yet-verified closings (`week-close`, `month-close`) are absent — that is expected.

**Step 4. Navigate to the IWE working directory and launch Codex.** In the same window, paste the first command and press Enter:

```bash
cd ~/IWE
```

Then the second command, Enter again:

```bash
codex
```

A Codex window with an input field at the bottom will appear. The response «command not found» means the `codex` command is not available in Terminal: open Codex from the ChatGPT application and select the IWE working folder there. If you are working in VS Code, open the IWE folder (menu «File» → «Open Folder») and open the Codex panel on the left. Paste the following task into the input field and press Enter:

```text
Read the Skill .agents/skills/think/SKILL.md and execute it on this task: decide whether to store program settings in a file or in a database. Show the method stages.
```

The step passed if the response contains five headings in order: Abduction, Deduction, Induction, Audit, Decide. If the headings are absent, check the Codex version by pasting this command into Terminal (not into Codex):

```bash
codex --version
```

and attach the version and Codex's response to a ticket for the template.

**Step 5. Closing a Session without Claude.** Codex does not have an assistant with a clean context that the `run-protocol` Skill launches. Therefore, at the final closing step the verification is done by a separate agent process via `scripts/close_verify_fallback.py`: you need a second agent already connected to IWE (for example, Kimi). Ask Codex in its window: «close the Session using the run-protocol Skill». Codex will read the «Fallback path» paragraph in step 4 of the Skill and launch the check. The step passed if Codex showed a verdict containing the word `pass` or a list of remarks (`fail`) and did not silently skip anything. If the program returned exit code `23`, Codex blocked the network or launch of another agent: grant these permissions in its window, or close the Session from a regular Terminal. Other exit codes are explained in the same paragraph of the Skill.

**Kimi Code in Terminal (optional).** Kimi Code reads the `.claude/skills` folder directly. To make it see only the shared Skills, run it in Terminal from the `~/IWE` folder with the following command:

```bash
kimi --skills-dir .agents/skills
```

A Kimi window with an input field will open. The Kimi Code VS Code extension has not been tested this way.

**What is not verified in Version 2:** Windows (Developer Mode required, see above), Codex versions other than 0.169, Kimi Code in the VS Code extension, week and month closings (`week-close`, `month-close`) in Codex.

## Step 6. Connecting to Aisystant MCP (Non-Claude Agents)

> Claude Code connects to the Aisystant knowledge base via `claude.ai` connectors (`docs/SETUP-GUIDE.md`, step 1.3b) — it has a separate browser-based settings page. Other agents (Hermes, etc.) connect differently: directly through their own MCP client, without `claude.ai`. This step covers those agents. Ready-made step-by-step prompts for ChatGPT (including a working Business/Enterprise account) and for local Codex are in `docs/CHATGPT-CODEX-SETUP.md`.

### 6.1. Check the MCP Config

If the `.mcp.json` file of your repository already has an `iwe-knowledge` entry — it was created automatically by the installer (`setup.sh`) during installation. Open the file and examine `url` and `headers`:

- If there is an `Authorization: Bearer ...` header — authorization was already configured earlier with a previously issued token (`IWE_ICT_TOKEN`; the bot no longer issues new tokens). A browser is not needed; go to Step 6.3.
- If the header is absent — the server uses OAuth2; authorization will occur on the first real request by the agent to the server (not during `setup.sh`).

### 6.2. OAuth2 Authorization: What to Watch For

When the agent's MCP client contacts the `iwe-knowledge` server for the first time, the server responds with an OAuth2 authorization request — this will open the **default system browser** (the one set as the default in the OS, not necessarily the one you usually use).

**Before connecting the agent — make sure you are already logged into your Aisystant account in the default browser.** If not — either log in in advance, or temporarily change the default browser to one where you are already logged in, for the duration of this step. Otherwise the authorization will open on an empty or wrong Session, and you will have to retry after logging in.

### 6.3. Verify That MCP Tools Are Available

Ask the agent directly (the phrasing depends on how your agent refers to available tools): «which MCP tools are available to you? Is there anything about knowledge/a knowledge base among them?» If the agent supports direct tool calls — ask it to run a knowledge base search and check whether real documents are returned, not a connection error.

### 6.4. Troubleshooting

| Problem | Solution |
|----------|---------|
| Browser did not open automatically (headless/remote session) | Copy the authorization URL from the agent's output and open it manually on any device with a browser and internet access |
| Authorization succeeded but in the wrong account | Log out of the wrong Aisystant account in the default browser and repeat Step 6.2 |
| Agent does not support an MCP client at all | Coordination with the knowledge base through this path is technically impossible — see Step 3.1; the same limitation applies here |

## Connection Verification (Smoke Test)

### Codex Calling Kimi or Claude as a Peer Partner

This step is only needed when Codex launches `kimi-peer-adapter.sh` or
`claude-peer-adapter.sh` as a child process. Normal standalone use of Kimi and
Claude does not require any changes to Codex's sandbox.

By default Codex's local sandbox blocks outbound network and writes outside the
working directory. Both restrictions matter: Kimi writes state to `~/.kimi`,
Claude to `~/.claude` and `~/.claude.json`, and both clients contact their own
APIs. These permissions are sufficient for Kimi but may be only necessary for
Claude on macOS: its active authorization may be stored in Keychain, which is
inaccessible to a child process inside the sandbox. In the user-level
`~/.codex/config.toml`, keep the root keys before the first TOML section and add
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

Replace `<HOME_DIR>` with the actual home directory path. TOML does not expand
`$HOME`, so a literal `"$HOME/.kimi"` does not work here. Existing root keys
`model` and `model_reasoning_effort` must remain above `[sandbox_workspace_write]`;
otherwise TOML will assign them to the wrong section.

**The security decision must be made explicitly:** in Codex 0.146.0,
`sandbox_workspace_write.network_access = true` opens outbound network access for
all commands inside this sandbox. This version does not accept
`[features.network_proxy]`; do not copy settings from a newer schema without
verifying them against the installed binary. Specific risk: any command inside the
sandbox (not only the Kimi/Claude call itself) gets full outbound network access —
a tool invoked by the agent inside this sandbox can technically send data to an
arbitrary external host. If broad network access is unacceptable, run the peer
Session from a separate trusted terminal instead of weakening the sandbox.

If Claude inside the sandbox responds with `Not logged in · Please run /login`, do
not restart the login automatically. First call the same adapter from a regular
terminal: on macOS this is a typical sign that Keychain is inaccessible from the
isolated process, not that authorization has been lost. Until the installed Codex
provides a narrowly scoped Keychain permission, the canonical Codex→Claude path is
an external trusted executor or a separate terminal with the same minimal
text-based Projection. Do not enable `danger-full-access` solely for this
workaround.

After saving, fully restart Codex/VS Code and verify the configuration:

```bash
codex debug models
codex doctor
```

Then run a short live call to Kimi via the adapter. Test Claude inside the sandbox
first; on a Keychain failure, repeat from a trusted terminal. Successful
configuration commands do not substitute for Kimi's and Claude's actual responses.

Run a real small task:

1. **The agent sees AGENTS.md** — ask the agent directly, see the verification in Step 1.
2. **If coordination through the gateway is configured** — `<agent> mcp list` shows `iwe-local-gateway`.
3. **A real file edit with a lock** (only if coordination was configured):
   - Ask the agent to call `acquire_file_lock` on any test file, make a small edit, commit with the correct trailer, call `release_file_lock`.
   - Check the commit: `git log -1 --format="%H %s%n%b"` — it must contain `Co-Authored-By` with the correct name and domain.
   - Verify the lock is released: a `gateway_status` call must show `locks: []` again.

If any of this does not work — do not connect the agent to file coordination until you have identified the cause. An agent that commits without attribution or does not release locks creates confusion for the other agents in the repository.

## Difference from «Orchestrating an Agent as a Peer Partner»

Do not confuse this connection with a wrapper adapter (`*-peer-adapter.sh`), where one agent calls another headless as a subordinate peer partner inside a peer Session (one writes, the second critiques, the entire dialogue is orchestrated by the first agent). That is a different scenario — the calling agent orchestrates the called one, as opposed to two independent MCP clients coordinating as equals through locks. The connection described in this document makes the new agent an independent participant in the repository, not a subprocess of another agent.

## If Something Does Not Work

1. Verify that the path to `proxy.js` in the registration command is absolute and matches the actual location of your `DS-MCP/local-gateway` clone.
2. Verify that `IWE_AGENT_ID` in the registration command is unique and does not match any already-connected agents (`<agent> mcp list` for each already-connected agent).
3. If the agent does not support an MCP client at all — file coordination for it is technically impossible; limit it to Step 1 (AGENTS.md).
4. Check the `gateway_status` output — a stuck lock (`locks` is non-empty after a long time) usually means that the previous agent did not call `release_file_lock` after committing.
5. An error of the form «connect ECONNREFUSED» or similar when calling gateway tools usually means the daemon is not running — re-run `bash setup/optional/setup-local-gateway.sh`; it checks and starts the daemon automatically if needed.

## Related Documents

- `AGENTS.md` — general rules for all agents.
- `setup/optional/setup-local-gateway.sh` — installing the gateway itself (clone, build, start daemon).
- `docs/KIMI-SETUP.md` — specifics of connecting Kimi Code (detailed example for Step 5).
- `docs/CHATGPT-CODEX-SETUP.md` — ready-made prompts for connecting ChatGPT and Codex to Aisystant MCP (Step 6).
- `docs/inter-agent-handoff.md` — passing context between agents without a shared gateway.
- `memory/agent-vendor-connect-pattern.md` — a brief technical card for the same pattern (reference format for agent Memory, not a step-by-step guide for a person).

