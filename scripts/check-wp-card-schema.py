#!/usr/bin/env python3
"""WP card schema check (report only, never blocks).

What it checks -- only the main card file `inbox/WP-N/WP-N.md` and flat `inbox/WP-N*.md`:
  - the card has a frontmatter (first line `---`, a closing `---`) that parses as YAML;
  - required fields `wp`, `title`, `status`, `created`;
  - `status` is in the closed list of the convention (block `wp-status-list`);
  - phase status words in `phases:` are in the closed list (block `phase-status-list`);
  - a flat `inbox/WP-N*.md` next to the folders violates "always a folder";
  - the card template: fields and values from the `card-template` block, and the WP
    mailbox `inbox/WP-N/INBOX.md` next to each card.
Phase words and template gaps are reported on their own lines and do not count against
"cards passed". Lists live only in the convention (INBOX-CONVENTION.md), not in this code.

Where the convention comes from: `docs/INBOX-CONVENTION.md` of the checked repository (in
--staged/--range modes -- from the same revision as the cards); if the repository has none,
the template copy `seed/strategy/docs/INBOX-CONVENTION.md` next to this script.

Modes (switch IWE_CARD_SCHEMA_CHECK or --mode):
  report (default) -- prints the report, exit code is always 0;
  off              -- checks nothing, exit code 0.
Any other value works as report with a warning.

Card sources:
  --all          every `inbox/WP-*/WP-*.md` of the working tree;
  --staged       files changed in the index (pre-commit), content from the index;
  --range A..B   files changed in a commit range, content from B.
"""
from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
from pathlib import Path

try:
    import yaml
except ImportError:  # report-only check: a missing dependency must not fail the caller
    yaml = None

CONVENTION = "docs/INBOX-CONVENTION.md"
TEMPLATE_CONVENTION = Path(__file__).resolve().parent.parent / "seed" / "strategy" / CONVENTION
REQUIRED = ("wp", "title", "status", "created")
CARD_RE = re.compile(r"^inbox/(WP-\d+)/(WP-\d+)\.md$")
FLAT_RE = re.compile(r"^inbox/WP-\d+[^/]*\.md$")
MODES = ("report", "off")
MAILBOX = "INBOX.md"
TAG = "card-schema [report]"


class ConfigError(Exception):
    pass


def yaml_block(text: str, name: str, required: bool) -> dict | None:
    """The ```yaml``` inside `<!-- name:begin -->` … `<!-- name:end -->`; None if absent and optional."""
    begin, end = f"<!-- {name}:begin -->", f"<!-- {name}:end -->"
    if begin not in text or end not in text:
        if required:
            raise ConfigError(f"в {CONVENTION} нет блока {begin} … {end}")
        return None
    block = text.split(begin, 1)[1].split(end, 1)[0]
    match = re.search(r"```ya?ml\n(.*?)```", block, re.S)
    if not match:
        raise ConfigError(f"в блоке {name} ({CONVENTION}) нет ```yaml```")
    try:
        data = yaml.safe_load(match.group(1)) or {}
    except yaml.YAMLError as e:
        raise ConfigError(f"блок {name} не разбирается: {e}") from e
    if not isinstance(data, dict):
        raise ConfigError(f"блок {name}: ожидается словарь")
    return data


def string_groups(data: dict, name: str) -> dict[str, list[str]]:
    groups = data.get("groups")
    if not isinstance(groups, dict) or not groups:
        raise ConfigError(f"в блоке {name} нет непустого словаря groups")
    for group, values in groups.items():
        if not isinstance(values, list) or not all(isinstance(v, str) for v in values):
            raise ConfigError(f"блок {name}, группа {group!r}: ожидается список строк")
    return groups


def parse_status_list(text: str) -> set[str]:
    groups = string_groups(yaml_block(text, "wp-status-list", required=True), "wp-status-list")
    return {v for values in groups.values() for v in values}


def parse_phase_status_list(text: str) -> tuple[set[str], tuple[str, ...]] | None:
    """(allowed words, allowed prefixes); None when the convention has no such block."""
    data = yaml_block(text, "phase-status-list", required=False)
    if data is None:
        return None
    groups = string_groups(data, "phase-status-list")
    prefixes = data.get("closed_prefixes") or []
    if not isinstance(prefixes, list) or not all(isinstance(p, str) for p in prefixes):
        raise ConfigError("блок phase-status-list: closed_prefixes — список строк")
    return {v for values in groups.values() for v in values}, tuple(prefixes)


def parse_card_template(text: str) -> dict | None:
    """`fields` and `enums` of the card-template block; None when the block is absent."""
    data = yaml_block(text, "card-template", required=False)
    if data is None:
        return None
    fields = data.get("fields")
    if not isinstance(fields, list) or not fields or not all(isinstance(f, str) for f in fields):
        raise ConfigError("в блоке card-template нет непустого списка fields")
    enums = data.get("enums") or {}
    if not isinstance(enums, dict) or not all(isinstance(v, list) for v in enums.values()):
        raise ConfigError("в блоке card-template enums: ожидается словарь списков")
    return {"fields": fields, "enums": {str(k): [str(x) for x in v] for k, v in enums.items()}}


def frontmatter(text: str) -> tuple[dict | None, str | None]:
    """(frontmatter dict, None) or (None, problem)."""
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        return None, "нет frontmatter (первая строка не `---`)"
    end = next((i for i, line in enumerate(lines[1:], 1) if line.strip() == "---"), None)
    if end is None:
        return None, "frontmatter не закрыт (`---`)"
    try:
        data = yaml.safe_load("\n".join(lines[1:end]))
    except yaml.YAMLError as e:
        first = str(e).splitlines()[0] if str(e) else "ошибка"
        return None, f"frontmatter не разбирается YAML: {first}"
    if not isinstance(data, dict):
        return None, "frontmatter не словарь"
    return data, None


def card_problems(fm: dict, allowed: set[str] | None) -> list[str]:
    problems = [f"нет поля `{k}`" for k in REQUIRED if fm.get(k) in (None, "")]
    status = fm.get("status")
    if allowed is not None and status not in (None, "") and str(status) not in allowed:
        problems.append(f"статус `{status}` не из перечня {CONVENTION}")
    return problems


def phase_entries(fm: dict) -> list[tuple[str, str]]:
    """`phases:` as a mapping (`Ф3: pending`) or a list of `{id, status}` -> [(id, status)]."""
    phases = fm.get("phases")
    if isinstance(phases, dict):
        return [(str(k), str(v)) for k, v in phases.items() if not isinstance(v, (dict, list))]
    if isinstance(phases, list):
        return [(str(p.get("id")), str(p["status"])) for p in phases if isinstance(p, dict) and "status" in p]
    return []


def unknown_phase_words(fm: dict, words: set[str], prefixes: tuple[str, ...]) -> list[str]:
    return [f"{pid}={status}" for pid, status in phase_entries(fm)
            if status not in words and not status.startswith(prefixes)]


def template_gaps(fm: dict, template: dict, has_mailbox: bool) -> list[str]:
    gaps = []
    for field in template["fields"]:
        value = fm.get(field)
        if value in (None, "", []):
            gaps.append(f"нет `{field}`")
        elif field in template["enums"] and str(value) not in template["enums"][field]:
            gaps.append(f"`{field}: {value}` не из перечня")
    if not has_mailbox:
        gaps.append(f"нет почтового ящика {MAILBOX}")
    return gaps


def classify(rel: str) -> str | None:
    """'card' | 'flat' | None (not checked)."""
    match = CARD_RE.match(rel)
    if match:
        return "card" if match.group(1) == match.group(2) else None
    return "flat" if FLAT_RE.match(rel) else None


def git(repo: str, *args: str) -> str:
    return subprocess.run(["git", "-C", repo, *args], check=True, capture_output=True, text=True).stdout


def range_tip(rng: str) -> str:
    return rng.split("..", 1)[1] or "HEAD"


def mailbox_exists(repo: str, source: str, rng: str | None, rel: str) -> bool:
    path = os.path.join(os.path.dirname(rel), MAILBOX)
    if source == "all":
        return os.path.isfile(os.path.join(repo, path))
    if source == "staged":
        return bool(git(repo, "ls-files", "--", path).strip())
    probe = subprocess.run(["git", "-C", repo, "cat-file", "-e", f"{range_tip(rng)}:{path}"], capture_output=True)
    return probe.returncode == 0


def collect(repo: str, source: str, rng: str | None):
    """-> (convention text | None, convention origin, [(rel, text | None)])"""
    if source == "all":
        conv_path = os.path.join(repo, CONVENTION)
        conv = Path(conv_path).read_text(encoding="utf-8") if os.path.isfile(conv_path) else None
        items = []
        inbox = os.path.join(repo, "inbox")
        for name in sorted(os.listdir(inbox)) if os.path.isdir(inbox) else []:
            full = os.path.join(inbox, name)
            if os.path.isdir(full) and re.fullmatch(r"WP-\d+", name):
                card = os.path.join(full, f"{name}.md")
                text = Path(card).read_text(encoding="utf-8") if os.path.isfile(card) else None
                items.append((f"inbox/{name}/{name}.md", text))
            elif os.path.isfile(full) and FLAT_RE.match(f"inbox/{name}"):
                items.append((f"inbox/{name}", ""))
    else:
        if source == "staged":
            names = git(repo, "diff", "--cached", "--name-only", "--diff-filter=ACMR").splitlines()
            spec = lambda p: f":{p}"  # noqa: E731
        else:
            names = git(repo, "diff", "--name-only", "--diff-filter=ACMR", rng).splitlines()
            spec = lambda p: f"{range_tip(rng)}:{p}"  # noqa: E731
        try:
            conv = git(repo, "show", spec(CONVENTION))
        except subprocess.CalledProcessError:
            conv = None
        items = [(n, git(repo, "show", spec(n))) for n in names if classify(n)]
    origin = CONVENTION
    if conv is None and TEMPLATE_CONVENTION.is_file():
        conv, origin = TEMPLATE_CONVENTION.read_text(encoding="utf-8"), f"{TEMPLATE_CONVENTION} (копия шаблона)"
    return conv, origin, items


def load_rules(conv: str | None, out) -> tuple[set[str] | None, tuple | None, dict | None]:
    """Status list, phase words and card template from the convention; a broken block is a report line."""
    if conv is None:
        print(f"{TAG}: нет {CONVENTION} ни в репозитории, ни в копии шаблона; проверены только обязательные поля", file=out)
        return None, None, None
    rules = []
    for name, parse in (("статусов РП", parse_status_list), ("статусов фаз", parse_phase_status_list),
                        ("шаблона карточки", parse_card_template)):
        try:
            rules.append(parse(conv))
        except ConfigError as e:
            print(f"{TAG}: ошибка в описании правил — {e}; проверка {name} пропущена", file=out)
            rules.append(None)
    return tuple(rules)


def run(repo: str, source: str, rng: str | None, out=None, details: bool = False) -> dict:
    """Prints the report; returns the summary."""
    out = out or sys.stdout
    conv, origin, items = collect(repo, source, rng)
    allowed, phase_rules, template = load_rules(conv, out)
    summary = {"checked": 0, "passed": 0, "flat": 0, "violations": {}, "phase_violations": {},
               "template_gaps": {}, "template_on": template is not None, "convention": origin}
    for rel, text in items:
        if classify(rel) == "flat":
            summary["flat"] += 1
            summary["violations"][rel] = ["плоский файл вне папки (INBOX-CONVENTION: всегда папка)"]
            continue
        summary["checked"] += 1
        if text is None:
            summary["violations"][rel] = ["папка без основного файла"]
            continue
        fm, problem = frontmatter(text)
        problems = [problem] if problem else card_problems(fm, allowed)
        if problems:
            summary["violations"][rel] = problems
        else:
            summary["passed"] += 1
        if fm is None:
            continue
        if phase_rules is not None:
            unknown = unknown_phase_words(fm, *phase_rules)
            if unknown:
                summary["phase_violations"][rel] = unknown
        if template is not None:
            gaps = template_gaps(fm, template, mailbox_exists(repo, source, rng, rel))
            if gaps:
                summary["template_gaps"][rel] = gaps
    report(summary, details, out)
    return summary


def report(summary: dict, details: bool, out) -> None:
    for rel, problems in summary["violations"].items():
        print(f"{TAG}: {rel}: {'; '.join(problems)}", file=out)
    for rel, unknown in summary["phase_violations"].items():
        print(f"{TAG}: {rel}: слова статуса фаз не из перечня ({CONVENTION}): {', '.join(unknown)}", file=out)
    if summary["template_on"]:
        gap_cards = summary["template_gaps"]
        if details:
            for rel, gaps in gap_cards.items():
                print(f"{TAG}: {rel}: шаблон карточки: {'; '.join(gaps)}", file=out)
        counts: dict[str, int] = {}
        for gaps in gap_cards.values():
            for gap in gaps:
                counts[gap] = counts.get(gap, 0) + 1
        by_gap = ", ".join(f"{g} — {c}" for g, c in sorted(counts.items(), key=lambda kv: -kv[1]))
        print(f"{TAG}: шаблон карточки: {len(gap_cards)} из {summary['checked']} карточек неполны"
              + (f" ({by_gap})" if by_gap else ""), file=out)
    n, ok = summary["checked"], summary["passed"]
    share = f"{ok / n * 100:.1f}%" if n else "—"
    print(f"{TAG}: {ok}/{n} карточек прошли ({share}); плоских файлов: {summary['flat']}; "
          f"правила — {summary['convention']}; только отчёт, ничего не блокирует", file=out)


def resolve_mode(cli: str | None) -> str:
    mode = cli or os.environ.get("IWE_CARD_SCHEMA_CHECK", "") or "report"
    if mode not in MODES:
        print(f"card-schema: режим {mode!r} не поддерживается (есть {', '.join(MODES)}); работаю как report",
              file=sys.stderr)
        mode = "report"
    return mode


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--repo", default=".")
    ap.add_argument("--mode", default=None)
    src = ap.add_mutually_exclusive_group(required=True)
    src.add_argument("--all", action="store_true")
    src.add_argument("--staged", action="store_true")
    src.add_argument("--range")
    ap.add_argument("--template-details", action="store_true",
                    help="print what each card lacks by the template, not only the counters")
    ap.add_argument("--quiet-ok", action="store_true", help="stay silent when there is nothing to check")
    args = ap.parse_args(argv)
    if resolve_mode(args.mode) == "off":
        return 0
    if yaml is None:
        print("card-schema: проверка пропущена — нет модуля PyYAML (pip install pyyaml)", file=sys.stderr)
        return 0
    source = "all" if args.all else "staged" if args.staged else "range"
    try:
        if args.quiet_ok and source != "all" and not collect(args.repo, source, args.range)[2]:
            return 0
        run(args.repo, source, args.range, details=args.template_details)
    except Exception as e:  # report-only: a failed check must not fail a commit
        print(f"card-schema: проверка не отработала: {e}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
