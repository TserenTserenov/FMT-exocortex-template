"""The shared examples of column names, and that the programs keep no lists of their own."""

import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS / "lib"))

from document_formats import FORMATS_FILE, FormatError, load_format, parse_formats, plan_row_columns  # noqa: E402

EXAMPLES = json.loads((SCRIPTS / "tests/fixtures/document-formats-examples.json").read_text(encoding="utf-8"))
# Names the programs show to the person or write into a new column.
LABELS = {"#", "P", "h", "🚦", "Название", "Ст", "Репо", "Бюджет"}
READERS = (
    "archive-done-wp.sh",
    "build-active-wp.py",
    "check-wp-format.py",
    "check-wp-registered.sh",
    "close-wp.sh",
    "create-wp.sh",
    "lib/week_plan_done.py",
    "lib/week_pool.py",
)


def by_name(section):
    return [pytest.param(example, id=example["name"]) for example in EXAMPLES[section]]


@pytest.mark.parametrize("example", by_name("columns"))
def test_fields_of_a_header(example):
    assert load_format(example["document"]).fields(example["header"]) == example["fields"]


@pytest.mark.parametrize("example", by_name("positions"))
def test_positions_in_a_header(example):
    assert load_format(example["document"]).positions(example["header"]) == example["positions"]


@pytest.mark.parametrize("example", by_name("refused"))
def test_unusable_description_is_refused(example):
    with pytest.raises(FormatError):
        parse_formats(json.dumps(example["formats"]))


@pytest.mark.parametrize("reader", READERS)
def test_reader_keeps_no_other_spellings(reader):
    # A second list drifts from the file, so no other column name stands in the code as a string.
    documents = json.loads(FORMATS_FILE.read_text(encoding="utf-8"))["documents"].values()
    names = {name for document in documents for column in document["columns"].values() for name in column}
    text = re.sub(r"(?m)^\s*#.*$", "", (SCRIPTS / reader).read_text(encoding="utf-8"))  # comments may name them
    assert set(re.findall(r"""["']([^"'\n]+)["']""", text)) & (names - LABELS) == set()


@pytest.mark.parametrize(
    ("columns", "expected"),
    [
        ({"number", "wp"}, ("number", "wp")),
        ({"number", "wp", "work"}, ("number", "wp")),
        ({"number", "work"}, ("number", "work")),
        ({"wp", "work"}, ("wp", "work")),
        ({"wp"}, ("wp", "wp")),
    ],
)
def test_number_and_title_of_a_plan_row(columns, expected):
    assert plan_row_columns(columns) == expected


BROKEN_INSTALLATIONS = {
    "no library": lambda lib: (lib / "document_formats.py").unlink(),
    "no names": lambda lib: (lib / "document-formats.json").unlink(),
    "another version": lambda lib: (lib / "document-formats.json").write_text('{"format_version": 2}'),
}


@pytest.mark.parametrize("breakage", BROKEN_INSTALLATIONS)
@pytest.mark.parametrize("program", ["create-wp.sh --title Report", "close-wp.sh --wp 5 --summary x", "check-wp-registered.sh 5 . x"])
def test_broken_installation_is_named_before_any_work(tmp_path, program, breakage):
    script, *arguments = program.split()
    shutil.copytree(SCRIPTS / "lib", tmp_path / "scripts/lib")
    shutil.copy(SCRIPTS / script, tmp_path / "scripts")
    BROKEN_INSTALLATIONS[breakage](tmp_path / "scripts/lib")
    env = {key: value for key, value in os.environ.items() if not key.startswith("IWE_")}

    result = subprocess.run(
        ["bash", str(tmp_path / "scripts" / script), *arguments],
        env={**env, "IWE_ROOT": str(tmp_path)}, capture_output=True, text=True, encoding="utf-8",
    )

    assert result.returncode == 4
    assert "Названия столбцов не прочитаны" in result.stderr and "update.sh" in result.stderr
    assert "Traceback" not in result.stderr
