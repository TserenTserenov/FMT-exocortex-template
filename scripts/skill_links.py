#!/usr/bin/env python3
"""Per-skill links that let another agent see the workspace skills (WP-592 Ф7).

Codex reads skills only from <workspace>/.agents/skills, not from .claude/skills;
DeepSeek Harness (dsh) gets its own <workspace>/.dsh/skills, which its desktop
application does read, since there every agent preset owns its own skill
scanner and a profile-level customSkillDirs never reaches it (issue #1742).
Instead of copies (a second editable version that drifts), this program puts one
relative symlink per skill into the agent's folder, pointing at the skill in
.claude/skills. Which skills: skill_agents.select_for(agent) — user skills that
list the agent in runs_on (decision DRR-f7-skills-delivery-links, 2026-11-25).

Link contract:
  * only skills from the selection get a link;
  * a link is "ours" when it is a symlink whose target resolves inside
    <workspace>/.claude/skills; only ours are created, replaced or removed;
  * anything else at a link's place (a real directory, a file, a symlink
    elsewhere) is left untouched and reported as a conflict;
  * an own link whose skill left the selection or no longer exists is removed;
  * no copy fallback: where a symlink cannot be created, the skill is reported
    and the agent setup guide explains the manual step.

Kimi Code (0.11 and newer, WP-592 F16) reads <project>/.kimi-code/skills and
<project>/.agents/skills, never .claude/skills: its own folder gets the skills
that list kimi in runs_on (pilot decision 2026-12-16). Kimi Code reads the
Codex folder as well, so the template keeps every codex skill also for kimi
(skill_agents.check reports a codex-only skill).

Old copies (issue #1878, WP-592 F16). A real folder of a wanted skill at a
link's place is a conflict; the line says whether it differs from the skill in
.claude/skills. Only on the person's explicit choice (--adopt NAME, repeatable,
or --adopt-all) such a folder is moved whole into
<workspace>/.backups/skill-copies/<agent>-<UTC time>/<name> and the link takes
its place; every other folder stays untouched. Files and foreign symlinks are
never adopted. The output names the backup and how to put the copy back.

Usage:
  python3 skill_links.py --workspace DIR [--agent codex|kimi|dsh] [--dry-run]
                         [--adopt NAME ... | --adopt-all]
Exit 0 after a completed pass (conflicts and refused links are reported on
stdout, they do not fail an install); 2 on bad arguments or unreadable skills.
"""
from __future__ import annotations

import argparse
import filecmp
import os
import sys
import time
from dataclasses import dataclass, field
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import skill_agents  # noqa: E402  (sibling module, path set above)

AGENT_FOLDERS = {"codex": Path(".agents") / "skills", "kimi": Path(".kimi-code") / "skills",
                 "dsh": Path(".dsh") / "skills"}
# Whose runs_on decides the selection. DSH has no inventory of its own yet: it
# gets the skills Codex runs — no Claude-only helper, hook or memory path
# (pilot decision 2026-12-10, issue #1742) — until skills list dsh in runs_on.
SELECTION_AGENT = {"codex": "codex", "kimi": "kimi", "dsh": "codex"}
BACKUP_ROOT = Path(".backups") / "skill-copies"


@dataclass
class Report:
    created: list[str] = field(default_factory=list)
    removed: list[str] = field(default_factory=list)
    kept: list[str] = field(default_factory=list)
    conflicts: list[str] = field(default_factory=list)
    refused: list[str] = field(default_factory=list)
    adopted: list[str] = field(default_factory=list)
    adoptable: list[str] = field(default_factory=list)  # conflicts that are real folders of a skill
    backup: Path | None = None
    workspace: Path | None = None
    agent: str = ""

    def lines(self, dry_run: bool) -> list[str]:
        verb = "would " if dry_run else ""
        out = [f"{verb}link: {n}" for n in self.created]
        out += [f"{verb}unlink: {n}" for n in self.removed]
        out += [f"{verb}adopt: {n}" for n in self.adopted]
        out += [f"CONFLICT: {n}" for n in self.conflicts]
        out += [f"REFUSED: {n}" for n in self.refused]
        if self.adopted and self.backup is not None:
            out.append(f"ADOPTED: old copies {'would be ' if dry_run else ''}kept in {self.backup}; to put one back, "
                       f"remove its link and move the folder back (mv {self.backup}/<name> <the agent folder>/)")
        if self.adoptable:
            out.append(f"HINT: {len(self.adoptable)} old copies ({', '.join(self.adoptable)}); to replace them by links "
                       f"with a backup, run: python3 \"{Path(__file__).resolve()}\" --workspace \"{self.workspace}\" --agent {self.agent} "
                       "--adopt NAME (or --adopt-all); update.sh does not take this key; see docs/AGENT-VENDOR-SETUP.md")
        out.append(
            f"skill links: {len(self.created)} new, {len(self.kept)} kept, {len(self.removed)} removed, "
            f"{len(self.conflicts)} conflicts, {len(self.refused)} refused"
        )
        return out


def link_target(path: Path) -> Path:
    """Where a symlink points after one step: its parent resolved, its own target not.

    One step only, so a skill folder that is itself a symlink does not move the
    answer outside .claude/skills (that skill is refused before linking instead).
    """
    return Path(os.path.normpath(os.path.join(os.path.realpath(path.parent), os.readlink(path))))


def is_own_link(path: Path, skills_root: Path) -> bool:
    """A symlink pointing (one step) at an entry inside skills_root; dangling ones included."""
    return path.is_symlink() and link_target(path).parent == skills_root


def skill_inside(name: str, skills_root: Path) -> bool:
    """The skill folder, after every symlink is resolved, still lies inside skills_root."""
    return skills_root in Path(os.path.realpath(skills_root / name)).parents


def folder_problem(folder: Path) -> str:
    """Why the agent folder cannot be used, or '' when it is usable (absent or a plain directory)."""
    for level in (folder.parent, folder):
        if level.is_symlink():
            return f"{level} is a symlink; links there would land in another place, nothing linked"
        if level.exists() and not level.is_dir():
            return f"{level} is not a directory; nothing linked"
    return ""


def copy_state(copy: Path, skill: Path) -> str:
    """How the old copy compares with the skill: "same as", "differs from" or "cannot be compared with".

    Byte for byte and recursively, nothing ignored (dircmp's default skips .git, tags, __pycache__):
    a false "same as" could make a person delete a copy that holds their own notes.
    """
    def same(left: Path, right: Path) -> bool:
        cmp = filecmp.dircmp(left, right, ignore=[])
        if cmp.left_only or cmp.right_only or cmp.common_funny or cmp.funny_files:
            return False
        _, mismatch, errors = filecmp.cmpfiles(left, right, cmp.common_files, shallow=False)
        return not mismatch and not errors and all(same(left / d, right / d) for d in cmp.common_dirs)
    try:
        return "same as" if same(copy, skill) else "differs from"
    except (OSError, RecursionError):  # an unreadable folder must not stop the whole pass
        return "cannot be compared with"


def backup_problem(backup: Path) -> str:
    """Why the backup folder cannot take a copy, or '' (a link would carry the copy out of the workspace)."""
    for level in (backup.parent.parent, backup.parent):  # <workspace>/.backups, .backups/skill-copies
        if level.is_symlink():
            return f"{level} is a symlink"
        if level.exists() and not level.is_dir():
            return f"{level} is not a directory"
    return ""


def adopt_copy(entry: Path, backup: Path, report: Report, dry_run: bool) -> bool:
    """Move the old copy into backup/<name>; True when the place is free for the link."""
    problem = backup_problem(backup)
    if problem:
        report.refused.append(f"{entry.name}: {problem}, the old copy is left untouched")
        return False
    report.adopted.append(entry.name)
    if dry_run:
        return True
    try:
        backup.mkdir(parents=True, exist_ok=True)
        os.rename(entry, backup / entry.name)  # same workspace: a rename, never a copy and delete
    except OSError as exc:
        report.adopted.remove(entry.name)
        report.refused.append(f"{entry.name}: cannot move the old copy to {backup} ({exc.strerror}), left untouched")
        return False
    return True


def put_back(name: str, folder: Path, backup: Path, report: Report) -> None:
    """The link could not be created: return the moved copy to its place, so the agent keeps the skill."""
    report.adopted.remove(name)
    try:
        os.rename(backup / name, folder / name)
        report.refused.append(f"{name}: no link could be created, the old copy is put back in place")
    except OSError as exc:
        report.refused.append(f"{name}: no link could be created and the old copy stays in {backup / name} "
                              f"({exc.strerror}); move it back by hand")


def remove_link(entry: Path, report: Report, dry_run: bool) -> None:
    report.removed.append(entry.name)
    if dry_run:
        return
    try:
        if entry.is_symlink():  # re-check right before unlink: never remove a real file
            entry.unlink()
    except OSError as exc:
        report.removed.remove(entry.name)
        report.refused.append(f"{entry.name}: cannot remove the old link ({exc.strerror})")


def create_link(name: str, folder: Path, skills_root: Path, report: Report, dry_run: bool) -> None:
    if not skill_inside(name, skills_root):
        report.refused.append(f"{name}: the skill folder points outside .claude/skills, not linked")
        return
    report.created.append(name)
    if dry_run:
        return
    try:
        folder.mkdir(parents=True, exist_ok=True)
        relative = os.path.relpath(skills_root / name, os.path.realpath(folder))
        (folder / name).symlink_to(relative, target_is_directory=True)
    except OSError as exc:
        report.created.remove(name)
        report.refused.append(f"{name}: cannot create a symlink ({exc.strerror}); see docs/AGENT-VENDOR-SETUP.md")


def sync(workspace: Path, agent: str, dry_run: bool = False, adopt: frozenset[str] | None = None,
         adopt_all: bool = False) -> Report:
    skills_root = Path(os.path.realpath(workspace / ".claude" / "skills"))
    folder = workspace / AGENT_FOLDERS[agent]
    wanted = set(skill_agents.select_for(SELECTION_AGENT[agent], skills_root))
    adopt = adopt or frozenset()
    report = Report(workspace=workspace, agent=agent)
    report.backup = workspace / BACKUP_ROOT / f"{agent}-{time.strftime('%Y%m%dT%H%M%SZ', time.gmtime())}"
    problem = folder_problem(folder)
    if problem:
        report.conflicts.append(problem)
        report.refused += [f"{name}: nothing adopted, the agent folder cannot be used" for name in sorted(adopt)]
        return report

    occupied: set[str] = set()  # wanted names whose place holds something that is not ours
    for entry in sorted(folder.iterdir()) if folder.is_dir() else []:
        if not is_own_link(entry, skills_root):
            if entry.name not in wanted:
                continue
            copy = entry.is_dir() and not entry.is_symlink()
            if copy and (adopt_all or entry.name in adopt) and skill_inside(entry.name, skills_root):
                if adopt_copy(entry, report.backup, report, dry_run):
                    continue  # the place is free: the link is created below
            occupied.add(entry.name)
            if copy:
                state = copy_state(entry, skills_root / entry.name)
                report.conflicts.append(f"{entry.name}: old copy {entry}, {state} .claude/skills/{entry.name}; left untouched")
                report.adoptable.append(entry.name)
            else:
                report.conflicts.append(f"{entry.name}: {entry} is not our link, left untouched")
            continue
        current = entry.name in wanted and link_target(entry) == skills_root / entry.name \
            and skill_inside(entry.name, skills_root) and (skills_root / entry.name / "SKILL.md").is_file()
        if current:
            report.kept.append(entry.name)
        else:
            remove_link(entry, report, dry_run)

    for name in sorted(wanted - set(report.kept) - occupied):
        create_link(name, folder, skills_root, report, dry_run)
    if not dry_run:
        for name in [n for n in report.adopted if n not in report.created]:
            put_back(name, folder, report.backup, report)
    refused_names = {line.split(":", 1)[0] for line in report.refused}
    for name in sorted(adopt - set(report.adopted) - refused_names):
        report.refused.append(f"{name}: {folder / name} is not an old copy folder of a {agent} skill, nothing adopted")
    return report


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--workspace", type=Path, required=True)
    parser.add_argument("--agent", choices=sorted(AGENT_FOLDERS), default="codex")
    parser.add_argument("--dry-run", action="store_true")
    choice = parser.add_mutually_exclusive_group()
    choice.add_argument("--adopt", action="append", default=[], metavar="NAME",
                        help="replace the old copy NAME by a link, the copy goes to .backups/skill-copies/")
    choice.add_argument("--adopt-all", action="store_true", help="the same for every old copy of a wanted skill")
    args = parser.parse_args(argv)
    if not (args.workspace / ".claude" / "skills").is_dir():
        print(f"ERROR: {args.workspace}/.claude/skills not found", file=sys.stderr)
        return 2
    try:
        report = sync(args.workspace, args.agent, args.dry_run, frozenset(args.adopt), args.adopt_all)
    except Exception as exc:  # install/update print this line and go on; no traceback for users
        print(f"ERROR: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    print("\n".join(report.lines(args.dry_run)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
