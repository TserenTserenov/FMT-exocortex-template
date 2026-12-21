#!/usr/bin/env python3
"""
Sync communication-style layers to downstream files.

Three-layer architecture (WP-388 F8, ArchGate 3 June):
  L0 (platform) - PACK-digital-platform/.../communication-style-base.md -> all downstream
  L1 (author)   - author config (--author-style)                        -> author downstream
  L2 (user)     - per-user, not managed by this script
  participant   - short copy of the L0 base rules for people who are not pilots
                  of their own IWE (WP-560); own markers, see the yaml example

Source of truth: PACK-digital-platform (ArchGate decision).
Downstream targets loaded from scripts/sync-communication-style.yaml (author-local, gitignored).
See scripts/sync-communication-style.yaml.example for the template.

Usage:
    # L0 only (all downstream from yaml config)
    python3 scripts/sync-communication-style.py --iwe-root ~/IWE

    # L0 + L1 (author downstream)
    python3 scripts/sync-communication-style.py --iwe-root ~/IWE \\
        --author-style path/to/communication-style-author.md

    # Check drift (Week Close)
    python3 scripts/sync-communication-style.py --iwe-root ~/IWE --check

    # Hermes memory export
    python3 scripts/sync-communication-style.py --iwe-root ~/IWE \\
        --author-style path/to/communication-style-author.md \\
        --hermes-export /tmp/hermes-style-rules.txt
"""

import argparse
import hashlib
import re
import sys
from pathlib import Path

try:
    import yaml
except ImportError:
    print("ERROR: PyYAML required. Install: pip install pyyaml", file=sys.stderr)
    sys.exit(1)

# L0 source of truth (Pack) - relative to IWE root
PACK_BASE_FILE = Path(
    "PACK-digital-platform/pack/digital-platform/02-domain-entities/communication-style-base.md"
)

# Fallback: FMT copy (if Pack unavailable)
FMT_BASE_FILE = Path("FMT-exocortex-template/memory/communication-style-base.md")

# Markers for markdown files
MD_START = "<!-- COMMUNICATION-STYLE-BASE-START -->"
MD_END = "<!-- COMMUNICATION-STYLE-BASE-END -->"

# Markers for JS/TS files
JS_START = "// COMMUNICATION-STYLE-BASE-START"
JS_END = "// COMMUNICATION-STYLE-BASE-END"

# Markers for the participant excerpt (layer "participant", WP-560): a short copy of
# the base rules for people who are not pilots of their own IWE (bot participants).
MD_PARTICIPANT_START = "<!-- COMMUNICATION-STYLE-PARTICIPANT-START -->"
MD_PARTICIPANT_END = "<!-- COMMUNICATION-STYLE-PARTICIPANT-END -->"
JS_PARTICIPANT_START = "// COMMUNICATION-STYLE-PARTICIPANT-START"
JS_PARTICIPANT_END = "// COMMUNICATION-STYLE-PARTICIPANT-END"

MARKERS = {
    ("markdown", False): (MD_START, MD_END),
    ("js", False): (JS_START, JS_END),
    ("markdown", True): (MD_PARTICIPANT_START, MD_PARTICIPANT_END),
    ("js", True): (JS_PARTICIPANT_START, JS_PARTICIPANT_END),
}

BASE_RULES_HEADING = "## Базовые правила (все каналы)"
# Service marks that mean nothing to a participant: decision dates, work product
# and pattern codes in brackets, distinction references.
SERVICE_BRACKETS = re.compile(
    r"\s*\((?:[^()]|\([^()]*\))*(?:решение пилота|РП-?\d|DP\.|FPF|правило регистра|WP-)(?:[^()]|\([^()]*\))*\)"
)
DISTINCTION_REF = re.compile(r"\s*Различение: DP\.D\.\d+\.?")


def load_downstream_files(script_dir: Path) -> list:
    """Load downstream targets from yaml config (author-local, gitignored)."""
    config_path = script_dir / "sync-communication-style.yaml"
    if not config_path.exists():
        example_path = script_dir / "sync-communication-style.yaml.example"
        if example_path.exists():
            print(f"WARNING: {config_path.name} not found.", file=sys.stderr)
            print(f"  Copy from .yaml.example and fill in your paths:", file=sys.stderr)
            print(f"  cp {example_path} {config_path}", file=sys.stderr)
            sys.exit(1)
        print(f"ERROR: No config at {config_path} or {example_path}", file=sys.stderr)
        sys.exit(1)

    with open(config_path, encoding="utf-8") as f:
        cfg = yaml.safe_load(f)

    if not cfg or "downstream" not in cfg:
        print(f"ERROR: {config_path} must have a 'downstream' key", file=sys.stderr)
        sys.exit(1)

    result = []
    for entry in cfg["downstream"]:
        p = entry.get("path", "")
        ftype = entry.get("type", "markdown")
        layer = entry.get("layer", "l0")
        result.append((p, ftype, layer))

    return result


def strip_frontmatter(text: str) -> str:
    """Strip YAML frontmatter."""
    if text.startswith("---"):
        parts = text.split("---", 2)
        if len(parts) >= 3:
            return parts[2].strip()
    return text.strip()


def read_base_content(iwe_root: Path) -> str:
    """Read L0 from Pack (SoT). Fallback: FMT copy."""
    pack_path = iwe_root / PACK_BASE_FILE
    if pack_path.exists():
        print(f"Source: Pack (SoT) - {pack_path}")
        return strip_frontmatter(pack_path.read_text(encoding="utf-8"))

    fmt_path = iwe_root / FMT_BASE_FILE
    if fmt_path.exists():
        print(
            f"WARNING: Pack SoT not found, falling back to FMT copy: {fmt_path}",
            file=sys.stderr,
        )
        return strip_frontmatter(fmt_path.read_text(encoding="utf-8"))

    print(f"ERROR: L0 base file not found in Pack or FMT", file=sys.stderr)
    sys.exit(1)


def read_author_content(author_path: str) -> str:
    """Read L1 communication-style-author.md."""
    path = Path(author_path)
    if not path.exists():
        print(f"ERROR: L1 author file not found: {path}", file=sys.stderr)
        sys.exit(1)
    return strip_frontmatter(path.read_text(encoding="utf-8"))


def participant_excerpt(l0: str) -> str:
    """Short participant copy of the base rules (layer "participant").

    Keeps the base rules of all channels: each rule's first paragraph and the bullet
    or table lines right after it (rule 8 kinds, rule 9 dictionary). Drops the
    elaborations, the pilot register and service marks. Fails loudly when the
    base-rules section is missing, so a renamed heading never ships an empty copy.
    """
    start = l0.find(BASE_RULES_HEADING)
    if start < 0:
        print(
            f"ERROR: section '{BASE_RULES_HEADING}' not found in the style base",
            file=sys.stderr,
        )
        sys.exit(1)
    end = l0.find("\n## ", start + len(BASE_RULES_HEADING))
    section = l0[start : end if end >= 0 else len(l0)]
    rules = re.split(r"\n(?=\d+\. \*\*)", section)[1:]
    kept = []
    for rule in rules:
        lines = rule.split("\n")
        block = [lines[0]]
        for line in lines[1:]:
            if not line.strip():
                continue
            if not line.startswith(("   - ", "   |")):
                break
            block.append(line)
        kept.append(DISTINCTION_REF.sub("", SERVICE_BRACKETS.sub("", "\n".join(block))))
    return "\n".join(kept)


def content_for(layer_mode: str, l0: str, l1: str) -> str:
    """Content a target of the given layer receives."""
    if layer_mode == "participant":
        return participant_excerpt(l0)
    if layer_mode == "l0+l1" and l1:
        return merge_l0_l1(l0, l1)
    return l0


def merge_l0_l1(l0: str, l1: str) -> str:
    """Merge L0 + L1 into single block for author downstream."""
    if not l1:
        return l0
    return f"""{l0}

---

<!-- L1: авторские правила (поверх L0) -->

{l1}"""


def generate_hermes_export(l0: str, l1: str, output_path: str) -> None:
    """Generate compact rules text for Hermes memory/skill."""
    merged = merge_l0_l1(l0, l1)

    # Extract numbered rules
    rules = []
    for line in merged.split("\n"):
        line = line.strip()
        if re.match(r"^\d+\.\s+\*\*", line) or re.match(r"^###\s+R\d+", line):
            # Strip markdown bold
            clean = re.sub(r"\*\*([^*]+)\*\*", r"\1", line)
            rules.append(clean)

    header = "# Правила разговорного стиля IWE (L0 + L1)\n"
    header += "# Автогенерация: sync-communication-style.py\n"
    header += f"# Правил: {len(rules)}\n\n"

    content = header + "\n".join(rules) + "\n"

    Path(output_path).write_text(content, encoding="utf-8")
    print(f"  HERMES  {output_path} ({len(rules)} rules)")


def update_markdown(
    path: Path, content: str, markers: tuple = (MD_START, MD_END)
) -> bool:
    """Update markdown file between MD markers."""
    if not path.exists():
        print(f"WARNING: file not found: {path}")
        return False

    start, end = markers
    text = path.read_text(encoding="utf-8")
    pattern = f"({re.escape(start)})\\n*.*?\\n*({re.escape(end)})"
    replacement = f"{start}\n\n{content}\n\n{end}"
    # A function replacement: a plain string would lose backslashes of the content.
    new_text, count = re.subn(pattern, lambda _: replacement, text, flags=re.DOTALL)

    if count == 0:
        print(f"WARNING: markers not found in {path}")
        return False

    path.write_text(new_text, encoding="utf-8")
    print(f"  OK  {path}")
    return True


def update_js(path: Path, content: str, markers: tuple = (JS_START, JS_END)) -> bool:
    """Update JS/TS file between JS markers."""
    if not path.exists():
        print(f"WARNING: file not found: {path}")
        return False

    start, end = markers
    text = path.read_text(encoding="utf-8")
    escaped = content.replace("\\", "\\\\").replace("`", "\\`").replace("$", "\\$")
    pattern = f"({re.escape(start)})\\n*.*?\\n*({re.escape(end)})"
    replacement = f"{start}\n{escaped}\n{end}"
    # A function replacement: a plain string would lose backslashes of the content.
    new_text, count = re.subn(pattern, lambda _: replacement, text, flags=re.DOTALL)

    if count == 0:
        print(f"WARNING: markers not found in {path}")
        return False

    path.write_text(new_text, encoding="utf-8")
    print(f"  OK  {path}")
    return True


def extract_between_markers(text: str, start_marker: str, end_marker: str) -> str:
    """Extract content between markers."""
    pattern = f"{re.escape(start_marker)}\\n*(.+?)\\n*{re.escape(end_marker)}"
    m = re.search(pattern, text, re.DOTALL)
    if m:
        return m.group(1).strip()
    return ""


def check_drift(iwe_root: Path, l0_content: str, downstream_files: list) -> int:
    """Check downstream copies against SoT. Returns drift count."""
    l0_hash = hashlib.md5(l0_content.encode()).hexdigest()
    drift_count = 0

    print(f"\nSoT md5: {l0_hash}")
    print(f"Checking {len(downstream_files)} downstream files...\n")

    for rel_path, ftype, layer_mode in downstream_files:
        path = iwe_root / rel_path
        if not path.exists():
            print(f"  MISS  {rel_path} (not found)")
            drift_count += 1
            continue

        text = path.read_text(encoding="utf-8")

        markers = MARKERS.get((ftype, layer_mode == "participant"))
        if markers is None:
            print(f"  WARN  {rel_path} (unknown type {ftype})")
            drift_count += 1
            continue
        embedded = extract_between_markers(text, *markers)

        if not embedded:
            print(f"  WARN  {rel_path} (no markers)")
            drift_count += 1
            continue

        # For l0+l1 files, take only L0 part (before the "---" and "<!-- L1:" of merge_l0_l1)
        if layer_mode == "l0+l1" and "<!-- L1:" in embedded:
            embedded = (
                embedded.split("<!-- L1:")[0].rstrip().removesuffix("---").rstrip()
            )

        reference = content_for(layer_mode, l0_content, "")
        # JS target stores escaped content (see update_js) - compare with escaped
        # reference, otherwise eternal DRIFT (M4, WP-388 F8 review).
        if ftype == "js":
            reference = (
                reference.replace("\\", "\\\\").replace("`", "\\`").replace("$", "\\$")
            )
        expected_hash = hashlib.md5(reference.encode()).hexdigest()

        embedded_hash = hashlib.md5(embedded.encode()).hexdigest()

        if embedded_hash == expected_hash:
            print(f"  OK    {rel_path}")
        else:
            print(f"  DRIFT {rel_path} (md5: {embedded_hash})")
            drift_count += 1

    return drift_count


def main():
    parser = argparse.ArgumentParser(
        description="Sync communication style layers to downstream files (SoT: PACK-digital-platform)"
    )
    parser.add_argument(
        "--author-style",
        help="Path to L1 author style file (communication-style-author.md)",
    )
    parser.add_argument(
        "--hermes-export",
        help="Path to write Hermes-compatible rules export",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="Only check for drift (md5 comparison), don't write",
    )
    parser.add_argument(
        "--iwe-root",
        default=str(Path.home() / "IWE"),
        help="IWE workspace root (default: ~/IWE)",
    )
    args = parser.parse_args()

    iwe_root = Path(args.iwe_root)
    script_dir = iwe_root / "FMT-exocortex-template" / "scripts"
    downstream_files = load_downstream_files(script_dir)
    l0 = read_base_content(iwe_root)
    l1 = read_author_content(args.author_style) if args.author_style else ""

    # Drift check mode
    if args.check:
        drift_count = check_drift(iwe_root, l0, downstream_files)
        if drift_count == 0:
            print(f"\nAll copies in sync.")
        else:
            print(f"\n{drift_count} drift(s) found. Run without --check to fix.")
        return 0 if drift_count == 0 else 1

    # Sync mode
    ok_count = 0
    failed = []

    print(
        f"Syncing L0 ({len(l0)} chars)"
        + (f" + L1 ({len(l1)} chars)" if l1 else "")
        + "..."
    )

    for rel_path, ftype, layer_mode in downstream_files:
        path = iwe_root / rel_path
        if not path.exists():
            print(f"  MISS  {rel_path} (not found)")
            failed.append(rel_path)
            continue

        content = content_for(layer_mode, l0, l1)
        markers = MARKERS.get((ftype, layer_mode == "participant"))
        updater = {"markdown": update_markdown, "js": update_js}.get(ftype)
        if updater is None or markers is None:
            print(f"  WARN  {rel_path} (unknown type {ftype})")
            failed.append(rel_path)
        elif updater(path, content, markers):
            ok_count += 1
        else:
            failed.append(rel_path)

    # Hermes export
    if args.hermes_export:
        generate_hermes_export(l0, l1, args.hermes_export)

    print(f"Done: {ok_count} updated, {len(failed)} failed.")
    if failed:
        print(
            "ERROR: not updated, check the targets in sync-communication-style.yaml: "
            + ", ".join(failed),
            file=sys.stderr,
        )
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
