"""Column names of the WP registry and the week plan, read from document-formats.json.
# SNAPSHOT — synced manually via script-promote.sh from FMT-exocortex-template/scripts/. Do not edit here directly.

A person or a template edition may name a column differently («Ст», «Статус», «Status»). The names
live in one file, so that every program that reads or writes these tables knows the same ones.
How a header cell is compared is written in "rules" of the file itself, for its readers in other
languages. A name the file does not have is unknown: it is never guessed.

Programs that read the file in another language or repository take their test examples from
scripts/tests/fixtures/document-formats-examples.json, the same ones this module is tested with.
"""

from __future__ import annotations

import json
import re
from functools import lru_cache
from pathlib import Path
from typing import Container

FORMATS_FILE = Path(__file__).with_name("document-formats.json")
FORMAT_VERSION = 1
MARKS = re.compile(r"[*_~`]")


class FormatError(ValueError):
    """The description of the formats cannot be used."""


class DocumentFormat:
    """Names of the columns of one document."""

    def __init__(self, name: str, description: dict):
        self._fields: dict[str, str] = {}
        for field, names in description["columns"].items():
            for column in names:
                if not _key(column):
                    raise FormatError(f"{name}: у столбца {field} пустое название")
                known = self._fields.setdefault(_key(column), field)
                if known != field:
                    raise FormatError(f"{name}: название «{column}» дано двум столбцам, {known} и {field}")
        with_note = description.get("columns_with_note", [])
        unknown = set(with_note) - description["columns"].keys()
        if unknown:
            raise FormatError(f"{name}: в columns_with_note неизвестные столбцы: {', '.join(sorted(unknown))}")
        noted = [re.escape(key) for key, field in self._fields.items() if field in with_note]
        self._with_note = re.compile(rf"({'|'.join(noted)})\b") if noted else None

    def field(self, cell: str) -> str | None:
        """The field a header cell names, or None."""
        key = _key(cell)
        if key in self._fields:
            return self._fields[key]
        noted = self._with_note.match(key) if self._with_note else None
        return self._fields[noted.group(1)] if noted else None

    def fields(self, header: list[str]) -> list[str | None]:
        """The field of every header cell, in the order of the cells."""
        return [self.field(cell) for cell in header]

    def positions(self, header: list[str]) -> dict[str, int]:
        """Index of each known column; of two columns with one meaning the left one counts."""
        found: dict[str, int] = {}
        for index, field in enumerate(self.fields(header)):
            if field is not None:
                found.setdefault(field, index)
        return found


def plan_row_columns(columns: Container[str]) -> tuple[str, str]:
    """Fields that hold the number and the title of a WP in a week plan with these columns.

    Without a number column a plan with a work column keeps the number in the WP column (#1152).
    """
    if "number" in columns:
        return "number", "wp" if "wp" in columns else "work"
    return "wp", "work" if "work" in columns else "wp"


def _key(cell: str) -> str:
    return " ".join(MARKS.sub("", cell).split()).lower()


def parse_formats(text: str) -> dict[str, DocumentFormat]:
    description = json.loads(text)
    version = description.get("format_version")
    if version != FORMAT_VERSION:
        raise FormatError(f"версия описания форматов {version!r}, программа понимает {FORMAT_VERSION}")
    return {name: DocumentFormat(name, document) for name, document in description["documents"].items()}


@lru_cache(maxsize=None)
def load_format(document: str) -> DocumentFormat:
    """The format of "registry" or "week_plan"."""
    return parse_formats(FORMATS_FILE.read_text(encoding="utf-8"))[document]
