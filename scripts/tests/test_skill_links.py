"""Link contract of scripts/skill_links.py (WP-592 Ф7, DRR-f7-skills-delivery-links)."""
from __future__ import annotations

import importlib.util
import os
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts" / "skill_links.py"
SPEC = importlib.util.spec_from_file_location("skill_links", SCRIPT)
skill_links = importlib.util.module_from_spec(SPEC)
sys.modules["skill_links"] = skill_links  # dataclasses resolve field types through sys.modules
SPEC.loader.exec_module(skill_links)


def make_skill(ws: Path, name: str, runs_on: str = "[claude, kimi, codex]", audience: str = "user") -> None:
    skill = ws / ".claude" / "skills" / name
    skill.mkdir(parents=True, exist_ok=True)
    (skill / "SKILL.md").write_text(
        f"---\nname: {name}\naudience: {audience}\nruns_on: {runs_on}\n---\n\nBody.\n", encoding="utf-8")
    (skill / "ref.txt").write_text("resource", encoding="utf-8")


@pytest.fixture
def ws(tmp_path: Path) -> Path:
    make_skill(tmp_path, "think")
    make_skill(tmp_path, "wp-new")
    make_skill(tmp_path, "day-close", runs_on="[claude, kimi]")
    make_skill(tmp_path, "author-mode", audience="author")
    return tmp_path


def links(ws: Path) -> dict[str, str]:
    folder = ws / ".agents" / "skills"
    return {p.name: os.readlink(p) for p in folder.iterdir() if p.is_symlink()} if folder.is_dir() else {}


def test_links_only_skills_codex_can_run_with_relative_targets(ws: Path) -> None:
    report = skill_links.sync(ws, "codex")
    assert report.created == ["think", "wp-new"]
    assert links(ws) == {"think": "../../.claude/skills/think", "wp-new": "../../.claude/skills/wp-new"}
    # the agent reads the skill and its resources through the link
    assert (ws / ".agents" / "skills" / "think" / "ref.txt").read_text() == "resource"


def test_dsh_gets_the_codex_selection_in_its_own_folder(ws: Path) -> None:
    # issue #1742: the DSH desktop app scans <project>/.dsh/skills; pilot decision
    # 2026-12-10 gives DSH the skills Codex runs.
    report = skill_links.sync(ws, "dsh")
    assert report.created == ["think", "wp-new"]
    folder = ws / ".dsh" / "skills"
    assert {p.name: os.readlink(p) for p in folder.iterdir()} == {
        "think": "../../.claude/skills/think", "wp-new": "../../.claude/skills/wp-new"}
    assert not (ws / ".agents").exists()


def test_cli_agent_dsh(ws: Path) -> None:
    out = subprocess.run([sys.executable, str(SCRIPT), "--workspace", str(ws), "--agent", "dsh"],
                         capture_output=True, text=True)
    assert out.returncode == 0 and "skill links: 2 new" in out.stdout
    assert (ws / ".dsh" / "skills" / "think" / "ref.txt").read_text() == "resource"


def test_second_run_changes_nothing(ws: Path) -> None:
    skill_links.sync(ws, "codex")
    report = skill_links.sync(ws, "codex")
    assert report.created == [] and report.removed == [] and sorted(report.kept) == ["think", "wp-new"]


def test_foreign_directory_with_skill_name_is_left_untouched(ws: Path) -> None:
    own = ws / ".agents" / "skills" / "think"
    own.mkdir(parents=True)
    (own / "SKILL.md").write_text("user's own copy", encoding="utf-8")
    report = skill_links.sync(ws, "codex")
    assert (own / "SKILL.md").read_text() == "user's own copy"
    assert not own.is_symlink()
    assert any(c.startswith("think:") for c in report.conflicts)
    assert report.created == ["wp-new"]


def test_foreign_symlink_elsewhere_is_left_untouched(ws: Path, tmp_path_factory: pytest.TempPathFactory) -> None:
    elsewhere = tmp_path_factory.mktemp("elsewhere")
    folder = ws / ".agents" / "skills"
    folder.mkdir(parents=True)
    (folder / "think").symlink_to(elsewhere, target_is_directory=True)
    (folder / "unrelated").symlink_to(elsewhere, target_is_directory=True)
    report = skill_links.sync(ws, "codex")
    assert os.readlink(folder / "think") == str(elsewhere)
    assert os.readlink(folder / "unrelated") == str(elsewhere)
    assert [c for c in report.conflicts if c.startswith("think:")]
    assert "unrelated" not in report.removed


def test_link_removed_when_skill_leaves_selection(ws: Path) -> None:
    skill_links.sync(ws, "codex")
    make_skill(ws, "wp-new", runs_on="[claude, kimi]")  # fallback lost: codex no longer runs it
    report = skill_links.sync(ws, "codex")
    assert report.removed == ["wp-new"]
    assert links(ws) == {"think": "../../.claude/skills/think"}


def test_dangling_own_link_removed_when_skill_deleted(ws: Path) -> None:
    skill_links.sync(ws, "codex")
    (ws / ".claude" / "skills" / "wp-new" / "SKILL.md").unlink()
    (ws / ".claude" / "skills" / "wp-new" / "ref.txt").unlink()
    (ws / ".claude" / "skills" / "wp-new").rmdir()
    report = skill_links.sync(ws, "codex")
    assert report.removed == ["wp-new"]
    assert not (ws / ".agents" / "skills" / "wp-new").is_symlink()


def test_dry_run_changes_nothing(ws: Path) -> None:
    report = skill_links.sync(ws, "codex", dry_run=True)
    assert report.created == ["think", "wp-new"]
    assert not (ws / ".agents").exists()


def test_agent_folder_that_is_a_file_is_a_conflict(ws: Path) -> None:
    (ws / ".agents").mkdir()
    (ws / ".agents" / "skills").write_text("not a dir", encoding="utf-8")
    report = skill_links.sync(ws, "codex")
    assert report.created == [] and len(report.conflicts) == 1
    assert (ws / ".agents" / "skills").read_text() == "not a dir"


def test_symlink_failure_is_refused_without_copy(ws: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    def no_symlinks(self, target, target_is_directory=False):
        raise OSError(1, "Operation not permitted")
    monkeypatch.setattr(Path, "symlink_to", no_symlinks)
    report = skill_links.sync(ws, "codex")
    assert report.created == []
    assert sorted(r.split(":", 1)[0] for r in report.refused) == ["think", "wp-new"]
    assert list((ws / ".agents" / "skills").iterdir()) == []  # nothing copied


def test_cli_reports_and_exits_zero_on_conflict(ws: Path) -> None:
    (ws / ".agents" / "skills" / "think").mkdir(parents=True)
    out = subprocess.run([sys.executable, str(SCRIPT), "--workspace", str(ws)], capture_output=True, text=True)
    assert out.returncode == 0
    assert "CONFLICT: think:" in out.stdout and "link: wp-new" in out.stdout
    assert "skill links: 1 new, 0 kept, 0 removed, 1 conflicts, 0 refused" in out.stdout


def test_cli_without_skills_dir_fails(tmp_path: Path) -> None:
    out = subprocess.run([sys.executable, str(SCRIPT), "--workspace", str(tmp_path)], capture_output=True, text=True)
    assert out.returncode == 2 and ".claude/skills not found" in out.stderr


# --- regressions from the review of 2026-11-25 ---------------------------------

def test_skill_folder_pointing_outside_is_refused_and_stays_stable(ws: Path, tmp_path_factory: pytest.TempPathFactory) -> None:
    outside = tmp_path_factory.mktemp("outside-skill")
    (outside / "SKILL.md").write_text("---\nname: outer\naudience: user\nruns_on: [kimi, codex]\n---\n", encoding="utf-8")
    (ws / ".claude" / "skills" / "outer").symlink_to(outside, target_is_directory=True)
    first = skill_links.sync(ws, "codex")
    second = skill_links.sync(ws, "codex")
    for report in (first, second):
        assert [r for r in report.refused if r.startswith("outer:")]
        assert not [c for c in report.conflicts if c.startswith("outer:")]
    assert "outer" not in links(ws)


def test_skill_alias_inside_skills_folder_is_kept_on_rerun(ws: Path) -> None:
    (ws / ".claude" / "skills" / "think-alias").symlink_to("think", target_is_directory=True)
    skill_links.sync(ws, "codex")
    report = skill_links.sync(ws, "codex")
    assert "think-alias" in report.kept and report.removed == []


def test_unhashable_runs_on_skips_only_that_skill(ws: Path) -> None:
    make_skill(ws, "broken", runs_on="[[codex]]")
    report = skill_links.sync(ws, "codex")
    assert report.created == ["think", "wp-new"]


def test_dot_agents_as_symlink_is_a_conflict_and_nothing_is_written(ws: Path, tmp_path_factory: pytest.TempPathFactory) -> None:
    shared = tmp_path_factory.mktemp("shared")
    (ws / ".agents").symlink_to(shared, target_is_directory=True)
    report = skill_links.sync(ws, "codex")
    assert report.created == [] and len(report.conflicts) == 1
    assert list(shared.iterdir()) == []


def test_agent_skills_folder_as_symlink_is_a_conflict(ws: Path, tmp_path_factory: pytest.TempPathFactory) -> None:
    shared = tmp_path_factory.mktemp("shared-skills")
    (ws / ".agents").mkdir()
    (ws / ".agents" / "skills").symlink_to(shared, target_is_directory=True)
    report = skill_links.sync(ws, "codex")
    assert report.created == [] and len(report.conflicts) == 1
    assert list(shared.iterdir()) == []


def test_rerun_with_conflict_is_stable(ws: Path) -> None:
    (ws / ".agents" / "skills" / "think").mkdir(parents=True)
    skill_links.sync(ws, "codex")
    report = skill_links.sync(ws, "codex")
    assert report.created == [] and report.kept == ["wp-new"]
    assert [c for c in report.conflicts if c.startswith("think:")]


def test_cli_dry_run_prints_would_link(ws: Path) -> None:
    out = subprocess.run([sys.executable, str(SCRIPT), "--workspace", str(ws), "--dry-run"], capture_output=True, text=True)
    assert out.returncode == 0 and "would link: think" in out.stdout
    assert not (ws / ".agents").exists()


def test_relative_workspace_argument(ws: Path) -> None:
    out = subprocess.run([sys.executable, str(SCRIPT), "--workspace", "."], capture_output=True, text=True, cwd=ws)
    assert out.returncode == 0 and "skill links: 2 new" in out.stdout
    assert links(ws)["think"] == "../../.claude/skills/think"


def test_linked_skill_moved_outside_is_unlinked_and_refused(ws: Path, tmp_path_factory: pytest.TempPathFactory) -> None:
    skill_links.sync(ws, "codex")
    moved = tmp_path_factory.mktemp("moved") / "wp-new"
    (ws / ".claude" / "skills" / "wp-new").rename(moved)
    (ws / ".claude" / "skills" / "wp-new").symlink_to(moved, target_is_directory=True)
    report = skill_links.sync(ws, "codex")
    assert report.removed == ["wp-new"]
    assert [r for r in report.refused if r.startswith("wp-new:")]
    assert "wp-new" not in links(ws)


# --- WP-592 F16: Kimi Code's own folder, and old copies replaced on the person's choice (#1878) ---

def test_kimi_gets_its_own_selection_in_kimi_code_skills(ws: Path) -> None:
    report = skill_links.sync(ws, "kimi")
    assert report.created == ["day-close", "think", "wp-new"]  # day-close is kimi-only
    folder = ws / ".kimi-code" / "skills"
    assert {p.name: os.readlink(p) for p in folder.iterdir()} == {
        n: f"../../.claude/skills/{n}" for n in ("day-close", "think", "wp-new")}
    assert (folder / "day-close" / "ref.txt").read_text() == "resource"
    assert not (ws / ".agents").exists()


def old_copy(ws: Path, name: str, text: str) -> Path:
    copy = ws / ".agents" / "skills" / name
    copy.mkdir(parents=True)
    (copy / "SKILL.md").write_text(text, encoding="utf-8")
    return copy


def test_conflict_says_whether_the_old_copy_differs(ws: Path) -> None:
    old_copy(ws, "think", "stale text")
    same = ws / ".agents" / "skills" / "wp-new"
    same.mkdir(parents=True)
    for f in ("SKILL.md", "ref.txt"):
        (same / f).write_bytes((ws / ".claude" / "skills" / "wp-new" / f).read_bytes())
    report = skill_links.sync(ws, "codex")
    assert any("think: old copy" in c and "differs from .claude/skills/think" in c for c in report.conflicts)
    assert any("wp-new: old copy" in c and "same as .claude/skills/wp-new" in c for c in report.conflicts)
    assert report.adoptable == ["think", "wp-new"]
    hint = next(line for line in report.lines(False) if line.startswith("HINT: 2 old copies"))
    assert "skill_links.py" in hint and f'--workspace "{report.workspace}" --agent {report.agent} --adopt NAME' in hint


def test_adopt_moves_only_the_chosen_copy_into_a_backup_and_links(ws: Path) -> None:
    old_copy(ws, "think", "stale text")
    kept = old_copy(ws, "wp-new", "another stale text")
    report = skill_links.sync(ws, "codex", adopt=frozenset({"think"}))
    link = ws / ".agents" / "skills" / "think"
    assert link.is_symlink() and os.readlink(link) == "../../.claude/skills/think"
    assert report.backup is not None and (report.backup / "think" / "SKILL.md").read_text() == "stale text"
    assert report.backup.parent == ws / ".backups" / "skill-copies"
    assert report.adopted == ["think"] and report.created == ["think"]
    assert (kept / "SKILL.md").read_text() == "another stale text" and not kept.is_symlink()
    assert any(line.startswith(f"ADOPTED: old copies kept in {report.backup}") for line in report.lines(False))


def test_adopt_all_dry_run_changes_nothing(ws: Path) -> None:
    copy = old_copy(ws, "think", "stale text")
    report = skill_links.sync(ws, "codex", dry_run=True, adopt_all=True)
    assert report.adopted == ["think"] and "would adopt: think" in report.lines(True)
    assert (copy / "SKILL.md").read_text() == "stale text" and not copy.is_symlink()
    assert not (ws / ".backups").exists()


def test_adopt_never_takes_a_file_or_a_foreign_link(ws: Path, tmp_path_factory: pytest.TempPathFactory) -> None:
    folder = ws / ".agents" / "skills"
    folder.mkdir(parents=True)
    (folder / "think").write_text("a file", encoding="utf-8")
    elsewhere = tmp_path_factory.mktemp("elsewhere")
    (folder / "wp-new").symlink_to(elsewhere, target_is_directory=True)
    report = skill_links.sync(ws, "codex", adopt_all=True)
    assert report.adopted == [] and not (ws / ".backups").exists()
    assert (folder / "think").read_text() == "a file" and os.readlink(folder / "wp-new") == str(elsewhere)


def test_adopt_of_a_name_without_an_old_copy_is_refused(ws: Path) -> None:
    report = skill_links.sync(ws, "codex", adopt=frozenset({"think"}))
    assert report.adopted == [] and report.created == ["think", "wp-new"]
    assert any(r.startswith("think: ") and "nothing adopted" in r for r in report.refused)


def test_cli_adopt(ws: Path) -> None:
    old_copy(ws, "think", "stale text")
    out = subprocess.run([sys.executable, str(SCRIPT), "--workspace", str(ws), "--adopt", "think"],
                         capture_output=True, text=True)
    assert out.returncode == 0 and "adopt: think" in out.stdout and "ADOPTED: old copies kept in" in out.stdout
    assert (ws / ".agents" / "skills" / "think").is_symlink()


# --- independent review of #1888: a link that cannot be created, false "same as", unsafe backup ---

def test_copy_is_put_back_when_the_link_cannot_be_created(ws: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    copy = old_copy(ws, "think", "stale text")
    def no_symlinks(self, target, target_is_directory=False):
        raise OSError(1, "Operation not permitted")
    monkeypatch.setattr(Path, "symlink_to", no_symlinks)
    report = skill_links.sync(ws, "codex", adopt=frozenset({"think"}))
    assert (copy / "SKILL.md").read_text() == "stale text" and not copy.is_symlink()
    assert report.adopted == [] and not any(line.startswith("ADOPTED") for line in report.lines(False))
    think = [r for r in report.refused if r.startswith("think:")]
    assert think[0].startswith("think: cannot create a symlink")
    assert think[1:] == ["think: no link could be created, the old copy is put back in place"]


def test_backups_as_a_symlink_is_refused(ws: Path, tmp_path_factory: pytest.TempPathFactory) -> None:
    copy = old_copy(ws, "think", "stale text")
    outside = tmp_path_factory.mktemp("outside-backups")
    (ws / ".backups").symlink_to(outside, target_is_directory=True)
    report = skill_links.sync(ws, "codex", adopt_all=True)
    assert (copy / "SKILL.md").read_text() == "stale text" and list(outside.iterdir()) == []
    assert [r for r in report.refused if r.startswith("think:")] == [
        f"think: {ws / '.backups'} is a symlink, the old copy is left untouched"]


@pytest.mark.parametrize("extra", ["tags", ".git", "__pycache__"])
def test_names_dircmp_ignores_by_default_still_make_the_copy_differ(ws: Path, extra: str) -> None:
    copy = ws / ".agents" / "skills" / "wp-new"
    copy.mkdir(parents=True)
    for f in ("SKILL.md", "ref.txt"):
        (copy / f).write_bytes((ws / ".claude" / "skills" / "wp-new" / f).read_bytes())
    (copy / extra).mkdir()
    (copy / extra / "note.md").write_text("my notes", encoding="utf-8")
    assert skill_links.copy_state(copy, ws / ".claude" / "skills" / "wp-new") == "differs from"


def test_a_folder_where_the_skill_has_a_file_differs(ws: Path) -> None:
    copy = ws / ".agents" / "skills" / "wp-new"
    copy.mkdir(parents=True)
    (copy / "SKILL.md").write_bytes((ws / ".claude" / "skills" / "wp-new" / "SKILL.md").read_bytes())
    (copy / "ref.txt").mkdir()
    (copy / "ref.txt" / "notes.md").write_text("my notes", encoding="utf-8")
    assert skill_links.copy_state(copy, ws / ".claude" / "skills" / "wp-new") == "differs from"


def test_unreadable_copy_does_not_stop_the_pass(ws: Path) -> None:
    skill = ws / ".claude" / "skills" / "think"
    copy = old_copy(ws, "think", (skill / "SKILL.md").read_text())  # same files: the comparison goes down
    (copy / "ref.txt").write_bytes((skill / "ref.txt").read_bytes())
    (skill / "locked").mkdir()  # a folder both have: its listing is read
    locked = copy / "locked"
    locked.mkdir()
    locked.chmod(0)
    try:
        report = skill_links.sync(ws, "codex")
    finally:
        locked.chmod(0o755)
    assert any("think: old copy" in c and "cannot be compared with" in c for c in report.conflicts)
    assert report.created == ["wp-new"]


def test_adopt_when_the_agent_folder_cannot_be_used_names_the_skill(ws: Path) -> None:
    (ws / ".agents").mkdir()
    (ws / ".agents" / "skills").write_text("not a dir", encoding="utf-8")
    report = skill_links.sync(ws, "codex", adopt=frozenset({"think"}))
    assert report.refused == ["think: nothing adopted, the agent folder cannot be used"]


def test_kimi_adopt_uses_its_own_folder_and_backup(ws: Path) -> None:
    copy = ws / ".kimi-code" / "skills" / "day-close"
    copy.mkdir(parents=True)
    (copy / "SKILL.md").write_text("stale", encoding="utf-8")
    report = skill_links.sync(ws, "kimi", adopt=frozenset({"day-close"}))
    assert (ws / ".kimi-code" / "skills" / "day-close").is_symlink()
    assert report.backup is not None and report.backup.name.startswith("kimi-")
    assert (report.backup / "day-close" / "SKILL.md").read_text() == "stale"

