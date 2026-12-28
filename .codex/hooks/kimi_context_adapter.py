#!/usr/bin/env python3
"""Kimi Code entry point for the hooks that add context or keep a record (WP-592 F6).

Kimi reads hooks only from the user's own config. Until 0.44 that config named every program, so a
program added by an update never ran until the person connected Kimi again. Now the config holds one
entry per event, setup/install-kimi-guards.py writes it once, and PROGRAMS below says what the event
runs: an update of the workspace is enough to change it.

The person agrees to an event, not to a program (pilot's decision 28.12.2026). So this file may run
only the template's own programs of this workspace, each added program gets a line in the release
notes, and an event that is not connected yet still needs the person's command.

    python3 -I kimi_context_adapter.py EVENT  < hook input

Prints one JSON object with the joined additionalContext of the programs, or nothing. It always exits
0: Kimi Code blocks the prompt on exit 2. A program that fails, hangs or prints something else loses
its own output only. The guard of tool calls is a separate file, kimi_guard_adapter.py: it must refuse
when in doubt, this one must never stop a conversation.

Terminal Kimi is not connected here. It does not pass hook output to the model, and peer sessions run
on it: their prompts are written by another agent, so pilot-witness-recorder.sh would keep an agent's
words as the person's consent.
"""
import json
import os
import signal
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HOOKS = ROOT / ".claude" / "hooks"
# Below the timeout in the user's config (CONTEXT_TIMEOUT of the installer).
PROGRAM_LIMIT = 20

PROGRAMS = {
    "SessionStart": ("memory-index-for-agent.sh",),
    "UserPromptSubmit": ("pilot-witness-recorder.sh", "inject-communication-style.sh"),
}


def applies(event, payload):
    """A resumed conversation already holds the memory index, a second copy would repeat it."""
    return event != "SessionStart" or payload.get("source") == "startup"


def with_plain_prompt(payload):
    """The input as the programs expect it: Kimi Code 0.11 sends the prompt as a list of parts, not as text."""
    prompt = payload.get("prompt")
    if not isinstance(prompt, list):
        return payload
    texts = [part.get("text", "") for part in prompt if isinstance(part, dict) and part.get("type") == "text"]
    return dict(payload, prompt="\n".join(texts))


def program_env():
    """Every program works on this workspace, wherever it lies.

    IWE_STYLE_NO_PACK_CODE: these programs run outside Kimi's sandbox, a subscribed pack's code does not.
    """
    return dict(os.environ, IWE_ROOT=str(ROOT), CLAUDE_PROJECT_DIR=str(ROOT), IWE_STYLE_NO_PACK_CODE="1")


def warn(name, problem):
    print(f"IWE: {name}: {problem}", file=sys.stderr)


def run(name, raw):
    """The stdout of one program, or b"" when it did not succeed."""
    script = HOOKS / name
    if not script.is_file():
        warn(name, "программы нет в рабочей папке")
        return b""
    process = subprocess.Popen(["bash", str(script)], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                               stderr=subprocess.DEVNULL, env=program_env(), start_new_session=True)
    try:
        out, _ = process.communicate(raw, timeout=PROGRAM_LIMIT)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)  # the children hold the pipe open, too
        process.communicate()
        warn(name, f"не уложилась в {PROGRAM_LIMIT} с")
        return b""
    if process.returncode != 0:
        warn(name, f"код {process.returncode}")
        return b""
    return out


def context_of(name, out, event):
    """The additionalContext a program printed for event; "" when there is none."""
    if not out.strip():
        return ""
    try:
        text = json.loads(out)["hookSpecificOutput"]
        return text["additionalContext"] if text["hookEventName"] == event else ""
    except KeyError:
        return ""  # an empty object: nothing to add this time
    except (ValueError, TypeError) as exc:
        warn(name, f"непонятный вывод ({type(exc).__name__})")
        return ""


def main(argv):
    event = argv[0] if argv else ""
    programs = PROGRAMS.get(event, ())
    payload = json.loads(sys.stdin.buffer.read())
    if not programs or not applies(event, payload):
        return
    raw = json.dumps(with_plain_prompt(payload)).encode()
    with ThreadPoolExecutor(len(programs)) as pool:
        outputs = list(pool.map(lambda name: run(name, raw), programs))
    parts = [context_of(name, out, event) for name, out in zip(programs, outputs)]
    joined = "\n\n".join(part for part in parts if part)
    if joined:
        print(json.dumps({"hookSpecificOutput": {"hookEventName": event, "additionalContext": joined}}))


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except Exception as exc:  # any failure here must leave the conversation alone
        warn("kimi_context_adapter.py", f"{type(exc).__name__}: {exc}")
    sys.exit(0)
