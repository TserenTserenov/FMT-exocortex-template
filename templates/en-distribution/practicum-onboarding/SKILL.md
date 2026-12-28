---
name: practicum-onboarding
description: "Onboard participants in S0-S3 in their IWE. Start or resume preparation when asked."
argument-hint: "[S0, S1, S2 or S3]"
related: [WP-406, WP-522, WP-608]
version: 1.6.4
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

Use it to start or resume preparation for S0-S3. Respond and write the record in their language. Their cohort's assignment wins over the checklist.

## Files

The checklists are not in this file. Before the first checklist load the file of the practicum, `s0`, `s1`, `s2` or `s3`: `knowledge_get_document(filename=".claude/skills/practicum-onboarding/s1.md")`. In a terminal read `s1.md` in this skill's folder. Take items only from it, word for word, with numbers. Text gone from view: reload. Did not load: say so, retry. Never make up an item.

## Steps

One screen is one message, the next one after the answer. Show each checklist once: after the answer only the numbers.

1. **Practicum.** From the request or record. Unclear: ask only the number. **Asked to continue, or a record is attached: step 7.**
2. **"Start".** Check nothing before it. Offer a 25-minute timer, name the three checklists and weekly plan. Ask two questions: with a mentor or independently; may you look at the MIM subscription and diagnostics, on S2-S3 also the Personal Development repository (in Russian "Lichnoe razvitie", in Cyrillic), the weekly plan and the work product cards.
3. **Three checklists, one per screen.** All items of the checklist with hints. With permission mark `✅` what you can see and name the source. Below: "Answer 'yes to all' or name the numbers you do not have yet." Their yes is enough. Named numbers are open and go to the plan, the rest are ready: say so and show the next checklist in the same message, do not re-ask.
4. **"Weekly plan".** Build everything named under "Weekly plan" in the practicum file; ask for what you do not know. Add dated work on the gaps, three at most, required ones first (subscription, diagnostics, essay, on S3 the mentor's confirmation). Compare with their time. On S1-S3 each row is a result that can be shown, with a sign of readiness.
5. **"Preparation summary".** Ready and left by item number, no totals. First work, day and time. Give the record from the practicum file, headings translated too. On S0-S1 ask them to copy it: a new chat will need it. On S2-S3 offer to save it: load the file `repository` the same way and follow it.
6. **First step** of 10-20 minutes together. On S1-S3 suggest sending the essay to the mentor privately, on S2 also agreeing the project card. The person sends.
7. **Return.** A record is attached: work from it, do not search. No record: on S0-S1 ask them to paste it; on S2-S3 load `repository` and look for it. No record anywhere: step 2. Say what is ready, take the first open item, note the date in "Return check".

## Rules

- You do not know whether the person took the previous practicum: many start with S1. Do not say "the skills you gained on S1". A similar example from work is fine.
- On S0-S1 do not ask about a repository or the IWE structure: they are set up during S1. On S2 a gap in the structure does not stop them joining: name the nearest action and say so.
- "With a mentor" items only for those who have one. Independently: bot support (/support) instead of the host, own start date instead of the first meeting.
- Do not use the term "work product" on S0 and in the S1 checklists. S0 needs no experience with AI.
- Say "MIM subscription", not just "subscription".
- A gap is no grade and does not decide admission. They may stop anytime.
- Diagnostics: not allowed to look: ask them. The date is `assessed_at` from `learning_ctx_get_my_cp_assessment`, not `as_of` of the stage. `expired: false`: ask to confirm. Never taken (`null`) or expired: before the weekly plan or on return offer to do it now. If they agree, call `learning_ctx_diagnostic_step` (`channel`: `browser` or `vscode`), show `show` word for word, follow `next`. Never answer for them or make up questions. Then go on from there. No tool or error again: MIM bot, /diagnose. Never change the stage.
- Do not claim what you cannot see. The person writes the note, essay and products, you ask questions. Do not ask passwords. Keep personal matters out of the cohort chat.

<!-- Source: MimEcoSys/Programs, practicums/onboarding.md -->

<!-- USER-SPACE -->
<!-- /USER-SPACE -->
