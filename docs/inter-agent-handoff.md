# Inter-Agent Handoff: Kimi ↔ Claude Code

> Role: architectural pattern WP-207 H6
> Scope: context transfer between agents in different VS Code windows, and continuation of work when the sending agent is unavailable
> Status: active

## Problem

When using two agents in separate VS Code windows (Kimi in one, Claude in the other), context is not transferred automatically. Each window is an isolated Session.

## Three Handoff Methods (by reliability)

| # | Method | When | Reliability |
|---|--------|-------|-------------|
| 1 | **Git commits + Co-Authored-By** | Task >30 min, multiple phases | ⭐⭐⭐⭐⭐ |
| 2 | **`.handoff.md` bridge file** | Fast iteration 5–15 min | ⭐⭐⭐⭐ |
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

## Sending Agent Is Unavailable (banned, rate-limited, failed)

The unavailable agent can no longer write a `.handoff.md` note, so continuation depends entirely on what is recorded outside the chat:

0. **Protection at the receiving agent.** Codex applies IWE checks only after two permissions are granted: trust the project and trust the checks (`/hooks`), launched from the working directory — see `docs/CHATGPT-CODEX-SETUP.md`, "Protective checks". Without them, Codex operates and saves edits without IWE checks (only its own sandbox restrictions apply).
1. **Continuation source** — the "Remaining" section and open phases of the Work Product card, then `git log` on the strategy Repository. If the unavailable agent had an open Session, its unpublished edits are in its separate copy until closing (the path is the `isolated_worktree` line in its entry in `.iwe-runtime/sessions/`): read `git -C <path> status` and `git -C <path> log` before continuing; if that line is absent (a Session without a separate copy), its uncommitted edits are in the main strategy Repository — check `git status` there. The unavailable agent's chat history does not transfer.
2. **Phrase for the receiving agent:** "Read AGENTS.md, open the Work Product card WP-N, section 'Remaining', and continue from the next Step."
3. **Own Session.** The receiving agent opens a Session under its own name using the opening protocol: `session-guard.sh open --wp WP-N --task "..." --agent <codex|kimi> --isolate`. Verify what the guard identifies it as: `session-guard.sh whoami` (the `agent:` line must show its name; if the `resolution` line shows `ambiguous`, the agent is running inside another agent and does not own the marks). Kimi has no conversation number: before launching, run `export IWE_AGENT=kimi` in the terminal, otherwise the guard will treat it as `claude-code`.
4. **Do not remove the unavailable agent's mark.** The guard will allow this (removal is by agent name; only day-service marks with `--only-own-harness` check the conversation number), but doing so removes someone else's unfinished work. The receiving agent's work is not blocked by another agent's mark: the commit check (`session-open-gate.sh`) looks only at marks belonging to its own agent. The mark will be closed by its agent via the closing protocol when it returns.
5. **Day.** The receiving agent runs Day Opening and Day Closing using the `day-open` and `day-close` Skills. For unassisted closing with a clean context, it uses the fallback path (`day-close`, Step 11) with a verifier from a different provider; if only an agent from the same provider is available, the verdict (when `--closer` is specified as in the Skill command) carries weak independence — inform the person of this.

What was verified by live runs (Codex 0.169, WP-592, 30.11, one-time installation, permissions granted via run flags): on the phrase from point 2, Codex opened a Session under its own name and completed the Step from the card (no commit was made in that run); Day Opening and Day Closing completed with its own mark. Point 4 on commit checking is based on the check code — no foreign mark was present in the run. Not verified for Kimi Code.

## Constraints

- **Lock collision:** both agents through MCP gateway → `acquire_file_lock` is required
- **Context window:** `.handoff.md` ≤150 lines (Sawtooth compression — WP-207 P3)
- **Freshness:** handoff becomes stale within hours → mandatory probe before starting

