#!/usr/bin/env python3
"""
Deterministic cleanup of processed notes from fleeting-notes.md.

Template owner's decision (July 2026): Note-Review classifies and proposes, it
never decides on the pilot's behalf. The prompt (note-review.md step 4)
therefore no longer strips bold after classification — processed notes get
"**Title** ✅предложено" instead, staying bold and visible every day until
the pilot removes them himself. This script moves out only the notes that
carry the pilot's decision. A missing bold is not a decision: a note typed
by hand or sent without bold, or one whose bold a model dropped, is still
waiting for the pilot (WP-529).

This script runs AFTER note-review and deterministically:
1. Parses fleeting-notes.md into header + note blocks
2. Archives the blocks closed by the pilot to Notes-Archive.md
3. Removes them from fleeting-notes.md
4. Stages changes for git commit

A note is closed by the pilot, and goes to the archive, when either holds:
  - its first line is struck through: ~~title~~ (any mark after it changes nothing);
  - it has a line "Решение пилота: <text>", the field every archive record carries.
Everything else stays, 🔄 (needs review) included even next to a decision.
"""

import os
import re
import sys
from datetime import date
from pathlib import Path

GOVERNANCE_REPO = os.environ.get('IWE_GOVERNANCE_REPO', 'DS-strategy')
# WP-530 Phase 72: an isolated run points the script at its throwaway copy of the governance repo.
_REPO_DIR_OVERRIDE = os.environ.get('IWE_CLEANUP_REPO_DIR')
_CANON_DIR = Path.home() / "IWE" / GOVERNANCE_REPO
# IWE_CLEANUP_ISOLATED=1 (set by strategist.sh in an isolated run) forbids the silent fallback to
# the canonical checkout: the directory must be given and must be a linked git worktree, not the canon.
_ISOLATED = os.environ.get('IWE_CLEANUP_ISOLATED') == '1'
if _ISOLATED:
    _repo = Path(_REPO_DIR_OVERRIDE) if _REPO_DIR_OVERRIDE else None
    _problem = None
    if _repo is None:
        _problem = "IWE_CLEANUP_REPO_DIR is not set"
    elif not _repo.is_dir():
        _problem = f"{_repo} is not a directory"
    elif not (_repo / ".git").is_file():
        _problem = f"{_repo} is not a linked git worktree (.git is not a file)"
    elif _repo.resolve() == _CANON_DIR.resolve():
        _problem = f"{_repo} is the canonical checkout"
    if _problem:
        print(f"ERROR: isolated cleanup refused: {_problem}", file=sys.stderr)
        sys.exit(2)
WORKSPACE = Path(_REPO_DIR_OVERRIDE) if _REPO_DIR_OVERRIDE else _CANON_DIR
FLEETING = WORKSPACE / "inbox" / "fleeting-notes.md"
ARCHIVE = WORKSPACE / "archive" / "notes" / "Notes-Archive.md"

# The pilot's own signs that a note is closed. The decision field must not be empty; the bold around its name is optional.
STRUCK_THROUGH_RE = re.compile(r"^~~.+~~")
PILOT_DECISION_RE = re.compile(
    r"^(?:\*\*Разбор:\*\*.*?)?(?:\*\*)?Решение пилота:(?:\*\*)?[ \t]*([^\n]*)", re.IGNORECASE | re.MULTILINE
)
# Fillers that stand in the decision field while there is no decision yet.
NO_DECISION_RE = re.compile(
    r"\W*(?:(?:пока\s+)?нет(?:\s+решения)?|(?:пока\s+)?не\s+(?:принято|решено|решил[аи]?)|(?:решение\s+)?ожида\w+(?:\s+\w+)?"
    r"|жд[её]\w*(?:\s+\w+){0,2}|tbd|n/a)?\W*", re.IGNORECASE
)


def parse_notes(content: str) -> tuple[str, list[str]]:
    """Split fleeting-notes.md into header and note blocks.

    Header = everything up to and including the first `---` after the
    blockquote section. Note blocks are separated by `---`.

    YAML frontmatter exists only when `---` is the very first line of the
    file; its closing `---` is then skipped and the header ends at the next
    one. Without frontmatter the header ends at the first `---`. A file with
    no header-closing `---` has no note blocks (the whole file is header), so
    nothing is archived and the file is never emptied (#959).
    """
    lines = content.split("\n")

    # Find end of header: the header-closing `---`; frontmatter fences are not it
    has_frontmatter = lines[0].strip() == "---"
    rules_to_skip = 2 if has_frontmatter else 0
    header_end = None

    for i, line in enumerate(lines):
        if line.strip() != "---":
            continue
        if rules_to_skip:
            rules_to_skip -= 1
            continue
        header_end = i + 1
        break

    if header_end is None:
        return content, []

    header = "\n".join(lines[:header_end])
    rest = "\n".join(lines[header_end:]).strip()

    if not rest:
        return header, []

    # Split remaining content by --- separator
    raw_blocks = re.split(r"\n---\n", rest)
    blocks = [b.strip() for b in raw_blocks if b.strip()]

    return header, blocks


def has_pilot_decision(block: str) -> bool:
    """A decision field with real text: empty, a [template hint] and a filler do not count."""
    return any(
        not text.startswith("[") and not NO_DECISION_RE.fullmatch(text)
        for text in (match.group(1).strip() for match in PILOT_DECISION_RE.finditer(block))
    )


def should_keep(block: str) -> bool:
    """Return True if note should stay in fleeting-notes.md: the pilot has not closed it."""
    first_line = block.split("\n")[0].strip()
    if "🔄" in first_line:
        return True
    return not (STRUCK_THROUGH_RE.match(first_line) or has_pilot_decision(block))


def main():
    if not FLEETING.exists():
        print("fleeting-notes.md not found, nothing to do")
        return 0

    content = FLEETING.read_text(encoding="utf-8")
    header, blocks = parse_notes(content)

    if not blocks:
        print("No note blocks found, nothing to clean")
        return 0

    keep = []
    archive = []

    for block in blocks:
        if should_keep(block):
            keep.append(block)
        else:
            archive.append(block)

    if not archive:
        print("No processed notes to archive")
        return 0

    today = date.today().isoformat()

    # Append to archive
    archive_content = ARCHIVE.read_text(encoding="utf-8") if ARCHIVE.exists() else ""
    archive_section = f"\n## {today} — Auto-cleanup\n\n"
    for block in archive:
        archive_section += f"{block}\n**Категория:** auto-cleanup\n"
        if not has_pilot_decision(block):
            archive_section += f"**Разбор:** {today} — **Решение пилота:** зачёркнута пилотом\n"
        archive_section += "\n---\n\n"

    # Append at end of archive file
    if archive_content and not archive_content.endswith("\n"):
        archive_content += "\n"
    archive_content += archive_section.rstrip() + "\n"
    # Installations assembled before archive/notes/ existed do not have the directory (#959)
    ARCHIVE.parent.mkdir(parents=True, exist_ok=True)
    ARCHIVE.write_text(archive_content, encoding="utf-8")

    # Rewrite fleeting-notes.md with only kept blocks
    if keep:
        kept_section = "\n\n" + "\n\n---\n\n".join(keep) + "\n\n---\n"
    else:
        kept_section = "\n"

    FLEETING.write_text(header + kept_section, encoding="utf-8")

    print(f"Cleaned: {len(archive)} archived, {len(keep)} kept")
    return len(archive)


if __name__ == "__main__":
    archived = main()
    sys.exit(0)
