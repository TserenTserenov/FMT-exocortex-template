"""
Тесты режима --mode=delta (WP-415 Ф-В2): выбор файлов по дельте от last_synced_sha.

Реальный вызов LLM (translate_file) подменяется стабом — эти тесты проверяют
только логику выбора файлов и запись .translation-state.yaml, не перевод.
"""

import json
import subprocess
import sys
from pathlib import Path

import pytest
import yaml

sys.path.insert(0, str(Path(__file__).parent.parent))
import translate  # noqa: E402
from delivery_checks import GlossaryTerm, check_content, check_formal  # noqa: E402


def _git(repo: Path, *args: str) -> str:
    result = subprocess.run(
        ["git", *args], cwd=repo, capture_output=True, text=True, check=True
    )
    return result.stdout.strip()


@pytest.fixture
def repo(tmp_path):
    """A minimal git repo with one category-D doc file, two commits."""
    root = tmp_path / "repo"
    root.mkdir()
    _git(root, "init", "-q")
    _git(root, "config", "user.email", "test@example.com")
    _git(root, "config", "user.name", "Test")

    (root / "README.md").write_text("Первая версия.\n", encoding="utf-8")
    (root / "docs").mkdir()
    (root / "docs" / "guide.md").write_text("Гайд v1.\n", encoding="utf-8")
    _git(root, "add", ".")
    _git(root, "commit", "-q", "-m", "initial")
    first_sha = _git(root, "rev-parse", "HEAD")

    (root / "README.md").write_text("Вторая версия.\n", encoding="utf-8")
    _git(root, "add", "README.md")
    _git(root, "commit", "-q", "-m", "update readme only")

    return root, first_sha


MANIFEST = {"categories": {"D": {"files": ["README.md", "docs/"]}}}


def test_system_prompt_requires_cyrillic_free_published_output(tmp_path):
    style = tmp_path / "en-doc-style.md"
    style.write_text("Use plain English.\n", encoding="utf-8")

    prompt = translate._build_system_prompt(style, glossary={}, manifest={"exclusions": {}})

    assert "must contain no Cyrillic characters" in prompt


def _stub_args(repo_root: Path, output_dir: Path, state_file: Path | None) -> translate.argparse.Namespace:
    return translate.argparse.Namespace(
        output_dir=str(output_dir),
        state_file=str(state_file) if state_file else None,
        style=str(repo_root / "translation" / "en-doc-style.md"),
        model="stub-model",
        files=[],
    )


def test_first_run_without_state_translates_full_category_d_set(monkeypatch, repo):
    root, _ = repo
    translated_files = []

    def fake_translate_file(file_path, *_args, **_kwargs):
        translated_files.append(file_path)
        return ("stub output\n", [])

    monkeypatch.setattr(translate, "translate_file", fake_translate_file)
    monkeypatch.setattr(translate, "_find_repo_root", lambda _cwd: root)
    monkeypatch.setattr(translate, "_make_client", lambda: None)

    args = _stub_args(root, root / "en-out", state_file=None)
    exit_code = translate.run_delta(args, MANIFEST, glossary={})

    assert exit_code == 0
    assert {p.name for p in translated_files} == {"README.md", "guide.md"}

    state = yaml.safe_load((root / "en-out" / ".translation-state.yaml").read_text())
    assert state["last_synced_sha"] == _git(root, "rev-parse", "HEAD")
    assert set(state["files_translated"]) == {"README.md", "docs/guide.md"}


def test_second_run_with_state_translates_only_changed_file(monkeypatch, repo):
    root, first_sha = repo
    translated_files = []

    def fake_translate_file(file_path, *_args, **_kwargs):
        translated_files.append(file_path)
        return ("stub output\n", [])

    monkeypatch.setattr(translate, "translate_file", fake_translate_file)
    monkeypatch.setattr(translate, "_find_repo_root", lambda _cwd: root)
    monkeypatch.setattr(translate, "_make_client", lambda: None)

    state_file = root / "state" / ".translation-state.yaml"
    state_file.parent.mkdir(parents=True)
    state_file.write_text(yaml.dump({"last_synced_sha": first_sha}), encoding="utf-8")

    args = _stub_args(root, root / "en-out", state_file=state_file)
    exit_code = translate.run_delta(args, MANIFEST, glossary={})

    assert exit_code == 0
    assert [p.name for p in translated_files] == ["README.md"]  # guide.md unchanged, skipped


def test_removed_and_renamed_documents_leave_the_english_tree(monkeypatch, repo):
    root, _ = repo
    monkeypatch.setattr(translate, "translate_file", lambda *_args, **_kwargs: ("stub output\n", []))
    monkeypatch.setattr(translate, "_find_repo_root", lambda _cwd: root)
    monkeypatch.setattr(translate, "_make_client", lambda: None)

    (root / "docs" / "old.md").write_text("Старый.\n", encoding="utf-8")
    _git(root, "add", "docs/old.md")
    _git(root, "commit", "-q", "-m", "add old")
    newer_sha = _git(root, "rev-parse", "HEAD")
    _git(root, "rm", "-q", "docs/old.md")
    _git(root, "mv", "docs/guide.md", "docs/handbook.md")
    _git(root, "commit", "-q", "-m", "drop old, rename guide")

    # Outside the repository: the output of a delta run is another worktree.
    out = root.parent / "en-out"
    (out / "docs").mkdir(parents=True)
    for name in ("old.md", "guide.md", "english-only.md"):
        (out / "docs" / name).write_text("English text\n", encoding="utf-8")
    state_file = out / ".translation-state.yaml"
    state_file.write_text(yaml.dump({"last_synced_sha": newer_sha}), encoding="utf-8")

    assert translate.run_delta(_stub_args(root, out, state_file), MANIFEST, glossary={}) == 0

    assert sorted(p.name for p in (out / "docs").iterdir()) == ["english-only.md", "handbook.md"]


def test_removed_documents_outside_the_translation_scope_stay_in_the_english_tree(monkeypatch, repo):
    root, _ = repo
    monkeypatch.setattr(translate, "translate_file", lambda *_args, **_kwargs: ("stub output\n", []))
    monkeypatch.setattr(translate, "_find_repo_root", lambda _cwd: root)
    monkeypatch.setattr(translate, "_make_client", lambda: None)
    outside, excluded = "seed/notes.md", "docs/excluded.md"
    for rel in (outside, excluded):
        (root / rel).parent.mkdir(exist_ok=True)
        (root / rel).write_text("Текст.\n", encoding="utf-8")
    _git(root, "add", outside, excluded)
    _git(root, "commit", "-q", "-m", "add both")
    synced_sha = _git(root, "rev-parse", "HEAD")
    _git(root, "rm", "-q", outside, excluded)
    _git(root, "commit", "-q", "-m", "drop both")

    out = root.parent / "en-out"
    for rel in (outside, excluded):
        (out / rel).parent.mkdir(parents=True, exist_ok=True)
        (out / rel).write_text("English text\n", encoding="utf-8")
    state_file = out / ".translation-state.yaml"
    state_file.write_text(yaml.dump({"last_synced_sha": synced_sha}), encoding="utf-8")
    manifest = {"categories": {"D": {**MANIFEST["categories"]["D"], "exclude": [excluded]}}}

    assert translate.run_delta(_stub_args(root, out, state_file), manifest, glossary={}) == 0

    assert (out / outside).is_file()
    assert (out / excluded).is_file()


def test_tag_older_than_the_last_sync_drops_later_documents_and_main_restores_them(monkeypatch, repo):
    root, _ = repo
    monkeypatch.setattr(translate, "translate_file", lambda *_args, **_kwargs: ("stub output\n", []))
    monkeypatch.setattr(translate, "_find_repo_root", lambda _cwd: root)
    monkeypatch.setattr(translate, "_make_client", lambda: None)
    branch = _git(root, "rev-parse", "--abbrev-ref", "HEAD")
    _git(root, "tag", "v1.0.0")
    (root / "docs" / "later.md").write_text("Позже.\n", encoding="utf-8")
    _git(root, "add", "docs/later.md")
    _git(root, "commit", "-q", "-m", "after the release cut")

    out = root.parent / "en-out"
    state_file = out / ".translation-state.yaml"
    args = _stub_args(root, out, state_file)
    assert translate.run_delta(args, MANIFEST, glossary={}) == 0
    assert (out / "docs" / "later.md").exists()

    _git(root, "checkout", "-q", "v1.0.0")
    assert translate.run_delta(args, MANIFEST, glossary={}) == 0
    assert not (out / "docs" / "later.md").exists()
    state = yaml.safe_load(state_file.read_text(encoding="utf-8"))
    assert state["last_synced_sha"] == _git(root, "rev-parse", "v1.0.0^{commit}")

    _git(root, "checkout", "-q", branch)
    assert translate.run_delta(args, MANIFEST, glossary={}) == 0
    assert (out / "docs" / "later.md").exists()


def test_no_changes_writes_state_without_translating(monkeypatch, repo):
    root, _ = repo
    translated_files = []

    monkeypatch.setattr(
        translate, "translate_file", lambda *a, **k: translated_files.append(a) or ("x", [])
    )
    monkeypatch.setattr(translate, "_find_repo_root", lambda _cwd: root)

    head_sha = _git(root, "rev-parse", "HEAD")
    state_file = root / "state" / ".translation-state.yaml"
    state_file.parent.mkdir(parents=True)
    state_file.write_text(yaml.dump({"last_synced_sha": head_sha}), encoding="utf-8")

    args = _stub_args(root, root / "en-out", state_file=state_file)
    exit_code = translate.run_delta(args, MANIFEST, glossary={})

    assert exit_code == 0
    assert translated_files == []
    state = yaml.safe_load((root / "en-out" / ".translation-state.yaml").read_text())
    assert state["files_translated"] == []


def test_skipped_file_keeps_its_translation_and_is_retried(monkeypatch, repo):
    root, first_sha = repo
    answers = [("", ["translation_truncated: cut"]), ("New translation.\n", [])]
    seen = []

    def fake_translate_file(file_path, *_args, **_kwargs):
        seen.append(file_path.name)
        return answers[len(seen) - 1]

    monkeypatch.setattr(translate, "translate_file", fake_translate_file)
    monkeypatch.setattr(translate, "_find_repo_root", lambda _cwd: root)
    monkeypatch.setattr(translate, "_make_client", lambda: None)
    output_dir = root / "en-out"
    output_dir.mkdir()
    published = output_dir / "README.md"
    published.write_text("Old translation.\n", encoding="utf-8")
    state_file = output_dir / ".translation-state.yaml"
    state_file.write_text(yaml.dump({"last_synced_sha": first_sha}), encoding="utf-8")
    args = _stub_args(root, output_dir, state_file=state_file)

    assert translate.run_delta(args, MANIFEST, glossary={}) == 2
    state = yaml.safe_load(state_file.read_text())
    assert published.read_text(encoding="utf-8") == "Old translation.\n"
    assert (state["files_translated"], state["files_skipped"]) == ([], ["README.md"])

    # Nothing changed in git since: only the skipped file is taken again.
    assert translate.run_delta(args, MANIFEST, glossary={}) == 0
    state = yaml.safe_load(state_file.read_text())
    assert seen == ["README.md", "README.md"]
    assert published.read_text(encoding="utf-8") == "New translation.\n"
    assert (state["files_translated"], state["files_skipped"]) == (["README.md"], [])


def test_skipped_file_without_a_translation_stays_visible_to_delivery_checks(monkeypatch, repo, capsys):
    root, first_sha = repo
    monkeypatch.setattr(translate, "translate_file", lambda *a, **k: ("", ["file_too_large: big"]))
    monkeypatch.setattr(translate, "_find_repo_root", lambda _cwd: root)
    monkeypatch.setattr(translate, "_make_client", lambda: None)
    monkeypatch.setenv("GITHUB_ACTIONS", "true")
    output_dir = root / "en-out"
    output_dir.mkdir()
    state_file = output_dir / ".translation-state.yaml"
    state_file.write_text(yaml.dump({"last_synced_sha": first_sha}), encoding="utf-8")
    args = _stub_args(root, output_dir, state_file=state_file)

    for _run in range(2):  # the marker of the first run is not taken for a translation
        assert translate.run_delta(args, MANIFEST, glossary={}) == 2
        assert (output_dir / "README.md").read_text().startswith(translate.SKIP_MARKER)
        state = yaml.safe_load(state_file.read_text())
        assert (state["files_translated"], state["files_skipped"]) == (["README.md"], ["README.md"])
        assert "::warning::Not translated, will be retried by the next run: README.md" in capsys.readouterr().out


def test_delta_output_passes_delivery_checks(monkeypatch, repo):
    """End-to-end seam: run_delta's output layout must be exactly what
    delivery_checks.check_formal/check_content expect, given a real
    (source, output) path pair read from files_translated in the state file.
    """
    root, _ = repo

    def fake_translate_file(_file_path, *_args, **_kwargs):
        return ("Translated body without leftover glossary terms.\n", [])

    monkeypatch.setattr(translate, "translate_file", fake_translate_file)
    monkeypatch.setattr(translate, "_find_repo_root", lambda _cwd: root)
    monkeypatch.setattr(translate, "_make_client", lambda: None)

    output_dir = root / "en-out"
    args = _stub_args(root, output_dir, state_file=None)
    exit_code = translate.run_delta(args, MANIFEST, glossary={})
    assert exit_code == 0

    state = yaml.safe_load((output_dir / ".translation-state.yaml").read_text())
    glossary_terms = [GlossaryTerm("Первая версия", tier=1)]

    for rel in state["files_translated"]:
        source_path = root / rel
        output_path = output_dir / rel

        formal_violations = check_formal(source_path, output_path)
        assert formal_violations == []

        content_report = check_content(output_path.read_text(encoding="utf-8"), glossary_terms)
        assert content_report.passed


def test_shared_style_rules_are_numbered_without_gaps() -> None:
    """The pack pipeline tracks a rule by its number, so a lost or unnumbered rule would go unnoticed."""
    style = (Path(__file__).resolve().parents[2] / "translation" / "en-doc-style.md").read_text(encoding="utf-8")
    section = style.split("## Rules for every translated text\n", 1)[1]
    lines = section[section.index("\n1. ") :].splitlines()
    numbers = [int(line.split(".", 1)[0]) for line in lines if line[:1].isdigit()]
    unnumbered = [line for line in lines if line and not line[0].isdigit() and not line.startswith(" ")]

    assert numbers == list(range(1, len(numbers) + 1))
    assert unnumbered == []


def test_prompt_lets_style_rules_drop_work_product_references() -> None:
    """An unconditional "keep verbatim" for WP-NNN would contradict the rule that drops these references."""
    prompt = translate._build_system_prompt(Path("absent.md"), {}, {"exclusions": {"id_patterns": ["WP-\\d+"]}})

    heading = next(line for line in prompt.splitlines() if line.startswith("## Identifier patterns"))
    assert "which references to drop" in heading


def test_style_rules_are_not_delivered() -> None:
    """They quote Russian words: a delivered copy would stop the English publication."""
    manifest = json.loads((Path(__file__).resolve().parents[2] / "update-manifest.json").read_text(encoding="utf-8"))

    assert "translation/en-doc-style.md" not in {entry["path"] for entry in manifest["files"]}
