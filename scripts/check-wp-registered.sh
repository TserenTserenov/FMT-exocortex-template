#!/usr/bin/env bash
# check-wp-registered.sh — blocking check: a WP is registered consistently (issue #1257).
#
# Usage: check-wp-registered.sh <WP number> <governance directory> <WeekPlan file>
#   number: 1, WP-1 and WP-001 are one number; WP-10 is another.
#
# Checks (each violation is a line in stderr, return code 1):
#   1. the card inbox/WP-<NNN>/WP-<NNN>.md exists, its `wp:` field equals the number;
#   2. exactly one row of the docs/WP-REGISTRY.md table where the number stands in a SEPARATE
#      cell of the "#" column (a substring does not count: WP-1 does not find WP-10);
#   3. exactly one row in the "Plan" table of the WeekPlan file (tables under the headings
#      "Results", "Overview", "Summary" and mentions outside tables do not count as an entry;
#      if there is a table under the "Plan" heading, only such tables count;
#      header: "Status…" and ("#" or "Work"), the number is in the "#" column, otherwise "WP";
#      accepted column names: lib/document-formats.json);
#   4. the title column in both rows contains the first 80 characters of the title from the card
#      (create-wp.sh cuts the title in the registry to 80 characters).
# --no-weekplan (issue #1503): skip check 3 and the WeekPlan half of check 4 — for a WP
#   created with `create-wp.sh --no-weekplan` / `wp_new_add_to_weekplan: false`. The WeekPlan
#   argument is still required (callers keep one command line) but is not read.
# Code 2 — wrong arguments or unreadable files. Code 4 — the libraries are missing (installation).
set -uo pipefail

_WPN_ROOT_UP=".."
_WPN_OPTIONAL=""
# >>> wp-num locate
# Find scripts/lib/wp-num.sh (issue #954) from THIS file's own location with symlinks
# resolved, never from IWE_WORKSPACE / IWE_ROOT / STRATEGY_DIR: callers point those at
# fixtures. Candidates, in order: lib/ next to the file, <root>/scripts/lib, the template
# clone next to a delivered workspace (<root>/FMT-exocortex-template), the explicit
# IWE_TEMPLATE. <root> is _WPN_ROOT_UP above the file's directory (set by each consumer
# just above this block: the only per-file difference, checked by test_issue_954_locate.sh).
# The library is mandatory: not finding it is an installation error, not "WP not found",
# hence exit 4 and not 1 (memory/protocol-open.md reads exit 1 as "WP not found").
# A consumer that must keep working without the library (session-guard: its hypothesis gate
# warns and checks the exact card names, it never blocks a session over a missing library)
# sets _WPN_OPTIONAL=1 next to _WPN_ROOT_UP: WP_NUM_LIB then stays empty and nothing is sourced.
_wpn_src="${BASH_SOURCE[0]}"
_wpn_hops=0
while [ -L "$_wpn_src" ] && [ "$_wpn_hops" -lt 40 ]; do
  _wpn_link="$(readlink "$_wpn_src")"
  case "$_wpn_link" in
    /*) _wpn_src="$_wpn_link" ;;
    *) _wpn_src="$(dirname "$_wpn_src")/$_wpn_link" ;;
  esac
  _wpn_hops=$((_wpn_hops + 1))
done
_wpn_dir="$(cd -P "$(dirname "$_wpn_src")" && pwd)"
_wpn_root="$(cd -P "$_wpn_dir/$_WPN_ROOT_UP" && pwd)"
WP_NUM_LIB=""
for _wpn_cand in "$_wpn_dir/lib/wp-num.sh" \
                 "$_wpn_root/scripts/lib/wp-num.sh" \
                 "$_wpn_root/FMT-exocortex-template/scripts/lib/wp-num.sh" \
                 ${IWE_TEMPLATE:+"$IWE_TEMPLATE/scripts/lib/wp-num.sh"}; do
  if [ -r "$_wpn_cand" ]; then
    WP_NUM_LIB="$_wpn_cand"
    break
  fi
done
if [ -z "$WP_NUM_LIB" ] && [ -z "${_WPN_OPTIONAL:-}" ]; then
  echo "❌ wp-num.sh не найден (ошибка установки, это не «РП не найден»): нужен scripts/lib/wp-num.sh. Искал: ${_wpn_dir}/lib, ${_wpn_root}/scripts/lib, ${_wpn_root}/FMT-exocortex-template/scripts/lib, IWE_TEMPLATE=${IWE_TEMPLATE:-не задана}. Обновите шаблон: bash update.sh" >&2
  exit 4
fi
if [ -n "$WP_NUM_LIB" ]; then
  # shellcheck source=/dev/null
  . "$WP_NUM_LIB"
fi
# <<< wp-num locate
wp_formats_check "проверка не проведена" || exit 4

CHECK_WEEKPLAN=1
if [ "${1:-}" = "--no-weekplan" ]; then
  CHECK_WEEKPLAN=0
  shift
fi

if [ "$#" -ne 3 ]; then
  echo "Использование: $0 [--no-weekplan] <номер РП> <каталог governance> <файл WeekPlan>" >&2
  exit 2
fi

PYTHONPATH="$(dirname "$WP_NUM_LIB")" exec python3 - "$1" "$2" "$3" "$CHECK_WEEKPLAN" <<'PY'
import re
import sys
from pathlib import Path

from document_formats import load_format, plan_row_columns

raw_number, governance, weekplan, check_weekplan = sys.argv[1:5]
check_weekplan = check_weekplan == '1'
match = re.fullmatch(r'(?:WP-)?0*(\d+)', raw_number.strip())
if not match:
    print(f'Неверный номер РП: {raw_number!r}', file=sys.stderr)
    sys.exit(2)
number = int(match.group(1))
errors = []


def cells(line):
    return [c.strip() for c in line.strip().strip('|').split('|')]


def is_row(line):
    s = line.strip()
    return s.startswith('|') and s.endswith('|')


def is_separator(line):
    return bool(re.fullmatch(r'[\s|:\-]+', line.strip())) and '-' in line


def cell_number(cell):
    """Номер из ячейки «#»; None, если ячейка — не номер (ячейка целиком, не подстрока)."""
    m = re.fullmatch(r'[*_~\s]*(?:\[)?(?:WP-)?0*(\d+)(?:\]\([^)]*\))?[*_~\s]*', cell, re.IGNORECASE)
    return int(m.group(1)) if m else None


def plain(text):
    return re.sub(r'\s+', ' ', re.sub(r'[*_~`]', '', text)).strip()


def read(path):
    try:
        return Path(path).read_text(encoding='utf-8').splitlines()
    except OSError as exc:
        print(f'Не удалось прочитать {path}: {exc}', file=sys.stderr)
        sys.exit(2)


# 1. Карточка
gov = Path(governance)
card = gov / f'inbox/WP-{number:03d}/WP-{number:03d}.md'
title = None
if not card.is_file():
    errors.append(f'нет карточки {card}')
else:
    front = {}
    lines = read(card)
    if lines and lines[0].strip() == '---':
        for line in lines[1:]:
            if line.strip() == '---':
                break
            key, _, value = line.partition(':')
            front[key.strip()] = value.strip()
    wp_value = front.get('wp', '')
    if not re.fullmatch(r'0*' + str(number), wp_value.strip('"\' ')):
        errors.append(f'поле wp карточки равно {wp_value!r}, ожидался номер {number}')
    title_raw = front.get('title', '').strip()
    if len(title_raw) >= 2 and title_raw[0] == title_raw[-1] and title_raw[0] in '"\'':
        title_raw = title_raw[1:-1].replace('\\"', '"').replace('\\\\', '\\')
    title = plain(title_raw) or None
    if title is None:
        errors.append('в карточке нет названия (поле title)')


def check_title(where, title_cell):
    if title is not None and plain(title[:80]) not in plain(title_cell):
        errors.append(f'название в {where} не совпадает с карточкой: ожидалось «{title[:80]}»')


# 2. Реестр
registry_lines = read(gov / 'docs/WP-REGISTRY.md')
registry_rows = []
number_col = None
registry_title_col = None
for line in registry_lines:
    if not is_row(line):
        number_col = None  # a table ended: never reuse its column in the next one
        registry_title_col = None
        continue
    if is_separator(line):
        continue
    row = cells(line)
    columns = load_format('registry').positions(row)
    if columns.get('number') == 0 and 'title' in columns:
        number_col = columns['number']
        registry_title_col = columns['title']
        continue
    if number_col is not None and number_col < len(row) and cell_number(row[number_col]) == number:
        registry_rows.append(row[registry_title_col] if registry_title_col < len(row) else '')
if len(registry_rows) != 1:
    errors.append(f'в реестре строк с номером {number}: {len(registry_rows)} (нужна ровно одна)')
else:
    check_title('реестре', registry_rows[0])


def finish(ok_message):
    if errors:
        print(f'РП {number}: регистрация не согласована:', file=sys.stderr)
        for e in errors:
            print(f'  - {e}', file=sys.stderr)
        sys.exit(1)
    print(f'РП {number}: {ok_message}')
    sys.exit(0)


if not check_weekplan:
    finish('карточка и реестр согласованы (план недели не проверялся: --no-weekplan)')

# 3. WeekPlan: таблицы с ячейками «РП», «#» и «Статус…», не под заголовками фактов
FACTS = re.compile(r'итог|сводк|summary', re.IGNORECASE)
PLAN = re.compile(r'план', re.IGNORECASE)
plan_rows = []      # (ячейка названия, под заголовком «План»)
heading_stack = []  # (уровень, текст)
summaries = []      # <summary> открытых <details>
in_fence = False
in_comment = False
table_ok = None     # None — вне таблицы, True/False — кандидат или нет
plan_col = None
plan_title_col = None
table_titled = False
titled_table_seen = False
plan_lines = read(weekplan)
for line in plan_lines:
    stripped = line.strip()
    if in_comment:
        if '-->' in stripped:
            in_comment = False
        continue
    if stripped.startswith('<!--') and '-->' not in stripped:
        in_comment = True
        continue
    if stripped.startswith('```') or stripped.startswith('~~~'):
        in_fence = not in_fence
        table_ok = None
        continue
    if in_fence:
        continue
    heading = re.match(r'(#{1,6}) +(.*)', line)
    if heading:
        level = len(heading.group(1))
        heading_stack = [h for h in heading_stack if h[0] < level] + [(level, heading.group(2))]
        table_ok = None
        continue
    if re.match(r'<details', stripped):
        summaries.append(None)
    sm = re.search(r'<summary>(.*?)</summary>', stripped)
    if sm and summaries and summaries[-1] is None:
        summaries[-1] = sm.group(1)
    if stripped.startswith('</details>') and summaries:
        summaries.pop()
    if not is_row(line):
        table_ok = None
        continue
    row = cells(line)
    if table_ok is None:
        columns = load_format('week_plan').positions(row)
        number_field, title_field = plan_row_columns(columns)
        if {'status', number_field, title_field} <= columns.keys() and number_field != title_field:
            ancestors = [h[1] for h in heading_stack] + [s or '' for s in summaries]
            table_ok = not any(FACTS.search(a) for a in ancestors)
            table_titled = any(PLAN.search(a) for a in ancestors)
            plan_col = columns[number_field]
            plan_title_col = columns[title_field]
            titled_table_seen |= table_ok and table_titled
        else:
            table_ok = False
        continue
    if is_separator(line) or not table_ok:
        continue
    if plan_col < len(row) and cell_number(row[plan_col]) == number:
        title_cell = row[plan_title_col] if plan_title_col < len(row) else ''
        plan_rows.append((title_cell, table_titled))
if titled_table_seen:
    plan_rows = [r for r in plan_rows if r[1]]
plan_rows = [title_cell for title_cell, _ in plan_rows]
if len(plan_rows) != 1:
    errors.append(f'в таблице «План» {weekplan} строк с номером {number}: {len(plan_rows)} (нужна ровно одна)')
else:
    check_title('плане недели', plan_rows[0])

finish('карточка, реестр и план недели согласованы')
PY
