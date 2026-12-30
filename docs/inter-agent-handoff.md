# Inter-Agent Handoff: Kimi ↔ Claude Code

> Role: architectural pattern  
> Scope: passing context between agents in separate VS Code windows and continuing work when the sending agent is unavailable  
> Status: active

## Problem

When you use two agents in separate VS Code windows (Kimi in one and Claude in the other), they do not share context automatically. Each window runs an isolated session.

## Three handoff methods (with reliability ratings)

| # | Method | When to use it | Reliability |
|---|--------|----------------|-------------|
| 1 | **Git commits + Co-Authored-By** | Tasks that take more than 30 minutes and span several phases | ⭐⭐⭐⭐⭐ |
| 2 | **`.handoff.md` bridge file** | Quick iterations of 5–15 minutes | ⭐⭐⭐⭐ |
| 3 | **Branch-based relay** | Complex tasks involving several agents | ⭐⭐⭐⭐⭐ |

## `.handoff.md` template

Place the file in the IWE root (`~/IWE/.handoff.md`). Use it for no more than four hours. Stale handoffs are unsafe.

```markdown
# Handoff: [WP-XXX]
## From: [Agent] ([role]) — [date/time]
- **Context:** what you did and why you chose this approach
- **Decision:** final decision / ADR / commit
- **Constraints:** what does NOT work and what to watch for
- **Next step:** a specific action for the receiving agent

## To: [Agent] ([role])
- [ ] Step 1
- [ ] Step 2
```

## Git trailer (required for cross-agent commits)

```bash
git commit -m "feat: ..." \
  --trailer "Co-Authored-By: Claude <noreply@anthropic.com>" \
  --trailer "Co-Authored-By: Kimi <noreply@moonshot.ai>"
```

## Default workflow

```
Claude (assessment / archgate / think)
  → git commit --trailer "Co-Authored-By: Claude ..."
  → Kimi reads git log / .handoff.md
  → Kimi (implementation / coding / tests)
  → git commit --trailer "Co-Authored-By: Kimi ..."
  → Claude reads diff → verify
```

## Sending agent unavailable (ban, limit, or failure)

An unavailable agent cannot write a `.handoff.md` note. Resume from what it recorded outside the chat:

0. **Protective checks for the receiving agent.** Codex enables IWE checks only after you grant both permissions: trust the project and trust the checks (`/hooks`). Start Codex from the working directory. See “Protective Checks” in `docs/CHATGPT-CODEX-SETUP.md`. Without these permissions, Codex works and saves edits without IWE checks. Only its own sandbox restrictions apply.
1. **Where to resume.** Start with the “Remaining Work” section and the open phases of the work product card. Then check `git log` in the strategy repository. If the unavailable agent has an open session, its unpublished edits stay in its separate copy until the session closes. Find the path on the `isolated_worktree` line of its session marker in `.iwe-runtime/sessions/`. Run `git -C <path> status` and `git -C <path> log` before continuing. If there is no such line, the session has no separate copy. Check `git status` in the main strategy repository for uncommitted edits. The unavailable agent's chat history does not transfer.
2. **Prompt for the receiving agent:** “Read AGENTS.md, open the card for WP-N, and continue from the next step in the ‘Remaining Work’ section.”
3. **Open a separate session.** The receiving agent follows the session opening protocol and opens a session under its own name: `session-guard.sh open --wp WP-N --task "..." --agent <codex|kimi>`. When run from the workspace root or the strategy repository, the guard opens a separate copy of the strategy repository automatically. Run `session-guard.sh whoami` to check how the guard identifies the agent. The `agent:` line should show the receiving agent's name. If `resolution` is `ambiguous`, the agent is running inside another agent and does not own the markers. Kimi has no conversation ID of its own. The guard identifies it from the Kimi process that launches the command. This detection does not work on Windows or when Kimi runs inside Claude Code. Set `export IWE_AGENT=kimi` in the terminal before launching Kimi. Otherwise, the guard identifies it as `claude-code`.
4. **Do not remove the unavailable agent's session marker.** The guard permits removal by agent name. Only day markers used with `--only-own-harness` require a matching conversation ID. Removing the marker clears the record of another agent's unfinished work. The marker does not block the receiving agent: the commit check (`session-open-gate.sh`) checks only that agent's own markers. When the unavailable agent returns, it clears its marker as part of the session closing protocol.
5. **Day Open and Day Close.** The receiving agent follows the `day-open` and `day-close` skills. If no assistant with a fresh context is available, use the fallback for the Day Close review (`day-close`, step 10a-1, before sending) with a verifier from another provider. If only an agent from the same provider is available, the verdict is marked as weakly independent when you supply `--closer` as shown in the skill command. Tell the person about this limitation. Kimi sets and clears its day marker through a protective check. See “Day Marker in Kimi” in both skills. If the protective checks are not enabled, Kimi stops and waits for explicit approval from the person before continuing.

Live trials on 30 November used Codex 0.169 in a disposable installation, with permissions granted through test flags. The prompt in step 2 led Codex to open a session under its own name and complete a step from the card. It did not create a commit in that trial. Codex completed Day Open and Day Close with its own marker, but the Day Close review found omissions. Some were due to the test setup, which had no remote repository, Linear, or WakaTime. Others were missed protocol steps: a second review by Claude found that 12 of 26 items were incomplete. Codex has not yet completed a clean Day Close. The commit-check behavior in step 4 comes from reading the check's code. The trial did not include another agent's marker. No live trial covered Kimi Code.

## Constraints

- **Lock collision:** If both agents use the MCP gateway, they must use `acquire_file_lock`.
- **Context window:** Keep `.handoff.md` to 150 lines or fewer (Sawtooth compression).
- **Freshness:** A handoff goes stale within hours. Check it before starting.
