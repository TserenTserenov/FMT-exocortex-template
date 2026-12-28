#!/usr/bin/env python3
"""Issue #1956: the budget line compared one day's rows with seven physical days and
found today's WPs only at the start of an entry («~4h РП / ~35h физ в неделю / ~0.1x /
сумма оценок РП на сегодня: ~0h»)."""

from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BUDGET = ROOT / "scripts" / "day-open-budget-patch.py"

# The day table holds a part of the week: 3.5 h of the week's 20 h.
DAYPLAN = """<details open><summary><b>Требует внимания</b></summary>

</details>

| 🚦 | ТВС | # | РП | h | Статус |
|----|-----|---|-----|---|--------|
| 🟡 | Т | 348 | **Бэклог** | 2 | in_progress |
| 🟡 | Т | 25 | **Другое дело** | 1,5 | in_progress |

**Портфель в работе:** 47h
"""

WEEKPLAN = """## План на неделю W52

| # | РП | h | Статус |
|---|-----|---|--------|
| 348 | **Бэклог** | 2 | in_progress |
| 25 | **Другое дело** | 1,5 | in_progress |
| 400 | **Остальная неделя** | 16,5 | pending |
"""


class BudgetScaleTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        self.write("DayPlan.md", DAYPLAN)
        self.write("WeekPlan.md", WEEKPLAN)
        self.write("priorities.yaml", "phys_hours: 5\n")

    def write(self, name, text):
        (self.dir / name).write_text(text, encoding="utf-8")

    def run_patch(self, scope="week", config="rhythm.yaml"):
        self.result = subprocess.run(
            [sys.executable, str(BUDGET), "--dayplan", str(self.dir / "DayPlan.md"),
             "--priorities", str(self.dir / "priorities.yaml"), "--hours-scope", scope,
             "--weekplan", str(self.dir / "WeekPlan.md"),
             "--day-rhythm-config", str(self.dir / config)],
            capture_output=True, text=True, check=True)
        self.text = (self.dir / "DayPlan.md").read_text(encoding="utf-8")
        return next(ln for ln in self.text.splitlines() if ln.startswith("**Портфель в работе:**"))

    def test_whole_week_against_default_working_week(self):
        self.assertEqual(self.run_patch(),
                         "**Портфель в работе:** ~20h РП / ~25h физ в неделю / Плановый мультипликатор ~0.8x")

    def test_working_days_come_from_the_config(self):
        self.write("rhythm.yaml", "budget_spread:\n  working_days: [mon, tue, wed, thu, fri, sat]\n")
        self.assertIn("~30h физ в неделю", self.run_patch())

    def test_bad_working_days_fall_back_loudly(self):
        for value in ("5", "[]", "[mon, someday]"):
            with self.subTest(value=value):
                self.write("rhythm.yaml", f"budget_spread:\n  working_days: {value}\n")
                self.assertIn("~25h физ в неделю", self.run_patch())
                self.assertIn("working_days is not a list of weekday codes", self.result.stderr)

    def test_day_scope_stays_day_against_day(self):
        self.assertIn("~4h РП / ~5h физ / Плановый мультипликатор ~0.7x", self.run_patch(scope="day"))

    def test_wp_number_inside_the_entry(self):
        entries = ("Проверки бэклога 25.12 (РП-348)",         # plain text; the date is not WP-25
                   "Проверки бэклога 25.12: разбор (WP-0348)",  # YAML reads «a: b» as a dict
                   "WP-348: подпись", "348", "348 — проверки", "348: проверки")
        for entry in entries:
            with self.subTest(entry=entry):
                self.write("priorities.yaml", f"phys_hours: 5\ntoday:\n  - {entry}\n")
                self.assertIn("сумма оценок РП на сегодня: ~2h", self.run_patch())

    def test_no_wp_found_is_no_data_not_zero(self):
        for entry in ("Разобрать почту 25.12", "25.12 — почта", "25 писем", "РП-999"):
            with self.subTest(entry=entry):
                self.write("priorities.yaml", f"phys_hours: 5\ntoday:\n  - {entry}\n")
                line = self.run_patch()
                self.assertTrue(line.endswith("сумма оценок РП на сегодня: нет данных"), line)

    def test_week_row_without_hours_is_named_once(self):
        self.write("WeekPlan.md", WEEKPLAN + "| 500 | **Без оценки** | — | pending |\n")
        self.run_patch()
        self.assertIn("~20h РП", self.run_patch())
        self.assertEqual(self.text.count("в сумму недели они не вошли: WP-500"), 1)

    def test_zero_week_is_zero_not_the_day_sum(self):
        self.write("WeekPlan.md", "## План на неделю W52\n\n| # | РП | h |\n|---|---|---|\n"
                                  "| 348 | **Бэклог** | 0 |\n")
        self.assertIn("~0h РП / ~25h физ в неделю", self.run_patch())

    def test_unknown_week_hours_give_no_multiplier(self):
        no_hours = "**Портфель в работе:** ~4h РП всего; мультипликатор не считаю: нет часов в плане недели"
        self.write("WeekPlan.md", "## План на неделю W52\n\n| # | РП | h |\n|---|---|---|\n"
                                  "| 348 | **Бэклог** | — |\n")
        self.assertEqual(self.run_patch(), no_hours)
        self.assertIn("в сумму недели они не вошли: WP-348", self.text)
        (self.dir / "WeekPlan.md").unlink()
        self.assertEqual(self.run_patch(), no_hours)
        self.assertIn("week plan unreadable", self.result.stderr)

    def test_mention_of_a_wp_does_not_own_the_row_hours(self):
        self.write("DayPlan.md", DAYPLAN.replace("**Другое дело**", "**Другое (после РП-348)**"))
        self.write("priorities.yaml", "phys_hours: 5\ntoday:\n  - РП-348\n")
        self.assertIn("сумма оценок РП на сегодня: ~2h", self.run_patch())

    def test_zero_day_table_still_gets_the_week(self):
        self.write("DayPlan.md", DAYPLAN.replace("| 2 |", "| 0 |").replace("| 1,5 |", "| 0 |"))
        self.assertIn("~20h РП / ~25h физ в неделю", self.run_patch())

    def test_without_phys_hours_the_week_is_labelled(self):
        self.write("priorities.yaml", "today: []\n")
        self.assertIn("~20h РП / ~20h физ в неделю / Плановый мультипликатор ~1.0x", self.run_patch())


if __name__ == "__main__":
    unittest.main()
