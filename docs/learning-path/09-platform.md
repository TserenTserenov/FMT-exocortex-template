# 9. Platform: Bot and Tiers

> IWE Learning Path, chapter 9 of 11. [Table of Contents](../LEARNING-PATH.md)

## 9.1. Four-Axis Tier Model

**T axis (learner):**

| Tier | Name | Entry requirement | AI role | Workspace |
|------|------|-------------------|---------|-----------|
| T0 | No Ory | /start in the bot (telegram_id) + 30-day trial | Reference Guide | Bot only (all features during the trial) |
| T1 | Start | Ory registration (UUID) + 30-day trial | Assistant | Bot only (all features during the trial) |
| T2 | Learning | Active subscription | Expert | Bot + content |
| T3 | Personalization | Digital Twin | Mentor | + Digital Twin |
| T4 | Creation (IWE) | setup.sh | Co-Thinker | + Git + Claude Code + Strategist |

> **T0 and T1 are the current tier names.** The old names (T1_NEW, T1_START) are obsolete and no longer in use. T5-T9 are reserved.

**Independent axes (assigned):**

| Axis | Tiers | What it provides | Requires |
|------|-------|------------------|----------|
| TM (mentor) | TM1-TM3 | Homework review dashboard and groups | T2+ |
| TA (administrator) | TA1-TA4 | Stream, finance, and access management | T1+ |
| TD (developer) | TD1 | Source code, deployment, and template management | T2+ |

Each T tier defines a configuration across five dimensions: knowledge, data, AI role, actions, and workspace. The TM, TA, and TD axes are independent: one person has a T tier and may also have a tier on any of these axes. The platform owner has T4 + TA4 + TD1.

## 9.2. Mapping Tiers to IWE Perimeters

| Tier | IWE perimeters | What is available |
|------|----------------|-------------------|
| T0-T3 | L2 (Platform) | Platform services through the bot |
| T4 | L3 → L4 | The template creates a personal IWE instance |
| TD1 | L2 + L3 | Platform and template development |

## 9.3. Telegram Bot

The Telegram bot is the main entry point for T1-T3. At T4 and above, the bot is still useful for quick actions.

**What the bot can do:**

| Capability | Command / action | Tier |
|------------|------------------|------|
| Search the knowledge base | Ask any question | T1+ |
| Access marathons and programs | `/programs` | T2+ |
| Capture Fleeting Notes | `.text` or `.` in a reply | T2+ |
| Access the Digital Twin | `/twin` | T3+ |
| Get personalized answers | Automatic (uses the Digital Twin) | T3+ |
| View the class schedule | `/schedule` | T2+ |

**Exocortex integration:** The bot syncs Fleeting Notes to `DS-strategy/inbox/fleeting-notes.md`. The strategist sees them during Note-Review.

**Where to learn more:**
- DP.ARCH.002 — Platform Tiers

## 9.4. IWE Processes and Scenarios

### Distinction: Process / Service / Scenario

| Term | Meaning | Analogy |
|------|---------|---------|
| **Process** | Logic within one system | Room |
| **Service** | Entry point to a process | Door |
| **Scenario** | A path across systems where ownership changes | Route through several buildings |

### Key Scenarios

**User scenarios:**
- 1.1: Work session (Open → Work → Close)
- 1.2: Weekly strategy session (Week-Review → Session-Prep → Strategy-Session)
- 1.3: Daily cycle (DayPlan → focus → DayClose)

**Platform scenarios:**
- 2.1: Day-Close (collect commits, update plans, and create a backup)
- 2.2: Exocortex backup (memory/ → DS-strategy/)
- 2.3: Ontology sync (Pack → master)
- 2.4: File sync (GitHub → local)
- 2.5: Template sync (author → IWE)
- 2.6: Pack projection (Pack → Downstream)

**Where to learn more:**
- [CLAUDE.md](../../CLAUDE.md) § 3 — how to distinguish processes, services, and scenarios and decide where they belong
- `DS-ecosystem-development/PROCESSES.md` — all scenarios. This file is in the ecosystem governance repository. Deployment creates the repository locally and does not publish it to GitHub.

---

← [8. Quality and Solution Architecture](08-quality-and-architecture.md) · [Table of Contents](../LEARNING-PATH.md) · [10. Growth and Development](10-growth.md) →

