#!/usr/bin/env python3
"""Facts of a day that a program can establish (WP-592 Ф6).

Closing agents wrote such facts from memory and got them wrong: "/verify was not
run today" on a day it ran twice, a session whose process had died called live,
a wrong number of commits. This program prints them from the records instead.

Usage:
  day_facts.py report --workspace DIR --since "YYYY-MM-DD HH:MM:SS" --until ... [--template DIR]
  day_facts.py sessions --workspace DIR         # open session marks and their processes
  day_facts.py results --strategy DIR --day YYYY-MM-DD [--strategy-day]   # texts of the day's results, as written
  day_facts.py verify-verdict --workspace DIR --verdict V --subject TEXT --agent A [--conversation ID]

It only reads, except verify-verdict, which appends one line to the /verify log.
The launch itself is logged by .claude/hooks/verify-run-record.sh in Claude Code.
Every fact the records do not settle is printed as unknown, never guessed.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from collections import Counter
from datetime import datetime, timedelta, timezone
from pathlib import Path

VERIFY_LOG = ".iwe-runtime/verify-runs.jsonl"
SESSIONS_DIR = ".iwe-runtime/sessions"
VERDICTS = ("PASS", "CONDITIONAL", "FAIL", "UNKNOWN", "NOT_VERIFIABLE")
LISTED_COMMITS_PER_REPO = 25
# The facts go to a verifier whose input is limited, so a very busy day is listed in part.
LISTED_COMMITS = 60
SUBJECT_LIMIT = 200
# `ps` reports whole seconds, and the mark is written a moment after the process starts.
START_SLACK = timedelta(seconds=5)
EXTENSION_RE = re.compile(r"day-close\.(?:before|checks|after)(?:\..*)?\.md")
ETIME_RE = re.compile(r"(?:(?:(\d+)-)?(\d+):)?(\d+):(\d+)")
# Verifiers took the loader's exit code 0 for "the extension was carried out" (WP-592 F6).
EXTENSIONS_NOTE = ("Выполнены ли они, программа не знает: код 0 загрузчика значит только «файл найден». Одного имени файла "
                   "в сводке мало: нужно описание действия или причина пропуска, которую допускает чеклист")
NO_VERIFY_RUNS = ("Запусков /verify за день: записей нет (журнал ведут Claude Code и сам навык; "
                  "проверки без навыка сюда не попадают)")
UNSIGNED = "без подписи агента (человек или программа)"


def parse_utc(text: str) -> datetime | None:
    """A "...Z" timestamp in the local zone; it keeps its offset, so a clock change does not shift comparisons."""
    try:
        moment = datetime.strptime(text, "%Y-%m-%dT%H:%M:%SZ")
    except ValueError:
        return None
    return moment.replace(tzinfo=timezone.utc).astimezone()


def clock(moment: datetime | None) -> str:
    return moment.strftime("%d.%m %H:%M") if moment else "время неизвестно"


# --- commits ---------------------------------------------------------------

def git(repo: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True,
                          encoding="utf-8", errors="replace")


def day_commits(repo: Path, since: str, until: str) -> list[tuple[str, str, str]] | None:
    """(id, subject, trailers) of the day's commits, oldest first; None when git could not read the history."""
    # Code 1 is "no commits yet"; anything else (a foreign owner, a damaged repository) is a failure.
    head = git(repo, "rev-parse", "--verify", "-q", "HEAD").returncode
    if head == 1:
        return []
    # -z: a subject may hold any line separator, so commits are not told apart by lines.
    log = git(repo, "log", "-z", "HEAD", "--no-merges", "--reverse", f"--since={since}", f"--until={until}",
              "--format=%H%x00%s%x00%(trailers:key=Co-Authored-By,valueonly,separator=%x1f)")
    if head != 0 or log.returncode != 0:
        return None
    fields = log.stdout.split("\0")
    return [(sha, " ".join(subject.split()), trailers)
            for sha, subject, trailers in zip(fields[0::3], fields[1::3], fields[2::3])]


def day_repos(workspace: Path, template: Path | None) -> list[Path]:
    """Repositories of the workspace, two levels deep, each once.

    The template clone is left out: updates write its history. So are hidden folders and
    linked worktrees (their .git is a file)."""
    repos: dict[Path, Path] = {}
    for path in [workspace, *sorted(workspace.glob("[!.]*")), *sorted(workspace.glob("[!.]*/[!.]*"))]:
        if (path / ".git/HEAD").is_file() and not (template and path.resolve() == template.resolve()):
            repos.setdefault(path.resolve(), path)
    return list(repos.values())


def signature(trailers: str) -> str:
    # No e-mail addresses: the facts are sent to a verifier outside this machine.
    names = [" ".join(re.sub(r"<[^>]*>|\S*@\S*", " ", name).split()) for name in trailers.split("\x1f")]
    return ", ".join(name for name in names if name) or UNSIGNED


def commit_lines(workspace: Path, repos: list[Path], since: str, until: str) -> list[str]:
    lines: list[str] = []
    total, unread, room = 0, 0, LISTED_COMMITS
    seen: set[str] = set()  # two clones of one repository hold the same commits
    for repo in repos:
        name = repo.name if repo == workspace else repo.relative_to(workspace).as_posix()
        commits = day_commits(repo, since, until)
        if commits is None:
            unread += 1
            lines.append(f"- {name}: историю прочитать не удалось, коммиты не посчитаны")
            continue
        repeated = sum(sha in seen for sha, _, _ in commits)
        if repeated:
            lines.append(f"- {name}: повторных коммитов из другой копии репозитория {repeated}, второй раз не посчитаны")
        commits = [commit for commit in commits if commit[0] not in seen]
        if not commits:
            continue
        seen.update(sha for sha, _, _ in commits)
        total += len(commits)
        by_agent = Counter(signature(trailers) for _, _, trailers in commits)
        shares = "; ".join(f"{agent}: {count}" for agent, count in by_agent.most_common())
        lines.append(f"- {name}: {len(commits)} ({shares})")
        listed = min(len(commits), LISTED_COMMITS_PER_REPO, room)
        room -= listed
        lines += [f"  - {sha[:8]} «{subject}» — {signature(trailers)}"
                  for sha, subject, trailers in commits[:listed]]
        if len(commits) > listed:
            lines.append(f"  - … и ещё {len(commits) - listed}")
    at_least = "не меньше " if unread else ""
    return [f"Коммитов за день: {at_least}{total} (текущие ветки репозиториев рабочей папки на двух уровнях; одинаковые коммиты "
            "разных копий один раз; без слияний, без папки шаблона; коммит самого закрытия появится позже)", *lines]


# --- sessions --------------------------------------------------------------

def read_mark(path: Path) -> dict[str, str]:
    """First value of every "key: value" line of a session mark."""
    fields: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        key, sep, value = line.partition(": ")
        if sep:
            fields.setdefault(key, value.strip())
    return fields


def recorded_identity_verdict(record: str, pid: str) -> str:
    library = Path(__file__).resolve().parent / "lib" / "process-identity.sh"
    proc = subprocess.run(["bash", "-c", '. "$1" && process_identity_verdict "$2" "$3"', "_", str(library), record, pid],
                          capture_output=True, text=True)
    return {"match": "alive", "dead": "dead"}.get(proc.stdout.strip(), "unknown")


def process_start(pid: int) -> datetime | None:
    try:
        proc = subprocess.run(["ps", "-o", "etime=", "-p", str(pid)], capture_output=True, text=True)
    except OSError:
        return None
    match = ETIME_RE.fullmatch(proc.stdout.strip())
    if not match:
        return None
    days, hours, minutes, seconds = (int(part or 0) for part in match.groups())
    return datetime.now(timezone.utc) - timedelta(days=days, hours=hours, minutes=minutes, seconds=seconds)


def process_state(mark: dict[str, str]) -> str:
    """alive | dead | unknown for the process that opened the session."""
    pid = mark.get("pid", "")
    # A service mark may hold the id of a short-lived shell, so its death proves nothing.
    if "housekeeping" in mark or not re.fullmatch(r"[1-9]\d{0,8}", pid):
        return "unknown"
    if mark.get("pid_start_id"):
        return recorded_identity_verdict(mark["pid_start_id"], pid)
    # Without the recorded identity only macOS gives a safe answer: on Windows os.kill()
    # stops the process, and a Linux sandbox may hide processes that are alive.
    if sys.platform != "darwin":
        return "unknown"
    try:
        os.kill(int(pid), 0)
    except ProcessLookupError:
        return "dead"
    except PermissionError:
        pass
    started, opened = process_start(int(pid)), parse_utc(mark.get("opened_at", ""))
    if started is None or opened is None:
        return "unknown"
    return "dead" if started > opened + START_SLACK else "alive"


STATE_TEXT = {
    "alive": "ЖИВАЯ: её процесс работает",
    "dead": "ОБОРВАНА: сессия не закрыта, а процесса, который её открыл, больше нет",
    "unknown": "НЕИЗВЕСТНО, жива ли: проверить процесс по отметке нельзя",
}


def mark_title(mark: dict[str, str]) -> str:
    subject = f"служебная {mark['housekeeping']}" if "housekeeping" in mark else mark.get("wp", "РП не указан")
    return f"{mark.get('agent', 'агент не указан')}, {subject}"


def open_session_lines(workspace: Path) -> list[str]:
    folder = workspace / SESSIONS_DIR
    lines = []
    for path in sorted(folder.glob("*.open")):
        try:
            mark = read_mark(path)
            touched = datetime.fromtimestamp(path.stat().st_mtime)
        except FileNotFoundError:  # closed while this program was reading
            continue
        except OSError as exc:
            lines.append(f"- отметка {path.name} не прочитана: {exc.strerror}")
            continue
        opened = parse_utc(mark.get("opened_at") or mark.get("created_at", ""))
        state = "служебная отметка протокола, не сессия РП" if "housekeeping" in mark else STATE_TEXT[process_state(mark)]
        lines.append(f"- {mark_title(mark)}: открыта {clock(opened)}, последняя запись {clock(touched)}. {state}. Отметка {path.name}")
    return [f"Незакрытых отметок сессий: {len(lines)}", *lines]


def closed_session_lines(workspace: Path, since: datetime, until: datetime) -> list[str]:
    lines, untimed, unread = [], 0, 0
    for path in sorted((workspace / SESSIONS_DIR).glob("*.open.closed*")):
        try:
            mark = read_mark(path)
            touched = datetime.fromtimestamp(path.stat().st_mtime, timezone.utc)
        except OSError:
            unread += 1
            continue
        if "housekeeping" in mark:
            continue
        closed = parse_utc(mark.get("closed_at", ""))
        if closed is None:
            untimed += since <= touched <= until
        elif since <= closed <= until:
            lines.append(f"- {mark_title(mark)}: закрыта {clock(closed)}")
    header = f"Сессий РП закрыто за день: {len(lines)}"
    if untimed:
        lines.append(f"- ещё {untimed} закрытых отметок без времени закрытия, последняя запись в них сделана в этот день")
    if unread:
        lines.append(f"- не прочитано закрытых отметок: {unread}, сессий могло быть больше")
    return [header, *lines]


# --- /verify runs ----------------------------------------------------------

def read_verify_log(workspace: Path) -> tuple[list[dict], int]:
    """Log records in order, and the number of lines that could not be read."""
    path = workspace / VERIFY_LOG
    if not path.is_file():
        return [], 0
    records, broken = [], 0
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        try:
            record = json.loads(line)
            record["at"] = parse_utc(record["ts"])
        except (ValueError, KeyError, TypeError):
            broken += 1
            continue
        if record["at"] is None or record.get("event") not in ("launch", "verdict"):
            broken += 1
            continue
        records.append(record)
    return records, broken


def same_conversation(launch: dict, verdict: dict) -> bool:
    if launch.get("conversation") and verdict.get("conversation"):
        return launch["conversation"] == verdict["conversation"]
    return launch.get("agent") == verdict.get("agent")


def verify_runs(records: list[dict]) -> list[dict]:
    """One entry per run: a verdict joins the latest open launch of its conversation, else it is a run of its own."""
    runs: list[dict] = []
    for record in records:
        if record["event"] == "launch":
            runs.append(dict(record))
            continue
        launch = next((run for run in reversed(runs) if "verdict" not in run and same_conversation(run, record)), None)
        if launch is None:
            runs.append(dict(record))
        else:
            launch["verdict"] = record.get("verdict")
            launch["subject"] = launch.get("subject") or record.get("subject")
    return runs


def verify_lines(workspace: Path, since: datetime, until: datetime) -> list[str]:
    records, broken = read_verify_log(workspace)
    runs = [run for run in verify_runs(records) if since <= run["at"] <= until]
    lines = [f"- {clock(run['at'])}, {run.get('agent') or 'агент не указан'}: {(run.get('subject') or 'предмет не записан').rstrip('. ')}. "
             f"Вердикт: {run.get('verdict') or 'не записан'}" for run in runs]
    if broken:
        lines.append(f"- нечитаемых строк журнала: {broken}, запусков могло быть больше")
    if runs:
        return [f"Запусков /verify за день: {len(runs)}", *lines]
    return [NO_VERIFY_RUNS, *lines]


# --- the day's results, as written ------------------------------------------

DAY_RESULTS_RE = re.compile(r"\W*(?:\d+\.\s*)?\W*(?:Итоги дня|Day summary)\b", re.IGNORECASE)
WEEK_RESULTS_RE = re.compile(r"Итоги|Сводка|Results|Summary", re.IGNORECASE)
HEADING_RE = re.compile(r"(#{1,6})\s")
TAG_RE = re.compile(r"<[^>]+>")
MONTH_FORMS = ("янв(?:ар[ьяе])?|jan(?:uary)?", "фев(?:рал[ьяе])?|feb(?:ruary)?", "мар(?:т[ае]?)?|mar(?:ch)?",
               "апр(?:ел[ьяе])?|apr(?:il)?", "ма[йяе]|may", "июн[ьяе]?|june?", "июл[ьяе]?|july?",
               "авг(?:уст[ае]?)?|aug(?:ust)?", "сен(?:т|тябр[ьяе])?|sept?(?:ember)?", "окт(?:ябр[ьяе])?|oct(?:ober)?",
               "ноя(?:бр[ьяе])?|nov(?:ember)?", "дек(?:абр[ьяе])?|dec(?:ember)?")
MONTH = "(?:" + "|".join(MONTH_FORMS) + ")"
DATE_RE = re.compile(rf"\b\d{{4}}-(?P<iso_month>\d\d)-(?P<iso_day>\d\d)\b"
                     rf"|\b(?P<dotted_day>\d{{1,2}})[./](?P<dotted_month>0?[1-9]|1[0-2])\b"
                     rf"|\b(?P<word_day>\d{{1,2}})\s+(?P<word_month>{MONTH})\b"
                     rf"|\b(?P<month_first>{MONTH})\.?\s+(?P<day_second>\d{{1,2}})\b"
                     rf"|\b(?P<bare_day>\d{{1,2}})\b", re.IGNORECASE)


def month_number(word: str) -> int:
    return next(number for number, forms in enumerate(MONTH_FORMS, 1) if re.fullmatch(forms, word, re.IGNORECASE))


def names_week(title: str, date_end: int) -> bool:
    """Whether a title is about a whole week: a week word and a range of dates, "W42: 12 окт — 18 окт"."""
    dash = re.match(r"\s*[—–-]\s*", title[date_end:])
    return bool(dash and re.search(r"\bW\d{1,2}\b|недел|\bweek", title, re.IGNORECASE)
                and DATE_RE.match(title, date_end + dash.end()))


def names_day(title: str, day: str, month_known: bool = True) -> bool:
    """Whether the date of a results title is this day: "2026-12-30", "30.12", "30 декабря", "Dec 30" or a bare "30".

    Only the first date after the word "Итоги" counts (before it, when none follows): later numbers are
    hours and commits, not dates. A bare "30" is enough only when the file tells the month (month_known).
    """
    word = WEEK_RESULTS_RE.search(title)
    if not word:
        return False
    found = DATE_RE.search(title, word.end()) or DATE_RE.search(title[:word.start()])
    if not found or names_week(title, found.end()):
        return False
    if found["bare_day"] and not month_known:
        return False
    if found[0].count("-") == 2:
        return found[0] == day
    number = found["dotted_day"] or found["word_day"] or found["day_second"] or found["bare_day"]
    named = found["word_month"] or found["month_first"]
    month = month_number(named) if named else int(found["dotted_month"] or day[5:7])
    return (month, int(number)) == (int(day[5:7]), int(day[8:]))


def text_block(lines: list[str], start: int) -> str:
    """The text a title opens: up to the next heading of its level, or the end of its <details>."""
    heading = HEADING_RE.match(lines[start])
    depth, end = 1 - lines[start].count("</details>"), len(lines)
    if not heading and depth <= 0:  # the whole entry is on one line
        return lines[start].strip()
    for number in range(start + 1, len(lines)):
        line = lines[number]
        if heading:
            following = HEADING_RE.match(line)
            if following and len(following[1]) <= len(heading[1]):
                end = number
                break
        else:
            depth += line.count("<details") - line.count("</details>")
            if depth <= 0:
                end = number
                break
    return "\n".join(lines[start:end]).strip()


def has_text(block: str) -> bool:
    """Whether anything is written under the title: headings and tags alone are an empty form."""
    body = block.split("\n")[1:] if HEADING_RE.match(block) else re.sub(r"<summary.*?</summary>", "", block, flags=re.S).split("\n")
    return any(re.search(r"\w", TAG_RE.sub("", line)) for line in body if not HEADING_RE.match(line))


def find_blocks(path: Path, wanted) -> list[str]:
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    blocks = [text_block(lines, number) for number, line in enumerate(lines)
              if (HEADING_RE.match(line) or "<summary" in line) and wanted(path, TAG_RE.sub("", line))]
    return [block for block in blocks if has_text(block)]


def dated_name(path: Path):
    return re.search(r"\d{4}-\d{2}-\d{2}", path.name)


def week_files(current: Path, kind: str, day: str) -> list[Path]:
    """Reports or plans of the week of this day; a file without a date in its name goes last."""
    dated, undated = [], []
    for path in sorted(current.glob(f"{kind}*.md")):
        date = dated_name(path)
        if not date:
            undated.append(path)
        elif abs((datetime.strptime(date[0], "%Y-%m-%d") - datetime.strptime(day, "%Y-%m-%d")).days) <= 6:
            dated.append(path)
    return dated + undated


def print_results(args: argparse.Namespace) -> int:
    """Print the day's results from the day plan and the week report; 1 when one of them is not written."""
    plans = [args.strategy / "archive/day-plans" / f"DayPlan {args.day}.md", args.strategy / "current" / f"DayPlan {args.day}.md"]
    reports = [path for kind in ("WeekReport", "WeekPlan") for path in week_files(args.strategy / "current", kind, args.day)]
    sources = [("план дня", plans, lambda path, title: DAY_RESULTS_RE.match(title)),
               ("отчёт недели", reports, lambda path, title: names_day(title, args.day, bool(dated_name(path))))]
    missing = 0
    for label, paths, wanted in sources[args.strategy_day:]:  # the strategy day has no day plan
        found = next(((path, blocks) for path in paths if path.is_file() for blocks in [find_blocks(path, wanted)] if blocks), None)
        if found is None:
            missing += 1
            print(f"Итоги за {args.day} не найдены: {label} (шаг 9 навыка day-close)")
            continue
        path, blocks = found
        print(f"=== {label}: {path.relative_to(args.strategy).as_posix()} ===\n" + "\n\n".join(blocks))
    return 1 if missing else 0


def append_verdict(args: argparse.Namespace) -> None:
    record = {"ts": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"), "event": "verdict", "agent": args.agent,
              "conversation": args.conversation, "subject": " ".join(args.subject.split())[:SUBJECT_LIMIT],
              "verdict": args.verdict}
    path = args.workspace / VERIFY_LOG
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as log:
        log.write(json.dumps(record, ensure_ascii=False) + "\n")
    print(f"записано: вердикт {args.verdict}")


def extension_lines(workspace: Path) -> list[str]:
    """The Day Close extension files load-extensions.sh looks for, a broken link included."""
    try:
        names = sorted(path.name for path in (workspace / "extensions").iterdir()
                       if EXTENSION_RE.fullmatch(path.name))
    except FileNotFoundError:
        names = []
    except OSError as exc:
        return [f"Расширения закрытия дня: папка extensions/ не прочитана: {exc.strerror}"]
    header = f"Расширений закрытия дня в папке extensions/: {len(names)}"
    return [f"{header}. {EXTENSIONS_NOTE}", *(f"- {name}" for name in names)] if names else [header]


def report(args: argparse.Namespace) -> None:
    since, until = (datetime.strptime(text, "%Y-%m-%d %H:%M:%S").astimezone() for text in (args.since, args.until))
    print(f"Факты дня по записям программ, на {datetime.now():%d.%m.%Y %H:%M}")
    for block in (commit_lines(args.workspace, day_repos(args.workspace, args.template), args.since, args.until),
                  closed_session_lines(args.workspace, since, until),
                  open_session_lines(args.workspace),
                  verify_lines(args.workspace, since, until),
                  extension_lines(args.workspace)):
        print("\n".join(block))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("report", "sessions", "verify-verdict"):
        commands.add_parser(name).add_argument("--workspace", required=True, type=Path)
    commands.choices["report"].add_argument("--since", required=True)
    commands.choices["report"].add_argument("--until", required=True)
    commands.choices["report"].add_argument("--template", type=Path)
    results = commands.add_parser("results")
    results.add_argument("--strategy", required=True, type=Path)
    results.add_argument("--day", required=True)
    results.add_argument("--strategy-day", action="store_true")
    verdict = commands.choices["verify-verdict"]
    verdict.add_argument("--verdict", required=True, choices=VERDICTS)
    verdict.add_argument("--subject", required=True)
    verdict.add_argument("--agent", required=True)
    verdict.add_argument("--conversation", default="")
    args = parser.parse_args(argv)
    # On Windows a pipe gets the system code page, which has no room for this text.
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if args.command == "results":
        return print_results(args)
    if args.command == "report":
        report(args)
    elif args.command == "sessions":
        print("\n".join(open_session_lines(args.workspace)))
    else:
        append_verdict(args)
    return 0


if __name__ == "__main__":
    sys.exit(main())
