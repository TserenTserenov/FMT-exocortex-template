# 8. Solution Quality and Architecture

> IWE Learning Path, chapter 8 of 11. [Table of Contents](../LEARNING-PATH.md)

## 8.1. ArchGate (EMOGSSB)

**Blocking rule:** Every architectural decision is evaluated against 7 characteristics and must pass a veto filter (no aggregate score).

| Characteristic | Question |
|----------------|----------|
| **E**volvability | What breaks when it changes? |
| **M**anageability | What happens at 10x? |
| **O**nboardability | How much reading before you can start? Exoskeleton or prosthetic? |
| **G**enerativity | Does it create a platform for new things? |
| **S**peed | What is the latency? (bot <3 sec, CLI <1 sec) |
| **S**tate of the art | How do the best teams solve it? Check SOTA. |
| **B**ecurity | What are the threats? PII, secrets, injection surface? |

**Format:** Decision → principles (step 1) → evaluation table (step 2) → what is weak → how to strengthen (step 3).

**Coordination cost check** (for multi-agent decisions): are coordination costs less than the gain from parallelism? Three conditions: (1) context isolation, (2) parallelism gain, (3) tool specialization. All three NOT met → single-agent.

## 8.2. SOTA Practices

Priority three (check ALWAYS for architectural decisions):

| # | Practice | Core idea |
|---|----------|-----------|
| 1 | Context Engineering | Write/Select/Compress/Isolate — what enters the agent's context |
| 2 | DDD Strategic | BC = Pack scope, UL = ontology, Context Map = typed `related:` |
| 3 | Coupling Model | Dependencies along 3 dimensions: knowledge, distance, volatility |

Full list: platform practices + Pack-architecture practices.

**Where to study:**
- [memory/sota-reference.md](../../memory/sota-reference.md) — all 18 with descriptions
- [CLAUDE.md](../../CLAUDE.md) § 5 — modernity checklist

## 8.3. Quality Checklists

| Checklist | When |
|-----------|------|
| Before responding | At least 1 file loaded, repository type known |
| Before modifying | CLAUDE.md read, source of truth not broken |
| When recording a process | Pack + PROCESSES.md + CLAUDE.md (all three) |
| Before proposing a fix | ArchGate applied, root cause addressed |

**Where to study:**
- [memory/checklists.md](../../memory/checklists.md) — all checklists

## 8.4. IntegrationGate

**Before adding a new tool, agent, or system — STOP.** Answer 5 questions:

1. **Type:** tool (algorithm-driven execution) or agent (method selection)?
2. **Perimeter:** L2 Platform / L3 Template / L4 Personal?
3. **Roles:** which roles does it perform?
4. **Work Products:** what does it produce and for whom?
5. **Processes:** which method descriptions are affected?

No answers → DO NOT start. Define the level → describe it → then implement.

## 8.5. Security in IWE

IWE works with personal data: strategy, plans, goals, digital twin. Security is an architectural characteristic (EMOGSSB), not an add-on.

### Security Model: 3 Zones

```
┌────────────────────────────────────────────────────┐
│  Zone 1: LOCAL (your computer)                     │
│  CLAUDE.md, memory/, DS-strategy/ (local copy)     │
│  → Protection: OS level (FileVault, password)      │
└───────────────────────┬────────────────────────────┘
                        │ git push (you control this)
┌───────────────────────▼────────────────────────────┐
│  Zone 2: PRIVATE REPOS (your GitHub)               │
│  DS-strategy/, PACK-*/, DS-*/ (private repos)      │
│  → Protection: GitHub access control + SSH/OAuth   │
└───────────────────────┬────────────────────────────┘
                        │ API calls (authorized)
┌───────────────────────▼────────────────────────────┐
│  Zone 3: PLATFORM (IWE services)                   │
│  Bot, Claude API, Digital Twin                     │
│  → Protection: per-user OAuth, tokens, isolation   │
└────────────────────────────────────────────────────┘
```

### IWE Security Principles

| Principle | Meaning | How it is implemented |
|-----------|---------|----------------------|
| **Secrets outside git** | API keys and tokens do not enter repositories | `~/.config/`, `~/.wakatime/`, env vars |
| **Per-user blast radius** | Compromising one user does not affect others | Per-user OAuth 2.0, isolated data |
| **Personal data isolated** | Your plans and strategy stay with you alone | Private repos, local memory/ |
| **Platform-space ≠ User-space** | Methodology (shared) is separate from data (personal) | Standard vs Personal zones |
| **CLI permission whitelist** | Claude Code executes only allowed commands | `.claude/settings.local.json` with an explicit allowlist |

### What Claude Sees (and Does Not See)

| Claude sees | Claude does NOT see |
|-------------|---------------------|
| CLAUDE.md, memory/*.md (your instructions) | Passwords, SSH keys, API tokens |
| Files in open sessions (while you are working) | Other users' files |
| The context of the current conversation | History of past conversations (reset on a new session) |
| Contents of repos you have granted access to | Repos outside the working directory |

> **Anthropic API:** Anthropic [does not use API data](https://www.anthropic.com/policies/privacy-policy) to train models. Data is processed but not stored for training.

### What the User Should Do

1. **DS-strategy/ must be private.** Confirm at creation: `gh repo create DS-strategy --private`
2. **Do not commit `.env` files.** If you work with API keys, add them to `.gitignore`.
3. **Use SSH for git.** `gh auth login` → SSH → more reliable than passwords.
4. **FileVault (macOS) / LUKS (Linux).** Disk encryption protects the local zone.
5. **Token rotation.** If compromised — `gh auth refresh`, rotate keys in `~/.config/`.

### AI System Security (AI-specific Threats)

IWE uses an LLM (Claude) — this creates a specific class of threats:

| Threat | Description | How IWE protects |
|--------|-------------|-----------------|
| **Prompt injection** | A malicious instruction embedded in data | CLAUDE.md — explicit allowlist; ArchGate checks injection surface |
| **Context leakage** | Data from one session leaks into another | Each Claude Code session starts with a fresh context. Memory contains only what you have written |
| **Excessive trust in AI** | AI suggests, but can be wrong | Protocols require confirmation: WP Gate, ArchGate, Capture |

**Where to study:**
- [CLAUDE.md](../../CLAUDE.md) § 5 — EMOGSSB (including the Security characteristic)
- [DP.ARCH.001 § 12.7](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/02-domain-entities/DP.ARCH.001-platform-architecture.md) — Security as an architectural characteristic

---

← [7. Roles and AI Agents](07-roles-and-agents.md) · [Table of Contents](../LEARNING-PATH.md) · [9. Platform: Bot and Tiers](09-platform.md) →

