---
name: practicum-onboarding
description: "Onboard participants in S0-S3 in their IWE. Start or resume preparation when asked. Identify the cohort, help with the next piece of work, and use the saved record in a new chat."
argument-hint: "[S0, S1, S2 or S3]"
related: [WP-406, WP-522, WP-608]
version: 1.3.0
layer: L1
status: active
browser_safe: true
triggers:
  slash: [/practicum-onboarding]
  phrases: ["help me go through S2 onboarding", "start S0 onboarding", "start S1 onboarding", "start S2 onboarding", "start S3 onboarding", "practicum onboarding", "help me prepare for the practicum", "continue preparing for S2"]
routing:
  executor: sonnet
  deterministic: false
agents: single
interaction: multi-step
audience: user
runs_on: [claude, kimi, codex]
---

# Practicum onboarding

## When to use this skill

Use it when someone asks to start or resume their own preparation for S0, S1, S2, or S3. Examples include "Let's start S2 onboarding," "Help me prepare for the S2 practicum," and "Let's continue preparing for S2." Respond in the participant's language and begin work in the current conversation. A request such as "Help me go through S2 onboarding" is enough to start. Follow the named practicum’s checklist, one question at a time. The S0-S3 checklists are below, so no file is needed to start. Begin with the first row of "What is already in place". If the participant attaches their cohort assignment and it differs from the checklist, follow the assignment. Mark what the participant has shown and add any remaining work to their existing weekly plan.

## Steps

1. **Identify the practicum.** Use the name the participant gives, an attached assignment, or an enrollment record they supplied here or explicitly asked you to read from a named source. If the choice is unclear, ask which practicum they mean. Establish the cohort independently of the participant's mastery stage.
2. **Start with the participant’s record.** When the message or attached assignment is sufficient for the next step, work from it. Do not look up the account, profile, connected sources or personal documents. On a return visit, take the first unfinished item. If more is needed, ask for a short excerpt or explicit permission to read the specific source. Take the requirements from the checklist below.
3. **Work through the three parts of the checklist.** Ask for the date of the next meeting if the participant has not named it. Part 1: the table "What is already in place", from the first row, one row at a time. Part 2: the table "What will be needed"; help with whatever can be done now. Part 3: put the missing items and the first-week work products into the participant's weekly plan. Then help them take a first 10-20 minute step on the first row of the plan. On S0 everything can be kept in a note without AI. On S1-S3 an equivalent example from work can replace the previous practicum. If all of part 1 is confirmed, move on to part 2.
4. **Save a point to resume.** Return a short record in the chat: cohort, completed work, evidence source, next action, and due date. If the participant approves a write and specifies where, update the record there. Returning the record in chat requires no storage discovery. The programme’s guidance card can use that same record on return. Read personal checklist facts only on the participant’s explicit request for that source and within their authorized scope.
5. **Help reach the mentor.** On S1-S3, suggest sending the essay privately to the mentor. For a mentored S2 cohort, also ask which items the participant has already shared and, as each is ready, suggest agreeing the project paragraph with the mentor, and showing the relevant rows of their weekly plan with the main work product and deadline. Independent learners keep these results for themselves. Continue while awaiting a reply. When the participant asks for a mentor’s help, suggest sharing only the cohort, the current step, and the obstacle. If their IWE supports sending on their behalf, send after they approve it. Otherwise help them contact their mentor through the available cohort channel right away. Confirm delivery when the sending service reports success.

## Rules

- Three parts, 20-40 minutes each: "What is already in place", "What will be needed", "List of work products". The participant can stop at any time. Aim to finish before the first working meeting; if it has passed, treat this as catch-up.
- A row is closed by a trial or a shown case: what was done, what came out, for whom, when. No case: mark "missing" and move on. A gap is not a grade and does not decide admission.
- Each "missing" becomes a row in the participant's weekly plan or a deliberate refusal. Keep at most three rows before the meeting and date the rest later.
- Put first whatever is still missing of the items due before the start: the stage, on S1-S3 the essay, on S3 the mentor's confirmation. Missing items and first-week work products together stay within the list size given for the practicum. Compare the list with the person's available time; they decide what to postpone.
- Record the stage with its date, source and status: self-assessed, confirmed by calculation or by the mentor. Never change it yourself.
- Do not ask for the results of the practicum itself now; they belong in the plan with a date.
- The person writes the essay and the work products. Ask questions and help clarify. Never ask for passwords or keys. Do not suggest posting personal matters in the cohort chat.
- If they do not have the link to the MIM bot at hand, the host will give it.
- No IWE yet: suggest iwe.system-school.ru and signing in with the MIM account. If that fails, note where they stopped and suggest writing to the host.
- Onboarding is complete when, in a new chat, the person finds or attaches the record, takes the next step and saves the result.

## Checklists

<!-- Translated copy of the tables in MimEcoSys/Programs, personal-development/practicums/onboarding.md, commit 268b52d8. Edit the content there, then update the Russian skill and this file. -->

### S0

**What is already in place: the starting point.** There is no previous practicum, so nothing is tested. Record the start to see the difference later.

| What to find out | How | If missing |
|---|---|---|
| An undertaking that is postponed or interrupted | Name one and show the last attempt | Choose one for 5-15 minutes |
| Rhythm | How many times in the last seven days they took it up and returned to it | Write "no data" |
| Stage | Assessment: /diagnose in the MIM bot, about three minutes, after consent to data processing | Write "unknown for now" and the date |

**What will be needed: orientation and the first undertaking.**

| What to prepare | Trial |
|---|---|
| Understanding where they have come | In their own words: what MIM is, how S0 helps, what is customary here, what they choose themselves, where to ask for help. Use the cohort materials; ask the host for the rest |
| Choice of S0 | It is clear why they start here. At stage 2 or higher, ask the host whether S1 fits better |
| First benefit | One task of their own, one step of a method, an answer in their own words: before and after |
| One undertaking for S0 | One work product is named with its sign of readiness; the first fragment is saved |
| Time | The first 5-15 minute session is in the schedule |
| AI, optional | An edit was saved and reopened. Without AI, keep the record in a note |

**Work products in the list:** one, for their own undertaking: its first version. The daily schedule and the note on returning are work within the same row.

### S1

**What is already in place: support from S0.**

| What to check | Trial | If missing |
|---|---|---|
| Returning to an undertaking | The last time it was interrupted and they returned on their own | Schedule one return this week |
| Rhythm | There is a slot in the schedule; how many planned sessions took place in seven days | Schedule slots for the week |
| Finished result | One undertaking from S0 or recent work, latest version with a date | Bring one small work product to a first version |
| Ways of working | Two or three of their own ways of working and what AI does in them | Write down one after the next session |
| Saved record | The result was reopened, in IWE or a note, and continued from the recorded step | Save a record and open it again |
| Stage | Number, date, source, status. S1 expects 2, 1 is acceptable | Take /diagnose in IWE or in the MIM bot |

**What will be needed for S1.**

| What to prepare | Trial |
|---|---|
| Entry essay | Names the undertaking, what is unsatisfactory, what should change, for whom and by when. Given to the mentor privately; independent learners keep it |
| Main undertakings of the week | They are listed, with one example of an urgent request that displaces something important |
| Recipient | If already clear, the main work product names the person who will use it |
| IWE with the materials | A new chat shows the undertaking, its status and source; IWE opens its materials and those of S1 and helped with one step |
| Baseline | Seven-day figures and their source (/progress in the bot) or "no data" |
| Access and time | The subscription covers the cohort period (/subscription in the bot; if asked to pay, do not pay again, write to the host). Slots until the next meeting are in the calendar |

**Work products in the list:** 3-5 for the week, by main undertakings, one marked as main. First week: a work product for their own undertaking, a day-closing report, the IWE structure with an equipment checklist, a readiness checklist for meeting 2.

### S2

**What is already in place: support from S1.**

| What to check | Trial | If missing |
|---|---|---|
| Weekly plan | The plan of work products for the main undertakings was revised within seven days; work products have a sign of readiness | Make a plan for the coming week |
| Result of the week | The main undertaking reached a result or was deliberately moved, the others have a decision; the week's time was allocated and compared with fact | Bring one main undertaking to a result |
| Methods | One case per method: list of work products, notes, dissatisfaction analysis, change of style. They name which habit they replaced | Schedule a trial of the missing method on their own undertaking |
| IWE remembers the week | A new chat opens the plan and finds a work product and its source; an edit did not create a second record | Choose one place for the plan and repeat the trial |
| Stage | Number, date, source, status. S2 expects 3 | Take /diagnose; if lower, ask the mentor privately about entry conditions |

**What will be needed for S2.**

| What to prepare | Trial |
|---|---|
| Essay | Names what they want to change in the project. Given to the mentor privately; independent learners keep it |
| Project choice | A real case from work and the intended change. If available, open the first version of the work product |
| Client | Who might use the work product? If unclear, leave the question for S2.2 |
| IWE setup | There is a workspace for the project. We recommend the terminal version, for example in VS Code; the move can be scheduled |
| Access | The subscription is checked (/subscription in the bot); the S2 materials and their plan open |
| Work with an agent | The agent did a limited task on a copy, they checked the change, the decision was found after a restart |
| Baseline | Comparison period, number of active days and actions, sources, one example of an action with a work product |

**First-week work products.** Mark one or two in the plan. The main one is the statement of the work project. That paragraph and the weekly list are enough to enter S2.2. The initiative card is optional. The stakeholder map and the overall plan are made at S2.2.

### S3

**What is already in place: support from S2.**

| What to check | Trial | If missing |
|---|---|---|
| Result with the recipient | One work product was handed to a specific person and its use is visible, or a check date is set | Schedule a check with the recipient |
| Overall plan | All projects and undertakings are in one plan; active ones have the next work product, recipient and date; revised within seven days; the strategy names the month's results | Add the missing projects, name the month's results |
| Stakeholder map | A map of one project and a trial based on it | Make a first map of one project |
| Method for a difficulty | A case: the constraint, the chosen method, before and after | Work through one recent case |
| Own IWE | Used daily; a description of themselves and their methods is started; an agent got a task and they checked the result against a criterion | Choose one gap and schedule a trial |
| Stage | Number, date, source, status. S3 expects 4 | Take /diagnose and discuss entry with the mentor privately |

**What will be needed for S3.**

| What to prepare | Trial |
|---|---|
| Mentor's confirmation | The mentor confirmed entry. Still waiting: write to them privately, note a date before the start and keep preparing. Independent learners skip this |
| Entry essay | Shows what they learned in S2 and what they want to change across all projects. Given to the mentor privately; independent learners keep it |
| Projects together | Delays, shared resources and handovers between projects are recorded |
| Running the IWE | Terminal IWE (suggested). Materials, limits of agent permissions and a way to restore are shown |
| Method for an agent | On a safe copy the agent did a task by their method, the correction was saved and it repeated the task in a new session. They named which decisions stay with them |
| Baseline | Comparison period, number of active days and actions, sources, one example of an action with a work product |

**Work products in the list:** all of them across all projects for the week; for the month, as they are ready. First week: a description of working systems, a map of projects and constraints, the result of the agent trial, one project for a deeper trial.

## Record

Preparation for S_ (onboarding), cohort: ___, next meeting: ___, where this record is kept: ___

| Part | Status | What to record |
|---|---|---|
| 1. What is already in place | present / missing, per row | case, date, location |
| 2. What will be needed | ready / missing, per row | trial, date, location |
| 3. List of work products | ready / not ready | the list or a link to the plan |
| Return check | done / not done | step, result, what is next |

Continue from: ___

<!-- USER-SPACE -->
<!-- /USER-SPACE -->
