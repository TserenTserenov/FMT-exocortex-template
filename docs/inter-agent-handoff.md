# Inter-Agent Handoff: Kimi ↔ Claude Code

> Role: architectural pattern WP-207 H6
> Scope: context transfer between agents in different VS Code windows, and work continuation when the sending agent is unavailable
> Status: active

## Problem

When two agents run in separate VS Code windows (Kimi in one, Claude in the other), context is not transferred automatically. Each window is an isolated session.

## Three Handoff Methods (by reliability)

| # | Method | When | Reliability |
|---|--------|------|-------------|
| 1 | **Git commits + Co-Authored-By** | Task >30 min, multiple phases | ⭐⭐⭐⭐⭐ |
| 2 | **`.handoff.md` bridge file** | Quick iteration 5–15 min | ⭐⭐⭐⭐ |
| 3 | **Branch-based relay** | Complex tasks, multiple agents | ⭐⭐⭐⭐⭐ |

## `.handoff.md` Template

Place in the IWE root (`~/IWE/.handoff.md`). Lifetime ≤4 hours — stale handoffs are dangerous.

```markdown
# Handoff: [WP-XXX]
## From: [Agent] ([role]) — [date/time]
- **Context:** what was done, why this path was chosen
- **Decision:** final decision / ADR / commit
- **Constraints:** what does NOT work, what to watch out for
- **Next step:** specific action for the receiving agent

## To: [Agent] ([role])
- [ ] Step 1
- [ ] Step 2
```

## Git Trailer (required for cross-agent commits)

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

## Sending Agent Unavailable (ban, rate limit, failure)

The unavailable agent can no longer write a `.handoff.md` note, so continuation depends entirely on what was recorded outside the chat:

0. **Protection at the receiving agent.** Codex applies IWE checks only after two permissions are granted: trust the project and trust the checks (`/hooks`), running from the working folder — `docs/CHATGPT-CODEX-SETUP.md`, "Protective checks". Without these, Codex runs and saves edits without IWE checks (only its own sandbox restrictions apply).
1. **Source for continuation** — the "Remaining" section and open phases of the Work Product card, then `git log` on the strategy repository. If the unavailable agent had an open session, its unpublished edits are in its separate copy until closing (the path is the `isolated_worktree` line in its entry in `.iwe-runtime/sessions/`): run `git -C <path> status` and `git -C <path> log` before proceeding; if there is no such line (a session without a separate copy), its uncommitted edits are in the main strategy repository — check `git status` there. The unavailable agent's chat history does not transfer.
2. **Phrase for the receiving agent:** "Read AGENTS.md, open the Work Product card WP-N, section 'Remaining', and continue from the next step."
3. **Own session.** The receiving agent opens a session under its own name using the opening protocol: `session-guard.sh open --wp WP-N --task "..." --agent <codex|kimi> --isolate`. Verify what the guard identifies it as: `session-guard.sh whoami` (the `agent:` line should show its name; if the `resolution` line shows `ambiguous`, the agent is running inside another agent and does not own the entries). Kimi has no conversation number: before launching, set `export IWE_AGENT=kimi` in the terminal, otherwise the guard will treat it as `claude-code`.
4. **Do not close the unavailable agent's entry.** The guard allows this (closing is done by agent name; only day harness entries with `--only-own-harness` check the conversation number), but doing so removes another agent's unfinished work. A foreign entry does not block the receiving agent's work: the commit check (`session-open-gate.sh`) looks only at entries belonging to its own agent. The entry will be closed by its own agent using the closing protocol when it returns.
5. **Day.** The receiving agent runs day opening and closing using the `day-open` and `day-close` skills. For the closing verification without an assistant with a clean context, it uses the fallback path (`day-close`, step 11) with a verifier from a different provider; if only an agent from the same provider is available, the verdict (when `--closer` is specified, as in the skill command) is marked as weakly independent — inform the person of this. Kimi has no conversation number, so the skill does not remove its own day-close harness entry (step 10d); after closing, remove it with `session-guard.sh close --housekeeping day-close --agent kimi`.

What has been verified by live runs (Codex 0.169, WP-592, 30.11, one-time installation, permissions granted by run flags): given the phrase from step 2, Codex opened a session under its own name and completed a step from the card (no commit was made in this run); day opening and closing completed with its own entry. Step 4 regarding the commit check — verified from the check code; a foreign entry was not present in the run. Not tested for Kimi Code.

## Constraints

- **Lock collision:** both agents via MCP gateway → `acquire_file_lock` is required
- **Context window:** `.handoff.md` ≤150 lines (Sawtooth compression — WP-207 P3)
- **Freshness:** a handoff becomes stale within hours → a mandatory probe before starting is required

