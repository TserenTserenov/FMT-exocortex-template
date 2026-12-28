"""Bind Kimi day-marker commands to the session in the PreToolUse envelope."""

import json
import os
import re
import shlex
import stat
import sys
import time
from pathlib import Path

REQUEST = re.compile(r"[0-9a-f]{32}\Z")
SESSION = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,127}\Z")
REASONS = {"day-open", "day-close"}
TTL_SECONDS = 120
KEEP_SECONDS = 86400  # used and expired receipts are removed a day later


def receipt_path(root, request):
    if not REQUEST.fullmatch(request):
        raise ValueError("нужен номер запроса из 32 шестнадцатеричных символов")
    directory = root / ".iwe-runtime" / "kimi-housekeeping"
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    info = directory.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.geteuid() or info.st_mode & 0o077:
        raise ValueError("каталог подтверждений Кими имеет небезопасные права")
    return directory / request


def unquoted(command):
    """The text without quotes and backslashes, so that cutting a word by them hides nothing."""
    return command.translate(str.maketrans("", "", "'\"\\"))


def plain_words(command):
    """Words of one command the shell passes on as written, or None when it would do anything else."""
    outside_quotes = re.sub(r"""'[^']*'|"[^"$`\\]*\"""", "", command.strip())
    if not re.fullmatch(r"[\w ./:=,@%+-]*", outside_quotes):
        return None
    words = shlex.split(command)
    runs_text = any(word in {"eval", "source", "."} or re.fullmatch(r"-[a-z]*c", word) for word in words)
    return None if runs_text else words


def option_values(words, option):
    return [value for name, value in zip(words, words[1:]) if name == option]


def names_day_marker(command):
    """Can this Shell call open or close a day marker as Kimi?

    A plain command is judged by its words, so a mention inside a quoted text passes. In any other
    command a mention is enough: guessing what the shell makes of it always leaves a way around.
    """
    text = unquoted(command)
    if "--housekeeping" not in text:
        return False
    words = plain_words(command)
    if words is None:
        return (any(reason in text for reason in REASONS)
                or re.search(r"--housekeeping\s+[^\s;|&]*[$`{*?\[]", text) is not None)
    return (bool({"open", "close"} & set(words))
            and bool(REASONS & set(option_values(words, "--housekeeping")))
            and "kimi" in (option_values(words, "--agent") or ["kimi"]))


def drop_old_receipts(directory):
    for path in directory.iterdir():
        if REQUEST.fullmatch(path.name) and path.lstat().st_mtime < time.time() - KEEP_SECONDS:
            path.unlink(missing_ok=True)


def reserve(root, command, cwd, native_session):
    if not names_day_marker(command):
        return
    if "--kimi-call" not in command:
        raise ValueError("Кими открывает и снимает отметку дня только с --kimi-call "
                         "(раздел «Служебная отметка в Кими» навыков day-open и day-close)")
    args = shlex.split(command)
    spellings = {shlex.join(args)}
    if len(args) > 2 and not set('$`"\\') & set(args[1]):
        spellings.add(f'{shlex.quote(args[0])} "{args[1]}" {shlex.join(args[2:])}')
    if len(args) not in (9, 10) or command.strip() not in spellings:
        raise ValueError("команду с --kimi-call запускайте отдельным вызовом Shell, без cd, && и переменных: "
                         "bash <путь к session-guard.sh> open --housekeeping day-close --agent kimi "
                         "--kimi-call <номер>")
    _, guard, action, _, reason, _, _, _, request, *_ = args
    guard_path = Path(guard)
    configured = os.environ.get("IWE_SCRIPTS")
    configured_guard = (Path(configured) / "session-guard.sh").resolve() if configured else None
    if (
        not guard_path.is_absolute()
        or guard_path.parts[-2:] != ("scripts", "session-guard.sh")
        or not (guard_path.resolve().is_relative_to(root) or guard_path.resolve() == configured_guard)
    ):
        raise ValueError("--kimi-call требует установленный сценарий session-guard.sh")
    expected_tail = ["--only-own-harness"] if action == "close" else []
    expected = ["bash", guard, action, "--housekeeping", reason, "--agent", "kimi", "--kimi-call", request]
    if args != expected + expected_tail or action not in {"open", "close"} or reason not in REASONS:
        raise ValueError("--kimi-call предназначен для открытия и снятия собственной отметки дня")
    if not isinstance(native_session, str) or not SESSION.fullmatch(native_session):
        raise ValueError("Кими не передал номер разговора в защитную проверку")
    path = receipt_path(root, request)
    drop_old_receipts(path.parent)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as stream:
        json.dump(
            {
                "action": action,
                "reason": reason,
                "cwd": os.path.realpath(cwd),
                "session": native_session,
                "expires": time.time() + TTL_SECONDS,
            },
            stream,
        )


def consume(root, request, action, reason):
    import fcntl

    path = receipt_path(root, request)
    fd = os.open(path, os.O_RDWR | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, "r+", encoding="utf-8") as stream:
        info = os.fstat(stream.fileno())
        if (
            not stat.S_ISREG(info.st_mode)
            or info.st_nlink != 1
            or info.st_uid != os.geteuid()
            or info.st_mode & 0o077
            or info.st_size > 2048
        ):
            raise ValueError("небезопасное подтверждение Кими")
        fcntl.flock(stream, fcntl.LOCK_EX | fcntl.LOCK_NB)
        receipt = json.load(stream)
        if (
            not SESSION.fullmatch(receipt.get("session", ""))
            or receipt.get("action") != action
            or receipt.get("reason") != reason
            or receipt.get("cwd") != os.path.realpath(".")
            or receipt["expires"] < time.time()
        ):
            raise ValueError("подтверждение устарело, уже использовано или выдано для другого вызова")
        stream.seek(0)
        stream.write("{}")
        stream.truncate()
        stream.flush()
        os.fsync(stream.fileno())
        return receipt["session"]


if __name__ == "__main__":
    try:
        print(consume(Path(sys.argv[1]), *sys.argv[2:]))
    except (OSError, ValueError) as exc:
        sys.exit(f"Подтверждение Кими: {exc}")
