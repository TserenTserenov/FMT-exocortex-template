# 9. Platform: Bot and Tiers

> IWE learning path, chapter 9 of 11. [Table of Contents](../LEARNING-PATH.md)

## 9.1. Four-Axis Tier Model

**T axis (learner):**

| Tier | Name | Entry | AI Role | Workspace |
|------|------|-------|---------|-----------|
| T0 | No Ory | /start in the bot (telegram_id) + 30-day trial | Reference | Bot only (trial: all features) |
| T1 | Start | Registration in Ory (UUID) + 30-day trial | Assistant | Bot only (trial: all features) |
| T2 | Learning | BR subscription (system-school.ru) | Expert | Bot + content |
| T3 | Personalization | Digital Twin | Mentor | + Digital Twin |
| T4 | Creation (IWE) | setup.sh | Co-thinker | + Git + Claude Code + Strategist |

> **T0/T1 — current nomenclature.** Old names (T1_NEW, T1_START) are obsolete and no longer used. T5–T9 are reserved.

**Orthogonal axes (assigned):**

| Axis | Tiers | What it provides | Requires |
|------|-------|-----------------|----------|
| TM (mentor) | TM1–TM3 | Homework review panel, groups | T2+ |
| TA (administrator) | TA1–TA4 | Stream management, finances, access control | T1+ |
| TD (developer) | TD1 | Source code, deployment, template management | T2+ |

Each T tier is a configuration of five dimensions: knowledge, data, AI role, actions, and workspace. The TM/TA/TD axes are orthogonal: one person = T + TM? + TA? + TD?. Platform owner = T4 + TA4 + TD1.

## 9.2. Tier-to-Perimeter Mapping

| Tier | Perimeters | What is available |
|------|-----------|------------------|
| T0–T3 | L2 (Platform) | Platform services via bot |
| T4 | L3 → L4 | Template instantiated as Personal IWE |
| TD1 | L2 + L3 | Platform and template development |

## 9.3. Bot (@aist_me_bot)

The Telegram bot is the primary entry point for T1–T3. For T4+, the bot remains useful for quick actions.

**Bot capabilities:**

| Capability | Command / action | Tier |
|-----------|-----------------|------|
| Knowledge base search | Any question | T1+ |
| Marathons and programs | `/programs` | T2+ |
| Notes (fleeting notes) | `.text` or `.` + reply | T2+ |
| Digital Twin | `/twin` | T3+ |
| Personalized responses | Auto (from Twin) | T3+ |
| Class schedule | `/schedule` | T2+ |

**Exocortex sync:** The bot synchronizes fleeting notes → `DS-strategy/inbox/fleeting-notes.md`. The Strategist sees them during Note Review.

**Where to learn more:**
- [DP.ARCH.002](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/02-domain-entities/DP.ARCH.002-service-tiers.md) — service tiers

## 9.4. IWE Processes and Scenarios

### Distinction: Process / Service / Scenario

| Term | What it is | Analogy |
|------|-----------|---------|
| **Process** | Logic within a single system | Room |
| **Service** | Entry point into a process | Door |
| **Scenario** | Cross-system path (ownership changes) | Path through buildings |

### Key Scenarios

**User-facing:**
- 1.1: Work Session (Open → Work → Close)
- 1.2: Weekly Strategy Session (Week-Review → Session-Prep → Strategy-Session)
- 1.3: Daily Cycle (DayPlan → focus → DayClose)

**Platform:**
- 2.1: Day-Close (commit collection, plan updates, backup)
- 2.2: Exocortex backup (memory/ → DS-strategy/)
- 2.3: Ontology sync (Pack → master)
- 2.4: File sync (GitHub → local)
- 2.5: Template sync (author → IWE)
- 2.6: Pack projection (Pack → Downstream)

**Where to learn more:**
- [CLAUDE.md](../../CLAUDE.md) § 3 — distinction and placement
- `DS-ecosystem-development/PROCESSES.md` — all scenarios (ecosystem governance repository, created locally during deployment, not published to GitHub)

---

← [8. Quality and Solution Architecture](08-quality-and-architecture.md) · [Table of Contents](../LEARNING-PATH.md) · [10. Growth and Development](10-growth.md) →

