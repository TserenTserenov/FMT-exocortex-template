# 5. Everyday Work

> IWE Learning Path, chapter 5 of 11. [Table of Contents](../LEARNING-PATH.md)

## 5.1. The ORZ Fractal: Day and Session (Two of Four Scales)

ORZ (Opening → Work → Closing) is a **fractal pattern** that operates at four scales: session, day, week, and month. A day consists of sessions. Each session runs a full ORZ cycle within the daily cycle. The Week Close and Month Close protocols close the week and month.

```
Day
├── Day Open   — morning ritual: yesterday → plan → self-development → world
│   ├── Session 1: Open → Work → Close
│   ├── Session 2: Open → Work → Close
│   └── ...
└── Day Close  — evening ritual: results → praise → preparation for tomorrow

Session
├── Session Open  — WP Gate → Alignment Ritual
├── Session Work  — Capture-to-Pack + work milestone checks
└── Session Close — KE → statuses → backup → report
```

**Skip Open** = unplanned work. **Skip Close** = unrecorded results.

| Scale | Phase | Trigger | Role |
|-------|-------|---------|------|
| **Day** | Opening | “open the day” | R1 Strategist |
| **Day** | Work | Between Day Open and Day Close | R1 + R6 |
| **Day** | Closing | “I am closing the day” / “daily results” | R1 Strategist |
| **Session** | Opening | Any task (no exceptions) | R6 Coder |
| **Session** | Work | After completing Opening | R6 Coder |
| **Session** | Closing | “I am closing” / “that is all” / “close it” | R6 Coder |

> **Distinction: Day ≠ Session.** Day Open and Day Close are standalone ritual sessions. They need only a trigger, not a task. Session Open and Session Close always relate to a specific piece of work.

### Day Open (Morning Ritual)

The Strategist (R1) follows seven steps:

1. **Yesterday** — Review yesterday's commits across all repositories and identify 1–3 key results.
2. **Today's plan** — Include all carry-over from Day Close and select 2–4 priority Work Products from WeekPlan (≥1h). **Slot 1 = self-development** (mandatory).
3. **Self-development** — Show the current guide, where you left off, and any active drafts.
4. **Strategizing** — If today is `strategy_day` (from `day-rhythm-config.yaml`), **do not create a DayPlan**. The daily plan is already in the “Monday Plan” section of WeekPlan. Show WeekPlan and skip step 7.
4b. **Pomodoro cycles** — Show the current work, break, and long break settings. Offer to adjust them.
5. **IWE overnight** — Check the automation logs. Did sync-agent and reindex run?
6. **World** — Show a digest for the configured topics (RSS / WebSearch).
7. **Record** — Create or update `DayPlan YYYY-MM-DD.md` in DS-strategy/current/. **Skip this step on `strategy_day`** (step 4).

**Product:** DayPlan on ordinary days or WeekPlan on `strategy_day`. This is the handoff Artifact from the Strategist to the person.

### Day Close (Evening Ritual)

The Strategist (R1) gathers the day's results:

1. **Review** — Show a “Work Product × status” table (done / partial / not started).
2. **What you learned** — Review captures in Pack, Distinctions, insights, and progress through the guide.
3. **Praise** — Note what went well and what was difficult.
4. **Anything forgotten?** — Check for uncommitted changes, branches that need syncing, and outstanding promises.
5. **Prepare for tomorrow** — State where to start and what Context to prepare (Agent→Agent handoff).
6. **Record** — Add “Daily Results” to DayPlan and update statuses in WeekPlan and MEMORY.md.

### Day Work (Daily Rules)

| # | Rule | What it means |
|---|------|---------------|
| 1 | Slot 1 = self-development | Complete this slot before moving on to routine work. |
| 2 | Sessions = ORZ | Every session runs the full Open → Work → Close cycle. |
| 3 | Pomodoro cycles | Work for 25 minutes, then take a 5-minute break. Take a long break after 4 cycles. |
| 4 | Reminder | If a session runs for more than 50 minutes without a break, show a reminder. |
| 5 | Plan check | Between sessions, ask: “Am I still following today's plan?” |

## 5.1b. Session Open: WP Gate + Alignment Ritual

### WP Gate (Blocking)

**First action for ANY task:** Check whether the task is in the plan.

1. Read the “This Week's Work Products” section in MEMORY.md.
2. If there is a match, proceed. Apply the **DayPlan Gate**: if the Work Product is missing from today's DayPlan, add a row.
3. If there is no match, STOP. Record the Work Product in four places (MEMORY.md, WP-REGISTRY, WeekPlan, and the WP context file). Only then start work.

**No changes, no Alignment Ritual:** Questions, research, and checks do not require the Alignment Ritual or a session log entry, regardless of duration. Follow the steps above before making the first change to a Work Product, even for a quick edit. In an emergency, open the session log entry before editing and run the Alignment Ritual after the work.

### Alignment Ritual

Before starting work, Claude announces:

> **User Role:** [one of the four Roles]
> **Claude Role:** [from the catalog]
> **Work:** [what]
> **Work Product:** [Artifact]
> **Verification Class:** [trivial / closed-loop / open-loop / problem-framing]
> **Method:** [how]
> **Estimate:** ~Xh
> **Model:** [current model] — I recommend [model] ([reason])

**Four User Roles** (using the template author's own IWE as an example):
1. Platform Developer → Pack, DS-ecosystem, FMT
2. Platform User → bot, LMS, courses
3. Developer of Your Own IWE → exocortex, CLAUDE.md, protocols (working ON the System)
4. User of Your Own IWE → plans, Reviews, posts, captures (working IN the System)

**Verification Class** (determines the work mode):

| Class | Check | Mode | Recommended model |
|-------|-------|------|-------------------|
| **trivial** | None needed (the result is obvious) | Agent works autonomously without captures | Haiku |
| **closed-loop** | Low cost and automated (tests) | Agent works autonomously | Sonnet |
| **open-loop** | Costly and deferred | Work together; captures are mandatory | Opus |
| **problem-framing** | Unknown | Exoskeleton Mode: questions > answers | Opus |

> **Model switching has two scenarios:**
> - **The entire session on a different model:** If Claude determines during Opening that the task is trivial or closed-loop and does not need the current model, it says: *“This task is trivial. I recommend switching to Haiku with `/model`. I cannot switch models automatically.”* The user switches models, and the entire session runs on the cheaper model.
> - **A single task within a session:** If a trivial task comes up mid-session, Claude delegates it to a sub-agent on a cheaper model. The session continues uninterrupted. Delegation only goes down: Opus→Sonnet/Haiku, Sonnet→Haiku. To switch up, use `/model`.

**Exoskeleton Mode** (problem-framing only): Claude does NOT propose a solution immediately. It first asks three clarifying questions: What? Why? What Constraints apply? After the user answers, Claude offers 2–3 approaches with trade-offs. The user chooses an approach, and work begins.

**Session registration:** After alignment, add a line to `<governance-repo>/inbox/open-sessions.log`.

## 5.1c. Session Close: Full Checklist

- [ ] Pull → `cd DS-strategy && git pull --rebase`
- [ ] Knowledge Extraction (R2): gather captures → Extraction Report → approval
- [ ] Update MEMORY.md (Work Product statuses)
- [ ] Update WP-REGISTRY.md (statuses and new Work Products)
- [ ] Git commit + push
- [ ] Update WeekPlan (Work Product statuses)
- [ ] Update DayPlan (statuses for ALL rows: Work Products and ad hoc tasks)
- [ ] Backup: memory/ + CLAUDE.md → DS-strategy/exocortex/
- [ ] WP Context File: update (in_progress) or archive (done → archive/wp-contexts/)
- [ ] Selective Reindex: if any Packs changed, run `selective-reindex.sh`
- [ ] Repository CLAUDE.md: do any feat commits call for new rules?
- [ ] Draft-list: do the new Pack entries suggest a Draft?
- [ ] Template CHANGELOG: update it if there are commits in IWE
- [ ] Session log: remove the line from open-sessions.log
- [ ] Close Report: state what is done and what remains

### Exit Protocol (for All Roles)

| # | Step | Why it matters |
|---|------|----------------|
| 1 | **Artifact** | Without an Artifact, the work does not exist. |
| 2 | **Status** | Without a status, Progress is invisible. |
| 3 | **Notification** | Without a notification, the chain breaks. |

**Where to learn more:**
- [CLAUDE.md](../../CLAUDE.md) § 2 — compact rules and triggers
- [memory/protocol-open.md](../../memory/protocol-open.md) — full Day Open and Session Open procedures
- [.claude/skills/day-open/SKILL.md](../../.claude/skills/day-open/SKILL.md) — DayPlan, WeekPlan, and compact dashboard Templates (lazy loading)
- [memory/protocol-work.md](../../memory/protocol-work.md) — Day Work and Session Work
- [memory/protocol-close.md](../../memory/protocol-close.md) — full Day Close and Session Close procedures

## 5.2. Three-Layer Memory

| Layer | File | Contents | Limit | When to read |
|-------|------|----------|-------|--------------|
| 1 | `MEMORY.md` | Weekly tasks, lessons, and navigation | Token budget; keep pointers to existing files (issue #1555) | Every session (automatic) |
| 2 | `CLAUDE.md` | Compact core: Blocking rules and navigation | ~90 lines | At startup (automatic) |
| 3 | `memory/*.md` | Protocols, Distinctions, SOTA, Roles, and checklists | Token budget (HOT/WARM/COLD) | As directed by triggers in CLAUDE.md |
| 4 | `.claude/skills/` | Templates and rituals (lazy loading) | On demand | Only through `/skill` |

**Files in memory/:**

| File | Topic | When to read |
|------|-------|--------------|
| `protocol-open.md` | Opening Protocol | Every session (automatic) |
| `protocol-work.md` | Work Protocol | After Opening |
| `protocol-close.md` | Closing Protocol | At the end of the session |
| `navigation.md` | Repository navigation | When looking for files |
| `hard-distinctions.md` | 30+ Distinctions | When terms are unclear |
| `fpf-reference.md` | FPF navigation | When creating or reviewing a Pack |
| `sota-reference.md` | SOTA practices | When making Architecture decisions |
| `checklists.md` | Quality checklists | Before responding or making a change |
| `repo-type-rules.md` | Rules for each Repository type | When working with a specific Repository type |
| `roles.md` | Role catalog (AI and human) | During the Session Open ritual |

> **`roles.md` evolves over time.** The Template provides Platform Roles (R1–R21). Add your own Roles to the “User Roles” section (R100+). Claude checks the table to select the right behavior for each task instead of guessing.

**Policy:** Keep reference files to ≤100 lines, Protocols to ≤150, and Registries to ≤200. Clean them up at Close. The overall budget is based on tokens, not file count (HOT/WARM/COLD, `memory/memory-lifecycle-spec.md`). Put cross-System material in memory/ and System-specific material in `<repo>/CLAUDE.md`.

## 5.3. Capture-to-Pack: Knowledge Capture

At each Work milestone (a subtask ends, a pattern emerges, or you make a decision), ask: **Is there Knowledge to record? Is there an idea for a post?**

| Knowledge type | Where | When | Who writes it |
|----------------|-------|------|---------------|
| Rule for all Repositories (1–3 lines) | `~/IWE/CLAUDE.md` | Immediately | Claude |
| Rule for one Repository | `<repo>/CLAUDE.md` | Immediately | Claude |
| Domain Knowledge (Architecture, patterns) | Relevant Pack | At Close | R2 Extractor → Pack |
| Distinction, Method, FM, or Work Product | Relevant Pack | At Close | R2 Extractor → Pack |
| Implementation Knowledge (Protocols, processes, Configuration) | DS docs/, PROCESSES.md, protocol-*.md | Immediately or at Close | Claude / R2 |
| Idea for a post | `DS-strategy/drafts/draft-list.md` + `drafts/` | At Close | Claude |
| Major lesson | `memory/<topic>.md` | Immediately | Claude |

> **Dual routing for KE (HD #29):** Pack Knowledge ≠ implementation decision. At Close, the Extractor (R2) proposes two destinations: Domain Knowledge → Pack; implementation Knowledge → DS docs/. One pipeline, two outputs.

**Announcement format:** *“Capture: [what] → [where]”*

## 5.4. CLAUDE.md: Structure and Configuration

The System uses two levels of CLAUDE.md:

| Level | File | Scope | Who updates it |
|-------|------|-------|----------------|
| **Root** | `~/IWE/CLAUDE.md` | All Repositories in the workspace | Platform (update.sh) + you (lessons) |
| **Repository** | `<repo>/CLAUDE.md` | This Repository only | You (Repository-specific rules) |

**Which level to use:**
- A rule applies to all projects → root CLAUDE.md
- A rule applies to one Repository → `<repo>/CLAUDE.md`
- Example: “Always pull before committing in DS-strategy” → root. “Commit format in DS-aist-bot: feat/fix/chore” → Repository.

**When you create a new DS-* Repository**, add a CLAUDE.md file that specifies:
- Repository type (downstream/instrument)
- Related Packs (where the Knowledge comes from)
- Repository-specific rules (commit format, tests, Deployment)

## 5.5. Strategist: Automatic Planning

The Strategist is Role R1. Claude Code runs it on a schedule (launchd on macOS, cron on Linux) or in response to a trigger:

| Scenario | When | What it does | Product |
|----------|------|--------------|---------|
| **Day Open** | Morning (trigger: “open the day”) | Seven steps: yesterday → plan → self-development → Pomodoro cycles → IWE overnight → world → record | DayPlan |
| **Day Close** | Evening (trigger: “I am closing the day”) | Results → what you learned → praise → preparation for tomorrow | Updated DayPlan |
| **Session-Prep** | Monday morning (automatic) | Analysis of the previous week + MAPSTRATEGIC | WeekPlan Draft |
| **Strategy-Session** | After session-prep | Discuss the plan interactively | Approved WeekPlan |
| **Week-Review** | Sunday evening (automatic) | WakaTime metrics, achievements, and lessons | “W{N} Results” section in WeekPlan |
| **Note-Review** | As needed | Process Fleeting notes and captures | Routing to Pack/inbox |
| **Add-WP** | When a new task appears | Add the Work Product to the plan (four places) | Updated WeekPlan + WP file |

**DS-strategy is the strategy hub:**

| Path | Contents |
|------|----------|
| `current/` | Current WeekPlan and DayPlan |
| `inbox/WP-*.md` | Task Contexts (ongoing work history) |
| `docs/Strategy.md` | Your overall strategy |
| `docs/Dissatisfactions.md` | Dissatisfactions (triggers for Change) |
| `drafts/` | Private Drafts + draft-list.md (index, TTL ≤7 days) |
| `archive/` | Completed plans |
| `exocortex/` | Backup of memory/ and CLAUDE.md |

**Single-source pattern:** DS-strategy (the hub) contains the sole Registry (`WP-REGISTRY.md` + `inbox/WP-*.md`). The `scripts/active-wp-sweep.sh` Script aggregates the data. WP-283 Phase H (May 2026) retires the hub-and-spoke pattern with WORKPLAN.md.

### Configure the Strategizing Day

By default, the Strategizing session runs on **Sunday** (`strategy_day: sunday` in `memory/day-rhythm-config.yaml`). You can choose any day of the week:

```yaml
# memory/day-rhythm-config.yaml
day_open:
  strategy_day: saturday   # sunday..sunday — your Strategizing day
```

On that day:
- `strategist.sh` runs `session-prep` instead of `day-plan`.
- `scheduler.sh` runs `week-review` (weekly Review).
- **Day Open does not create a DayPlan.** WeekPlan already includes the daily plan in the “Plan for [day]” section.
- All three Components read `strategy_day` from the Configuration. None hardcodes the day.

### Activation Gate: How Pending Work Products Enter the Plan

Each Work Product with the status ⏳ pending has an **activation condition**. It answers: “What needs to happen for this Work Product to enter WeekPlan?”

| Condition type | Example | How the check works |
|----------------|---------|---------------------|
| **date** | `W15`, `after Apr 1` | At Session-Prep, the Strategist checks: `date ≤ current week?` |
| **dep** | `dep: WP-73` | At Close for the dependency: `WP-73 = done → alert` |
| **on-demand** | `when the budget is available` | Manually during Strategizing only |

**Dormant Review:** If an `on-demand` Work Product is more than three weeks old, add it to the Strategizing agenda automatically. Ask: “Archive it (📦) or set a specific condition?” This prevents inactive Work Products from piling up.

Store conditions in the WP Context File (`inbox/WP-NNN/WP-NNN.md`, in the `activation:` frontmatter field, for example `activation: on-demand` or `activation: dep:WP-73`). WP-REGISTRY is only an index (number, Priority, title, status, Repository, budget). The WP Context File holds Work Product details, including its activation condition (issue #263).

**Where to learn more:**
- [roles/strategist/prompts/](../../roles/strategist/prompts/) — nine prompts covering the scenarios

## 5.6. Creative Pipeline: From Note to Post

> Formalization: [PD.FORM.005 Creative Pipeline](https://github.com/MimEcoSys/PACK-personal/blob/main/pack/personal-development/02-domain-entities/formalizations/PD.FORM.005-creative-pipeline.md)

The Creative Pipeline is a closed loop that turns thoughts into public writing and formalized Knowledge. Its key invariant: **nothing piles up**. Each Artifact must move forward or close within its TTL.

### Four Artifact Stages

```
Note (≤7d)       → Draft (≤7d)      → Seed (≤14d)       → Post
fleeting-notes     DS-strategy/       Knowledge Index     Published
inbox/             drafts/            status: draft       status: published
```

| Stage | Storage | TTL | Visibility |
|-------|---------|-----|------------|
| **Note** | `DS-strategy/inbox/fleeting-notes.md` | ≤7 days | Private |
| **Draft** | `DS-strategy/drafts/*.md` | ≤7 days | Private |
| **Seed** | `DS-Knowledge-Index/docs/` (status: draft) | ≤14 days | Public |
| **Post** | `DS-Knowledge-Index/docs/` (status: published) | — | Public |

### Seven Routes for a Note

Note-Review assigns each note to one route. It only recommends a Draft. Create the Draft after approval.

| # | Category | Criterion | Destination |
|---|----------|-----------|-------------|
| 1 | **DEP (Dissatisfaction–Emotion–Problem)** | Dissatisfaction, discomfort, “I want to change this” | `Dissatisfactions.md` |
| 2 | **Task** | Specific action, “do this tomorrow” | WeekPlan / DayPlan |
| 3 | **Knowledge** | Pattern, Distinction, Method, rule, or insight | `captures.md` → Pack |
| 4 | **Draft** | Idea for a post or Reflection that develops concepts | Recommendation → `drafts/` (after approval) |
| 5 | **Idea** 🔄 | Thought without a specific action | Stays in notes for the next Strategizing session |
| 6 | **Personal data** | Contact, account, token, or account details | `personal/*.md` |
| 7 | **Noise** | Test, duplicate, already done, or link without Context | Note-Review marks it `✅suggested (noise)`. You cross it out, then it goes to the archive. |

### Two Key Distinctions

1. **Draft ≠ Seed.** A Draft is private (`DS-strategy/drafts/`) and can be rough. A Seed is public (`DS-Knowledge-Index/`, status: draft) and must read coherently. *Test:* Can you show it to someone else? If not, it is a Draft.

2. **Seed ≠ Post.** A Seed is public, but you do not promote it. You actively promote a Post. *Test:* Is it ready to attract attention? If not, it is a Seed.

### Preventing Buildup: TTL and Guards

Every Artifact MUST move along one of the routes before its TTL expires. Guards apply when Drafts pile up:

| Threshold | Response | What to do |
|-----------|----------|------------|
| ≤5 Drafts | Normal | Follow your priorities. |
| 6–10 Drafts | **Warning** | Prioritize Drafts or close extras to bring the count down to ≤5. |
| >10 Drafts | **Block** | Do not add new Drafts. Advance or close existing Drafts until the count is ≤5. |

Check the guards during each Note-Review and when creating a Draft.

### Closed Loop: Pack ↔ Content

The pipeline is not linear. It works as a **closed loop**:

1. **Feedback from posts** — Reader reactions → new notes → a new cycle.
2. **Pack → Content** — When the Extractor adds ≥3 entities on one topic to a Pack, the System automatically suggests a Draft that makes the formalized Knowledge accessible to a wider audience.

### Pipeline Health Check (at Every Strategizing Session)

1. Does incoming volume roughly match outgoing volume? (If you create N notes, do you sort about N?)
2. Are all Artifacts within their TTLs? (Notes ≤7 days, Drafts ≤7 days, Seeds ≤14 days?)
3. Are you within the guard limit? (≤5 Drafts?)
4. Does Pack Knowledge lead to posts? (If there are captures, does the System suggest a Draft?)

If at least two answers are “no,” the pipeline has stalled. Raise it during Strategizing.

### How IWE Implements the Pipeline

| Component | File |
|-----------|------|
| Draft index | `DS-strategy/drafts/draft-list.md` |
| Drafts | `DS-strategy/drafts/*.md` |
| Sorting Protocol | `roles/strategist/prompts/note-review.md` (category #4) |
| Closing Protocol | `memory/protocol-close.md` (step 9: draft-list) |

---

← [4. Repositories and Projects](04-repositories.md) · [Table of Contents](../LEARNING-PATH.md) · [6. Knowledge: Pack and Extraction](06-knowledge-pack.md) →

