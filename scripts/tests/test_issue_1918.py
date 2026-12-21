"""Tests for the participant layer of scripts/sync-communication-style.py (WP-560).

The participant copy is a short version of the base rules for people who are not
pilots of their own IWE: first paragraph of each base rule plus the bullet or table
lines right after it, without the pilot register and service marks.
"""

import subprocess
import sys
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parents[1] / "sync-communication-style.py"
BASE = """# Style

## Базовые правила (все каналы)

1. **First rule.** Keep it short (решение пилота 01.01.2026). Tail `x`.
   More detail that participants do not need.
2. **Kinds.** Seven kinds:
   - **System** — runs.
   - **Method** — a way of acting.

   Правила:
   - long elaboration
3. **Dictionary.** Use the table. Различение: DP.D.291.

   | Word | Say |
   |---|---|
   | канон | главная версия |

## Правила разговорного регистра (агент → пилот)

6. **«Дальше:» - pilot only.**
"""
PARTICIPANT_JS = (
    "const p = `\n// COMMUNICATION-STYLE-BASE-START\nold\n// COMMUNICATION-STYLE-BASE-END\n"
    "// COMMUNICATION-STYLE-PARTICIPANT-START\nold\n// COMMUNICATION-STYLE-PARTICIPANT-END\n`;\n"
)


@pytest.fixture
def root(tmp_path):
    scripts = tmp_path / "FMT-exocortex-template" / "scripts"
    pack = tmp_path / "PACK-digital-platform/pack/digital-platform/02-domain-entities"
    for folder in (scripts, pack, tmp_path / "app"):
        folder.mkdir(parents=True)
    (pack / "communication-style-base.md").write_text(
        f"---\nid: x\n---\n{BASE}", encoding="utf-8"
    )
    (tmp_path / "app/instructions.ts").write_text(PARTICIPANT_JS, encoding="utf-8")
    return tmp_path


def run(root, layers, *args):
    lines = ["downstream:"]
    for layer in layers:
        lines += [
            '  - path: "app/instructions.ts"',
            "    type: js",
            f"    layer: {layer}",
        ]
    config = root / "FMT-exocortex-template/scripts/sync-communication-style.yaml"
    config.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--iwe-root", str(root), *args],
        capture_output=True,
        text=True,
        check=False,
    )


def participant_block(root):
    text = (root / "app/instructions.ts").read_text(encoding="utf-8")
    start = text.index("// COMMUNICATION-STYLE-PARTICIPANT-START")
    return text[start : text.index("// COMMUNICATION-STYLE-PARTICIPANT-END")]


def test_participant_copy_keeps_rules_and_drops_register_and_marks(root):
    result = run(root, ["participant"])
    assert result.returncode == 0, result.stdout + result.stderr
    block = participant_block(root)
    assert "1. **First rule.** Keep it short. Tail \\`x\\`." in block
    assert "   - **Method** — a way of acting." in block
    assert "   | канон | главная версия |" in block
    for absent in (
        "More detail",
        "long elaboration",
        "решение пилота",
        "DP.D",
        "агент → пилот",
        "Дальше",
    ):
        assert absent not in block, absent


def test_both_layers_share_one_file_and_check_agrees(root):
    assert run(root, ["l0", "participant"], "--check").returncode == 1
    result = run(root, ["l0", "participant"])
    assert result.returncode == 0, result.stdout + result.stderr
    text = (root / "app/instructions.ts").read_text(encoding="utf-8")
    base = text[
        text.index("// COMMUNICATION-STYLE-BASE-START") : text.index(
            "// COMMUNICATION-STYLE-BASE-END"
        )
    ]
    assert "агент → пилот" in base
    assert "агент → пилот" not in participant_block(root)
    assert run(root, ["l0", "participant"], "--check").returncode == 0


def test_missing_base_rules_section_stops_without_writing(root):
    pack = (
        root
        / "PACK-digital-platform/pack/digital-platform/02-domain-entities/communication-style-base.md"
    )
    pack.write_text(
        "---\nid: x\n---\n# Style\n\n## Other\n\n1. **Rule.**\n", encoding="utf-8"
    )
    result = run(root, ["participant"])
    assert result.returncode == 1
    assert "Базовые правила" in result.stderr
    assert (root / "app/instructions.ts").read_text(encoding="utf-8") == PARTICIPANT_JS
