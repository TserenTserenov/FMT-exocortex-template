# Inter-Agent Handoff: Kimi ↔ Claude Code

> Role: architectural pattern WP-207 H6  
> Scope: transferring context between agents in different VS Code windows and resuming work when the sending agent is unavailable  
> Status: active

## Problem

When you use two agents in separate VS Code windows (Kimi in one and Claude in the other), they do not share context automatically. Each window runs an isolated Session.

## Three handoff methods (with reliability ratings)

| # | Method | When to use it | Reliability |
|---|--------|----------------|-------------|
| 1 | **Git commits + Co-Authored-By** | Tasks that take more than 30 minutes and span several Phases | ⭐⭐⭐⭐⭐ |
| 2 | **`.handoff.md` bridge file** | Quick Iterations of 5–15 minutes | ⭐⭐⭐⭐ |
| 3 | **Branch-based relay** | Complex tasks that involve several agents | ⭐⭐⭐⭐⭐ |

## `.handoff.md` Template

Place the file at the IWE root (`~/IWE/.handoff.md`). Keep it for no more than 4 hours. Stale handoffs are unsafe.

```markdown
# Handoff: [WP-XXX]
## From: [Agent] ([Role]) — [date/time]
- **Context:** what you did and why you chose this approach
- **Decision:** final decision / ADR / commit
- **Constraints:** what does NOT work and what to watch for
- **Next Step:** specific action for the receiving agent

## To: [Agent] ([Role])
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
Claude (Assessment / archgate / think)
  → git commit --trailer "Co-Authored-By: Claude ..."
  → Kimi reads git log / .handoff.md
  → Kimi (implementation / coding / tests)
  → git commit --trailer "Co-Authored-By: Kimi ..."
  → Claude reads diff → verify
```

## The sending agent is unavailable (ban, limit, or failure)

An unavailable agent cannot write a `.handoff.md` note. Resume from what the agent records outside the chat:

0. **Safeguards for the receiving agent.** Codex enables IWE checks only after you grant two permissions: trust the project and trust the checks (`/hooks`). Start Codex from the working directory. See “Safety Checks” in `docs/CHATGPT-CODEX-SETUP.md`. Without both permissions, Codex works and saves edits without IWE checks. Only its own sandbox restrictions apply.
1. **Where to resume.** Start with the “Remaining” section and the open Phases of the Work Product card. Then check `git log` in the strategy Repository. If the unavailable agent has an open Session, its unpublished edits stay in its separate copy until the Session closes. Find the path in the `isolated_worktree` line of its marker under `.iwe-runtime/sessions/`. Check `git -C <path> status` and `git -C <path> log` before you continue. If there is no such line, the Session has no separate copy. Check `git status` in the main strategy Repository for the agent’s uncommitted edits. The unavailable agent’s chat history does not transfer.
2. **Prompt for the receiving agent:** “Read AGENTS.md, open the Work Product card for WP-N, and continue from the next Step in the ‘Remaining’ section.”
3. **A separate Session.** The receiving agent follows the Opening Protocol to open a Session under its own name: `session-guard.sh open --wp WP-N --task "..." --agent <codex|kimi>`. Run the command from the workspace root or the strategy Repository. The guard automatically opens a separate copy of the strategy Repository (#1896). Run `session-guard.sh whoami` to check which agent the guard identifies. The `agent:` line must show the receiving agent’s name. If the `resolution` line shows `ambiguous`, the agent is running inside another agent and does not own the markers. Kimi has no conversation ID of its own. Run `export IWE_AGENT=kimi` in the terminal before starting Kimi. Otherwise, the guard identifies it as `claude-code`.
4. **Do not clear the unavailable agent’s marker.** The guard allows it because it clears markers by agent name. Only day housekeeping markers cleared with `--only-own-harness` require a matching conversation ID. Clearing another agent’s marker removes the record of its unfinished work. That marker does not block the receiving agent: the commit check (`session-open-gate.sh`) looks only at markers for the agent making the commit. When the unavailable agent returns, it clears its own marker by following the Closing Protocol.
5. **Day Open and Day Close.** The receiving agent follows the `day-open` and `day-close` Skills. If no helper with a fresh context is available for Day Close Verification, the agent uses the fallback in `day-close`, Step 11, with a Verifier from a different provider. If only an agent from the same provider is available, the verdict carries a weak independence label when you pass `--closer` as shown in the Skill command. Tell the person about that limitation. Kimi has no conversation ID, so the Skill does not clear its Day Close housekeeping marker (Step 10d). After Day Close, clear the marker with `session-guard.sh close --housekeeping day-close --agent kimi`.

Live test results (Codex 0.169, WP-592, 30 November, one-off installation, permissions granted through test flags): The prompt in item 2 led Codex to open a Session under its own name and complete a Step from the card. The test did not include a commit. Codex ran Day Open and Day Close through to the end with its own marker, but Day Close Verification found omissions. Some came from the test setup, which had no remote Repository, Linear, or WakaTime. Others came from skipped Protocol items: a second Verification by Claude found that 12 of 26 items were incomplete. Codex has not yet demonstrated a clean Day Close. Item 4’s claim about the commit check comes from reading the check’s code. The test did not include a marker from another agent. Kimi Code remains untested.

## Constraints

- **Lock collision:** If both agents use the MCP gateway, they must use `acquire_file_lock`.
- **Context window:** Keep `.handoff.md` to 150 lines or fewer (Sawtooth compression — WP-207 P3).
- **Freshness:** A handoff goes stale within hours. Run a probe before starting work.

