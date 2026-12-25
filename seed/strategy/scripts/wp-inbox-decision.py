#!/usr/bin/env python3
"""wp-inbox-decision.py -- identity of a WP mailbox entry and the decision recorded on it.

WP-561 F94 part 1 (peer session Claude + Codex, 28.11.2026; Codex review of the same day).
At close time the quick-close step scripts/processes/handlers/wp-inbox-accounting.sh
reports, for every «новое» entry of inbox/WP-N/INBOX.md on the server, whether the
closing session decided on that very entry. A decision is the ordinary `wp-inbox.sh mark`
of the entry in the session's working copy, whose service line carries the session id and
the identity hash of the entry as it is on the server. This file is the one place that
knows the entry format, the hash and the decision line; the close step calls `scan`.

Mailbox parse (every command): an entry starts at a header
`## И-K · <date> · <from> · новое|учтено` and runs to the next header or the end. A line
starting with `## И-` that is not such a header, or a number used by two entries, makes
the whole mailbox unparseable.

Identity hash, the same for «новое» and «учтено»: the header without its trailing
` · новое` / ` · учтено`, then the body lines without the service line `Учтено: ...` that
`mark` puts right after the header; trailing ASCII whitespace stripped from every line,
trailing empty lines dropped; the lines joined by "\\n" with a final "\\n"; sha256; the
first 12 hex characters. Bytes, not text: an invalid UTF-8 byte changes nothing.

Decision of session S on an entry with hash H: its service line split on ";" into
`key=value` fields has exactly one session=S, exactly one sha=H, and exactly one non-empty
consent= and place=. record writes `session=S; sha=H; consent=...; place=...`.

Usage:
  wp-inbox-decision.py hash   --repo DIR --wp N --id K [--rev REF]
  wp-inbox-decision.py record --repo DIR --wp N --id K --session SID
                              --consent "<date/quote of the pilot>" --place "<place in the card>"
                              [--rev REF]
  wp-inbox-decision.py scan   --repo DIR --wp N --rev REF --session SID

hash    prints the hash of И-K read from the working tree of DIR, or as committed at REF.
record  takes И-K on the server (origin/main right after
        `git fetch origin +refs/heads/main:refs/remotes/origin/main`; REF instead with
        --rev), checks that the working copy of DIR holds the same text, and runs
        `wp-inbox.sh mark --by "session=...; sha=...; consent=...; place=..."` there.
        wp-inbox.sh is taken from $IWE_SCRIPTS, else from ${IWE_ROOT:-~/IWE}/scripts.
        Repeating a record that is already in place is a no-op.
scan    the report of wp-inbox-accounting.sh as one JSON object: every entry of the mailbox
        at REF that is «новое» (judged by the decision in the working copy of DIR) or that is
        «учтено» naming SID (judged by the decision published on the server):
        {"ok": true, "entries": [{"id", "hash", "state", "reason"}]}, state is
        accounted_local | accounted_published | unaccounted. A mailbox that cannot be read
        or parsed gives {"ok": false, "error": CODE, "detail": TEXT} and exit 2.

Requests (WP-503 F117): an entry whose header has « · просьба · » (wp-inbox.sh add --ask) is decided
only with an outcome and an address in the card. `record` takes --outcome accepted|done|forwarded|dropped
(--commit, --forward); `wp-inbox.sh mark` and `resolve` verify the decision line through
  wp-inbox-decision.py check-ask --repo DIR --wp N --id K --by "<fields>" [--resolve]
(fail closed: outcome, session, consent, place; accepted needs the task line «И-K: <действие>;
исполнитель: X; срок|условие: Y» in «Осталось» or an open phase of the card; done needs an existing
commit, forwarded a new request in another WP's mailbox, dropped the pilot's words).
  wp-inbox-decision.py resolve --repo DIR --wp N --id K --session SID --outcome done|forwarded|dropped
                              [--commit SHA] [--forward "И-M РП-N"] [--quote "<pilot words>"] [--rev REF]
closes an accepted request later; the archive stays refused until then (wp-inbox.sh check-text).

Exit codes: 0 done · 1 refused (no mailbox or entry, server not reached, the working copy
holds another text or another decision) · 2 usage error or a mailbox that cannot be read.
"""
from __future__ import annotations

import argparse
import contextlib
import hashlib
import json
import os
import re
import signal
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

HEADER_PREFIX = "## И-".encode()
HEADER = re.compile("^## И-([0-9]+) · ".encode())
VALID_HEADER = re.compile("^## И-[0-9]+ · [0-9]{4}-[0-9]{2}-[0-9]{2} · .* · (?:новое|учтено)$".encode())
NEW = " · новое".encode()
DONE = " · учтено".encode()
SERVICE_PREFIX = "Учтено:".encode()
FIELD_KEY = re.compile(r"[a-z]+")
DECISION_KEYS = ("session", "sha", "consent", "place")
HASH_CHARS = 12
SESSION_ID = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,255}")
MAIN_REFSPEC = "+refs/heads/main:refs/remotes/origin/main"
FETCH_TIMEOUT_S = 20
GIT_TIMEOUT_S = 30

NO_DECISION = "нет решения этой сессии"
CHANGED = "запись изменилась после решения"
LOCAL_DIFFERS = "запись в рабочей копии отличается от сервера"
NO_CONSENT = "в решении нет согласия пилота"
NO_PLACE = "в решении не указано место в карточке"


class Refused(Exception):
    """The request cannot be honoured in the current state (exit 1)."""


class Unreadable(Exception):
    """Bad arguments or a mailbox that cannot be read (exit 2)."""


class Unparseable(Unreadable):
    """The mailbox text breaks the entry format."""


@dataclass(frozen=True)
class Entry:
    id: str
    lines: tuple[bytes, ...]  # the header first

    @property
    def status(self) -> str:
        return "новое" if self.lines[0].endswith(NEW) else "учтено"

    @property
    def service_line(self) -> bytes | None:
        """The `Учтено:` line `mark` puts right after the header, if there is one."""
        if len(self.lines) > 1 and self.lines[1].startswith(SERVICE_PREFIX):
            return self.lines[1]
        return None

    def content_hash(self) -> str:
        """The single definition of the identity hash (see the module docstring)."""
        header = self.lines[0]
        header = header[:-len(NEW)] if header.endswith(NEW) else header[:-len(DONE)]
        # The service line belongs to the entry only when it is already "учтено" (mark adds it
        # after the decision). For a "новое" entry a body line starting with "Учтено:" is content.
        service = self.service_line if self.status == "учтено" else None
        body = self.lines[2:] if service is not None else self.lines[1:]
        lines = [header.rstrip()] + [line.rstrip() for line in body]
        while len(lines) > 1 and not lines[-1]:
            lines.pop()
        return hashlib.sha256(b"\n".join(lines) + b"\n").hexdigest()[:HASH_CHARS]


def parse_mailbox(text: bytes) -> dict[str, Entry]:
    """Entries by number, in file order; Unparseable on a bad header or a repeated number."""
    lines = text.split(b"\n")
    starts = []
    for n, line in enumerate(lines):
        if line.startswith(HEADER_PREFIX):
            if not VALID_HEADER.match(line):
                raise Unparseable("заголовок записи без статуса «новое» или «учтено»")
            starts.append(n)
    entries: dict[str, Entry] = {}
    for position, start in enumerate(starts):
        end = starts[position + 1] if position + 1 < len(starts) else len(lines)
        entry_id_raw = HEADER.match(lines[start]).group(1).decode()
        entry_id = str(int(entry_id_raw))  # И-1 and И-01 are the same record
        if entry_id in entries:
            raise Unparseable(f"повторяется номер записи И-{entry_id_raw}")
        entries[entry_id] = Entry(entry_id, tuple(lines[start:end]))
    return entries


def decision_fields(line: bytes | None) -> dict[str, list[str]]:
    """`key=value` fields of a service line; parts without a lowercase key are not fields."""
    fields: dict[str, list[str]] = {}
    if line is None:
        return fields
    for part in line[len(SERVICE_PREFIX):].decode("utf-8", "replace").split(";"):
        key, separator, value = part.strip().partition("=")
        if separator and FIELD_KEY.fullmatch(key) and key in DECISION_KEYS:
            fields.setdefault(key, []).append(value.strip())
    return fields


def decision_problem(entry: Entry, session: str, digest: str) -> str | None:
    """Why the entry does not carry the decision of `session` on the text `digest`; None if it does."""
    if entry.status != "учтено":
        return NO_DECISION
    fields = decision_fields(entry.service_line)
    for key in DECISION_KEYS:
        if len(fields.get(key, [])) > 1:
            return f"в решении повторяется поле {key}="
    if fields.get("session") != [session] or "sha" not in fields:
        return NO_DECISION
    if fields["sha"] != [digest]:
        return CHANGED
    if not fields.get("consent", [""])[0]:
        return NO_CONSENT
    if not fields.get("place", [""])[0]:
        return NO_PLACE
    return None


def names_session(entry: Entry, session: str) -> bool:
    return session in decision_fields(entry.service_line).get("session", [])


def wp_folder(repo: Path, wp: str, commit: str | None = None) -> str:
    """Folder name of the work product, by the rule of resolve_inbox_folder in wp-inbox.sh:
    padded (WP-030) before unpadded (WP-30), and the first one holding the mailbox or the
    card wins, a bare folder is the second choice. Looks at the same tree the caller reads: the commit, or the working copy."""
    number = int(wp)
    names = [f"WP-{number:03d}", f"WP-{number}"]

    def exists(rel: str) -> bool:
        if commit is None:
            return (repo / rel).exists()
        return git(repo, "cat-file", "-e", f"{commit}:{rel}").returncode == 0

    for name in names:
        if exists(f"inbox/{name}/INBOX.md") or exists(f"inbox/{name}/{name}.md"):
            return name
    return next((name for name in names if exists(f"inbox/{name}")), names[0])


def mailbox_rel(repo: Path, wp: str, commit: str | None = None) -> str:
    return f"inbox/{wp_folder(repo, wp, commit)}/INBOX.md"


def last_line(raw: bytes) -> str:
    lines = raw.decode("utf-8", "replace").strip().splitlines()
    return lines[-1] if lines else "без сообщения"


def git(repo: Path, *args: str) -> subprocess.CompletedProcess:
    """Run git in repo without prompts; output kept as bytes."""
    env = {**os.environ, "GIT_TERMINAL_PROMPT": "0"}
    try:
        return subprocess.run(["git", "-C", str(repo), *args], stdin=subprocess.DEVNULL,
                              capture_output=True, timeout=GIT_TIMEOUT_S, env=env)
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise Unreadable(f"git {args[0]} в {repo} не выполнился: {exc}") from exc


def fetch_main(repo: Path) -> None:
    """Fetch main into origin/main by an explicit refspec, bounded; on timeout the whole
    process group is killed. A configured fetch refspec that misses main cannot leave
    origin/main stale."""
    env = {**os.environ, "GIT_TERMINAL_PROMPT": "0"}
    try:
        proc = subprocess.Popen(["git", "-C", str(repo), "fetch", "-q", "origin", MAIN_REFSPEC],
                                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                stderr=subprocess.PIPE, env=env, start_new_session=True)
    except OSError as exc:
        raise Refused(f"git fetch не запустился: {exc}") from exc
    try:
        _, err = proc.communicate(timeout=FETCH_TIMEOUT_S)
    except subprocess.TimeoutExpired:
        # The group may end between the timeout and the kill: then nothing is left to stop.
        with contextlib.suppress(ProcessLookupError):
            os.killpg(proc.pid, signal.SIGKILL)
        proc.wait()
        raise Refused(f"сервер не ответил за {FETCH_TIMEOUT_S} с (git fetch origin main)") from None
    if proc.returncode != 0:
        raise Refused(f"не удалось получить состояние сервера (git fetch origin main): {last_line(err)}")


def resolve_commit(repo: Path, rev: str) -> str:
    proc = git(repo, "rev-parse", "--verify", "--quiet", f"{rev}^{{commit}}")
    sha = proc.stdout.decode("ascii", "replace").strip()
    if proc.returncode != 0 or not re.fullmatch(r"[0-9a-f]{40}(?:[0-9a-f]{24})?", sha):
        raise Refused(f"ревизия {rev!r} не найдена в {repo}")
    return sha


def read_mailbox(repo: Path, wp: str, commit: str | None) -> bytes | None:
    """Mailbox bytes of the working tree (commit None) or as committed; None when absent."""
    rel = mailbox_rel(repo, wp, commit)
    if commit is None:
        path = repo / rel
        if not path.exists():
            return None
        try:
            return path.read_bytes()
        except OSError as exc:
            raise Unreadable(f"ящик {path} не читается: {exc}") from exc
    listing = git(repo, "ls-tree", commit, "--", rel)
    if listing.returncode != 0:
        raise Unreadable(f"снимок {commit[:12]} не читается: {last_line(listing.stderr)}")
    if not listing.stdout.strip():
        return None
    meta = listing.stdout.split(b"\t", 1)[0].split()
    if len(meta) != 3 or meta[1] != b"blob" or not meta[0].startswith(b"100"):
        raise Unreadable(f"{rel} в снимке {commit[:12]} не обычный файл")
    shown = git(repo, "show", f"{commit}:{rel}")
    if shown.returncode != 0:
        raise Unreadable(f"{rel} в снимке {commit[:12]} не читается: {last_line(shown.stderr)}")
    return shown.stdout


def mailbox_entries(repo: Path, wp: str, commit: str | None) -> dict[str, Entry] | None:
    text = read_mailbox(repo, wp, commit)
    return None if text is None else parse_mailbox(text)


def wp_inbox_script() -> Path:
    scripts = os.environ.get("IWE_SCRIPTS") or os.path.join(
        os.environ.get("IWE_ROOT") or os.path.join(os.path.expanduser("~"), "IWE"), "scripts")
    path = Path(scripts) / "wp-inbox.sh"
    if not path.is_file():
        raise Refused(f"не найден {path} (задайте IWE_SCRIPTS или IWE_ROOT)")
    return path


def cmd_hash(args: argparse.Namespace) -> int:
    repo = Path(args.repo)
    commit = resolve_commit(repo, args.rev) if args.rev else None
    where = f"в снимке {commit[:12]}" if commit else "в рабочей копии"
    entries = mailbox_entries(repo, args.wp, commit)
    if entries is None:
        raise Refused(f"{where} нет ящика {mailbox_rel(repo, args.wp, commit)}")
    if args.id not in entries:
        raise Refused(f"{where} нет записи И-{args.id}")
    print(entries[args.id].content_hash())
    return 0


def check_session(session: str) -> None:
    if not SESSION_ID.fullmatch(session):
        raise Unreadable("номер сессии: латиница, цифры и . _ -, до 256 знаков, первым -- буква или цифра")


def check_free_text(name: str, value: str) -> None:
    if not value.strip():
        raise Unreadable(f"--{name} пуст")
    # ";" separates the fields of the decision line, so a value must not hold one; a
    # backslash would be expanded by the `awk -v` through which wp-inbox.sh writes the line.
    if ";" in value or "\\" in value:
        raise Unreadable(f"--{name} не должен содержать «;» и обратную косую черту: замените их запятой и «/»")


# --- requests (WP-503 F117, peer session 2026-12-08-11) -----------------------------------------
# An entry whose header carries « · просьба · » is a request: it is decided only with an outcome
# and an address in the card. accepted = the task is written in the card (still keeps the archive
# closed); done / forwarded / dropped = final.

ASK_MARK = " · просьба · ".encode()
FINAL_OUTCOMES = ("done", "forwarded", "dropped")
OPEN_PHASE_STATUSES = ("pending", "in_progress", "blocked", "implemented-partial")
PLACE_RE = re.compile(r"Осталось|Ф[0-9]+(?:\.[0-9]+)?")
COMMIT_RE = re.compile(r"[0-9a-f]{7,40}")
FORWARD_RE = re.compile(r"И-([0-9]+) (?:РП|WP)-([0-9]+)")
HEADING_RE = re.compile(r"^(#{1,6})\s+(.*)$")
TASK_LINE_RE = re.compile(r"^\s*(?:[-*]\s*(?:\[[ xX]\]\s*)?)?И-0*([0-9]+):\s*(.+)$")


def is_ask(entry: Entry) -> bool:
    return ASK_MARK in entry.lines[0]


def card_path(repo: Path, wp: str) -> Path:
    folder = wp_folder(repo, wp)
    return repo / "inbox" / folder / f"{folder}.md"


def read_card(repo: Path, wp: str) -> str:
    path = card_path(repo, wp)
    try:
        return path.read_text(encoding="utf-8")
    except OSError as exc:
        raise Refused(f"карточка {path} не читается: {exc}") from exc


def phase_statuses(card: str) -> dict[str, str]:
    """Phase statuses of the frontmatter block `phases:`, in either form used by the cards:
    a mapping (`  ФN: status  # comment`) or a list (`  - id: ФN` followed by `    status: x`)."""
    parts = card.split("\n---", 2)
    front = parts[0] if card.startswith("---") and len(parts) > 1 else ""
    statuses: dict[str, str] = {}
    inside = False
    current = ""
    for line in front.splitlines():
        if re.match(r"^phases:\s*$", line):
            inside = True
        elif inside and re.match(r"^\S", line):
            inside = False
        elif inside:
            mapped = re.match(r"^\s+(Ф[0-9]+(?:\.[0-9]+)?):\s*[\"']?([A-Za-z_-]+)[\"']?\s*(?:#.*)?$", line)
            ident = re.match(r"^\s*-?\s*id:\s*[\"']?(Ф[0-9]+(?:\.[0-9]+)?)[\"']?\s*(?:#.*)?$", line)
            status = re.match(r"^\s*-?\s*status:\s*[\"']?([A-Za-z_-]+)[\"']?\s*(?:#.*)?$", line)
            if mapped:
                statuses[mapped.group(1)] = mapped.group(2)
            elif ident:
                current = ident.group(1)
            elif status and current:
                statuses[current] = status.group(1)
    return statuses


def card_section_lines(card: str, place: str) -> list[str]:
    """Lines of every section whose heading is «Осталось…» or starts with the phase `ФN` (to the next heading of the same or higher level)."""
    lines = card.splitlines()
    if place == "Осталось":
        # «Осталось», «Осталось (после 05.12)»; not «Осталось по Ф1 (история)».
        wanted = re.compile(r"^Осталось\s*(?:[(:—-].*)?$")
    else:
        wanted = re.compile(r"^(?:Фаза\s+)?" + re.escape(place) + r"(?![0-9])(?!\.[0-9])")
    found: list[str] = []
    for index, line in enumerate(lines):
        heading = HEADING_RE.match(line)
        if not heading or not wanted.match(heading.group(2).strip()):
            continue
        level = len(heading.group(1))
        fenced = False
        for following in lines[index + 1:]:
            if following.lstrip().startswith("```"):
                fenced = not fenced
                continue
            if fenced:
                continue  # a task line inside a code block is an example, not a task
            nested = HEADING_RE.match(following)
            if nested and len(nested.group(1)) <= level:
                break
            found.append(following)
    return found


def task_line_problem(entry_id: str, line: str) -> str | None:
    """None when `line` is the task of letter И-entry_id: `И-K: <действие>; исполнитель: X; срок|условие: Y`, else why not."""
    found = TASK_LINE_RE.match(line)
    if not found or found.group(1) != entry_id:
        return "не строка этого письма"
    fields = [part.strip() for part in found.group(2).split(";")]
    if not fields[0]:
        return "нет действия"
    values = {name.strip().lower(): value.strip() for name, _, value in (part.partition(":") for part in fields[1:])}
    if not values.get("исполнитель"):
        return "нет поля «исполнитель:»"
    if not (values.get("срок") or values.get("условие")):
        return "нет поля «срок:» или «условие:»"
    return None


def check_task_in_card(repo: Path, wp: str, entry_id: str, place: str) -> None:
    """The accepted request must have its task line in the named place of the card."""
    if not PLACE_RE.fullmatch(place):
        raise Refused(f"--place для просьбы: «Осталось» или номер открытой фазы «Ф<N>», получено {place!r}")
    card = read_card(repo, wp)
    if place != "Осталось":
        status = phase_statuses(card).get(place)
        if status not in OPEN_PHASE_STATUSES:
            raise Refused(f"фаза {place} не открыта в шапке карточки (статус: {status or 'нет такой фазы'})")
    section = card_section_lines(card, place)
    problems = []
    for line in section:
        if TASK_LINE_RE.match(line) and TASK_LINE_RE.match(line).group(1) == entry_id:
            problem = task_line_problem(entry_id, line)
            if problem is None:
                return
            problems.append(problem)
    reason = problems[0] if problems else "строки нет"
    raise Refused(f"в разделе {place!r} карточки РП-{wp} нет задачи письма И-{entry_id} вида "
                  f"«И-{entry_id}: <действие>; исполнитель: <кто>; срок: <дата> | условие: <проверяемое условие>» ({reason})")


def parse_fields(by: str) -> dict[str, str]:
    """`key=value; key=value` of a decision line; the first occurrence of a key wins."""
    fields: dict[str, str] = {}
    for part in by.split(";"):
        key, separator, value = part.strip().partition("=")
        if separator and key.strip():
            fields.setdefault(key.strip(), value.strip())
    return fields


def commit_exists(repo: Path, value: str) -> bool:
    """`<sha>` in the governance repo, or `<repo name>:<sha>` in a sibling checkout of the workspace."""
    name, separator, sha = value.rpartition(":")
    if not separator:
        name, sha = "", value
    if not COMMIT_RE.fullmatch(sha) or (name and not re.fullmatch(r"[A-Za-z0-9._-]+", name)):
        return False
    where = repo if not name else Path(os.environ.get("IWE_WORKSPACE") or repo.parent) / name
    return git(where, "cat-file", "-e", f"{sha}^{{commit}}").returncode == 0


def check_outcome_proof(repo: Path, wp: str, entry_id: str, outcome: str, fields: dict[str, str]) -> None:
    """The proof of a final outcome: done = an existing commit, forwarded = another existing letter, dropped = the pilot's words."""
    if outcome == "done":
        if not commit_exists(repo, fields.get("commit", "")):
            raise Refused("итог done требует commit=<sha> (7-40 hex; для другого репозитория <имя>:<sha>) существующего коммита")
    elif outcome == "forwarded":
        found = FORWARD_RE.fullmatch(fields.get("forward", ""))
        if not found:
            raise Refused("итог forwarded требует forward=«И-<номер> РП-<номер>» (новое письмо в ящике другого РП)")
        target_id, target_wp = str(int(found.group(1))), found.group(2)
        if int(target_wp) == int(wp):
            raise Refused("итог forwarded: просьба пересылается в ящик другого РП")
        target = mailbox_entries(repo, target_wp, None)
        if target is None or target_id not in target:
            raise Refused(f"в ящике РП-{target_wp} нет письма И-{target_id}")
        if not is_ask(target[target_id]) or target[target_id].status != "новое":
            raise Refused(f"письмо И-{target_id} в ящике РП-{target_wp} должно быть новой просьбой (передать задачу получателю)")
    elif not (fields.get("quote") or fields.get("consent")):
        raise Refused("итог dropped требует слов пилота: consent= (при записи) или quote= (при итоге)")


def validate_ask_decision(repo: Path, wp: str, entry_id: str, fields: dict[str, str]) -> None:
    """Decision on a request (`mark` of a «новое» request): outcome, the pilot's consent, an address."""
    outcome = fields.get("outcome", "")
    if outcome not in ("accepted", *FINAL_OUTCOMES):
        raise Refused(f"И-{entry_id} — просьба: нужно outcome=accepted|done|forwarded|dropped в --by")
    for key in ("session", "consent", "place"):
        if not fields.get(key):
            raise Refused(f"И-{entry_id} — просьба: в --by нет поля {key}=")
    if "result" in fields:
        raise Refused(f"И-{entry_id}: поле result= пишет только resolve; здесь итог задаёт outcome=")
    if outcome == "accepted":
        check_task_in_card(repo, wp, entry_id, fields["place"])
    else:
        check_outcome_proof(repo, wp, entry_id, outcome, fields)


def validate_ask_resolution(repo: Path, wp: str, entry_id: str, fields: dict[str, str]) -> None:
    """Final result of a request that is «учтено» with outcome=accepted and has no result yet."""
    result = fields.get("result", "")
    if result not in FINAL_OUTCOMES:
        raise Refused("resolve требует result=done|forwarded|dropped")
    entries = mailbox_entries(repo, wp, None)
    entry = (entries or {}).get(entry_id)
    if entry is None or not is_ask(entry) or entry.status != "учтено":
        raise Refused(f"И-{entry_id} — не просьба со статусом «учтено»: итог дописывать некуда")
    service = (entry.service_line or b"").decode("utf-8", "replace")
    if not re.search(r"^Учтено: (?:[^;]*; )*outcome=accepted(?:;|$)", service):
        raise Refused(f"у И-{entry_id} нет решения outcome=accepted: сначала принять просьбу (mark с адресом в карточке)")
    if re.search(r"^Учтено: (?:[^;]*; )*(?:outcome|result)=(?:done|forwarded|dropped)(?:;|$)", service):
        raise Refused(f"у И-{entry_id} уже есть итог")
    check_outcome_proof(repo, wp, entry_id, result, fields)


def cmd_check_ask(args: argparse.Namespace) -> int:
    """Used by `wp-inbox.sh mark` and `resolve` for a request: 0 = the decision may be written."""
    fields = parse_fields(args.by)
    if args.resolve:
        validate_ask_resolution(Path(args.repo), args.wp, args.id, fields)
    else:
        validate_ask_decision(Path(args.repo), args.wp, args.id, fields)
    return 0


def cmd_record(args: argparse.Namespace) -> int:
    repo = Path(args.repo)
    check_session(args.session)
    check_free_text("consent", args.consent)
    check_free_text("place", args.place)
    if args.rev is None:
        fetch_main(repo)
    commit = resolve_commit(repo, args.rev or "origin/main")
    snapshot = f"снимок {commit[:12]}"
    server = mailbox_entries(repo, args.wp, commit)
    if server is None or args.id not in server:
        raise Refused(f"на сервере ({snapshot}) нет записи И-{args.id}")
    entry = server[args.id]
    digest = entry.content_hash()
    if entry.status == "учтено":
        problem = decision_problem(entry, args.session, digest)
        if problem is None:
            print(f"И-{args.id}: решение этой сессии уже опубликовано ({snapshot})")
            return 0
        raise Refused(f"И-{args.id} на сервере ({snapshot}) уже учтена, и это не решение этой сессии "
                      f"по этому тексту: {problem}")

    local = mailbox_entries(repo, args.wp, None)
    if local is None or args.id not in local:
        raise Refused(f"в рабочей копии {repo} нет записи И-{args.id}: сначала обновите копию от сервера")
    mine = local[args.id]
    if mine.status == "учтено":
        problem = decision_problem(mine, args.session, digest)
        if problem is None and mine.content_hash() == digest:
            print(f"И-{args.id}: решение этой сессии уже записано (sha={digest})")
            return 0
        raise Refused(f"И-{args.id} в рабочей копии уже учтена ({problem or LOCAL_DIFFERS}); "
                      "mark решение не перезаписывает")
    if mine.content_hash() != digest:
        raise Refused(f"И-{args.id} в рабочей копии отличается от сервера ({snapshot}): "
                      "сначала обновите копию и перечитайте запись")

    # `mark` matches the header literally, so pass the written form ("01"), not the normalized id.
    written_id = HEADER.match(mine.lines[0]).group(1).decode()
    by = f"session={args.session}; sha={digest}; consent={args.consent}; place={args.place}"
    if is_ask(entry):
        # `mark` itself checks the address and the proof for a request (check-ask); the fields
        # only have to be in --by.
        by += f"; outcome={args.outcome or ''}"
        for name in ("commit", "forward"):
            if getattr(args, name):
                check_free_text(name, getattr(args, name))
                by += f"; {name}={getattr(args, name)}"
    elif args.outcome or args.commit or args.forward:
        raise Unreadable("--outcome, --commit, --forward только для просьбы (заголовок записи с « · просьба · »)")
    marked = subprocess.run(["bash", str(wp_inbox_script()), "mark", "--repo", str(repo),
                             "--wp", f"WP-{args.wp}", "--id", written_id, "--by", by])
    if marked.returncode != 0:
        return marked.returncode
    after = (mailbox_entries(repo, args.wp, None) or {}).get(args.id)
    if after is None or decision_problem(after, args.session, digest) is not None or after.content_hash() != digest:
        raise Refused(f"wp-inbox.sh mark не записал решение в И-{args.id}; проверьте {repo / mailbox_rel(repo, args.wp)}")
    print(f"И-{args.id}: решение записано (session={args.session}, sha={digest}, {snapshot})")
    return 0


def cmd_resolve(args: argparse.Namespace) -> int:
    """Final outcome of a request already «учтено» with outcome=accepted (a later session)."""
    repo = Path(args.repo)
    check_session(args.session)
    if args.outcome not in FINAL_OUTCOMES:
        raise Unreadable("--outcome для resolve: done|forwarded|dropped")
    for name in ("commit", "forward", "quote"):
        if getattr(args, name):
            check_free_text(name, getattr(args, name))
    if args.rev is None:
        fetch_main(repo)
    commit = resolve_commit(repo, args.rev or "origin/main")
    server = mailbox_entries(repo, args.wp, commit)
    if server is None or args.id not in server:
        raise Refused(f"на сервере (снимок {commit[:12]}) нет записи И-{args.id}")
    entry = server[args.id]
    if not is_ask(entry) or entry.status != "учтено":
        raise Refused(f"И-{args.id} — не просьба со статусом «учтено»: итог дописывать некуда")
    local = mailbox_entries(repo, args.wp, None)
    if local is None or args.id not in local or local[args.id].lines != entry.lines:
        raise Refused(f"в рабочей копии {repo} запись И-{args.id} отличается от сервера: сначала обновите копию от сервера")
    # `resolve` of wp-inbox.sh itself checks the proof (check-ask --resolve); here only the fields.
    parts = [f"result={args.outcome}", f"closer={args.session}"]
    for name in ("commit", "forward", "quote"):
        if getattr(args, name):
            parts.append(f"{name}={getattr(args, name)}")
    written_id = HEADER.match(local[args.id].lines[0]).group(1).decode()
    done = subprocess.run(["bash", str(wp_inbox_script()), "resolve", "--repo", str(repo),
                           "--wp", f"WP-{args.wp}", "--id", written_id, "--by", "; ".join(parts)])
    return done.returncode


def judge(entry: Entry, local: dict[str, Entry], session: str) -> dict | None:
    """Report line of one server entry, or None when the entry is not this session's business."""
    digest = entry.content_hash()
    if entry.status == "учтено":
        if not names_session(entry, session):
            return None
        problem = decision_problem(entry, session, digest)
        state = "accounted_published" if problem is None else "unaccounted"
    else:
        mine = local.get(entry.id)
        problem = decision_problem(mine, session, digest) if mine is not None else NO_DECISION
        if problem is None and mine.content_hash() != digest:
            problem = LOCAL_DIFFERS
        state = "accounted_local" if problem is None else "unaccounted"
    return {"id": int(entry.id), "hash": digest, "state": state, "reason": problem}


def cmd_scan(args: argparse.Namespace) -> int:
    repo = Path(args.repo)
    check_session(args.session)

    def failed(code: str, detail: str) -> int:
        print(json.dumps({"ok": False, "error": code, "detail": detail}, ensure_ascii=False))
        return 2

    try:
        server_text = read_mailbox(repo, args.wp, resolve_commit(repo, args.rev))
    except (Refused, Unreadable) as exc:
        return failed("server_unreadable", str(exc))
    if server_text is None:
        return failed("server_unreadable", f"в снимке нет {mailbox_rel(repo, args.wp, args.rev)}")
    try:
        server = parse_mailbox(server_text)
    except Unparseable as exc:
        return failed("bad_mailbox", str(exc))
    try:
        local_text = read_mailbox(repo, args.wp, None)
    except Unreadable as exc:
        return failed("local_unreadable", str(exc))
    try:
        local = parse_mailbox(local_text) if local_text is not None else {}
    except Unparseable as exc:
        return failed("bad_local_mailbox", str(exc))
    report = [line for line in (judge(entry, local, args.session) for entry in server.values()) if line]
    print(json.dumps({"ok": True, "entries": report}, ensure_ascii=False))
    return 0


def wp_number(value: str) -> str:
    match = re.fullmatch(r"(?:WP-|РП-)?([0-9]+)", value)
    if not match:
        raise argparse.ArgumentTypeError(f"номер РП не распознан: {value!r}")
    return match.group(1)


def entry_number(value: str) -> str:
    if not re.fullmatch(r"[0-9]+", value):
        raise argparse.ArgumentTypeError(f"номер записи -- только цифры: {value!r}")
    return str(int(value))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Отпечаток записи ящика РП и решение по ней (WP-561 Ф94).")
    commands = parser.add_subparsers(dest="command", required=True)
    for name, func in (("hash", cmd_hash), ("record", cmd_record), ("scan", cmd_scan), ("resolve", cmd_resolve),
                      ("check-ask", cmd_check_ask)):
        sub = commands.add_parser(name)
        sub.add_argument("--repo", required=True)
        sub.add_argument("--wp", required=True, type=wp_number)
        if name != "scan":
            sub.add_argument("--id", required=True, type=entry_number)
        if name != "check-ask":
            sub.add_argument("--rev", required=name == "scan")
        if name not in ("hash", "check-ask"):
            sub.add_argument("--session", required=True)
        if name == "check-ask":
            sub.add_argument("--by", required=True)
            sub.add_argument("--resolve", action="store_true")
        if name == "record":
            sub.add_argument("--consent", required=True)
            sub.add_argument("--place", required=True)
        if name in ("record", "resolve"):
            # Requests only (header « · просьба · »), see the section «requests» above.
            sub.add_argument("--outcome", choices=("accepted", *FINAL_OUTCOMES))
            sub.add_argument("--commit")
            sub.add_argument("--forward")
        if name == "resolve":
            sub.add_argument("--quote")
        sub.set_defaults(func=func)
    args = parser.parse_args(argv)
    try:
        return args.func(args)
    except Refused as exc:
        print(f"wp-inbox-decision: {exc}", file=sys.stderr)
        return 1
    except Unreadable as exc:
        print(f"wp-inbox-decision: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
