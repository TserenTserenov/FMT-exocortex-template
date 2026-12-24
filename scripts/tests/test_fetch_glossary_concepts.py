"""Обход concept_list: страницы, контрольные коды, сверка полноты, повтор обхода."""

from __future__ import annotations

import importlib.util
import json
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts" / "fetch-glossary-concepts.py"


def load():
    spec = importlib.util.spec_from_file_location("fetch_glossary_concepts", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


MOD = load()
VERSION = "name-en-publishable/1"


def concept(id_, code, name_en, publishable, **extra):
    return {
        "id": id_,
        "code": code,
        "name": f"Понятие {id_}",
        "level": "pack",
        "domain": "DP",
        "status": "active",
        "name_en": name_en,
        "name_en_status_raw": "ok",
        "name_en_publishable": publishable,
        "name_en_publishable_rules_version": VERSION,
        **extra,
    }


def control_rows():
    return [
        concept(2, "U.Entity", "Entity", True),
        concept(3, "ECO.FM.001", "ECO.FM.001", True),
        concept(5, "ECO.PRIN.001", "Intelligence Development Ecosystem Principles", True),
    ]


def stats_for(rows, **override):
    stats = {
        "concepts": len(rows) + 2,
        "hidden_by_closed_sources_count": 2,
        "name_en_publishable_count": sum(r["name_en_publishable"] for r in rows) + 1,
        "name_en_publishable_hidden_count": 1,
    }
    stats.update(override)
    return stats


class FakeGateway:
    """Шлюз в памяти: отдаёт страницы по after_id и счётчики graph_stats."""

    def __init__(self, rows, stats_sequence):
        self.rows = rows
        self.stats_sequence = list(stats_sequence)
        self.list_calls = 0

    def __call__(self, payload):
        name = payload["params"]["name"]
        args = payload["params"]["arguments"]
        if name == MOD.GRAPH_STATS_TOOL:
            body = self.stats_sequence.pop(0) if len(self.stats_sequence) > 1 else self.stats_sequence[0]
        else:
            self.list_calls += 1
            limit = args["limit"]
            rest = [r for r in self.rows if r["id"] > args["after_id"]]
            page = rest[:limit]
            body = {
                "as_of": "2026-11-01T20:00:00.000Z",
                "rows": page,
                "next_after_id": page[-1]["id"] if len(rest) > limit else None,
            }
        return {"result": {"content": [{"text": json.dumps(body)}]}}


def test_payload_walks_all_pages_and_renames_name_to_name_ru(monkeypatch):
    monkeypatch.setattr(MOD, "PAGE_LIMIT", 2)
    rows = control_rows() + [concept(6, "DP.M.1", "Method", True), concept(7, "DP.M.2", "Role", True)]
    gateway = FakeGateway(rows, [stats_for(rows)])
    result = MOD.fetch_payload(gateway)
    assert gateway.list_calls == 3
    assert [r["code"] for r in result["rows"]] == ["U.Entity", "ECO.FM.001", "ECO.PRIN.001", "DP.M.1", "DP.M.2"]
    assert result["rows"][0]["name_ru"] == "Понятие 2"
    assert all("name" not in r for r in result["rows"])
    assert result["as_of"] == "2026-11-01T20:00:00.000Z"


def test_payload_carries_graph_counters_for_the_passport():
    rows = control_rows()
    result = MOD.fetch_payload(FakeGateway(rows, [stats_for(rows)]))
    # Only what the public filter lets through: totals would reveal the size of the closed sources.
    assert result["graph_stats"] == {"visible_concepts": len(rows), "visible_publishable": 3}
    assert "hidden_by_closed_sources_count" not in json.dumps(result)


class StuckCursorGateway(FakeGateway):
    """Answers every concept_list page with the same cursor — a gateway bug that would loop forever."""

    def __call__(self, payload):
        if payload["params"]["name"] == MOD.GRAPH_STATS_TOOL:
            return super().__call__(payload)
        self.list_calls += 1
        body = {"as_of": "2026-11-01T20:00:00.000Z", "rows": self.rows[:1], "next_after_id": 1}
        return {"result": {"content": [{"text": json.dumps(body)}]}}


def test_cursor_that_does_not_grow_stops_the_walk():
    rows = control_rows()
    gateway = StuckCursorGateway(rows, [stats_for(rows)])
    with pytest.raises(MOD.FetchError, match="курсор обхода не растёт"):
        MOD.fetch_payload(gateway)
    assert gateway.list_calls == 2 * MOD.MAX_ATTEMPTS  # each attempt stops at the second page


def test_walk_longer_than_the_graph_allows_stops(monkeypatch):
    monkeypatch.setattr(MOD, "PAGE_LIMIT", 1)
    rows = control_rows() + [concept(i, f"DP.M.{i}", f"Term {i}", True) for i in range(5, 15)]
    # graph_stats claims 2 visible rows → ceiling 4 pages, the walk needs 14.
    gateway = FakeGateway(rows, [stats_for(rows, concepts=4)])
    with pytest.raises(MOD.FetchError, match="не закончился за 4 страниц"):
        MOD.fetch_payload(gateway)
    assert gateway.list_calls == 4 * MOD.MAX_ATTEMPTS  # a walk cut by the ceiling is retried like a changed graph


def test_missing_row_gives_incomplete_snapshot_after_all_attempts():
    rows = control_rows()
    gateway = FakeGateway(rows, [stats_for(rows, concepts=len(rows) + 3)])
    with pytest.raises(MOD.FetchError, match="неполный"):
        MOD.fetch_payload(gateway)
    assert gateway.list_calls == MOD.MAX_ATTEMPTS


def test_walk_is_repeated_when_graph_changed_between_attempts(monkeypatch):
    rows = control_rows()
    good = stats_for(rows)
    bad = stats_for(rows, concepts=good["concepts"] + 1)
    # попытка 1: до обхода счётчик устарел; попытка 2: до и после совпадают
    gateway = FakeGateway(rows, [bad, bad, good, good])
    result = MOD.fetch_payload(gateway)
    assert len(result["rows"]) == len(rows)
    assert gateway.list_calls == 2


def test_changed_control_row_stops_without_payload():
    rows = control_rows()
    rows[0] = concept(2, "U.Entity", "Entity v2", True)
    with pytest.raises(MOD.FetchError, match="U.Entity"):
        MOD.fetch_payload(FakeGateway(rows, [stats_for(rows)]))


@pytest.mark.parametrize("code", ["ZP.1", "MIM.M.024"])
def test_hidden_control_seen_stops(code):
    # Both stay hidden by the owner decision of 2026-12-24 (WP-596 Ф16): seeing one means the allow-list changed.
    rows = control_rows() + [concept(9, code, "Name", True)]
    with pytest.raises(MOD.FetchError, match=code):
        MOD.fetch_payload(FakeGateway(rows, [stats_for(rows)]))


def test_control_visible_in_graph_but_absent_in_etalon_stops():
    rows = control_rows() + [concept(9, "AR.D.005", "Principle", True)]
    with pytest.raises(MOD.FetchError, match="AR.D.005"):
        MOD.fetch_payload(FakeGateway(rows, [stats_for(rows)]))


def test_unexpected_rules_version_stops():
    rows = control_rows()
    rows[0] = concept(2, "U.Entity", "Entity", True, name_en_publishable_rules_version="name-en-publishable/2")
    with pytest.raises(MOD.FetchError, match="версии правил"):
        MOD.fetch_payload(FakeGateway(rows, [stats_for(rows)]))


def test_gateway_error_is_reported_with_tool_name():
    def failing(payload):
        return {"error": {"code": -32001, "message": "internal detail that must not reach a public log"}}

    with pytest.raises(MOD.FetchError, match=r"knowledge_graph_stats: ошибка шлюза \(код -32001\)") as caught:
        MOD.fetch_payload(failing)
    assert "internal detail" not in str(caught.value)


def test_cli_without_secret_writes_nothing(tmp_path: Path, monkeypatch, capsys):
    monkeypatch.delenv(MOD.TOKEN_ENV, raising=False)
    out = tmp_path / "payload.json"
    assert MOD.main(["--output", str(out)]) == 2
    assert not out.exists()
    assert MOD.TOKEN_ENV in capsys.readouterr().err


@pytest.mark.parametrize("cursor", ["5", 5.5, True, {"id": 5}])
def test_cursor_that_is_not_an_integer_is_a_walk_error_not_a_traceback(cursor):
    rows = control_rows()

    class OddCursor(FakeGateway):
        def __call__(self, payload):
            if payload["params"]["name"] == MOD.GRAPH_STATS_TOOL:
                return super().__call__(payload)
            body = {"as_of": "2026-11-01T20:00:00.000Z", "rows": self.rows[:1], "next_after_id": cursor}
            return {"result": {"content": [{"text": json.dumps(body)}]}}

    with pytest.raises(MOD.FetchError, match="курсор обхода не число"):
        MOD.fetch_payload(OddCursor(rows, [stats_for(rows)]))


def test_gateway_refusal_is_a_fetch_error_without_echoing_its_text():
    def refusing(payload):
        return {"result": {"isError": True, "content": [{"type": "text", "text": "Tool not allowed for this client."}]}}

    with pytest.raises(MOD.FetchError, match="шлюз отказал в вызове") as caught:
        MOD.fetch_payload(refusing)
    assert "Tool not allowed" not in str(caught.value)


def test_transport_sends_the_machine_token_as_a_bearer_header(monkeypatch):
    seen = {}

    class FakeResponse:
        def __enter__(self):
            return self

        def __exit__(self, *exc):
            return False

        def read(self):
            return b"{}"

    def fake_urlopen(request, timeout):
        seen["headers"] = {key.lower(): value for key, value in request.header_items()}
        seen["url"] = request.full_url
        return FakeResponse()

    monkeypatch.setattr(MOD.urllib.request, "urlopen", fake_urlopen)
    token = "mch_template-glossary-exporter." + "unit-test-value"
    MOD.http_transport(token)({"jsonrpc": "2.0"})
    assert seen["headers"]["authorization"] == f"Bearer {token}"
    assert "x-iwe-service-auth" not in seen["headers"]
    assert seen["url"] == "https://mcp.aisystant.com/mcp"


@pytest.mark.parametrize(
    ("error", "tag"),
    [
        (MOD.FetchError("контрольный код ZP.1 виден через шлюз, а в эталоне его нет"), "control-visible:ZP.1"),
        (MOD.FetchError("контрольный код U.Entity: ожидалось ('Entity', True), получено ('X', True)"), "control-changed:U.Entity"),
        (
            MOD.FetchError("снимок неполный после 3 обходов: строк 5 вместо 6, публикуемых 4 вместо 4"),
            "incomplete: rows 5 of 6, publishable 4 of 4",
        ),
        (MOD.FetchError("knowledge_concept_list: ошибка шлюза (код -32001)"), "gateway-error:-32001"),
        (KeyError("PRIVATE.CODE.1"), "KeyError:unclassified"),
    ],
)
def test_public_reason_names_the_failure_only(error, tag):
    assert MOD.public_reason(error) == tag


def test_failed_walk_writes_reason_to_step_summary(tmp_path: Path, monkeypatch):
    summary = tmp_path / "summary.md"
    monkeypatch.setenv("GITHUB_STEP_SUMMARY", str(summary))
    monkeypatch.setenv(MOD.TOKEN_ENV, "token")
    rows = control_rows()
    rows[0] = concept(2, "U.Entity", "Entity v2", True)
    monkeypatch.setattr(MOD, "http_transport", lambda token: FakeGateway(rows, [stats_for(rows)]))
    assert MOD.main(["--output", str(tmp_path / "out.json")]) == 2
    assert summary.read_text(encoding="utf-8") == "Glossary walk failed: control-changed:U.Entity\n"
