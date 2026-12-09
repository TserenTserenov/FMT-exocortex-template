"""WP-620 Ф8: a model answer is a translation only when the model finished normally.

Before this check only finish_reason == "length" was refused, so an answer cut off
by a content filter or a provider error would have been written as a translation.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

import pytest

SCRIPTS = Path(__file__).parent.parent
sys.path.insert(0, str(SCRIPTS))
import translate


class ScriptedClient:
    """Stands in for OpenRouterClient: hands out scripted answers in order, counts calls."""

    def __init__(self, *answers):
        self._answers = list(answers)
        self.calls = 0

    def chat_completion(self, model, messages, max_tokens):
        self.calls += 1
        answer = self._answers.pop(0)
        if isinstance(answer, Exception):
            raise answer
        return answer


def call(client):
    return translate.translate_with_retry(client, "system", "user", "model")


def test_normal_finish_returns_the_text():
    client = ScriptedClient(("stop", "Hello"))
    assert call(client) == "Hello"
    assert client.calls == 1


@pytest.mark.parametrize("reason", ["content_filter", "error", "tool_calls", "end_turn", None])
def test_any_other_finish_reason_is_rejected_without_retry(reason):
    client = ScriptedClient((reason, "Partial text"), ("stop", "Never reached"))
    with pytest.raises(translate.TranslationRejected) as raised:
        call(client)
    assert repr(reason) in str(raised.value)  # the raw reason is in the message
    assert client.calls == 1  # a repeat call would spend budget without removing the cause


@pytest.mark.parametrize("text", ["", "  \n\t "])
def test_empty_text_is_rejected_even_after_a_normal_finish(text):
    client = ScriptedClient(("stop", text))
    with pytest.raises(translate.TranslationRejected, match="empty"):
        call(client)


def test_length_still_reports_truncation_not_rejection():
    client = ScriptedClient(("length", "Cut off"))
    with pytest.raises(translate.TranslationTruncated):
        call(client)


def test_rate_limit_is_still_retried(monkeypatch):
    monkeypatch.setattr(translate.time, "sleep", lambda seconds: None)
    client = ScriptedClient(translate.RateLimitError("429"), ("stop", "Hello"))
    assert call(client) == "Hello"
    assert client.calls == 2


def test_translate_file_reports_a_rejected_answer_as_a_violation(tmp_path):
    source = tmp_path / "doc.md"
    source.write_text("# Заголовок\n\nТекст.\n", encoding="utf-8")
    client = ScriptedClient(("content_filter", "Partial"))
    text, violations = translate.translate_file(source, "system", [], client, "model")
    assert text == ""  # nothing is handed back to be written
    assert len(violations) == 1
    assert violations[0].startswith("translation_rejected:")
    assert "content_filter" in violations[0]


def test_run_translate_marks_a_rejected_file_instead_of_writing_it_empty(tmp_path, monkeypatch):
    """What reaches the disk: the skip marker with the reason, never an empty file (found by review)."""
    source = tmp_path / "src" / "doc.md"
    source.parent.mkdir()
    source.write_text("# Заголовок\n\nТекст.\n", encoding="utf-8")
    monkeypatch.setattr(translate, "_make_client", lambda: ScriptedClient(("content_filter", "Partial")))
    monkeypatch.setattr(translate, "_build_system_prompt", lambda *args, **kwargs: "system")
    monkeypatch.chdir(tmp_path)
    args = argparse.Namespace(output_dir=str(tmp_path / "out"), style="unused", model="model", files=[str(source)])

    code = translate.run_translate(args, {}, {})

    written = (tmp_path / "out" / "src" / "doc.md").read_text(encoding="utf-8")
    assert code == 2  # a skipped file is visible as a non-zero tier, not a clean exit
    assert written.startswith("# TRANSLATION SKIPPED\n# translation_rejected:")
    assert "content_filter" in written
    assert "Partial" not in written  # the cut-off text is not kept
