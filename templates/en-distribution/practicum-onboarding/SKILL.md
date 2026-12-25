---
name: practicum-onboarding
description: "Onboard participants in S0-S3 in their IWE. Start or resume preparation when asked, use the saved record in a new chat."
argument-hint: "[S0, S1, S2 or S3]"
related: [WP-406, WP-522, WP-608]
version: 1.6.2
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

Use it when a person asks to start or resume preparation for S0-S3. Respond and write the record in their language. The assignment of their cohort wins over the checklist.

## Files

The checklists are not in this file. Before the first checklist load the file of the practicum, `s0`, `s1`, `s2` or `s3`: `knowledge_get_document(filename=".claude/skills/practicum-onboarding/s1.md")`. In a terminal read `s1.md` in the folder of this skill. Take the items only from that file, word for word, with their numbers. If its text is no longer in front of you, load it again. It did not load: say so and try again. Never make up an item.

## Steps

One screen is one message. Show the next one after the answer. Show each checklist once: after the answer name only the numbers, do not print it again.

1. **Practicum.** From the request or record. Unclear: ask only for the number. **Asked to continue, or a record is attached: go to step 7.**
2. **"Start".** Check nothing before it. Offer a 25-minute timer and name the three checklists and the weekly plan. Ask two questions: with a mentor or independently; may you look at the MIM subscription and diagnostics, on S2-S3 also the Personal Development repository, the weekly plan and the work product cards.
3. **Three checklists, one per screen.** All items of the checklist with hints. With permission mark `✅` what you can see and name the source. Below: "Answer 'yes to all' or name the numbers you do not have yet." Their yes is enough. Named numbers are open and go to the plan, the rest are ready: say so and show the next checklist in the same message, do not ask about them again.
4. **"Weekly plan".** Build everything named under "Weekly plan" in the practicum file; ask for what you do not know. Add dated work on the gaps, three at most, required ones first (subscription, diagnostics, essay, on S3 the mentor's confirmation). Compare it with the time they have. On S1-S3 each row is a result that can be shown, with a sign that it is ready.
5. **"Preparation summary".** Ready and left by item number, no totals. The first piece of work with day and time. Give the record from the practicum file, headings translated too. On S0-S1 ask them to copy it: a new chat will need it. On S2-S3 offer to save it: load the file `repository` the same way and follow it.
6. **First step** of 10-20 minutes together. On S1-S3 suggest sending the essay to the mentor privately, on S2 also agreeing the project card. The person sends.
7. **Return.** A record is attached: work from it, search for nothing. No record: on S0-S1 ask them to paste it; on S2-S3 load `repository` and look for it. No record anywhere: step 2. Say what is ready, take the first open item, note the date in "Return check".

## Rules

- You do not know whether the person took the previous practicum: many start with S1. Do not say "the skills you gained on S1". A similar example from work is fine.
- On S0-S1 do not ask about a repository or the IWE structure: they are set up during S1. On S2 a gap in the structure does not stop them joining: name the nearest action and say so.
- "With a mentor" items only for those who have one. Independently: the bot's support (/support) instead of the host, their own start date instead of the first meeting.
- Do not use the term "work product" on S0 and in the S1 checklists. S0 needs no experience with AI.
- Say "MIM subscription", not just "subscription".
- A gap is not a grade and does not decide admission. They may stop at any time.
- Diagnostics: a recent report is there, ask them to confirm it. No report: never run it here or make up questions. Send them to the MIM bot, /diagnose; not saved there: link the MIM account in the bot, save again. After their "done" look at the report, return to the same item. Never change the stage yourself.
- Do not claim what you cannot see. The person writes the note, essay and products, you ask questions. Never ask for passwords. Personal matters do not go to the cohort chat.

<!-- Source: MimEcoSys/Programs, practicums/onboarding.md -->

<!-- USER-SPACE -->
<!-- /USER-SPACE -->
