#!/usr/bin/env python3
# routing: helper skill=extend called-by=manual
# see DP.SC.159, DP.ROLE.059
"""
generate-catalogs.py — единый генератор публичных каталогов IWE.

Собирает три markdown-каталога в docs/ из реальных файлов репозитория:
  - docs/skills-catalog.md   — все скиллы (.claude/skills/*/SKILL.md)
  - docs/scripts-catalog.md  — скрипты-хелперы (scripts/*.{sh,py}, .claude/scripts/*.{sh,py}),
                              сгруппированы по назначению; при наличии update-manifest.json —
                              только доставляемые в установки
  - docs/roles-catalog.md    — роли (memory/roles.md, таблицы | R<N> | ... |)

Каталоги — derived-артефакты: НЕ редактировать вручную, перегенерировать скриптом.
По умолчанию root = репозиторий, в котором лежит скрипт (parent of scripts/).
Пользователь IWE может запустить из своего репо: каталог соберётся из его файлов.

Использование:
  python3 scripts/generate-catalogs.py            # собрать все три
  python3 scripts/generate-catalogs.py --root ~/IWE
  python3 scripts/generate-catalogs.py --dry-run  # печать без записи
  python3 scripts/generate-catalogs.py --only scripts   # собрать один каталог
  python3 scripts/generate-catalogs.py --check   # каталог скриптов полон и без мёртвых строк (CI)
"""
import argparse
import json
import re
import sys
from pathlib import Path
from datetime import datetime, timezone

FM_RE = re.compile(r"^---\s*\n(.*?)\n---\s*\n", re.DOTALL)


def parse_frontmatter(text: str) -> dict:
    m = FM_RE.match(text)
    if not m:
        return {}
    data = {}
    for line in m.group(1).splitlines():
        if ":" in line and not line.strip().startswith("#"):
            k, v = line.split(":", 1)
            data[k.strip()] = v.strip().strip('"').strip("'")
    return data


def short(s: str, n: int = 110) -> str:
    s = " ".join(s.split())
    return s if len(s) <= n else s[: n - 1].rstrip() + "…"


def stamp() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%d")


# ---------- skills ----------
def collect_skills(root: Path) -> list[dict]:
    skills = []
    skills_dir = root / ".claude" / "skills"
    for skill_md in sorted(skills_dir.glob("*/SKILL.md")):
        sid = skill_md.parent.name
        if sid == "_template":
            continue
        fm = parse_frontmatter(skill_md.read_text(encoding="utf-8", errors="replace"))
        skills.append({
            "id": sid,
            "desc": short(fm.get("description", "—")),
        })
    return skills


def render_skills(skills: list[dict], root: Path) -> str:
    lines = [
        "# Каталог скиллов IWE",
        "",
        f"> Автогенерировано `scripts/generate-catalogs.py` · {stamp()} · НЕ редактировать вручную.",
        f"> Источник: `.claude/skills/*/SKILL.md`. Скилл вызывается командой `/<id>`.",
        "",
        "| Скилл | Что делает |",
        "|-------|------------|",
    ]
    for s in skills:
        lines.append(f"| `/{s['id']}` | {s['desc']} |")
    lines += ["", f"_Всего скиллов: {len(skills)}_", ""]
    return "\n".join(lines)


# ---------- scripts ----------
def script_desc(path: Path) -> str:
    text = path.read_text(encoding="utf-8", errors="replace")
    name = path.name
    # 1) "# name.sh — description" / "name.py — description"
    m = re.search(rf"^#\s*{re.escape(name)}\s*[—-]\s*(.+)$", text, re.MULTILINE)
    if m:
        return short(m.group(1))
    # 2) python docstring — first substantive line
    if path.suffix == ".py":
        dm = re.search(r'"""(.*?)"""', text, re.DOTALL)
        if dm:
            for ln in dm.group(1).splitlines():
                ln = ln.strip()
                if ln and not ln.endswith(".py") and "routing:" not in ln:
                    return short(ln)
    # 3) first meaningful comment after the shebang (not routing/see/shellcheck)
    for ln in text.splitlines():
        s = ln.strip()
        if not s.startswith("#"):
            continue
        body = s.lstrip("#").strip()
        if not body or s.startswith("#!"):
            continue
        low = body.lower()
        if low.startswith(("routing:", "see ", "shellcheck", "-*-")):
            continue
        return short(body)
    return "—"


# Purpose groups of the scripts catalog (WP-5 F81.6). Order matters: the first group whose
# exact names or name prefixes match wins; a script that matches none lands in "Прочее".
SCRIPT_GROUPS = [
    ("Выпуск версий и журнал изменений",
     {"release-receipt.sh", "security-notice-build.py", "sync-version-badge.sh", "next-rc-tag.sh",
      "tag-release-candidate.sh"},
     ("changelog-", "attestation-")),
    ("Рабочие продукты (РП)",
     {"create-wp.sh", "close-wp.sh", "archive-done-wp.sh", "build-active-wp.py", "active-wp-sweep.sh",
      "artifactor.py", "route-task.sh", "external-tracker.py", "pending-phases-sweep.sh",
      "validate-hypothesis-priority.sh", "wp499-agent-coordination-test.sh", "test-wp-inbox.sh"},
     ("wp-", "check-wp-")),
    ("Ритм работы: день, неделя, сессия",
     {"ledger-append.sh", "archive-cadence-sweep.py", "close_verify_fallback.py", "check-open-sessions.sh",
      "iwe-w-reflection.sh", "wakatime-day-total.py"},
     ("day-", "week-", "session-")),
    ("Агенты и совместные сессии",
     {"iwe-agent-dispatcher.py", "headless-runner.sh", "postman.py", "postman-address-book.py",
      "gate_launch_usage.py", "llm-proxy-launcher.sh"},
     ("kimi-", "claude-peer", "codex-peer", "grok-peer", "hermes-peer", "peer-", "agent-", "agent_")),
    ("Память и знания",
     {"concept-kind.py", "sync_feedback_to_memory.py", "pack-duplicate-check.py", "pack-ci-install.sh"},
     ("memory-", "ke-", "hindsight_")),
    ("Навыки и продвижение в шаблон",
     {"create-skill.sh", "validate-skill.sh", "coverage-skills.sh", "post-update-check-skills.sh",
      "migrate-skills-to-v2.sh", "add-skill-markers.sh", "promote-common.sh", "skill_agents.py",
      "skill_links.py", "skills-pull.sh", "style-check-post-run.sh", "sync-communication-style.py"},
     ("skill-", "style-", "script-promote", "hook-promote", "settings-promote")),
    ("Резервные копии и безопасность",
     {"add-secret.sh", "iwe-grep-secret.sh", "pre-commit-secret-scan.sh", "content-filter-apply.py",
      "iwe-consent.sh", "fmt-critical-alert.sh", "restore-from-exocortex.sh", "exocortex-publish.sh"},
     ("iwe-backup", "backup-")),
    ("Обновление, установка и синхронизация",
     {"iwe-safe-pull.sh", "iwe-drift.sh", "update-derived-snapshot.py", "classify-workspace-copy.sh",
      "isolate-push.sh", "git-dirty-guard.sh", "iwe-multipath.py", "light-onboarding-state.sh",
      "codex-hooks-merge.py", "load-extensions.sh", "copy-to-aisystant.py", "normalize_en_phase_labels.py"},
     ("install-", "migrate-", "settings-merge", "sync-", "canon-", "setup-")),
    ("Проверки и диагностика",
     {"iwe-audit.sh", "guard-readiness.sh", "gate-metrics.sh", "staging-audit.sh", "run-regression-tests.sh",
      "iwe-capabilities.sh", "iwe-bug-report.sh"},
     ("check-", "validate-", "verify-", "smoke-", "dry-run-")),
    ("Каталоги и генераторы", set(), ("generate-",)),
    ("Серверы и интеграции", {"iwe-transcribe.sh"}, ("server-",)),
]
OTHER_GROUP = "Прочее"


def script_group(name: str) -> str:
    for title, exact, prefixes in SCRIPT_GROUPS:
        if name in exact or name.startswith(prefixes):
            return title
    return OTHER_GROUP


def delivered_scripts(root: Path) -> set[str] | None:
    """Delivered script paths from update-manifest.json, or None when there is no manifest (a user repo)."""
    manifest = root / "update-manifest.json"
    if not manifest.is_file():
        return None
    files = json.loads(manifest.read_text(encoding="utf-8")).get("files", [])
    return {f["path"] for f in files}


def collect_scripts(root: Path) -> list[dict]:
    delivered = delivered_scripts(root)
    seen, scripts = set(), []
    search = [
        (root / "scripts", "*.sh"),
        (root / "scripts", "*.py"),
        (root / ".claude" / "scripts", "*.sh"),
        (root / ".claude" / "scripts", "*.py"),
    ]
    for d, pat in search:
        if not d.is_dir():
            continue
        for f in sorted(d.glob(pat)):
            rel = str(f.relative_to(root))
            if f.name in seen or (delivered is not None and rel not in delivered):
                continue
            seen.add(f.name)
            scripts.append({
                "name": f.name,
                "rel": rel,
                "desc": script_desc(f),
                "group": script_group(f.name),
            })
    return sorted(scripts, key=lambda x: x["name"])


def render_scripts(scripts: list[dict]) -> str:
    lines = [
        "# Каталог скриптов IWE",
        "",
        f"> Автогенерировано `scripts/generate-catalogs.py` · {stamp()} · НЕ редактировать вручную.",
        "> Источник: `scripts/*.{sh,py}`, `.claude/scripts/*.{sh,py}` — те, что доставляются в установки. "
        "Это вспомогательные скрипты (хелперы, утилиты, серверы), не скиллы. "
        "Полноту каталога проверяет `python3 scripts/generate-catalogs.py --check`.",
        "",
    ]
    order = [title for title, _, _ in SCRIPT_GROUPS] + [OTHER_GROUP]
    for title in order:
        group = [s for s in scripts if s["group"] == title]
        if not group:
            continue
        lines += [f"## {title}", "", "| Скрипт | Путь | Что делает |", "|--------|------|------------|"]
        lines += [f"| `{s['name']}` | `{s['rel']}` | {s['desc']} |" for s in group]
        lines.append("")
    lines += [f"_Всего скриптов: {len(scripts)}_", ""]
    return "\n".join(lines)


def check_scripts_catalog(root: Path) -> list[str]:
    """Problems of docs/scripts-catalog.md: delivered scripts it misses and listed paths that are gone."""
    catalog = root / "docs" / "scripts-catalog.md"
    if not catalog.is_file():
        return [f"{catalog.relative_to(root)} не найден"]
    listed = set(re.findall(r"^\| `[^`]+` \| `([^`]+)` \|", catalog.read_text(encoding="utf-8"), re.MULTILINE))
    expected = {s["rel"] for s in collect_scripts(root)}
    problems = [f"нет в каталоге: {p}" for p in sorted(expected - listed)]
    problems += [f"в каталоге, но не доставляется или не существует: {p}" for p in sorted(listed - expected)]
    return problems


# ---------- roles ----------
def collect_roles(root: Path) -> list[dict]:
    roles_md = root / "memory" / "roles.md"
    if not roles_md.is_file():
        return []
    seen, roles = set(), []
    row_re = re.compile(r"^\|\s*(R\d+)\s*\|(.+)\|\s*$")
    for line in roles_md.read_text(encoding="utf-8", errors="replace").splitlines():
        m = row_re.match(line)
        if not m:
            continue
        rid = m.group(1)
        if rid in seen:
            continue
        cells = [c.strip() for c in m.group(2).split("|")]
        cells = [c for c in cells if c]
        if not cells:
            continue
        name = re.sub(r"\*\*", "", cells[0]).strip()
        desc = cells[-1] if len(cells) > 1 else "—"
        desc = re.sub(r"`", "", desc)
        seen.add(rid)
        roles.append({"id": rid, "name": name, "desc": short(desc, 120)})
    roles.sort(key=lambda r: int(r["id"][1:]))
    return roles


def render_roles(roles: list[dict]) -> str:
    lines = [
        "# Каталог ролей IWE",
        "",
        f"> Автогенерировано `scripts/generate-catalogs.py` · {stamp()} · НЕ редактировать вручную.",
        "> Источник: `memory/roles.md`. Роль = функциональное место (что делать, полномочия, I/O).",
        "> Полные паспорта платформенных ролей (DP.ROLE.*) живут в PACK-digital-platform.",
        "",
        "| ID | Роль | Что делает |",
        "|----|------|------------|",
    ]
    for r in roles:
        lines.append(f"| {r['id']} | **{r['name']}** | {r['desc']} |")
    lines += ["", f"_Всего ролей: {len(roles)}_", ""]
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=None, help="корень репо (по умолчанию — репо скрипта)")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--only", choices=("skills", "scripts", "roles"), help="собрать только один каталог")
    ap.add_argument("--check", action="store_true",
                    help="проверить, что каталог скриптов полон и без мёртвых строк; ничего не пишет")
    args = ap.parse_args()

    root = Path(args.root).expanduser() if args.root else Path(__file__).resolve().parent.parent
    docs = root / "docs"

    if args.check:
        problems = check_scripts_catalog(root)
        for p in problems:
            print(f"❌ scripts-catalog: {p}", file=sys.stderr)
        if problems:
            print("   → перегенерируйте: python3 scripts/generate-catalogs.py --only scripts", file=sys.stderr)
            sys.exit(1)
        print("✅ scripts-catalog: все доставляемые скрипты в каталоге, мёртвых строк нет")
        return

    builders = {
        "skills": (docs / "skills-catalog.md", lambda: render_skills(collect_skills(root), root)),
        "scripts": (docs / "scripts-catalog.md", lambda: render_scripts(collect_scripts(root))),
        "roles": (docs / "roles-catalog.md", lambda: render_roles(collect_roles(root))),
    }
    selected = [args.only] if args.only else list(builders)
    outputs = {builders[k][0]: builders[k][1]() for k in selected}

    for path, content in outputs.items():
        if args.dry_run:
            print(f"--- {path} ---\n{content}\n")
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content + "\n", encoding="utf-8")
            n = content.count("\n|") - 1  # rows minus header sep
            print(f"✅ {path.relative_to(root)} ({max(n,0)} строк данных)")


if __name__ == "__main__":
    main()
