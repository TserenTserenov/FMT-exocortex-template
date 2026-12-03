# 7. Roles and AI Agents

> IWE learning path, chapter 7 of 11. [Table of Contents](../LEARNING-PATH.md)

## 7.1. Role-Centric Approach (DP.D.033)

In IWE, a role is defined **independently of its performer**. First: what to do, what obligations, what Work Products. Then: who performs it.

| Concept | Definition |
|---------|-----------|
| **Role** | Function: WHAT to do (obligations, Work Products, methods) |
| **Performer (holder)** | System: WHO does it (Claude, bash, a person) |
| **Agent** | A Role Performer whose description allows method selection (not by Grade number — CC-A13.4) |
| **Tool** | A Role Performer whose description prescribes execution |

**Key principles:**
- **Role ≠ System.** One name can denote both a role and a system — these are different perspectives.
- **One performer, many roles.** Claude plays the roles of Strategist, Extractor, and Coder.
- **One role, many performers.** The Synchronizer role: bash (mechanics) + Claude (audit).

**Notation:** `Holder#Role:Context@Window` (FPF A.2)

## 7.2. Agent Catalog

### Your agents (L4 Personal IWE)

These agents run in your Claude Code, on your machine:

| Agent | Role | What it does | When you see the result |
|-------|------|-------------|------------------------|
| **Strategist (R1)** | Strategizing | Day Open/Close, WeekPlan, DayPlan, strategic sessions | Morning (launchd → Telegram), session (Claude Code) |
| **Extractor (R2)** | Knowledge Formalization | Captures → Pack entities (double routing: Pack + DS) | Session Close in Claude Code |

### Platform agents (L2 Platform)

These agents run on the platform infrastructure. You see only their results:

| Agent | Role | What it does | How you see the result |
|-------|------|-------------|------------------------|
| **Synchronizer (R8)** | Coordination | Fleeting notes sync, notifications | Telegram notifications |
| **Templateizer (R9)** | Template update | Drift detection, validation | On `update.sh` |
| **Statistician (R10)** | Analytics | DAU/WAU/MAU, retention | `/analytics` in the bot |
| **Fixer (R11)** | Error correction | Auto-fix, restart, escalate | GitHub Issues, Telegram notifications |

> **For T4 users:** R1 (Strategist) and R2 (Extractor) are the primary agents. Platform agents (R8–R11) run in the background.

## 7.3. Agent Interaction Diagram

```
Schedule / User action
    ↓
R8 Synchronizer (dispatcher)
    ├─→ R1 Strategist (plans, reviews)
    │   └─→ DS-strategy/current/Plan, Day, Report
    ├─→ R2 Extractor (knowledge)
    │   └─→ Pack entities, DS-strategy/inbox/
    ├─→ R9 Templateizer (updates)
    │   └─→ IWE/
    ├─→ R11 Fixer (bot errors)
    │   └─→ GitHub PR, Issues
    ├─→ R10 Statistician (analytics)
    │   └─→ Telegram report, /analytics
    └─→ Telegram notifications
```

**Where to learn more:**
- Role catalog (21 roles R1–R21): [DP.ROLE.001](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/02-domain-entities/DP.ROLE.001-platform-roles.md)
- Architectural rationale: [DP.D.033](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/01-domain-contract/DP.D.033-role-centric-architecture.md)

## 7.4. Role Contract (for developers)

Each role in `roles/` follows a formal contract — a specification of what the role directory must contain. The contract enables auto-discovery: `setup.sh` and `update.sh` automatically find and process roles without hardcoded lists.

**Minimum required files:**
- `role.yaml` — machine-readable Manifest (name, type, installation mode)
- `README.md` — human-readable description
- `install.sh` — installation entry point

**Details and the role.yaml schema:** [roles/ROLE-CONTRACT.md](../../roles/ROLE-CONTRACT.md)

---

← [6. Knowledge: Pack and Extraction](06-knowledge-pack.md) · [Table of Contents](../LEARNING-PATH.md) · [8. Quality and Solution Architecture](08-quality-and-architecture.md) →

