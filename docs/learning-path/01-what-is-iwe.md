# 1. What is IWE

> IWE Learning Path, chapter 1 of 11. [Table of Contents](../LEARNING-PATH.md)

## 1.1. Definition

IWE is a personal system for intellectual work and development. Just as an IDE unifies an editor, compiler, and debugger into a single environment for a developer — IWE unifies knowledge, planning, and AI agents into a single environment for thinking.

## 1.1a. Key Principle: Exoskeleton, Not Prosthetic

> DP.ARCH.001 principle #21. Details: [DP.IWE.001 §5.1](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/02-domain-entities/DP.IWE.001-intelligent-working-environment.md).

IWE amplifies the user's thinking — it does not replace it. The Distinction:

- **Prosthetic:** AI thinks for you → task is done, but you did not learn → Cognitive Atrophy With Daily AI Use
- **Exoskeleton:** you think, AI amplifies → task is done + you became more competent → growth

Three Exoskeleton mechanisms in IWE:

1. **Presenting, not generating.** The AI surfaces your own knowledge (Pack, `memory/`, Digital Twin) at the right moment. You do the thinking.
2. **Questions, not answers** (for strategic decisions). WP Gate requires planning before action. Consultation T2–T3 asks "what do you think?" in response to lazy requests.
3. **Fading scaffolding.** Training: more assistance at early stages, less at advanced ones. Platform Tiers T0→T4: from direct answers to co-thinking.

**Criterion:** after interacting with IWE, the user has become more competent — not merely received a result.

## 1.2. IWE Anatomy: Five Architectural Viewpoints

IWE as a system is examined from five viewpoints (ISO/IEC/IEEE 42010): systems, descriptions, roles, methods, and work products. The central organizing principle is the FPF A.7 triad: **Role → Method → Work Product**.

> **Three IWE classifications:** Viewpoints (this section) answer "through which lens are we looking." Perimeters L1–L4 (§ 2.1) answer "where it lives." Platform Tiers T0–T4 + TM/TA/TD (§ 9.1) answer "what level of access."

### Viewpoint 1: Systems (U.System) — what has 4D boundaries

Systems with boundaries, inputs, outputs, and an owner. Can be started, stopped, and updated. The main IWE systems are listed here; additional systems (WakaTime etc.) are described in § 2.6.

| System | Type | What it does | Perimeter (§ 2.1) |
|--------|------|--------------|-------------------|
| **Claude Code CLI** (A1) | LLM agent | Primary AI executor: code, analysis, planning | L4 Personal |
| **Telegram bot** (I1, @aist_me_bot) | Service | Notes, programs, Digital Twin, notifications | L2 Platform |
| **MCP servers** (I3–I8) | Protocol | Access to Pack, guides, DS descriptions from Claude Code | L2 Platform |
| **Git + GitHub** | VCS | Versioning, storage, CI | L3 Template / L4 |
| **Exocortex** | File system | Storage and delivery of descriptions (CLAUDE.md + `memory/`) | L3 Template / L4 |
| **Neon DB** (Digital Twin) | DBMS | Storage of Digital Twin events | L2 Platform |

> **Test:** Does it have 4D boundaries, an owner, inputs and outputs? → System.
>
> **Exocortex** appears in two viewpoints. Through the Systems lens: a file system with a lifecycle (Open/Close), an owner, and boundaries. Through the Descriptions lens: the content of those files — distinctions, principles, protocols. Not two objects, but two perspectives on one (ISO 42010).
>
> **Neon DB** — likewise. Through the Systems lens: a running DBMS with 4D boundaries (HD #27: the bot is a client, not an owner). Through the Work Products lens: the events recorded in that DBMS.

Roles (Viewpoint 3) are launched automatically through the OS system scheduler: launchd (macOS) or cron (Linux). The scheduler is not part of IWE — it is OS infrastructure. It is set up once during setup.

### Viewpoint 2: Descriptions (U.Description) — knowledge loaded into systems

Text descriptions that are loaded into the AI context and define its behavior. They are not executed — they are read.

| Description | Composition | Purpose |
|-------------|-------------|---------|
| **Principles** (FPF, SPF, ZP) | Encoded in the Exocortex and prompts | Principles of correct thinking, fallback chain |
| **Exocortex content** | `CLAUDE.md` + `MEMORY.md` + `memory/*.md` | Rules, distinctions, SOTA, navigation |
| **Pack entities** | `PACK-{domain}/pack/**/*.md` | Formalized domain descriptions (source of truth) |
| **Role prompts** | `roles/*/prompts/*.md` | Role configuration: day-plan, week-review, session-close, etc. |

> **Test:** Can it be passed as a file and loaded into a system? → Description.

### Viewpoint 3: Roles (U.RoleAssignment) — functions independent of the performer

A Role describes a function (WHAT to do), not the performer (WHO). One Role Performer (holder) can play multiple roles. One role can be played by different performers (Claude, a bash script, a person). Details: [DP.ROLE.001 §3](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/02-domain-entities/DP.ROLE.001-platform-roles.md).

| Role | Code | Role Performer (holder) | What it does | When |
|------|------|------------------------|--------------|------|
| **Strategist** | R1 | Claude CLI (scheduled) | Planning, Reflection, session preparation | Every morning, evening, week |
| **Extractor** | R2 | Claude CLI | Extracting descriptions into Pack | At Close, on demand, every 3 h |
| **Synchronizer** | R8 | bash script (scheduled) | Schedule coordination, notifications, nightly review | On schedule |
| **Guide** | R13 | Telegram bot | User navigation through platform services | When the user reaches out |
| **User** | — | Person | Decision-making, creation, Reflection | Always |

> **Test:** A function described without naming the performer? → Role.
>
> **Role ≠ Role Performer (HD #5).** The notation "Strategist (R1) ← Claude" reads: the role is Strategist, the holder is Claude. "Person" is not a role — it is a performer playing the role "User."
>
> **FPF notation:** `Holder#Role:Context@Window` (A.2). Full catalog: 21 platform roles in DP.ROLE.001 §3.2.

### Viewpoint 4: Methods (U.MethodDescription) — how a role produces a work product

Method descriptions (procedures for "how to do it") that link a role to a work product. They have their own lifecycle, owners, and correctness tests.

| Method | What it describes | Owner role | Work Product |
|--------|-------------------|------------|--------------|
| **IWE Runtime Cycle (ORZ) Protocol** | Open → Work → Close of each Session | All roles | WP context, plans, reports |
| **Capture-to-Pack** | Knowledge extraction at work milestones | R2 Extractor | Pack entities |
| **ArchGate** (EMOGSSB) | Evaluation of architectural decisions by 7 characteristics | R1 Strategist | Evaluation table, decision |
| **Knowledge Extraction (KE)** | Transformation of raw data into Pack entities | R2 Extractor | Pack entities |
| **Note-Review** | Processing notes, routing to the appropriate repositories | R1 Strategist | Processed notes, tasks |

> **Test:** A "how to do it" procedure described independently of the performer? → Method.
>
> **Why a separate viewpoint?** The A.7 triad (Role → Method → Work) is the central Distinction of FPF. Without the Methods viewpoint, protocols get lost in Descriptions — yet they are not merely knowledge; they are **procedures** that link roles to work products.

### Viewpoint 5: Work Products (U.Work) — what is produced

Observable Work Products. Can be read, verified, versioned, and handed off without explanation.

| Work Product | Location | Who produces it | Purpose |
|--------------|----------|-----------------|---------|
| **Strategy hub** | `DS-strategy/` | R1 Strategist + User | Storing personal documents (plans, strategy, inbox) and running Strategizing sessions |
| **Pack documents** | `PACK-{domain}/` | R2 Extractor + User | Accumulating formalized domain descriptions (sole source of truth) |
| **Project repositories** | `DS-{projects}/` | User + Claude Code | Building specific products: code, bots, courses, content |
| **Digital Twin events** | Neon DB | Bot + LMS + Club | Personalization and Reflection: profile, progress, self-assessment |
| **Notes** | `DS-strategy/inbox/` | Bot (from Telegram) | Quick capture of thoughts and observations for later processing by the Strategist |
| **Posts, drafts** | `DS-strategy/drafts/`, Knowledge Index | User | Crystallizing thoughts and publishing |

> **Test:** Can it be handed off without explanation? Does it persist after the work is done? → Work Product.

### How the viewpoints relate

```
         Role ──method──→ Method ──produces──→ Work Product
              ↑                                    │
         Descriptions                        Capture-to-Pack
         loaded into roles                   back into Descriptions
              ↑
         Systems
         execute roles

Example chains (Role → Method → Work Product):
  R1 Strategist ──── ORZ ──────────────── WeekPlan, DayPlan
  R2 Extractor ───── Capture-to-Pack ──── Pack entities
  R1 Strategist ──── Note-Review ──────── Processed notes
  User ──────────── ArchGate ──────────── EMOGSSB table + decision
```

> **Integrity principle:** Remove any viewpoint and IWE degrades. No systems → no execution. No descriptions → stateless assistant. No roles → task chaos. No methods → ad hoc work. No work products → no result.

## 1.3. User Path

```
T axis (learner):
T0 No Ory           T1 Start            T2 Learning         T3 Personalization   T4 Creation (IWE)
├── /start in bot   ├── Ory registration ├── Programs         ├── Digital Twin      ├── setup.sh
├── telegram_id     ├── UUID             ├── Marathon         ├── Profile + goals   ├── Claude Code
├── 30-day trial    ├── 30-day trial     ├── Bot + content    ├── Mentor            ├── Strategist + plans
└── Basic search    └── Assistant        └── Expert           └── Mentor            └── Co-thinker

Orthogonal axes (assigned):
TM1–TM3: Mentor    TA1–TA4: Administrator    TD1: Developer
```

**Key point:** T0–T3 operate without Git — everything goes through the bot. T4 adds Claude Code, Git, and automated agents. TD1 (Developer) is an orthogonal axis: access to source code, deployment, and architectural decisions. Owner = T4 + TA4 + TD1. The transition is gradual — everything accumulated earlier (Digital Twin, profile, progress) is preserved.

**Central IWE invariant:** Platform updates (Standard) **never** affect user data (Personal). Your plans, knowledge, and strategy belong to you.

---

[Table of Contents](../LEARNING-PATH.md) · [2. Architecture: perimeters and spaces](02-architecture.md) →
