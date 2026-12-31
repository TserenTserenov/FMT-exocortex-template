#!/usr/bin/env python3
"""Mark the row of a closed WP done in the plan table of a WeekPlan (WP-560).

Usage: week_plan_done.py <WeekPlan file> <WP number>

The plan is the person's own document, so a row that cannot be read for sure is named and left as
it is. The plan table is the one with a WP, a status and an hours column outside the day summaries
("Results", "Totals", "Summary": create-wp.sh writes no rows there either).

Exit codes: 0 = marked, already marked, or the WP is not in the plan; 1 = the row is there but was
not changed, the reason is on stderr.
"""

from __future__ import annotations

import re
import sys

from document_formats import load_format, plan_row_columns

SEPARATOR = re.compile(r"^[ \t]*\|?[ \t:-]*-[ \t:-]*(?:\|[ \t:-]*-[ \t:-]*)+\|?[ \t]*$")
HEADING = re.compile(r"(#{1,6})\s+(.*)")
TAG = re.compile(r"<[^>]*>")
PIPE = re.compile(r"(?<!\\)\|")
BRACKETS = re.compile(r"\[[^\[\]]*\](?:\([^)]*\))?")
FENCE = re.compile(r"\s*(?:```|~~~)")
FACTS = re.compile(r"\b(?:Summar(?:y|ies)|Results|Totals|Overview|Outcomes)\b", re.IGNORECASE)


def split_row(line: str) -> list[str]:
    """Raw cells of a markdown table line, like str.split("|"), except that an
    escaped `\\|` and a `|` inside a link `[text](target)` do not split."""
    cells, buf = [], []
    in_text = in_target = False
    prev = ""
    for ch in line:
        if ch == "[" and not in_target:
            in_text = True
        elif ch == "]" and in_text:
            in_text = False
        elif ch == "(" and prev == "]":
            in_target = True
        elif ch == ")" and in_target:
            in_target = False
        if ch == "|" and prev != "\\" and not in_text and not in_target:
            cells.append("".join(buf))
            buf = []
        else:
            buf.append(ch)
        prev = ch
    cells.append("".join(buf))
    return cells


class NotChanged(Exception):
    """The WP is in the plan, but its row is left to the person."""


class Table:
    """Column positions of a table that lists WPs with a status; facts: it sits in a day or week summary."""

    def __init__(self, header: list[str], facts: bool):
        columns = load_format("week_plan").positions(header)
        name = columns.get("wp")
        self.status = columns.get("status")
        self.lists_wps = name is not None and self.status is not None
        if not self.lists_wps:
            return
        self.facts = facts
        self.has_hours = "hours" in columns
        self.number, self.title = (columns[field] for field in plan_row_columns(columns))
        self.width = len(header)


def section_is_facts(scopes: list[dict[int, str]]) -> bool:
    """Titles of the open <details> blocks (level 0) and the headings of the innermost one."""
    titles = [scope[0] for scope in scopes if 0 in scope] + list(scopes[-1].values())
    return any(FACTS.search(title) for title in titles)


def wp_rows(lines: list[str], wp_num: str):
    """(line index, table) of every row about the WP outside code blocks."""
    # 5, 005, WP-005, [5](../inbox/WP-005/WP-005.md), struck through or bold
    number = re.compile(r"[~*\s]*\[?(?:WP-)?0*" + wp_num + r"(?:\]\([^)]*\))?[~*\s]*", re.IGNORECASE)
    scopes: list[dict[int, str]] = [{}]
    table, fenced = None, False
    for i, line in enumerate(lines):
        if FENCE.match(line):
            fenced = not fenced
        if fenced:
            continue
        if "<details" in line:
            scopes.append({})
        if "<summary" in line:
            scopes[-1][0] = TAG.sub("", line)  # the tag itself is named "summary"
        if "</details>" in line and len(scopes) > 1:
            scopes.pop()
        heading = HEADING.match(line)
        if heading:
            level = len(heading.group(1))
            kept = {k: v for k, v in scopes[-1].items() if k < level}
            scopes[-1] = {**kept, level: heading.group(2)}
        if heading or "|" not in line:
            table = None
        elif i + 1 < len(lines) and SEPARATOR.match(lines[i + 1].rstrip("\r\n")):
            table = Table(split_row(line.strip())[1:], section_is_facts(scopes))
            if line.rstrip().endswith("|") and table.lists_wps:
                table.width -= 1  # the piece after the closing pipe is no column
        elif table and table.lists_wps:
            pieces = split_row(line)
            if len(pieces) > table.number + 1 and number.fullmatch(pieces[table.number + 1]):
                yield i, table


def without_brackets(text: str) -> str:
    """The text without its closed brackets, nested ones too."""
    while (shorter := BRACKETS.sub("", text)) != text:
        text = shorter
    return text


def cells_are_joined(pieces: list[str], row: str, width_matches: bool) -> bool:
    """Whether brackets that are no link, e.g. [a | b] over two cells or one never closed,
    have joined cells and shifted the rest."""
    if any(PIPE.search(without_brackets(piece)) for piece in pieces):
        return True
    return not width_matches and len(pieces) != len(PIPE.split(row))


def strike(cell: str) -> str:
    text = cell.strip()
    bold = re.fullmatch(r"\*\*([^*]+)\*\*", text)  # a bold part of a cell stays: readers take the title from it
    text = bold.group(1) if bold else text
    return cell if not text or "~" in text else f" ~~{text}~~ "  # a tilde inside breaks the markup


def mark_done(lines: list[str], wp_num: str) -> str:
    """Change the row in place; the reason when there is nothing to change, else an empty string."""
    found = list(wp_rows(lines, wp_num))
    rows = [(i, table) for i, table in found if not table.facts]
    plan = [(i, table) for i, table in rows if table.has_hours]
    where = ", ".join(str(i + 1) for i, _ in plan or rows or found)
    if not found:
        return f"The week plan has no row of WP-{wp_num}"
    if not rows:
        return f"WP-{wp_num} is only in a results section (line {where})"
    if not plan:
        raise NotChanged(f"is in a table without an hours column (line {where}), it may be no plan")
    if len(plan) > 1:
        raise NotChanged(f"is in the plan more than once (lines {where}), not picking one at random")
    i, table = plan[0]
    # pieces[0] is the indentation before the first pipe, so column N is pieces[N + 1]
    body = lines[i].rstrip("\r\n")
    pieces = split_row(body)
    cells = len(pieces) - (2 if body.rstrip().endswith("|") else 1)
    if not table.status < cells <= table.width:
        raise NotChanged(f"line {where}: {cells} cells but {table.width} columns")
    if cells_are_joined(pieces, body, cells == table.width):
        raise NotChanged(f"line {where}: a pipe inside square brackets, the cells cannot be told apart")
    for column in {table.number, table.title}:
        pieces[column + 1] = strike(pieces[column + 1])
    pieces[table.status + 1] = " ~~done~~ "
    lines[i] = "|".join(pieces) + lines[i][len(body) :]
    return ""


def main() -> int:
    path, wp_num = sys.argv[1:3]
    with open(path, "r", encoding="utf-8", newline="") as f:
        lines = f.readlines()
    try:
        nothing_to_do = mark_done(lines, wp_num)
    except NotChanged as reason:
        print(f"   ❌ WP-{wp_num} {reason}", file=sys.stderr)
        return 1
    if nothing_to_do:
        print(f"   ℹ️  {nothing_to_do}, the plan is not changed")
        return 0
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.writelines(lines)
    print(f"   ✅ Week plan: WP-{wp_num} is marked done")
    return 0


if __name__ == "__main__":
    sys.exit(main())
