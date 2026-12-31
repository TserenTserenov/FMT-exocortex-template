"""Facts of the day (WP-592 Ф6): scripts/day_facts.py, the /verify log hook, and their
readers — day-close-prepare.sh --facts and session-guard.sh audit.

The scenario is the day that was closed with false facts: Claude started the work,
ran /verify twice and its process died; Kimi did the next step and closed the day.
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path

import pytest

TEMPLATE = Path(__file__).resolve().parents[2]
SCRIPTS = TEMPLATE / "scripts"
HOOK = TEMPLATE / ".claude/hooks/verify-run-record.sh"
sys.path.insert(0, str(SCRIPTS))
import day_facts

DAY = "2026-10-14"
WINDOW = (datetime(2026, 10, 14).astimezone(), datetime(2026, 10, 14, 23, 59, 59).astimezone())


def utc(moment: datetime) -> str:
    return moment.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def commit(repo: Path, subject: str, when: str, signed: str = "") -> None:
    env = dict(os.environ, GIT_AUTHOR_DATE=when, GIT_COMMITTER_DATE=when)
    message = subject + (f"\n\nCo-Authored-By: {signed}" if signed else "")
    subprocess.run(["git", "-C", str(repo), "-c", "user.name=t", "-c", "user.email=t@test.local", "-c", "core.hooksPath=/dev/null",
                    "commit", "-q", "--allow-empty", "-m", message], check=True, env=env)


def make_repo(path: Path) -> Path:
    path.mkdir(parents=True, exist_ok=True)
    subprocess.run(["git", "init", "-q", str(path)], check=True)
    return path


def write_mark(workspace: Path, name: str, **fields: str) -> Path:
    path = workspace / ".iwe-runtime/sessions" / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("---\n" + "".join(f"{key}: {value}\n" for key, value in fields.items()) + "---\n", encoding="utf-8")
    return path


def dead_pid() -> str:
    proc = subprocess.Popen(["true"])
    proc.wait()
    return str(proc.pid)


@pytest.fixture()
def workspace(tmp_path: Path) -> Path:
    path = tmp_path / "ws"
    orders = make_repo(path / "DS-orders")
    commit(orders, "yesterday", "2026-10-13T12:00:00")
    commit(orders, "step 1", f"{DAY}T10:00:00", "Claude Sonnet 5.6 <noreply@anthropic.com>")
    commit(orders, "step 2", f"{DAY}T11:00:00", "Kimi <noreply@moonshot.ai>")
    commit(orders, "backup", f"{DAY}T12:00:00")
    commit(make_repo(path / "FMT-exocortex-template"), "update", f"{DAY}T12:00:00")
    make_repo(path / "DS-empty")
    return path


# --- extensions ---

def test_extension_files_of_the_day_close_are_listed(workspace: Path) -> None:
    assert day_facts.extension_lines(workspace) == ["Расширений закрытия дня в папке extensions/: 0"]
    folder = workspace / "extensions"
    folder.mkdir()
    for name in ("day-close.after.md", "day-close.checks.orphans.md", "day-close.afterwards.md", "day-open.after.md",
                 "day-close.after.md.bak"):
        (folder / name).write_text("x", encoding="utf-8")
    (folder / "day-close.before.md").symlink_to(folder / "gone.md")
    listed = [f"Расширений закрытия дня в папке extensions/: 3. {day_facts.EXTENSIONS_NOTE}",
              "- day-close.after.md", "- day-close.before.md", "- day-close.checks.orphans.md"]
    assert day_facts.extension_lines(workspace) == listed
    # The list reaches the verifier: it is a part of the facts the closing agent cannot edit.
    proc = subprocess.run([sys.executable, str(SCRIPTS / "day_facts.py"), "report", "--workspace", str(workspace),
                           "--since", f"{DAY} 00:00:00", "--until", f"{DAY} 23:59:59"],
                          capture_output=True, text=True, encoding="utf-8", check=True)
    assert proc.stdout.splitlines()[-4:] == listed


def test_unreadable_extensions_folder_is_not_a_zero(workspace: Path) -> None:
    (workspace / "extensions").write_text("a file, not a folder", encoding="utf-8")
    assert "не прочитана" in day_facts.extension_lines(workspace)[0]


# --- commits ---

def test_commits_are_counted_for_the_day_and_split_by_signature(workspace: Path) -> None:
    repos = day_facts.day_repos(workspace, workspace / "FMT-exocortex-template")
    text = "\n".join(day_facts.commit_lines(workspace, repos, f"{DAY} 00:00:00", f"{DAY} 23:59:59"))
    assert "Коммитов за день: 3 " in text
    assert "«step 1» — Claude Sonnet 5.6\n" in text
    assert "«step 2» — Kimi\n" in text
    assert "yesterday" not in text and "update" not in text
    assert "@" not in text, "e-mail addresses must not leave the machine with the check"


def day_text(workspace: Path) -> str:
    return "\n".join(day_facts.commit_lines(workspace, day_facts.day_repos(workspace, None), f"{DAY} 00:00:00", f"{DAY} 23:59:59"))


def test_unusual_subject_and_signature_do_not_lose_a_commit_or_leak_an_address(tmp_path: Path) -> None:
    repo = make_repo(tmp_path / "group/nested")
    commit(repo, "pasted\u2028subject", f"{DAY}T10:00:00")
    commit(repo, "form\x0cfeed", f"{DAY}T11:00:00", "Ivan ivan@example.com")
    text = day_text(tmp_path)
    assert "Коммитов за день: 2 " in text
    assert "«pasted subject»" in text and "«form feed» — Ivan\n" in text + "\n"


def test_history_git_refuses_to_read_is_not_a_zero(workspace: Path) -> None:
    (workspace / "DS-orders/.git/refs/heads").joinpath(
        subprocess.run(["git", "-C", str(workspace / "DS-orders"), "branch", "--show-current"],
                       capture_output=True, text=True).stdout.strip()).write_text("0" * 39 + "1\n")
    text = day_text(workspace)
    assert "Коммитов за день: не меньше 1 " in text
    assert "DS-orders: историю прочитать не удалось" in text
    # git refuses the whole repository (code 128), which is not the "no commits yet" of code 1.
    assert "DS-empty" not in text
    (workspace / "DS-empty/.git/HEAD").write_text("damaged\n")
    assert "DS-empty: историю прочитать не удалось" in day_text(workspace)


def test_two_clones_do_not_double_the_commits(workspace: Path) -> None:
    subprocess.run(["git", "clone", "-q", str(workspace / "DS-orders"), str(workspace / "group/DS-orders")], check=True)
    commit(workspace / "group/DS-orders", "only here", f"{DAY}T15:00:00")
    text = day_text(workspace)
    assert "Коммитов за день: 5 " in text and "- DS-orders: 3 " in text and "- group/DS-orders: 1 " in text
    assert "group/DS-orders: повторных коммитов из другой копии репозитория 3" in text


def test_a_very_busy_day_is_listed_in_part_but_counted_in_full(workspace: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(day_facts, "LISTED_COMMITS", 2)
    text = day_text(workspace)
    assert "DS-orders: 3 " in text and "… и ещё 1" in text and "… и ещё 1" in text.split("FMT-exocortex-template")[1]


def test_a_repository_seen_through_a_link_is_counted_once(workspace: Path) -> None:
    (workspace / "link").symlink_to(workspace / "DS-orders")
    names = [repo.name for repo in day_facts.day_repos(workspace, None)]
    assert len(names) == len(set(names)) == 3


# --- sessions ---

def test_recorded_identity_tells_live_from_dead(workspace: Path) -> None:
    library = SCRIPTS / "lib/process-identity.sh"
    own = subprocess.run(["bash", "-c", '. "$1"; process_identity "$2"', "_", str(library), str(os.getpid())],
                         capture_output=True, text=True).stdout.strip()
    if not own:
        pytest.skip("process identity is not available here")
    alive = {"pid": str(os.getpid()), "pid_start_id": own}
    assert day_facts.process_state(alive) == "alive"
    head, _, start = own.rpartition(":")
    assert day_facts.process_state(dict(alive, pid_start_id=f"{head}:{int(start) - 1000}")) == "dead"


@pytest.mark.skipif(sys.platform != "darwin", reason="without a recorded identity only macOS gives an answer")
def test_mark_without_identity_on_macos(workspace: Path) -> None:
    now = datetime.now()
    assert day_facts.process_state({"pid": dead_pid(), "opened_at": utc(now)}) == "dead"
    assert day_facts.process_state({"pid": str(os.getpid()), "opened_at": utc(now + timedelta(minutes=1))}) == "alive"
    # The number was reused: the process holding it started long after the session was opened.
    assert day_facts.process_state({"pid": str(os.getpid()), "opened_at": utc(now - timedelta(days=30))}) == "dead"


def test_clock_change_does_not_turn_a_live_process_into_a_dead_one(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("TZ", "Europe/Berlin")
    time.tzset()
    try:
        opened = day_facts.parse_utc("2027-03-28T00:30:00Z")
        started = datetime(2027, 3, 28, 1, 10, tzinfo=timezone.utc)
        assert started - opened == timedelta(minutes=40)
    finally:
        monkeypatch.undo()
        time.tzset()


def test_no_verdict_where_the_mark_proves_nothing(monkeypatch: pytest.MonkeyPatch) -> None:
    assert day_facts.process_state({"agent": "kimi"}) == "unknown"
    assert day_facts.process_state({"housekeeping": "day-close", "pid": dead_pid()}) == "unknown"
    assert day_facts.process_state({"pid": "9" * 30, "opened_at": utc(datetime.now())}) == "unknown"
    monkeypatch.setattr(sys, "platform", "win32")
    monkeypatch.setattr(os, "kill", lambda *_: pytest.fail("os.kill() stops the process on Windows"))
    assert day_facts.process_state({"pid": "123", "opened_at": utc(datetime.now())}) == "unknown"


def test_session_lines_name_the_broken_one_and_count_closed_ones(workspace: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    write_mark(workspace, "claude-code-1.open", agent="claude-code", wp="WP-1", opened_at=utc(WINDOW[0]), pid="1")
    write_mark(workspace, "kimi-housekeeping-day-close.open", agent="kimi", housekeeping="day-close", created_at=utc(WINDOW[0]))
    write_mark(workspace, "kimi-2.open.closed", agent="kimi", wp="WP-1", closed_at=utc(WINDOW[0] + timedelta(hours=9)))
    write_mark(workspace, "kimi-3.open.closed", agent="kimi", wp="WP-2", closed_at=utc(WINDOW[0] - timedelta(hours=9)))
    monkeypatch.setattr(day_facts, "process_state", lambda mark: "dead")
    opened = day_facts.open_session_lines(workspace)
    assert opened[0] == "Незакрытых отметок сессий: 2"
    assert "claude-code, WP-1" in opened[1] and "ОБОРВАНА" in opened[1]
    assert "служебная day-close" in opened[2] and "ОБОРВАНА" not in opened[2]
    assert day_facts.closed_session_lines(workspace, *WINDOW)[0] == "Сессий РП закрыто за день: 1"


def test_closed_marks_without_a_time_or_unreadable_are_named(workspace: Path) -> None:
    path = write_mark(workspace, "claude-code-4.open.closed", agent="claude-code", wp="WP-3")
    os.utime(path, (WINDOW[0].timestamp() + 60,) * 2)
    (path.parent / "odd.open.closed").mkdir()
    lines = day_facts.closed_session_lines(workspace, *WINDOW)
    assert lines[0] == "Сессий РП закрыто за день: 0"
    assert "ещё 1 закрытых отметок без времени закрытия" in lines[1]
    assert "не прочитано закрытых отметок: 1" in lines[2]


# --- /verify log ---

def run_hook(root: Path, payload: object) -> list[dict]:
    """Run a copy of the hook installed in `root`; return the records it left."""
    installed = root / ".claude/hooks/verify-run-record.sh"
    installed.parent.mkdir(parents=True, exist_ok=True)
    installed.write_bytes(HOOK.read_bytes())
    text = payload if isinstance(payload, str) else json.dumps(payload)
    proc = subprocess.run(["bash", str(installed)], input=text, capture_output=True, text=True)
    assert (proc.returncode, proc.stdout) == (0, ""), "the hook must neither block nor add context"
    log = root / day_facts.VERIFY_LOG
    return [json.loads(line) for line in log.read_text(encoding="utf-8").splitlines()] if log.exists() else []


def skill_call(skill: str, args: str = "") -> dict:
    return {"hook_event_name": "PostToolUse", "tool_name": "Skill", "session_id": "c1", "tool_input": {"skill": skill, "args": args}}


def typed(prompt: str) -> dict:
    return {"hook_event_name": "UserPromptSubmit", "session_id": "c1", "prompt": prompt}


def test_hook_logs_a_skill_call_and_a_typed_command(tmp_path: Path) -> None:
    run_hook(tmp_path, skill_call("verify", 'out/"clean".csv\nпо шагу 1'))
    records = run_hook(tmp_path, typed("/verify code scripts/a.py"))
    assert [(r["event"], r["conversation"], r["subject"]) for r in records] == [
        ("launch", "c1", 'out/"clean".csv по шагу 1'), ("launch", "c1", "code scripts/a.py")]
    assert run_hook(tmp_path, typed("/verify"))[-1]["subject"] == ""


@pytest.mark.parametrize("payload", [skill_call("verify-hypotheses"), typed("/verify-hypotheses"), typed("запусти /verify"),
                                     {"tool_name": "Read", "tool_input": {}}, "not json"])
def test_hook_ignores_everything_else(tmp_path: Path, payload: object) -> None:
    assert run_hook(tmp_path, payload) == []


def test_hook_is_connected_to_both_events() -> None:
    hooks = json.loads((TEMPLATE / ".claude/settings.json").read_text(encoding="utf-8"))["hooks"]
    connected = {(event, group.get("matcher")) for event, groups in hooks.items() for group in groups
                 for hook in group["hooks"] if hook["command"].endswith("/verify-run-record.sh")}
    assert connected == {("UserPromptSubmit", None), ("PostToolUse", "Skill")}


def log_records(workspace: Path, *records: dict) -> None:
    path = workspace / day_facts.VERIFY_LOG
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("".join(json.dumps(record) + "\n" for record in records), encoding="utf-8")


def test_verdict_joins_its_launch_and_stands_alone_without_one(workspace: Path) -> None:
    at = utc(WINDOW[0] + timedelta(hours=10))
    log_records(workspace,
                {"ts": utc(WINDOW[0] - timedelta(hours=1)), "event": "launch", "agent": "claude-code", "subject": "yesterday"},
                {"ts": at, "event": "launch", "agent": "claude-code", "conversation": "c1", "subject": "clean.csv"},
                {"ts": at, "event": "launch", "agent": "claude-code", "conversation": "c2", "subject": "top3.csv"},
                {"ts": at, "event": "verdict", "agent": "claude", "conversation": "c1", "subject": "x", "verdict": "PASS"},
                {"ts": at, "event": "verdict", "agent": "kimi", "conversation": "", "subject": "report.md", "verdict": "FAIL"})
    lines = day_facts.verify_lines(workspace, *WINDOW)
    assert lines[0] == "Запусков /verify за день: 3"
    assert "clean.csv. Вердикт: PASS" in lines[1]
    assert "top3.csv. Вердикт: не записан" in lines[2]
    assert "kimi: report.md. Вердикт: FAIL" in lines[3]


def test_empty_and_damaged_log_are_not_a_plain_zero(workspace: Path) -> None:
    assert "записей нет" in day_facts.verify_lines(workspace, *WINDOW)[0]
    log_records(workspace, {"event": "launch"})
    assert "нечитаемых строк журнала: 1" in day_facts.verify_lines(workspace, *WINDOW)[-1]


def test_verify_skill_command_writes_the_verdict(workspace: Path) -> None:
    skill = (TEMPLATE / ".claude/skills/verify/SKILL.md").read_text(encoding="utf-8")
    command = next(block for block in skill.split("```bash\n")[1:] if "verify-verdict" in block).split("```")[0]
    # The installation says where it lives only in its .iwe-paths, as in an agent's bare shell.
    (workspace / ".iwe-paths").write_text(f'export IWE_SCRIPTS="{SCRIPTS}"\nexport IWE_WORKSPACE="{workspace}"\n')
    env = dict(os.environ, CLAUDE_CODE_SESSION_ID="c1", HOME=str(workspace))
    for name in ("IWE_SCRIPTS", "IWE_WORKSPACE"):
        env.pop(name, None)
    proc = subprocess.run(["bash", "-c", command], capture_output=True, text=True, env=env, cwd=workspace)
    assert proc.returncode == 0, proc.stderr
    now = datetime.now().astimezone()
    assert "Вердикт: PASS" in day_facts.verify_lines(workspace, now - timedelta(minutes=5), now + timedelta(minutes=5))[1]


# --- readers ---

def test_report_survives_a_windows_code_page(workspace: Path) -> None:
    commit(workspace / "DS-orders", "step 3 → step 4 ✅", f"{DAY}T13:00:00")
    env = dict(os.environ, PYTHONUTF8="0", PYTHONIOENCODING="cp1252")
    proc = subprocess.run([sys.executable, str(SCRIPTS / "day_facts.py"), "report", "--workspace", str(workspace),
                           "--since", f"{DAY} 00:00:00", "--until", f"{DAY} 23:59:59"], capture_output=True, env=env)
    assert proc.returncode == 0, proc.stderr
    assert "«step 3 → step 4 ✅»" in proc.stdout.decode("utf-8")


def test_prepare_prints_the_facts_of_the_closed_day(workspace: Path, tmp_path: Path) -> None:
    (workspace / "DS-strategy").mkdir()
    write_mark(workspace, "kimi-1.open", agent="kimi", wp="WP-7", opened_at=utc(WINDOW[0]))
    env = dict(os.environ, HOME=str(tmp_path), WORKSPACE_DIR=str(workspace), IWE_TEMPLATE=str(workspace / "FMT-exocortex-template"))
    proc = subprocess.run(["bash", str(SCRIPTS / "day-close-prepare.sh"), "--facts", "--date", DAY],
                          capture_output=True, text=True, env=env)
    assert proc.returncode == 0, proc.stderr
    assert "Коммитов за день: 3 " in proc.stdout
    assert "kimi, WP-7" in proc.stdout and "НЕИЗВЕСТНО" in proc.stdout
    assert "DIRTY REPOS" not in proc.stdout, "--facts is the short form, not the whole digest"


def test_audit_tells_a_broken_session_from_an_open_one(workspace: Path, tmp_path: Path) -> None:
    make_repo(workspace / "DS-strategy/sessions")
    write_mark(workspace, "kimi-1.open", agent="kimi", wp="WP-7", opened_at=utc(datetime.now()), session_id="1")
    env = dict(os.environ, HOME=str(tmp_path), IWE_ROOT=str(workspace), IWE_WORKSPACE=str(workspace), IWE_GOVERNANCE_REPO="DS-strategy")
    env.pop("IWE_SESSIONS_ROOT", None)  # else the audit walks the real journals of the person running the tests
    proc = subprocess.run(["bash", str(SCRIPTS / "session-guard.sh"), "audit"], capture_output=True, text=True, env=env)
    assert proc.returncode == 0, proc.stderr
    assert "Работают ли процессы этих сессий:" in proc.stdout
    assert "kimi, WP-7" in proc.stdout and "НЕИЗВЕСТНО, жива ли" in proc.stdout


# --- the day's results, as written ---

@pytest.mark.parametrize("title, expected", [
    ("Итоги Среда 2026-10-14", True), ("Итоги Среда 14 октября 2026", True), ("Итоги Ср 14.10", True), ("Results Wed Oct 14", True),
    ("Итоги Среда 14", True), ("Итоги 2026-10-13", False), ("Итоги 14 сентября", False), ("Итоги 14.09", False),
    ("Итоги W14", False), ("Итоги 13 октября 2014", False),
    ("Итоги Вторник 13 октября: 14 коммитов", False), ("Итоги Среда 14 октября (6.5 ч)", True), ("Итоги Среда 14: декомпозиция и сенсор", True),
    ("Wed 14 May Summary", False), ("14 октября, среда. Итоги", True), ("14 октября", False),
    ("Итоги W42: 14 окт — 20 окт 2026", False), ("Итоги Среда 14 октября — 12 коммитов", True)])
def test_title_names_the_day(title: str, expected: bool) -> None:
    assert day_facts.names_day(title, DAY) is expected


def test_block_ends_with_its_own_details_or_heading() -> None:
    folded = ["<summary>Итоги дня</summary>", "a", "<details>", "b", "</details>", "c", "</details>", "чужое"]
    assert day_facts.text_block(folded, 0).splitlines() == folded[:6]
    headed = ["## Итоги дня", "a", "### Мультипликатор", "b", "## Другое"]
    assert day_facts.text_block(headed, 0).splitlines() == headed[:4]


def results(strategy: Path, *flags: str) -> subprocess.CompletedProcess:
    return subprocess.run([sys.executable, str(SCRIPTS / "day_facts.py"), "results", "--strategy", str(strategy), "--day", DAY, *flags],
                          capture_output=True, text=True, encoding="utf-8")


def put(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


PLAN = f"archive/day-plans/DayPlan {DAY}.md"
REPORT = "current/WeekReport W42 2026-10-12.md"
FILLED_REPORT = "<details><summary><b>Итоги Среда 14 октября</b></summary>\n\nнеделя: сделано\n\n</details>\n"


def test_results_print_both_texts_and_nothing_else(tmp_path: Path) -> None:
    put(tmp_path / PLAN, "## План\n### Записать итоги дня в 18:00\nплановая строка\n## Итоги дня\nдень: сделано\n")
    put(tmp_path / REPORT, FILLED_REPORT + "<details><summary>Итоги Вторник 13 октября: 14 коммитов</summary>\nвчерашнее\n</details>\n")
    run = results(tmp_path)
    assert run.returncode == 0, run.stdout + run.stderr
    assert "день: сделано" in run.stdout and "неделя: сделано" in run.stdout
    assert "плановая строка" not in run.stdout and "вчерашнее" not in run.stdout


@pytest.mark.parametrize("plan, report", [
    ("## Итоги дня\n\n### Сводка\n\n## Завтра\nx\n", FILLED_REPORT),
    ("## Итоги дня\nсделано\n", "<details><summary><b>Итоги Среда 14 октября</b></summary>\n\n</details>\n")])
def test_empty_results_count_as_not_written(tmp_path: Path, plan: str, report: str) -> None:
    put(tmp_path / PLAN, plan)
    put(tmp_path / REPORT, report)
    run = results(tmp_path)
    assert run.returncode == 1
    assert "не найдены" in run.stdout


def test_results_of_the_strategy_day_come_from_this_week(tmp_path: Path) -> None:
    put(tmp_path / "current/WeekReport W38 2026-09-14.md", "## Итоги Понедельник 14\nдругой месяц\n")
    assert results(tmp_path, "--strategy-day").returncode == 1
    put(tmp_path / "current/WeekPlan W42 2026-10-12.md", "## Итоги Среда 14\nзапись в плане недели\n")
    run = results(tmp_path, "--strategy-day")
    assert run.returncode == 0, run.stdout
    assert "запись в плане недели" in run.stdout and "другой месяц" not in run.stdout


def test_file_without_a_date_needs_the_month_in_the_title(tmp_path: Path) -> None:
    undated = tmp_path / "current/WeekReport W38.md"
    put(undated, "## Итоги Понедельник 14\nдругой месяц\n")
    assert results(tmp_path, "--strategy-day").returncode == 1
    put(undated, "## Итоги Среда 14 октября\nэтот день\n")
    assert "этот день" in results(tmp_path, "--strategy-day").stdout


def test_entry_on_one_line_ends_there(tmp_path: Path) -> None:
    put(tmp_path / REPORT, "<details><summary>Итоги Среда 14.10</summary>сделано</details>\n## Другое\nчужое\n")
    run = results(tmp_path, "--strategy-day")
    assert "сделано" in run.stdout and "чужое" not in run.stdout
