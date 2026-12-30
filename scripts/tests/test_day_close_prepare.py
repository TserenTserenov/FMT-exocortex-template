"""
Тесты day-close-prepare.sh (issue #234, token-discipline Day Close).

Скрипт запускается как subprocess в синтетическом workspace (tmp_path):
  1. Digest-режим печатает все секции и выходит с 0.
  2. --verify без итогов дня — FAIL по 9a/9b, exit 1.
  3. --verify с заархивированным DayPlan (итоги есть) и WeekReport — exit 0,
     включая английский заголовок "Day summary" (языко-толерантность 1c62621).
  4. Секция 6 вызывает memory-bleed.sh --hot-only и показывает его статус
     (issue #1314), с graceful fallback, когда инструмент недоступен.
  5. Отсутствующие необязательные шаги day-close дают skip
     в сводке и логе (#559).
  6. Закрытие дня после полуночи (РП-7 Ф286): все датированные секции и
     --verify берут закрываемый день (--date или day_boundary), не часы.
  7. Копия отстала от сервера (РП-592): сводка говорит об этом до первой
     записи, а --verify находит план дня, который пришёл с сервера при отправке.
"""

import datetime
import os
import sys
import shutil
import subprocess
from pathlib import Path

import pytest

SCRIPT = Path(__file__).parent.parent / "day-close-prepare.sh"
DAY_CLOSE_SCRIPT = Path(__file__).parent.parent / "day-close.sh"

DIGEST_SECTIONS = [
    "0. STRATEGY REPO VS SERVER",
    "1. COMMITS TODAY", "2. DIRTY REPOS", "3. OPEN SESSIONS LOG",
    "4. MEMORY DRIFT", "5. INDEX HEALTH", "6. LESSON / MEMORY STATS",
    "7. WAKATIME", "8. PEER SESSIONS TODAY", "9. DAYPLANS IN current/",
    "10. DONE WP CONTEXTS IN inbox/", "11. WEEKREPORT", "12. NEW LETTERS TO WPS",
    "13. FACTS OF THE DAY",
]


def _make_workspace(tmp_path: Path) -> Path:
    ws = tmp_path / "workspace"
    gov = ws / "DS-strategy"
    for sub in ["current", "inbox", "archive/day-plans", "sessions"]:
        (gov / sub).mkdir(parents=True)
    (ws / "memory").mkdir()
    (ws / "memory" / "MEMORY.md").write_text("# memory\n", encoding="utf-8")
    return ws


def _run(
    ws: Path, tmp_path: Path, *args: str, script: Path = SCRIPT, env_overrides: dict = None
) -> subprocess.CompletedProcess:
    env = {
        "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
        "HOME": str(tmp_path / "home"),
        "WORKSPACE_DIR": str(ws),
        "IWE_TEMPLATE": str(tmp_path / "no-template"),  # forces dirty_scan fallback
    }
    env.update(env_overrides or {})
    (tmp_path / "home").mkdir(exist_ok=True)
    return subprocess.run(
        ["bash", str(script), *args],
        capture_output=True, text=True, env=env,
    )


def test_digest_emits_all_sections(tmp_path):
    ws = _make_workspace(tmp_path)
    result = _run(ws, tmp_path)
    assert result.returncode == 0, result.stderr
    for section in DIGEST_SECTIONS:
        assert section in result.stdout, f"missing digest section: {section}"
    assert "END DIGEST" in result.stdout


def test_digest_reports_hot_limit_via_memory_bleed(tmp_path):
    # issue #1314: section 6 used to count "lessons_"/"lesson-" filenames against
    # a MEMORY.md "Уроки" section that no longer exists under the frontmatter
    # scheme -- it now runs the already-shipped memory-bleed.sh --hot-only
    # (same tool Week/Month Close already call) instead of that dead grep.
    ws = _make_workspace(tmp_path)
    (ws / "memory" / "feedback-example.md").write_text(
        "---\n"
        "name: feedback-example\n"
        "description: test\n"
        "type: feedback\n"
        "horizon: hot\n"
        "status: active\n"
        "valid_from: 2026-01-01\n"
        "owner: user\n"
        "schema_version: 1\n"
        "---\n"
        "body\n",
        encoding="utf-8",
    )
    repo_root = SCRIPT.parent.parent
    result = _run(ws, tmp_path, env_overrides={"IWE_TEMPLATE": str(repo_root)})
    assert result.returncode == 0, result.stderr
    assert "HOT-лимит" in result.stdout


def test_digest_falls_back_when_memory_bleed_unavailable(tmp_path):
    # Same section 6, but IWE_TEMPLATE is the fake path _run() defaults to --
    # memory-bleed.sh does not exist there, and the digest must say so instead
    # of silently printing nothing or crashing (set -uo pipefail, no `set -e`).
    ws = _make_workspace(tmp_path)
    result = _run(ws, tmp_path)
    assert result.returncode == 0, result.stderr
    assert "memory-bleed.sh: нет данных" in result.stdout


def test_day_close_records_missing_optional_steps_as_skipped(tmp_path):
    ws = _make_workspace(tmp_path)
    result = _run(
        ws, tmp_path, "--reindex", "--linear", "--sessions", script=DAY_CLOSE_SCRIPT
    )
    assert result.returncode == 0, result.stderr
    assert "selective-reindex.sh не найден" in result.stdout
    assert "linear-sync.sh не найден" in result.stdout
    assert "Шаг 3/3: Консолидация сессий дня" in result.stdout
    assert (
        "Папка " in result.stdout
        or "Консолидация сессий: пропущено — pyyaml не найден" in result.stdout
    )
    expected = "backup=skip  reindex=skip  linear=skip  sessions=skip"
    assert expected in result.stdout
    log = (tmp_path / "home" / "logs" / "day-close.log").read_text(
        encoding="utf-8"
    )
    assert "backup=skip reindex=skip linear=skip sessions=skip" in log


@pytest.mark.skipif(sys.version_info < (3, 10), reason="find-python3.sh accepts Python 3.10 and later")
def test_day_close_runs_linear_only_when_its_script_is_configured(tmp_path):
    # WP-592: Linear is not a step of the day close, but a script the person set up is not dropped.
    pytest.importorskip("yaml")
    python = tmp_path / "bin/python3"
    python.parent.mkdir()
    python.write_text(f'#!/bin/sh\nexec "{sys.executable}" "$@"\n', encoding="utf-8")
    python.chmod(0o755)
    env = {"PATH": f"{python.parent}:/usr/bin:/bin:/usr/sbin:/sbin"}
    ws = _make_workspace(tmp_path)
    for value in ('""', ""):
        (ws / "params.yaml").write_text(f"linear_sync_path: {value}\n", encoding="utf-8")
        assert "Linear" not in _run(ws, tmp_path, script=DAY_CLOSE_SCRIPT, env_overrides=env).stdout
    sync = tmp_path / "sync.sh"
    sync.write_text("#!/bin/sh\necho own-linear-script\n", encoding="utf-8")
    sync.chmod(0o755)
    (ws / "params.yaml").write_text(f'linear_sync_path: "{sync}"\n', encoding="utf-8")
    assert "own-linear-script" in _run(ws, tmp_path, script=DAY_CLOSE_SCRIPT, env_overrides=env).stdout


def test_verify_fails_when_day_not_closed(tmp_path):
    ws = _make_workspace(tmp_path)
    result = _run(ws, tmp_path, "--verify")
    assert result.returncode == 1
    assert "9a FAIL" in result.stdout
    assert "9b FAIL" in result.stdout


def test_verify_passes_with_closed_day_english_headings(tmp_path):
    ws = _make_workspace(tmp_path)
    gov = ws / "DS-strategy"
    today = datetime.date.today()
    (gov / "archive/day-plans" / f"DayPlan {today.isoformat()}.md").write_text(
        f"# DayPlan\n## Day summary ({today.isoformat()})\ndone\n", encoding="utf-8"
    )
    (gov / "current" / "WeekReport W29.md").write_text(
        f"<details><summary><b>Results — {today.day} July</b></summary>ok</details>\n",
        encoding="utf-8",
    )
    result = _run(ws, tmp_path, "--verify")
    assert result.returncode == 0, result.stdout
    assert "9a OK" in result.stdout
    assert "9b OK" in result.stdout
    assert "dirty OK" in result.stdout


CLOSED = "2026-10-31"  # a past day, never the clock date
NEXT = "2026-11-01"


def _git_repo_with_commits(ws: Path) -> None:
    """One commit inside the closed day, one just after its midnight."""
    repo = ws / "DS-sample"
    repo.mkdir()
    git = ["git", "-C", str(repo)]
    subprocess.run([*git, "init", "-q"], check=True)
    for stamp, msg in [(f"{CLOSED}T15:00:00", "feat: closed-day work"),
                       (f"{NEXT}T00:30:00", "feat: after-midnight work")]:
        env = {**os.environ, "GIT_AUTHOR_DATE": stamp, "GIT_COMMITTER_DATE": stamp}
        subprocess.run(
            [*git, "-c", "user.name=t", "-c", "user.email=t@t", "commit",
             "-q", "--allow-empty", "-m", msg],
            check=True, env=env,
        )


def _run_live_path(ws: Path, tmp_path: Path, *args: str) -> subprocess.CompletedProcess:
    # git and date must resolve on hosts where they are not in /usr/bin (NixOS).
    return _run(ws, tmp_path, *args, env_overrides={"PATH": os.environ["PATH"]})


def test_date_arg_scopes_every_dated_section_to_the_closed_day(tmp_path):
    ws = _make_workspace(tmp_path)
    gov = ws / "DS-strategy"
    _git_repo_with_commits(ws)
    (gov / "inbox" / "open-sessions.log").write_text(
        f"{CLOSED} 21:00 | closed-day session\n{NEXT} 00:40 | next-day session\n",
        encoding="utf-8",
    )
    result = _run_live_path(ws, tmp_path, "--date", CLOSED)
    assert result.returncode == 0, result.stderr
    assert f"DAY CLOSE DIGEST {CLOSED} " in result.stdout
    assert "date from: --date" in result.stdout
    assert "closed-day work" in result.stdout
    assert "after-midnight work" not in result.stdout
    assert "closed-day session" in result.stdout
    assert "next-day session" not in result.stdout


def test_day_boundary_moves_after_midnight_work_into_the_closed_day(tmp_path):
    # Boundary 04:30: the 00:30 commit of NEXT still belongs to CLOSED.
    ws = _make_workspace(tmp_path)
    _git_repo_with_commits(ws)
    (ws / "memory" / "day-rhythm-config.yaml").write_text(
        'day_open:\n  day_boundary: "04:30"\n', encoding="utf-8"
    )
    result = _run_live_path(ws, tmp_path, "--date", CLOSED)
    assert result.returncode == 0, result.stderr
    assert "closed-day work" in result.stdout
    assert "after-midnight work" in result.stdout


def test_auto_date_honours_day_boundary(tmp_path):
    # Boundary 23:59 puts the clock before it all day except one minute,
    # so the auto date is the previous calendar day.
    now = datetime.datetime.now()
    if now.hour == 23 and now.minute == 59:
        return
    ws = _make_workspace(tmp_path)
    (ws / "memory" / "day-rhythm-config.yaml").write_text(
        'day_open:\n  day_boundary: "23:59"\n', encoding="utf-8"
    )
    yesterday = (datetime.date.today() - datetime.timedelta(days=1)).isoformat()
    result = _run_live_path(ws, tmp_path)
    assert result.returncode == 0, result.stderr
    assert f"DAY CLOSE DIGEST {yesterday} " in result.stdout
    assert "date from: day_boundary 23:59" in result.stdout


def test_commented_day_boundary_keeps_the_clock_date(tmp_path):
    ws = _make_workspace(tmp_path)
    (ws / "memory" / "day-rhythm-config.yaml").write_text(
        'day_open:\n  # day_boundary: "23:59"\n', encoding="utf-8"
    )
    result = _run_live_path(ws, tmp_path)
    assert result.returncode == 0, result.stderr
    assert f"DAY CLOSE DIGEST {datetime.date.today().isoformat()} " in result.stdout
    assert "date from: clock" in result.stdout


def test_verify_checks_the_closed_day_not_the_clock(tmp_path):
    ws = _make_workspace(tmp_path)
    gov = ws / "DS-strategy"
    (gov / "archive/day-plans" / f"DayPlan {CLOSED}.md").write_text(
        f"# DayPlan\n## Итоги дня ({CLOSED})\ndone\n", encoding="utf-8"
    )
    (gov / "current" / "WeekReport W44.md").write_text(
        "## Итоги 31 октября\nok\n", encoding="utf-8"
    )
    result = _run_live_path(ws, tmp_path, "--verify", "--date", CLOSED)
    assert result.returncode == 0, result.stdout
    assert f"9a OK: day summary present in archived DayPlan {CLOSED}" in result.stdout
    assert "9b OK" in result.stdout


IN_SYNC = "OK: strategy repo has every commit of the server's main branch"
BEHIND = "папка репозитория стратегии отстала от сервера"


def _strategy_repo_with_server(ws: Path, tmp_path: Path) -> Path:
    """DS-strategy tracks a bare server; returns a second clone ("another computer")."""
    gov, server, other = ws / "DS-strategy", tmp_path / "server.git", tmp_path / "other"
    (gov / "README.md").write_text("strategy\n", encoding="utf-8")
    subprocess.run(["git", "init", "-q", "--bare", "-b", "main", str(server)], check=True)
    _git(gov, "init", "-q", "-b", "main")
    _git(gov, "add", "README.md")
    _git(gov, "commit", "-q", "-m", "init")
    _git(gov, "remote", "add", "origin", str(server))
    _git(gov, "push", "-q", "-u", "origin", "main")
    subprocess.run(["git", "clone", "-q", str(server), str(other)], check=True)
    return other


def _git(repo: Path, *args: str) -> None:
    subprocess.run(
        ["git", "-C", str(repo), "-c", "user.name=t", "-c", "user.email=t@t", *args], check=True
    )


def _refs(repo: Path) -> str:
    return subprocess.run(
        ["git", "-C", str(repo), "show-ref", "--head"], check=True, capture_output=True, text=True
    ).stdout


def _push_old_plan(other: Path) -> None:
    (other / "current").mkdir()
    (other / "current" / "DayPlan 2026-10-30.md").write_text("# DayPlan\n", encoding="utf-8")
    _git(other, "add", "current")
    _git(other, "commit", "-q", "-m", "plan from another computer")
    _git(other, "push", "-q", "origin", "main")


def test_digest_says_when_the_strategy_copy_is_behind_the_server(tmp_path):
    ws = _make_workspace(tmp_path)
    other = _strategy_repo_with_server(ws, tmp_path)
    in_sync = _run_live_path(ws, tmp_path, "--date", CLOSED)
    assert IN_SYNC in in_sync.stdout
    _push_old_plan(other)
    gov = ws / "DS-strategy"
    refs = _refs(gov)
    behind = _run_live_path(ws, tmp_path, "--date", CLOSED)
    assert behind.returncode == 0, behind.stderr
    assert BEHIND in behind.stdout
    assert IN_SYNC not in behind.stdout
    # The digest only reports: neither the files nor the refs change.
    assert _refs(gov) == refs
    assert not (gov / "current/DayPlan 2026-10-30.md").exists()
    # The command it prints does catch up.
    command = behind.stdout.split("запусти сводку заново: ")[1].splitlines()[0]
    subprocess.run(["bash", "-c", command], check=True, capture_output=True)
    assert (gov / "current/DayPlan 2026-10-30.md").exists()
    assert IN_SYNC in _run_live_path(ws, tmp_path, "--date", CLOSED).stdout


@pytest.mark.parametrize("setup", [
    [("branch", "local-base"), ("branch", "-q", "--set-upstream-to=local-base")],
    [("checkout", "-q", "-b", "feature"), ("push", "-q", "-u", "origin", "feature")],
    [("checkout", "-q", "--detach")],
    [("branch", "--unset-upstream")],
], ids=["tracks-a-local-branch", "tracks-another-server-branch", "detached", "no-upstream"])
def test_lag_is_seen_whatever_the_branch_tracks(tmp_path, setup):
    ws = _make_workspace(tmp_path)
    other = _strategy_repo_with_server(ws, tmp_path)
    for args in setup:
        _git(ws / "DS-strategy", *args)
    _push_old_plan(other)
    result = _run_live_path(ws, tmp_path, "--date", CLOSED)
    assert BEHIND in result.stdout
    assert IN_SYNC not in result.stdout


def test_the_server_names_its_main_branch(tmp_path):
    ws = _make_workspace(tmp_path)
    _strategy_repo_with_server(ws, tmp_path)
    gov, server = ws / "DS-strategy", tmp_path / "server.git"
    _git(gov, "commit", "-q", "--allow-empty", "-m", "only on trunk")
    _git(gov, "push", "-q", "origin", "HEAD:refs/heads/trunk")
    _git(server, "symbolic-ref", "HEAD", "refs/heads/trunk")
    in_sync = _run_live_path(ws, tmp_path, "--date", CLOSED)
    assert f"{IN_SYNC} (trunk)" in in_sync.stdout
    # The old main is all this copy has now, trunk is ahead of it.
    _git(gov, "reset", "-q", "--hard", "HEAD~1")
    assert f"{BEHIND} (ветка trunk)" in _run_live_path(ws, tmp_path, "--date", CLOSED).stdout


def test_an_unanswered_question_about_the_main_branch_is_not_ok(tmp_path):
    ws = _make_workspace(tmp_path)
    _strategy_repo_with_server(ws, tmp_path)
    stub = tmp_path / "bin" / "git"
    stub.parent.mkdir()
    stub.write_text(
        f'#!/bin/bash\ncase "$*" in *--symref*) exit 128 ;; esac\nexec {shutil.which("git")} "$@"\n',
        encoding="utf-8",
    )
    stub.chmod(0o755)
    path = f"{stub.parent}:{os.environ['PATH']}"
    result = _run(ws, tmp_path, "--date", CLOSED, env_overrides={"PATH": path})
    assert "с сервером не удалось (reason=main_branch_unknown)" in result.stdout
    assert IN_SYNC not in result.stdout


def test_a_strategy_repo_without_a_server_is_not_a_warning(tmp_path):
    ws = _make_workspace(tmp_path)
    _git(ws / "DS-strategy", "init", "-q", "-b", "main")
    result = _run_live_path(ws, tmp_path, "--date", CLOSED)
    assert "(no server: the strategy repo has no origin)" in result.stdout


def test_digest_says_when_the_server_does_not_answer(tmp_path):
    ws = _make_workspace(tmp_path)
    _strategy_repo_with_server(ws, tmp_path)
    (tmp_path / "server.git").rename(tmp_path / "moved.git")
    result = _run_live_path(ws, tmp_path, "--date", CLOSED)
    assert result.returncode == 0, result.stderr
    assert "с сервером не удалось" in result.stdout
    assert IN_SYNC not in result.stdout


@pytest.mark.parametrize("name", [
    "DayPlan 2026-10-30.md", f"DayPlan {CLOSED}.md", "DayPlan 2026-10-30 (conflicted copy).md",
])
def test_verify_fails_on_a_plan_left_in_current(tmp_path, name):
    ws = _make_workspace(tmp_path)
    current = ws / "DS-strategy" / "current"
    (current / name).write_text("# DayPlan\n", encoding="utf-8")
    # Tomorrow's plan is not a leftover.
    (current / f"DayPlan {NEXT}.md").write_text("# DayPlan\n", encoding="utf-8")
    result = _run_live_path(ws, tmp_path, "--verify", "--date", CLOSED)
    assert result.returncode == 1
    assert f"9c FAIL: DayPlan not archived, still in current/: «{name}»\n" in result.stdout
    (current / name).unlink()
    assert "9c OK" in _run_live_path(ws, tmp_path, "--verify", "--date", CLOSED).stdout


@pytest.mark.parametrize("template", [None, SCRIPT.parent.parent], ids=["fallback", "scanner"])
def test_verify_fails_when_the_push_was_rejected(tmp_path, template):
    ws = _make_workspace(tmp_path)
    _push_old_plan(_strategy_repo_with_server(ws, tmp_path))
    gov = ws / "DS-strategy"
    (gov / "README.md").write_text("day results\n", encoding="utf-8")
    _git(gov, "commit", "-q", "-am", "day close")
    rejected = subprocess.run(["git", "-C", str(gov), "push", "-q"], capture_output=True)
    assert rejected.returncode != 0
    env = {"IWE_TEMPLATE": str(template)} if template else {}
    result = _run(ws, tmp_path, "--verify", "--date", CLOSED, env_overrides=env)
    assert result.returncode == 1
    assert "dirty FAIL:" in result.stdout
    assert "↗️  DS-strategy: 1 " in result.stdout


def test_fallback_scan_sees_an_unsent_commit_two_levels_deep(tmp_path):
    ws = _make_workspace(tmp_path)
    server, nested = tmp_path / "nested.git", ws / "group" / "nested"
    nested.mkdir(parents=True)
    subprocess.run(["git", "init", "-q", "--bare", "-b", "main", str(server)], check=True)
    _git(nested, "init", "-q", "-b", "main")
    _git(nested, "commit", "-q", "--allow-empty", "-m", "init")
    _git(nested, "remote", "add", "origin", str(server))
    _git(nested, "push", "-q", "-u", "origin", "main")
    assert "dirty OK" in _run(ws, tmp_path, "--verify").stdout
    _git(nested, "commit", "-q", "--allow-empty", "-m", "unsent")
    assert "↗️  nested: 1 " in _run(ws, tmp_path, "--verify").stdout


def test_verify_does_not_pass_when_the_repository_scan_is_silent(tmp_path):
    ws, template = _make_workspace(tmp_path), tmp_path / "template"
    scanner = template / "scripts" / "check-dirty-repos.sh"
    scanner.parent.mkdir(parents=True)
    scanner.write_text("#!/bin/bash\nexit 1\n", encoding="utf-8")
    scanner.chmod(0o755)
    result = _run(ws, tmp_path, "--verify", env_overrides={"IWE_TEMPLATE": str(template)})
    assert "dirty FAIL: the repository scan gave no output" in result.stdout


def test_digest_names_wps_with_new_letters(tmp_path):
    ws = _make_workspace(tmp_path)
    assert "--- 12. NEW LETTERS TO WPS ---\n(none)\n" in _run_live_path(ws, tmp_path).stdout
    box = ws / "DS-strategy" / "inbox" / "WP-7"
    box.mkdir()
    (box / "WP-7.md").write_text("---\nwp: 7\nstatus: in_progress\n---\n", encoding="utf-8")
    (box / "INBOX.md").write_text(
        "# Входящие\n\n## И-1 · 2026-10-30 · из магазин · учтено\nВыжимка: a\n"
        "\n## И-2 · 2026-10-31 · из магазин · новое\nВыжимка: b\n",
        encoding="utf-8",
    )
    assert "\nWP-7: новых писем 1, старейшее от 2026-10-31\n" in _run_live_path(ws, tmp_path).stdout


def test_digest_names_a_mailbox_in_a_second_folder_of_the_wp(tmp_path):
    ws = _make_workspace(tmp_path)
    inbox = ws / "DS-strategy" / "inbox"
    for folder in ("WP-055", "WP-55"):
        (inbox / folder).mkdir()
    (inbox / "WP-055" / "WP-055.md").write_text("---\nwp: 55\n---\n", encoding="utf-8")
    (inbox / "WP-55" / "INBOX.md").write_text(
        "# Входящие\n\n## И-1 · 2026-12-03 · из РП-9 · новое\nВыжимка: d\n", encoding="utf-8")
    out = _run_live_path(ws, tmp_path).stdout
    assert "\n⚠️ у РП-55 две папки: читается inbox/WP-055, записи из inbox/WP-55/INBOX.md не видны" in out


def test_invalid_date_is_rejected(tmp_path):
    ws = _make_workspace(tmp_path)
    for bad in ["2026-13-01", "2026-02-30", "yesterday"]:
        result = _run_live_path(ws, tmp_path, "--date", bad)
        assert result.returncode == 2, (bad, result.stdout)
        assert "--date ожидает YYYY-MM-DD" in result.stderr
    assert _run_live_path(ws, tmp_path, "--bogus").returncode == 2


def test_for_date_is_an_alias_of_date(tmp_path):
    # The governance-repo port of this script and its skill pass --for-date.
    ws = _make_workspace(tmp_path)
    result = _run_live_path(ws, tmp_path, "--for-date", CLOSED)
    assert result.returncode == 0, result.stderr
    assert f"DAY CLOSE DIGEST {CLOSED} " in result.stdout


def _section_8(stdout: str) -> str:
    start = stdout.index("--- 8. PEER SESSIONS TODAY ---")
    return stdout[start:stdout.index("--- 9.", start)]


def test_peer_sessions_read_from_mc_sessions_when_present(tmp_path):
    # issue #1773: after the move to MC-sessions the index lives there; section 8 read
    # only <governance-repo>/sessions/00-index.md and showed nothing.
    ws = _make_workspace(tmp_path)
    today = datetime.date.today().isoformat()
    (ws / "DS-strategy" / "sessions" / "00-index.md").write_text(
        f"| {today} | old-root-session | x |\n", encoding="utf-8")
    (ws / "MC-sessions").mkdir()
    (ws / "MC-sessions" / "00-index.md").write_text(
        f"| {today} | mc-session-row | x |\n", encoding="utf-8")
    result = _run(ws, tmp_path, "--date", today)
    assert result.returncode == 0, result.stderr
    section = _section_8(result.stdout)
    assert "mc-session-row" in section
    assert "old-root-session" not in section


def test_peer_sessions_fall_back_to_governance_sessions(tmp_path):
    # Without MC-sessions the governance repo's sessions/ index is still read.
    ws = _make_workspace(tmp_path)
    today = datetime.date.today().isoformat()
    (ws / "DS-strategy" / "sessions" / "00-index.md").write_text(
        f"| {today} | old-root-session | x |\n", encoding="utf-8")
    result = _run(ws, tmp_path, "--date", today)
    assert result.returncode == 0, result.stderr
    assert "old-root-session" in _section_8(result.stdout)
