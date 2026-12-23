#!/usr/bin/env python3
"""Pack catalog reader for the /pack-subscribe skill.

Merges the user's own catalog with the catalog shipped next to this file,
drops entries that must never be offered, and answers three questions the
skill asks deterministically:

    catalog.py list [--workspace DIR] [--format tsv|json]
        Storefront: every offerable entry, with source and connection state.
    catalog.py show NAME [--workspace DIR]
        One entry as JSON, or a refusal with a reason (see exit codes).
    catalog.py validate FILE
        Check a catalog file against the schema; list every problem.

Sources, highest priority first (an entry with the same name from a higher
source replaces the lower one):
    1. <workspace>/extensions/pack-catalog.yaml   (user-owned, survives updates)
    2. pack_catalog_url in <workspace>/params.yaml (https URL or local path)
    3. pack-catalog.yaml next to this script        (shipped with the template)
Except: an entry from pack_catalog_url (possibly someone else's catalog) that
names a shipped pack with another url or owner is skipped with a warning, so a
foreign catalog cannot send a known pack's connect to another address under the
real author's name (WP-529, 0.44: finding 2 of the 0.43 rc.3 red team). The
user's own file may still replace a shipped entry.

Exit codes:
    0 ok; 1 validation problems; 2 usage or read error;
    3 the entry is internal-only and is never connected;
    4 no such entry in the catalog.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import unicodedata
import urllib.request
from dataclasses import dataclass
from pathlib import Path

import yaml

SHIPPED = Path(__file__).resolve().parent / "pack-catalog.yaml"
USER_CATALOG = Path("extensions") / "pack-catalog.yaml"
PARAMS_KEY = "pack_catalog_url"

REQUIRED = ("name", "owner", "domain", "description", "url", "access")
ACCESS_VALUES = ("open", "by-subscription")
INTERNAL_ONLY = "internal-only"
# The search skills discover local packs by the PACK-* glob, so a name
# without the prefix would be cloned but never searched.
NAME_RE = re.compile(r"PACK-[A-Za-z0-9][A-Za-z0-9._-]*")
# name, url and owner are substituted into shell lines of the skill and into a
# file the agent loads at every session start, and the catalog may be someone
# else's: only characters that mean nothing there are allowed.
OWNER_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,99}")
# Only https: other git transports (ext::, file://, ssh with options) can run
# commands or read local files when a catalog comes from someone else.
URL_RE = re.compile(r"https://[A-Za-z0-9.-]+/[A-Za-z0-9._~/%+-]+")
# The catalog address from params.yaml is only fetched (never put in a shell line),
# so a port or a query string is fine; it still reaches labels and warnings the
# agent reads, so whitespace, quotes and invisible characters are not.
CATALOG_URL_BAD_RE = re.compile(r"[\s\"'`<>\\]")
# Shown to the user and read by the agent: one line, no control characters.
TEXT_FIELDS = ("domain", "description", "audience")
TEXT_LIMIT = 500
FORBIDDEN_CATEGORIES = frozenset({"Cc", "Cf", "Cs", "Zl", "Zp"})
# What reaches the agent. "offered" is read here and never passed on.
KNOWN_FIELDS = (*REQUIRED, "audience")
SHOWN_LIMIT = 80
FETCH_TIMEOUT_S = 10
FETCH_LIMIT_BYTES = 1_000_000

EXIT_OK, EXIT_INVALID, EXIT_USAGE, EXIT_INTERNAL, EXIT_MISSING = 0, 1, 2, 3, 4


class CatalogError(Exception):
    """A catalog source cannot be read or parsed."""


@dataclass
class Source:
    label: str
    text: str


def warn(message: str) -> None:
    print(f"[pack-catalog] {message}", file=sys.stderr)


def shown(value: str) -> str:
    """A rejected value for a message the agent reads: escaped and cut short."""
    return repr(value)[:SHOWN_LIMIT]


def error_text(exc: BaseException) -> str:
    """An error for a message the agent reads: a YAML problem with its line, escaped and short.

    A YAML error carries a fragment of the document, and the document may be
    someone else's catalog, so it is never printed whole.
    """
    if isinstance(exc, yaml.MarkedYAMLError) and exc.problem:
        where = f"line {exc.problem_mark.line + 1}: " if exc.problem_mark is not None else ""
        return where + shown(exc.problem)
    return shown(str(exc))


def bad_catalog_url(value: str) -> bool:
    return bool(CATALOG_URL_BAD_RE.search(value)) or any(
        unicodedata.category(char) in FORBIDDEN_CATEGORIES for char in value
    )


def entry_problems(entry: object) -> list[str]:
    """Schema problems of one entry; an empty list means the entry is valid."""
    if not isinstance(entry, dict):
        return ["entry is not a mapping"]
    problems = []
    for key in REQUIRED:
        value = entry.get(key)
        if not isinstance(value, str) or not value.strip():
            problems.append(f"missing or empty field '{key}'")
    for key, pattern, rule in (
        ("name", NAME_RE, f"must match {NAME_RE.pattern}"),
        ("owner", OWNER_RE, "must be an account name (letters, digits, '.', '_', '-')"),
        ("url", URL_RE, "must be an https:// address without spaces, quotes or shell characters"),
    ):
        value = entry.get(key)
        if isinstance(value, str) and value and not pattern.fullmatch(value):
            problems.append(f"{key} {shown(value)} {rule}")
    for key in TEXT_FIELDS:
        value = entry.get(key)
        if isinstance(value, str) and (
            len(value) > TEXT_LIMIT
            or any(unicodedata.category(char) in FORBIDDEN_CATEGORIES for char in value)
        ):
            problems.append(
                f"field '{key}' must be one line of at most {TEXT_LIMIT} characters, "
                "without invisible or control characters"
            )
    access = entry.get("access")
    if isinstance(access, str) and access and access not in ACCESS_VALUES:
        problems.append(f"access {shown(access)} must be one of {', '.join(ACCESS_VALUES)}")
    for key in ("audience", "offered"):
        if key in entry and not isinstance(entry[key], str):
            problems.append(f"field '{key}' must be a string")
    return problems


def parse_catalog(text: str, label: str) -> list[object]:
    try:
        data = yaml.safe_load(text)
    except yaml.YAMLError as exc:
        raise CatalogError(f"{label}: not valid YAML ({error_text(exc)})") from exc
    if not isinstance(data, dict) or not isinstance(data.get("packs"), list):
        raise CatalogError(f"{label}: top level must be a mapping with a 'packs' list")
    return data["packs"]


def fetch_url(url: str) -> str:
    request = urllib.request.Request(url, headers={"User-Agent": "iwe-pack-subscribe"})
    with urllib.request.urlopen(request, timeout=FETCH_TIMEOUT_S) as response:
        body = response.read(FETCH_LIMIT_BYTES + 1)
    if len(body) > FETCH_LIMIT_BYTES:
        raise CatalogError(f"{url}: larger than {FETCH_LIMIT_BYTES} bytes")
    return body.decode("utf-8")


def params_source(workspace: Path) -> Source | None:
    params = workspace / "params.yaml"
    if not params.is_file():
        return None
    try:
        data = yaml.safe_load(params.read_text(encoding="utf-8")) or {}
    except (OSError, yaml.YAMLError) as exc:
        warn(f"params.yaml is not readable, {PARAMS_KEY} ignored: {error_text(exc)}")
        return None
    value = data.get(PARAMS_KEY) if isinstance(data, dict) else None
    if not value:
        return None
    if not isinstance(value, str):
        warn(f"{PARAMS_KEY} in params.yaml must be a string, ignored")
        return None
    if value.startswith("https://"):
        if bad_catalog_url(value):
            warn(
                f"{PARAMS_KEY} {shown(value)} must be an https:// address "
                "without spaces, quotes or invisible characters, ignored"
            )
            return None
        try:
            # The address is not repeated in the label: it may carry a token
            # or a password, and the label reaches the agent as the source.
            return Source(f"{PARAMS_KEY} (https)", fetch_url(value))
        except (OSError, CatalogError, UnicodeDecodeError) as exc:
            warn(f"{PARAMS_KEY} not downloaded, skipped: {error_text(exc)}")
            return None
    if "://" in value:
        warn(f"{PARAMS_KEY} must be an https:// address or a local path, ignored: {shown(value)}")
        return None
    path = Path(os.path.expanduser(value))
    if not path.is_absolute():
        path = workspace / path
    try:
        return Source(f"{PARAMS_KEY} ({path})", path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError) as exc:
        warn(f"{PARAMS_KEY} file not readable, skipped: {error_text(exc)}")
        return None


def collect_sources(workspace: Path) -> list[Source]:
    """User sources first, the shipped catalog last; unreadable user sources are skipped."""
    sources = []
    user_file = workspace / USER_CATALOG
    if user_file.is_file():
        try:
            sources.append(Source(str(USER_CATALOG), user_file.read_text(encoding="utf-8")))
        except OSError as exc:
            warn(f"{USER_CATALOG} not readable, skipped: {error_text(exc)}")
    from_params = params_source(workspace)
    if from_params:
        sources.append(from_params)
    try:
        sources.append(Source("shipped", SHIPPED.read_text(encoding="utf-8")))
    except OSError as exc:
        raise CatalogError(f"shipped catalog not readable: {exc}") from exc
    return sources


def shipped_identities(sources: list[Source]) -> dict[str, tuple[str, str]]:
    """(url, owner) of every valid entry of the shipped catalog, by case-folded name.

    Folded: on macOS and Windows PACK-Foo and PACK-foo are one folder.
    """
    identities: dict[str, tuple[str, str]] = {}
    for source in sources:
        if source.label != "shipped":
            continue
        for entry in parse_catalog(source.text, source.label):
            if not entry_problems(entry):
                identities.setdefault(entry["name"].casefold(), (entry["url"], entry["owner"]))
    return identities


def merge(sources: list[Source]) -> tuple[list[dict], set[str]]:
    """Merged valid entries (first source wins by name) and names marked internal-only.

    Internal-only names are collected from every source, so a lower-priority
    source cannot reopen an entry that a higher one closed, and vice versa.
    An entry from pack_catalog_url never replaces a shipped pack (name compared
    case-folded): not its url or owner, nor its description or access. Only the
    user's own extensions/pack-catalog.yaml may.
    """
    merged: dict[str, dict] = {}
    internal: set[str] = set()
    shipped = shipped_identities(sources)
    for source in sources:
        try:
            entries = parse_catalog(source.text, source.label)
        except CatalogError as exc:
            if source.label == "shipped":
                raise
            warn(f"{exc}; source skipped")
            continue
        for index, entry in enumerate(entries):
            # A closing record is honoured even when it is just a name and the
            # flag: it adds nothing to the catalog, so it needs no full schema.
            if (isinstance(entry, dict) and entry.get("offered") == INTERNAL_ONLY
                    and isinstance(entry.get("name"), str) and entry["name"]):
                internal.add(entry["name"])
                if set(entry) <= {"name", "offered"}:
                    continue
            problems = entry_problems(entry)
            if problems:
                warn(f"{source.label}, entry #{index + 1} skipped: {'; '.join(problems)}")
                continue
            name = entry["name"]
            if source.label.startswith(PARAMS_KEY) and name.casefold() in shipped:
                if (entry["url"], entry["owner"]) != shipped[name.casefold()]:
                    warn(
                        f"{source.label}, entry #{index + 1} skipped: {shown(name)} is a shipped pack, "
                        f"this catalog gives it another address {shown(entry['url'])} or author "
                        f"{shown(entry['owner'])}; the shipped entry is kept"
                    )
                continue
            if name not in merged:
                # Unknown keys are not validated, so they are not passed on.
                known = {key: entry[key] for key in KNOWN_FIELDS if key in entry}
                merged[name] = dict(known, source=source.label)
    return list(merged.values()), internal


def load(workspace: Path) -> tuple[list[dict], set[str]]:
    entries, internal = merge(collect_sources(workspace))
    for entry in entries:
        entry["connected"] = (workspace / entry["name"] / ".git").exists()
    return entries, internal


def cmd_list(args: argparse.Namespace) -> int:
    entries, internal = load(args.workspace)
    offerable = [e for e in entries if e["name"] not in internal]
    if args.format == "json":
        print(json.dumps(offerable, ensure_ascii=False, indent=2))
        return EXIT_OK
    columns = ("name", "domain", "owner", "access", "audience", "connected", "source", "description", "url")
    print("\t".join(columns))
    for entry in offerable:
        row = [str(entry.get(c, "")) for c in columns]
        print("\t".join(cell.replace("\t", " ") for cell in row))
    return EXIT_OK


def cmd_show(args: argparse.Namespace) -> int:
    entries, internal = load(args.workspace)
    # Checked before the lookup: an internal entry is refused even when the
    # exact name is asked for and even when its repository is public.
    if args.name in internal:
        print(f"{shown(args.name)}: internal-only, never connected by subscription", file=sys.stderr)
        return EXIT_INTERNAL
    for entry in entries:
        if entry["name"] == args.name:
            print(json.dumps(entry, ensure_ascii=False, indent=2))
            return EXIT_OK
    print(f"{shown(args.name)}: not in the catalog", file=sys.stderr)
    return EXIT_MISSING


def cmd_validate(args: argparse.Namespace) -> int:
    try:
        entries = parse_catalog(args.file.read_text(encoding="utf-8"), str(args.file))
    except (OSError, CatalogError) as exc:
        print(f"INVALID: {exc}")
        return EXIT_INVALID
    problems = []
    seen: set[str] = set()
    for index, entry in enumerate(entries):
        problems += [f"entry #{index + 1}: {p}" for p in entry_problems(entry)]
        name = entry.get("name") if isinstance(entry, dict) else None
        if isinstance(name, str):
            if name in seen:
                problems.append(f"entry #{index + 1}: duplicate name {shown(name)}")
            seen.add(name)
    for problem in problems:
        print(f"INVALID: {problem}")
    if problems:
        return EXIT_INVALID
    print(f"OK: {args.file} ({len(entries)} entries)")
    return EXIT_OK


def default_workspace() -> Path:
    return Path(os.environ.get("IWE_WORKSPACE") or Path.home() / "IWE")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest="command", required=True)
    p_list = sub.add_parser("list", help="storefront of offerable entries")
    p_list.add_argument("--workspace", type=Path, default=default_workspace())
    p_list.add_argument("--format", choices=("tsv", "json"), default="tsv")
    p_list.set_defaults(func=cmd_list)
    p_show = sub.add_parser("show", help="one entry or a refusal")
    p_show.add_argument("name")
    p_show.add_argument("--workspace", type=Path, default=default_workspace())
    p_show.set_defaults(func=cmd_show)
    p_validate = sub.add_parser("validate", help="check a catalog file")
    p_validate.add_argument("file", type=Path)
    p_validate.set_defaults(func=cmd_validate)
    args = parser.parse_args(argv)
    try:
        return args.func(args)
    except CatalogError as exc:
        print(f"[pack-catalog] {exc}", file=sys.stderr)
        return EXIT_USAGE


if __name__ == "__main__":
    sys.exit(main())
