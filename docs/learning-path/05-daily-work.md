# 5. Daily Work

> IWE Learning Path, chapter 5 of 11. [Table of Contents](../LEARNING-PATH.md)

## 5.1. ORZ Fractal: Day and Session (two scales of four)

ORZ (Opening → Work → Closing) is a **fractal pattern** that operates at four scales: session, day, week, and month. A day consists of sessions; each session is a complete ORZ cycle inside the daily cycle. Weeks and months are closed with the Week Close and Month Close protocols.

```
Day
├── Day Open   — morning ritual: yesterday → plan → development → world
│   ├── Session 1: Open → Work → Close
│   ├── Session 2: Open → Work → Close
│   └── ...
└── Day Close  — evening ritual: results → praise → setup for tomorrow

Session
├── Session Open  — WP Gate → Alignment Ritual
├── Session Work  — Capture-to-Pack + milestone checks
└── Session Close — KE → statuses → backup → report
```

**Skipping Open** = unplanned work. **Skipping Close** = unrecorded result.

| Scale | Phase | Trigger | Role |
|-------|-------|---------|------|
| **Day** | Opening | "open the day" | R1 Strategist |
| **Day** | Work | Between Day Open and Day Close | R1 + R6 |
| **Day** | Closing | "close the day" / "day results" | R1 Strategist |
| **Session** | Opening | Any assignment (no exceptions) | R6 Encoder |
| **Session** | Work | After Opening completes | R6 Encoder |
| **Session** | Closing | "closing" / "done" / "close it" | R6 Encoder |

> **Distinction: Day ≠ Session.** Day Open/Close are standalone ritual sessions (trigger only, no assignment). Session Open/Close always occur in the context of specific work.

### Day Open (morning ritual)

The Strategist (R1) performs 7 steps:

1. **Yesterday** — commits from yesterday across all repos → 1–3 key results
2. **Today's plan** — full carry-over from Day Close + 2–4 focus Work Products from WeekPlan (≥1 h). **Slot 1 = development** (required)
3. **Development** — current guide, where you stopped, active drafts
4. **Strategizing** — if today is `strategy_day` (from `day-rhythm-config.yaml`) → **do not create DayPlan** (the day plan is already in WeekPlan → "Plan for Monday" section). Show WeekPlan, skip step 7
4b. **Pomodoros** — show current settings (work / break / long break), offer to adjust
5. **IWE overnight** — automation logs (sync-agent, reindex) — did they complete?
6. **World** — digest on configured topics (RSS / WebSearch)
7. **Record** — create or update `DayPlan YYYY-MM-DD.md` in `DS-strategy/current/`. **Skipped on strategy_day** (step 4)

**Output:** DayPlan (on regular days) or WeekPlan (on strategy_day) — a handoff artifact from the Strategist to the person.

### Day Close (evening ritual)

The Strategist (R1) assembles the day's results:

1. **Overview** — table "Work Product × status" (done / partial / not started)
2. **What I learned** — captures in Pack, distinctions, insights, guide
3. **Praise** — what went well, what was difficult
4. **Nothing missed?** — uncommitted changes, branch sync, promises
5. **Setup for tomorrow** — where to start, what context to prepare (Agent→Agent handoff)
6. **Record** — append "Day Results" to DayPlan, update statuses in WeekPlan + MEMORY.md

### Day Work (day rules)

| # | Rule | Meaning |
|---|------|---------|
| 1 | Slot 1 = development | Do not move to routine work until this slot is complete |
| 2 | Sessions = ORZ | Every session is a full Open → Work → Close cycle |
| 3 | Pomodoros | 25/5, long break after 4 cycles |
| 4 | Reminder | Session > 50 min without a break → reminder |
| 5 | Plan check | Between sessions: "Am I still on the day plan?" |

## 5.1b. Session Open: WP Gate + Ritual

### WP Gate (blocking)

**First action for ANY assignment:** check whether the task is in the plan.

1. Read MEMORY.md → "Current Week Work Products" section
2. Match found → proceed + **DayPlan Gate:** if the Work Product is not in today's DayPlan → add a line
3. No match → STOP → record the Work Product in 4 places (MEMORY.md, WP-REGISTRY, WeekPlan, WP context file) → only then begin

**No changes — no Ritual:** questions, research, and checks proceed without a Ritual or entry mark regardless of duration. Before the first change to a Work Product the procedure above applies, including minor edits. In an emergency, open the entry mark before the fix and run the Ritual after the work.

### Alignment Ritual

Before work, Claude announces:

> **User role:** [one of 4 roles]
> **Claude role:** [from catalog]
> **Work:** [what]
> **Work Product:** [artifact]
> **Verification class:** [trivial / closed-loop / open-loop / problem-framing]
> **Method:** [how]
> **Estimate:** ~X h
> **Model:** [current] — recommend [model] ([reason])

**4 user roles** (Tseren in his own IWE):
1. Platform developer → Pack, DS-ecosystem, FMT
2. Platform user → bot, LMS, courses
3. Own-IWE developer → exocortex, CLAUDE.md, protocols (ABOVE the system)
4. Own-IWE user → plans, reviews, posts, captures (INSIDE the system)

**Verification class** (determines the working mode):

| Class | Check | Mode | Model recommendation |
|-------|-------|------|---------------------|
| **trivial** | Not needed (result is obvious) | Agent operates autonomously, no captures | Haiku |
| **closed-loop** | Cheap, automated (tests) | Agent operates autonomously | Sonnet |
| **open-loop** | Expensive, deferred | Collaborative, captures required | Opus |
| **problem-framing** | Unknown | Exoskeleton mode: questions > answers | Opus |

> **Model switching — two scenarios:**
> - **Entire session on a different model:** If at opening Claude determines that the task is trivial/closed-loop and the current model is excessive, it will say: *"This task is trivial; I recommend switching to Haiku via `/model`. I cannot switch automatically."* The user switches manually → the entire session runs on the cheaper model.
> - **A single task inside a session:** A trivial task appears mid-session → Claude delegates to a sub-agent on the cheaper model. The session is not interrupted. Delegation is downward only: Opus→Sonnet/Haiku, Sonnet→Haiku. Switching upward requires `/model`.

**Exoskeleton mode** (problem-framing only): Claude does NOT propose a solution immediately. First it asks 3 clarifying questions (What? Why? Constraints?) → receives answers → offers 2–3 approach options with trade-offs → user chooses → work begins.

**Session registration:** after the ritual → add a line to `<governance-repo>/inbox/open-sessions.log`.

## 5.1c. Session Close: full checklist

- [ ] Pull → `cd DS-strategy && git pull --rebase`
- [ ] Knowledge Extraction (R2): collect captures → Extraction Report → approval
- [ ] Update MEMORY.md (Work Product statuses)
- [ ] Update WP-REGISTRY.md (statuses + new Work Products)
- [ ] Git commit + push
- [ ] Update WeekPlan (Work Product statuses)
- [ ] Update DayPlan (statuses of ALL lines: Work Products + ad-hoc)
- [ ] Backup: memory/ + CLAUDE.md → DS-strategy/exocortex/
- [ ] WP Context File: update (in_progress) or archive (done → archive/wp-contexts/)
- [ ] Selective Reindex: Pack changed? → `selective-reindex.sh`
- [ ] Repo CLAUDE.md: feat commits → new rules?
- [ ] Draft-list: Pack enriched → suggest a draft?
- [ ] Template CHANGELOG: commits to IWE? → update
- [ ] Session log: remove line from open-sessions.log
- [ ] Close report: what was done, what remains

### Exit Protocol (for all roles)

| # | Step | Why |
|---|------|-----|
| 1 | **Artifact** | Without an artifact, the work does not exist |
| 2 | **Status** | Without a status, progress is invisible |
| 3 | **Notification** | Without a notification, the chain breaks |

**Where to study:**
- [CLAUDE.md](../../CLAUDE.md) § 2 — slim rules and triggers
- [memory/protocol-open.md](../../memory/protocol-open.md) — Day Open algorithm + Session Open (full algorithms)
- [.claude/skills/day-open/SKILL.md](../../.claude/skills/day-open/SKILL.md) — DayPlan, WeekPlan, compact dashboard templates (lazy loading)
- [memory/protocol-work.md](../../memory/protocol-work.md) — Day Work + Session Work
- [memory/protocol-close.md](../../memory/protocol-close.md) — Day Close + Session Close (full algorithms)

## 5.2. Three-layer Memory

| Layer | File | Contents | Limit | When read |
|-------|------|----------|-------|-----------|
| 1 | `MEMORY.md` | Week tasks, lessons, navigation | within token budget; pointers to existing files are never removed (issue #1555) | Every session (auto) |
| 2 | `CLAUDE.md` | Slim core: blocking rules + navigation | ~90 lines | At startup (auto) |
| 3 | `memory/*.md` | Protocols, distinctions, SOTA, roles, checklists | within token budget (HOT/WARM/COLD) | On triggers from CLAUDE.md |
| 4 | `.claude/skills/` | Templates, rituals (lazy loading) | On demand | Only on `/skill` command |

**memory/ files:**

| File | Topic | When to read |
|------|-------|-------------|
| `protocol-open.md` | Opening protocol | Every session (auto) |
| `protocol-work.md` | Work protocol | After opening |
| `protocol-close.md` | Closing protocol | At close |
| `navigation.md` | Repo navigation | Finding files |
| `hard-distinctions.md` | 30+ distinctions | When terminology is unclear |
| `fpf-reference.md` | FPF navigation | When creating or reviewing a Pack |
| `sota-reference.md` | SOTA practices | For architectural decisions |
| `checklists.md` | Quality checklists | Before responding or modifying |
| `repo-type-rules.md` | Rules by repo type | When working with a specific type |
| `roles.md` | Role catalog (AI + human) | During the session-opening ritual |

> **`roles.md` is a living file.** The template ships with platform roles (R1–R21). Add your own roles in the "User Roles" section (R100+). This lets Claude select the correct behavior for each task — looking it up in a table rather than guessing.

**Policy:** Reference files ≤ 100 lines, protocols ≤ 150, registries ≤ 200 + cleanup at Close. The overall budget is measured in tokens (HOT/WARM/COLD, `memory/memory-lifecycle-spec.md`), not in number of files. Cross-system content → memory/. System-specific content → `<repo>/CLAUDE.md`.

## 5.3. Capture-to-Pack: Knowledge Capture

At every milestone (subtask complete, pattern found, decision made) ask: **is there knowledge worth recording? Is there a seed for a post?**

| Knowledge type | Where | When | Who writes |
|----------------|-------|------|-----------|
| Rule for all repos (1–3 lines) | `~/IWE/CLAUDE.md` | Immediately | Claude |
| Rule for one repo | `<repo>/CLAUDE.md` | Immediately | Claude |
| Domain (architecture, patterns) | Corresponding Pack | At Close | R2 Extractor → Pack |
| Distinction, method, FM, WP | Corresponding Pack | At Close | R2 Extractor → Pack |
| Implementation (protocols, processes, configs) | DS docs/, PROCESSES.md, protocol-*.md | Immediately / Close | Claude / R2 |
| Post seed | `DS-strategy/drafts/draft-list.md` + `drafts/` | At Close | Claude |
| Major lesson | `memory/<topic>.md` | Immediately | Claude |

> **Dual KE routing (HD #29):** Pack knowledge ≠ implementation decision. The Extractor (R2) at Close proposes recording knowledge in two places: domain → Pack, implementation → DS docs/. One pipeline, two outputs.

**Announcement format:** *"Capture: [what] → [where]"*

## 5.4. CLAUDE.md: structure and configuration

The system uses two levels of CLAUDE.md:

| Level | File | Scope | Who updates |
|-------|------|-------|------------|
| **Root** | `~/IWE/CLAUDE.md` | All repos in the workspace | Platform (update.sh) + you (lessons) |
| **Repo** | `<repo>/CLAUDE.md` | This repo only | You (repo-specific rules) |

**When to use which:**
- Rule applies to all projects → root CLAUDE.md
- Rule is specific to one repo → `<repo>/CLAUDE.md`
- Example: "Always pull before commit in DS-strategy" → root. "Commit format in DS-aist-bot: feat/fix/chore" → repo-level.

**When you create a new DS-* repo**, add a CLAUDE.md to it containing:
- Repo type (downstream/instrument)
- Related Packs (source of knowledge)
- Specific rules (commit format, tests, deploy)

## 5.5. Strategist: automated planning

The Strategist is role R1, executed by Claude Code on a schedule (launchd on macOS, cron on Linux) or on a trigger:

| Scenario | When | What it does | Output |
|----------|------|-------------|--------|
| **Day Open** | Morning (trigger "open the day") | 7 steps: yesterday → plan → development → pomodoros → IWE overnight → world → record | DayPlan |
| **Day Close** | Evening (trigger "close the day") | Results → what I learned → praise → setup for tomorrow | Updated DayPlan |
| **Session-Prep** | Monday morning (auto) | Analysis of last week + MAPSTRATEGIC | Draft WeekPlan |
| **Strategy-Session** | After session-prep | Interactive plan discussion | Approved WeekPlan |
| **Week-Review** | Sunday evening (auto) | WakaTime metrics, achievements, lessons | "Results W{N}" section in WeekPlan |
| **Note-Review** | As needed | Processing fleeting notes and captures | Routing to Pack/inbox |
| **Add-WP** | On new task | Adding Work Product to plan (4 places) | Updated WeekPlan + WP file |

**DS-strategy — the strategic hub:**

| Folder | Contents |
|--------|----------|
| `current/` | Current WeekPlan, DayPlan |
| `inbox/WP-*.md` | Task contexts (live work history) |
| `docs/Strategy.md` | Your overall strategy |
| `docs/Dissatisfactions.md` | Dissatisfactions (change triggers) |
| `drafts/` | Personal drafts + draft-list.md (index, ≤7 days TTL) |
| `archive/` | Completed plans |
| `exocortex/` | Backup memory/ + CLAUDE.md |

**Single-source pattern:** DS-strategy (hub) is the sole registry (`WP-REGISTRY.md` + `inbox/WP-*.md`), aggregated via `scripts/active-wp-sweep.sh`. The Hub-and-spoke pattern with WORKPLAN.md was retired by WP-283 F-H (May 2026).

### Configuring the strategizing day

By default, the strategizing session runs on **Sunday** (`strategy_day: sunday` in `memory/day-rhythm-config.yaml`). You can choose any day of the week:

```yaml
# memory/day-rhythm-config.yaml
day_open:
  strategy_day: saturday   # sunday..sunday — your strategizing day
```

On that day:
- `strategist.sh` runs `session-prep` instead of `day-plan`
- `scheduler.sh` runs `week-review`
- **Day Open does not create a DayPlan** — the day plan is already embedded in WeekPlan ("Plan for [day]" section)
- All three components read `strategy_day` from the config — no hardcoding

### Activation Gate: how pending Work Products enter the plan

Every Work Product in ⏳ pending status has an **activation condition** — the answer to "under what condition does this Work Product enter the WeekPlan?"

| Condition type | Example | How it is checked |
|----------------|---------|------------------|
| **date** | `W15`, `after Apr 1` | Strategist at Session-Prep: `date ≤ current week?` |
| **dep** | `dep: WP-73` | At dependency Close: `WP-73 = done → alert` |
| **on-demand** | `when budget is available` | Manually during strategizing only |

**Dormant Review:** `on-demand` Work Products older than 3 weeks → automatically placed on the strategizing agenda. Question: "Archive (📦) or assign a concrete condition?" This prevents accumulation of "dead" Work Products.

Conditions are stored in the Work Product context file (`inbox/WP-NNN/WP-NNN.md`, `activation:` field in frontmatter — e.g., `activation: on-demand` or `activation: dep:WP-73`). WP-REGISTRY is an index only (number / priority / name / status / repo / budget); details of a specific Work Product, including its activation condition, live in its context file (issue #263).

**Where to study:**
- [roles/strategist/prompts/](../../roles/strategist/prompts/) — 9 prompts, one for each scenario

## 5.6. Creative Pipeline: from note to post

> Formalization: [PD.FORM.005 Creative Pipeline](https://github.com/MimEcoSys/PACK-personal/blob/main/pack/personal-development/02-domain-entities/formalizations/PD.FORM.005-creative-pipeline.md)

The Creative Pipeline is a closed process for turning thoughts into published texts and formalized knowledge. The key invariant: **nothing accumulates** — every artifact must advance or be closed within its TTL.

### 4 artifact stages

```
Note (≤7d) → Draft (≤7d) → Seed (≤14d) → Post
fleeting-notes   DS-strategy/      Knowledge Index      Published
inbox/           drafts/            status: draft         status: published
```

| Stage | Where stored | TTL | Visibility |
|-------|-------------|-----|-----------|
| **Note** | `DS-strategy/inbox/fleeting-notes.md` | ≤7 days | Private |
| **Draft** | `DS-strategy/drafts/*.md` | ≤7 days | Private |
| **Seed** | `DS-Knowledge-Index/docs/` (status: draft) | ≤14 days | Public |
| **Post** | `DS-Knowledge-Index/docs/` (status: published) | — | Public |

### 7 note directions

Note-Review classifies each note into one direction. A draft is only a recommendation; it is created after agreement.

| # | Category | Criterion | Where |
|---|----------|----------|-------|
| 1 | **DEP** | Dissatisfaction, discomfort, "I want to change" | `Dissatisfactions.md` |
| 2 | **Task** | Concrete action, "do tomorrow" | WeekPlan / DayPlan |
| 3 | **Knowledge** | Pattern, distinction, method, rule, insight | `captures.md` → Pack |
| 4 | **Draft** | Post seed, reflection with concepts | Recommendation → `drafts/` (after agreement) |
| 5 | **Idea** 🔄 | Reflection, no concrete action | Stays in notes (revisit during strategizing) |
| 6 | **Personal data** | Contact, account, token, credentials | `personal/*.md` |
| 7 | **Noise** | Test, duplicate, already done, link without context | Marked `✅suggested (noise)`; you strike through → then archive |

### Two key distinctions

1. **Draft ≠ Seed.** A Draft is personal text (`DS-strategy/drafts/`); it may be raw. A Seed is public text (`DS-Knowledge-Index/`, status: draft) and must be coherent. *Test:* can you show it to someone else? No → Draft.

2. **Seed ≠ Post.** A Seed is published but not promoted. A Post is actively promoted. *Test:* ready to attract attention? No → Seed.

### Anti-accumulation: TTL and guards

Every artifact MUST move to one of the directions within its TTL. When drafts accumulate, guards fire:

| Threshold | Response | Action |
|-----------|---------|--------|
| ≤5 drafts | Normal | Work by priority |
| 6–10 drafts | **Warning** | Prioritize or close extras down to ≤5 |
| >10 drafts | **Blocked** | Cannot add new ones. First advance or close down to ≤5 |

Guards are checked at every Note-Review and when creating a new draft.

### Closed loop: Pack ↔ Content

The pipeline does not run linearly — it operates as a **closed loop**:

1. **Post feedback** — reader reactions → new notes → new cycle.
2. **Pack → Content** — when the Extractor adds ≥3 entities on one topic to a Pack → a draft post is automatically suggested (popularizing formalized knowledge).

### Pipeline health check (at every strategizing session)

1. Inflow ≈ outflow? (N notes created → ~N sorted)
2. No TTL violations? (notes >7 d? drafts >7 d? seeds >14 d?)
3. Guard not violated? (drafts ≤5?)
4. Pack → post? (were there captures → was a draft suggested?)

If ≥2 answers are "no" → pipeline is stalled → raise as a question during strategizing.

### IWE materialization

| Component | File |
|-----------|------|
| Draft index | `DS-strategy/drafts/draft-list.md` |
| Drafts | `DS-strategy/drafts/*.md` |
| Sorting protocol | `roles/strategist/prompts/note-review.md` (category #4) |
| Close protocol | `memory/protocol-close.md` (step 9: draft-list) |

---

← [4. Repositories and Projects](04-repositories.md) · [Table of Contents](../LEARNING-PATH.md) · [6. Knowledge: Pack and Extraction](06-knowledge-pack.md) →

