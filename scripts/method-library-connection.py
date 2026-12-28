#!/usr/bin/env python3
"""Method library connection in the workspace .mcp.json and the person's decision about it.

WP-608 F38 (DRR "library by default in the template", 24.12.2026).

The template ships a second MCP server, ``method-library`` (the open method library,
https://open.aisystant.com/mcp, no sign-in). Whether it stays in a workspace is the
person's decision, kept in a small state file in the workspace (never in the template,
never in params.yaml):

    <workspace>/.claude/state/method-library.json
    {"version": 1, "decision": "not_asked|accepted|declined", "source": "...", "notice": 1,
     "changed": "..."}

Rules (DRR items 1, 2, 8):
  * ``method_library: false`` in params.yaml is an explicit decline.
  * The library removed from .mcp.json after "accepted" counts as a decline: it is never
    added back.
  * The library present in the person's own .mcp.json (under any server name with the
    library URL) counts as "accepted" (the person added it themselves or kept it).
  * First install (setup.sh writes .mcp.json from the template, no file before): a one-time
    notice, then "accepted" unless the person declined before. A re-run of setup over an
    existing file behaves like an update.
  * A corrupt state file is never read as consent: it counts as "not asked" without the
    automatic acceptances above; an existing .mcp.json without the library keeps it declined.
  * Update with no decision: interactive run asks (default yes); a non-interactive run does
    not add the library and prints how to add it.
  * When the library is in .mcp.json, the ``iwe-knowledge`` entry carries the header
    ``X-IWE-Method-Library: direct`` so the MIM gateway does not proxy the library a second
    time; without the library the header is removed. The header follows the .mcp.json
    entry, not whether the client really started the server (a refused approval or a
    disabled server still carries the header): `decline` removes both.

Commands:
  reconcile --workspace DIR --mode install|update|kept [--mcp FILE] [--from-template]
            [--interactive]
  observe   --workspace DIR [--mcp FILE]      record what the existing file says, change nothing
  accept    --workspace DIR [--mcp FILE]      connect the library and record "accepted"
  decline   --workspace DIR [--mcp FILE]      remove the library and record "declined"
  status    --workspace DIR                   print the stored decision

Exit codes: 0 ok, 1 the file could not be read or written (message on stdout), 2 usage.
"""

import argparse
import datetime
import json
import os
import re
import sys
import tempfile

SERVER_NAME = "method-library"
SERVER_URL = "https://open.aisystant.com/mcp"
SERVER_SPEC = {"type": "http", "url": SERVER_URL}
GATEWAY_NAME = "iwe-knowledge"
HEADER_NAME = "X-IWE-Method-Library"
HEADER_VALUE = "direct"
STATE_RELPATH = os.path.join(".claude", "state", "method-library.json")
STATE_VERSION = 1
NOTICE_VERSION = 1
DECISIONS = ("not_asked", "accepted", "declined")
# Tolerant to YAML spellings people write by hand: false/False/"false"/no/off, any indentation.
PARAMS_DECLINE_RE = re.compile(
    r"""^[ \t]*method_library[ \t]*:[ \t]*["']?(false|no|off)["']?[ \t]*(#.*)?$""",
    re.MULTILINE | re.IGNORECASE)


class ConfigError(Exception):
    """A file could not be read or written; the message is for the person."""


def helper_path():
    return os.path.abspath(__file__)


def manual_command(action, workspace):
    return 'python3 "{}" {} --workspace "{}"'.format(helper_path(), action, workspace)


def notice_lines(workspace):
    return [
        "  ℹ Библиотека методов (method-library → https://open.aisystant.com/mcp) — открытый сервер",
        "    без входа: помощник ищет в нём способ действия под ваше затруднение и читает карточку метода.",
        "    Куда уходят данные: текст поискового запроса (суть затруднения, без имён) — на сервер",
        "    библиотеки и поставщику смыслового поиска (OpenAI); сервер видит сетевой адрес компьютера и время.",
        "    Отказаться: " + manual_command("decline", workspace),
        "    (или method_library: false в params.yaml — обновление уберёт подключение).",
    ]


def print_lines(lines):
    for line in lines:
        print(line)


# --- state -----------------------------------------------------------------------------

def state_path(workspace):
    return os.path.join(workspace, STATE_RELPATH)


def read_state(workspace):
    path = state_path(workspace)
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        return {"version": STATE_VERSION, "decision": "not_asked"}
    except (OSError, ValueError) as exc:
        # An unreadable decision may hide a decline: it is "not asked", but marked corrupt so
        # nothing below turns it into consent without asking the person.
        print("  ⚠ {}: не удалось прочитать решение о библиотеке методов ({}); без вашего ответа не подключаю".format(
            path, exc))
        return {"version": STATE_VERSION, "decision": "not_asked", "corrupt": True}
    if not isinstance(data, dict) or data.get("decision") not in DECISIONS:
        print("  ⚠ {}: неизвестное значение решения; без вашего ответа не подключаю".format(path))
        return {"version": STATE_VERSION, "decision": "not_asked", "corrupt": True}
    return data


def write_state(workspace, decision, source, notice=None):
    path = state_path(workspace)
    data = {
        "version": STATE_VERSION,
        "decision": decision,
        "source": source,
        "changed": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    if notice:
        data["notice"] = notice
    os.makedirs(os.path.dirname(path), exist_ok=True)
    atomic_write(path, json.dumps(data, indent=2, ensure_ascii=False) + "\n")


def params_declines(workspace):
    path = os.path.join(workspace, "params.yaml")
    try:
        with open(path, encoding="utf-8") as f:
            return bool(PARAMS_DECLINE_RE.search(f.read()))
    except FileNotFoundError:
        return False
    except OSError as exc:
        print("  ⚠ {}: не удалось прочитать ({})".format(path, exc))
        return False


# --- .mcp.json -------------------------------------------------------------------------

def atomic_write(path, text):
    """Write text next to path and move it over, keeping the existing file mode."""
    mode = None
    if os.path.exists(path):
        mode = os.stat(path).st_mode & 0o7777
    fd, tmp = tempfile.mkstemp(prefix=os.path.basename(path) + ".", dir=os.path.dirname(path) or ".")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        if mode is not None:
            os.chmod(tmp, mode)
        os.replace(tmp, path)
    except OSError:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


def read_mcp(path):
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        return None
    except (OSError, ValueError) as exc:
        raise ConfigError("{}: не удалось разобрать файл ({})".format(path, exc))
    if not isinstance(data, dict):
        raise ConfigError("{}: ожидался объект JSON".format(path))
    servers = data.setdefault("mcpServers", {})
    if not isinstance(servers, dict):
        raise ConfigError("{}: mcpServers — не объект".format(path))
    return data


def write_mcp(path, data):
    if os.path.islink(path):
        raise ConfigError(
            "{} — ярлык; правлю не его, а исходный файл вручную: сервер {} {}".format(
                path, SERVER_NAME, json.dumps(SERVER_SPEC)))
    atomic_write(path, json.dumps(data, indent=2, ensure_ascii=False) + "\n")


def library_entries(servers):
    """Names of entries that connect the library: ours, or any other name with its URL."""
    def is_library(name, cfg):
        url = cfg.get("url", "") if isinstance(cfg, dict) else ""
        return name == SERVER_NAME or (isinstance(url, str) and url.rstrip("/") == SERVER_URL)
    return [name for name, cfg in servers.items() if is_library(name, cfg)]


def enforce(data, want):
    """Make .mcp.json match the decision. Returns True when data changed."""
    servers = data["mcpServers"]
    changed = False
    present = library_entries(servers)
    if want and not present:
        servers[SERVER_NAME] = dict(SERVER_SPEC)
        changed = True
    if not want:
        for name in present:
            del servers[name]
            changed = True
    gateway = servers.get(GATEWAY_NAME)
    if isinstance(gateway, dict):
        headers = gateway.get("headers")
        if want:
            if not isinstance(headers, dict):
                headers = {}
                gateway["headers"] = headers
            if headers.get(HEADER_NAME) != HEADER_VALUE:
                headers[HEADER_NAME] = HEADER_VALUE
                changed = True
        elif isinstance(headers, dict) and HEADER_NAME in headers:
            del headers[HEADER_NAME]
            if not headers:
                del gateway["headers"]
            changed = True
    return changed


# --- decision --------------------------------------------------------------------------

def observe(workspace, state, data):
    """What the person's existing file says about the decision. Returns (decision, source)."""
    decision = state.get("decision", "not_asked")
    if params_declines(workspace):
        return "declined", "params"
    if data is None:
        return decision, state.get("source", "")
    present = bool(library_entries(data["mcpServers"]))
    if state.get("corrupt"):
        # Never consent by default; a file without the library keeps the (likely) decline.
        return ("not_asked", "corrupt-state") if present else ("declined", "corrupt-state")
    if decision == "accepted" and not present:
        return "declined", "removed-from-mcp-json"
    if decision in ("not_asked", "declined") and present:
        return "accepted", "found-in-mcp-json"
    return decision, state.get("source", "")


def ask(workspace):
    print_lines(notice_lines(workspace))
    try:
        answer = input("  Подключить библиотеку методов? [Д/н] ").strip().lower()
    except EOFError:
        return None
    if answer in ("", "д", "да", "y", "yes"):
        return True
    if answer in ("н", "нет", "n", "no"):
        return False
    return None


def reconcile(args):
    workspace = os.path.abspath(args.workspace)
    mcp_path = args.mcp or os.path.join(workspace, ".mcp.json")
    state = read_state(workspace)
    data = read_mcp(mcp_path)
    if data is None:
        print("  ○ {} нет — решение о библиотеке методов не применено".format(mcp_path))
        return 0
    notice = state.get("notice")

    if args.from_template:
        # The template put the library there, not the person: only the stored decision counts.
        if params_declines(workspace):
            decision, source = "declined", "params"
        else:
            decision, source = state.get("decision", "not_asked"), state.get("source", "")
    else:
        decision, source = observe(workspace, state, data)
        if decision == "accepted" and source == "found-in-mcp-json" and not notice:
            print("  ✓ Библиотека методов уже в .mcp.json — записано как ваше решение «подключена»")
            print_lines(notice_lines(workspace))
            notice = NOTICE_VERSION

    if decision == "not_asked":
        if args.mode == "install" and not state.get("corrupt"):
            print_lines(notice_lines(workspace))
            decision, source, notice = "accepted", "install-notice", NOTICE_VERSION
        elif args.interactive:
            answer = ask(workspace)
            notice = NOTICE_VERSION
            if answer is True:
                decision, source = "accepted", "question"
            elif answer is False:
                decision, source = "declined", "question"
        if decision == "not_asked":
            present = bool(library_entries(data["mcpServers"]))
            if present and not args.from_template:
                print("  ○ Библиотека методов в .mcp.json, решение не записано. Отказаться:")
                print("    " + manual_command("decline", workspace))
            else:
                print("  ○ Библиотека методов не подключена (решения ещё нет). Подключить:")
                print("    " + manual_command("accept", workspace))

    if decision != state.get("decision"):
        if source == "removed-from-mcp-json":
            print("  ○ Библиотеку методов убрали из .mcp.json — записано как отказ, обратно не добавляю")
        elif source == "params":
            print("  ○ method_library: false в params.yaml — библиотека методов не подключается")

    # not_asked leaves the person's own file as it is; only a file from the template loses
    # the library until the person answers.
    if decision == "not_asked" and not args.from_template:
        want = bool(library_entries(data["mcpServers"]))
    else:
        want = decision == "accepted"
    if (decision != state.get("decision") or source != state.get("source", "")
            or notice != state.get("notice")) and not (decision == "not_asked" and not notice):
        # The decision is recorded before the file: a failed write keeps it (and is reported).
        write_state(workspace, decision, source or args.mode, notice)
    if enforce(data, want):
        write_mcp(mcp_path, data)
        if want:
            print("  ✓ .mcp.json: библиотека методов подключена, шлюзу передан заголовок {}: {}".format(
                HEADER_NAME, HEADER_VALUE))
        elif decision == "declined":
            print("  ✓ .mcp.json: подключение библиотеки методов убрано по вашему решению")
        else:
            print("  ○ .mcp.json: библиотека методов из шаблона не добавлена — решения ещё нет")
    return 0


def observe_cmd(args):
    workspace = os.path.abspath(args.workspace)
    state = read_state(workspace)
    data = read_mcp(args.mcp or os.path.join(workspace, ".mcp.json"))
    decision, source = observe(workspace, state, data)
    if decision != state.get("decision"):
        write_state(workspace, decision, source)
    return 0


def set_decision(args, want):
    workspace = os.path.abspath(args.workspace)
    mcp_path = args.mcp or os.path.join(workspace, ".mcp.json")
    # The decision is recorded first: a symlinked or unwritable .mcp.json must not lose it.
    write_state(workspace, "accepted" if want else "declined", "manual-command", NOTICE_VERSION)
    try:
        data = read_mcp(mcp_path)
        if data is not None and enforce(data, want):
            write_mcp(mcp_path, data)
    except (ConfigError, OSError) as exc:
        print("✓ Решение «{}» записано в {}.".format("подключена" if want else "отказ", state_path(workspace)))
        print("✗ Но .mcp.json не изменён: {}".format(exc))
        return 1
    if want:
        print("✓ Библиотека методов подключена. Перезапустите ИИ-клиент, чтобы он увидел сервер.")
        if params_declines(workspace):
            print("  ⚠ В params.yaml стоит method_library: false — уберите строку, иначе обновление отключит библиотеку.")
    else:
        print("✓ Библиотека методов отключена; обновление её не вернёт.")
    if data is None:
        print("  ○ {} нет — записано только решение".format(mcp_path))
    return 0


def status_cmd(args):
    state = read_state(os.path.abspath(args.workspace))
    print(state.get("decision", "not_asked"))
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = parser.add_subparsers(dest="command", required=True)
    for name in ("reconcile", "observe", "accept", "decline", "status"):
        p = sub.add_parser(name)
        p.add_argument("--workspace", required=True)
        if name != "status":
            p.add_argument("--mcp", help="path to .mcp.json (default: <workspace>/.mcp.json)")
        if name == "reconcile":
            p.add_argument("--mode", choices=("install", "update", "kept"), required=True)
            p.add_argument("--from-template", action="store_true",
                           help="the file was just written from the template")
            p.add_argument("--interactive", action="store_true")
    args = parser.parse_args(argv)
    handlers = {
        "reconcile": reconcile,
        "observe": observe_cmd,
        "accept": lambda a: set_decision(a, True),
        "decline": lambda a: set_decision(a, False),
        "status": status_cmd,
    }
    try:
        return handlers[args.command](args)
    except ConfigError as exc:
        print("  ✗ " + str(exc))
        return 1
    except OSError as exc:
        print("  ✗ библиотека методов: не удалось записать файл ({})".format(exc))
        return 1


if __name__ == "__main__":
    sys.exit(main())
