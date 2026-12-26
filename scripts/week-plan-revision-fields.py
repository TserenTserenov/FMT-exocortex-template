#!/usr/bin/env python3
"""Fields for the gateway tools mark_week_plan_revised and mark_week_main_result (WP-602 F18).

Prints one JSON object {week, repo, path, commit, snapshot_sha256} for a weekly plan that is
already on the default branch of the governance repository's origin. The agent passes these
fields to the tool unchanged; the server re-checks them against the participant's connected
repository, so this script only collects, it proves nothing by itself.

- commit: the last commit that touched the plan on origin/<default branch> after a fetch, not the
  local one (a publication by cherry-pick gives the server copy another hash).
- snapshot_sha256: SHA-256 of the raw Git blob bytes at that commit (no newline or encoding
  normalisation: the server hashes the same bytes).
- With --commit the fields describe that earlier version of the plan instead (the one confirmed before
  the main task was done, week-close step 11b). It must be on origin/<default branch>; the working copy
  is not compared, because the plan is edited during the week and may already be in the archive.
- Without --commit the working-copy file must hash (with the repository's own clean filters, so autocrlf on Windows
  does not matter) to that blob, so the version the participant is shown is the one they look at.
- The plan must sit where the gateway accepts it: directly in current/ or archive/week-plans/, the
  file name starting with "WeekPlan" and ending with ".md"; a YYYY-MM-DD in the name must be a real
  date in the given ISO week. The same rules as gateway-mcp week-plan-mark.ts, so the participant is
  not asked to confirm a plan the gateway would refuse.

Usage: week-plan-revision-fields.py --repo <governance repo dir> --plan <path in repo> --week YYYY-Www [--commit SHA]
Exit: 0 ok; 2 invalid arguments; 3 plan (or the given version of it) not on the server's default branch; 4 working copy differs
from the server version; 5 origin is not a GitHub repository; 6 git failed.
"""
import argparse
import datetime
import hashlib
import json
import re
import subprocess
import sys

ISO_WEEK = re.compile(r"^(\d{4})-W(\d{2})$")
COMMIT_SHA = re.compile(r"[0-9a-f]{40}")
FILE_DATE = re.compile(r"(\d{4})-(\d{2})-(\d{2})")
PLAN_FOLDERS = ("current", "archive/week-plans")
# github.com URLs and SSH host aliases such as git@github-personal:owner/repo.git
GITHUB_REMOTE = re.compile(
    r"(?:github\.com[:/]|^[^@/\s]+@github[A-Za-z0-9._-]*:)([^/]+)/([A-Za-z0-9._-]{1,100}?)(?:\.git)?/?$"
)
GIT_TIMEOUT_S = 60


class Failure(Exception):
    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


def git(repo, *args, binary=False):
    try:
        done = subprocess.run(["git", "-C", repo, *args], capture_output=True, timeout=GIT_TIMEOUT_S, check=False)
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise Failure(6, f"git {args[0]}: {exc.__class__.__name__}") from exc
    if done.returncode != 0:
        raise Failure(6, f"git {args[0]}: {done.stderr.decode('utf-8', 'replace').strip()}")
    return done.stdout if binary else done.stdout.decode("utf-8").strip()


def check_week(week):
    parts = ISO_WEEK.match(week)
    if not parts:
        raise Failure(2, "week must be YYYY-Www")
    year, number = int(parts.group(1)), int(parts.group(2))
    try:
        datetime.date.fromisocalendar(year, number, 1)
    except ValueError as exc:
        raise Failure(2, f"{week} is not a real ISO week") from exc


def check_plan_path(path):
    if not path or len(path) > 300 or path.startswith("/") or "\\" in path:
        raise Failure(2, "plan must be a relative path inside the repository")
    if any(ord(ch) < 0x20 for ch in path) or any(part in ("", ".", "..") for part in path.split("/")):
        raise Failure(2, "plan must be a plain relative path")


def check_plan_location(path):
    folder, _, name = path.rpartition("/")
    if folder not in PLAN_FOLDERS or not name.startswith("WeekPlan") or not name.endswith(".md"):
        raise Failure(2, "the plan must be current/WeekPlan….md or archive/week-plans/WeekPlan….md")


def check_week_matches_file_date(week, path):
    found = FILE_DATE.search(path.rsplit("/", 1)[-1])
    if not found:
        return
    try:
        day = datetime.date(int(found.group(1)), int(found.group(2)), int(found.group(3)))
    except ValueError as exc:
        raise Failure(2, f"the plan file name holds an impossible date {found.group(0)}") from exc
    year, number, _ = day.isocalendar()
    if f"{year}-W{number:02d}" != week:
        raise Failure(2, f"the plan file date {day.isoformat()} is in {year}-W{number:02d}, not {week}")


def default_branch(repo):
    try:
        ref = git(repo, "symbolic-ref", "refs/remotes/origin/HEAD")
    except Failure:
        return "main"
    return ref.removeprefix("refs/remotes/origin/") or "main"


def repo_name(repo):
    match = GITHUB_REMOTE.search(git(repo, "remote", "get-url", "origin"))
    if not match:
        raise Failure(5, "origin is not a GitHub repository")
    return match.group(2)


def confirmed_version(repo, branch, plan, commit):
    """Check that the plan existed at an earlier commit of the server's default branch."""
    if not COMMIT_SHA.fullmatch(commit):
        raise Failure(2, "--commit must be a full 40-character lowercase commit hash")
    try:
        git(repo, "merge-base", "--is-ancestor", commit, f"origin/{branch}")
        git(repo, "cat-file", "-e", f"{commit}:{plan}")
    except Failure as exc:
        raise Failure(3, f"this version of the plan is not on origin/{branch}") from exc
    return commit


def check_working_copy(repo, plan, commit):
    try:
        local_id = git(repo, "hash-object", f"--path={plan}", "--", plan)
    except Failure as exc:
        raise Failure(4, "the plan file is missing in the working copy") from exc
    if local_id != git(repo, "rev-parse", f"{commit}:{plan}"):
        raise Failure(4, "the working copy of the plan differs from the version on the server: push the changes first")


def collect(repo, plan, week, confirmed=None):
    if not repo:
        raise Failure(2, "--repo is empty: pass the governance repository folder")
    check_week(week)
    check_plan_path(plan)
    check_plan_location(plan)
    check_week_matches_file_date(week, plan)
    name = repo_name(repo)
    branch = default_branch(repo)
    git(repo, "fetch", "-q", "origin", branch)
    if confirmed is not None:
        commit = confirmed_version(repo, branch, plan, confirmed)
    else:
        commit = git(repo, "log", "-1", "--format=%H", f"origin/{branch}", "--", plan)
        if not commit:
            raise Failure(3, f"the plan is not on origin/{branch}: push it first")
    # Read the server version first: a plan already moved away there must not look like an unpushed edit.
    blob = git(repo, "cat-file", "blob", f"{commit}:{plan}", binary=True)
    if confirmed is None:
        check_working_copy(repo, plan, commit)
    return {"week": week, "repo": name, "path": plan, "commit": commit, "snapshot_sha256": hashlib.sha256(blob).hexdigest()}


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--repo", required=True)
    parser.add_argument("--plan", required=True)
    parser.add_argument("--week", required=True)
    parser.add_argument("--commit", help="an earlier confirmed version of the plan (40-hex commit)")
    args = parser.parse_args()
    try:
        fields = collect(args.repo, args.plan, args.week, args.commit)
    except Failure as failure:
        print(f"week-plan-revision-fields: {failure}", file=sys.stderr)
        return failure.code
    print(json.dumps(fields, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
