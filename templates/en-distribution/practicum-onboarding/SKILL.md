---
name: practicum-onboarding
description: "Onboard participants in S0-S3 in their IWE. Start or resume preparation when asked. Identify the cohort, help with the next piece of work, and use the saved record in a new chat."
argument-hint: "[S0, S1, S2 or S3]"
related: [WP-406, WP-522, WP-608]
version: 1.4.0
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

A request to start or resume one's own preparation for S0-S3: "Help me go through S2 onboarding," "Let's continue preparing for S2." That is enough, no file is needed. Respond in the participant's language, including the checklist rows. If their cohort assignment is attached and differs from the checklist below, follow the assignment.

## Steps

1. **Identify the practicum** from the request, an attached assignment or the record. If unclear, ask only for the number. The stage does not define the cohort. **Asked to continue, or a record is attached: go straight to step 5, do not start the list again.** Asked to start: step 2.
2. **Start: show the whole checklist in the first reply.** Do not check the account, profile or repositories before that. Print every row of both tables of the practicum as one continuously numbered list, `☐ 1. **Name** - what is needed, briefly`, under the headings "What is already in place" and "What will be needed"; then the first-week work products. Ask for an answer by numbers: in place, missing, not sure, and for the date of the next meeting. In the last line offer to find their Personal Development repository, with earlier marks or for new ones. Go item by item only after the list.
3. **Work through the answer.** `✅` a case or trial was shown; `◐` in place by their word, no case yet; `☐` missing; `—` a deliberate refusal. For `◐` rows ask for one short case each, then help with the gaps, items due before the start first. One question at a time. After each change show the count "N of M ready" (only `✅` count) and the next item; the whole list on request.
4. **Remember the marks.** Use the record template at the end. If there is a repository and the person agrees, keep the record there (see "Repository") and after the first save offer to move the materials. Otherwise return it in the chat to be pasted into a new one.
5. **Return: resume from the record.** If it is attached, work from it and search for nothing. If not, the request to continue is permission to find it: list the files of the Personal Development repository and read `onboarding-SN.md`, no other personal files; if not found, ask them to paste it; no record anywhere: show the whole list and restore the marks from their words. Show the list with marks and take the first open item.
6. **Build the plan.** Put the missing items and first-week work products into the weekly plan and help with a first 10-20 minute step.
7. **Help reach the mentor.** On S1-S3 suggest sending the essay privately to the mentor. In an S2 cohort also agree the project paragraph and show the plan rows with the main product and deadline. Preparation continues while waiting. Independent learners keep the results. For the mentor's help suggest naming the cohort, step and obstacle; send only after approval.

## Repository

One private GitHub repository for the whole path. Look for it after the person agrees.

- **Find it.** Names: `DS-personal-development`, formerly `DS-personal-guide` and `personal-guide`; among connected sources and in the IWE folder. One: continue in it. Several: ask which. Not connected: offer to connect it. A failed search is not absence: create nothing.
- **None: offer to create it.** First ask them to check their GitHub repository list for the three names; absence not confirmed: do not create. With explicit consent create a private `DS-personal-development` (in a terminal, through `/personal-guide-start`); `DS-personal-guide` if the daily guide build is needed now. Before connecting GitHub say IWE gets access to the whole repository; wait for a separate yes. No tool to create it: GitHub → New repository → this name → Private, then connect it to IWE. A refusal is fine: the record stays in the chat.
- **Before writing** make sure the repository is private and nobody else has access, or ask the owner. If it is not private or others have access, do not write: say what becomes visible to whom and wait for a decision. Keep the record in `SN/onboarding-SN.md` (for S2, `S2/onboarding-S2.md`), or in the practicum folder that already exists. If the file exists, read it first, show the earlier marks and continue from it, erasing nothing. Read the file back and say where it is. Saving failed: return the record in the chat marked "saving not confirmed".
- **Offer to move the practicum materials** into the same folder: essays, slides, transcripts and audio of meetings, assignments, notes. Ask what they have, move what they choose. Write text yourself. Audio, video and slides: the person uploads them on GitHub (Add file, up to 25 MB) or gives you a link to record. Meeting audio and transcripts include other people: first ask whether the cohort allows a personal copy; if not or unclear, save only the person's own notes.

## Rules

- Stop at any time. Aim for the first working meeting; later is catch-up.
- A gap is not a grade and does not decide admission. Keep at most three missing rows before the meeting, date the rest; they decide which.
- Put first what is due before the start: the stage, on S1-S3 the essay, on S3 the mentor's confirmation.
- An equivalent example from work can replace the previous practicum. On S0 everything can be kept in a note without AI.
- Record the stage with date, source and status (self-assessed, calculated, mentor). Never change it yourself.
- Do not ask for the results of the practicum itself now: plan them with a date.
- The person writes the essay and products, you ask questions. Never ask for passwords or keys. Do not suggest posting personal matters in the cohort chat.
- The host gives the MIM bot link. No IWE yet: suggest iwe.system-school.ru and the MIM account; if that fails, the host.
- Onboarding is complete when, in a new chat, the record was found, the next step taken and the result saved.

## Checklists

<!-- Translated from MimEcoSys/Programs, personal-development/practicums/onboarding.md, 268b52d8. Edit there first. -->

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

**Work products in the list:** one, for their own undertaking: its first version.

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

Write it in the participant's language.

```
# Preparation for SN
Cohort: … · Meeting: … · Updated: … · Ready: N of M
- ✅ 1. Name - case, date, location
- ◐ 2. Name - by their word
- ☐ 3. Name - what to do, date
First-week work products: …
Materials: what, where
Next: …
```

<!-- USER-SPACE -->
<!-- /USER-SPACE -->
