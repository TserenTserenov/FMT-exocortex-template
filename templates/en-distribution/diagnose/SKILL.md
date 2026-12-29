---
name: diagnose
description: "Mastery stage diagnosis (Diagnostician R28, PD.FORM.089 §6.1): six questions, about 3 minutes. The platform runs the survey (tool learning_ctx_diagnostic_step). Run it when the person says 'run the diagnosis', 'what is my stage', '/diagnose', or offer it to a signed-in person whose profile is empty or expired."
argument-hint: "[optional: --check to see the profile without a new survey]"
related: [WP-318, WP-370, WP-385, WP-602, DP.ROLE.042, DP.SC.132, PD.FORM.089]
version: 7.0.0
layer: L1
status: active
browser_safe: true
triggers:
  slash: [/diagnose]
  phrases: ["run the diagnosis", "what is my stage", "diagnose my stage"]
routing:
  executor: sonnet
  deterministic: false
agents: single
interaction: multi-step
gates_required: []
gates_enforced: []
gates_rationale: "operational skill; the WP Gate applies only when a new work product is created"
audience: user
runs_on: [claude, kimi, codex]
---

# /diagnose: mastery stage diagnosis

> **The platform runs the survey, the skill only shows it.** Questions, options, the stage, the result and the saving all come from the tool `learning_ctx_diagnostic_step`. Never make up questions, options, scores or a stage.

## When to use

The person asks for the diagnosis or their stage, or see "Proactive trigger".

## Skill contract

- **Input:** a request for the diagnosis; Aisystant connected and signed in with their own account.
- **Output:** the result shown by the tool; the platform saves it if the person agrees.
- **Does not:** ask its own questions, compute the stage, answer for the person, save a result outside the survey, recommend how to develop (that is the Navigator R27).

## What the person sees

Only the text of the field `show`, word for word. Never show internal codes and fields (`cp.*`, `question`, `kind`, `next`, `outcome`) or tool names. The platform sends the survey in Russian: if the person writes in another language, give the translation below the original.

## View only (`--check`)

Call `learning_ctx_get_my_cp_assessment` and `learning_ctx_get_my_stage`, name the counted stage, the self-assessed stage, the date and the validity period, and finish without starting the survey. `null` means there is no past diagnosis. A tool error is not `null`: say "I could not check the past diagnosis".

## Algorithm

1. Call `learning_ctx_diagnostic_step` with `channel`: `vscode` in an editor or a terminal, `browser` in a browser. Pass nothing else: the platform decides whether to start, to continue an unfinished survey or to show a recent result.
2. At once show the person the field `show` word for word and stop. Wait for the answer.
3. The person named a number: call `learning_ctx_diagnostic_step` with `question` from the previous step, that number in `answer` and the same `channel`. Go back to step 2.
4. No `question` in the reply means the survey is over: show `show` and do not call the tool again.

**Never answer any question for the person**, including "take the diagnosis again?" and "save the result?": `answer` holds only a number the person named or confirmed.

## Edge cases

| Situation | Action |
|---|---|
| Answered in their own words | Offer the closest option, ask whether it fits, pass the number after they confirm |
| Wants to correct an earlier answer | Pass the `question` of that question with the new number |
| Asks to start over | Call with `restart: true`, only on a direct request |
| Wants to skip a question or take a break | Say that the stage cannot be computed without the answer; the answers are kept for up to seven days, and the survey can be continued in any chat with Aisystant |
| The tool returned an error | Call it once without `question` and `answer` and go on from what it shows. Failed again: say that the diagnosis is unavailable now. Do not run the survey yourself |
| There is no tool `learning_ctx_diagnostic_step` | Say that Aisystant (MCP) has to be connected and signed in with their own account; the diagnosis is also in the platform's Telegram bot (command /diagnose). Do not run the survey yourself |

After the result offer one next step: "Navigator, how do I develop my weakest side?"

## Proactive trigger

Offer `/diagnose` without a request when:
1. `learning_ctx_get_my_cp_assessment` returned `null` or a profile with `expired: true`.
2. The person asks "where do I start", "how do I develop" or "what should I do next", the stage is unknown, **and they are signed in with their own account**. Without a sign-in "where do I start" is answered by the light onboarding (`/onboarding`).

Suggested wording: "Your development profile is empty (or has expired). Would you like to take the stage diagnosis? Six questions, about three minutes."

<!-- USER-SPACE -->
<!-- /USER-SPACE -->
