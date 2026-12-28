# Inter-Agent Handoff: Kimi ↔ Claude Code

> Role: Architectural pattern WP-207 H6  
> Scope: Pass context between agents in separate VS Code windows and continue work when the sending agent is unavailable  
> Status: active

## Problem

When two agents run in separate VS Code windows (Kimi in one and Claude in the other), they do not share context automatically. Each window has an isolated session.

## Three handoff methods (by reliability)

| # | Method | When to use it | Reliability |
|---|--------|----------------|-------------|
| 1 | **Git commits + Co-Authored-By** | Tasks that take more than 30 minutes and span multiple phases | ⭐⭐⭐⭐⭐ |
| 2 | **`.handoff.md` bridge file** | Quick iterations of 5–15 minutes | ⭐⭐⭐⭐ |
| 3 | **Branch-based relay** | Complex tasks with multiple agents | ⭐⭐⭐⭐⭐ |

## `.handoff.md` Template

Place the file in the IWE root (`~/IWE/.handoff.md`). Use it for no more than 4 hours. Stale handoffs are unsafe.

```markdown
# Handoff: [WP-XXX]
## From: [Agent] ([role]) — [date/time]
- **Context:** What is complete and why this approach
- **Decision:** Final decision / ADR / commit
- **Constraints:** What does NOT work and what to watch for
- **Next step:** A specific action for the receiving agent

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

## Default Workflow

```
Claude (assessment / archgate / think)
  → git commit --trailer "Co-Authored-By: Claude ..."
  → Kimi reads git log / .handoff.md
  → Kimi (implementation / coding / tests)
  → git commit --trailer "Co-Authored-By: Kimi ..."
  → Claude reads diff → verify
```

## Sending Agent Unavailable (Ban, Usage Limit, or Outage)

An unavailable agent cannot write a `.handoff.md` note. To continue, use the records outside the chat:

0. **Safeguards for the receiving agent.** Codex enables IWE checks only after you grant two permissions: trust the project and trust the checks (`/hooks`). Launch Codex from the working directory. See “Safety Checks” in `docs/CHATGPT-CODEX-SETUP.md`. Without those permissions, Codex works and saves changes without IWE checks. Only its own sandbox restrictions apply.
1. **Where to resume.** Start with the “Remaining” section and the open phases of the Work Product card. Then check `git log` in the strategy repository. If the unavailable agent has an open session, its unpublished changes stay in its separate working copy until the session closes. Find the path on the `isolated_worktree` line in the agent's marker in `.iwe-runtime/sessions/`. Run `git -C <path> status` and `git -C <path> log` before continuing. If there is no such line, the session has no separate working copy. Check `git status` in the main strategy repository for the agent's uncommitted changes. The unavailable agent's chat history does not transfer.
2. **Prompt for the receiving agent:** “Read AGENTS.md, open the ‘Remaining’ section of the WP-N card, and continue with the next step.”
3. **Open a separate session.** The receiving agent opens a session under its own name using the opening protocol: `session-guard.sh open --wp WP-N --task "..." --agent <codex|kimi>`. Run the command from the workspace root or the strategy repository. The guard automatically opens a separate working copy of the strategy repository (#1896). Run `session-guard.sh whoami` to check which agent the guard identifies. The `agent:` line must show the receiving agent's name. If the `resolution` line says `ambiguous`, the agent is running inside another agent and does not own the markers. Kimi has no conversation ID of its own. Run `export IWE_AGENT=kimi` in the terminal before launching Kimi. Otherwise, the guard identifies it as `claude-code`.
4. **Do not clear the unavailable agent's marker.** The guard allows it because it clears markers by agent name. Only day markers cleared with `--only-own-harness` check the conversation ID. Clearing another agent's marker removes the record of unfinished work. That marker does not block the receiving agent: the commit check (`session-open-gate.sh`) checks only the markers for the agent making the commit. When the unavailable agent returns, it clears its own marker using the closing protocol.
5. **Day.** The receiving agent follows the `day-open` and `day-close` skills to open and close the day. If no Assistant with a fresh context is available, use the fallback procedure for the closing check (`day-close`, step 10a-1, before sending) with a Verifier from a different provider. If only an agent from the same provider is available, the verdict is marked as weakly independent when you pass `--closer` as shown in the skill. Tell the person about this limitation. Kimi sets and clears the day marker through a safety check. See “Day Marker in Kimi” in both skills. Without the safety checks enabled, Kimi stops and resumes only when the person tells it to proceed.

Live trial results (Codex 0.169, WP-592, November 30, disposable installation, permissions granted through trial flags): Using the prompt in item 2, Codex opened a session under its own name and completed a step from the card. It did not make a commit in this trial. Codex opened and closed the day using its own marker, but the closing check found omissions. Some came from the trial setup, which had no remote repository, Linear, or WakaTime. Others came from skipped protocol steps. When Claude repeated the check as Verifier, it found that 12 of 26 items were incomplete. Codex has yet to complete a day close without omissions. The commit-check behavior in item 4 comes from a code review. The trial did not include another agent's marker. Kimi Code remains untested.

## Constraints

- **Lock collision:** If both agents use the MCP gateway, they must use `acquire_file_lock`.
- **Context window:** Keep `.handoff.md` to 150 lines or fewer (Sawtooth compression — WP-207 P3).
- **Freshness:** A handoff goes stale within hours. Run a probe before starting.

