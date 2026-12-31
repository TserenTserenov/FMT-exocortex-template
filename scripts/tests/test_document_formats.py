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

from document_formats import FORMATS_FILE, FormatError, load_format, parse_formats, plan_row_columns, registry_rows  # noqa: E402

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
    "../.claude/scripts/wp-sync-bundle.sh",
)


def by_name(section):
    return [pytest.param(example, id=example["name"]) for example in EXAMPLES[section]]


@pytest.mark.parametrize("example", by_name("columns"))
def test_fields_of_a_header(example):
    assert load_format(example["document"]).fields(example["header"]) == example["fields"]


@pytest.mark.parametrize("example", by_name("positions"))
def test_positions_in_a_header(example):
    assert load_format(example["document"]).positions(example["header"]) == example["positions"]


def test_note_after_a_name_that_ends_with_a_sign():
    description = {"columns": {"status": ["Статус №"]}, "columns_with_note": ["status"]}
    formats = parse_formats(json.dumps({"format_version": 1, "documents": {"week_plan": description}}))
    assert formats["week_plan"].fields(["Статус № (на 3 июля)", "Статус №5"]) == ["status", None]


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


OTHER_TABLE = "| # | Проба |\n|---|---|\n| 7 | не РП |\n\n"
REGISTRY = OTHER_TABLE + """| № | Name | Repo | Status | Priority |
|---|---|---|---|---|
| 5 | Report | repo | 🔄 | P1 |
| ~~4~~ | ~~Old~~ | repo | ✅ | P2 |

| # | Priority | Title | St |
|---|---|---|---|
| WP-3 | P1 | Next | ⏳ |
| 2 | short
"""


DATES = "\n## Журнал\n\n| Дата | Кто | Что | Итог |\n|---|---|---|---|\n| 2026-01-01 | я | закрыл 4 | ✅ |\n"


def test_registry_rows_of_every_table():
    rows = [(row["number"], row.get("status")) for row in registry_rows((REGISTRY + DATES).splitlines())]
    assert rows == [("5", "🔄"), ("~~4~~", "✅"), ("WP-3", "⏳"), ("2", None)]


def test_status_legend_reads_english_columns(tmp_path):
    registry = tmp_path / "WP-REGISTRY.md"
    legend = "| Эмодзи | Статус | Что значит |\n|---|---|---|\n| 🔄 | in_progress | - |\n| ✅ | done | - |\n\n"
    registry.write_text(legend + REGISTRY + "| 6 | P1 | Not crossed out | ✅ |\n", encoding="utf-8")
    script = SCRIPTS / "iwe-drift-helpers/check-status-legend.sh"

    result = subprocess.run(["bash", script, "--registry", registry], capture_output=True, text=True, check=False)

    assert result.returncode == 2, result.stdout + result.stderr
    assert "| I2 | active-id-with-terminal-status | WP-6 |" in result.stdout
    assert "format-compliance OK: 2" in result.stdout


def test_registry_columns_for_awk(tmp_path):
    registry = tmp_path / "WP-REGISTRY.md"
    metrics = "\n| Metric | Status |\n|---|---|\n| 5 | ✅ |\n"
    registry.write_text(REGISTRY + metrics, encoding="utf-8")
    command = '. "$1"; wp_registry_columns "$2" "$3"'

    def column(field):
        args = ["bash", "-c", command, "_", SCRIPTS / "lib/wp-num.sh", registry, field]
        result = subprocess.run(args, capture_output=True, text=True, check=False)
        return result.returncode, result.stdout.strip()

    # The two tables without a number and a status column are named too: their rows have no status.
    assert column("status") == (0, "1 -\n5 5\n10 5\n16 -")
    assert column("budget") == (1, "")


def activity_counts(tmp_path, script, registry):
    (tmp_path / "home").mkdir()
    docs = tmp_path / "work/gov/docs"
    docs.mkdir(parents=True)
    (docs / "WP-REGISTRY.md").write_text(registry, encoding="utf-8")
    env = {"PATH": os.environ["PATH"], "HOME": str(tmp_path / "home"), "IWE_WORKSPACE": str(tmp_path / "work"),
           "IWE_GOVERNANCE_REPO": "gov"}
    result = subprocess.run(["bash", script, "--dry-run"], capture_output=True, text=True, env=env, check=False)
    log = "".join(path.read_text(encoding="utf-8") for path in (tmp_path / "home/logs/synchronizer").iterdir())
    assert '"commits_today":' in result.stdout, result.stderr  # the other counts do not depend on the registry
    return dict(re.findall(r'"wp_(completed_total|in_progress_count|pending_count)": (\d+)', result.stdout)), log


ONE_OF_EACH = {"completed_total": "1", "in_progress_count": "1", "pending_count": "1"}


def test_activity_counts_read_english_columns(tmp_path):
    counts, _ = activity_counts(tmp_path, SCRIPTS.parent / "roles/synchronizer/scripts/dt-collect.sh", REGISTRY + DATES)
    assert counts == ONE_OF_EACH


def runtime_copy(tmp_path):
    """The scheduler runs the copy in .iwe-runtime, with the template in another folder."""
    script = tmp_path / "work/.iwe-runtime/roles/synchronizer/scripts/dt-collect.sh"
    script.parent.mkdir(parents=True)
    shutil.copy(SCRIPTS.parent / "roles/synchronizer/scripts/dt-collect.sh", script)
    lib = tmp_path / "work/FMT-exocortex-template/scripts/lib"
    lib.mkdir(parents=True)
    for name in ("document_formats.py", "document-formats.json"):
        shutil.copy(SCRIPTS / "lib" / name, lib)
    return script, lib


def test_activity_counts_of_the_runtime_copy(tmp_path):
    script, _ = runtime_copy(tmp_path)
    assert activity_counts(tmp_path, script, REGISTRY)[0] == ONE_OF_EACH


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


@pytest.mark.parametrize("breakage", BROKEN_INSTALLATIONS)
def test_unreadable_names_are_not_zero_activity(tmp_path, breakage):
    script, lib = runtime_copy(tmp_path)
    BROKEN_INSTALLATIONS[breakage](lib)

    counts, log = activity_counts(tmp_path, script, REGISTRY)

    assert counts == {}
    assert "document_formats.py" in log or "document-formats.json" in log
