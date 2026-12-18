"""Tests for scripts/week-plan-revision-fields.py (WP-602 F18, week-close step 11a).

Each test builds a throwaway governance repository whose origin is a local bare repository
placed under a ".../github.com/<owner>/<repo>.git" path, so the GitHub remote check passes
without network.
"""
import hashlib
import json
import subprocess
import sys
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parent.parent / "week-plan-revision-fields.py"
PLAN = "current/WeekPlan W52 2026-12-21.md"
WEEK = "2026-W52"


def run_git(cwd, *args):
    subprocess.run(["git", "-C", str(cwd), *args], check=True, capture_output=True)


def collect(repo, plan=PLAN, week=WEEK):
    done = subprocess.run(
        [sys.executable, str(SCRIPT), "--repo", str(repo), "--plan", plan, "--week", week],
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
