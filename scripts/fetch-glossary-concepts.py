#!/usr/bin/env python3
"""Обойти инструмент concept_list через шлюз и записать вход для export-glossary-snapshot.py (WP-5 Ф67).

Вход через общий шлюз (WP-560 Ф19): токен машинного клиента `mch_template-glossary-exporter.<секрет>`
читается из переменной окружения GLOSSARY_EXPORTER_MACHINE_TOKEN. Шлюз сам проверяет токен, не пересылает
его сервису знаний и подписывает вызов concept_list своим сервисным ключом.
После обхода проверяются контрольные коды из эталона (inbox/WP-617/f67-nabor-priemki-shluza.md)
и полнота: число строк равно concepts - hidden_by_closed_sources_count из graph_stats.
Расхождение — обход повторяется (граф мог измениться), после исчерпания попыток файл не пишется.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import urllib.request
from collections.abc import Callable
from pathlib import Path

ENDPOINT = "https://mcp.aisystant.com/mcp"
TOKEN_ENV = "GLOSSARY_EXPORTER_MACHINE_TOKEN"
# Gateway-facing tool names: the knowledge backend's tools carry the "knowledge_" prefix there.
CONCEPT_LIST_TOOL = "knowledge_concept_list"
GRAPH_STATS_TOOL = "knowledge_graph_stats"
# Край Cloudflare отдаёт 403 запросам без собственного User-Agent.
USER_AGENT = "iwe-glossary-exporter/1"
PAGE_LIMIT = 500
MAX_ATTEMPTS = 3
RULES_VERSION = "name-en-publishable/1"

# Эталон набора приёмки: код -> (name_en, name_en_publishable) либо None, если в графе его нет.
CONTROLS: dict[str, tuple[str | None, bool] | None] = {
    # ZP.1 and MIM.M.024 are hidden by the gateway allow-list: ZP was never listed (2026-12-14,
    # knowledge-mcp 3bcf42b) and PACK-MIM was removed by owner decision (2026-12-20, 77ee892).
    # Owner decision 2026-12-24 (WP-596 Ф16): keep both hidden, so both are absent controls.
    "ZP.1": None,
    "U.Entity": ("Entity", True),
    "ECO.FM.001": ("ECO.FM.001", True),
    "MIM.M.024": None,
    # ECO.PRIN.001 was absent while the graph stood still (2026-09-04..11-09); it is a public
    # PACK-ecosystem concept and has been indexed since 2026-11-10 (WP-620 Ф3).
    "ECO.PRIN.001": ("Intelligence Development Ecosystem Principles", True),
    # Absent control: a code of the closed PACK-agent-rules that must never be visible here.
    "AR.D.005": None,
}

Transport = Callable[[dict], dict]


class FetchError(Exception):
    """Обход не дал проверенного входа. Файл не пишется."""


class WalkError(FetchError):
    """Обход страниц сорвался (курсор, потолок страниц); граф мог измениться во время обхода — обход повторяется."""


def http_transport(token: str, endpoint: str = ENDPOINT) -> Transport:
    def post(payload: dict) -> dict:
        request = urllib.request.Request(
            endpoint,
            data=json.dumps(payload).encode("utf-8"),
            headers={
                "Content-Type": "application/json",
                "Accept": "application/json",
                "Authorization": f"Bearer {token}",
                "User-Agent": USER_AGENT,
            },
            method="POST",
        )
        with urllib.request.urlopen(request, timeout=120) as response:
            return json.loads(response.read().decode("utf-8"))

    return post


def call_tool(post: Transport, name: str, arguments: dict) -> dict:
    response = post(
        {"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": name, "arguments": arguments}}
    )
    if response.get("error"):
        # The run log of this repository is public: the gateway's text is not echoed, only its error code.
        raise FetchError(f"{name}: ошибка шлюза (код {response['error'].get('code', 'нет')})")
    result = response["result"]
    if result.get("isError"):
        # Same rule as above: the gateway's refusal text is not echoed into the public run log.
        raise FetchError(f"{name}: шлюз отказал в вызове")
    return json.loads(result["content"][0]["text"])


def page_ceiling(stats: dict) -> int:
    """Most pages a full walk may take: expected rows from graph_stats plus slack for growth mid-walk."""
    expected_rows = stats["concepts"] - stats["hidden_by_closed_sources_count"]
    return -(-expected_rows // PAGE_LIMIT) + 2


def walk_pages(post: Transport, max_pages: int) -> tuple[list[dict], str]:
    rows: list[dict] = []
    as_of = ""
    after_id = 0
    for _ in range(max_pages):
        page = call_tool(post, CONCEPT_LIST_TOOL, {"after_id": after_id, "limit": PAGE_LIMIT})
        rows.extend(page["rows"])
        as_of = page["as_of"]
        next_after_id = page["next_after_id"]
        if next_after_id is None:
            return rows, as_of
        if not isinstance(next_after_id, int) or isinstance(next_after_id, bool):
            raise WalkError(f"курсор обхода не число: {type(next_after_id).__name__}")
        # A cursor that does not move forward would loop forever over the same page.
        if next_after_id <= after_id:
            raise WalkError(f"курсор обхода не растёт: after_id={after_id}, next_after_id={next_after_id}")
        after_id = next_after_id
    raise WalkError(f"обход не закончился за {max_pages} страниц")


def check_controls(rows: list[dict]) -> None:
    by_code = {row["code"]: row for row in rows}
    for code, expected in CONTROLS.items():
        row = by_code.get(code)
        if expected is None:
            if row is not None:
                raise FetchError(f"контрольный код {code} виден через шлюз, а в эталоне его нет")
            continue
        if row is None:
            raise FetchError(f"контрольный код {code} не виден через шлюз")
        name_en, publishable = expected
        got = (row["name_en"], row["name_en_publishable"])
        if got != (name_en, publishable):
            raise FetchError(f"контрольный код {code}: ожидалось {expected}, получено {got}")
    versions = {row["name_en_publishable_rules_version"] for row in rows}
    if versions != {RULES_VERSION}:
        raise FetchError(f"версии правил в обходе: {sorted(map(str, versions))}, ожидалась {RULES_VERSION}")


def completeness_error(rows: list[dict], stats: dict) -> str | None:
    expected_rows = stats["concepts"] - stats["hidden_by_closed_sources_count"]
    expected_publishable = stats["name_en_publishable_count"] - stats["name_en_publishable_hidden_count"]
    publishable = sum(1 for row in rows if row["name_en_publishable"] is True)
    if len(rows) != expected_rows or publishable != expected_publishable:
        return (
            f"строк {len(rows)} вместо {expected_rows}, публикуемых {publishable} вместо {expected_publishable}"
        )
    return None


def fetch_payload(post: Transport) -> dict:
    last_error = ""
    for _ in range(MAX_ATTEMPTS):
        stats_before = call_tool(post, GRAPH_STATS_TOOL, {})
        try:
            rows, as_of = walk_pages(post, page_ceiling(stats_before))
        except WalkError as exc:
            last_error = str(exc)
            continue
        check_controls(rows)
        stats_after = call_tool(post, GRAPH_STATS_TOOL, {})
        last_error = completeness_error(rows, stats_before) or completeness_error(rows, stats_after) or ""
        if not last_error:
            return {
                "as_of": as_of,
                # Informational passport counters (not a gate). Only what the public filter lets through:
                # the totals would reveal the size of the closed sources, and this repository is public.
                "graph_stats": {
                    "visible_concepts": stats_after["concepts"] - stats_after["hidden_by_closed_sources_count"],
                    "visible_publishable": stats_after["name_en_publishable_count"]
                    - stats_after["name_en_publishable_hidden_count"],
                },
                "rows": [{**{k: v for k, v in row.items() if k != "name"}, "name_ru": row["name"]} for row in rows],
            }
    raise FetchError(f"снимок неполный после {MAX_ATTEMPTS} обходов: {last_error}")


def public_reason(exc: Exception) -> str:
    """Name a failed walk for the public run summary without echoing gateway text or closed-source data.

    Control codes are listed in this public file, and row counts are the visible side the snapshot
    passport already publishes; anything else is reduced to the exception class.
    """
    text = str(exc)
    for code in CONTROLS:
        if f"контрольный код {code} виден" in text:
            return f"control-visible:{code}"
        if f"контрольный код {code} не виден" in text:
            return f"control-missing:{code}"
        if f"контрольный код {code}:" in text:
            return f"control-changed:{code}"
    incomplete = re.search(r"строк (\d+) вместо (\d+), публикуемых (\d+) вместо (\d+)", text)
    if incomplete:
        rows, expected, publishable, expected_publishable = incomplete.groups()
        return f"incomplete: rows {rows} of {expected}, publishable {publishable} of {expected_publishable}"
    gateway = re.search(r"ошибка шлюза \(код (-?\d+|нет)\)", text)
    if gateway:
        return f"gateway-error:{gateway.group(1)}"
    for needle, tag in (
        ("шлюз отказал", "gateway-refused"),
        ("курсор обхода", "cursor"),
        ("обход не закончился", "page-ceiling"),
        ("версии правил", "rules-version"),
    ):
        if needle in text:
            return tag
    return f"{type(exc).__name__}:unclassified"


def report_public_reason(exc: Exception) -> None:
    """The workflow keeps this script's output off the public log; the step summary gets the reason tag."""
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as handle:
            handle.write(f"Glossary walk failed: {public_reason(exc)}\n")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Обход concept_list для выгрузки снимка терминов")
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args(argv)
    token = os.environ.get(TOKEN_ENV, "")
    if not token:
        print(f"fetch-glossary-concepts: нет переменной {TOKEN_ENV}", file=sys.stderr)
        return 2
    try:
        payload = fetch_payload(http_transport(token))
    except (FetchError, OSError, KeyError, ValueError) as exc:
        print(f"fetch-glossary-concepts: {exc}", file=sys.stderr)
        report_public_reason(exc)
        return 2
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(payload, ensure_ascii=False), encoding="utf-8")
    print(f"rows={len(payload['rows'])} as_of={payload['as_of']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
