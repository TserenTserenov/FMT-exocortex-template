#!/usr/bin/env python3
"""Tests for lib/week_pool.py: the pool table of the WeekPlan is read only
from the «План на неделю» section, columns found by header name.

The fixture has an unrelated appendix table whose numbers (WP-17, WP-22) a
plain regex scan would wrongly count as pool rows.
"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "lib"))

from week_pool import extract_pool_rows  # noqa: E402

WEEKPLAN = """# WeekPlan W44

<details open>
<summary><b>План на неделю W44</b></summary>

| 🚦 | # | РП | h | Источник | P | Статус | Результат недели |
|----|---|-----|---|----------|---|--------|------------------|
| 🟡 | 581 | **MCP Open Aisystant** | 6 | В1 · O26 · перенос | P3 | in_progress | — |
| 🔴 | 529 | **Конвейер доставки шаблона** | ~4h | R2 | P1 | in_progress | — |
| 🟢 | 561 | **Конвейер закрытия** | 10 | Н1 · O23 | P1 | pending | — |

**Сводка:** 3 РП.

</details>

<details>
<summary><b>Незавершённые фазы</b></summary>

| 🟢 | 17 | старая строка приложения | 1 |
| 🟢 | 22 | ещё одна | 2 |

</details>
"""


class ExtractPoolRowsTest(unittest.TestCase):
    def test_reads_only_the_pool_table(self):
        rows = extract_pool_rows(WEEKPLAN)
        self.assertEqual([r.wp for r in rows], ["WP-581", "WP-529", "WP-561"])
        self.assertEqual([r.hours for r in rows], [6.0, 4.0, 10.0])
        self.assertEqual([r.direction for r in rows], ["В1", None, "Н1"])   # «R2» is not a direction
        self.assertEqual([r.light for r in rows], ["🟡", "🔴", "🟢"])
        self.assertEqual(rows[0].title, "MCP Open Aisystant")
        self.assertEqual(rows[2].status, "pending")

    def test_short_row_is_kept_with_unreadable_hours(self):
        text = WEEKPLAN.replace("| 🟢 | 561 | **Конвейер закрытия** | 10 | Н1 · O23 | P1 | pending | — |",
                                "| 🟢 | 561 | **Конвейер закрытия** |")
        rows = extract_pool_rows(text)
        self.assertEqual(rows[-1].wp, "WP-561")
        self.assertIsNone(rows[-1].hours)

    def test_pipe_inside_link_or_escaped_does_not_shift_columns(self):
        text = WEEKPLAN.replace("**MCP Open Aisystant**", "**MCP \\| Open** [a|b](u)")
        row = extract_pool_rows(text)[0]
        self.assertEqual((row.hours, row.direction), (6.0, "В1"))

    def test_no_pool_section_gives_no_rows(self):
        self.assertEqual(extract_pool_rows("# пусто\n| # | h |\n|---|---|\n| 1 | 2 |\n"), [])

    def test_table_without_hours_column_gives_no_rows(self):
        # «Бюджет» is an accepted hours column since issue #1823; a table with
        # neither «h» nor «Бюджет» stays "no pool table" (hours never guessed).
        text = "## План на неделю W1\n\n| # | РП | Оценка | Статус |\n|---|---|---|---|\n| 5 | **X** | 3h | pending |\n"
        self.assertEqual(extract_pool_rows(text), [])

    def test_budget_column_is_read_as_hours(self):
        text = "## План на неделю W1\n\n| # | РП | Бюджет | Статус |\n|---|---|---|---|\n| 5 | **X** | 3h | pending |\n"
        self.assertEqual([(r.wp, r.hours) for r in extract_pool_rows(text)], [("WP-5", 3.0)])

    def test_hours_split_by_something_else_are_no_pool(self):
        text = ("## План на неделю W1\n\n| # | Направление | Часы |\n|---|---|---|\n| 1 | Платформа | 20 |\n\n"
                "| # | WP | Hours | Status |\n|---|---|---|---|\n| 4 | **X** | 1 | pending |\n")
        self.assertEqual([(r.wp, r.title, r.hours) for r in extract_pool_rows(text)], [("WP-4", "X", 1.0)])

    def test_markdown_heading_section_without_source_column(self):
        text = ("## План на неделю W2\n\n| 🚦 | # | РП | h | Статус |\n|---|---|---|---|---|\n"
                "| 🟡 | WP-7 | **Техдолг** | 2-4 | in_progress |\n\n## Приоритеты месяца\n\n"
                "| 🟢 | # | РП | h |\n|---|---|---|---|\n| 🟢 | 99 | **Чужое** | 1 |\n")
        rows = extract_pool_rows(text)
        self.assertEqual([(r.wp, r.hours, r.source, r.direction) for r in rows], [("WP-7", 3.0, "", None)])

    def test_number_as_card_link_is_read(self):
        # issue #1927: a pool number written as a link to the card (plain or struck
        # through for a done row) was skipped, so the whole table read as empty.
        text = ("## План на неделю W52\n\n| 🚦 | # | РП | Бюджет | Статус |\n|---|---|---|---|---|\n"
                "| 🟡 | [339](../inbox/WP-339/WP-339.md) | **Карточка** | 3h | in_progress |\n"
                "| ✅ | ~~[12](../inbox/WP-12/WP-12.md)~~ | ~~**Готово**~~ | ~~1h~~ | ~~done~~ |\n"
                "| 🟢 | [WP-40](../inbox/WP-40/WP-40.md) | **Ещё** | 2h | pending |\n")
        self.assertEqual([(r.wp, r.title, r.hours, r.status) for r in extract_pool_rows(text)],
                         [("WP-339", "Карточка", 3.0, "in_progress"), ("WP-12", "Готово", 1.0, "done"),
                          ("WP-40", "Ещё", 2.0, "pending")])

    def test_link_to_something_else_is_not_a_number(self):
        text = ("## План на неделю W52\n\n| # | РП | h |\n|---|---|---|\n"
                "| [см. выше](#top) | **X** | 1 |\n| 7 | **Y** | 2 |\n")
        self.assertEqual([r.wp for r in extract_pool_rows(text)], ["WP-7"])


if __name__ == "__main__":
    unittest.main()
