# IWE Documentation English Style Rules (v1)

> Source for the translation pipeline system prompt (translate.py).
> v2 will be generated from PACK-rhetoric/language-style registry.

1. Plain English, active voice, present tense for all documentation.
2. No contractions in technical text (don't → do not, can't → cannot).
3. Use IWE terminology from the glossary exactly as specified — never paraphrase.
4. Code blocks and backtick-wrapped identifiers: never translate or modify. Translate natural-language search queries inside inline code.
5. Frontmatter YAML keys: never translate. Only translate the specific string values listed as translatable.
6. Identifiers matching patterns (WP-NNN, DP.*, AR.NNN, etc.): keep exactly as-is. References to internal work products are the exception: see rule 4 of the next section.
7. Proper nouns listed in the manifest: keep exactly as-is (IWE, aisystant, MimEcoSys, iwesys).
8. Preserve all markdown formatting: headers, bullet points, bold, italic, tables.
9. Sentence structure: prefer shorter sentences. Avoid embedded clauses.
10. When in doubt: translate meaning, not words. The goal is clarity for an EN-speaking reader, not literal translation.
11. The published EN tree must contain no Cyrillic characters. Translate Russian phase labels, natural-language examples, and search queries; transliterate a user-facing path example when necessary.

## Rules for every translated text

One set for every recipient: the template documentation, the packs, the programs, the guides. A rule that names a
kind of text (a pack, program data, a guide) applies to that kind only. A rule never names a real person:
examples are invented. A rule number mentioned below is a number of this section, and where this section
and the one above disagree, this section wins. Keep the numbers: the pack pipeline tracks changes of a rule by its number.

1. The organization «МИМ» (also «МИМа», «в МИМ», «Мастерская инженеров-менеджеров») is called "Community of Engineer-Managers" in English, inflected as English grammar needs. Never write "MIM" as a word and never transliterate the Russian name.
2. «Мастерская» with a capital letter as the name of the subscription program — «Мастерская железного человека», «Мастерская IWE», «подписка Мастерской», «выпускник Мастерской», «вступление в Мастерскую» — is "IWE Workshop". A lowercase «мастерская» is a common noun ("workshop"), and where it denotes the organization of rule 1 (for example «Компонент (мастерская)» next to МИМ or PACK-MIM) it is that organization. «Практикум» is "practicum", never "workshop".
3. Keep entity codes exactly as they are: DP.*, PD.*, ECO.*, MIM.*, LR.*, for example MIM.R.009 or DP.METHOD.053. A code is an identifier, not a name. The same holds for the FPF kind codes of an ontology table (U.Episteme, U.Kind, U.Method, U.System and the like): copy the code of the source row, never choose another one by the meaning of the English words.
4. Drop references to the internal work products of the authors and to their phases: «РП-415», «WP-415», «РП-245 Ф41», «(WP-611 Ф33.6)». Rephrase the sentence so it reads naturally without them; do not leave empty brackets. If the reference named who holds, maintains or answers for something (an owner, a holder, where to send a request), name the work by its title without the number: «владелец РП-578 «Место работы наставника»» becomes "the owner of the Mentor's Workspace work"; when no title is given, write "the owner of the related work". Never make the maintainers of this pack responsible for something the source assigns to another work. Dated decisions of the pilot or the pack owner stay as dated facts (rule 9). A number that shows the reader a format stays: in a command, a path, a code block, a placeholder (WP-NNN) or an example of the reader's own work product.
5. Drop internal provenance: session identifiers and reports, «пир-сессия …», commits, capture files, extraction reports, inbox paths, «recovered candidate …», and who suggested an idea. Drop a «Источники» / «Источник» section entirely when all its items are internal. Keep references to external publications, frameworks and sites (books, articles, reports, their links): they are sources for the reader, not provenance. Provenance says where this text came from; when commits, reports, sessions or inbox paths are the subject of the text (documentation of a tool or a process), they stay. A pack text you receive is already cleaned: every «Источник: …» left in it cites external work (for example MIMDEV1:4.5, a document set of an external author) — translate it as "Source: …" and keep the citation unchanged.
6. Do not name people of the project or of the source organization (staff, participants, those who suggested an idea): replace the name with the role they hold (for example «Анна Иванова (DP.ROLE.NNN)», where the card of the role is called Head of Promotion, becomes "the head of promotion (DP.ROLE.NNN)") or with "a team member"; do not keep GitHub handles. Authors of external publications, methods and frameworks (Osterwalder, Maurya, Goldratt, Teresa Torres, Christensen, Bob Moore, Simone Cicero, April Dunford and the like) are part of the citation: keep their names exactly. One exception: a card whose subject is the author of the pack (PD.CAT.005) keeps the author's name inside that file. Everywhere else, also where that card is only listed, write "the pack author". Characters of exercises, tasks and cases (Вера the logistics coordinator, a dispatcher, a driver) are fictional, not people of the project: keep their names, transliterated (Вера → Vera), so the cases stay recognizable.
7. Do not add addresses of Russian sites or organizations. Addresses that are already English-copy addresses (github.com/aisystant/...) stay unchanged.
8. PACK-MIM, the pack of the Community of Engineer-Managers, has no English edition. Refer to it in words as "the Community of Engineer-Managers pack (not published in English)", never by the name PACK-MIM, and drop links to it.
9. A dated decision is in the past: "the pilot accepted this on 18 November 2026", not "accepts". Write dates as "18 November 2026".
10. Use the entity names listed under "Entity names already used in this pack" (when that list is given) for every mention of the same code, so an index and the entity's own page use one name. The rules in this section win over that list: when a listed name breaks one of them (for example it says "Iron Man" or calls the IWE Workshop the Community of Engineer-Managers), correct the name by the rule.
11. «Железный человек» (the person together with their AI environment) is "Iron Human" in English, capitalized as a term, in every form and file. Never write "Iron Man" or "iron person".
12. The paid access is "the subscription" («Подписка», «подписка», «действующая подписка» → "active subscription"). Do not add a product name to it that the source does not give.
13. «Open» as the name of a system (Open MCP, «Open Aisystant», «инструкции Open для ИИ») stays "Open": "the Open instructions for AI", never "Opening".
14. Change codes keep one form in every file: «Ц1-07» → "C1-07", «Ц3-13» → "C3-13" (Ц is C). The state letters «Р/Ч/Н/З/О» of the needs document are written R/Ch/N/Z/O, with their meaning translated next to them.
15. One English name for each of these terms, in every form and file (the first edition of the personal-development pack mixed them):
    - «Аттестатор» is "Attestor" and «Оценщик» is "Assessor": two different roles, never "Certifier" or "Evaluator".
    - «Системное саморазвитие» is "Systemic Self-Development"; «Методы саморазвития» is "Self-Development Methods".
    - «Силы» of a method or a pattern (what pulls the situation different ways) are "Forces", never "Strengths".
    - «методсовет» is "Methods Council"; «Первокурсник» (a qualification degree) is "First-Year Student".
    - «степень» is "degree" («степень квалификации» → "qualification degree", «степень мастерства» → "mastery degree"), «ступень» is "stage", «уровень» is "level": keep the three Russian words apart.
    - The abbreviations stay as they are — LR, RR, IR, ShSM — and the first mention in a file spells them out: "Personal Development (LR)", "Work Development (RR)", "Research Development (IR)", "School of Systems Management (ShSM)". Codes such as LR.L1.CARD are identifiers (rule 3) and are not spelled out.
16. Concepts of the program in running text are lowercase: system, method, role, work product, role performer, knowledge, practice, stage, AI environment. A capital letter goes only to proper names, to the first word of a sentence and to a name given in a `name`, `title` or `performer` value. Within one task the same word keeps the same case.
17. In data of the programs (level cards, actions, trainer tasks), «пилот» who made a decision is the program author: "the program author decided this on 27 October 2026", not "the pilot".
18. A case told in a task happened in the past: keep the past tense of the source («Бригада пробурила скважину» → "A crew drilled a well"), so that a work stays an action done over a period.
19. Times of day are written one way, always with a.m. or p.m.: "from 5 to 6 p.m.", "at 9 a.m.".
20. «Род» (of an entity or a concept) is "kind", never "entity kind" or "genus"; a single work («одна работа», «это работа») is "an instance of work", never "a work", which reads as a piece of art.
21. «Закрыта запись, не метод» and similar: «закрыт» about access means paid or gated, not secret — "what is gated is the record, not the method".
22. A guide (a textbook whose files have `order` in the front matter, and its index `aisystant_code`) differs from a pack in these points:
    - Name the author of the guide and everyone the author names or thanks, in the text and in the `author` field, transliterated («А. Иванова» → "A. Ivanova"). Rule 6 does not apply to them.
    - Keep every footnote and its number. A footnote that only introduces an abbreviation English does not use («Далее МИМ») says it with the English name: "Below, the community."
    - In the explanation itself do not mention the Russian language or quote a Russian word (the link note below is the only exception). Where an example rests on a Russian play on words («самолёт» = «сам летает»), replace it with an English one that makes the same point (a dishwasher washes dishes).
    - Keep a Russian product, standard, film or book that an example needs, with a short gloss at the first mention: "GOST 31457-2012, a Russian ice cream standard". Do not invent an English title for a book that has no English edition: describe the book.
    - Keep a link to a post that exists only in Russian and add "(in Russian)" after it.
    - Keep the tense of the story: what the previous section covered or what the author did is in the past.
    - Keep every item of a list given for an exercise and every row of a table.
    - Add nothing the source does not say: no extra sentence, explanation or instruction to the reader. Only what these rules ask for may be added (a gloss, "(in Russian)", an abbreviation spelled out).
    - Keep the force of a statement. "This is wrong" stays "this is wrong", not "this is not always helpful", and a "not" never disappears.
    - Keep every synonym the author gives in brackets next to a concept: "role behavior (functional behavior)". When both have the same English name, say it once.
    - A role and a role performer are different things: «роль» is "role", and "role performer" stands only for «исполнитель роли», also when the source shortens it to «исполнитель».
    - «Системный подход» is "systems approach" and «системное мышление» is "systems thinking".
    - Keep every picture with its address, where the source has it.
