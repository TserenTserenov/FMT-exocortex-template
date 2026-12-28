#!/usr/bin/env python3
"""Kimi adapter for the template's Claude Code guards (WP-592 F6).

One file for both Kimi programs: the terminal Kimi CLI (tools Shell, ReadFile, WriteFile,
StrReplaceFile, Grep) and the Kimi Code extension (Bash, Read, Write, Edit, Grep). Both send
{hook_event_name, session_id, cwd, tool_name, tool_input} and name the file "path", often relative
to cwd, while the guards read an absolute "file_path". setup/install-kimi-guards.py puts one
PreToolUse hook with no matcher into the user's Kimi config; this file picks the guards by tool, so
a template update changes the guard set without touching that config.

Kimi blocks only on exit code 2 (or a JSON deny). A timeout, a spawn failure, a crash or any other
exit code ALLOWS the call (kimi-cli 1.43.0 hooks/runner.py, Kimi Code 0.9.0 runHook). So:
  - this process only supervises: the work runs in a child that is killed after SUPERVISOR_LIMIT
    seconds, below the hook timeout, and every outcome except a clean allow is exit 2;
  - an allow is exit 0 plus the token of IWE_ADAPTER_DONE on stdout, which only the supervisor
    prints; the hook command denies an exit 0 without it (an empty or truncated file).
What stays open, by design of Kimi: a hook that Kimi itself fails to start, or that outlives the
timeout set in the config, allows the call; a file can change between the check and the write.

A shell command is refused when it spells a Kimi config path; a glob or a variable that reaches the
file is not seen.

Scope: the guards run when the session folder, a tool path or the text of a shell command is inside
this workspace (the folder holding this .codex/). A session started elsewhere is not checked, and a
command there that reaches the workspace through variables or "cd" is not seen. Writing the user's
Kimi config files is refused regardless of scope: they decide whether any guard runs.

It lives in .codex/hooks/ on purpose: setup and update already deliver that folder to the workspace,
the sibling guard_adapter.py already refuses agent edits there, and its guard runner is reused.

Not wired: destructive-mcp-guard.sh and secret-mcp-dump-guard.sh (the terminal Kimi names an MCP
tool without the server prefix, so it cannot be told from a built-in one), sql-pii-guard.sh (it
checks after the write).
"""
import json
import os
import shlex
import signal
import subprocess
import sys
import time
from pathlib import Path

DONE_TOKEN = "IWE_ADAPTER_DONE"
ALLOW = "iwe-kimi-allow"  # the worker's verdict, read by the supervisor only
# Tests shorten it; the environment can never make it longer than the hook timeout allows.
SUPERVISOR_LIMIT = min(float(os.environ.get("IWE_KIMI_SUPERVISOR_LIMIT") or 55), 55)
DEADLINE = 50  # seconds for all guards of one call

TOOLS = {
    "Shell": "Bash", "Bash": "Bash",
    "ReadFile": "Read", "ReadMediaFile": "Read", "Read": "Read",
    "Grep": "Grep",
    "WriteFile": "Write", "Write": "Write",
    "StrReplaceFile": "Edit", "Edit": "Edit",
}
# As in .claude/settings.json: each guard sees exactly the Claude tools it sees under Claude Code.
GUARDS = {
    "Bash": ("destructive-guard.sh", "secret-leak-block.sh", "session-open-gate.sh", "dry-run-gate.sh"),
    "Write": ("extensions-gate.sh", "pack-creator-spf-guard.sh", "dry-run-gate.sh"),
    "Edit": ("extensions-gate.sh", "pack-creator-spf-guard.sh", "dry-run-gate.sh", "secret-file-read-block.sh"),
    "Read": ("secret-file-read-block.sh",),
    "Grep": ("secret-file-read-block.sh",),
}
WRITE_FIELDS = ("content", "edit", "edits", "new_string", "patch")


class Deny(Exception):
    """The call is refused; the text is shown to the agent."""


def inside(path, root):
    """True when path (links resolved, letter case ignored as on macOS) is root or below it."""
    spelled = os.path.realpath(path).casefold()
    base = os.path.realpath(root).casefold()
    return spelled == base or spelled.startswith(base.rstrip("/") + "/")


def absolute(path, cwd):
    """The file Kimi will open: only "~" and "~/..." mean the home folder, "~name" is a plain name."""
    if path == "~" or path.startswith("~/"):
        path = str(Path.home()) + path[1:]
    return os.path.normpath(os.path.join(cwd, path))


def kimi_config_files():
    homes = [Path.home() / ".kimi", Path.home() / ".kimi-code"]
    homes += [Path(os.environ[name]) for name in ("KIMI_SHARE_DIR", "KIMI_CODE_HOME") if os.environ.get(name)]
    return {os.path.realpath(home / "config.toml").casefold() for home in homes}


def command_names_kimi_config(command):
    """A shell command naming a Kimi config would show the user's keys or switch the guards off."""
    folded = command.casefold()
    home = str(Path.home()).casefold()
    for config in kimi_config_files() | {f"{home}/.kimi/config.toml", f"{home}/.kimi-code/config.toml"}:
        tail = config[len(home):] if config.startswith(home + "/") else None
        if config in folded or (tail and any(prefix + tail in folded for prefix in ("~", "$home", "${home}"))):
            return True
    return False


def command_names_root(command, root):
    spellings = {str(root)}
    home = str(Path.home())
    if str(root).startswith(home + "/"):
        spellings |= {"~" + str(root)[len(home):], "$HOME" + str(root)[len(home):]}
    return any(spelled in command for spelled in spellings)


def command_names_receipts(command, cwd, receipts):
    """Check literal paths, including paths relative to a directory named by cd."""
    if not command:
        return False
    if inside(cwd, receipts):
        return True
    lexer = shlex.shlex(command, posix=True, punctuation_chars=True)
    lexer.whitespace_split = True
    lexer.commenters = ""
    try:
        words = list(lexer)
    except ValueError:
        return receipts.name in command.casefold()

    folders = {cwd}
    previous = ""
    for word in words:
        _, _, option_value = word.partition("=")
        for value in filter(None, (word, option_value)):
            for home in ("$HOME/", "${HOME}/"):
                if value.startswith(home):
                    value = "~/" + value[len(home):]
                    break
            candidates = {absolute(value, folder) for folder in folders}
            if any(inside(path, receipts) for path in candidates):
                return True
            if previous == "cd":
                folders.update(path for path in candidates if os.path.isdir(path))
        previous = word
    return False


def read_envelope(raw):
    try:
        data = json.loads(raw)
    except ValueError as exc:
        raise Deny(f"вход проверки не читается как JSON: {exc}")
    if not isinstance(data, dict):
        raise Deny("вход проверки не объект JSON")
    name, tool_input, cwd = data.get("tool_name"), data.get("tool_input"), data.get("cwd")
    if not isinstance(name, str) or not isinstance(tool_input, dict) or not isinstance(cwd, str) or not os.path.isabs(cwd):
        raise Deny("во входе проверки нет tool_name, tool_input или абсолютного cwd")
    return data, name, tool_input, cwd


def text_field(tool_input, key, tool):
    value = tool_input.get(key)
    if not isinstance(value, str):
        raise Deny(f"у инструмента {tool} нет текстового поля {key}")
    return value


def edit_list(tool, tool_input):
    """[(old, new, replace_all)] read only from the fields this tool itself uses."""
    flat = ("old_string", "new_string", "replace_all")
    if tool == "StrReplaceFile":
        edits = tool_input.get("edit")
        edits = [edits] if isinstance(edits, dict) else edits
        keys = ("old", "new", "replace_all")
        foreign = any(key in tool_input for key in flat)
    else:  # the extension's Edit
        edits = [tool_input]
        keys = flat
        foreign = any(key in tool_input for key in ("edit", "edits", "old", "new"))
    if foreign or not isinstance(edits, list) or not edits or not all(isinstance(edit, dict) for edit in edits):
        raise Deny(f"правку инструмента {tool} не прочитать однозначно")
    result = []
    for edit in edits:
        old, new, replace_all = edit.get(keys[0]), edit.get(keys[1]), edit.get(keys[2], False)
        # Kimi would read the string "false" as False; anything but a real boolean is refused.
        if not isinstance(old, str) or not isinstance(new, str) or not old or not isinstance(replace_all, bool):
            raise Deny(f"правку инструмента {tool} не прочитать однозначно")
        result.append((old, new, replace_all))
    return result


def edited_text(codex, path, tool_input, tool):
    """The file before and after the edit, applied in order as Kimi applies it."""
    edits = edit_list(tool, tool_input)
    before = codex.read_current(path)
    if before is None:
        raise Deny(f"правка несуществующего файла {path}")
    after = before
    for old, new, replace_all in edits:
        if old not in after:
            raise Deny(f"заменяемый текст не найден в {path} точно — результат правки не проверить")
        after = after.replace(old, new) if replace_all else after.replace(old, new, 1)
    return before, after


def claude_input(codex, claude_tool, tool, tool_input, cwd):
    """(Claude tool name, Claude tool_input) the guards of that tool understand."""
    if claude_tool == "Bash":
        return "Bash", dict(tool_input, command=text_field(tool_input, "command", tool))
    if claude_tool == "Grep":
        path = absolute(tool_input.get("path") or ".", cwd)
        return "Grep", dict(tool_input, path=path)
    path = absolute(text_field(tool_input, "path", tool), cwd)
    if claude_tool == "Read":
        return "Read", {"file_path": path}
    if claude_tool == "Write":
        content = text_field(tool_input, "content", tool)
        mode = tool_input.get("mode") or "overwrite"
        if mode not in ("overwrite", "append"):
            raise Deny(f"неизвестный режим записи {mode!r}")
        before = codex.read_current(path) if mode == "append" else None
        if before:
            return "Edit", {"file_path": path, "old_string": before, "new_string": before + content}
        return "Write", {"file_path": path, "content": content}
    before, after = edited_text(codex, path, tool_input, tool)
    name, fields = codex.file_call(path, before, after)
    return name, fields


def command_folder(tool, tool_input, cwd):
    """The folder a shell command runs in. Only the extension's Bash has its own cwd, taken as written
    (no "~" expansion); the terminal Shell has no such parameter and ignores it."""
    folder = tool_input.get("cwd") if tool == "Bash" else None
    if folder is None or folder == "":
        return cwd
    if not isinstance(folder, str):
        raise Deny("у команды поле cwd не строка")
    return os.path.normpath(os.path.join(cwd, folder))


def protected(codex, path):
    """True for a Kimi config or a file that decides which guards of the workspace run."""
    if os.path.realpath(path).casefold() in kimi_config_files():
        return True
    return any(codex.is_guard_file(spelled.casefold()) for spelled in {path, os.path.realpath(path)})


def evaluate(raw, root):
    """Raise Deny, or return when every guard that applies allows the call."""
    data, tool, tool_input, cwd = read_envelope(raw)
    claude_tool = TOOLS.get(tool)
    command = str(tool_input.get("command", "")) if claude_tool == "Bash" else ""
    run_in = command_folder(tool, tool_input, cwd)
    paths = [absolute(tool_input[key], cwd) for key in ("path", "file_path") if isinstance(tool_input.get(key), str)]
    # Regardless of scope: the configs decide whether any guard runs and hold the user's keys.
    writes_unknown = claude_tool is None and any(key in tool_input for key in WRITE_FIELDS)
    if (claude_tool in ("Write", "Edit") or writes_unknown) and any(
            os.path.realpath(path).casefold() in kimi_config_files() for path in paths):
        raise Deny("настройки Kimi с подключением защитных проверок меняет человек или установщик, не агент")
    if run_in != cwd and any(inside(run_in, os.path.dirname(config)) for config in kimi_config_files()):
        raise Deny("команды из папки настроек Kimi не выполняются")
    if command_names_kimi_config(command):
        raise Deny("команда называет файл настроек Kimi (в нём ваши ключи и подключение проверок) — выполните её сами")
    applies = (inside(cwd, root) or inside(run_in, root)
               or any(inside(path, root) for path in paths)
               or command_names_root(command, root))
    if not applies:
        return
    receipts = root / ".iwe-runtime" / "kimi-housekeeping"
    if command_names_receipts(command, run_in, receipts) or any(inside(path, receipts) for path in paths):
        raise Deny("подтверждения отметок дня обрабатывает защитная проверка Кими")
    if claude_tool is None and not writes_unknown:
        return

    import guard_adapter as codex  # the sibling file; any failure to load it is a deny

    signal.signal(signal.SIGTERM, codex.stop_on_signal)  # a stopped worker stops its guard too
    if claude_tool is None:
        # A tool we do not know (an MCP writer names remote paths): only protected files are refused.
        if any(protected(codex, path) for path in paths):
            raise Deny(f"инструмент {tool} пишет в защищённый файл")
        return
    if claude_tool == "Bash" and inside(run_in, root):
        # The guards judge paths as written: from these folders a bare file name reaches a guard file.
        held = any(inside(run_in, root / folder) for folder in (".claude/hooks", ".claude/bin", ".codex/hooks"))
        if held or any(os.path.realpath(run_in) == os.path.realpath(root / folder) for folder in (".claude", ".codex")):
            raise Deny("команды из папок защитных проверок (.claude, .codex и их hooks, bin) не выполняются")

    claude_tool, fields = claude_input(codex, claude_tool, tool, tool_input, cwd)
    if claude_tool in ("Write", "Edit"):
        codex.refuse_guard_file(fields["file_path"])
    call = {"hook_event_name": "PreToolUse", "session_id": str(data.get("session_id") or ""),
            "cwd": run_in, "tool_name": claude_tool, "tool_input": fields}
    deadline = time.monotonic() + DEADLINE
    for guard in GUARDS[claude_tool]:
        script = root / ".claude" / "hooks" / guard
        if not script.is_file():
            raise Deny(f"нет защитной проверки {script}; обновите установку")
        reason = codex.guard_verdict(script, call, "kimi", deadline)
        if reason is not None:
            if "одтверд" in reason:  # an "ask" answer: Kimi has no way to give that confirmation
                reason += " (В Kimi это подтверждение дать нельзя: выполните команду сами или без записи через «>».)"
            raise Deny(reason)

    # Quotes and backslashes may cut the option; other commands must not depend on the sibling file.
    if claude_tool == "Bash" and "--housekeeping" in command.translate(str.maketrans("", "", "'\"\\")):
        import kimi_housekeeping

        kimi_housekeeping.reserve(root, fields["command"], run_in, data.get("session_id"))


def worker():
    """The child process: verdict ALLOW on stdout with exit 0, or a reason on stderr with exit 2."""
    here = Path(__file__).resolve()
    sys.path.insert(0, str(here.parent))
    try:
        evaluate(sys.stdin.read(), here.parents[2])
    except Exception as exc:  # Kimi would read a traceback (exit 1) as an allow
        print(f"IWE: {exc}", file=sys.stderr)
        return 2
    print(ALLOW)
    return 0


def supervise():
    raw = sys.stdin.buffer.read()
    child = subprocess.Popen([sys.executable, "-I", str(Path(__file__).resolve()), "--worker"],
                             stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                             start_new_session=True)
    try:
        out, err = child.communicate(raw, timeout=SUPERVISOR_LIMIT)
    except subprocess.TimeoutExpired:
        # SIGTERM lets the worker stop the guard it runs (a session of its own), SIGKILL ends it.
        for sig, wait in ((signal.SIGTERM, 3), (signal.SIGKILL, 1)):
            try:
                os.killpg(child.pid, sig)
                child.wait(timeout=wait)
                break
            except ProcessLookupError:
                break
            except subprocess.TimeoutExpired:
                continue
        print("IWE: защитная проверка не уложилась во время, действие запрещено", file=sys.stderr)
        return 2
    if child.returncode == 0 and out.decode("utf-8", "replace").strip() == ALLOW:
        token = os.environ.get(DONE_TOKEN)
        if token:
            print(token)
        return 0
    reason = err.decode("utf-8", "replace").strip()
    print(reason or f"IWE: защитная проверка не отработала (код {child.returncode})", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(worker() if "--worker" in sys.argv[1:] else supervise())
