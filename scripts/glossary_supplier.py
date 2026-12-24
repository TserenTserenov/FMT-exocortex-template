# see WP-617 Ф4 (daily terms snapshot refresh)
"""Supplier of translation terms: refresh the graph snapshot and prepare the merge request.

Runs in .github/workflows/glossary-supplier.yml after scripts/fetch-glossary-concepts.py.
Never runs in translate-sync.yml: publication reads files only (decision D').

``refresh``
    Builds the snapshot from the gateway walk with the same filter as
    scripts/export-glossary-snapshot.py, then applies the local-glossary rules
    agreed in peer-session 2026-11-07-07:

    * a graph term whose English name differs from a local row is left out of the
      snapshot (with every concept of the same Russian name) and listed under
      ``conflict_local`` in the passport — the local row
      may be a pilot decision not yet moved to the graph, so the graph does not
      silently win; the rest of the update is not held back;
    * a local row the snapshot now covers with the same English name is removed,
      unless it is stricter than the tier the graph gives (it then only raises the tier).

    Leaves the tracked files untouched when the snapshot and local glossary are unchanged.
    An optional public coverage report always describes the current run, even in this case.
    A changed candidate must load through scripts/glossary_source.py before publication.

``changelog``
    Adds the [Unreleased] entry the changelog gate requires, referencing the merge request.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import importlib.util
import io
import json
import re
import sys
import tempfile
from collections import Counter
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path

import yaml
from glossary_source import (
    CYRILLIC_RE,
    LOCAL_DEFAULT_TIER,
    GlossaryError,
    _graph_terms,
    _key,
    load_glossary,
)

SCRIPTS = Path(__file__).resolve().parent
EXPORTER_PATH = SCRIPTS / "export-glossary-snapshot.py"
CHANGELOG_MARKER = "WP-617, #"
# GitHub rejects a pull request body over 65 536 characters; a long list is cut, the files hold the rest.
MAX_LISTED_ROWS = 100
PUBLIC_OUTCOMES = {
    "доступно переводчику": "available",
    "не прошло проверку": "failed_validation",
    "исключено политикой": "excluded_by_policy",
    "нет на входе": "absent_from_input",
}
PUBLIC_REASONS = {
    "совпадает со словарём переводчика": "consumer_match",
    "общее имя нескольких кодов": "shared_name",
    "русское имя без кириллицы": "no_cyrillic",
    "расходятся английские имена": "conflicting_english_names",
    "кода нет в данном обходе": "code_not_returned",
    "конфликт с ручным словарём": "conflict_local",
    **{
        key: key
        for key in (
            "status",
            "level",
            "domain",
            "kind",
            "not-publishable",
            "equals-code",
            "looks-like-code",
            "too-long",
        )
    },
}


def _load_exporter():
    spec = importlib.util.spec_from_file_location("export_glossary_snapshot", EXPORTER_PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


EXPORTER = _load_exporter()


class SupplierError(Exception):
    """The supplier cannot prepare a trustworthy update. Nothing is written."""


@dataclass
class Refresh:
    changed: bool
    conflicts: list[dict] = field(default_factory=list)
    body: str = ""
    # True when the conflict list is not the one the pilot was already told about.
    announce: bool = False


def read_rows(path: Path) -> list[dict[str, str]]:
    with path.open(encoding="utf-8", newline="") as handle:
        return list(csv.DictReader(handle))


def local_conflicts(included: list[dict], local_rows: list[dict[str, str]]) -> list[dict]:
    """Graph rows whose Russian name is in the local glossary under another English name."""
    # Same reading as the loader: a local row without both names is not a term and cannot conflict.
    local_en = {}
    for row in local_rows:
        ru, en = (row.get("term_ru") or "").strip(), (row.get("term_en") or "").strip()
        if ru and en:
            local_en[_key(ru)] = en
    conflicts = []
    for item in included:
        local = local_en.get(_key(item["term_ru"]))
        if local is not None and local != item["term_en"]:
            conflicts.append(
                {"code": item["code"], "term_ru": item["term_ru"], "term_en_graph": item["term_en"], "term_en_local": local}
            )
    return conflicts


def local_rows_to_drop(snapshot_rows: list[dict], local_rows: list[dict[str, str]], tier_by_level: dict) -> list[str]:
    """Russian names of local rows the snapshot now serves with the same English name and no stricter tier.

    A row with ``only_as`` stays: it is the only place that says where a homonym's name applies (WP-620 Ф6).
    """
    graph, _conflicted = _graph_terms(snapshot_rows, tier_by_level, notes=[])
    drop = []
    for row in local_rows:
        ru = (row.get("term_ru") or "").strip()
        graph_term = graph.get(_key(ru))
        if graph_term is None or graph_term.term_en != (row.get("term_en") or "").strip():
            continue
        if (row.get("only_as") or "").strip():
            continue
        tier_raw = (row.get("tier") or "").strip()
        tier = int(tier_raw) if tier_raw.isdigit() else LOCAL_DEFAULT_TIER
        if tier >= graph_term.tier:
            drop.append(ru)
    return drop


def without_local_rows(text: str, drop: list[str]) -> str:
    """Remove rows by Russian name, keeping every other line byte for byte (csv rewriting would requote them).

    Physical lines are split on newline only; the csv reader reports how many of them each record used,
    so a quoted line break or an exotic separator inside a field never leaves a fragment behind.
    """
    keys = {_key(ru) for ru in drop}
    lines = io.StringIO(text, newline="").readlines()
    reader = csv.reader(iter(lines))
    kept: list[str] = []
    consumed = 0
    for index, record in enumerate(reader):
        span = lines[consumed : reader.line_num]
        consumed = reader.line_num
        if index == 0 or not record or _key(record[0]) not in keys:
            kept.extend(span)
    kept.extend(lines[consumed:])
    return "".join(kept)


def snapshot_diff(old_rows: list[dict], new_rows: list[dict]) -> dict[str, list]:
    old = {r["code"]: r for r in old_rows}
    new = {r["code"]: r for r in new_rows}
    changed = [
        (old[c], new[c])
        for c in sorted(old.keys() & new.keys())
        if (old[c]["term_ru"], old[c]["term_en"]) != (new[c]["term_ru"], new[c]["term_en"])
    ]
    return {
        "added": [new[c] for c in sorted(new.keys() - old.keys())],
        "removed": [old[c] for c in sorted(old.keys() - new.keys())],
        "changed": changed,
    }


def _stats_line(old_meta: dict, new_meta: dict) -> str:
    old_stats, new_stats = old_meta.get("graph_stats") or {}, new_meta.get("graph_stats") or {}
    if not new_stats:
        return "Счётчики графа: нет данных."
    parts = [f"{key}: {old_stats.get(key, '—')} → {value}" for key, value in new_stats.items()]
    return "Счётчики графа (было → стало): " + "; ".join(parts) + "."


def _listed(lines: list[str]) -> list[str]:
    """First MAX_LISTED_ROWS lines of a section, then how many were left out."""
    if len(lines) <= MAX_LISTED_ROWS:
        return lines
    return lines[:MAX_LISTED_ROWS] + [f"- … и ещё {len(lines) - MAX_LISTED_ROWS} (полный список — в файлах запроса)"]


def render_body(diff: dict, conflicts: list[dict], dropped: list[str], old_meta: dict, new_meta: dict) -> str:
    lines = [
        "Ежедневное обновление снимка терминов перевода из графа понятий (WP-617 Ф4).",
        "",
        f"Снимок на {new_meta['as_of']}: терминов {old_meta.get('included', '—')} → {new_meta['included']}.",
        _stats_line(old_meta, new_meta),
        "",
    ]
    if conflicts:
        lines += ["## Требует решения", "", "Английское имя в графе расходится с ручным словарём. Понятие не вошло в снимок, перевод пока берёт имя из ручного словаря. Поправьте имя в графе или удалите строку ручного словаря — понятие войдёт в следующий снимок.", ""]
        lines += _listed(
            [f"- `{c['code']}` «{c['term_ru']}»: граф `{c['term_en_graph']}`, ручной словарь `{c['term_en_local']}`" for c in conflicts]
        )
        lines.append("")
    for title, rows in (("Появились", diff["added"]), ("Исчезли", diff["removed"])):
        if rows:
            listed = _listed([f"- `{r['code']}` «{r['term_ru']}» → {r['term_en']}" for r in rows])
            lines += [f"## {title} ({len(rows)})", ""] + listed + [""]
    if diff["changed"]:
        lines += [f"## Изменились ({len(diff['changed'])})", ""]
        lines += _listed(
            [f"- `{new['code']}` «{old['term_ru']}» → {old['term_en']} ⇒ «{new['term_ru']}» → {new['term_en']}" for old, new in diff["changed"]]
        )
        lines.append("")
    if dropped:
        lines += [f"## Убрано из ручного словаря ({len(dropped)})", "", "Граф даёт то же английское имя и не мягче по проверке.", ""]
        lines += _listed([f"- «{ru}»" for ru in dropped]) + [""]
    lines.append("Слияние — решение приёмщика; без него перевод продолжает работать на прежнем снимке.")
    lines.append(
        "Если после слияния другого запроса этот стал конфликтным, запустите задание вручную (Run workflow): "
        "оно пересоберёт ветку от свежего main."
    )
    return "\n".join(lines) + "\n"


def _staged_manifest(manifest: dict, staged_snapshot: Path, staged_local: Path) -> dict:
    return {
        **manifest,
        "glossary": {
            **manifest["glossary"],
            "snapshot": staged_snapshot.name,
            "local": staged_local.name,
        },
    }


@dataclass(frozen=True)
class RunCoverageOutput:
    path: Path
    run_id: int
    run_attempt: int

    def write(self, decisions: list[dict], meta: dict) -> None:
        if min(self.run_id, self.run_attempt) < 1:
            raise SupplierError("coverage run id and attempt must be positive integers")
        as_of = meta["as_of"]
        if not re.fullmatch(
            r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(?:\.[0-9]+)?(?:Z|[+-][0-9]{2}:[0-9]{2})",
            as_of,
        ):
            raise SupplierError("coverage needs an ISO 8601 timestamp with a timezone")
        datetime.fromisoformat(as_of)
        rows = []
        for decision in decisions:
            # Explicit public vocabulary: future exporter diagnostics may contain raw data.
            try:
                outcome = PUBLIC_OUTCOMES[decision["result"]]
                reason = PUBLIC_REASONS[decision["reason"]]
            except KeyError as exc:
                raise SupplierError(
                    "coverage produced an unsupported public disposition"
                ) from exc
            rows.append(
                {"code": decision["code"], "outcome": outcome, "reason": reason}
            )
        report = {
            "schema": "glossary-run-coverage/1",
            "run_id": self.run_id,
            "run_attempt": self.run_attempt,
            "as_of": as_of,
            "input_sha256": meta["input_sha256"],
            "snapshot_sha256": meta["output_sha256"],
            "rows": rows,
        }
        with tempfile.TemporaryDirectory(dir=self.path.parent) as tmp:
            staged = Path(tmp) / "coverage.json"
            staged.write_text(
                json.dumps(report, ensure_ascii=False, indent=2) + "\n",
                encoding="utf-8",
            )
            staged.replace(self.path)


def refresh(
    root: Path,
    payload: dict,
    allowlist_path: Path,
    announced_meta: dict | None = None,
    *,
    coverage_output: RunCoverageOutput | None = None,
) -> Refresh:
    """Rebuild snapshot and local glossary; write them only if they changed and still load.

    ``announced_meta`` is the passport the pilot last saw in an open merge request; without it, main's.
    """
    manifest = yaml.safe_load((root / "translation-manifest.yaml").read_text(encoding="utf-8"))
    cfg = manifest["glossary"]
    snapshot_path, local_path = root / cfg["snapshot"], root / cfg["local"]
    meta_path = snapshot_path.with_suffix(".meta.json")
    tier_by_level = {str(k): int(v) for k, v in cfg["tier_by_level"].items()}

    old_rows = read_rows(snapshot_path)
    old_meta = json.loads(meta_path.read_text(encoding="utf-8"))
    # newline="": the local file keeps its own line endings (the template file is CRLF).
    with local_path.open(encoding="utf-8", newline="") as handle:
        local_text = handle.read()
    local_rows = read_rows(local_path)

    allowlist = EXPORTER.load_allowlist(allowlist_path)
    included, excluded, as_of = EXPORTER.build_rows(payload, allowlist)
    conflicts = local_conflicts(included, local_rows)
    # The whole Russian name waits for the pilot, not only the disagreeing concept: a second concept with the
    # same name and the local English would make the local row a duplicate the loader refuses.
    conflict_keys = {_key(c["term_ru"]) for c in conflicts}
    held = [item for item in included if _key(item["term_ru"]) in conflict_keys]
    included = [item for item in included if _key(item["term_ru"]) not in conflict_keys]
    if held:
        excluded["conflict-local"] += len(held)
    meta = EXPORTER.build_meta(payload, included, excluded, as_of, allowlist_path)
    if conflicts:
        meta["conflict_local"] = conflicts

    dropped = local_rows_to_drop(included, local_rows, tier_by_level)
    new_local_text = without_local_rows(local_text, dropped)
    announce = bool(conflicts) and conflicts != (announced_meta or old_meta).get("conflict_local", [])
    # Staged next to the target: os.replace cannot cross filesystems.
    with tempfile.TemporaryDirectory(dir=snapshot_path.parent) as tmp:
        staged = Path(tmp) / snapshot_path.name
        staged_local = Path(tmp) / local_path.name
        EXPORTER.write_snapshot(included, meta, staged)
        with staged_local.open("w", encoding="utf-8", newline="") as handle:
            handle.write(new_local_text)
        # A new conflict may leave the snapshot rows untouched (the concept never was in it);
        # it still has to reach the pilot, so a changed conflict list is a change too.
        unchanged = (
            staged.read_bytes() == snapshot_path.read_bytes()
            and new_local_text == local_text
            and conflicts == old_meta.get("conflict_local", [])
        )
        manifest_next = _staged_manifest(manifest, staged, staged_local)
        if coverage_output is not None:
            # Only codes already public or selected by the verified public snapshot may leave the runner.
            configured = cfg.get("expected_public_codes", [])
            if not isinstance(configured, list) or any(
                not isinstance(code, str)
                or not re.fullmatch(r"[\w-]+(?:\.[\w-]+)+", code)
                for code in configured
            ):
                raise SupplierError(
                    "expected_public_codes must be a list of public concept codes"
                )
            expected = (
                set(configured)
                .union(row["code"] for row in old_rows)
                .union(row["code"] for row in included)
            )
            decisions = _coverage_rows(
                manifest_next, staged.parent, sorted(expected), payload, allowlist_path
            )
            coverage_output.write(decisions, meta)
        if unchanged:
            return Refresh(changed=False, conflicts=conflicts)
        if coverage_output is None:
            load_glossary(manifest_next, staged.parent)
        staged.replace(snapshot_path)
        staged.with_suffix(".meta.json").replace(meta_path)
        staged_local.replace(local_path)

    body = render_body(snapshot_diff(old_rows, included), conflicts, dropped, old_meta, meta)
    return Refresh(changed=True, conflicts=conflicts, body=body, announce=announce)


def add_changelog_entry(text: str, pr: int) -> str:
    """Insert the supplier entry under [Unreleased] → ### Changed; unchanged if already there."""
    # The three sub-bullets are the handoff fields required by scripts/check-changelog-fields.py
    # (Changelog Gate, WP-529 Ф252); need 93 is the one the translation glossary entries already use.
    entry = (
        "- [optional] Снимок терминов графа понятий для перевода шаблона на английский обновлён "
        f"поставщиком терминов перевода (`translation/glossary-snapshot.csv`; {CHANGELOG_MARKER}{pr}).\n"
        "  - Цель: 93 · Результат: служебное — словарь перевода обновлён из графа понятий; "
        "у пользователя шаблона поведение не меняется\n"
        "  - Как проверить: `python3 -m pytest scripts/tests/test_glossary_source.py` проходит на ветке запроса; "
        f"разница по терминам — в описании запроса #{pr}\n"
        f"  - Как откатить: не сливать запрос #{pr} или git revert его слияния; "
        "перевод продолжает работать на прежнем снимке\n"
    )
    lines = text.splitlines(keepends=True)
    start = next((i for i, line in enumerate(lines) if line.startswith("## [Unreleased]")), None)
    if start is None:
        raise SupplierError("CHANGELOG.md has no [Unreleased] section")
    end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("## [")), len(lines))
    if any(f"{CHANGELOG_MARKER}{pr})" in line for line in lines[start:end]):
        return text
    changed_at = next((i for i in range(start + 1, end) if lines[i].rstrip("\n") == "### Changed"), None)
    if changed_at is None:
        return "".join(lines[: start + 1] + ["\n", "### Changed\n", "\n", entry] + lines[start + 1 :])
    return "".join(lines[: changed_at + 1] + ["\n", entry] + lines[changed_at + 1 :])


# Fixed tags for a public run log: the message itself may carry an unpublished name or code.
_PUBLIC_REASONS = (
    ("канарейки нет на входе", "canary-missing"),
    ("канарейка попала", "canary-included"),
    ("противоречивые имена у кода", "code-contradiction"),
    ("несколько версий", "rules-versions"),
    ("не осталось ни одной", "nothing-public"),
    ("пустой список строк", "empty-walk"),
    ("отметки снимка", "no-as-of"),
    ("lists «", "local-duplicate"),
    ("conflicting English names; resolve", "graph-homonym-vs-local"),
    ("remove it from the local glossary", "local-repeats-graph"),
    ("differs from graph", "local-differs-from-graph"),
    ("glossary.tier_by_level", "unknown-level"),
    ("eligible input code missing", "eligible-code-missing"),
    ("does not match the snapshot passport", "passport-mismatch"),
)
# Reject reasons of the exporter (classify_row) are a closed vocabulary of field names and tokens.
_REJECT_REASON = re.compile(r"^строка (.*): ([a-z][a-z_:,-]*)$", re.S)
_PUBLIC_CODE = re.compile(r"[\w-]+(?:\.[\w-]+)+")


def public_reason(exc: Exception) -> str:
    """Name the failure for the public log without echoing any part of the input."""
    text = str(exc)
    reject = _REJECT_REASON.match(text)
    if isinstance(exc, EXPORTER.SnapshotError) and reject:
        code, reason = reject.groups()
        # classify_row checks the English name only after the row passed every public filter
        # (status, level, domain, kind, publishable): its code would be in the public snapshot.
        if reason.startswith("english:") and _PUBLIC_CODE.fullmatch(code):
            return f"row-rejected:{reason} code={code}"
        return f"row-rejected:{reason}"
    for needle, tag in _PUBLIC_REASONS:
        if needle in text:
            return tag
    return f"{type(exc).__name__}:unclassified"


def _cmd_refresh(args: argparse.Namespace) -> int:
    try:
        payload = json.loads(args.input.read_text(encoding="utf-8"))
        announced = None
        if args.announced_meta and args.announced_meta.is_file():
            announced = json.loads(args.announced_meta.read_text(encoding="utf-8"))
        coverage_output = None
        coverage_args = (args.coverage_out, args.run_id, args.run_attempt)
        if any(value is not None for value in coverage_args):
            if any(value is None for value in coverage_args):
                raise SupplierError(
                    "--coverage-out, --run-id and --run-attempt must be given together"
                )
            coverage_output = RunCoverageOutput(*coverage_args)
        result = refresh(
            args.root,
            payload,
            args.allowlist,
            announced,
            coverage_output=coverage_output,
        )
    except (
        OSError,
        ValueError,
        TypeError,
        LookupError,
        AttributeError,
        yaml.YAMLError,
        EXPORTER.SnapshotError,
        GlossaryError,
        SupplierError,
    ) as exc:
        if args.coverage_out is None:
            print(f"glossary-supplier: {exc}", file=sys.stderr)
        else:
            # Exporter/loader exceptions may contain the raw name or code of an unpublished concept.
            print(
                "glossary-supplier: refresh failed; no run coverage can be published",
                f"(reason: {public_reason(exc)})",
                file=sys.stderr,
            )
        return 2
    if result.changed:
        args.body_out.write_text(result.body, encoding="utf-8")
    print(f"changed={'true' if result.changed else 'false'}")
    print(f"conflicts={len(result.conflicts)}")
    print(f"announce={'true' if result.announce else 'false'}")
    return 0


def _input_dispositions(
    payload: dict,
    meta: dict,
    allowlist_path: Path,
    snapshot: dict,
    local_rows: list[dict],
) -> dict:
    """Classify only a walk corresponding to the accepted snapshot."""
    rows = payload["rows"]
    if "input_sha256" not in meta:
        raise SupplierError(
            "legacy passport has no input checksum; omit --input for snapshot-only coverage"
        )
    if (
        not isinstance(rows, list)
        or payload["as_of"] != meta["as_of"]
        or len(rows) != meta["input_rows"]
        or EXPORTER.input_digest(rows) != meta["input_sha256"]
        or hashlib.sha256(allowlist_path.read_bytes()).hexdigest()
        != meta["allowlist_sha256"]
    ):
        raise SupplierError(
            "input walk or allowlist does not match the snapshot passport"
        )
    allowlist = EXPORTER.load_allowlist(allowlist_path)
    included, _, _ = EXPORTER.build_rows(payload, allowlist)
    conflicts = local_conflicts(included, local_rows)
    if conflicts != meta.get("conflict_local", []):
        raise SupplierError(
            "input and local glossary do not reproduce the conflict decisions in the passport"
        )
    held = {_key(item["term_ru"]) for item in conflicts}
    projected = {
        row["code"]: row for row in included if _key(row["term_ru"]) not in held
    }
    if projected != snapshot:
        raise SupplierError(
            "input and local conflict decisions do not reproduce the published snapshot"
        )
    dispositions = {}
    for row in rows:
        action, reason = EXPORTER.classify_row(row, allowlist)
        if not isinstance(row, dict) or not isinstance(row.get("code"), str):
            raise SupplierError("input contains a row without an identifiable code")
        value = (action, reason, row.get("name_ru"), row.get("name_en"))
        if row["code"] in dispositions and dispositions[row["code"]] != value:
            raise SupplierError("input contains conflicting rows for the same code")
        dispositions[row["code"]] = value
    return dispositions


def coverage_rows(
    root: Path, expected: list[str] | None, payload: dict | None, allowlist: Path
) -> list[dict]:
    manifest = yaml.safe_load(
        (root / "translation-manifest.yaml").read_text(encoding="utf-8")
    )
    return _coverage_rows(manifest, root, expected, payload, allowlist)


def _coverage_rows(
    manifest: dict,
    root: Path,
    expected: list[str] | None,
    payload: dict | None,
    allowlist: Path,
) -> list[dict]:
    path = root / manifest["glossary"]["snapshot"]
    meta = json.loads(path.with_suffix(".meta.json").read_text(encoding="utf-8"))
    if hashlib.sha256(path.read_bytes()).hexdigest() != meta["output_sha256"]:
        raise SupplierError("snapshot checksum differs from its passport")
    snapshot = {row["code"]: row for row in read_rows(path)}
    if len(snapshot) != meta["included"]:
        raise SupplierError("snapshot concept count differs from its passport")
    conflicts = meta.get("conflict_local", [])
    held = {_key(item["term_ru"]) for item in conflicts}
    held_codes = {item["code"] for item in conflicts}
    incoming = (
        _input_dispositions(
            payload,
            meta,
            allowlist,
            snapshot,
            read_rows(root / manifest["glossary"]["local"]),
        )
        if payload is not None
        else None
    )
    consumer = {
        _key(term.term_ru): term.term_en for term in load_glossary(manifest, root).terms
    }
    names = Counter(_key(row["term_ru"]) for row in snapshot.values())
    result = []
    for code in sorted(snapshot if expected is None else set(expected)):
        row = snapshot.get(code)
        ru, en = (row["term_ru"], row["term_en"]) if row is not None else ("", "")
        if row is not None:
            if not CYRILLIC_RE.search(ru):
                status, reason = "не прошло проверку", "русское имя без кириллицы"
            elif consumer.get(_key(ru)) != en:
                status, reason = "не прошло проверку", "расходятся английские имена"
            else:
                status = "доступно переводчику"
                reason = (
                    "общее имя нескольких кодов"
                    if names[_key(ru)] > 1
                    else "совпадает со словарём переводчика"
                )
        elif incoming is None and code in held_codes:
            status, reason = "исключено политикой", "конфликт с ручным словарём"
        elif incoming is None:
            status, reason = "не установлено", "нет в снимке, вход обхода не приложен"
        elif code not in incoming:
            status, reason = "нет на входе", "кода нет в данном обходе"
        else:
            action, detail, raw_ru, _ = incoming[code]
            if action == "include" and _key(raw_ru) in held:
                status, reason = "исключено политикой", "конфликт с ручным словарём"
            elif action == "include":
                raise SupplierError(
                    f"eligible input code missing from snapshot: {code}"
                )
            else:
                status = (
                    "исключено политикой"
                    if action == "exclude"
                    else "не прошло проверку"
                )
                reason = detail
        result.append(
            {
                "code": code,
                "term_ru": ru,
                "term_en": en,
                "result": status,
                "reason": reason,
                "as_of": meta["as_of"],
            }
        )
    return result


def _cmd_coverage(args: argparse.Namespace) -> int:
    try:
        expected = None
        if args.expected:
            expected = [
                c.strip()
                for c in args.expected.read_text(encoding="utf-8").splitlines()
                if c.strip()
            ]
        payload = (
            json.loads(args.input.read_text(encoding="utf-8")) if args.input else None
        )
        rows = coverage_rows(
            args.root,
            expected,
            payload,
            args.root / "translation/glossary-snapshot-allowlist.yaml",
        )
    except (
        OSError,
        ValueError,
        KeyError,
        TypeError,
        yaml.YAMLError,
        EXPORTER.SnapshotError,
        GlossaryError,
        SupplierError,
    ) as exc:
        print(f"glossary-supplier: {exc}", file=sys.stderr)
        return 2
    writer = csv.DictWriter(
        sys.stdout,
        fieldnames=("code", "term_ru", "term_en", "result", "reason", "as_of"),
        lineterminator="\n",
    )
    writer.writeheader()
    writer.writerows(rows)
    return 0


def _cmd_changelog(args: argparse.Namespace) -> int:
    path = args.root / "CHANGELOG.md"
    try:
        path.write_text(
            add_changelog_entry(path.read_text(encoding="utf-8"), args.pr),
            encoding="utf-8",
        )
    except (OSError, SupplierError) as exc:
        print(f"glossary-supplier: {exc}", file=sys.stderr)
        return 2
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Поставщик терминов перевода (WP-617 Ф4)")
    parser.add_argument("--root", type=Path, default=SCRIPTS.parent)
    sub = parser.add_subparsers(dest="command", required=True)
    p_refresh = sub.add_parser("refresh", help="обновить снимок и ручной словарь, описать разницу")
    p_refresh.add_argument("--input", required=True, type=Path, help="вывод fetch-glossary-concepts.py")
    p_refresh.add_argument("--allowlist", type=Path, default=SCRIPTS.parent / "translation" / "glossary-snapshot-allowlist.yaml")
    p_refresh.add_argument("--body-out", required=True, type=Path)
    p_refresh.add_argument(
        "--coverage-out", type=Path, help="JSON с публичными результатами этого прогона"
    )
    p_refresh.add_argument("--run-id", type=int, help="GitHub Actions run ID")
    p_refresh.add_argument("--run-attempt", type=int, help="GitHub Actions run attempt")
    p_refresh.add_argument(
        "--announced-meta", type=Path, help="паспорт снимка из открытого запроса: о его конфликтах пилот уже знает"
    )
    p_refresh.set_defaults(handler=_cmd_refresh)
    p_coverage = sub.add_parser("coverage", help="поимённый отчёт покрытия CSV в stdout")
    p_coverage.add_argument("--expected", type=Path, help="ожидаемые коды, один на строку (по умолчанию — опубликованные)")
    p_coverage.add_argument("--input", type=Path, help="сохранённый проверенный обход именно этого снимка")
    p_coverage.set_defaults(handler=_cmd_coverage)
    p_log = sub.add_parser("changelog", help="добавить запись [Unreleased] со ссылкой на запрос")
    p_log.add_argument("--pr", required=True, type=int)
    p_log.set_defaults(handler=_cmd_changelog)
    args = parser.parse_args(argv)
    return args.handler(args)


if __name__ == "__main__":
    sys.exit(main())
