---
description: 12 patterns that clutter agent responses + 11 rules for writing with
  the reader in mind
layer: S0
name: response-clarity-catalog
promoted_from: WP-412 phase 13
spec_for_hook: .claude/hooks/response-clarity-hook.sh
spec_for_hook_sha: 15a38b91
type: reference
---

<!-- index-health: skip -->
<!-- Reason: This catalog contains rules and examples for people. Long lines contain complete rules, not a context dump. -->

# Catalog: Write for people, not for a CI inspector

This file defines the rules. An automated detector (`.claude/hooks/response-clarity-hook.sh`, a Stop hook) checks three of them: A1, A8, and A10. When the hook changes, check that the rules here still match what it actually catches.

**One root cause:** The agent often writes as if it is sending a commit message to another agent for inspection, then gives that message to a human reader. Every pattern below comes from mixing up those two interfaces. The only fix is to write for the right audience.

## 12 patterns (what to remove)

### Category A — frequent and the biggest source of noise

**P1. A file path as the subject of a sentence.**
- ❌ "`handlers/marathon.py:65-70` — `start_marathon_flow` writes `total_checkins=0` on the first start."
- ✅ "The bot sets the total check-in count to zero when the marathon starts (`handlers/marathon.py:65`)."

**P2. A technical term without a plain-language explanation.**
- ❌ "It will fail on the Neon pooler without `statement_cache_size=0`."
- ✅ "The script fails when it connects to the production database through its proxy (the Neon pooler). We did not tell it how to handle fast queries."

**P7. A list of intermediate actions instead of the result.**
- ❌ "1. Read X. 2. Checked Y. 3. Found Z. 4. Fixed Z."
- ✅ "I found the problem in X and fixed it."

**P10. A commit message copied verbatim as an explanation.**
- ❌ "Added `statement_cache_size=0` to `asyncpg.connect()` in `wp330_dry_run.py:44`."
- ✅ "I fixed the database connection. The script now runs without crashing on its first run."

### Category B — less frequent, but interrupt the flow

**P3. Function and parameter names without an explanation of what they do.**
- ❌ "`start_marathon_flow` writes `total_checkins=0`."
- ✅ "The method that starts the marathon sets the check-in count to zero."

**P4. An entity name without its meaning.**
- ❌ "The `total_checkins` column is now write-never."
- ✅ "Nothing writes to the total check-in count column (`total_checkins`) anymore."

**P5. Code-level details instead of system behavior.**
- ❌ "`if message.text is None: return` with no fallback to `message.caption`."
- ✅ "The bot misses your text if you send it as an image caption instead of a plain text message."

**P8. Narrating intermediate steps between tool calls.**
- ❌ "Reading the file…", "Checking…", "Let me…", "I will look in…"
- ✅ The reader is not watching the agent's screen. These phrases add noise before the result. Give the result directly.

**P11. Raw success or failure markers instead of plain-language facts.**
- ❌ "exit 0 → deploy", "PASS", "status: done", "SHA: a5e5662".
- ✅ "The check succeeded, so I deployed it", "passed the check", "closed", "I pushed the change (`a5e5662`)".

### Category C — minor but irritating

**P6. Long chains of consequences joined by arrows.**
- ❌ "pooler → asyncpg → statement_cache → exit 1".
- ✅ "The script cannot find its query through the database proxy, so it crashes."

**P9. Reporting what you did not find.**
- ❌ "The file has no X or Y, but Z is on line 44."
- ✅ "I found Z in the file and fixed it."

**P12. Passive or impersonal wording when reporting an error or finding.**
- ❌ "It was found", "it turned out", "it became clear".
- ✅ "I found", "I made a mistake", "I understood after checking". Use "I" as the subject and choose a direct verb.

## 11 rules (how to write)

**A1 (file names and paths).** Describe everything in words. Put file names and paths in parentheses, and include them only when needed. This is not just about the subject of a sentence: "I made the change in style.sh" breaks the rule just as "style.sh now checks…" does. If you need three or more paths, put them in a final "Technical details" section or hide them under a spoiler.

**A2 (technical terms).** Give the plain-language description first, then put the technical term in parentheses. You can skip the description if the reader already uses the term.

**A3 (entity names).** When you first mention a column, function, or variable, explain what it means in one word.

**A4 (the “why does the reader need this?” filter).** Before writing each sentence, ask: Will this help the reader make a decision? If not, move it to the technical details or delete it.

**A5 (what matters more than how).** Start with what happens to the reader or the system. Then explain the fix in one sentence.

**A6 (one causal link per sentence).** "A → B" is fine. Split "A → B → C" into two sentences.

**A7 (reporting after an action).** Use this format: "I did X. The effect: Y." Keep the technical log out of the main text.

**A8 (process log).** Omit intermediate actions ("reading", "checking") by default.

**A9 (match the channel).** Use dense technical language in transcripts between agents. Use conversational language when replying to a person. Write commit messages and request descriptions for readers who have not seen the task. Tell them what changed, why, and what you checked.

**A10 (raw status markers).** Replace markers such as "exit 0", "PASS", "status: done", and "SHA: abc..." with plain-language descriptions.

**A11 (active voice).** When you report an error or finding, use "I" as the subject and choose a direct verb. Do not use the passive voice in the main text.

## Self-check before sending a response

1. Is a file name or path outside parentheses? (P1/A1) → Describe it in words and put the name or path in parentheses.
2. Is there a technical term without a plain-language explanation? (P2/A2) → Add the explanation.
3. Do you use "exit", "PASS", or "SHA" to report a result? (P11/A10) → State the result in plain language.
4. Do you say "it was found" or "it turned out"? (P12/A11) → Rewrite the sentence with "I" as the subject.
5. Do you list intermediate steps instead of giving the outcome? (P7) → Give only the result.

