"""No new dictionaries next to the concept graph (rule AR.352 of PACK-agent-rules, WP-620 F6).

Known dictionaries are listed with an owner and a deadline: they are reported, not failed,
until they move to the Pack or become a full machine export of the graph. Any dictionary
not on the list fails the run.
"""

from __future__ import annotations

import sys
from pathlib import Path

SCRIPTS = Path(__file__).parent.parent
REPO = SCRIPTS.parent
sys.path.insert(0, str(SCRIPTS))

from concept_dictionaries import find_dictionaries, is_pair, yaml_pair_maps  # noqa: E402

# Location -> (owner, deadline). Remove the line when the list is gone.
KNOWN = {
    # Hand-kept candidate queue: names move to Pack cards per DP.METHOD.030.
    "translation/glossary-local.csv": ("WP-617", "2027-01-31"),
    # Graph export cut by an allowlist that mixes privacy with a semantic selection; it stays
    # as a machine export once only the privacy filter is left.
    "translation/glossary-snapshot.csv": ("WP-617", "2027-01-31"),
}


def test_no_new_dictionary() -> None:
    found = find_dictionaries(REPO)
    for location in sorted(found & KNOWN.keys()):
        owner, deadline = KNOWN[location]
        print(f"[AR.352] known dictionary {location}: owner {owner}, deadline {deadline}")
    assert found - KNOWN.keys() == set(), "new dictionary next to the concept graph (AR.352)"


def test_known_list_is_current() -> None:
    assert KNOWN.keys() - find_dictionaries(REPO) == set(), "dictionary gone: remove its line"


def test_pairs_are_concept_to_english_name_only() -> None:
    assert is_pair("Наставник потока", "Cohort Mentor")
    assert is_pair("PD.METHOD.001", "Time Accounting")
    assert not is_pair("стенд iwe.system-school.ru", "региональный стенд IWE")
    assert not is_pair("Mentor", "Cohort Mentor")
    assert not is_pair("В", "V")


def test_privacy_rewrites_are_not_reported(tmp_path: Path) -> None:
    (tmp_path / "s.yaml").write_text(
        "replace:\n  Иван Петров: автор пака\n  стенд a.ru: стенд\n", encoding="utf-8"
    )
    assert find_dictionaries(tmp_path) == set()


def test_a_new_term_table_is_found_in_yaml_and_csv(tmp_path: Path) -> None:
    (tmp_path / "terms.yaml").write_text(
        "profile:\n  terms:\n    ступень: stage\n    тренировка: practice session\n", encoding="utf-8"
    )
    (tmp_path / "glossary.csv").write_text(
        "term_ru,term_en\nступень,stage\nтренировка,practice session\n", encoding="utf-8"
    )
    assert find_dictionaries(tmp_path) == {"terms.yaml:profile.terms", "glossary.csv"}
    assert yaml_pair_maps({"a": {"ступень": "stage"}}) == ["a"]
    assert yaml_pair_maps({"letters": {"В": "V", "Г": "G"}}) == []
