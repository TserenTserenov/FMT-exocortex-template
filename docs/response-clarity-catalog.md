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

# Catalog: Write for a person, not a CI inspector

The automated detector `.claude/hooks/response-clarity-hook.sh` checks part of this specification. It runs as a Stop Hook and checks rules A1, A8, and A10 below. If the Hook changes after commit `15a38b91` above, check whether the rules here still match what the Hook actually catches.

**One root cause:** The agent often writes a response like a commit message for another agent to inspect, then sends it to a person. Every pattern below comes from mixing up these two interfaces. The only fix is to write for the right audience.

## 12 patterns (what to remove)

### Category A — frequent and the biggest source of noise

**P1. A file path as the subject of a sentence.**
- ❌ “`handlers/marathon.py:65-70` — `start_marathon_flow` writes `total_checkins=0` on the first run.”
- ✅ “The bot sets the total check-in count to zero when the Marathon starts (`handlers/marathon.py:65`).”

**P2. An English term without an explanation in Russian.**
- ❌ “It fails on the Neon pooler without `statement_cache_size=0`.”
- ✅ “The script fails when it connects to the production database through the database proxy (Neon pooler). We do not tell the database how to handle fast queries.”

**P7. A list of intermediate actions instead of the result.**
- ❌ “1. Read X. 2. Checked Y. 3. Found Z. 4. Fixed Z.”
- ✅ “I found the problem in X and fixed it.”

**P10. A commit message quoted verbatim as an explanation.**
- ❌ “Added `statement_cache_size=0` to `asyncpg.connect()` in `wp330_dry_run.py:44`.”
- ✅ “I fixed the database connection. The script now runs without crashing on the first run.”

### Category B — moderately frequent and disruptive to reading

**P3. Function and parameter names without an explanation of what they do.**
- ❌ “`start_marathon_flow` writes `total_checkins=0`.”
- ✅ “The method that starts the Marathon sets the check-in count to zero.”

**P4. An entity name without its meaning.**
- ❌ “The `total_checkins` column is now write-never.”
- ✅ “The system no longer writes to the total check-ins column (`total_checkins`).”

**P5. Code-level details instead of system behavior.**
- ❌ “`if message.text is None: return` with no fallback to `message.caption`.”
- ✅ “The bot misses the text when you send an image with a caption instead of a text-only message.”

**P8. Narrating intermediate steps between tool calls.**
- ❌ “Reading the file…”, “Checking…”, “Let me…”, “I will look in…”.
- ✅ The reader is not watching the agent work. These phrases add noise before the result. Give the result instead.

**P11. English success or failure markers presented as results.**
- ❌ “exit 0 → deploy”, “PASS”, “status: done”, “SHA: a5e5662”.
- ✅ “The check succeeded, so I deployed it”, “It passed the check”, “I closed it”, “I pushed the fix in commit `a5e5662`”.

### Category C — minor but irritating

**P6. Long chains of consequences linked by arrows.**
- ❌ “pooler → asyncpg → statement_cache → exit 1”.
- ✅ “When the script connects through the database proxy, it cannot find its query and crashes.”

**P9. Reporting what you do not find.**
- ❌ “The file contains neither X nor Y, but Z appears on line 44.”
- ✅ “I found Z in the file and fixed it.”

**P12. Passive or impersonal wording when reporting a mistake or finding.**
- ❌ “It was detected”, “It turns out”, “It became clear”.
- ✅ “I found”, “I made a mistake”, “I checked and realized”. Use “I” as the subject and choose a direct verb.

## 11 rules (how to write)

**A1 (file names and paths).** Describe everything in plain language. Put a file name or path in parentheses, and include it only when necessary. The rule is not just about the subject: “I made the change in style.sh” breaks it just as “style.sh now checks…” does. If you cite three or more paths, move them to a final “Technical details” section or hide them under a spoiler.

**A2 (English terms).** Use an English term only in parentheses after a Russian explanation. The exception is a term the reader already uses.

**A3 (entity names).** The first time you mention a column, function, or variable, explain what it means in one word.

**A4 (the “why does the reader need this?” filter).** Before each sentence, ask: Will the reader use this to make a decision? If not, move it to the technical details or delete it.

**A5 (what before how).** Start with what happens to the reader or the system. Then explain in one sentence how you plan to fix it.

**A6 (one causal link per sentence).** “A → B” is fine. Split “A → B → C” into two sentences.

**A7 (report after acting).** Use this format: “I did X. The result: Y.” Keep the technical log out of the main text.

**A8 (process log).** By default, omit intermediate actions such as “Reading” or “Checking”.

**A9 (audience check).** Use a dense technical style for agent-to-agent transcripts, commit messages, and pull requests. Use a conversational style when replying to a person.

**A10 (English markers).** Replace “exit 0”, “PASS”, “status: done”, and “SHA: abc...” with Russian words.

**A11 (active voice).** When reporting a mistake or finding, use “I” as the subject and choose a direct verb. Do not use the passive voice in the main text.

## Self-check before sending a response

1. Does a file name or path appear outside parentheses? (P1/A1) → Describe it in plain language and put the name or path in parentheses.
2. Does an English term appear without a Russian explanation? (P2/A2) → Add an explanation.
3. Does “exit”, “PASS”, or “SHA” stand in for the result? (P11/A10) → Replace it with a Russian word.
4. Do you write “it was detected” or “it turns out”? (P12/A11) → Rewrite the sentence with “I” as the subject.
5. Do you list intermediate steps instead of giving the result? (P7) → State the result.

