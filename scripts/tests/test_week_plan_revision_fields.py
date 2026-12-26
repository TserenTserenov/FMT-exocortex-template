"""Tests for scripts/week-plan-revision-fields.py (WP-602 F18, week-close step 11a).

Each test builds a throwaway governance repository whose origin is a local bare repository
placed under a ".../github.com/<owner>/<repo>.git" path, so the GitHub remote check passes
without network.
"""
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parent.parent / "week-plan-revision-fields.py"
PLAN = "current/WeekPlan W52 2026-12-21.md"
WEEK = "2026-W52"


def run_git(cwd, *args):
    subprocess.run(["git", "-C", str(cwd), *args], check=True, capture_output=True)


def collect(repo, plan=PLAN, week=WEEK, commit=None):
    done = subprocess.run(
        [sys.executable, str(SCRIPT), "--repo", str(repo), "--plan", plan, "--week", week, *(["--commit", commit] if commit is not None else [])],
        capture_output=True,
        text=True,
        check=False,
    )
    return done.returncode, done.stdout, done.stderr


@pytest.fixture
def governance(tmp_path):
    origin = tmp_path / "github.com" / "someone" / "DS-strategy.git"
    origin.parent.mkdir(parents=True)
    subprocess.run(["git", "init", "-q", "--bare", "-b", "main", str(origin)], check=True)
    work = tmp_path / "work"
    subprocess.run(["git", "clone", "-q", str(origin), str(work)], check=True, capture_output=True)
    run_git(work, "config", "user.email", "t@example.invalid")
    run_git(work, "config", "user.name", "t")
    run_git(work, "checkout", "-q", "-b", "main")
    (work / "README.md").write_text("governance\n")
    run_git(work, "add", "README.md")
    run_git(work, "commit", "-q", "-m", "init")
    run_git(work, "push", "-q", "origin", "main")
    return work


def commit_plan(work, content: bytes, push=True):
    target = work / PLAN
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(content)
    run_git(work, "add", PLAN)
    run_git(work, "commit", "-q", "-m", "plan")
    if push:
        run_git(work, "push", "-q", "origin", "main")
    return subprocess.run(["git", "-C", str(work), "rev-parse", "HEAD"], check=True, capture_output=True, text=True).stdout.strip()


def test_fields_hash_raw_blob_bytes_with_crlf_and_bom(governance):
    content = "\ufeff# План W52\r\n| Главное | РП |\r\n".encode("utf-8")
    commit = commit_plan(governance, content)

    code, out, err = collect(governance)

    assert code == 0, err
    fields = json.loads(out)
    assert fields == {
        "week": WEEK,
        "repo": "DS-strategy",
        "path": PLAN,
        "commit": commit,
        "snapshot_sha256": hashlib.sha256(content).hexdigest(),
    }


def test_commit_is_the_last_plan_commit_on_the_server_not_a_later_one(governance):
    plan_commit = commit_plan(governance, b"# plan\n")
    (governance / "other.md").write_text("x\n")
    run_git(governance, "add", "other.md")
    run_git(governance, "commit", "-q", "-m", "other")
    run_git(governance, "push", "-q", "origin", "main")

    code, out, _ = collect(governance)

    assert code == 0
    assert json.loads(out)["commit"] == plan_commit


def test_plan_not_pushed_is_refused(governance):
    commit_plan(governance, b"# plan\n", push=False)

    code, out, err = collect(governance)

    assert code == 3
    assert out == ""
    assert "push it first" in err


def test_working_copy_differs_from_server_is_refused(governance):
    commit_plan(governance, b"# plan\n")
    (governance / PLAN).write_bytes(b"# plan, edited after the push\n")

    code, out, err = collect(governance)

    assert code == 4
    assert out == ""
    assert "differs" in err


def test_week_not_matching_the_plan_file_date_is_refused(governance):
    commit_plan(governance, b"# plan\n")

    code, _, err = collect(governance, week="2026-W51")

    assert code == 2
    assert "2026-W52" in err


@pytest.mark.parametrize("plan", ["../escape.md", "/abs/plan.md", "current//plan.md", "current\\plan.md"])
def test_unsafe_plan_paths_are_refused(governance, plan):
    code, _, err = collect(governance, plan=plan)

    assert code == 2
    assert "relative path" in err


@pytest.mark.parametrize("week", ["2026-52", "2026-W54", "2026-W00"])
def test_invalid_weeks_are_refused(governance, week):
    code, _, _ = collect(governance, week=week)

    assert code == 2


def test_non_github_origin_is_refused(governance, tmp_path):
    other = tmp_path / "elsewhere" / "repo.git"
    other.parent.mkdir(parents=True)
    subprocess.run(["git", "init", "-q", "--bare", str(other)], check=True)
    run_git(governance, "remote", "set-url", "origin", str(other))

    code, _, err = collect(governance)

    assert code == 5
    assert "GitHub" in err


def test_archived_plan_of_the_previous_week_is_accepted(governance):
    archived = "archive/week-plans/WeekPlan W51 2026-12-14.md"
    target = governance / archived
    target.parent.mkdir(parents=True)
    target.write_bytes(b"# W51\n")
    run_git(governance, "add", archived)
    run_git(governance, "commit", "-q", "-m", "archive")
    run_git(governance, "push", "-q", "origin", "main")

    code, out, err = collect(governance, plan=archived, week="2026-W51")

    assert code == 0, err
    assert json.loads(out)["path"] == archived


@pytest.mark.parametrize(
    "plan",
    ["WeekPlan W52 2026-12-21.md", "current/old/WeekPlan W52.md", "current/WeekReport W52.md", "current/weekplan W52.md", "current/WeekPlan W52.txt"],
)
def test_plans_outside_the_gateway_locations_are_refused(governance, plan):
    code, _, err = collect(governance, plan=plan)

    assert code == 2
    assert "current/WeekPlan" in err


def test_impossible_date_in_the_plan_name_is_refused(governance):
    code, _, err = collect(governance, plan="current/WeekPlan W09 2026-02-30.md", week="2026-W09")

    assert code == 2
    assert "impossible date" in err


def test_empty_repo_argument_is_refused(governance):
    code, _, err = collect("")

    assert code == 2
    assert "--repo is empty" in err


def test_windows_line_endings_in_the_working_copy_match_the_server_version(governance):
    commit = commit_plan(governance, b"# plan\n| a |\n")
    run_git(governance, "config", "core.autocrlf", "true")
    (governance / PLAN).write_bytes(b"# plan\r\n| a |\r\n")

    code, out, err = collect(governance)

    assert code == 0, err
    assert json.loads(out)["commit"] == commit
    assert json.loads(out)["snapshot_sha256"] == hashlib.sha256(b"# plan\n| a |\n").hexdigest()


@pytest.mark.parametrize(
    "remote",
    ["git@github-personal:someone/DS-strategy.git", "https://github.com/someone/DS-strategy", "git@github.com:someone/DS-strategy.git"],
)
def test_github_remote_forms_give_the_repository_name(remote):
    import importlib.util

    spec = importlib.util.spec_from_file_location("week_plan_revision_fields", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)

    assert module.GITHUB_REMOTE.search(remote).group(2) == "DS-strategy"


def test_confirmed_version_is_collected_after_the_plan_changed_and_moved_to_the_archive(governance):
    content = "# W52\n\n- **Главное дело:** Слить https://github.com/someone/DS-strategy/pull/7\n".encode("utf-8")
    confirmed = commit_plan(governance, content)
    commit_plan(governance, content + b"results\n")
    (governance / "archive/week-plans").mkdir(parents=True)
    run_git(governance, "mv", PLAN, "archive/week-plans/")
    run_git(governance, "commit", "-q", "-m", "archive")
    run_git(governance, "push", "-q", "origin", "main")

    code, out, err = collect(governance, commit=confirmed)

    assert code == 0, err
    fields = json.loads(out)
    assert fields["path"] == PLAN
    assert fields["commit"] == confirmed
    assert fields["snapshot_sha256"] == hashlib.sha256(content).hexdigest()


def test_confirmed_version_absent_from_the_server_is_refused(governance):
    commit_plan(governance, b"# plan\n")
    local_only = commit_plan(governance, b"# plan 2\n", push=False)

    code, out, err = collect(governance, commit=local_only)

    assert code == 3
    assert out == ""
    assert "this version of the plan" in err


def test_confirmed_version_without_the_plan_file_is_refused(governance):
    before_plan = subprocess.run(
        ["git", "-C", str(governance), "rev-parse", "HEAD"], check=True, capture_output=True, text=True
    ).stdout.strip()
    commit_plan(governance, b"# plan\n")

    code, _, err = collect(governance, commit=before_plan)

    assert code == 3
    assert "this version of the plan" in err


@pytest.mark.parametrize("commit", ["", "HEAD", "abc1234", "--all"])
def test_confirmed_version_must_be_a_full_hash(governance, commit):
    commit_plan(governance, b"# plan\n")

    code, out, _ = collect(governance, commit=commit)

    assert code == 2
    assert out == ""


def test_plan_already_moved_away_on_the_server_is_not_reported_as_an_unpushed_edit(governance):
    commit_plan(governance, b"# plan\n")
    (governance / "archive/week-plans").mkdir(parents=True)
    run_git(governance, "mv", PLAN, "archive/week-plans/")
    run_git(governance, "commit", "-q", "-m", "archive")
    run_git(governance, "push", "-q", "origin", "main")

    code, out, err = collect(governance)

    assert code == 6
    assert out == ""
    assert "cat-file" in err


def test_plan_deleted_only_in_the_working_copy_is_refused(governance):
    commit_plan(governance, b"# plan\n")
    (governance / PLAN).unlink()

    code, out, err = collect(governance)

    assert code == 4
    assert out == ""
    assert "missing in the working copy" in err


def test_confirmed_version_pushed_only_to_another_branch_is_refused(governance):
    commit_plan(governance, b"# plan\n")
    run_git(governance, "checkout", "-q", "-b", "draft")
    on_draft = commit_plan(governance, b"# draft plan\n", push=False)
    run_git(governance, "push", "-q", "origin", "draft")

    code, out, err = collect(governance, commit=on_draft)

    assert code == 3
    assert out == ""
    assert "this version of the plan" in err


@pytest.mark.parametrize(
    ("plan", "week"),
    [("current/WeekReport W52.md", WEEK), ("../escape.md", WEEK), (PLAN, "2026-W51")],
)
def test_path_and_week_rules_also_apply_to_a_confirmed_version(governance, plan, week):
    confirmed = commit_plan(governance, b"# plan\n")

    code, out, _ = collect(governance, plan=plan, week=week, commit=confirmed)

    assert code == 2
    assert out == ""


@pytest.mark.parametrize(
    "sample",
    [
        "seed/strategy/current/WeekPlan W1.md",
        "roles/strategist/prompts/session-prep.md",
        "memory/templates-dayplan.md",
        ".claude/skills/day-open/templates.md",
    ],
)
def test_main_task_is_the_first_line_after_the_title_in_every_plan_sample(sample):
    # The server reads the main task only from the first non-empty line after the plan title.
    text = (SCRIPT.parent.parent / sample).read_text(encoding="utf-8")

    titles = re.findall(r"^# WeekPlan W.*\n\s*(.*)$", text, flags=re.MULTILINE)

    assert titles, "the sample has no plan title"
    assert all(line.startswith("- **Главное дело:** ") for line in titles)
