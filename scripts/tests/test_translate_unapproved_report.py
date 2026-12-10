"""WP-620 Ф4: an unapproved English name never appears in a translation silently.

Two sources of unapproved names are reported per file:
* a local-glossary candidate whose Russian form occurs in the source;
* a name the model chose for a system term outside the glossary (declared by
  the model in an <unlisted_terms> block, or recovered from a bold Russian
  name when the model left it off that list).
"""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

import pytest
import yaml

SCRIPTS = Path(__file__).parent.parent
ROOT = SCRIPTS.parent
sys.path.insert(0, str(SCRIPTS))
import translate
from glossary_source import load_glossary

SNAPSHOT_HEADER = "code,term_ru,term_en,level,domain,name_en_status_raw,rules_version\n"
LOCAL_HEADER = "term_ru,term_en,context,notes,tier\n"


def test_glossary_marks_only_local_candidates_as_unapproved(tmp_path):
    (tmp_path / "snap.csv").write_text(
        SNAPSHOT_HEADER + "DP.TERM.1,Беспокойство,Worry,pack,DP,ok,r/1\n",
        encoding="utf-8",
    )
    (tmp_path / "local.csv").write_text(
        LOCAL_HEADER + "Ближайшее действие,Nearest action,,,2\n", encoding="utf-8"
    )
    manifest = {
        "glossary": {
            "snapshot": "snap.csv",
            "local": "local.csv",
            "tier_by_level": {"pack": 2},
        }
    }

    g = load_glossary(manifest, tmp_path)

    assert g.unapproved_mapping() == {"Ближайшее действие": "Nearest action"}
    assert g.as_mapping()["Беспокойство"] == "Worry"


def test_unlisted_terms_are_parsed_and_kept_out_of_the_document():
    response = (
        "<body>\nThe DEP table lists worries.\n</body>\n"
        "<unlisted_terms>\n- Таблица НЭП → DEP table\nordinary line\nWorry → Worry\n</unlisted_terms>"
    )

    pairs = translate.parse_unlisted_terms(response)
    _, body = translate._parse_translation_response(
        response, fm_values={}, translate_keys=[]
    )

    assert pairs == [
        ("Таблица НЭП", "DEP table")
    ]  # non-Russian left side is not a term
    assert "unlisted_terms" not in body
    assert body == "The DEP table lists worries.\n"


def test_unlisted_block_is_stripped_even_without_body_markers():
    response = (
        "Plain translated text.\n<unlisted_terms>\nСила → Strength\n</unlisted_terms>"
    )

    _, body = translate._parse_translation_response(
        response, fm_values={}, translate_keys=[]
    )

    assert body.strip() == "Plain translated text."


def test_report_names_local_candidates_and_model_choices_but_not_glossary_terms():
    source = "Запишите ближайшее действие. Беспокойство и сила.\n`ближайшее действие в коде`\n"
    items = translate.unapproved_report_items(
        "docs/a.md",
        source,
        glossary={"Беспокойство": "Worry", "Ближайшее действие": "Nearest action"},
        unapproved={"Ближайшее действие": "Nearest action"},
        unlisted=[
            ("Беспокойство", "Worry"),
            ("Сила", "Strength"),
            ("сила", "Strength"),
        ],
    )

    assert items == [
        {
            "file": "docs/a.md",
            "term_ru": "Ближайшее действие",
            "term_en": "Nearest action",
            "source": "local-glossary",
        },
        {
            "file": "docs/a.md",
            "term_ru": "Сила",
            "term_en": "Strength",
            "source": "model",
        },
    ]


@pytest.mark.parametrize(
    ("source", "expected"),
    [
        ("Можно работать и доработать перевод.", []),
        ("**РАБОТА**, затем «работа».", [("Работа", "Work")]),
        ("_Работа_ завершена.", [("Работа", "Work")]),
        ("_Текущая работа_ завершена.", [("Работа", "Work")]),
        ("служебный_Работа_архив", []),
        ("Слово в коде: `Работа`. Можно работать.", []),
        ("Появился «ИИ+» и пропал.", [("ИИ+", "AI+")]),
        ("Синк команды прошёл.", [("Синк команды", "team sync")]),
        ("План задачи согласован.", []),
    ],
)
def test_local_candidates_match_whole_terms(source, expected):
    candidates = {
        "Работа": "Work",
        "ИИ+": "AI+",
        "Синк команды": "team sync",
        "План задач": "Task plan",
    }
    assert translate.local_terms_used(source, candidates) == expected


INFLECTION_CANDIDATES = {
    "Мастерство": "Mastery",
    "Синк": "sync",
    "Синк команды": "team sync",
    "Среда": "Environment",
    "Шаг": "Step",
    "Система": "System",
    "Работа": "Work",
    "Изменение": "Change",
    "Созидатель": "Creator",
}


@pytest.mark.parametrize(
    ("source", "translated", "expected"),
    [
        # WP-620 Ф4 acceptance pairs: a case form in a plain sentence.
        (
            "Сдвиг: от фокуса на проблемах к фокусу на мастерстве и методах.",
            "The shift: from focusing on problems to focusing on mastery and methods.",
            [("Мастерство", "Mastery", "мастерстве")],
        ),
        (
            "Команда ратифицирует изменения на первом синке.",
            "The team ratifies the changes at the first sync.",
            [("Синк", "sync", "синке")],
        ),
        ("На первом шаге проверь план.", "At the first step, check the plan.", [("Шаг", "Step", "шаге")]),
        ("Нет работ на неделе.", "There is no work this week.", [("Работа", "Work", "работ")]),
        (
            "Учёт изменений и роль созидателя.",
            "Change accounting and the creator's role.",
            [("Изменение", "Change", "изменений"), ("Созидатель", "Creator", "созидателя")],
        ),
        # A lookalike word: the candidate's English name is not in the translation.
        ("Среди задач есть срочные.", "Some of the tasks are urgent.", []),
        # Not a case form at all: other suffixes stay unmatched (#1645).
        ("Можно работать в системном режиме.", "You can work in a systemic mode with the Environment.", []),
        ("Работающий системный подход.", "A working systemic approach.", []),
        # The exact form belongs to local_terms_used and is not repeated here.
        ("Работа завершена.", "The work is done.", []),
    ],
)
def test_case_forms(source, translated, expected):
    assert translate.local_case_forms_used(source, INFLECTION_CANDIDATES, translated) == expected


def test_case_form_needs_paired_english():
    """«среди» looks like «Среда»; Environment in another paragraph does not make it a use."""
    source = "Среди задач есть срочные.\n\nНастройте рабочее место."
    translated = "Some of the tasks are urgent.\n\nSet up the Environment."
    assert translate.local_case_forms_used(source, {"Среда": "Environment"}, translated) == []


def test_case_form_unpaired_paragraphs():
    """Paragraph counts differ: the whole translation is searched."""
    source = "Фокус на мастерстве.\n\nВторой абзац."
    translated = "Focus on mastery and the second paragraph merged into one."
    assert translate.local_case_forms_used(source, {"Мастерство": "Mastery"}, translated) == [
        ("Мастерство", "Mastery", "мастерстве")
    ]


@pytest.mark.parametrize(
    ("term", "english", "source", "translated", "form"),
    [
        # Adjective in «-ий» (cold review 10.12).
        ("Ведущий разработчик", "Lead Developer", "Спросите ведущего разработчика.", "Ask the Lead Developer.",
         "ведущего разработчика"),
        # Noun in «-ий».
        ("Репозиторий", "Repository", "Клон репозитория готов.", "The repository clone is ready.", "репозитория"),
        # Short stem.
        ("Фаза", "Phase", "На фазе проверки.", "At the checking phase.", "фазе"),
    ],
)
def test_case_form_word_kinds(term, english, source, translated, form):
    assert translate.local_case_forms_used(source, {term: english}, translated) == [(term, english, form)]


def test_case_form_pairs_paragraphs_of_a_file_with_frontmatter():
    """The source is frontmatter values plus body; the translated file keeps its frontmatter block.

    Without laying the translation out the same way, the paragraph counts differ
    and the lookalike check falls back to the whole document.
    """
    source_file = "---\nid: x\n---\n\nСреди задач есть срочные.\n\nНастройте рабочее место.\n"
    translated_file = "---\nid: x\n---\n\nSome of the tasks are urgent.\n\nSet up the Environment.\n"
    candidates = {"Среда": "Environment"}
    source = translate._translatable(source_file, [])
    # The raw file has one more paragraph (the frontmatter block), so the check falls back to the whole file.
    assert translate.local_case_forms_used(source, candidates, translated_file) == [
        ("Среда", "Environment", "среди")
    ]
    assert translate.local_case_forms_used(source, candidates, translate._translatable(translated_file, [])) == []


def test_case_form_row_names_the_word():
    """Known limit: paragraphs pair, words do not. «среди» next to Environment matches,
    and the report row shows the word found, so the reader sees the lookalike."""
    items = translate.unapproved_report_items(
        "a.md",
        "Среди задач настройте рабочее место.\n",
        glossary={"Среда": "Environment"},
        unapproved={"Среда": "Environment"},
        unlisted=[],
        translated="Among the tasks, set up the Environment.\n",
    )
    assert items == [{
        "file": "a.md",
        "term_ru": "Среда",
        "term_en": "Environment",
        "source": "local-glossary",
        "found_as": "среди",
    }]


def test_case_form_needs_translation():
    """discover and pre-translation runs see only the exact form."""
    items = translate.unapproved_report_items(
        "a.md", "Фокус на мастерстве.\n", glossary={}, unapproved={"Мастерство": "Mastery"}, unlisted=[]
    )
    assert items == []


def test_marathon_mastery_row():
    """Day 2 of the marathon programme: «на мастерстве» was missing from the report."""
    items = translate.unapproved_report_items(
        "docs/marathon-curriculum.md",
        "**Урок:** от фокуса на проблемах к фокусу на мастерстве.\n",
        glossary={"Мастерство": "Mastery"},
        unapproved={"Мастерство": "Mastery"},
        unlisted=[],
        translated="**Lesson:** from focusing on problems to focusing on mastery.\n",
    )
    assert {"file": "docs/marathon-curriculum.md", "term_ru": "Мастерство", "term_en": "Mastery",
            "source": "local-glossary", "found_as": "мастерстве"} in items


def test_contributing_sync_row():
    """iwesys/iwe-dev CONTRIBUTING.md: «на первом синке» → at the first sync was missing.

    Reads the template's own glossary, so the pilot's candidate «Синк» → sync (10.12) is covered.
    """
    manifest = yaml.safe_load((ROOT / "translation-manifest.yaml").read_text(encoding="utf-8"))
    loaded = load_glossary(manifest, ROOT)
    items = translate.unapproved_report_items(
        "CONTRIBUTING.md",
        "Команда ратифицирует изменения и дополнения на первом синке.\n",
        glossary=loaded.as_mapping(),
        unapproved=loaded.unapproved_mapping(),
        unlisted=[],
        translated="The team ratifies changes and additions at the first sync.\n",
    )
    assert {"file": "CONTRIBUTING.md", "term_ru": "Синк", "term_en": "sync",
            "source": "local-glossary", "found_as": "синке"} in items


def test_report_shows_found_form(monkeypatch, tmp_path, capsys):
    summary = tmp_path / "summary.md"
    monkeypatch.setenv("GITHUB_STEP_SUMMARY", str(summary))
    translate.print_unapproved_report([{
        "file": "a.md", "term_ru": "Синк", "term_en": "sync", "source": "local-glossary", "found_as": "синке",
    }])
    assert "Синк → sync [local-glossary, in the text: «синке»] — a.md" in capsys.readouterr().err
    assert "| Синк | sync | local-glossary, in the text: «синке» | a.md |" in summary.read_text(encoding="utf-8")


def test_bold_role_omitted_by_the_model_is_still_reported():
    """Acceptance of iwesys/iwe-dev CONTRIBUTING.md: three role names were silent."""
    source = (
        "- **Постановщик** — оформляет нужду.\n"
        "- **Архитектор** — проходит проверки.\n"
        "- **Исполнитель** — ведёт задачу.\n"
        "- **Верификатор** — проверяет результат.\n"
    )
    translated = (
        "- **Task Formulator** — turns a need into a card.\n"
        "- **Architect** — passes checks.\n"
        "- **Work Executor** — moves the task.\n"
        "- **Verifier** — checks the result.\n"
    )
    items = translate.unapproved_report_items(
        "CONTRIBUTING.md",
        source,
        glossary={
            "Исполнитель работы": "Work Executor",
            "Верификатор допуска": "Admission class verifier",
            "Артефактор-Постановщик задач IWE": "IWE Task Formulator",
        },
        unapproved={},
        unlisted=[],
        translated=translated,
    )
    assert [(it["term_ru"], it["term_en"]) for it in items] == [
        ("Постановщик", "Task Formulator"),
        ("Архитектор", "Architect"),
        ("Верификатор", "Verifier"),
    ]


def test_bold_name_already_confessed_is_not_duplicated():
    source = "- **Ведущий разработчик** — согласует вливание.\n"
    translated = "- **Lead Developer** — approves the merge.\n"
    items = translate.unapproved_report_items(
        "CONTRIBUTING.md",
        source,
        glossary={},
        unapproved={},
        unlisted=[("Ведущий разработчик", "Lead Developer")],
        translated=translated,
    )
    assert items == [{
        "file": "CONTRIBUTING.md",
        "term_ru": "Ведущий разработчик",
        "term_en": "Lead Developer",
        "source": "model",
    }]


def test_unpaired_bold_spans_leave_the_english_unnamed():
    items = translate.unapproved_report_items(
        "a.md",
        "- **Постановщик** — роль.\n",
        glossary={},
        unapproved={},
        unlisted=[],
        translated="A paragraph with no bold span.\n",
    )
    assert items == [{
        "file": "a.md",
        "term_ru": "Постановщик",
        "term_en": "не названо",
        "source": "model",
    }]


def test_local_candidate_only_in_code_is_not_reported():
    items = translate.unapproved_report_items(
        "a.md",
        "Текст.\n`Ближайшее действие`\n",
        glossary={},
        unapproved={"Ближайшее действие": "Nearest action"},
        unlisted=[],
    )
    assert items == []


def test_system_prompt_asks_for_unlisted_terms(tmp_path):
    style = tmp_path / "style.md"
    style.write_text("Plain English.\n", encoding="utf-8")

    prompt = translate._build_system_prompt(
        style, glossary={}, manifest={"exclusions": {}}
    )

    assert "<unlisted_terms>" in prompt


def test_system_prompt_limits_a_scoped_term_and_leaves_others_plain(tmp_path):
    style = tmp_path / "style.md"
    style.write_text("Plain English.\n", encoding="utf-8")

    prompt = translate._build_system_prompt(
        style,
        glossary={"Проверка": "Verification", "Пак": "Pack"},
        manifest={"exclusions": {}},
        scopes={"Проверка": "the pipeline station"},
    )

    assert (
        "  Проверка → Verification (only as the pipeline station; "
        "elsewhere translate the word as an ordinary word)"
    ) in prompt
    assert "  Пак → Pack\n" in prompt


def _git(cwd: Path, *args: str) -> str:
    return subprocess.run(
        ["git", *args], cwd=cwd, check=True, capture_output=True, text=True
    ).stdout.strip()


@pytest.fixture
def repo(tmp_path):
    root = tmp_path / "src"
    root.mkdir()
    _git(root, "init", "-q")
    _git(root, "config", "user.email", "t@example.com")
    _git(root, "config", "user.name", "t")
    (root / "README.md").write_text("Ближайшее действие и сила.\n", encoding="utf-8")
    _git(root, "add", "README.md")
    _git(root, "commit", "-qm", "init")
    return root


def test_delta_writes_the_report_into_the_state_file(monkeypatch, repo, tmp_path):
    def fake_translate_file(_file_path, *_args, unlisted=None, **_kwargs):
        unlisted.append(("Сила", "Strength"))
        return ("Nearest action and strength.\n", [])

    monkeypatch.setattr(translate, "translate_file", fake_translate_file)
    monkeypatch.setattr(translate, "_find_repo_root", lambda _cwd: repo)
    monkeypatch.setattr(translate, "_make_client", lambda: None)
    monkeypatch.delenv("GITHUB_STEP_SUMMARY", raising=False)

    out = tmp_path / "en-out"
    args = translate.argparse.Namespace(
        output_dir=str(out),
        state_file=None,
        style=str(tmp_path / "none.md"),
        model="stub",
        files=[],
    )
    rc = translate.run_delta(
        args,
        {"categories": {"D": {"files": ["README.md"]}}},
        glossary={"Ближайшее действие": "Nearest action"},
        unapproved={"Ближайшее действие": "Nearest action"},
    )

    assert rc == 0
    state = yaml.safe_load(
        (out / ".translation-state.yaml").read_text(encoding="utf-8")
    )
    assert {(t["term_ru"], t["source"]) for t in state["unapproved_terms"]} == {
        ("Ближайшее действие", "local-glossary"),
        ("Сила", "model"),
    }


def test_report_goes_to_the_github_job_summary(monkeypatch, tmp_path):
    summary = tmp_path / "summary.md"
    monkeypatch.setenv("GITHUB_STEP_SUMMARY", str(summary))

    translate.print_unapproved_report(
        [{"file": "a.md", "term_ru": "Сила", "term_en": "Strength", "source": "model"}]
    )

    text = summary.read_text(encoding="utf-8")
    assert "| Сила | Strength | model | a.md |" in text


def test_unclosed_or_self_closed_block_never_reaches_the_document():
    cut = "<body>\nHello.\n<unlisted_terms>\nПак → Pack\n</body>"
    no_markers = "Hello.\n<unlisted_terms>\nПак → Pack"
    empty = "Hello.\n<unlisted_terms/>"

    assert translate._parse_translation_response(cut, {}, [])[1] == "Hello.\n"
    assert (
        translate._parse_translation_response(no_markers, {}, [])[1].strip() == "Hello."
    )
    assert translate._parse_translation_response(empty, {}, [])[1].strip() == "Hello."
    assert translate.parse_unlisted_terms(no_markers) == [("Пак", "Pack")]


def test_quoted_pairs_are_unwrapped_before_the_glossary_check():
    response = "<unlisted_terms>\n`Пак → Pack`\n«Сила» → “Strength”\n</unlisted_terms>"

    assert translate.parse_unlisted_terms(response) == [
        ("Пак", "Pack"),
        ("Сила", "Strength"),
    ]


def test_local_candidate_only_in_untranslated_frontmatter_is_not_reported(tmp_path):
    src = tmp_path / "a.md"
    src.write_text(
        "---\naliases: Ближайшее действие\ntitle: Заголовок\n---\nТекст.\n",
        encoding="utf-8",
    )

    text = translate._translatable_text(src, ["title"])

    assert (
        translate.local_terms_used(text, {"Ближайшее действие": "Nearest action"}) == []
    )
    assert "Заголовок" in text
