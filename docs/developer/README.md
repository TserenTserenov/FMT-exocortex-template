# Where to Start as an IWE Developer

> **This is the only link a newcomer needs.** Read top to bottom — in 10 minutes you will understand what to do and complete your first task.

Development in IWE follows a **pipeline of 6 stations** (Formulation → Opening → Design → Work → Verification → Closing — details in the [«One-Task Cycle»](#one-task-cycle-6-stations) section below and in the [guide](developer-guide.md)). Every task travels from formulation to closing. The output is not only code but also captured knowledge — this is called the **double output**. You are a T4+ developer: take a task card, move through the stations, send a Pull Request for review.

## Who You Are in This Scheme

There are two ways to contribute to the platform. Do not confuse them:

- **Leave a comment** (what T1–T3 users do) — you send a bug report or idea, and someone else decides what to do with it. You do not touch the code.
- **Do the work** (that is you, T4+) — you take the card yourself, write the code and knowledge yourself, send the Pull Request yourself. Your work merges into the platform.

In short: some people **say what to fix**, you **fix it**. That is the difference between a volunteer with a comment and a team developer.

## Your First Day — 3 Steps

1. **Understand the rules.** Read the [developer guide](developer-guide.md) — it covers all 6 stations on one page, explains what double output is, and says who accepts your code. 5 minutes.
2. **Take the task template.** Copy the [card template](card-template.md) into your tasks folder and fill it in: what you are doing, what will appear in the code, what knowledge you will capture.
3. **Go through the 6 stations and send a Pull Request.** The card guides you through the stations. The output is code + capture (a distinction or a note in Memory). Merge is accepted by the Lead Developer.

## Do This Inside Your IWE

You do not need to run the pipeline manually. You run it **inside your own IWE** — your workspace with an agent (Claude or Kimi), Memory, and protocols. Set it up once and the agent will guide you through the stations from there.

1. **Set up your IWE.** Run the template installation (`bash setup.sh`). You will get: an agent, instructions, this guide, and the card template — locally, under your account. All team developers use the same template, so everyone speaks the same language.
2. **Load the team's working repositories.** Clone into your workspace (`~/IWE/`) the repositories where you will do tasks: the service code and the knowledge base (Pack). Without them the agent has nowhere to work. Before each task it will pull the latest version (`git pull`) so you do not edit stale code. When working in a shared repository with others, the agent will mark your active files to avoid conflicts. **If you are improving the template itself** (not the team's product), the target repository is your fork of `IWE` — you do not need to clone a separate service.
3. **Open a task through the agent (WP Gate).** Tell the agent what you are doing. It will run the opening ritual itself: declare the role, the work, the verification class, the estimate, and the model, then wait for your confirmation. This is the Opening station.
4. **The agent guides you through the stations.** It knows the framework from its own instructions (ORZ — Opening/Work/Closing, WP Gate, double output). It takes the full 6-station scheme from the [guide](developer-guide.md) — ask it to read the guide at the start of work so it does not skip the verification step and does not forget the capture. You write the code; the agent helps and checks.
5. **Knowledge accumulates in your Memory.** Every distinction, lesson, and note (capture) goes into your exocortex (IWE's external Memory). Nothing is lost between tasks — the agent will recall it next time.
6. **Before the Pull Request — an agent-driven check.** It will run the checklist or tests for the verification class. Green — send the Pull Request.

> **The key point:** your IWE is not a code editor — it is a workspace that remembers your work and maintains pipeline discipline for you. The more tasks you complete, the smarter your personal Memory becomes.

## What to Read (as Needed)

| Document | Purpose |
|----------|---------|
| [Developer guide](developer-guide.md) | The essentials: 6 stations, double output, WP Gate, who merges. Read **first**. |
| [Task card template](card-template.md) | Copy and fill in for your task. |
| [T0–T4 tier path](../learning-path/09-platform.md) | If you do not know your access tier — start here. |
| Developer roles (full definitions in the team Pack, `DP.ROLE.068`–`072`, **available to members only**) | In brief: the Task Formulator formulates the task and acceptance criterion; the Architect selects the method and fits the solution into the template; the Work Executor writes the code and capture. Pack codes do not resolve for an external forker — the summary above is enough. |
| Pipeline promise (`DP.SC.171`, team Pack, **members only**) | The contract: what the pipeline guarantees and how user comments are handled. An external forker does not need this to work. |
| Example of a completed card (`inbox/tasks/` in the team workspace) | What a finished card looks like — use it as a reference. (An external forker does not have a team workspace — refer to the [template](card-template.md).) |

## One-Task Cycle (6 Stations)

**Formulation → Opening → Design → Work → Verification → Closing.**

Each station is described in detail in the [guide](developer-guide.md). In short: form the task → confirm with the pilot (WP Gate) → design → write the code **together with** the knowledge capture → verify by the verification class → Pull Request and merge.

**Double output is the rule.** A task that leaves only code with no captured knowledge is considered **unclosed**.

When you open a Pull Request, a template with a 6-station checklist will be inserted — fill it in honestly. The reviewer uses it to confirm immediately that the pipeline was completed.

## Entry Barrier and Who Accepts Code

- The pipeline is for **T4+** developers. If your tier is lower, the path upward is described in [LEARNING-PATH.md](../LEARNING-PATH.md) (those are development programs, not this pipeline).
- **Only** the Lead Developer (TD1+TA4) or the pilot accepts a Merge. No one else — without explicit delegation.
- Stuck longer than the estimate? Do not stall silently — escalate to the Lead Developer or the pilot.

## Version Releases and Template Maintenance

These documents are for those who release template versions. They are not delivered to installed copies.

| Document | Contents |
|---|---|
| [Release process](RELEASE-PROCESS.md) | Release checklist, change log, records of removed files |
| [Release audit log](release-audit-log.md) | Review results for each release after publication |
| [Branch protection emergency lift](BRANCH-PROTECTION-EMERGENCY.md) | How to remove and restore protection on the main branch |
| [Script promotion to template](SCRIPT-PROMOTION.md) | How an author's script becomes part of the template |
| [Skill maintenance](maintaining-skills.md) | How to add, change, and verify template skills |
| [Pack connection live check](PACK-SUBSCRIBE-LIVE-CHECK.md) | Step-by-step verification of connecting another author's knowledge base |
| [Peer fanout live check](PEER-FANOUT-LIVE-CHECK.md) | Step-by-step verification of distributing subtasks to multiple agents |

---

*Related documents: [developer guide](developer-guide.md), [card template](card-template.md), [tier path](../learning-path/09-platform.md). Roles and the pipeline promise (`DP.ROLE.068`–`072`, `DP.SC.171`) live in the team Pack — available to members only; an external forker does not need them to work (brief role descriptions are in the table above and in the «Who You Are in This Scheme» section).*
