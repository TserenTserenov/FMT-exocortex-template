#!/usr/bin/env bash
# Regression coverage for issue #1751: the keyword path of artifactor.py matched a
# protocol name ("Day Open", "Day Close") anywhere in the request, so descriptions of
# other work were classified as a protocol run (day_open / trivial / «План дня»).
# A protocol is now recognised only as a command at the start of the request,
# optionally after one launch word; every other keyword still matches anywhere.
# Each case checks the whole five-value result of classify(), not only task_type.
# ARTIFACTOR may point at another copy of artifactor.py (to show the test fails on the old code).
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
SCRIPT="${ARTIFACTOR:-$ROOT/scripts/artifactor.py}"

python3 -I - "$SCRIPT" <<'PY'
import importlib.util
import sys

spec = importlib.util.spec_from_file_location("artifactor", sys.argv[1])
artifactor = importlib.util.module_from_spec(spec)
spec.loader.exec_module(artifactor)

NONE = (None, None, None, None, None)
DAY_OPEN = ("day_open", "trivial", "WorkDone", "План дня", "episteme")
WEEK_CLOSE = ("week_close", "trivial", "WorkDone", "Итоги недели", "episteme")
BOT_FIX = ("bot_fix", "closed-loop", "WorkDone", "Бот", "system")

CASES = [
    # The two live cases from the issue: a protocol named inside a description of other work.
    ("Аудит механизмов синхронизации задач и дел между SingularityApp, Obsidian и протоколами Day Open / Day Close / Week Close", NONE),
    ("Детектор молчаливой деградации механизмов синхронизации: проверка в Day Open что каждый механизм отработал за N дней", NONE),
    # Talking about a command, negating it, or the keyword inside a longer word.
    ("расскажи про day open", NONE),
    ("не запускай day open", NONE),
    ("today opened a new file", NONE),
    ("не открывай день", NONE),
    ("пожалуйста, не закрывай неделю", NONE),
    ("давай не запускать закрытие месяца", NONE),
    ("он сказал: day open", NONE),
    # A deliberate refusal of the keyword path: other phrasings go to the LLM path.
    ("прошу открыть день", NONE),
    # Commands: bare, with a slash, with punctuation, with a tail, after a launch word.
    ("day open", DAY_OPEN),
    ("/day-open", DAY_OPEN),
    ("Открывай день!", DAY_OPEN),
    ("открывай день и собери план на сегодня", DAY_OPEN),
    ("day open, пожалуйста", DAY_OPEN),
    ("запусти week close", WEEK_CLOSE),
    ("пожалуйста, запусти day open", DAY_OPEN),
    ("пожалуйста, не запускай day open", NONE),
    ("закрывай неделю", WEEK_CLOSE),
    # A non-protocol keyword still matches anywhere in the text.
    ("кажется, бот упал опять ночью", BOT_FIX),
]

failed = 0
for text, expected in CASES:
    got = artifactor.classify(text)
    if got == expected:
        print(f"  ✅ PASS: {text!r} -> {got[0]}")
    else:
        print(f"  ❌ FAIL: {text!r}: expected {expected}, got {got}", file=sys.stderr)
        failed = 1
sys.exit(failed)
PY
rc=$?
if [ "$rc" -eq 0 ]; then
    echo "test-1751-cmd: all passed"
else
    echo "test-1751-cmd: FAILED" >&2
fi
exit "$rc"
