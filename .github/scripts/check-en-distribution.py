#!/usr/bin/env python3
"""Check an English distribution tree against the Russian tree it was built from (WP-529 F288).

usage: check-en-distribution.py RU_DIR EN_DIR

1. The manifest names exactly the files of the tree, with their real checksums.
2. Every translated document still has its Russian source (translate.py removes a translation
   with its source, but only from the moment that rule appeared).
3. Files that are byte-identical in the Russian tree are byte-identical in the English one:
   two translations of one program drift apart in behaviour, not only in wording.
"""
import hashlib
import json
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

import yaml

# The last two are service files of en-draft; they are not published.
NOT_IN_MANIFEST = {"update-manifest.json", ".translation-state.yaml", "badge-data.json"}
# Tiny files (empty markers, one-line stubs) coincide by chance.
MIN_COPY_SIZE = 200


def tracked(root: Path) -> list[str]:
    listing = subprocess.run(["git", "ls-files", "-z"], cwd=root, capture_output=True, text=True, check=True)
    return [rel for rel in listing.stdout.split("\0") if rel and (root / rel).is_file() and not (root / rel).is_symlink()]


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def manifest_problems(en: Path) -> list[str]:
    listed = {f["path"]: f["sha256"] for f in json.loads((en / "update-manifest.json").read_text("utf-8"))["files"]}
    present = set(tracked(en)) - NOT_IN_MANIFEST
    problems = [f"manifest names a missing file: {rel}" for rel in sorted(set(listed) - present)]
    problems += [f"file is not in the manifest: {rel}" for rel in sorted(present - set(listed))]
    problems += [
        f"checksum differs from the manifest: {rel}"
        for rel in sorted(present & set(listed))
        if digest(en / rel) != listed[rel]
    ]
    return problems


def orphan_problems(ru: Path, en: Path) -> list[str]:
    manifest = yaml.safe_load((ru / "translation-manifest.yaml").read_text("utf-8"))
    patterns = [pattern.rstrip("/") for pattern in manifest["categories"]["D"]["files"]]
    return [
        f"translated document has no Russian source: {rel}"
        for rel in tracked(en)
        if rel.endswith(".md")
        and any(rel == pattern or rel.startswith(f"{pattern}/") for pattern in patterns)
        and not (ru / rel).is_file()
    ]


def copy_problems(ru: Path, en: Path) -> list[str]:
    groups: dict[str, list[str]] = defaultdict(list)
    for rel in tracked(ru):
        if (ru / rel).stat().st_size >= MIN_COPY_SIZE:
            groups[digest(ru / rel)].append(rel)
    problems = []
    for group in groups.values():
        shipped = [rel for rel in group if (en / rel).is_file()]
        if len({digest(en / rel) for rel in shipped}) > 1:
            problems.append(f"copies of one file differ: {', '.join(shipped)}")
    return problems


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: check-en-distribution.py RU_DIR EN_DIR", file=sys.stderr)
        return 2
    ru, en = Path(sys.argv[1]), Path(sys.argv[2])
    problems = manifest_problems(en) + orphan_problems(ru, en) + copy_problems(ru, en)
    for problem in problems:
        print(f"FAIL: {problem}")
    if not problems:
        print(f"PASS: {len(tracked(en))} files agree with the manifest and with the Russian tree")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
