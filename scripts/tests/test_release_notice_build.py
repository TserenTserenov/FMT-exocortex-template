"""WP-529: release announcement builder. The model is replaced by a scripted fake client.

Regressions from the 0.41.10 announcement: cut-off text ("3. Встроенный"), a ```html fence,
a distorted Day Open item. None of them may reach the message; the fallback is the short notice.
"""

import importlib.util
import json
import sys
from pathlib import Path

import pytest

_PATH = Path(__file__).resolve().parent.parent / "release-notice-build.py"
_spec = importlib.util.spec_from_file_location("release_notice_build", _PATH)
rnb = importlib.util.module_from_spec(_spec)
sys.modules["release_notice_build"] = rnb
_spec.loader.exec_module(rnb)

ENTRIES_TEXT = """### Fixed

- [behavior] Day Open: если общая копия не переносится на вершину, план дня и Telegram-дайджест теперь содержат одно предупреждение «Вход Day Open мог устареть».
- [behavior] Сессия стратегирования: шаги калибра больше не создают пустой трекер.
  Продолжение строки записи.
- [behavior] update.sh --check показывает сводку «Главное в этом обновлении» до установки.
- [behavior] Закрытие дня не велит удалять строки накопительного журнала.
* [optional] Проверка перевода принимает новые метки фаз.
"""
ENTRIES = rnb.parse_entries(ENTRIES_TEXT)

GOOD_ITEMS = [
    {"title": "Предупреждение при открытии дня", "text": "Если рабочие данные не удалось обновить, при открытии дня появляется предупреждение.", "source_index": 1},
    {"title": "Без пустого трекера", "text": "Шаги калибра в сессии стратегирования больше не создают пустой трекер.", "source_index": 2},
    {"title": "Сводка до установки", "text": "Проверка обновления заранее показывает главное в новой версии.", "source_index": 3},
    {"title": "Журнал не теряется", "text": "Закрытие дня больше не предлагает удалять строки журнала.", "source_index": 4},
]
QUOTES = [
    "план дня и Telegram-дайджест теперь содержат одно предупреждение",
    "шаги калибра больше не создают пустой трекер",
    "показывает сводку «Главное в этом обновлении» до установки",
    "Закрытие дня не велит удалять строки накопительного журнала",
]


def editor_ok(quotes=QUOTES, supported=True, problems=()):
    return {
        "ok": supported and not problems,
        "items": [
            {"number": n, "supported": supported, "quote": q, "problems": list(problems)}
            for n, q in enumerate(quotes, 1)
        ],
    }


def response(payload, finish_reason="stop"):
    text = payload if isinstance(payload, str) else json.dumps(payload, ensure_ascii=False)
    return finish_reason, text


class FakeClient:
    """Stands in for OpenRouterClient: scripted (finish_reason, content) in order, records models."""

    def __init__(self, *responses):
        self._responses = list(responses)
        self.models = []

    def chat_json(self, model, system, user, schema):
        self.models.append(model)
        assert schema["additionalProperties"] is False
        return self._responses.pop(0)


def test_parse_entries_joins_continuations_and_accepts_both_bullets():
    assert len(ENTRIES) == 5
    assert ENTRIES[1].endswith("пустой трекер. Продолжение строки записи.")
    assert ENTRIES[4].startswith("[optional]")


def test_parse_entries_drops_handoff_fields_keeps_other_subitems():
    text = (
        "- [behavior] Запись с полями передачи.\n"
        "  - Цель: 77 · Результат: Ц77-03\n"
        "  - Как проверить: bash scripts/tests/test_x.sh\n"
        "  - Как откатить: git revert слияния #1\n"
        "    и затем перезапустить update.sh\n"
        "  - Содержательный подпункт остаётся.\n"
    )
    assert rnb.parse_entries(text) == ["[behavior] Запись с полями передачи. - Содержательный подпункт остаётся."]


def test_happy_path_builds_escaped_html_from_items():
    items = [dict(GOOD_ITEMS[0], text="Если данные <не> обновились & т.п., будет предупреждение.")] + GOOD_ITEMS[1:]
    client = FakeClient(response({"items": items}), response(editor_ok()))

    record = rnb.build("0.41.10", ENTRIES, client)

    assert record["kind"] == "built"
    assert client.models == [rnb.GENERATOR_MODEL, rnb.EDITOR_MODEL]
    html = record["message_html"]
    assert "1. <b>Предупреждение при открытии дня</b> — Если данные &lt;не&gt; обновились &amp; т.п." in html
    assert "4. <b>Журнал не теряется</b>" in html
    assert "releases/tag/v0.41.10" in html
    assert "```" not in html


def test_truncated_generation_is_not_published():
    """finish_reason=length twice → no partial text, short notice."""
    client = FakeClient(response('{"items": [{"title": "Встроенный', finish_reason="length"),
                        response('{"items": [', finish_reason="length"))

    record = rnb.build("0.41.10", ENTRIES, client)

    assert record["kind"] == "short"
    assert record["message_html"] == rnb.short_notice("0.41.10")
    assert all("finish_reason=length" in a["error"] for a in record["attempts"])


def test_invalid_json_counts_as_failure():
    client = FakeClient(response("```html\n<b>Обновление</b>\n```"), response("not json"))

    record = rnb.build("0.41.10", ENTRIES, client)

    assert record["kind"] == "short"
    assert all("invalid JSON" in a["error"] for a in record["attempts"])


def test_editor_quote_not_in_source_triggers_one_regeneration_then_passes():
    distorted = [dict(GOOD_ITEMS[0], text="При открытии дня всегда показывается встроенный журнал.")] + GOOD_ITEMS[1:]
    bad_quotes = ["встроенный журнал показывается всегда"] + QUOTES[1:]
    client = FakeClient(
        response({"items": distorted}), response(editor_ok(quotes=bad_quotes)),
        response({"items": GOOD_ITEMS}), response(editor_ok()),
    )

    record = rnb.build("0.41.10", ENTRIES, client)

    assert record["kind"] == "built"
    assert len(record["attempts"]) == 2
    first_remarks = record["attempts"][0]["editor_problems"]
    assert any("цитата редактора не найдена в записи 1" in r for r in first_remarks)
    assert record["attempts"][1]["remarks_in"] == []  # editor's own fault is not a remark for the generator


def test_unsupported_item_is_sent_back_as_remark():
    client = FakeClient(
        response({"items": GOOD_ITEMS}), response(editor_ok(supported=False)),
        response({"items": GOOD_ITEMS}), response(editor_ok()),
    )

    record = rnb.build("0.41.10", ENTRIES, client)

    assert record["kind"] == "built"
    assert any("нет опоры" in r for r in record["attempts"][1]["remarks_in"])


def test_quote_matches_despite_markdown_and_quotes():
    entries = ["[behavior] `update.sh --check` показывает сводку **«Главное»** — см. [доку](docs/x.md)."]
    verdict = {"ok": True, "items": [{"number": 1, "supported": True, "problems": [],
                                       "quote": "update.sh --check показывает сводку Главное — см. доку"}]}
    problems, remarks, rejected = rnb.editor_problems(verdict, [dict(GOOD_ITEMS[0], source_index=1)], entries)
    assert problems == [] and remarks == [] and rejected == set()


def test_apostrophe_is_not_escaped_as_entity():
    html = rnb.render("0.41.10", [dict(GOOD_ITEMS[0], title="Claude's day")] + GOOD_ITEMS[1:])
    assert "Claude's day" in html and "&#x27;" not in html


def test_unsupported_item_twice_gives_short_notice():
    client = FakeClient(
        response({"items": GOOD_ITEMS}), response(editor_ok(supported=False)),
        response({"items": GOOD_ITEMS}), response(editor_ok(problems=["орфография: «Встроеный»"])),
    )

    record = rnb.build("0.41.10", ENTRIES, client)

    assert record["kind"] == "short"
    assert any("орфография" in r for r in record["attempts"][1]["editor_problems"])


def test_program_checks_reject_bad_items_before_editor():
    too_few = GOOD_ITEMS[:2]
    duplicate = GOOD_ITEMS[:3] + [dict(GOOD_ITEMS[3], source_index=1)]
    client = FakeClient(response({"items": too_few}), response({"items": duplicate}))

    record = rnb.build("0.41.10", ENTRIES, client)

    assert record["kind"] == "short"
    assert client.models == [rnb.GENERATOR_MODEL, rnb.GENERATOR_MODEL]  # editor never asked
    assert any("пунктов 2" in p for p in record["attempts"][0]["program"])
    assert any("одну запись" in p for p in record["attempts"][1]["program"])


def test_program_checks_reject_unknown_source_and_long_message():
    items = GOOD_ITEMS[:3] + [dict(GOOD_ITEMS[3], source_index=99, text="x" * 400)]
    problems = rnb.program_problems(items, ENTRIES, "y" * (rnb.MAX_MESSAGE_CHARS + 1))
    assert any("нет записи с номером 99" in p for p in problems)
    assert any(f"длиннее {rnb.MAX_ITEM_TEXT_CHARS}" in p for p in problems)
    assert any("сообщение длиннее" in p for p in problems)


def test_no_client_gives_short_notice():
    record = rnb.build("0.41.10", ENTRIES, None)
    assert record["kind"] == "short"
    assert record["reason"] == "no OPENROUTER_API_KEY"


def test_main_writes_artifacts_without_key(tmp_path, monkeypatch):
    monkeypatch.delenv("OPENROUTER_API_KEY", raising=False)
    entries = tmp_path / "entries.txt"
    entries.write_text(ENTRIES_TEXT, encoding="utf-8")
    monkeypatch.setattr(sys, "argv", ["x", "--version", "0.41.10", "--entries", str(entries),
                                      "--out-dir", str(tmp_path / "out"), "--sha", "abc123"])

    assert rnb.main() == 0
    record = json.loads((tmp_path / "out" / "notice.json").read_text(encoding="utf-8"))
    assert record["sha"] == "abc123" and record["source_entries"] == 5 and record["kind"] == "short"
    assert (tmp_path / "out" / "notice.html").read_text(encoding="utf-8") == rnb.short_notice("0.41.10")


@pytest.mark.parametrize("version", ["[0.41.10] — 2026-10-27", "0.41", "0.41.10; rm -rf /"])
def test_main_rejects_bad_version(tmp_path, monkeypatch, version):
    entries = tmp_path / "entries.txt"
    entries.write_text(ENTRIES_TEXT, encoding="utf-8")
    monkeypatch.setattr(sys, "argv", ["x", "--version", version, "--entries", str(entries), "--out-dir", str(tmp_path)])
    assert rnb.main() == 2


def test_network_error_is_a_failure_not_a_crash():
    import urllib.error

    class Broken:
        def chat_json(self, *args):
            raise urllib.error.URLError("timed out")

    record = rnb.build("0.41.10", ENTRIES, Broken())
    assert record["kind"] == "short"
    assert all("URLError" in a["error"] for a in record["attempts"])


FIFTH_ITEM = {"title": "Метки фаз", "text": "Проверка перевода принимает новые метки фаз.", "source_index": 5}
FIFTH_QUOTE = "Проверка перевода принимает новые метки фаз"


def editor_with_bad(bad_number):
    verdict = editor_ok(quotes=QUOTES + [FIFTH_QUOTE])
    verdict["ok"] = False
    verdict["items"][bad_number - 1].update(supported=False, problems=["слово «ночной» без опоры"])
    return verdict


def test_salvage_drops_unconfirmed_item():
    """0.41.10 CI run: each attempt had exactly one unsupported item out of six."""
    items = GOOD_ITEMS + [FIFTH_ITEM]
    client = FakeClient(
        response({"items": items}), response(editor_with_bad(2)),
        response({"items": items}), response(editor_with_bad(5)),
    )

    record = rnb.build("0.41.10", ENTRIES, client)

    assert record["kind"] == "built"
    assert len(record["dropped_items"]) == 1
    assert record["message_html"].count("</b> — ") == 4
    json.dumps(record, ensure_ascii=False)  # notice.json must stay serialisable


def test_no_salvage_below_minimum():
    verdict = editor_ok()
    verdict["ok"] = False
    verdict["items"][0].update(supported=False)
    verdict["items"][1].update(supported=False)
    client = FakeClient(response({"items": GOOD_ITEMS}), response(verdict),
                        response({"items": GOOD_ITEMS}), response(verdict))

    record = rnb.build("0.41.10", ENTRIES, client)

    assert record["kind"] == "short"


def test_successful_record_is_serialisable():
    client = FakeClient(response({"items": GOOD_ITEMS}), response(editor_ok()))
    json.dumps(rnb.build("0.41.10", ENTRIES, client), ensure_ascii=False)


def test_editor_prompt_allows_simplification():
    assert "Упрощение и опущенные подробности — не проблема" in rnb.EDITOR_PROMPT


# --- Vendor-style notice (pilot decision 25.11.2026): a one-sentence summary of the release theme,
# 3-5 short items, no commands or file names in the text for users.

SUMMARY = "Этот выпуск посвящён исправлению ошибок и повышению надёжности."


def test_summary_is_rendered_after_the_header():
    message = rnb.render("0.42.2", GOOD_ITEMS[:3], SUMMARY)
    head, lead = message.split("\n\n")[:2]
    assert "0.42.2" in head
    assert lead == SUMMARY


def test_notice_without_summary_has_no_empty_lead():
    message = rnb.render("0.42.2", GOOD_ITEMS[:3])
    assert "\n\n\n" not in message


@pytest.mark.parametrize("text", [
    "Команда git -C путь commit больше не просит номер РП.",
    "Запустите `bash update.sh` для обновления.",
    "Файл session-open-gate.sh теперь проще.",
    "Флаг --yes подключает настройки.",
])
def test_commands_and_file_names_are_rejected(text):
    items = [dict(GOOD_ITEMS[0], text=text)] + GOOD_ITEMS[1:3]
    problems = rnb.program_problems(items, ENTRIES, "x", SUMMARY)
    assert any("команда или имя файла" in p for p in problems)


def test_technical_summary_and_long_summary_are_rejected():
    assert any("сводка: команда" in p for p in rnb.program_problems(GOOD_ITEMS[:3], ENTRIES, "x", "Правка bash update.sh --yes."))
    assert any("сводка длиннее" in p for p in rnb.program_problems(GOOD_ITEMS[:3], ENTRIES, "x", "я" * (rnb.MAX_SUMMARY_CHARS + 1)))


def test_built_notice_carries_the_summary_when_the_editor_confirms_it():
    verdict = editor_ok()
    verdict.update(summary_ok=True, summary_problems=[])
    client = FakeClient(response({"summary": SUMMARY, "items": GOOD_ITEMS}), response(verdict))
    record = rnb.build("0.42.2", ENTRIES, client)
    assert record["kind"] == "built"
    assert SUMMARY in record["message_html"]


def test_editor_rejecting_the_summary_sends_it_back_once_then_notice_is_short():
    verdict = editor_ok()
    verdict.update(ok=False, summary_ok=False, summary_problems=["выпуск назван исправительным, а записей-исправлений меньше половины"])
    client = FakeClient(response({"summary": SUMMARY, "items": GOOD_ITEMS}), response(verdict),
                        response({"summary": SUMMARY, "items": GOOD_ITEMS}), response(verdict))
    record = rnb.build("0.42.2", ENTRIES, client)
    assert record["attempts"][0]["editor_remarks"][0].startswith("сводка:")
    assert record["attempts"][0]["summary_ok"] is False
    assert SUMMARY not in record["message_html"]


def test_message_stays_short_for_five_items():
    items = [dict(GOOD_ITEMS[i % 4], source_index=i % 4 + 1) for i in range(rnb.MAX_ITEMS)]
    items = [dict(it, source_index=n) for n, it in enumerate(items, 1)]
    message = rnb.render("0.42.2", items, SUMMARY)
    assert len(message) < rnb.MAX_MESSAGE_CHARS


def test_security_fixes_are_counted_even_when_the_model_skips_them():
    entries = ENTRIES + ["[security] (#1) Ключи в журнале скрываются.", "[security] (#2) Проверка команд строже."]

    record = rnb.build("0.44.0", entries, None)

    assert "🔒 Исправлений защиты в этом обновлении: 2.\n\n<b>Как обновить:</b>" in record["message_html"]


def test_release_without_security_fixes_has_no_security_line():
    record = rnb.build("0.44.0", ENTRIES, None)

    assert "Исправлений защиты" not in record["message_html"]


# 0.43.1: the release lead's own announcement goes out as written, after deterministic checks.
READY = (
    "🔄 <b>Обновление шаблона IWE 0.43.1</b>\n\nИсправления после 0.43.\n\n"
    '<a href="https://github.com/TserenTserenov/FMT-exocortex-template/releases/tag/v0.43.1">Все изменения</a>\n\n'
    + rnb.HOW_TO_UPDATE
)


def _run_ready(tmp_path, monkeypatch, text, entries=ENTRIES_TEXT):
    (tmp_path / "entries.txt").write_text(entries, encoding="utf-8")
    (tmp_path / "ready.html").write_text(text, encoding="utf-8")
    monkeypatch.delenv("OPENROUTER_API_KEY", raising=False)
    monkeypatch.setattr(sys, "argv", ["x", "--version", "0.43.1", "--entries", str(tmp_path / "entries.txt"),
                                      "--out-dir", str(tmp_path / "out"), "--ready-text", str(tmp_path / "ready.html")])
    return rnb.main()


def test_ready_text_is_sent_as_written(tmp_path, monkeypatch):
    assert _run_ready(tmp_path, monkeypatch, READY) == 0
    record = json.loads((tmp_path / "out" / "notice.json").read_text(encoding="utf-8"))
    assert record["kind"] == "ready"
    assert (tmp_path / "out" / "notice.html").read_text(encoding="utf-8") == READY


def test_ready_text_gets_the_security_count(tmp_path, monkeypatch):
    entries = ENTRIES_TEXT + "- [security] Закрыта утечка токена в журнал.\n"
    assert _run_ready(tmp_path, monkeypatch, READY, entries) == 0
    assert "🔒 Исправлений защиты в этом обновлении: 1." in (tmp_path / "out" / "notice.html").read_text(encoding="utf-8")


@pytest.mark.parametrize("text, problem", [
    ("", "пустой текст"),
    (READY.replace("releases/tag/v0.43.1", "releases/tag/v0.43.0"), "нет ссылки на страницу выпуска"),
    (READY + "<script>x</script>", "разметка вне Telegram-набора"),
    (READY + "\n" + "а" * rnb.MAX_MESSAGE_CHARS, "сообщение длиннее"),
    (READY.replace("</b>", ""), "нет закрывающего тега для <b>"),
    (READY + "</i>", "лишний или не тот закрывающий тег </i>"),
    (READY.replace("<b>Обновление", "<b><i>Обновление"), "лишний или не тот закрывающий тег </b>"),
])
def test_ready_text_failing_a_check_stops_the_run(tmp_path, monkeypatch, capsys, text, problem):
    assert _run_ready(tmp_path, monkeypatch, text) == 2
    assert problem in capsys.readouterr().err
    assert not (tmp_path / "out" / "notice.html").exists()
