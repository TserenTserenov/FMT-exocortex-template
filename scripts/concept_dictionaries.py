"""Find dictionaries kept next to the concept graph (rule AR.352 of PACK-agent-rules, WP-620 F6).

A concept and its Russian and English names live only in the Pack; everyone reads the graph.
This module finds mappings that pair a concept with a name outside the Pack: a Russian word
or an entity code on the left, an English name on the right. Russian-to-Russian rewrites
(privacy replacements) are not dictionaries and are not reported.
"""

from __future__ import annotations

import csv
import re
from pathlib import Path

import yaml

CYRILLIC = re.compile(r"[\u0400-\u052F]")
LATIN = re.compile(r"[A-Za-z]")
ENTITY_CODE = re.compile(r"^[A-Z]+(?:\.[A-Z0-9]+)+\.\d+$")
MIN_PAIRS = 1
SCANNED = ("*.yaml", "*.yml", "*.csv")


def is_pair(key: object, value: object) -> bool:
    """A Russian word or an entity code mapped to an English name.

    A single letter is transliteration (code letters), not a concept.
    """
    if not isinstance(key, str) or not isinstance(value, str) or len(key.strip()) < 2:
        return False
    left = bool(CYRILLIC.search(key)) or bool(ENTITY_CODE.match(key))
    right = bool(LATIN.search(value)) and not CYRILLIC.search(value)
    return left and right


def yaml_pair_maps(data: object, path: str = "") -> list[str]:
    """Dotted paths of mappings that hold at least MIN_PAIRS concept-to-name pairs."""
    found = []
    if isinstance(data, dict):
        if sum(is_pair(k, v) for k, v in data.items()) >= MIN_PAIRS:
            found.append(path)
        for key, value in data.items():
            found += yaml_pair_maps(value, f"{path}.{key}" if path else str(key))
    elif isinstance(data, list):
        for index, item in enumerate(data):
            found += yaml_pair_maps(item, f"{path}[{index}]")
    return found


def csv_has_pairs(text: str) -> bool:
    """A table whose rows pair a Russian (or code) column with an English column."""
    rows = list(csv.reader(text.splitlines()))
    pairs = sum(
        any(is_pair(row[i], row[j]) for i in range(len(row)) for j in range(len(row)) if i != j)
        for row in rows[1:]
    )
    return pairs >= MIN_PAIRS


def find_dictionaries(root: Path) -> set[str]:
    """`file` or `file:dotted.path` for every dictionary found under `root` (.git skipped)."""
    found = set()
    for pattern in SCANNED:
        for path in root.rglob(pattern):
            if ".git" in path.relative_to(root).parts:
                continue
            rel = path.relative_to(root).as_posix()
            text = path.read_text(encoding="utf-8")
            if path.suffix == ".csv":
                if csv_has_pairs(text):
                    found.add(rel)
                continue
            for document in yaml.safe_load_all(text):
                found |= {f"{rel}:{dotted}" if dotted else rel for dotted in yaml_pair_maps(document)}
    return found
