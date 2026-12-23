---
name: practicum-onboarding
description: "Onboard participants in S1-S3 in their IWE. Start or resume preparation when asked. Identify the cohort, help with the next piece of work, and use the saved record in a new chat."
argument-hint: "[S1, S2 or S3]"
related: [WP-406, WP-522, WP-608]
version: 1.0.0
layer: L1
status: active
browser_safe: true
triggers:
  slash: [/practicum-onboarding]
  phrases: ["start S1 onboarding", "start S2 onboarding", "start S3 onboarding", "practicum onboarding", "help me prepare for the practicum", "continue preparing for S2"]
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

Use it when someone asks to start or resume their own preparation for S1, S2, or S3. Examples include "Let's start S2 onboarding," "Help me prepare for the S2 practicum," and "Let's continue preparing for S2." Respond in the participant's language and begin work in the current conversation.

## Steps

1. **Identify the practicum.** Use the name the participant gives, an attached assignment, or a single unambiguous record of their enrollment that they have authorized you to use. If the choice is unclear, ask which practicum they mean. Establish the cohort independently of the participant's mastery stage.
2. **Open the scenario and find any saved record.** Use the cohort's assignment and the [practicum onboarding scenario](https://github.com/MimEcoSys/Programs/blob/main/personal-development/practicums/onboarding.md) when they are available to the participant. For a return visit, use the record in the current conversation or the participant's authorized IWE storage. Continue with the first unfinished item. If the record is unavailable, ask for a short excerpt showing the result and next step. On a first visit without the assignment, help the participant take a useful step on their own work and ask them to open the assignment to confirm the cohort's requirements.
3. **Help immediately.** Work on one project or undertaking the participant is already pursuing. Use the evidence available to determine what is already in place and what to do next. At the start of S2, use the participant's confirmed work from S1 and the requirements for S2 to identify one gap they can work on. If the person has not named their work, ask what they are working on now. Pick one action they can take in this session and help them reach a result they can check. Mark anything unconfirmed as needing verification. Follow the programme's rules for admission and confirmed stages.
4. **Save a point to resume.** With the participant's permission, update the existing record with the cohort, completed work, evidence source, next action, and due date. If there is no place to write, provide a short block for the participant to save. The programme's ongoing guidance card uses the same record when the participant returns. Read checklist facts only within the participant's authorized scope.
5. **Help reach the mentor.** When the participant asks for a mentor, suggest sharing only the cohort, the current step, and the obstacle. If their IWE supports sending on their behalf, send after they approve it. Otherwise help them contact their mentor through the available cohort channel right away. Confirm delivery when the sending service reports success.

<!-- USER-SPACE -->
<!-- /USER-SPACE -->
