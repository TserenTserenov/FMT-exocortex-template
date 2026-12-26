#!/usr/bin/env python3
# SNAPSHOT — synced manually via script-promote.sh from FMT-exocortex-template/scripts/. Do not edit here directly.
"""One text answer from the Claude Code CLI on the user's own subscription (issue #1478).

Second way to reach a model for day-open-llm-fill.py, used only when no model gateway is
configured and params.yaml says `day_open_subscription: true`. The CLI runs with no tools,
no settings, no MCP servers and an empty working directory, so it can only return text.
# see DP.SC.001

Check the login without building a plan:
  python3 claude_cli.py --check --cli /path/to/claude [--model sonnet]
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
from typing import NamedTuple

DEFAULT_MODEL = "sonnet"
CALL_TIMEOUT_S = 120
CHECK_TIMEOUT_S = 60
REASON_LIMIT = 300
SYSTEM_PROMPT = (
    "Ты заполняешь один раздел плана дня. Верни только готовый текст раздела: "
    "без пояснений, без вопросов и без обрамления в блок кода."
)
# A gateway, an API key or a cloud provider in the environment would silently replace the subscription.
# CLAUDECODE marks a parent Claude Code session, and a nested CLI may refuse to start.
DROPPED_ENV = (
    "ANTHROPIC_BASE_URL",
    "ANTHROPIC_API_KEY",
    "ANTHROPIC_AUTH_TOKEN",
    "ANTHROPIC_CUSTOM_HEADERS",
    "CLAUDE_CODE_USE_BEDROCK",
    "CLAUDE_CODE_USE_VERTEX",
    "CLAUDE_CODE_USE_FOUNDRY",
    "CLAUDECODE",
)
TOKEN_ENV = "CLAUDE_CODE_OAUTH_TOKEN"
TOKEN_LINE = re.compile(rf"^(?:export[ \t]+)?{TOKEN_ENV}=[ \t]*(\S*)", re.MULTILINE)


class ClaudeCli(NamedTuple):
    """Stands where a gateway URL would: which program to run and with which model."""

    path: str
    model: str = DEFAULT_MODEL


class ClaudeCliError(RuntimeError):
    """The CLI gave no usable answer; the text says why and never contains the token."""


def _read_secret(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""
    except (OSError, UnicodeDecodeError) as exc:
        print(f"[WARN] cannot read {path}: {type(exc).__name__}", file=sys.stderr)
        return ""


def subscription_token(home: Path) -> str:
    """Same files and order as roles/extractor/scripts/extractor.sh; empty = the CLI's own login."""
    raw = "".join(_read_secret(home / ".secrets" / "claude_code_oauth_token").split())
    if raw:
        return raw
    found = TOKEN_LINE.findall(_read_secret(home / ".secrets" / "claude-subscription"))
    return found[-1].replace('"', "").replace("'", "") if found else ""


def child_env() -> dict[str, str]:
    env = {key: value for key, value in os.environ.items() if key not in DROPPED_ENV}
    if not env.get(TOKEN_ENV):
        token = subscription_token(Path.home())
        if token:
            env[TOKEN_ENV] = token
        else:
            env.pop(TOKEN_ENV, None)
    return env


def _reason(text: str, env: dict[str, str]) -> str:
    """CLI output fit for a log and a Telegram message: without the token, cut short."""
    token = env.get(TOKEN_ENV)
    if token:
        text = text.replace(token, "***")
    return text[:REASON_LIMIT]


def ask(prompt: str, cli: ClaudeCli, timeout_s: int = CALL_TIMEOUT_S) -> str:
    command = [
        cli.path, "-p",
        "--model", cli.model,
        "--output-format", "json",
        "--no-session-persistence",
        "--tools", "",
        "--strict-mcp-config",
        "--setting-sources", "",
        "--disable-slash-commands",
        "--system-prompt", SYSTEM_PROMPT,
    ]
    env = child_env()
    with tempfile.TemporaryDirectory(prefix="iwe-day-open-") as empty_dir:
        try:
            run = subprocess.run(
                command, input=prompt, capture_output=True, text=True, encoding="utf-8",
                errors="replace", timeout=timeout_s, cwd=empty_dir, env=env, check=False,
            )
        except subprocess.TimeoutExpired as exc:
            raise ClaudeCliError(f"claude не ответил за {timeout_s} с") from exc
        except OSError as exc:
            raise ClaudeCliError(f"claude не запустился: {exc.strerror or type(exc).__name__}") from exc

    try:
        answer = json.loads(run.stdout)
    except json.JSONDecodeError:
        answer = None
    if not isinstance(answer, dict):
        detail = (run.stderr.strip() or run.stdout.strip() or "пустой вывод")
        raise ClaudeCliError(f"claude завершился с кодом {run.returncode} без ответа: {_reason(detail, env)}")
    text = answer.get("result")
    text = text if isinstance(text, str) else ""
    if run.returncode != 0 or answer.get("is_error"):
        detail = text.strip() or str(answer.get("subtype") or "причина не названа")
        raise ClaudeCliError(f"claude вернул ошибку (код {run.returncode}): {_reason(detail, env)}")
    if not text.strip():
        raise ClaudeCliError("claude вернул пустой ответ")
    return text


def main() -> int:
    parser = argparse.ArgumentParser(description="Check that the Claude subscription answers")
    parser.add_argument("--check", action="store_true", required=True)
    parser.add_argument("--cli", required=True)
    parser.add_argument("--model", default=DEFAULT_MODEL)
    args = parser.parse_args()
    try:
        ask("Ответь одним словом: да", ClaudeCli(args.cli, args.model), CHECK_TIMEOUT_S)
    except ClaudeCliError as exc:
        print(exc, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
