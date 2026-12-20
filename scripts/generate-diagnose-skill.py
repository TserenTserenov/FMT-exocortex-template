#!/usr/bin/env python3
"""
generate-diagnose-skill.py

SoT: shared/rubrics/form-089.yaml
SKILL.md: содержит рубрики статически (в Шагах 2-4).
Этот скрипт НЕ генерирует SKILL.md — он проверяет, что вопросы из YAML
присутствуют в SKILL.md (drift detection).

Usage:
  python3 scripts/generate-diagnose-skill.py --check  # verify sync, exit 1 if stale
"""
import argparse
import pathlib
import re
import sys
import yaml

REPO_ROOT = pathlib.Path(__file__).parent.parent
YAML_PATH = REPO_ROOT / "shared" / "rubrics" / "form-089.yaml"
SKILL_PATH = REPO_ROOT / ".claude" / "skills" / "diagnose" / "SKILL.md"

def one_line(text):
    """Line breaks inside a question are layout, not wording."""
    return " ".join(text.split())


def as_code_block(slot):
    """A phase 1 question: a fenced block that ends right after the fifth answer."""
    answers = " ".join(f"{n} — {label}" for n, label in slot["scale"].items())
    return f"{slot['question']} {answers} ```"


def as_table_cell(slot):
    """A clarifying question: a table cell that ends right after the fifth answer."""
    answers = " / ".join(f"{n} — {label}" for n, label in slot["scale"].items())
    return f"«{slot['question']}»<br>{answers} |"


# Sections of the rubric file and the way the skill lays their questions out.
RUBRIC_SECTIONS = {
    "slots": as_code_block,
    "drill_down": as_table_cell,
    "self_assessment": as_table_cell,
}


def check():
    if not YAML_PATH.exists():
        print(f"ERROR: YAML not found: {YAML_PATH}", file=sys.stderr)
        sys.exit(1)

    if not SKILL_PATH.exists():
        print(f"ERROR: SKILL.md not found: {SKILL_PATH}", file=sys.stderr)
        sys.exit(1)

    try:
        data = yaml.safe_load(YAML_PATH.read_text(encoding="utf-8"))
    except yaml.YAMLError as e:
        print(f"ERROR: Invalid YAML in {YAML_PATH}: {e}", file=sys.stderr)
        sys.exit(1)
    # A question hidden in an HTML comment is not asked, so comments do not count.
    skill_text = one_line(
        re.sub(r"<!--.*?-->", "", SKILL_PATH.read_text(encoding="utf-8"), flags=re.DOTALL)
    )

    missing = []
    for section, layout in RUBRIC_SECTIONS.items():
        if not data.get(section):
            missing.append(f"Rubric section missing: {section}")
            continue
        for slot_key, slot in data[section].items():
            if one_line(layout(slot)) not in skill_text:
                missing.append(f"Question or answers differ: {section} {slot_key}")

    for name, formula in data["scoring"].items():
        if name.endswith("_formula") and one_line(formula) not in skill_text:
            missing.append(f"Formula missing: {formula}")

    if missing:
        print("ERROR: diagnose/SKILL.md is stale.", file=sys.stderr)
        for m in missing:
            print(f"  - {m}", file=sys.stderr)
        print("       Update SKILL.md to match shared/rubrics/form-089.yaml", file=sys.stderr)
        sys.exit(1)

    print("OK: diagnose/SKILL.md is in sync with YAML.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true", help="Verify sync without writing")
    args = parser.parse_args()

    if args.check:
        check()
    else:
        print("INFO: This script only supports --check mode.")
        print("      SKILL.md contains rubrics statically; YAML is SoT for drift detection.")
        print("      Run with --check to verify sync.")
