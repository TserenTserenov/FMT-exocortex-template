# Inter-Agent Handoff: Kimi ↔ Claude Code

> Role: architectural pattern WP-207 H6
> Scope: context transfer between agents in different VS Code windows and continuing work when the sending agent is unavailable
> Status: active

## Problem

When using two agents in different VS Code windows (Kimi in one, Claude in the other), context is not transferred automatically. Each window is an isolated Session.

## Three Handoff Methods (by reliability)

| # | Method | When | Reliability |
|---|--------|-------|-----------|
| 1 | **Git-commits + Co-Authored-By** | Task >30 min, multiple phases | ⭐⭐⭐⭐⭐ |
| 2 | **`.handoff.md` bridge file** | Fast Iteration 5–15 min | ⭐⭐⭐⭐ |
| 3 | **Branch-based relay** | Complex tasks, multiple agents | ⭐⭐⭐⭐⭐ |

## `.handoff.md` Template

Placed at the IWE root (`~/IWE/.handoff.md`). Lifetime ≤4 hours — stale handoffs are dangerous.

```markdown
# Handoff: [WP-XXX]
## From: [Agent] ([role]) — [date/time]
- **Context:** what was done, why this path was chosen
- **Decision:** final decision / ADR / commit
- **Constraints:** what does NOT work, what to watch out for
- **Next step:** concrete action for the receiving agent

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

## Sending Agent Unavailable (ban, limit, failure)

The unavailable agent can no longer write the `.handoff.md` note, so continuation depends entirely on what was recorded outside the chat:

0. **Protection at the receiving agent.** Codex applies IWE checks only after two permissions: project trust and checks trust (`/hooks`), launched from the working directory — `docs/CHATGPT-CODEX-SETUP.md`, "Protective checks". Without these, Codex runs and saves edits without IWE checks (only its own sandbox Constraints apply).
1. **Continuation source** — the "Remaining" section and open phases of the Work Product card, then `git log` on the Strategy Repository. If the unavailable agent had an open Session, its unpublished edits are in its separate copy until closing (the path is the `isolated_worktree` line in its entry in `.iwe-runtime/sessions/`): read `git -C <path> status` and `git -C <path> log` before continuing; if there is no such line (Session without a separate copy), its uncommitted edits are in the main Strategy Repository — check `git status` there. The unavailable agent's chat history is not carried over.
2. **Phrase for the receiving agent:** "Read AGENTS.md, open the Work Product card WP-N, section 'Remaining', and continue from the next Step."
3. **Own Session.** The receiving agent opens a Session under its own name using the opening Protocol: `session-guard.sh open --wp WP-N --task "..." --agent <codex|kimi> --isolate`. Verify what the guard considers it: `session-guard.sh whoami` (the `agent:` line must show its name; if the `resolution` line shows `ambiguous`, the agent is running inside another agent and does not own the entries). Kimi has no conversation number: before launching, set `export IWE_AGENT=kimi` in the terminal, otherwise the guard will treat it as `claude-code`.
4. **Do not remove the unavailable agent's entry.** The guard will allow it (removal is by agent name; only day service entries with `--only-own-harness` check the conversation number), but doing so removes someone else's unfinished work. The receiving agent's work is not blocked by another agent's entry: the commit check (`session-open-gate.sh`) only looks at entries belonging to its own agent. The entry will be closed by its agent using the closing Protocol when it returns.
5. **Day.** The receiving agent performs Day Open and Day Close using the `day-open` and `day-close` Skills. It performs the closing verification without an assistant and with a clean context via the fallback path (`day-close`, Step 11) using a verifier from a different provider; if only an agent from the same provider is available, the verdict (when `--closer` is specified, as in the Skill command) is marked as weakly independent — inform the person of this. Kimi has no conversation number, so the Skill does not remove its own Day Close service entry (Step 10d); after closing, remove it with the command `session-guard.sh close --housekeeping day-close --agent kimi`.

What was verified in live trials (Codex 0.169, WP-592, 30.11, one-time installation, permissions granted by trial flags): using the phrase from item 2, Codex opened a Session under its own name and completed a Step from the card (no commit was made in this trial); Day Open and Day Close were completed with its own entry, but the closing verification found gaps: some due to the trial installation (no remote Repository, Linear, WakaTime), others were unexecuted Protocol items (repeat verification by Claude: 12 of 26 items not completed). No clean Day Close in Codex has occurred yet. Item 4 on commit checking is based on the check code — no foreign entry was present in the trial. Not verified for Kimi Code.

## Constraints

- **Lock collision:** both agents through MCP gateway → `acquire_file_lock` is required
- **Context window:** `.handoff.md` ≤150 lines (Sawtooth compression — WP-207 P3)
- **Freshness:** handoff expires within hours → mandatory probe before starting

