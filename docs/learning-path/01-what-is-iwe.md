# 1. What Is IWE?

> IWE Learning Path, chapter 1 of 11. [Table of contents](../LEARNING-PATH.md)

## 1.1. Definition

The Intellectual Work Environment (IWE) is a personal system for intellectual work and development. An IDE brings an editor, a compiler, and a debugger together in one environment for programmers. IWE brings knowledge, planning, and AI agents together in one environment for thinking.

## 1.1a. Key Principle: An Exoskeleton, Not a Prosthesis

> DP.ARCH.001, principle #21. See DP.IWE.001 §5.1 for details.

IWE strengthens your thinking instead of replacing it. The distinction:

- **Prosthesis:** AI thinks for you → the task is complete, but you do not learn → atrophy
- **Exoskeleton:** You do the thinking and AI supports you → the task is complete and you build competence → growth

Three exoskeleton mechanisms in IWE:

1. **Retrieval, not generation.** AI surfaces your own knowledge (Pack, `memory/`, Digital Twin) when you need it. You do the thinking.
2. **Questions, not answers** (for strategic decisions). The WP Gate requires you to plan before acting. Consultation at T2–T3 asks "What do you think?" when you ask for an answer without first thinking it through.
3. **Fading scaffolding.** Practice sessions provide more help at beginner levels and less at advanced levels. Tiers T0–T4 move from direct answers to thinking together.

**Criterion:** After using IWE, you are more competent, not just in possession of a result.

## 1.2. Anatomy of IWE: Five Architecture Views

Five viewpoints describe IWE as a system (ISO/IEC/IEEE 42010): systems, descriptions, roles, methods, and work products. The FPF A.7 triad organizes these views: **Role → method → work product**.

> **Three ways to classify IWE:** Viewpoints (this section) answer "What lens are we looking through?" The L1–L4 perimeters (§ 2.1) answer "Where does it live?" The T0–T4 and TM/TA/TD tiers (§ 9.1) answer "What level of access does it provide?"

### View 1: Systems (U.System) — What Has a 4D Boundary

These systems have boundaries, inputs, outputs, and owners. You can start, stop, and update them. This table lists the main IWE systems. See § 2.6 for additional systems, including WakaTime.

| System | Type | What it does | Perimeter (§ 2.1) |
|--------|------|--------------|-------------------|
| **Claude Code CLI** (A1) | LLM agent | Main AI agent for coding, analysis, and planning | L4 Personal |
| **Telegram bot** (I1) | Service | Handles notes, programs, the Digital Twin, and notifications | L2 Platform |
| **MCP servers** (I3-I8) | Protocol | Give Claude Code access to Packs, guides, and DS descriptions | L2 Platform |
| **Git + GitHub** | VCS | Provides version control, storage, and CI | L3 Template / L4 |
| **Exocortex** | File system | Stores and delivers descriptions (CLAUDE.md + `memory/`) | L3 Template / L4 |
| **Neon DB** (Digital Twin) | DBMS | Stores Digital Twin events | L2 Platform |

> **Test:** Does it have a 4D boundary, an owner, and inputs and outputs? → System.
>
> **The exocortex** appears in two views. In the systems view, it is a file system with a lifecycle (Open/Close), an owner, and boundaries. In the descriptions view, it is the contents of those files: distinctions, principles, and protocols. These are two views of the same object, not two separate objects (ISO 42010).
>
> **Neon DB** follows the same pattern. In the systems view, it is a running DBMS with a 4D boundary (HD #27: the bot is a client, not the owner). In the work products view, the focus is on the events recorded in the database.

The operating system scheduler launches role performers automatically (see View 3): launchd on macOS or cron on Linux. The scheduler belongs to the operating system, not to IWE. Setup configures it once.

### View 2: Descriptions (U.Description) — Knowledge That Systems Load

These text descriptions enter the AI context and guide its behavior. Systems read them rather than run them.

| Description | Contents | Purpose |
|-------------|----------|---------|
| **Principles** (FPF, SPF, ZP) | Encoded in the exocortex and prompts | Principles for sound reasoning and a fallback chain |
| **Exocortex contents** | `CLAUDE.md` + `MEMORY.md` + `memory/*.md` | Rules, distinctions, SOTA, and navigation |
| **Pack entities** | `PACK-{domain}/pack/**/*.md` | Formalized domain descriptions that serve as the source of truth |
| **Role prompts** | `roles/*/prompts/*.md` | Role configuration for `day-plan`, `week-review`, `session-close`, and other operations |

> **Test:** Can you share it as a file and load it into a system? → Description.

### View 3: Roles (U.RoleAssignment) — Functions Independent of Their Performers

A role describes what to do, not who does it. One role performer (holder) can fill several roles. Different performers, such as Claude, a Bash script, or a person, can fill the same role. See DP.ROLE.001 §3 for details.

| Role | Code | Role performer (holder) | What it does | When |
|------|------|-------------------------|--------------|------|
| **Strategist** | R1 | Claude CLI (scheduled) | Plans, reflects, and prepares for sessions | Every morning and evening, and weekly |
| **Extractor** | R2 | Claude CLI | Extracts descriptions into a Pack | At Close, on request, and every 3 hours |
| **Synchronizer** | R8 | Bash script (scheduled) | Coordinates schedules, sends notifications, and runs an overnight review | On a schedule |
| **Guide** | R13 | Telegram bot | Helps users navigate platform services | When a user asks |
| **User** | — | Person | Makes decisions, creates, and reflects | Always |

> **Test:** Can you describe the function without naming its performer? → Role.
>
> **Role ≠ role performer (HD #5).** Read "Strategist (R1) ← Claude" as: the role is Strategist, and Claude is the holder. A person is not a role. The person fills the User role.
>
> **FPF notation:** `Holder#Role:Context@Window` (A.2). DP.ROLE.001 §3.2 lists all 21 platform roles.

### View 4: Methods (U.MethodDescription) — How a Role Produces a Work Product

Method descriptions specify how to do something. They link roles to work products. They have their own lifecycles, owners, and correctness tests.

| Method | What it describes | Owner role | Work product |
|--------|-------------------|------------|--------------|
| **ORZ Protocol** | Open → Work → Close for each session | All roles | WP context, plans, reports |
| **Capture-to-Pack** | Knowledge extraction at work milestones | R2 Extractor | Pack entities |
| **ArchGate** (EMOGSSB) | Assessment of architecture decisions against seven characteristics | R1 Strategist | Assessment table and decision |
| **Knowledge Extraction** (KE) | Turning raw data into Pack entities | R2 Extractor | Pack entities |
| **Note-Review** | Reviewing notes and routing them to the right repositories | R1 Strategist | Reviewed notes and tasks |

> **Test:** Can you describe how to do it without specifying who does it? → Method.
>
> **Why a separate view?** The A.7 triad (Role → Method → Work) captures a central FPF distinction. Without a methods view, protocols get lost among descriptions. Protocols do more than convey knowledge: they specify **procedures** that link roles to work products.

### View 5: Work Products (U.Work) — What the Work Produces

Work products are observable. You can read them, check them, track their versions, and hand them to someone else without explanation.

| Work product | Where | Who produces it | Purpose |
|--------------|-------|-----------------|---------|
| **Strategy hub** | `DS-strategy/` | R1 Strategist + User | Stores personal documents (plans, strategy, inbox) and supports strategizing sessions |
| **Pack documents** | `PACK-{domain}/` | R2 Extractor + User | Collect formalized domain descriptions in a single source of truth |
| **Project repositories** | `DS-{projects}/` | User + Claude Code | Hold the work that produces code, bots, courses, and content |
| **Digital Twin events** | Neon DB | Bot + LMS + Club | Support personalization and reflection through profile, progress, and self-assessment data |
| **Notes** | `DS-strategy/inbox/` | Bot (from Telegram) | Capture thoughts and observations quickly for the Strategist to review later |
| **Posts and drafts** | `DS-strategy/drafts/`, Knowledge Index | User | Clarify ideas and prepare them for publication |

> **Test:** Can you hand it to someone else without explanation? Does it remain after the work ends? → Work product.

### How the Views Connect

```
         Role ──method──→ Method ──produces──→ Work product
              ↑                                     │
         Roles load                           Capture-to-Pack
         descriptions                         feeds descriptions
              ↑
         Systems perform
         roles

Example chains (role → method → work product):
  R1 Strategist ─── ORZ ──────────────── WeekPlan, DayPlan
  R2 Extractor ──── Capture-to-Pack ──── Pack entities
  R1 Strategist ─── Note-Review ──────── Reviewed notes
  User ──────────── ArchGate ─────────── EMOGSSB table + decision
```

> **Integrity principle:** Remove any view and IWE loses something essential. Without systems, nothing runs. Without descriptions, the assistant is stateless. Without roles, tasks lack clear ownership. Without methods, work is ad hoc. Without work products, there is no result.

## 1.3. User Journey

```
T axis (learner):
T0 No Ory           T1 Getting Started   T2 Learning         T3 Personalization   T4 Creating (IWE)
├── /start in bot   ├── Ory registration  ├── Programs       ├── Digital Twin     ├── setup.sh
├── telegram_id     ├── UUID              ├── Marathon       ├── Profile + goals  ├── Claude Code
├── 30-day trial    ├── 30-day trial      ├── Bot + content  ├── Mentor           ├── Strategist + plans
└── Basic search    └── Assistant         └── Expert         └── Mentor           └── Thinking partner

Independent axes (assigned):
TM1-TM3: Mentor    TA1-TA4: Administrator    TD1: Developer
```

**Key point:** T0–T3 do not require Git. Everything runs through the bot. T4 adds Claude Code, Git, and automated agents. TD1 (Developer) is an independent axis that grants access to source code, deployment, and architecture decisions. Owner = T4 + TA4 + TD1. The transition is gradual. You keep your Digital Twin, profile, and all previous progress.

**Core IWE invariant:** Platform updates (Standard) **never** change user data (Personal). Your plans, knowledge, and strategy belong to you.

---

[Table of contents](../LEARNING-PATH.md) · [2. Architecture: Perimeters and Spaces](02-architecture.md) →

