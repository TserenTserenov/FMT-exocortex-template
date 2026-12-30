# 5. Day-to-Day Work

> IWE Learning Path, chapter 5 of 11. [Table of Contents](../LEARNING-PATH.md)

## 5.1. The ORZ Fractal: Day and Session (Two of Four Scales)

ORZ (Opening → Work → Closing) is a **fractal pattern** that works at four scales: session, day, week, and month. A day contains sessions. Each session runs a full ORZ cycle within the daily cycle. The Week Close and Month Close protocols close the week and month.

```
Day
├── Day Open   — morning ritual: yesterday → plan → self-development → world
│   ├── Session 1: Open → Work → Close
│   ├── Session 2: Open → Work → Close
│   └── ...
└── Day Close  — evening ritual: results → praise → head start for tomorrow

Session
├── Session Open  — WP Gate → Alignment Ritual
├── Session Work  — Capture-to-Pack + milestone checks
└── Session Close — KE → statuses → backup → report
```

**Skip Open** = work without a plan. **Skip Close** = results without a record.

| Scale | Stage | Trigger | Role |
|-------|-------|---------|------|
| **Day** | Opening | “open the day” | R1 Strategist |
| **Day** | Work | Between Day Open and Day Close | R1 + R6 |
| **Day** | Closing | “I am closing the day” / “day summary” | R1 Strategist |
| **Session** | Opening | Any assignment, without exception | R6 Coder |
| **Session** | Work | After completing Opening | R6 Coder |
| **Session** | Closing | “I am closing” / “that is all” / “close the session” | R6 Coder |

> **Distinction: Day ≠ Session.** Day Open and Day Close are separate ritual sessions. They need only a trigger, not an assignment. Session Open and Session Close always apply to a specific instance of work.

### Day Open (morning ritual)

The strategist (R1) follows seven steps:

1. **Yesterday** — Review yesterday's commits across all repositories and identify 1–3 key results.
2. **Today's plan** — Carry over everything from Day Close and select 2–4 focus work products from WeekPlan (≥1 h). **Slot 1 is for self-development** (required).
3. **Self-development** — Show the current guide, where you left off, and active drafts.
4. **Strategizing** — If today is `strategy_day` (from `day-rhythm-config.yaml`), **do not create a DayPlan**. The daily plan is already in the “Monday Plan” section of WeekPlan. Show WeekPlan and skip step 7.  
   4b. **Pomodoros** — Show the current work, break, and long-break settings and offer to adjust them.
5. **IWE overnight** — Check the automation logs: did sync-agent and reindex run?
6. **World** — Show a digest of the configured topics (RSS / WebSearch).
7. **Record** — Create or update `DayPlan YYYY-MM-DD.md` in DS-strategy/current/. **Skip on strategy_day** (step 4).

**Work product:** DayPlan on regular days or WeekPlan on strategy_day. This is the handoff artifact from the strategist to the person.

### Day Close (evening ritual)

The strategist (R1) summarizes the day:

1. **Review** — List each work product and its status in a table (done / partial / not started).
2. **What you learned** — Review Pack captures, distinctions, insights, and what you learned from the guide.
3. **Praise** — Note what went well and what was difficult.
4. **Anything missing?** — Check for uncommitted changes, unsynchronized branches, and outstanding promises.
5. **Head start for tomorrow** — Note where to start and what context to prepare (agent-to-agent handoff).
6. **Record** — Add the “Day Summary” section to DayPlan and update statuses in WeekPlan and MEMORY.md.

### Day Work (daily rules)

| # | Rule | What it means |
|---|------|---------------|
| 1 | Slot 1 is for self-development | Do not move on to routine work until you complete the slot. |
| 2 | Sessions follow ORZ | Each session runs a full Open → Work → Close cycle. |
| 3 | Pomodoros | Work for 25 minutes and break for 5. Take a long break after 4 cycles. |
| 4 | Reminder | If a session runs for more than 50 minutes without a break, send a reminder. |
| 5 | Plan check | Between sessions, ask: “Am I still following today's plan?” |

## 5.1b. Session Open: WP Gate + Alignment Ritual

### WP Gate (blocking)

**First action for ANY assignment:** Check whether the task is in the plan.

1. Read the “Current Week's Work Products” section of MEMORY.md.
2. If the task matches an entry, proceed with the **DayPlan Gate**: if today's DayPlan does not list the work product, add a row.
3. If there is no match, STOP. Record the work product in four places (MEMORY.md, WP-REGISTRY, WeekPlan, and the WP context file). Only then start work.

**No changes, no ritual:** Questions, research, and checks do not require the ritual or a session marker, no matter how long they take. Follow the procedure above before the first change to a work product, even for a quick edit. In an emergency, set the session marker before making the edit and run the ritual afterward.

### Alignment Ritual

Before starting work, Claude announces:

> **User role:** [one of the four roles]  
> **Claude role:** [from the catalog]  
> **Work:** [what]  
> **Work product:** [artifact]  
> **Verification class:** [trivial / closed-loop / open-loop / problem-framing]  
> **Method:** [how]  
> **Estimate:** ~Xh  
> **Model:** [current] — I recommend [model] ([reason])

**Four user roles** (using the template author's own IWE as an example):
1. Platform developer → Pack, DS-ecosystem, FMT
2. Platform user → bot, LMS, courses
3. Developer of their own IWE → exocortex, CLAUDE.md, protocols (working ON the system)
4. User of their own IWE → plans, reviews, posts, captures (working IN the system)

**Verification class** (sets the work mode):

| Class | Check | Mode | Recommended model |
|-------|-------|------|-------------------|
| **trivial** | None needed (the result is obvious) | Agent works autonomously, without captures | Haiku |
| **closed-loop** | Low-cost and automated (tests) | Agent works autonomously | Sonnet |
| **open-loop** | Costly and deferred | Agent and user work together; captures are required | Opus |
| **problem-framing** | Unknown | Exoskeleton mode: questions before answers | Opus |

> **Model switching: two scenarios**
> - **Switch the whole session to another model:** If Claude determines during Opening that the task is trivial or closed-loop and the current model is more capable than needed, it says: *“This task is trivial. I recommend switching to Haiku with `/model`. I cannot switch models automatically.”* The user switches models, and the whole session runs on the lower-cost model.
> - **Use another model for one task within a session:** If a trivial task comes up mid-session, Claude delegates it to a subagent on a lower-cost model. The session continues without interruption. Delegation only goes down: Opus → Sonnet or Haiku, Sonnet → Haiku. Use `/model` to switch up.

**Exoskeleton mode** (problem-framing only): Claude does NOT propose a solution right away. It asks three clarifying questions first: What? Why? What constraints apply? Once the user answers, Claude offers 2–3 approaches with trade-offs. The user chooses an approach before work starts.

**Session registration:** After agreement, add a line to `<governance-repo>/inbox/open-sessions.log`.

## 5.1c. Session Close: Full Checklist

- [ ] Pull → `cd DS-strategy && git pull --rebase`
- [ ] Knowledge Extraction (R2): collect captures → prepare an Extraction Report → get approval
- [ ] Update MEMORY.md with work product statuses
- [ ] Update WP-REGISTRY.md with statuses and new work products
- [ ] Git commit + push
- [ ] Update WeekPlan with work product statuses
- [ ] Update DayPlan with statuses for ALL rows: work products and ad hoc tasks
- [ ] Backup: memory/ + CLAUDE.md → DS-strategy/exocortex/
- [ ] WP Context File: update it if in progress (`in_progress`) or archive it if done (`done` → archive/wp-contexts/)
- [ ] Selective Reindex: if any Pack changed, run `selective-reindex.sh`
- [ ] Repository CLAUDE.md: do any feat commits require new rules?
- [ ] Draft list: if the Pack gained new material, should you propose a draft?
- [ ] Template CHANGELOG: update it if there are commits in IWE
- [ ] Session marker: clear it with `session-guard.sh close` (do not delete lines from `open-sessions.log`)
- [ ] Close report: what is done and what remains

### Exit Protocol (for all roles)

| # | Step | Why |
|---|------|-----|
| 1 | **Artifact** | Without an artifact, there is no record of the work. |
| 2 | **Status** | Without a status, progress is invisible. |
| 3 | **Notification** | Without a notification, the handoff breaks. |

**Further reading:**
- [CLAUDE.md](../../CLAUDE.md) § 2 — concise rules and triggers
- [memory/protocol-open.md](../../memory/protocol-open.md) — full procedures for Day Open and Session Open
- [.claude/skills/day-open/SKILL.md](../../.claude/skills/day-open/SKILL.md) — templates for DayPlan, WeekPlan, and the compact dashboard (lazy loading)
- [memory/protocol-work.md](../../memory/protocol-work.md) — Day Work and Session Work
- [memory/protocol-close.md](../../memory/protocol-close.md) — full procedures for Day Close and Session Close

## 5.2. Three-Layer Memory

| Layer | File | Contents | Limit | When to read |
|-------|------|----------|-------|--------------|
| 1 | `MEMORY.md` | Weekly tasks, lessons, navigation | Token budget; do not remove pointers to existing files (issue #1555) | Every session (automatically) |
| 2 | `CLAUDE.md` | Concise core: blocking rules and navigation | ~90 lines | At startup (automatically) |
| 3 | `memory/*.md` | Protocols, distinctions, state of the art (SOTA), roles, checklists | Token budget (HOT/WARM/COLD) | As triggered by CLAUDE.md |
| 4 | `.claude/skills/` | Templates and rituals (lazy loading) | On demand | Only via `/skill` |

**Files in memory/:**

| File | Topic | When to read |
|------|-------|--------------|
| `protocol-open.md` | Opening protocol | Every session (automatically) |
| `protocol-work.md` | Work protocol | After Opening |
| `protocol-close.md` | Closing protocol | At the end of the session |
| `navigation.md` | Repository navigation | When looking for files |
| `hard-distinctions.md` | 30+ distinctions | When terms are easy to confuse |
| `fpf-reference.md` | FPF navigation | When creating or reviewing a Pack |
| `sota-reference.md` | SOTA practices | When making architecture decisions |
| `checklists.md` | Quality checklists | Before responding or making a change |
| `repo-type-rules.md` | Rules by repository type | When working with a specific repository type |
| `roles.md` | Role catalog (AI and human) | During the Session Open ritual |

> **`roles.md` grows with your IWE.** The template supplies platform roles (R1–R21). Add your own roles to the “User Roles” section (R100+). Claude can then consult the table to choose the right behavior for each task instead of guessing.

**Policy:** Keep reference files to ≤100 lines, protocols to ≤150, and registries to ≤200. Clean them up at Close. The overall budget counts tokens, not files (HOT/WARM/COLD, `memory/memory-lifecycle-spec.md`). Put cross-system information in memory/. Put system-specific information in `<repo>/CLAUDE.md`.

## 5.3. Capture-to-Pack: Knowledge Capture

At each work milestone (you finish a subtask, find a pattern, or make a decision), ask: **Is there knowledge worth recording? Is there an idea for a post?**

| Kind of knowledge | Where | When | Who writes it |
|-------------------|-------|------|---------------|
| Rule for all repositories (1–3 lines) | `~/IWE/CLAUDE.md` | Immediately | Claude |
| Rule for one repository | `<repo>/CLAUDE.md` | Immediately | Claude |
| Domain knowledge (architecture, patterns) | Relevant Pack | At Close | R2 Extractor → Pack |
| Distinction, method, FM, WP | Relevant Pack | At Close | R2 Extractor → Pack |
| Implementation knowledge (protocols, processes, configuration) | DS docs/, PROCESSES.md, protocol-*.md | Immediately or at Close | Claude / R2 |
| Idea for a post | `DS-strategy/drafts/draft-list.md` + `drafts/` | At Close | Claude |
| Major lesson | `memory/<topic>.md` | Immediately | Claude |

> **Two routes for Knowledge Extraction (KE) (HD #29):** Pack knowledge ≠ implementation decision. At Close, the extractor (R2) proposes recording domain knowledge in the Pack and implementation knowledge in DS docs/. One pipeline, two outputs.

**Announcement format:** *“Capture: [what] → [where]”*

## 5.4. CLAUDE.md: Structure and Configuration

The system uses two levels of CLAUDE.md:

| Level | File | Scope | Who updates it |
|-------|------|-------|----------------|
| **Root** | `~/IWE/CLAUDE.md` | All repositories in the workspace | Platform (update.sh) and you (lessons) |
| **Repository** | `<repo>/CLAUDE.md` | This repository only | You (repository-specific rules) |

**When to use each level:**
- If the rule applies to all projects, put it in the root CLAUDE.md.
- If the rule applies to one repository, put it in `<repo>/CLAUDE.md`.
- Example: “Always pull before committing in DS-strategy” goes in the root file. “Commit format in DS-aist-bot: feat/fix/chore” goes in the repository file.

**When you create a new DS-* repository**, add a CLAUDE.md file with:
- Repository type (downstream/instrument)
- Related Packs (where the knowledge comes from)
- Repository-specific rules (commit format, tests, deployment)

## 5.5. Strategist: Automatic Planning

The strategist (R1) is a role that Claude Code performs on a schedule (launchd on macOS, cron on Linux) or in response to a trigger:

| Scenario | When | What it does | Work product |
|----------|------|--------------|--------------|
| **Day Open** | Morning (“open the day” trigger) | 7 steps: yesterday → plan → self-development → pomodoros → IWE overnight → world → record | DayPlan |
| **Day Close** | Evening (“I am closing the day” trigger) | Results → what you learned → praise → head start for tomorrow | Updated DayPlan |
| **Session-Prep** | Monday morning (automatic) | Previous week's analysis + MAPSTRATEGIC | Draft WeekPlan |
| **Strategy-Session** | After session-prep | Interactive discussion of the plan | Approved WeekPlan |
| **Week-Review** | Sunday evening (automatic) | WakaTime metrics, achievements, lessons | “W{N} Summary” section in WeekPlan |
| **Note-Review** | As needed | Process fleeting notes and captures | Routing to Pack/inbox |
| **Add-WP** | When a new task arrives | Add the work product to the plan in four places | Updated WeekPlan and WP file |

**DS-strategy is the strategy hub:**

| Folder | Contents |
|--------|----------|
| `current/` | Current WeekPlan and DayPlan |
| `inbox/WP-*.md` | Task context files (the ongoing record of the work) |
| `docs/Strategy.md` | Your overall strategy |
| `docs/Dissatisfactions.md` | Dissatisfactions (triggers for change) |
| `drafts/` | Personal drafts and draft-list.md (index, TTL ≤7 days) |
| `archive/` | Completed plans |
| `exocortex/` | Backup of memory/ and CLAUDE.md |

**Single-source pattern:** DS-strategy is the only registry hub (`WP-REGISTRY.md` + `inbox/WP-*.md`). The `scripts/active-wp-sweep.sh` script aggregates the records. The hub-and-spoke pattern with WORKPLAN.md was retired in May 2026.

### Set the Strategizing Day

By default, the strategizing session runs on **Sunday** (`strategy_day: sunday` in `memory/day-rhythm-config.yaml`). You can choose any day of the week:

```yaml
# memory/day-rhythm-config.yaml
day_open:
  strategy_day: saturday   # sunday..sunday — your strategizing day
```

On that day:
- `strategist.sh` runs `session-prep` instead of `day-plan`.
- `scheduler.sh` runs `week-review`.
- **Day Open does not create a DayPlan.** The daily plan is already in the “Plan for [day]” section of WeekPlan.
- All three components read `strategy_day` from the configuration. None hardcode the day.

### Activation Gate: How Pending Work Products Enter the Plan

Each work product with the status ⏳ pending has an **activation condition**. It answers: “Under what condition does this work product enter WeekPlan?”

| Condition type | Example | How to check |
|----------------|---------|--------------|
| **date** | `W15`, `after 1 April` | At Session-Prep, the strategist checks: `date ≤ current week?` |
| **dep** | `dep: WP-73` | At Close for the dependency: `WP-73 = done → alert` |
| **on-demand** | `when the budget is available` | Check manually during strategizing. |

**Dormant Review:** If an `on-demand` work product is more than three weeks old, add it to the strategizing agenda automatically. Ask: “Archive it (📦) or set a specific activation condition?” This keeps dormant work products from piling up.

Store activation conditions in the work product's context file (`inbox/WP-NNN/WP-NNN.md`, in the `activation:` frontmatter field, for example `activation: on-demand` or `activation: dep:WP-73`). WP-REGISTRY is only an index: number, priority, title, status, repository, and budget. Keep details about each work product, including its activation condition, in its context file (issue #263).

**Further reading:**
- [roles/strategist/prompts/](../../roles/strategist/prompts/) — nine prompts that cover the scenarios

## 5.6. Creative Pipeline: From Note to Post

> Formalization: [PD.FORM.005 Creative Pipeline](https://github.com/MimEcoSys/PACK-personal/blob/main/pack/personal-development/02-domain-entities/formalizations/PD.FORM.005-creative-pipeline.md)

The Creative Pipeline is a closed loop that turns thoughts into public writing and formalized knowledge. The key rule is that **nothing piles up**: each artifact must advance or close within its time to live (TTL).

### Four Artifact Stages

```
Note (≤7 days)  → Draft (≤7 days) → Seed (≤14 days) → Post
fleeting-notes    DS-strategy/      Knowledge Index   Published
inbox/            drafts/           status: draft     status: published
```

| Stage | Where it lives | TTL | Visibility |
|-------|----------------|-----|------------|
| **Note** | `DS-strategy/inbox/fleeting-notes.md` | ≤7 days | Private |
| **Draft** | `DS-strategy/drafts/*.md` | ≤7 days | Private |
| **Seed** | `DS-Knowledge-Index/docs/` (status: draft) | ≤14 days | Public |
| **Post** | `DS-Knowledge-Index/docs/` (status: published) | — | Public |

### Seven Routes for Notes

Note-Review assigns each note to one route. It only recommends drafts. Create a draft after approval.

| # | Category | Criterion | Destination |
|---|----------|-----------|-------------|
| 1 | **DEP (Dissatisfaction–Emotion–Problem)** | Dissatisfaction, discomfort, “I want to change this” | `Dissatisfactions.md` |
| 2 | **Task** | A concrete action, “do this tomorrow” | WeekPlan / DayPlan |
| 3 | **Knowledge** | A pattern, distinction, method, rule, or insight | `captures.md` → Pack |
| 4 | **Draft** | An idea for a post or a reflection that draws on concepts | Recommendation → `drafts/` (after approval) |
| 5 | **Idea** 🔄 | A thought with no concrete action | Keep in the notes and revisit during strategizing. |
| 6 | **Personal data** | A contact, account, token, or payment details | `personal/*.md` |
| 7 | **Noise** | A test, duplicate, completed item, or link without context | Mark as `✅ proposed (noise)`. You strike it out, then it goes to the archive. |

### Two Key Distinctions

1. **Draft ≠ Seed.** A draft is private (`DS-strategy/drafts/`) and can be rough. A Seed is public (`DS-Knowledge-Index/`, status: draft) and must be coherent. *Test:* Can you show it to someone else? If not, it is a draft.

2. **Seed ≠ Post.** A Seed is public but does not receive promotion. You actively promote a post. *Test:* Is it ready to draw attention? If not, it is a Seed.

### Preventing Buildup: TTL and Guards

Every artifact MUST move to one of the destinations within its TTL. Guards kick in when drafts pile up:

| Threshold | Response | What to do |
|-----------|----------|------------|
| ≤5 drafts | Normal | Work in priority order. |
| 6–10 drafts | **Warning** | Prioritize your drafts or close extras until no more than 5 remain. |
| >10 drafts | **Block** | Do not add new drafts. Advance or close existing drafts until no more than 5 remain. |

Check the guards at every Note-Review and whenever you create a draft.

### Closed Loop: Pack ↔ Content

The pipeline runs as a **closed loop**, not a straight line:

1. **Feedback from posts** — Reader reactions lead to new notes and another cycle.
2. **Pack → Content** — When the extractor adds ≥3 entities on the same topic to a Pack, the system automatically suggests a draft post to share the formalized knowledge with a wider audience.

### Pipeline Health Check (at Every Strategizing Session)

1. Does output roughly match input? (If you create N notes, do you sort about N?)
2. Are all artifacts within their TTL? (Any notes >7 days, drafts >7 days, or Seeds >14 days?)
3. Is the draft count within the guard limit? (≤5 drafts?)
4. Does Pack knowledge feed into posts? (If there were captures, did the system suggest a draft?)

If at least two answers are “no,” the pipeline is stuck. Raise it during strategizing.

### How This Works in IWE

| Component | File |
|-----------|------|
| Draft index | `DS-strategy/drafts/draft-list.md` |
| Drafts | `DS-strategy/drafts/*.md` |
| Sorting protocol | `roles/strategist/prompts/note-review.md` (category #4) |
| Close protocol | `memory/protocol-close.md` (step 9: draft-list) |

---

← [4. Repositories and Projects](04-repositories.md) · [Table of Contents](../LEARNING-PATH.md) · [6. Knowledge: Pack and Extraction](06-knowledge-pack.md) →

