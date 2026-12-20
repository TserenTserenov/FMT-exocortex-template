"""Regression tests for scripts/sync-communication-style.py.

A wrong target path must fail loudly: the gateway block moved to another file and
the sync kept reporting success while the copy went stale (WP-560).
"""

import subprocess
import sys
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parents[1] / "sync-communication-style.py"
RULES = "# Rules\n\n1. Use `code`, ${var}, \\d and C:\\new."
JS_BLOCK = "const p = `\n// COMMUNICATION-STYLE-BASE-START\nold\n// COMMUNICATION-STYLE-BASE-END\n`;\n"
MD_BLOCK = "<!-- COMMUNICATION-STYLE-BASE-START -->\nold\n<!-- COMMUNICATION-STYLE-BASE-END -->\n"


@pytest.fixture
def root(tmp_path):
    scripts = tmp_path / "FMT-exocortex-template" / "scripts"
    pack = tmp_path / "PACK-digital-platform/pack/digital-platform/02-domain-entities"
    for folder in (scripts, pack, tmp_path / "app"):
        folder.mkdir(parents=True)
    (pack / "communication-style-base.md").write_text(
        f"---\nid: x\n---\n{RULES}\n", encoding="utf-8"
    )
    (tmp_path / "app/instructions.ts").write_text(JS_BLOCK, encoding="utf-8")
    (tmp_path / "app/index.ts").write_text("export {};\n", encoding="utf-8")
    (tmp_path / "app/rules.md").write_text(MD_BLOCK, encoding="utf-8")
    return tmp_path


def run(root, targets, *args, layer="l0"):
    lines = ["downstream:"]
    for path, kind in targets:
        lines += [f'  - path: "{path}"', f"    type: {kind}", f"    layer: {layer}"]
    config = root / "FMT-exocortex-template/scripts/sync-communication-style.yaml"
    config.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--iwe-root", str(root), *args],
        capture_output=True,
        text=True,
        check=False,
    )


def test_sync_keeps_special_characters_and_check_agrees(root):
    targets = [("app/instructions.ts", "js"), ("app/rules.md", "markdown")]
    assert run(root, targets, "--check").returncode == 1
    result = run(root, targets)
    assert result.returncode == 0, result.stdout + result.stderr
    assert RULES in (root / "app/rules.md").read_text(encoding="utf-8")
    escaped = "# Rules\n\n1. Use \\`code\\`, \\${var}, \\\\d and C:\\\\new."
    assert escaped in (root / "app/instructions.ts").read_text(encoding="utf-8")
    assert run(root, targets, "--check").returncode == 0


@pytest.mark.parametrize("kind", ["js", "markdown"])
def test_target_without_markers_fails_and_stays_untouched(root, kind):
    result = run(root, [("app/index.ts", kind), ("app/rules.md", "markdown")])
    assert result.returncode == 1
    assert "app/index.ts" in result.stderr
    assert (root / "app/index.ts").read_text(encoding="utf-8") == "export {};\n"
    assert RULES in (root / "app/rules.md").read_text(encoding="utf-8")


@pytest.mark.parametrize("args", [(), ("--check",)])
@pytest.mark.parametrize(
    "target",
    [("app/gone.ts", "js"), ("{{BOT}}/rules.md", "markdown"), ("app/rules.md", "typo")],
)
def test_unusable_target_is_not_success(root, target, args):
    result = run(root, [target], *args)
    assert result.returncode == 1
    assert target[0] in result.stdout
    assert (root / "app/rules.md").read_text(encoding="utf-8") == MD_BLOCK


@pytest.mark.parametrize(
    "target", [("app/instructions.ts", "js"), ("app/rules.md", "markdown")]
)
def test_author_layer_is_written_and_check_agrees(root, target):
    author = root / "author.md"
    author.write_text("Author rule\n", encoding="utf-8")
    result = run(root, [target], "--author-style", str(author), layer="l0+l1")
    assert result.returncode == 0, result.stdout + result.stderr
    assert "Author rule" in (root / target[0]).read_text(encoding="utf-8")
    assert run(root, [target], "--check", layer="l0+l1").returncode == 0


def test_missing_author_file_stops_before_writing(root):
    result = run(
        root, [("app/rules.md", "markdown")], "--author-style", str(root / "none.md")
    )
    assert result.returncode == 1
    assert (root / "app/rules.md").read_text(encoding="utf-8") == MD_BLOCK
