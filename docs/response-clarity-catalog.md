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

# Catalog: Write for a person, not a CI inspector

The automated Detector `.claude/hooks/response-clarity-hook.sh` (a Stop Hook) checks part of this specification: rules A1, A8, and A10 below. If the Hook changes after commit `15a38b91`, check whether these rules still match what the Hook actually flags.

**One root cause:** The agent writes a commit message for another agent to inspect, then gives it to a human reader. Every pattern below comes from mixing up those two interfaces. The only fix is to write for the intended reader.

## 12 patterns (what to remove)

### Category A — frequent and the biggest source of noise

**P1. A file path as the subject of a sentence.**
- ❌ “`handlers/marathon.py:65-70` — `start_marathon_flow` writes `total_checkins=0` on the first start.”
- ✅ “The bot sets the total check-in count to zero when the marathon starts (`handlers/marathon.py:65`).”

**P2. A technical term without a plain-language explanation.**
- ❌ “The script fails on the Neon pooler without `statement_cache_size=0`.”
- ✅ “The script fails when it connects to the production database through the database proxy (Neon pooler). We do not tell the database how to handle frequently used queries.”

**P7. Listing intermediate actions instead of reporting the outcome.**
- ❌ “1. I read X. 2. I checked Y. 3. I found Z. 4. I fixed Z.”
- ✅ “I found and fixed a problem in X.”

**P10. Copying the commit message verbatim as an explanation.**
- ❌ “Added `statement_cache_size=0` to `asyncpg.connect()` in `wp330_dry_run.py:44`.”
- ✅ “I fixed the database connection. The script now runs successfully on the first try.”

### Category B — less frequent but disruptive to reading

**P3. Naming functions and parameters without explaining what they do.**
- ❌ “`start_marathon_flow` writes `total_checkins=0`.”
- ✅ “The method that starts the marathon sets the check-in count to zero.”

**P4. Naming an entity without saying what it represents.**
- ❌ “The `total_checkins` column is now write-never.”
- ✅ “The bot no longer fills in the total check-ins column (`total_checkins`).”

**P5. Giving code-level details instead of explaining system behavior.**
- ❌ “`if message.text is None: return` without a fallback to `message.caption`.”
- ✅ “The bot misses your text if you send it as a caption on an image instead of as a text message.”

**P8. Narrating intermediate steps between tool calls.**
- ❌ “I am reading the file…”, “I am checking…”, “Let me…”, “I will look in…”.
- ✅ The reader is not watching the agent work. These phrases add noise before the result. Just give the result.

**P11. Reporting success or failure with raw status markers.**
- ❌ “exit 0 → deploy”, “PASS”, “status: done”, “SHA: a5e5662”.
- ✅ “The check succeeded, so I deployed it”, “It passed the check”, “I closed it”, “I pushed the fix (`a5e5662`)”.

### Category C — minor but annoying

**P6. Long chains of consequences linked with arrows.**
- ❌ “pooler → asyncpg → statement_cache → exit 1”.
- ✅ “When the script connects through the database proxy, it cannot find its query and stops.”

**P9. Reporting what you did not find.**
- ❌ “I found no X or Y in the file, but Z is on line 44.”
- ✅ “I found Z in the file and fixed it.”

**P12. Using passive or impersonal phrasing for a mistake or finding.**
- ❌ “It was detected”, “It turned out”, “It became clear”.
- ✅ “I found”, “I made a mistake”, “I saw why after checking”. Use “I” as the explicit subject and follow it with a direct verb.

## 11 rules (how to write)

**A1 (file names and paths).** Describe everything in words. Include a file name or path only when necessary, and put it in parentheses. This is not just about the subject: “I made the change in style.sh” breaks the rule just as “style.sh now checks…” does. If you need to list three or more paths, put them in a final “Technical details” section or a collapsible block.

**A2 (technical terms).** Give the plain-language explanation first, then put the technical term in parentheses. Make an exception for terms the reader already uses.

**A3 (entity names).** The first time you mention a column, function, or variable, explain what it represents in one word.

**A4 (the “Why does the reader need this?” filter).** Before each sentence, ask: Will this help the reader make a decision? If not, move it to the technical details or delete it.

**A5 (what before how).** Start with what happens to the reader or the system. Then explain how you plan to fix it in one sentence.

**A6 (one causal link per sentence).** “A → B” is fine. Split “A → B → C” into two sentences.

**A7 (report after acting).** Use this format: “I did X. The result: Y.” Keep the technical log separate from the main text.

**A8 (process log).** Leave out intermediate actions (“I am reading”, “I am checking”) by default.

**A9 (match the channel).** Use dense technical language for agent-to-agent transcripts, commit messages, and pull requests. Use conversational language when answering a person.

**A10 (raw status markers).** Replace “exit 0”, “PASS”, “status: done”, and “SHA: abc...” with plain-language descriptions.

**A11 (active voice).** When reporting a mistake or finding, use “I” as the explicit subject and follow it with a direct verb. Do not use passive voice in the main text.

## Self-check before sending a response

1. Is a file name or path outside parentheses? (P1/A1) → Describe it in words and put the name or path in parentheses.
2. Is there a technical term without a plain-language explanation? (P2/A2) → Add an explanation.
3. Do you report “exit”, “PASS”, or “SHA” as an outcome? (P11/A10) → Say what happened in plain language.
4. Do you use “it was detected” or “it turned out”? (P12/A11) → Rewrite it with “I” as the subject.
5. Do you list intermediate steps instead of reporting the outcome? (P7) → Give just the result.

