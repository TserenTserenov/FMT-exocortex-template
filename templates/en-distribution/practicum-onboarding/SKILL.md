---
name: practicum-onboarding
description: "Onboard participants in S0-S3 in their IWE. Start or resume preparation when asked. Help with the next piece of work and use the saved record in a new chat."
argument-hint: "[S0, S1, S2 or S3]"
related: [WP-406, WP-522, WP-608]
version: 1.5.0
layer: L1
status: active
browser_safe: true
triggers:
  slash: [/practicum-onboarding]
  phrases: ["help me go through S2 onboarding", "start S0 onboarding", "start S2 onboarding", "practicum onboarding", "help me prepare for the practicum", "continue preparing for S2"]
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

A request to start or resume preparation for S0-S3: "Let's continue preparing for S2." No file is needed. Respond in the participant's language and write the record in it. Translate everything, bold names too: no English titles. If an attached cohort assignment differs from the checklist below, the assignment wins.

## Steps

One screen is one message. Show the next one after the answer.

1. **Identify the practicum** from the request, assignment or record. Unclear: ask only for the number. **Asked to continue, or a record is attached: go straight to step 8.**
2. **Screen "Start".** Check nothing before it. Offer help, a 25-minute timer and name the checklists "I can do this", "I have done this for the start", "I have this set up" and the weekly plan. Ask: with a mentor or independently? Ask permission to look at the MIM subscription, diagnostics and Personal Development repository, on S2-S3 also the weekly plan and work product cards.
3. **Three checklist screens, one at a time.** Print all items as a list with the numbers from the table, the hint next to the item. With permission, mark `✅` what you can see, name the source and ask them to confirm. Below: "Answer 'yes to all' or name the numbers you do not have yet." The person confirms skills; their yes is enough. A gap that closes in five minutes: help at once; the rest goes in the plan.
4. **Screen "Weekly plan".** Build it from the practicum section and dated work on the gaps, counted in the plan's size. Compare it with the time they have. On S1-S3 check each row: it is a work product if the result can be shown and it is clear when it is ready.
5. **Screen "Preparation summary".** What is ready and left, the first piece of work with day and time, where the record is. If it is only in the chat, warn them to paste it into a new chat.
6. **Help with a first step** of 10-20 minutes.
7. **Help reach the mentor.** On S1-S3 suggest sending the essay privately; on S2 agree the project card. No need to wait. The person sends, or you after approval.
8. **Return.** A record is attached: work from it and search for nothing. If not, the request to continue is permission to find it: list the files of the Personal Development repository and read `onboarding-SN.md`, no other personal files; not found: ask them to paste it; no record anywhere: step 2. Say what is ready and take the first open item.

## Repository

A private GitHub repository. Look for it after consent.

- **Find it.** Names: `DS-personal-development`, formerly `DS-personal-guide` and `personal-guide`; among connected sources and in the IWE folder. One: continue in it. Several: ask. Not connected: offer to connect. A failed search is not absence: do not create.
- **None: offer to create it.** First ask them to check their GitHub repository list for the three names; absence not confirmed: do not create. With explicit consent create a private `DS-personal-development` (in a terminal, through `/personal-guide-start`). Before connecting GitHub say IWE gets access to the whole repository; wait for a separate yes. No tool to create it: GitHub → New repository → this name → Private, then connect it to IWE.
- **Before writing** ask for consent and make sure the repository is private and nobody else has access, or ask the owner. If not, do not write: say what becomes visible to whom and wait for a decision. Keep the record in `SN/onboarding-SN.md`, or in the practicum folder that already exists. If the file exists, read it first, show the earlier marks and continue from it, erasing nothing. Read it back and say where it is. Saving failed: return the record in the chat marked "saving not confirmed".
- **Offer to move the practicum materials** into the same folder: essays, slides, meeting transcripts, assignments, notes. Move what they choose. Write text yourself. Slides: the person uploads them on GitHub (Add file, up to 25 MB) or gives a link to record. Never store group meeting audio or video, or links to them: they stay on the host's Google Drive. Transcripts include other people: first ask whether the cohort allows a personal copy; if not or unclear, save only the person's own notes.

## Rules

- Show "with a mentor" items only to those who go with a mentor. For independent learners name the bot's support (/support) instead of the host, and their own start date instead of the first meeting.
- On S0 and in the three S1 checklists do not use the term "work product" or its abbreviation; introduce it in the S1 weekly plan. S0 needs no experience with AI; do not ask them to choose an undertaking before the start.
- Say "MIM subscription", so it is not confused with a subscription to an AI.
- On S1 ask only about the Personal Development repository: a missing strategy repository or weekly plan in IWE is not a gap. On S2 name what the IWE structure lacks and the nearest action, and say plainly: this does not stop them joining S2.
- They may stop at any time. A gap is not a grade and does not decide admission. Before the first meeting keep at most three pieces of work on gaps; required ones first (subscription, diagnostics, essay, on S3 the mentor's confirmation). They decide what to postpone.
- A similar example from work can replace the previous practicum.
- Record the stage with date, source and status (self-assessed, calculated, mentor). Never change it yourself. The Diagnostician runs diagnostics. No report: offer to do it now; if they agree, load the skill `diagnose`, follow it here to the result and return to the same item.
- Promise to keep the marks only after checking that you can write to the repository.
- Do not claim what you cannot see or ask for the practicum's results now.
- The person writes the note, essay and products, you ask questions. Never ask for passwords or keys. Do not suggest posting personal matters in the cohort chat.
- No IWE: suggest iwe.system-school.ru, MIM account.
- Onboarding is complete when, in a new chat, the record was found and the next step taken.

## Checklists

<!-- From MimEcoSys/Programs, practicums/onboarding.md. Edit there first. -->

### S0

**I can do this.**

| # | Item | Hint |
|---|---|---|
| 1 | I use Telegram: I can open a bot and write to it | The marathon lessons come in the bot |
| 2 | I use a calendar: I can schedule something for a day and time | |
| 3 | I can write a few sentences about myself and what I am working on | |

**I have done this for the start.**

| # | Item | Hint |
|---|---|---|
| 4 | I have a **Diagnostics report** | /diagnose in IWE or in the MIM bot, about three minutes, after consent to data processing. Stage 2+: ask the host about S1 |
| 5 | I wrote a **Note about myself** and sent it to the mentor or the group chat | What I do, what is difficult, what I want to do. Independently: keep it |
| 6 | I put **Slots in the calendar** for the first week | 5-15 minutes a day |

**I have this set up.**

| # | Item | Hint |
|---|---|---|
| 7 | My MIM subscription is active | Required. MIM is the Engineer-Managers Workshop. To check: /subscription in the bot. Asked to pay: do not pay again, write to the host |
| 8 | The "Rhythmicity" marathon opens in the bot | [Start the marathon](https://t.me/aist_me_bot?start=marathon), lesson of the day: /learn. With a mentor, start on the day the host named |
| 9 | I am in the cohort Telegram chat (with a mentor) | The host sends the link |

**Weekly plan.** **Slot diary**, first entries. The undertaking and its result are chosen during the marathon, not before the start.

### S1

**I can do this (result of S0).**

| # | Item | Hint |
|---|---|---|
| 1 | I keep a slot of 15 minutes or more almost every day and return on my own after a miss | **Slot tracker**; the return is written in the **Slot diary** |
| 2 | I brought one undertaking of mine to a finished result | E.g. a **Text**, **Table** or **Diagram** that can already be used |
| 3 | I single out one or two main results for the week | **Weekly priorities list** |
| 4 | I have started removing what scatters my attention | **List of distractions** and what is already switched off |

**I have done this for the start.**

| # | Item | Hint |
|---|---|---|
| 5 | I have a **Diagnostics report** | /diagnose in IWE or in the MIM bot. Usually stage 2; 1 is fine |
| 6 | I wrote an **Essay** about what I am not satisfied with | Send it to the mentor privately, if there is one |
| 7 | I put **Slots in the calendar** for the first week | 25-60 minutes a day, about 5 hours a week. E.g. 25 alone, a break, 25 with AI |

**I have this set up.**

| # | Item | Hint |
|---|---|---|
| 8 | My MIM subscription is active | /subscription in the bot. Asked to pay: do not pay again, write to the host |
| 9 | I have a private Personal Development repository | `DS-personal-development` on GitHub, formerly `DS-personal-guide`. None: it can be created now |
| 10 | IWE finds my result in a new chat and continues from it | |
| 11 | The S1 materials open | Program and slides folders on Google Drive, links in assignment S1.1 |
| 12 | I am in the cohort Telegram chat (with a mentor) | The host sends the link |

**Weekly plan.** Say here for the first time: "A work product is a result that can be shown." Build a **Weekly work product list** of 3-5 rows, one marked as main. It includes a work product for their own undertaking and a **Day-closing report**. Each has a recipient, a date and a way to check it. The **IWE structure** (repository overview) and the **Readiness checklist** are made in assignment S1.1.

### S2

**I can do this (result of S1).**

| # | Item | Hint |
|---|---|---|
| 1 | Almost every day I have a self-development slot | Marks in the **Slot tracker** |
| 2 | I keep my attention on what matters, extra channels are off | **Environment checklist** |
| 3 | I keep all the week's work in a **Weekly work product list**, each with a sign of readiness | |
| 4 | When an urgent request comes, I rebuild the **Weekly work product list** myself and finish the main one | |
| 5 | I write in a **Stop list** what I deliberately do not take on | |
| 6 | I make a **Time budget** and compare it with fact | |
| 7 | I go through my notes and keep a **List of dissatisfactions** | |
| 8 | I replaced one way of working with a new one and have a **Method card** | |
| 9 | I know which pleasures are quick (bad) and which are good and have a **List of pleasures** | |
| 10 | I check AI answers and can show where I corrected its mistake | |

**I have done this for the start.**

| # | Item | Hint |
|---|---|---|
| 11 | I have a **Diagnostics report** | /diagnose. Stage 3 is expected. If lower, ask the mentor |
| 12 | I wrote an **Essay** about what I want to change in the project | Send it to the mentor privately, if there is one |
| 13 | I chose a project and have a draft **Project card** | What will change and for whom. Start from the list of dissatisfactions |
| 14 | I put **Slots in the calendar** for the first week | About 7 hours a week |

**I have this set up.**

| # | Item | Hint |
|---|---|---|
| 15 | My MIM subscription is active | /subscription in the bot |
| 16 | I have a private Personal Development repository | `DS-personal-development` on GitHub |
| 17 | My IWE structure is in place: a new chat opens the weekly plan, a work product and its card | Not yet: you can still join S2, add it in week 1. Terminal IWE recommended |
| 18 | The S2 materials open | Google Drive folder, link in S2.1 or from the host |
| 19 | I am in the cohort Telegram chat (with a mentor) | The host sends the link |

**Weekly plan.** **Project card** (the main work product; assignment S2.1 calls it the statement of the work project), **Weekly work product list** and a first trial of an AI agent on a copy. With a mentor, agree the card; no need to wait for a reply.

### S3

**I can do this (result of S2).**

| # | Item | Hint |
|---|---|---|
| 1 | I handed the project result to a specific person and saw how they used it | Too early: set a check date |
| 2 | I keep a **Plan of projects and work** and revise it every week | |
| 3 | I made a **Stakeholder map** and checked at least one expectation with it | |
| 4 | I try a new way when the project is stuck and have a **Trial record** | |
| 5 | I proposed a change myself without waiting to be told and have a **Project card** | |
| 6 | I give an AI agent an **Assignment** and check the result against a criterion | |

**I have done this for the start.**

| # | Item | Hint |
|---|---|---|
| 7 | I have a **Diagnostics report** | /diagnose. Stage 4 is expected |
| 8 | I wrote an **Essay** about what I want to change | Send it to the mentor privately, if there is one |
| 9 | I made a **Map of projects** | Where they delay each other or share one resource |
| 10 | I put **Slots in the calendar** for the first week | About 10 hours a week |
| 11 | I received the **Mentor's confirmation** for entry to S3 (with a mentor) | Still waiting: write to them privately and keep preparing |

**I have this set up.**

| # | Item | Hint |
|---|---|---|
| 12 | My MIM subscription is active | /subscription in the bot |
| 13 | I have a private Personal Development repository | `DS-personal-development` on GitHub |
| 14 | I work in my own IWE; it describes me and my methods | We suggest the terminal IWE |
| 15 | The S3 materials open | With a mentor: link from the host. Independently: the program repository |
| 16 | I am in the cohort Telegram chat (with a mentor) | The host sends the link |

**Weekly plan.** A **Weekly plan** across all projects, with the S3 work products and work on S1-S2 gaps. S3.2 needs a **List of the project's systems**, one **Usage scenario** with the recipient's answer or a check date, and a **Trial record** for S1-S2. Before an agent trial check its permissions and how to restore work after a failure. State the project's present and future in a phrase each.

## Record

```
# Preparation for SN
With a mentor or independently: … · Meeting: … · Updated: … · Stage, date, source: …
I can do this: ✅ numbers · ☐ numbers
I have done this for the start: ✅ numbers, location · ☐ numbers, what to do, date
I have this set up: ✅ numbers · ☐ numbers, what to do, date
Weekly plan: …
Return check: …
Next: …
```

<!-- USER-SPACE -->
<!-- /USER-SPACE -->
