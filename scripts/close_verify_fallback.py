#!/usr/bin/env python3
"""Fallback for the close-protocol check by a helper with a clean context (WP-592 Ф7).

The close protocols (run-protocol step 4, day-close step 10a-1) ask for a helper
(sub-agent "R23") that checks the closing against the checklist without the
closing agent's context. Agents that cannot start a sub-agent (Codex, Kimi Code)
use this program instead: it builds a text projection of the same inputs,
passes it through the peer-adapter filter, and asks ANOTHER agent's peer adapter
(`<verifier>-peer-adapter.sh`, text only, no tools) for a strict JSON verdict.

Design: MC-sessions 2026-11-26-07-wp592-f7-fallback-close (agreed with Kimi).
No text of the diff is sent: only the checklist, the list of changed file names,
the summary, when given, the card's remaining-work text and, for a day, two things
day-close-prepare.sh takes from the disk: the facts (--facts) and the day's results as
written (--results). Without them the verifier saw only the closing agent's words and
passed false ones.

Usage:
  python3 close_verify_fallback.py --verifier kimi|codex|claude|grok \\
      --checklist FILE --files FILE --summary FILE [--remaining FILE] \\
      [--closer claude|kimi|codex|grok] [--day YYYY-MM-DD] [--strategy-day] [--timeout SECONDS]

Exit codes (every non-zero code is an honest refusal, never a pass):
  0   nothing failed; lines the JSON lists in "after_push" still have to be checked after sending
  10  fail on substance (the JSON lists the failed items)
  20  verifier unavailable (no adapter or binary, unknown failure of the adapter)
  21  filter refused (PII, secret pattern) — nothing was sent
  22  the reply is not valid verdict JSON, objects without naming a line, skips a checklist line
      or calls a line not applicable although the line does not allow it
  23  access denied by the environment (network off in the sandbox, auth, timeout)
  2   bad arguments, unreadable input or an opinion instead of a fact in the summary — nothing was sent
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

EXIT_PASS = 0
EXIT_FAIL = 10
EXIT_UNAVAILABLE = 20
EXIT_FILTER = 21
EXIT_BAD_REPLY = 22
EXIT_ACCESS_DENIED = 23
EXIT_USAGE = 2

VERIFIERS = ("kimi", "codex", "claude", "grok")
MAX_PROJECTION_BYTES = 60 * 1024
DEFAULT_TIMEOUT_SEC = 300
FACTS_TIMEOUT_SEC = 120
# A checklist that relies on the program's facts names the option that prints them.
FACTS_MARK = "day-close-prepare.sh --facts"

# Adapter stderr markers that mean "the environment forbids the call", not "broken adapter".
ACCESS_DENIED_RE = re.compile(
    r"network is disabled|CODEX_SANDBOX_NETWORK_DISABLED|network/auth/quota|"
    r"authentication|unauthorized|not logged in|login required|quota",
    re.IGNORECASE,
)

STATUSES = ("pass", "fail", "na", "after_push")
# The close protocol marks the lines that can only be true once the work is sent.
AFTER_PUSH_MARK = "после отправки"
# A line may be answered "na" only if its own text says when it does not apply.
NA_MARK_RE = re.compile(r"неприменимо|не применимо|not[_ ]applicable|\bn/a\b|\(условный", re.IGNORECASE)
# These lines are not applicable only when the day being closed is the strategy day.
STRATEGY_DAY_MARK = "n/a на strategy_day"
# The same condition as written in the checklist, with the dash before it and the step reference after it.
STRATEGY_DAY_CLAUSE_RE = re.compile(r"\s*—\s*\*\*[^*]*N/A на strategy_day\*\*(?:\s*\(шаг 0в\))?", re.IGNORECASE)

PROMPT_HEAD = (
    "You are the independent verifier of a close protocol (role R23). You see only the "
    "inputs below, not the closing agent's context. Do not use tools.\n"
    "Answer every numbered checklist line [n] exactly once. Statuses:\n"
    '- "pass": a fact in the inputs confirms the line.\n'
    '- "fail": the line is not met, or the inputs hold no fact that confirms it; the note says what is missing. '
    "Check every requirement the line names: one that is not met, or that the inputs say nothing about, makes the whole "
    'line a "fail". If your note says that something is missing or not updated, the status is "fail".\n'
    '- "na": only for a line marked {na allowed}, when a checkable fact in the inputs (a setting value, a program '
    "or service this installation does not have, a status) shows that the condition named in the line is met; "
    "the note quotes that fact. The closing agent's bare word \"not applicable\", or a service that is set up but "
    "did not answer, is a fail.\n"
    'On any other line "na" is refused. A check that was done and found nothing to do, or a condition in the line '
    'that a fact shows was not triggered, is a "pass".\n'
    f'- "after_push": only for a line that itself says «{AFTER_PUSH_MARK}»: the check runs before sending, '
    "so the line is waiting, not failed.\n"
    "Reply with ONE JSON object and nothing else (no prose, no markdown):\n"
    '{"items":[{"n":1,"check":"<checklist line, short>",'
    '"status":"pass|fail|na|after_push","note":"<one sentence>"}]}\n'
)

# "7. Not applicable." in the summary is the closing agent's opinion, not a fact the verifier can check.
OPINION = (r"(?:неприменимо|не применимо|выполнено|сделано|готово|пропущено|день стратегии|"
           r"n/?a|not applicable|skipped|done|ok|[✅✔☑➖—-])")
BARE_OPINION_RE = re.compile(rf"^[ \t]*(?:[-*] +)?(?:пункт +)?\[?(\d+)\]?[ \t]*[.):—-]?[ \t]*{OPINION}[^\w\n]*$",
                             re.IGNORECASE | re.MULTILINE)
EMPTY_NOTE_RE = re.compile(rf"\W*(?:{OPINION}|нет|none|skip)?\W*", re.IGNORECASE)

# Any mark in the brackets counts: a line ticked with an emoji must not drop out of the check.
ITEM_RE = re.compile(r"^(?:\s*[-*+] \[[^\]]{0,2}\] |(?:[-*+]|\d+[.)]) )")


class FallbackError(Exception):
    """A refusal with the exit code the caller must see."""

    def __init__(self, code: int, message: str) -> None:
        super().__init__(message)
        self.code = code


def read_text(path: str, label: str) -> str:
    try:
        return Path(path).read_text(encoding="utf-8").strip()
    except OSError as exc:
        raise FallbackError(EXIT_USAGE, f"cannot read {label} file {path}: {exc}") from exc


def may_be_na(line: str, strategy_day: bool) -> bool:
    """Whether the line itself says it can be not applicable, on this kind of day."""
    if AFTER_PUSH_MARK in line.lower():
        return False
    if STRATEGY_DAY_MARK in line.lower():
        return strategy_day
    return bool(NA_MARK_RE.search(line))


def number_checklist(checklist: str, strategy_day: bool) -> tuple[str, dict[int, str]]:
    """Put [n] before every checklist line; return the numbered text and the original lines by number.

    On an ordinary day the numbered text loses the "N/A on the strategy day" clauses: verifiers
    answered "na" because of the clause itself, although the condition was not met.
    """
    rows = checklist.splitlines()
    has_items = any(ITEM_RE.match(row) for row in rows)
    lines: dict[int, str] = {}
    numbered = []
    for row in rows:
        if ITEM_RE.match(row) if has_items else row.strip() and not row.startswith("#"):
            lines[len(lines) + 1] = row
            shown = row if strategy_day else STRATEGY_DAY_CLAUSE_RE.sub("", row)
            mark = " {na allowed}" if may_be_na(row, strategy_day) else ""
            row = f"[{len(lines)}] {shown.strip()}{mark}"
        numbered.append(row)
    if not lines:
        raise FallbackError(EXIT_USAGE, "checklist file has no checklist lines")
    return "\n".join(numbered), lines


def from_day_records(option: str, label: str, day: str, *extra: str) -> str:
    """What day-close-prepare.sh prints for the day; without it the check is not worth starting."""
    script = Path(__file__).resolve().parent / "day-close-prepare.sh"
    try:
        proc = subprocess.run(["bash", str(script), option, "--date", day, *extra], capture_output=True, text=True,
                              encoding="utf-8", errors="replace", timeout=FACTS_TIMEOUT_SEC)
    except subprocess.TimeoutExpired as exc:
        raise FallbackError(EXIT_USAGE, f"{label} not collected in {FACTS_TIMEOUT_SEC}s") from exc
    if proc.returncode != 0:
        raise FallbackError(EXIT_USAGE, f"{label} not collected: {(proc.stdout + proc.stderr).strip()[-300:]}")
    return proc.stdout.strip()


def build_projection(checklist: str, files: str, summary: str, remaining: str, facts: str, results: str,
                     strategy_day: bool) -> str:
    day = (
        "The closing agent states that the day being closed is the strategy day (strategy_day). If the inputs "
        'contradict this, the lines that rely on it are a "fail".\n'
        if strategy_day else "The day being closed is NOT the strategy day (strategy_day).\n"
    )
    parts = [PROMPT_HEAD + day, "## Checklist\n" + checklist, "## Changed files (names only)\n" + files,
             "## Summary of the session\n" + summary]
    if facts:
        parts.append("## Facts taken by a program from its records\n"
                     "They outrank the summary. Where the summary contradicts one of them (a count, who did a piece of "
                     'work, whether a session is alive, whether /verify ran), the line that relies on it is a "fail"; '
                     "the note quotes both. A fact the program calls unknown must stay unknown in the summary.\n" + facts)
    if results:
        parts.append("## Results of the day exactly as written in the files\n"
                     "This is what the person will read. When a line requires something to be named, written or recorded in "
                     "the results of the day, look for it here: if it is absent, the line is a \"fail\", even if the summary "
                     "says it is written. Where this text contradicts the facts taken by a program or the summary, the line "
                     "that relies on it is a \"fail\"; the note quotes both.\n" + results)
    if remaining:
        parts.append("## Remaining-work text of the work-product card\n" + remaining)
    text = "\n\n".join(parts) + "\n"
    size = len(text.encode("utf-8"))
    if size > MAX_PROJECTION_BYTES:
        raise FallbackError(EXIT_USAGE, f"projection is {size} bytes, limit {MAX_PROJECTION_BYTES}: shorten the inputs")
    return text


def resolve_adapter(verifier: str) -> Path:
    base = Path(os.environ.get("IWE_CLOSE_VERIFY_ADAPTER_DIR") or Path(__file__).resolve().parent)
    adapter = base / f"{verifier}-peer-adapter.sh"
    if not adapter.is_file():
        raise FallbackError(EXIT_UNAVAILABLE, f"adapter not found: {adapter}")
    return adapter


def run_filter(projection: str) -> str:
    """Pass the projection through the same PII/secret filter the peer adapters use."""
    filter_script = Path(__file__).resolve().parent / "peer-adapter-filter.py"
    if not filter_script.is_file():
        raise FallbackError(EXIT_FILTER, f"filter missing: {filter_script}; nothing sent")
    with tempfile.TemporaryDirectory(prefix="close-verify-") as tmp:
        src, dst = Path(tmp, "src"), Path(tmp, "dst")
        src.mkdir()
        dst.mkdir()
        Path(tmp, "agentigore").write_text("", encoding="utf-8")
        (src / "projection.txt").write_text(projection, encoding="utf-8")
        env = dict(os.environ, SRC_DIR=str(src), DST_DIR=str(dst), AGENTIGORE_FILE=str(Path(tmp, "agentigore")))
        proc = subprocess.run([sys.executable, str(filter_script)], env=env, capture_output=True, text=True)
        cleaned = dst / "projection.txt"
        if proc.returncode != 0 or not cleaned.is_file():
            raise FallbackError(EXIT_FILTER, f"filter refused (code {proc.returncode}): {proc.stderr.strip()[-300:]}")
        return cleaned.read_text(encoding="utf-8")


def call_adapter(adapter: Path, prompt: str, timeout: int) -> str:
    env = dict(os.environ, IWE_PEER_PLAIN="1")
    try:
        proc = subprocess.run(["bash", str(adapter)], input=prompt, env=env, capture_output=True,
                              text=True, timeout=timeout)
    except subprocess.TimeoutExpired as exc:
        raise FallbackError(EXIT_ACCESS_DENIED, f"adapter timed out after {timeout}s") from exc
    tail = proc.stderr.strip()[-300:]
    if proc.returncode == 0:
        return proc.stdout
    if proc.returncode in (2, 3):
        raise FallbackError(EXIT_FILTER, f"adapter filter refused (code {proc.returncode}): {tail}")
    if proc.returncode == 6 or ACCESS_DENIED_RE.search(proc.stderr):
        raise FallbackError(EXIT_ACCESS_DENIED, f"environment denied the call (adapter code {proc.returncode}): {tail}")
    if proc.returncode == 7:
        raise FallbackError(EXIT_BAD_REPLY, "adapter returned an empty reply")
    raise FallbackError(EXIT_UNAVAILABLE, f"adapter failed (code {proc.returncode}): {tail}")


def na_refusal(item: dict, line: str, strategy_day: bool) -> str | None:
    """Why "na" cannot be accepted for this line, or None."""
    if not may_be_na(line, strategy_day):
        if STRATEGY_DAY_MARK in line.lower():
            return 'is "na" only on the strategy day, and this day is not one'
        return 'does not say when it is not applicable, "na" is refused'
    if all(EMPTY_NOTE_RE.fullmatch(str(item.get(key) or "")) for key in ("note", "quote")):
        return 'is "na" without the fact that makes it not applicable'
    return None


def check_items(items: list, lines: dict[int, str], strategy_day: bool) -> None:
    """Every checklist line is answered once, with a status that line allows."""
    seen: set[int] = set()
    for item in items:
        if not isinstance(item, dict) or not isinstance(item.get("check"), str) or item.get("status") not in STATUSES:
            raise FallbackError(EXIT_BAD_REPLY, f'each item needs "check" (text) and "status" ({"|".join(STATUSES)})')
        number = item.get("n")
        if type(number) is not int or number not in lines or number in seen:
            raise FallbackError(EXIT_BAD_REPLY, f'item "n" is missing, unknown or repeated: {number!r}')
        seen.add(number)
        if item["status"] == "after_push" and AFTER_PUSH_MARK not in lines[number].lower():
            raise FallbackError(EXIT_BAD_REPLY, f'line {number} does not say «{AFTER_PUSH_MARK}», it cannot wait for sending')
        refusal = na_refusal(item, lines[number], strategy_day) if item["status"] == "na" else None
        if refusal:
            raise FallbackError(EXIT_BAD_REPLY, f"line {number} {refusal}")
    skipped = sorted(set(lines) - seen)
    if skipped:
        raise FallbackError(EXIT_BAD_REPLY, f"checklist lines without an answer: {skipped}")


def parse_verdict(reply: str, lines: dict[int, str], strategy_day: bool) -> dict:
    text = reply.strip()
    fenced = re.fullmatch(r"```(?:json)?\s*(.*?)\s*```", text, re.DOTALL)
    if fenced:
        text = fenced.group(1)
    try:
        data = json.loads(text)
    except json.JSONDecodeError as exc:
        raise FallbackError(EXIT_BAD_REPLY, f"reply is not JSON: {exc}") from exc
    items = data.get("items") if isinstance(data, dict) else None
    if not isinstance(items, list) or not items:
        raise FallbackError(EXIT_BAD_REPLY, 'reply lacks a non-empty "items" list')
    check_items(items, lines, strategy_day)
    any_failed = any(item["status"] == "fail" for item in items)
    # The verdict follows from the items: a failed line counts even if the reply calls itself "pass".
    if data.get("verdict") == "fail" and not any_failed:
        raise FallbackError(EXIT_BAD_REPLY, 'verdict "fail" without a failed item')
    data["verdict"] = "fail" if any_failed else "pass"
    data["after_push"] = [item["n"] for item in items if item["status"] == "after_push"]
    data["na"] = [item["n"] for item in items if item["status"] == "na"]
    return data


def independence(verifier: str, closer: str | None) -> str:
    if closer is None:
        return "unknown"
    return "weak" if closer == verifier else "independent"


def run(args: argparse.Namespace) -> int:
    checklist = read_text(args.checklist, "checklist")
    files = read_text(args.files, "files")
    summary = read_text(args.summary, "summary")
    remaining = read_text(args.remaining, "remaining") if args.remaining else ""
    for label, value in (("checklist", checklist), ("files", files), ("summary", summary)):
        if not value:
            raise FallbackError(EXIT_USAGE, f"{label} file is empty")
    bare = BARE_OPINION_RE.findall(summary)
    if bare:
        raise FallbackError(EXIT_USAGE, f"summary lines {', '.join(bare)} give an opinion instead of a fact")
    if FACTS_MARK in checklist and not args.day:
        raise FallbackError(EXIT_USAGE, "this checklist relies on the facts of the day: add --day YYYY-MM-DD")
    facts = from_day_records("--facts", "facts of the day", args.day) if args.day else ""
    strategy = ["--strategy-day"] if args.strategy_day else []
    results = from_day_records("--results", "results of the day", args.day, *strategy) if args.day else ""
    numbered, lines = number_checklist(checklist, args.strategy_day)
    adapter = resolve_adapter(args.verifier)
    filtered = run_filter(build_projection(numbered, files, summary, remaining, facts, results, args.strategy_day))
    verdict = parse_verdict(call_adapter(adapter, filtered, args.timeout), lines, args.strategy_day)
    verdict["verifier"] = args.verifier
    verdict["independence"] = independence(args.verifier, args.closer)
    print(json.dumps(verdict, ensure_ascii=False))
    return EXIT_PASS if verdict["verdict"] == "pass" else EXIT_FAIL


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--verifier", required=True, choices=VERIFIERS)
    parser.add_argument("--checklist", required=True)
    parser.add_argument("--files", required=True)
    parser.add_argument("--summary", required=True)
    parser.add_argument("--remaining")
    parser.add_argument("--closer", choices=VERIFIERS + ("hermes",), help="the agent that did the closing")
    parser.add_argument("--day", help="Day Close: the day being closed, its facts and written results are added to the inputs")
    parser.add_argument("--strategy-day", action="store_true", help="the day being closed is the strategy day")
    parser.add_argument("--timeout", type=int, default=DEFAULT_TIMEOUT_SEC)
    args = parser.parse_args(argv)
    try:
        return run(args)
    except FallbackError as err:
        print(f"close-verify-fallback: {err}", file=sys.stderr)
        return err.code


if __name__ == "__main__":
    sys.exit(main())
