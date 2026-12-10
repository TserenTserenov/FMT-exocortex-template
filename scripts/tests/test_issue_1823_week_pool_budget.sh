#!/usr/bin/env bash
# Issue #1823: the week-plan pool reader (scripts/lib/week_pool.py) looked
# only for an hours column named «h» (the day-open template), while the
# strategist prompt (roles/strategist/prompts/session-prep.md) writes the
# column as «Бюджет». Every week plan built by that prompt read as "no pool
# table", and day-open step 7a3 silently skipped the week sync.
#
# Contract checked here:
#   1. an «h» table is read as before;
#   2. a «Бюджет» table in the session-prep.md shape is read;
#   3. a table with «#» but no hours column is still "no pool table" (0 rows,
#      hours are never guessed);
#   4. a short row keeps its WP and reads the missing hours as empty.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PY="$(bash "$ROOT/scripts/lib/find-python3.sh" --stdlib-only)" || {
    echo "FAIL: no usable python3 found" >&2
    exit 1
}

"$PY" - "$ROOT/scripts/lib" <<'PYEOF'
import sys

sys.path.insert(0, sys.argv[1])
from week_pool import extract_pool_rows  # noqa: E402

failures = []


def check(name, cond, detail=""):
    if cond:
        print(f"PASS: {name}")
    else:
        failures.append(name)
        print(f"FAIL: {name} {detail}")


H_TABLE = """# WeekPlan W44

## План на неделю W44

| # | РП | h | Статус |
|---|-----|---|--------|
| 581 | **MCP Open Aisystant** | 6 | in_progress |
| 529 | **Конвейер доставки шаблона** | 4 | pending |
"""

# The shape printed by roles/strategist/prompts/session-prep.md («План на
# неделю W{N}»: # | РП | Бюджет | Статус | Дедлайн | Репо).
BUDGET_TABLE = """# WeekPlan W50

---

## План на неделю W50

| # | РП | Бюджет | Статус | Дедлайн | Репо |
|---|-----|--------|--------|---------|------|
| 578 | **Платформа ИИ-агентов** | 12h | in_progress | 12.12 | DS-agents |
| 529 | **Конвейер доставки шаблона** | 8 | pending | — | FMT-exocortex-template |
| 262 | **Руководство пользователя** | ~3h | pending | 11.12 | DS-guides |

**Бюджет недели:** ~23h

---

## План на понедельник

| # | РП | Бюджет | Приоритет |
|---|-----|--------|-----------|
| — | **Сессия стратегирования: утвердить план** | 1h | обязательно |
"""

NO_HOURS_TABLE = """## План на неделю W50

| # | РП | Статус |
|---|-----|--------|
| 578 | **Платформа ИИ-агентов** | in_progress |
"""

SHORT_ROW_TABLE = """## План на неделю W50

| # | РП | Статус | Бюджет |
|---|-----|--------|--------|
| 578 | **Платформа ИИ-агентов** | in_progress | 5 |
| 529 | **Конвейер доставки шаблона** |
"""

rows = extract_pool_rows(H_TABLE)
check("«h» table: 2 rows", len(rows) == 2, repr(rows))
check("«h» table: hours read",
      [r.hours for r in rows] == [6.0, 4.0], repr([r.hours for r in rows]))

rows = extract_pool_rows(BUDGET_TABLE)
check("«Бюджет» table: 3 rows (Monday table ignored)", len(rows) == 3, repr(rows))
check("«Бюджет» table: WP ids",
      [r.wp for r in rows] == ["WP-578", "WP-529", "WP-262"], repr([r.wp for r in rows]))
check("«Бюджет» table: hours read",
      [r.hours for r in rows] == [12.0, 8.0, 3.0], repr([r.hours for r in rows]))
check("«Бюджет» table: titles and status",
      rows[:1] and rows[0].title == "Платформа ИИ-агентов" and rows[0].status == "in_progress",
      repr(rows[:1]))

rows = extract_pool_rows(NO_HOURS_TABLE)
check("table without hours column: 0 rows", rows == [], repr(rows))

try:
    rows = extract_pool_rows(SHORT_ROW_TABLE)
except Exception as exc:  # the old reader raised IndexError here
    rows = None
    check("short row: no exception", False, repr(exc))
if rows is not None:
    check("short row: both WPs kept", [r.wp for r in rows] == ["WP-578", "WP-529"], repr(rows))
    check("short row: missing hours read as empty",
          len(rows) == 2 and rows[0].hours == 5.0 and rows[1].hours is None,
          repr([r.hours for r in rows]))

if failures:
    print(f"FAILED: {len(failures)} check(s)")
    sys.exit(1)
print("OK: issue #1823 week pool reader accepts «h» and «Бюджет»")
PYEOF
