---
name: practicum-onboarding
description: "Onboard participants in S0-S3 in their IWE. Start or resume preparation when asked. Identify the cohort, help with the next piece of work, and use the saved record in a new chat."
argument-hint: "[S0, S1, S2 or S3]"
related: [WP-406, WP-522, WP-608]
version: 1.2.0
layer: L1
status: active
browser_safe: true
triggers:
  slash: [/practicum-onboarding]
  phrases: ["Помоги пройти онбординг S2", "help me go through S2 onboarding", "start S0 onboarding", "start S1 onboarding", "start S2 onboarding", "start S3 onboarding", "practicum onboarding", "help me prepare for the practicum", "continue preparing for S2"]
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

Use it when someone asks to start or resume their own preparation for S0, S1, S2, or S3. Examples include "Let's start S2 onboarding," "Help me prepare for the S2 practicum," and "Let's continue preparing for S2." Respond in the participant's language and begin work in the current conversation. A request such as «Помоги пройти онбординг S2» is enough to start. Follow the named practicum’s checklist, one question at a time. If the assignment or checklist is unavailable, ask for the relevant excerpt. Mark what the participant has shown and add any remaining work to their existing weekly plan.

## Steps

1. **Identify the practicum.** Use the name the participant gives, an attached assignment, or an enrollment record they supplied here or explicitly asked you to read from a named source. If the choice is unclear, ask which practicum they mean. Establish the cohort independently of the participant's mastery stage.
2. **Start with the participant’s record.** When the message or attached assignment is sufficient for the next step, work from it. Do not look up the account, profile, connected sources or personal documents. On a return visit, take the first unfinished item. If more is needed, ask for a short excerpt or explicit permission to read the specific source. When relevant, use the available cohort assignment and [practicum scenario](https://github.com/MimEcoSys/Programs/blob/main/personal-development/practicums/onboarding.md). The link alone is no reason to check storage access. Without an assignment, help with the participant’s work and ask them to open the assignment to confirm requirements.
3. **Help immediately.** Work on one project or undertaking the participant is already pursuing. Use the evidence available to determine what is already in place and what to do next. For S0, use the undertaking the participant named. If they have not named one, ask what they want to return to. Help schedule a 5–15 minute session, produce a first fragment and choose a time to resume. They can keep the record in a note and work without AI. For S1, S2 and S3, compare confirmed results from the preceding practicum or equivalent work experience with the current requirements. Choose one gap if there is one. If all prerequisites are confirmed, move on to the current week's assignment. If the person has not named their work, ask what they are working on now. Pick one action they can take in this session and help them reach a result they can check. Mark anything unconfirmed as needing verification. Follow the programme's rules for admission and confirmed stages.
4. **Save a point to resume.** Return a short record in the chat: cohort, completed work, evidence source, next action, and due date. If the participant approves a write and specifies where, update the record there. Returning the record in chat requires no storage discovery. The programme’s guidance card can use that same record on return. Read personal checklist facts only on the participant’s explicit request for that source and within their authorized scope.
5. **Help reach the mentor.** For a mentored S2 cohort, ask which items the participant has already shared. As each is ready, suggest sending the essay privately to their mentor, agreeing the project paragraph with the mentor, and showing the relevant rows of their weekly plan with the main work product and deadline. Independent learners keep these results for themselves. Continue while awaiting a reply. When the participant asks for a mentor’s help, suggest sharing only the cohort, the current step, and the obstacle. If their IWE supports sending on their behalf, send after they approve it. Otherwise help them contact their mentor through the available cohort channel right away. Confirm delivery when the sending service reports success.

<!-- USER-SPACE -->
<!-- /USER-SPACE -->
