#!/usr/bin/env python3
"""Duplicate guard: one entry into each method (WP-608 F38, DRR item 6).

A skill that leads a person by a method declares it in its SKILL.md frontmatter:

    method_id: DP.METHOD.053            # or a list: [DP.METHOD.053, MIM.M.015]
    method_relation: library-card        # or environment-method, environment-protocol

``library-card`` — the method has a card in the open method library; the skill only binds the
card to the environment (raw material, files, boundaries) and leads by the card.
``environment-method`` — the method is the environment's own; the skill may hold its steps.
``environment-protocol`` — the skill is an IWE protocol built on a carded method: its steps are
the environment's own work (day plan, repositories, records), and leading a person by the method
itself goes to the card. Allowed only for the skill and method pairs in ENVIRONMENT_PROTOCOLS.

The ids of public library cards come from a pinned snapshot
(scripts/method-library-snapshot.json, refreshed by scripts/refresh-method-library-snapshot.py).

Errors (exit 1):
  E1  method_id without method_relation, or the other way round, or an unknown relation.
  E2  a declared method_id has a library card, but the relation is environment-method.
  E3  relation library-card, but the method_id is not in the snapshot (no such card).
  E4  a library-card skill holds the method's leading steps. Deterministic rule, applied to
      the SKILL.md body and to every other Markdown file in the skill directory:
        (a) a Markdown heading that starts with a step/stage word and a number
            (Шаг 1, Step 2, Этап 3, Стадия 1, Stage 2), or
        (b) a numbered list item (1. / 1)) that starts with a step/stage word or holds a
            quoted question to the person («…?»), or
        (c) three or more quoted questions «…?» in all these files together.
      Leading questions and numbered steps live in the card, not in the skill. Numbered lists
      of the environment's own work (find the card, write the file) without questions pass.
  E5  any Markdown file of a skill mentions the id of a library card (from the snapshot) that
      the skill does not declare in method_id. Only dotted ids (DP.METHOD.053, E.13) are
      matched in text: a bare word such as FPF is a common name, not a method number.
  E6  any Markdown file of a skill uses a distinctive name of a carded method (CARD_NAMES)
      without declaring its id: a copy that never writes the number escapes E5. The list is
      kept by hand; names in any case and Russian case ending match, the abbreviation only as written.
  E7  relation environment-protocol, but the skill and the method are not a pair listed in
      ENVIRONMENT_PROTOCOLS, the method has no card, or no paragraph of SKILL.md sends a person to that card in
      the library (the method id and ``method-library`` together).

Usage:
  python3 scripts/check-skill-method-duplicates.py [--skills-dir DIR] [--snapshot FILE]
"""

import argparse
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_SKILLS = os.path.join(ROOT, ".claude", "skills")
DEFAULT_SNAPSHOT = os.path.join(ROOT, "scripts", "method-library-snapshot.json")
RELATIONS = ("library-card", "environment-method", "environment-protocol")
# Protocols of the environment that run on a carded method. Extending the list is a decision of
# the template owner: for any other skill a carded method means a binding without its own steps.
ENVIRONMENT_PROTOCOLS = {
    "day-close": {"PD.METHOD.012"},
    "day-open": {"PD.METHOD.012"},
    "run-protocol": {"PD.METHOD.012"},
}
STEP_HEADING_RE = re.compile(r"^#{1,6}\s+(Шаг|Step|Этап|Стадия|Stage)\s*\d", re.IGNORECASE | re.MULTILINE)
QUOTED_QUESTION_RE = re.compile(r"«[^«»\n]*\?»")
NUMBERED_ITEM_RE = re.compile(r"^[ \t]*\d+[.)][ \t]+(.*)$", re.MULTILINE)
STEP_WORD_RE = re.compile(r"^\**(Шаг|Step|Этап|Стадия|Stage)\s*\d", re.IGNORECASE)
QUESTION_LIMIT = 3
CARD_NAMES = {"MIM.M.015": (
    re.compile(r"(?<!\w)EC(?!\w)"),
    re.compile(r"evaporating[\s-]+cloud", re.IGNORECASE),
    re.compile(r"конфликтн\w+\s+облак\w*", re.IGNORECASE),
)}


def load_snapshot(path):
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    return {card["source_id"] for card in data["cards"]}


def split_frontmatter(text):
    if not text.startswith("---\n"):
        return "", text
    end = text.find("\n---\n", 4)
    if end < 0:
        return "", text
    return text[4:end], text[end + 5:]


def frontmatter_value(frontmatter, key):
    """Top-level scalar or flow list of a frontmatter key; None when absent."""
    match = re.search(r"^{}:[ \t]*(.*?)[ \t]*(#.*)?$".format(re.escape(key)), frontmatter, re.MULTILINE)
    if not match:
        return None
    raw = match.group(1).strip()
    if raw.startswith("[") and raw.endswith("]"):
        return [item.strip().strip("'\"") for item in raw[1:-1].split(",") if item.strip()]
    return raw.strip("'\"")


def mentioned_ids(text, card_ids):
    found = set()
    for card_id in card_ids:
        if "." not in card_id:
            continue
        if re.search(r"(?<![\w.]){}(?!\.?\w)".format(re.escape(card_id)), text):
            found.add(card_id)
    return found


def named_ids(text, card_ids):
    """Card id -> the distinctive name of the method found in the text."""
    found = {}
    for card_id in sorted(set(CARD_NAMES) & card_ids):
        for pattern in CARD_NAMES[card_id]:
            match = pattern.search(text)
            if match:
                found[card_id] = match.group(0)
                break
    return found


def skill_markdown(skill_dir):
    for base, _dirs, files in os.walk(skill_dir):
        for name in sorted(files):
            if name.endswith(".md"):
                path = os.path.join(base, name)
                with open(path, encoding="utf-8") as f:
                    yield path, f.read()


def leading_steps(name, texts):
    """E4 findings for a library-card skill; texts are (label, text) pairs."""
    errors = []
    questions = []
    for label, text in texts:
        heading = STEP_HEADING_RE.search(text)
        if heading:
            errors.append("E4 {}: {} держит шаги ведения (заголовок «{}»); шаги — в карточке".format(
                name, label, text[heading.start():text.find("\n", heading.start())].strip()))
        for item in NUMBERED_ITEM_RE.findall(text):
            if STEP_WORD_RE.match(item.strip()) or QUOTED_QUESTION_RE.search(item):
                errors.append("E4 {}: {} держит нумерованный шаг ведения «{}»; шаги — в карточке".format(
                    name, label, item.strip()[:80]))
                break
        questions.extend(QUOTED_QUESTION_RE.findall(text))
    if len(questions) >= QUESTION_LIMIT:
        errors.append("E4 {}: привязка к карточке держит вопросы ведения ({} шт., например {}); вопросы — в карточке".format(
            name, len(questions), questions[0]))
    return errors


def protocol_errors(name, body, declared, card_ids):
    """E7 findings for an environment-protocol skill."""
    if name not in ENVIRONMENT_PROTOCOLS:
        return ["E7 {}: method_relation environment-protocol разрешён только навыкам {}".format(
            name, ", ".join(sorted(ENVIRONMENT_PROTOCOLS)))]
    errors = []
    paragraphs = re.split(r"\n\s*\n", body)
    for method_id in sorted(declared):
        if method_id not in ENVIRONMENT_PROTOCOLS[name]:
            errors.append("E7 {}: environment-protocol не разрешён для метода {}".format(name, method_id))
        elif method_id not in card_ids:
            errors.append("E7 {}: у метода {} нет карточки в снимке библиотеки".format(name, method_id))
        elif not any("method-library" in text and mentioned_ids(text, {method_id}) for text in paragraphs):
            errors.append("E7 {}: SKILL.md не отсылает человека к карточке {} в библиотеке "
                          "(method-library)".format(name, method_id))
    return errors


def check_skill(skill_dir, card_ids):
    errors = []
    name = os.path.basename(skill_dir)
    with open(os.path.join(skill_dir, "SKILL.md"), encoding="utf-8") as f:
        frontmatter, body = split_frontmatter(f.read())
    method_ids = frontmatter_value(frontmatter, "method_id")
    relation = frontmatter_value(frontmatter, "method_relation")
    if isinstance(method_ids, str):
        method_ids = [method_ids]
    declared = set(method_ids or [])

    if bool(declared) != bool(relation):
        errors.append("E1 {}: method_id и method_relation объявляются вместе".format(name))
    elif relation and relation not in RELATIONS:
        errors.append("E1 {}: method_relation «{}» — допустимо {}".format(name, relation, " | ".join(RELATIONS)))

    carded = sorted(declared & card_ids)
    if carded and relation not in ("library-card", "environment-protocol"):
        errors.append("E2 {}: у метода {} есть карточка библиотеки — навык должен быть привязкой "
                      "(method_relation: library-card), а не держать свой ход метода".format(name, ", ".join(carded)))
    if relation == "environment-protocol":
        errors.extend(protocol_errors(name, body, declared, card_ids))
    if relation == "library-card":
        missing = sorted(declared - card_ids)
        if missing:
            errors.append("E3 {}: method_relation library-card, но карточки {} нет в снимке библиотеки "
                          "(scripts/method-library-snapshot.json)".format(name, ", ".join(missing)))
        texts = [("SKILL.md", body)] + [
            (os.path.relpath(path, skill_dir), text) for path, text in skill_markdown(skill_dir)
            if os.path.basename(path) != "SKILL.md" or os.path.dirname(path) != skill_dir]
        errors.extend(leading_steps(name, texts))

    for path, text in skill_markdown(skill_dir):
        undeclared = sorted(mentioned_ids(text, card_ids) - declared)
        if undeclared:
            errors.append("E5 {}: {} упоминает метод {} из библиотеки без объявления в method_id".format(
                name, os.path.relpath(path, skill_dir), ", ".join(undeclared)))
        for card_id, method_name in named_ids(text, card_ids).items():
            if card_id not in declared and card_id not in undeclared:
                errors.append("E6 {}: {} называет метод «{}» ({} из библиотеки) без объявления в method_id".format(
                    name, os.path.relpath(path, skill_dir), method_name, card_id))
    return errors


def main(argv=None):
    parser = argparse.ArgumentParser(description="One entry into each method: skills vs library cards")
    parser.add_argument("--skills-dir", default=DEFAULT_SKILLS)
    parser.add_argument("--snapshot", default=DEFAULT_SNAPSHOT)
    args = parser.parse_args(argv)

    card_ids = load_snapshot(args.snapshot)
    errors = []
    checked = 0
    for entry in sorted(os.listdir(args.skills_dir)):
        skill_dir = os.path.join(args.skills_dir, entry)
        if os.path.isfile(os.path.join(skill_dir, "SKILL.md")):
            checked += 1
            errors.extend(check_skill(skill_dir, card_ids))
    if errors:
        print("Дубли методов в навыках ({}):".format(len(errors)))
        for line in errors:
            print("  ✗ " + line)
        return 1
    print("Дублей методов нет: навыков {}, карточек в снимке {}".format(checked, len(card_ids)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
