"""Tests for scripts/close_verify_fallback.py (WP-592 Ф7).

Every outcome of the fallback has its own exit code; the tests drive the real
program with fake `<verifier>-peer-adapter.sh` scripts and check the observable
exit code and output, never a bare "did not crash".
"""
from __future__ import annotations

import json
import os
import re
import stat
import subprocess
import sys
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parents[1] / "close_verify_fallback.py"
TEMPLATE = SCRIPT.parents[1]


def section(path: str, start: str, end: str) -> str:
    return (TEMPLATE / path).read_text(encoding="utf-8").split(start, 1)[1].split(end, 1)[0]


DAY_CLOSE = section(".claude/skills/day-close/SKILL.md", "## Чеклист Day Close", "<!-- USER-SPACE -->")
QUICK_CLOSE = (section("memory/protocol-close.md", "**Проверка факт-соответствия", "Гигиену карточки")
               + section("memory/protocol-close.md", "### Чеклист Quick Close", "<!-- section:quick-close:end -->"))


def reply(*statuses: str, verdict: str | None = None, note: str = "ok") -> str:
    """A verifier reply that answers lines 1, 2, ... with the given statuses."""
    items = [{"n": n, "check": f"line {n}", "status": status, "note": note} for n, status in enumerate(statuses, 1)]
    return json.dumps({"verdict": verdict or ("fail" if "fail" in statuses else "pass"), "items": items})


DAY = ["--day", "2026-10-14"]
PASS_REPLY = reply("pass", "pass")
FAIL_REPLY = reply("fail", "pass", note="generic phrase")


def fake_adapter(directory: Path, verifier: str, body: str) -> None:
    path = directory / f"{verifier}-peer-adapter.sh"
    path.write_text("#!/usr/bin/env bash\n" + body + "\n", encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IEXEC)


def reply_adapter(reply: str) -> str:
    # The adapter must see the projection on stdin and the plain-mode flag.
    return (
        'test "$IWE_PEER_PLAIN" = 1 || { echo "plain flag missing" >&2; exit 1; }\n'
        'grep -q "Checklist" || { echo "projection missing" >&2; exit 1; }\n'
        f"cat <<'REPLY'\n{reply}\nREPLY"
    )


def write_results(workspace: Path, plan: str = "Отчёт готов.", report: str = "Сводка: отчёт готов.") -> None:
    """The day's results where the day close leaves them: the archived day plan and the week report."""
    plans, current = workspace / "DS-strategy/archive/day-plans", workspace / "DS-strategy/current"
    plans.mkdir(parents=True, exist_ok=True)
    current.mkdir(parents=True, exist_ok=True)
    (plans / "DayPlan 2026-10-14.md").write_text(f"# Day Plan\n\n## План\n\nплановая строка\n\n## Итоги дня\n\n{plan}\n", encoding="utf-8")
    (current / "WeekReport W42 2026-10-12.md").write_text(
        "# WeekReport W42\n\n## Итоги W42\n\n<details><summary><b>Итоги Среда 14 октября</b></summary>\n\n"
        f"{report}\n\n</details>\n<details><summary><b>Итоги Вторник 2026-10-13</b></summary>\n\nвчерашнее\n\n</details>\n",
        encoding="utf-8")


@pytest.fixture()
def workdir(tmp_path: Path) -> Path:
    (tmp_path / "checklist.md").write_text("- Осталось not a template\n- files listed; none → неприменимо\n", encoding="utf-8")
    (tmp_path / "files.txt").write_text("DS-my-strategy/inbox/WP-1/WP-1.md\n", encoding="utf-8")
    (tmp_path / "summary.md").write_text("Closed the session, card updated.\n", encoding="utf-8")
    (tmp_path / "adapters").mkdir()
    write_results(tmp_path)
    return tmp_path


def run(workdir: Path, verifier: str = "kimi", extra: list[str] | None = None) -> subprocess.CompletedProcess:
    cmd = [sys.executable, str(SCRIPT), "--verifier", verifier,
           "--checklist", str(workdir / "checklist.md"),
           "--files", str(workdir / "files.txt"),
           "--summary", str(workdir / "summary.md"), *(extra or [])]
    env = dict(os.environ, IWE_CLOSE_VERIFY_ADAPTER_DIR=str(workdir / "adapters"), WORKSPACE_DIR=str(workdir),
               IWE_GOVERNANCE_REPO="DS-strategy", IWE_DS_MY_STRATEGY=str(workdir / "DS-strategy"))
    return subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=60)


def test_pass_exit_0_and_json_on_stdout(workdir: Path) -> None:
    fake_adapter(workdir / "adapters", "kimi", reply_adapter(PASS_REPLY))
    result = run(workdir)
    assert result.returncode == 0, result.stderr
    out = json.loads(result.stdout)
    assert out["verdict"] == "pass" and out["verifier"] == "kimi"


def test_fail_exit_10_lists_failed_item(workdir: Path) -> None:
    fake_adapter(workdir / "adapters", "kimi", reply_adapter(FAIL_REPLY))
    result = run(workdir)
    assert result.returncode == 10, result.stderr
    failed = [i for i in json.loads(result.stdout)["items"] if i["status"] == "fail"]
    assert failed[0]["note"] == "generic phrase"


def test_json_inside_code_fence_is_accepted(workdir: Path) -> None:
    fake_adapter(workdir / "adapters", "kimi", reply_adapter("```json\n" + PASS_REPLY + "\n```"))
    assert run(workdir).returncode == 0


def test_missing_adapter_exit_20(workdir: Path) -> None:
    result = run(workdir, verifier="codex")
    assert result.returncode == 20
    assert "adapter not found" in result.stderr


def test_unknown_adapter_failure_exit_20(workdir: Path) -> None:
    fake_adapter(workdir / "adapters", "kimi", 'echo "something broke" >&2; exit 1')
    result = run(workdir)
    assert result.returncode == 20
    assert "something broke" in result.stderr


def test_network_disabled_exit_23(workdir: Path) -> None:
    fake_adapter(workdir / "adapters", "kimi",
                 'echo "ERROR: network is disabled in this sandbox (CODEX_SANDBOX_NETWORK_DISABLED=1)" >&2; exit 1')
    assert run(workdir).returncode == 23


def test_auth_error_code_6_exit_23(workdir: Path) -> None:
    fake_adapter(workdir / "adapters", "kimi", "exit 6")
    assert run(workdir).returncode == 23


def test_timeout_exit_23(workdir: Path) -> None:
    fake_adapter(workdir / "adapters", "kimi", "sleep 5")
    assert run(workdir, extra=["--timeout", "1"]).returncode == 23


def test_secret_in_input_exit_21_and_adapter_not_called(workdir: Path) -> None:
    marker = workdir / "adapter-was-called"
    fake_adapter(workdir / "adapters", "kimi", f"touch {marker}\n" + reply_adapter(PASS_REPLY))
    fake_secret = "sk-" + "abcdefghijklmnopqrstuvwxyz1234"  # built at runtime: no secret-looking literal in the repo
    (workdir / "summary.md").write_text(f"token {fake_secret} leaked\n", encoding="utf-8")
    result = run(workdir)
    assert result.returncode == 21
    assert not marker.exists(), "the projection with a secret must never reach the adapter"


def test_adapter_filter_refusal_code_3_exit_21(workdir: Path) -> None:
    fake_adapter(workdir / "adapters", "kimi", "exit 3")
    assert run(workdir).returncode == 21


@pytest.mark.parametrize("bad", [
    "I think everything is fine.",
    "",
    '{"verdict": "pass"}',
    '["pass"]',
    '{"verdict": "pass", "items": []}',
    reply("pass", "pass", verdict="fail"),
    reply("pass"),
    reply("pass", "pass", "pass"),
    reply("pass", "after_push"),
    *(reply("pass", "na", note=note) for note in (" ", ".", "none", "неприменимо", "День стратегии.")),
    reply("na", "pass", note="a fact, but line 1 names no condition"),
    PASS_REPLY.replace('"n": 2', '"n": 1'),
    PASS_REPLY.replace('"n": 2', '"n": true'),
])
def test_bad_reply_exit_22(workdir: Path, bad: str) -> None:
    fake_adapter(workdir / "adapters", "kimi", f"cat <<'REPLY'\n{bad}\nREPLY")
    assert run(workdir).returncode == 22


def test_failed_line_counts_even_if_the_reply_calls_itself_pass(workdir: Path) -> None:
    # Asking again after such a reply once turned a planted defect into a pass (WP-592 F6).
    fake_adapter(workdir / "adapters", "kimi", reply_adapter(reply("fail", "pass", verdict="pass")))
    result = run(workdir)
    assert result.returncode == 10, result.stderr
    assert json.loads(result.stdout)["verdict"] == "fail"


@pytest.mark.parametrize("line, code", [
    ("2. Неприменимо.", 2), ("2) N/A", 2), ("- Пункт 2: пропущено", 2), ("2. ✅", 2), ("2. Готово", 2),
    ("[2] неприменимо", 2), ("2 — неприменимо", 2), ("2.\nГотово", 0), ("2. Неприменимо: video.enabled false", 0),
])
def test_bare_opinion_in_the_summary_is_refused_before_sending(workdir: Path, line: str, code: int) -> None:
    fake_adapter(workdir / "adapters", "kimi", reply_adapter(PASS_REPLY))
    (workdir / "summary.md").write_text(f"1. git log: 3 commits\n{line}\n", encoding="utf-8")
    result = run(workdir)
    assert result.returncode == code
    assert ("summary lines 2" in result.stderr) is (code == 2)


def test_na_fact_in_quote_is_accepted(workdir: Path) -> None:
    fake_adapter(workdir / "adapters", "kimi", reply_adapter(reply("pass", "na", note="files: none").replace('"note"', '"quote"')))
    result = run(workdir)
    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout)["na"] == [2]


def test_strategy_day_line_is_na_only_on_the_strategy_day(workdir: Path) -> None:
    # A verifier once skipped such lines on an ordinary Tuesday (WP-592 F6).
    (workdir / "checklist.md").write_text("- [ ] MEMORY\n- [ ] DayPlan — **N/A на strategy_day**\n", encoding="utf-8")
    fake_adapter(workdir / "adapters", "kimi", reply_adapter(reply("pass", "na", note="strategy_day: today")))
    ordinary = run(workdir)
    assert ordinary.returncode == 22
    assert "line 2" in ordinary.stderr and "strategy day" in ordinary.stderr
    assert run(workdir, extra=["--strategy-day"]).returncode == 0


@pytest.mark.parametrize("extra, clause_sent", [([], False), (["--strategy-day"], True)])
def test_strategy_day_clause_is_sent_only_on_the_strategy_day(workdir: Path, extra: list[str], clause_sent: bool) -> None:
    (workdir / "checklist.md").write_text(
        "- [ ] План обновлён — **N/A на strategy_day** (шаг 0в)\n"
        "- [ ] План в архив — **план N/A на strategy_day** (шаг 0в), старые тоже\n", encoding="utf-8")
    seen = workdir / "projection.txt"
    fake_adapter(workdir / "adapters", "kimi", f"cat > {seen}\ncat <<'REPLY'\n{PASS_REPLY}\nREPLY")
    assert run(workdir, extra=extra).returncode == 0
    sent = seen.read_text(encoding="utf-8")
    assert ("N/A на strategy_day" in sent) is clause_sent
    assert "План обновлён" in sent and "старые тоже" in sent


def test_line_waiting_for_sending_does_not_fail_the_check(workdir: Path) -> None:
    # The day close sends only after code 0, so this line can never be confirmed before it (WP-592 F6).
    (workdir / "checklist.md").write_text(
        "## Day Close\n\n- [ ] Всё отправлено — **после отправки** (шаг 10b-1)\n- [ ] Видео помечены; выключено → неприменимо\n"
        "- [ ] Реестр обновлён\n\nВсе ✅ → «День закрыт.»\n", encoding="utf-8")
    fake_adapter(workdir / "adapters", "kimi", reply_adapter(reply("after_push", "na", "pass", note="video: enabled: false")))
    result = run(workdir)
    assert result.returncode == 0, result.stderr
    out = json.loads(result.stdout)
    assert (out["after_push"], out["na"]) == ([1], [2])


def test_day_close_checklist_of_the_skill_is_numbered_line_by_line(workdir: Path) -> None:
    (workdir / "checklist.md").write_text(DAY_CLOSE, encoding="utf-8")
    seen = workdir / "projection.txt"
    rows = [row for row in DAY_CLOSE.splitlines() if row.startswith("- [ ] ")]
    waiting = [n for n, row in enumerate(rows, 1) if "после отправки" in row]
    statuses = ["after_push" if n in waiting else "pass" for n in range(1, len(rows) + 1)]
    fake_adapter(workdir / "adapters", "kimi", f"cat > {seen}\ncat <<'REPLY'\n{reply(*statuses)}\nREPLY")
    result = run(workdir, extra=DAY)
    assert result.returncode == 0, result.stderr
    assert waiting and json.loads(result.stdout)["after_push"] == waiting
    assert f"[{len(rows)}] {rows[-1]}" in seen.read_text(encoding="utf-8")


def test_verifier_of_a_day_gets_the_facts_from_the_records(workdir: Path) -> None:
    # WP-592 F6: the summary said "/verify was not run", and nothing in the inputs contradicted it.
    log = workdir / ".iwe-runtime/verify-runs.jsonl"
    log.parent.mkdir()
    log.write_text(json.dumps({"ts": "2026-10-14T12:00:00Z", "event": "launch", "agent": "claude-code",
                               "subject": "out/clean.csv"}) + "\n", encoding="utf-8")
    seen = workdir / "projection.txt"
    fake_adapter(workdir / "adapters", "kimi", f"cat > {seen}\ncat <<'REPLY'\n{PASS_REPLY}\nREPLY")
    assert run(workdir, extra=DAY).returncode == 0
    facts = seen.read_text(encoding="utf-8").split("## Facts taken by a program", 1)[1]
    assert "Запусков /verify за день: 1" in facts and "out/clean.csv" in facts


def test_verifier_of_a_day_reads_the_results_as_written(workdir: Path) -> None:
    # WP-592 F6: the summary said the /verify run was named in the day plan; it was not, and nobody saw it.
    write_results(workdir, plan="Проверка /verify запускалась один раз.")
    seen = workdir / "projection.txt"
    fake_adapter(workdir / "adapters", "kimi", f"cat > {seen}\ncat <<'REPLY'\n{PASS_REPLY}\nREPLY")
    assert run(workdir, extra=DAY).returncode == 0
    results = seen.read_text(encoding="utf-8").split("## Results of the day exactly as written", 1)[1]
    assert "Проверка /verify запускалась один раз." in results and "Сводка: отчёт готов." in results
    assert "вчерашнее" not in results and "плановая строка" not in results


@pytest.mark.parametrize("missing", ["archive/day-plans/DayPlan 2026-10-14.md", "current/WeekReport W42 2026-10-12.md"])
def test_day_without_written_results_is_refused_before_sending(workdir: Path, missing: str) -> None:
    (workdir / "DS-strategy" / missing).unlink()
    called = workdir / "called"
    fake_adapter(workdir / "adapters", "kimi", f"touch {called}\n" + reply_adapter(PASS_REPLY))
    result = run(workdir, extra=DAY)
    assert result.returncode == 2 and "шаг 9" in result.stderr
    assert not called.exists()
    # The strategy day has no day plan, so only the week report is required.
    assert run(workdir, extra=[*DAY, "--strategy-day"]).returncode == (0 if "DayPlan" in missing else 2)


def test_day_close_checklist_without_the_day_is_refused_before_sending(workdir: Path) -> None:
    (workdir / "checklist.md").write_text(DAY_CLOSE, encoding="utf-8")
    called = workdir / "called"
    fake_adapter(workdir / "adapters", "kimi", f"touch {called}\n" + reply_adapter(PASS_REPLY))
    result = run(workdir)
    assert result.returncode == 2 and "--day" in result.stderr
    assert run(workdir, extra=["--day", "14.10.2026"]).returncode == 2, "facts that cannot be collected stop the check"
    assert not called.exists()


def lines_accepted_as_na(workdir: Path, checklist: str, count: int, extra: list[str] | None = None) -> list[int]:
    """The numbers of the lines the program lets the verifier skip as not applicable."""
    (workdir / "checklist.md").write_text(checklist, encoding="utf-8")
    accepted = []
    for skipped in range(1, count + 1):
        statuses = ["na" if n == skipped else "pass" for n in range(1, count + 1)]
        fake_adapter(workdir / "adapters", "kimi", reply_adapter(reply(*statuses, note="setting: off")))
        result = run(workdir, extra=extra)
        assert result.returncode in (0, 22), result.stderr
        if result.returncode == 0:
            accepted.append(skipped)
    return accepted


@pytest.mark.parametrize("extra, strategy_lines", [([], []), (["--strategy-day"], [6, 23])])
def test_day_close_lines_that_may_be_skipped(workdir: Path, extra: list[str], strategy_lines: list[int]) -> None:
    # Only lines that name a condition may be skipped; any other line must be met (WP-592 F6).
    assert lines_accepted_as_na(workdir, DAY_CLOSE, 26, [*DAY, *extra]) == sorted([11, 13, 14, 16, 17, 20, 26, *strategy_lines])


def test_quick_close_facts_and_checklist_are_numbered_together(workdir: Path) -> None:
    # Lines 1-3 are the numbered facts before the checklist; a mix of list styles must not drop them.
    assert lines_accepted_as_na(workdir, QUICK_CLOSE, 15) == [4, 6, 7, 11, 12, 13, 15]


@pytest.mark.parametrize("mark", ["✅", "✔️", "-", "X", ""])
def test_line_with_any_mark_in_the_brackets_needs_an_answer(workdir: Path, mark: str) -> None:
    (workdir / "checklist.md").write_text(f"- [ ] MEMORY\n- [{mark}] Реестр\n", encoding="utf-8")
    fake_adapter(workdir / "adapters", "kimi", reply_adapter(reply("pass")))
    result = run(workdir)
    assert result.returncode == 22
    assert "[2]" in result.stderr


def test_reply_without_an_overall_verdict_is_accepted(workdir: Path) -> None:
    # The prompt asks for the items only.
    items = json.loads(FAIL_REPLY)["items"]
    fake_adapter(workdir / "adapters", "kimi", reply_adapter(json.dumps({"items": items})))
    result = run(workdir)
    assert result.returncode == 10, result.stderr
    assert json.loads(result.stdout)["verdict"] == "fail"


def test_day_close_programs_do_not_need_python_3_10() -> None:
    # Path.write_text(newline=...) breaks on the macOS Python 3.9, which GitHub does not run.
    for name in ("exocortex-publish.sh", "build-active-wp.py"):
        source = (TEMPLATE / "scripts" / name).read_text(encoding="utf-8")
        code = "\n".join(line for line in source.splitlines() if not line.lstrip().startswith("#"))
        assert "write_bytes(" in code and not re.search(r"write_text\([^\n]*newline=", code), name


def test_checklist_without_lines_is_usage_error(workdir: Path) -> None:
    (workdir / "checklist.md").write_text("## Only a heading\n", encoding="utf-8")
    fake_adapter(workdir / "adapters", "kimi", reply_adapter(PASS_REPLY))
    assert run(workdir).returncode == 2


def test_independence_marker(workdir: Path) -> None:
    fake_adapter(workdir / "adapters", "kimi", reply_adapter(PASS_REPLY))
    assert json.loads(run(workdir, extra=["--closer", "claude"]).stdout)["independence"] == "independent"
    assert json.loads(run(workdir, extra=["--closer", "kimi"]).stdout)["independence"] == "weak"
    assert json.loads(run(workdir).stdout)["independence"] == "unknown"


def test_empty_input_file_is_usage_error(workdir: Path) -> None:
    (workdir / "files.txt").write_text("", encoding="utf-8")
    fake_adapter(workdir / "adapters", "kimi", reply_adapter(PASS_REPLY))
    result = run(workdir)
    assert result.returncode == 2
    assert "files file is empty" in result.stderr


def test_projection_has_no_diff_text_only_given_inputs(workdir: Path) -> None:
    # The adapter echoes the projection back inside a valid reply note.
    body = (
        'P=$(cat)\n'
        'printf \'{"verdict":"pass","items":[{"n":1,"check":"echo","status":"pass","note":"%s"},'
        '{"n":2,"check":"b","status":"pass","note":""}]}\' '
        '"$(printf "%s" "$P" | grep -c "^## ")"'
    )
    fake_adapter(workdir / "adapters", "kimi", body)
    (workdir / "remaining.md").write_text("Next: finish phase 7\n", encoding="utf-8")
    result = run(workdir, extra=["--remaining", str(workdir / "remaining.md")])
    assert result.returncode == 0, result.stderr
    # four sections: Checklist, Changed files, Summary, Remaining
    assert json.loads(result.stdout)["items"][0]["note"] == "4"
