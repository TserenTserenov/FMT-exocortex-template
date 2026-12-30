#!/usr/bin/env python3
# SNAPSHOT — synced manually via script-promote.sh from FMT-exocortex-template/scripts/. Do not edit here directly.
"""Patch DayPlan budget line with deterministic sum from plan table.

Replaces whatever the LLM wrote with the actual sum of the h column.
Reads optional phys_hours override from priorities.yaml; defaults to h_rp
(multiplier = 1.0x) when not set.

With --params pointing at params.yaml and `multiplier_enabled: false` the line is
written in the multiplier:off form («~Yh РП всего; мультипликатор не считаю»): no
physical time, no multiplier value (day-open SKILL.md, step 7). The commit check
(validate-staged-artifacts.sh) rejects a DayPlan with neither a value nor this
disclaimer. A missing key, file or flag keeps the multiplier-on form.
"""

import os
import re
import sys
import argparse
from pathlib import Path

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
from plan_hours import parse_hours_cell  # noqa: E402 — lib path set above
from week_pool import extract_pool_rows  # noqa: E402

try:
    import yaml as _yaml
    _YAML_AVAILABLE = True
except ImportError:
    _YAML_AVAILABLE = False


BUDGET_RE = re.compile(
    # BUGFIX (2026-07-11): match the whole line, not only the already-correct template — otherwise
    # free text from LLM filling ("45-52h всего / ~7-8×") finds no match,
    # and patch_budget() silently skips the replacement (main(): "budget line not found — skipping").
    # RELABEL (2026-09-01, Phase 148): matches BOTH the old "Бюджет дня" label (still what
    # cached/pre-fix LLM output and the day-open-scaffold.sh placeholder may contain
    # until every producer is migrated) and the new "Портфель в работе" label this
    # script now writes — the two-name window is exactly the kind of silent decoupling
    # this session exists to fix; a regex matching only the new label would make this
    # patch step itself invisibly stop finding the line the day the label diverges.
    r"\*\*(?:Бюджет дня|Портфель в работе):\*\*.*"
)

# BUGFIX (2026-09-01, Phase 148/WP-484): real cells of column "h" are written with a suffix
# ("6h", "46h"), not bare numbers — the previous regex `^\d+(\.\d+)?$` matched not a single
# such cell, sum_plan_hours() always returned 0.0, and the patch silently
# "skipping"-ed EVERY day (day-open-pipeline.sh mutes any exit code with `|| true`,
# never visible either in logs or in the DayPlan itself). Live example: DayPlan
# 2026-09-01 was left with the bare "103h" from the LLM filler instead of the decorated
# deterministic line.
# BUGFIX (issue #1855): the local regex `^(\d+(?:\.\d+)?)h?$` rejected the comma decimal
# («1,5», the Russian way to write 1.5) and reported such a row as an unparsed «h» cell. A row
# with a non-numeric «#» (an anchor row, «опора») looked like the culprit but was not: its
# hours are summed like any other row. Cells are now read by the shared parser
# lib/plan_hours.py, the one day-open-week-sync-patch.py uses for the same column.

ATTENTION_HEADER_RE = re.compile(r"(<summary><b>Требует внимания</b></summary>\s*\n)")

# phys_hours in priorities.yaml is per day; week-plan hours are compared with a
# working week of them (issue #1956: a fixed 7 counted days off as working days).
# The default is the documented one of budget_spread.working_days, mon..fri.
WEEKDAY_CODES = frozenset(("mon", "tue", "wed", "thu", "fri", "sat", "sun"))
DEFAULT_WORKING_DAYS = 5

# A WP number anywhere in a `today` entry needs its prefix; a bare number counts only as
# the whole entry or before a dash or colon («348 — …»): «25.12: …» is a date, not WP-25.
TODAY_PREFIXED_RE = re.compile(r"(?<!\w)(?:WP|РП)-?0*(\d+)", re.IGNORECASE)
TODAY_BARE_RE = re.compile(r"\s*0*(\d+)\s*(?:$|[—–:-](?=\s|$))")


def parse_args():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--dayplan", required=True, help="Path to DayPlan .md")
    p.add_argument("--priorities", default=None, help="Path to priorities.yaml (optional)")
    p.add_argument(
        "--hours-scope", choices=("day", "week"), default="day",
        help="week: the «h» column holds week-plan hours (day-open-week-sync-patch.py rebuilt "
             "the table), so they are compared with a working week of phys_hours, not with one day",
    )
    p.add_argument(
        "--weekplan", default=None,
        help="Path to the week plan; with --hours-scope week its whole pool is the week's hours "
             "(the day table holds only a part of the week)",
    )
    p.add_argument(
        "--day-rhythm-config", default=None,
        help="Path to day-rhythm-config.yaml; budget_spread.working_days sets the working week",
    )
    p.add_argument(
        "--params", default=None,
        help="Path to params.yaml; multiplier_enabled: false switches the budget line to the "
             "multiplier:off form (hours of work products only). Missing key = enabled.",
    )
    return p.parse_args()


def detect_h_col(header_cells):
    """Return index of 'h' column in split table row, or None."""
    for i, cell in enumerate(header_cells):
        if cell.strip() == "h":
            return i
    return None


def sum_plan_hours(text):
    """Sum h column from the plan table (header row must contain 'h').

    Returns (total, table_found, rows_seen, rows_matched) — the three extra
    fields let the caller tell "no table today, nothing to sum" (legitimate,
    silent no-op) apart from "table has rows but none looked like an hour
    value" (format drift — the class of bug this script already missed once,
    see the BUGFIX comments at the top of the file)."""
    in_table = False
    h_col = None
    total = 0.0
    rows_seen = 0
    rows_matched = 0
    for line in text.splitlines():
        stripped = line.strip()
        if not stripped.startswith("|"):
            if in_table:
                break
            continue
        cells = stripped.split("|")
        # Separator row: all cells are dashes/colons
        if all(re.match(r"^[-:\s]*$", c) for c in cells):
            continue
        # Header detection
        if not in_table:
            h_col = detect_h_col(cells)
            if h_col is not None:
                in_table = True
            continue
        # Data row
        if h_col is not None and len(cells) > h_col:
            rows_seen += 1
            hours = parse_hours_cell(cells[h_col])
            if hours is not None:
                rows_matched += 1
                total += hours
    return total, in_table, rows_seen, rows_matched


def today_wp_numbers(today):
    """WP numbers named in the `today` entries, without leading zeros or repeats.

    An unquoted «text: more text» entry is parsed by YAML as a one-key dict, so both
    the key and the value are searched."""
    nums = []
    for item in today:
        label = " ".join(f"{k}: {v}" for k, v in item.items()) if isinstance(item, dict) else str(item)
        bare = TODAY_BARE_RE.match(label)
        nums += ([bare.group(1)] if bare else []) + TODAY_PREFIXED_RE.findall(label)
    return list(dict.fromkeys(nums))


def today_scoped_hours(text, nums):
    """Sum of the "h" column restricted to rows whose WP number is in nums —
    the pilot's own `today` list in priorities.yaml, not every WP that
    happens to be in_progress somewhere in the active portfolio table.

    Added same-day as the "Портфель в работе" relabel above, for the same
    reason: pilot caught that a 312h "Портфель в работе" figure answers a
    different question than "how many hours am I actually planning today"
    (14h for the 2 WPs he'd actually marked `today`) — showing only the
    portfolio-wide number left that question unanswered in the file itself.
    Returns None when no table row belongs to today's WPs: that is missing data,
    not zero hours (issue #1956)."""
    # A number with or without leading zeros is one work product: «WP-044» in priorities.yaml
    # and «WP-44» in the plan table gave about 0 hours before (0.43.0 code audit).
    wp_res = [re.compile(rf"(?:WP|РП)-0*{num}(?!\d)") for num in nums]
    in_table = False
    h_col = None
    num_col = None
    total = None
    for line in text.splitlines():
        stripped = line.strip()
        if not stripped.startswith("|"):
            if in_table:
                break
            continue
        cells = stripped.split("|")
        if all(re.match(r"^[-:\s]*$", c) for c in cells):
            continue
        if not in_table:
            h_col = detect_h_col(cells)
            if h_col is not None:
                in_table = True
                # A table rebuilt from the week plan carries the bare WP number in «#».
                num_col = next((i for i, c in enumerate(cells) if c.strip() == "#"), None)
            continue
        num_cell = cells[num_col].strip("* ") if num_col is not None and len(cells) > num_col else ""
        in_num_col = num_cell.isdigit() and str(int(num_cell)) in nums
        # A number in «#» names the row's WP; other WPs mentioned in the row do not own its hours.
        named_in = num_cell if re.search(r"\d", num_cell) else stripped
        if h_col is not None and len(cells) > h_col and (in_num_col or any(r.search(named_in) for r in wp_res)):
            hours = parse_hours_cell(cells[h_col])
            if hours is not None:
                total = (total or 0.0) + hours
    return total


def read_working_days(config_path):
    """Number of working days in budget_spread.working_days; the default without the key,
    without the file, or when the value is not a list of weekday codes."""
    if not config_path or not _YAML_AVAILABLE or not Path(config_path).is_file():
        return DEFAULT_WORKING_DAYS
    try:
        data = _yaml.safe_load(Path(config_path).read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, _yaml.YAMLError) as exc:
        print(f"budget-patch: day-rhythm-config unreadable ({exc.__class__.__name__}), "
              f"{DEFAULT_WORKING_DAYS} working days assumed", file=sys.stderr)
        return DEFAULT_WORKING_DAYS
    spread = data.get("budget_spread") if isinstance(data, dict) else None
    days = spread.get("working_days") if isinstance(spread, dict) else None
    if days is None:
        return DEFAULT_WORKING_DAYS
    codes = {str(d).strip().lower() for d in days} if isinstance(days, list) else set()
    if not codes or not codes <= WEEKDAY_CODES:
        print(f"budget-patch: working_days is not a list of weekday codes: {days!r}, "
              f"{DEFAULT_WORKING_DAYS} working days assumed", file=sys.stderr)
        return DEFAULT_WORKING_DAYS
    return len(codes)


def read_week_hours(weekplan_path):
    """(sum of the week plan pool or None, WPs of the pool without an hour value)."""
    if not weekplan_path:
        return None, []
    try:
        rows = extract_pool_rows(Path(weekplan_path).read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError) as exc:
        print(f"budget-patch: week plan unreadable: {exc}", file=sys.stderr)
        return None, []
    hours = [r.hours for r in rows if r.hours is not None]
    return (sum(hours) if hours else None), [r.wp for r in rows if r.hours is None]


def read_today_wps(priorities_path):
    """Return priorities.yaml's `today` list, or [] if unset/missing."""
    if not priorities_path:
        return []
    path = Path(priorities_path)
    if not path.exists() or not _YAML_AVAILABLE:
        return []
    with open(path, encoding="utf-8") as f:
        data = _yaml.safe_load(f) or {}
    return data.get("today") or []


def read_phys_hours(priorities_path):
    """Return phys_hours from priorities.yaml if explicitly set, else None."""
    if not priorities_path:
        return None
    path = Path(priorities_path)
    if not path.exists():
        return None
    if _YAML_AVAILABLE:
        with open(path, encoding="utf-8") as f:
            data = _yaml.safe_load(f) or {}
        val = data.get("phys_hours")
        return float(val) if val else None
    # PyYAML unavailable: fall back to single-line regex for this one key only
    for line in path.read_text(encoding="utf-8").splitlines():
        m = re.match(r"^phys_hours:\s*([\d.]+)", line)
        if m:
            print("budget-patch: PyYAML not installed, using regex fallback for phys_hours", file=sys.stderr)
            return float(m.group(1))
    return None


def read_multiplier_enabled(params_path):
    """Return False only when params.yaml explicitly sets multiplier_enabled: false.

    Missing path, file or key means enabled (the documented default). Any read or
    parse error also falls back to enabled, with one warning on stderr: the caller
    swallows exit codes, so a crash here would leave the budget line unpatched."""
    if not params_path:
        return True
    path = Path(params_path)
    if not path.exists():
        return True
    try:
        if _YAML_AVAILABLE:
            with open(path, encoding="utf-8") as f:
                data = _yaml.safe_load(f) or {}
            val = data.get("multiplier_enabled") if isinstance(data, dict) else None
            return not (val is False or str(val).strip().lower() == "false")
        for line in path.read_text(encoding="utf-8").splitlines():
            if re.match(r"""^multiplier_enabled:\s*(["']?)false\1\s*(#.*)?$""", line, re.IGNORECASE):
                return False
        return True
    except Exception as exc:  # any read/parse failure: documented default, never crash
        print(f"budget-patch: params.yaml unreadable ({exc.__class__.__name__}), multiplier stays on",
              file=sys.stderr)
        return True


def append_attention_finding(text, finding):
    """Same non-blocking-finding pattern as day-open-priorities-patch.py: write
    into the DayPlan's own «Требует внимания» section instead of failing the
    pipeline. Returns (patched_text, written: bool)."""
    line = f"- ⚠️ {finding}\n"
    if line in text:  # a rerun must not repeat the line
        return text, True
    patched, n = ATTENTION_HEADER_RE.subn(r"\1" + line, text, count=1)
    return (patched, True) if n else (text, False)


def patch_budget_off(text, h_rp, reason=""):
    """multiplier:off form: the work-product hours and the disclaimer the commit check asks for."""
    return BUDGET_RE.sub(
        f"**Портфель в работе:** ~{h_rp:.0f}h РП всего; мультипликатор не считаю{reason}", text)


def patch_budget(text, h_rp, h_phys, today_h=None, week_scope=False, today_set=False):
    # RELABEL (2026-09-01, Phase 148/WP-484, peer-session consensus with Codex):
    # h_rp is the sum of remaining-effort estimates across every in-flight WP
    # in the plan table — a portfolio-load figure, not a day's capacity (a
    # day physically caps out around 20-24h; this number reproducibly lands
    # in the hundreds once the «h» parsing fix above lets it sum correctly).
    # "Бюджет дня" claimed the latter; keep the number, fix the label. The
    # ~Xh РП / ~N.Nx substrings are unchanged on purpose — both are still
    # matched by protocol-artifact-validate.sh's format checks.
    mult = h_rp / h_phys if h_phys else 1.0
    phys_label = "физ в неделю" if week_scope else "физ"
    replacement = (
        f"**Портфель в работе:** ~{h_rp:.0f}h РП"
        f" / ~{h_phys:.0f}h {phys_label}"
        f" / Плановый мультипликатор ~{mult:.1f}x"
    )
    if today_set and today_h is None:
        label = "сумма оценок РП на сегодня" if week_scope else "РП на сегодня"
        replacement += f" / {label}: нет данных"
    elif today_h is not None:
        # Separate day-scoped figure (same-day follow-up, pilot caught the
        # portfolio-wide number wasn't a day claim) — sourced from
        # priorities.yaml's `today` list, not this table's full row set.
        if week_scope:  # week-plan hours: the whole estimate of today's WPs, not a day's work
            replacement += f" / сумма оценок РП на сегодня: ~{today_h:.0f}h (оценки целиком, не план дня)"
        else:
            replacement += f" / РП на сегодня: ~{today_h:.0f}h"
    return BUDGET_RE.sub(replacement, text)


def main():
    args = parse_args()
    dayplan = Path(args.dayplan)
    text = dayplan.read_text(encoding="utf-8")

    h_rp, table_found, rows_seen, rows_matched = sum_plan_hours(text)

    if not table_found:
        print("budget-patch: no plan table today — skipping", file=sys.stderr)
        return

    if rows_matched < rows_seen:
        # The table exists and has rows, but at least one didn't parse as an
        # hour value — the format-drift class of bug (BUGFIX comment
        # above). Cold review (2026-09-01) caught the original version of this
        # check only covering rows_matched == 0: a table where 2 of 3 rows
        # matched still silently computed an understated total from the
        # matched rows alone, with zero indication that one row was dropped.
        # Any drop, partial or total, means the sum can't be trusted — don't
        # patch on a partial count either.
        unmatched = rows_seen - rows_matched
        finding = (
            f"«Портфель в работе» не пересчитан: {unmatched} из {rows_seen} строк(и) плана с "
            f"колонкой «h» не распознаны как число часов — детерминированный "
            f"патч пропущен, строка осталась как её написал LLM"
        )
        patched, written = append_attention_finding(text, finding)
        if written:
            dayplan.write_text(patched, encoding="utf-8")
        print(f"budget-patch: {finding}", file=sys.stderr)
        return

    week_scope = args.hours_scope == "week"
    week_hours = None
    if week_scope:
        # The day table holds only today's part of the week: compare the whole pool of the
        # week plan with the week, not that part (issue #1956: 0.1x on an ordinary day).
        week_hours, without_hours = read_week_hours(args.weekplan)
        if week_hours is not None:
            h_rp = week_hours
        if without_hours:
            text, _ = append_attention_finding(
                text, "в плане недели нет часов у дел, в сумму недели они не вошли: "
                      + ", ".join(without_hours))
            dayplan.write_text(text, encoding="utf-8")

    if h_rp == 0.0 and week_hours is None:
        print("budget-patch: plan table has no hours — skipping", file=sys.stderr)
        return

    multiplier_on = read_multiplier_enabled(args.params)
    week_unknown = bool(args.weekplan) and week_scope and week_hours is None
    if week_unknown or not multiplier_on:
        # A day table against a physical week is the 0.1x of issue #1956: say it is unknown.
        reason = ": нет часов в плане недели" if week_unknown and multiplier_on else ""
        patched = patch_budget_off(text, h_rp, reason)
        if patched == text:
            print(f"budget-patch: budget line not found or already correct (h_rp={h_rp})", file=sys.stderr)
            return
        dayplan.write_text(patched, encoding="utf-8")
        print(f"budget-patch: ~{h_rp:.0f}h РП всего (multiplier off)", file=sys.stderr)
        return

    phys_day = read_phys_hours(args.priorities)
    if phys_day and week_scope:
        phys_day *= read_working_days(args.day_rhythm_config)
    h_phys = phys_day or h_rp
    today = read_today_wps(args.priorities)
    today_h = today_scoped_hours(text, today_wp_numbers(today))
    patched = patch_budget(text, h_rp, h_phys, today_h, week_scope, today_set=bool(today))

    if patched == text:
        print(f"budget-patch: budget line not found or already correct (h_rp={h_rp})", file=sys.stderr)
        return

    dayplan.write_text(patched, encoding="utf-8")
    mult = h_rp / h_phys if h_phys else 1.0
    today_suffix = f" / сегодня ~{today_h:.0f}h" if today_h is not None else ""
    scope_suffix = " в неделю" if week_scope else ""
    print(f"budget-patch: ~{h_rp:.0f}h РП / ~{h_phys:.0f}h физ{scope_suffix} / ~{mult:.1f}x{today_suffix}",
          file=sys.stderr)


if __name__ == "__main__":
    main()
