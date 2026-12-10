#!/bin/bash
# install-dsh-skills.sh — show the template's skills to DeepSeek Harness (DSH).
#
# Why: IWE skills live in <workspace>/.claude/skills and DSH does not look there.
# Its desktop application gives every agent preset a skill scanner of its own, so
# a customSkillDirs entry in a patch layer never reaches the agent (issue #1742,
# checked on desktop 0.2.2-rc.5). Every preset and the command line do scan
# <project>/.dsh/skills, where the project is the nearest folder holding .git or,
# without one, the folder opened in DSH — so open the workspace itself.
#
# What: one relative symlink per skill in <workspace>/.dsh/skills, made by
# scripts/skill_links.py --agent dsh under the same contract as the Codex links:
# only our own links are created or removed, foreign files are reported. Which
# skills: those Codex runs (pilot decision 2026-12-10). Without DSH installed
# ($DSH_HOME/profiles absent) nothing is created.
#
# The bridge of 0.42.1–0.43 appended a customSkillDirs entry to
# $DSH_HOME/cordis.patch.yml. It is no longer written; when one is found the
# script says how to remove it.
#
# Called from setup.sh (step 4g) and update.sh.
#
# Usage:
#   bash install-dsh-skills.sh --workspace PATH [--dsh-home PATH] [--dry-run] [--quiet]
#
# Exit codes:
#   0 — linked / already linked / nothing to link (no skills, DSH not installed)
#   1 — invalid arguments
#   2 — links not made (no python3 with PyYAML, or the link program failed)

set -eu

TEMPLATE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
WORKSPACE_DIR=""
DSH_HOME_ARG=""
DRY_RUN=false
QUIET=false
OLD_BRIDGE_MARKER="IWE skills bridge"

need_value() {  # <flag> <next argument, if any>: "--workspace --quiet" is a missing value
    case "${2:---}" in
        --*) echo "ERROR: $1 требует значение" >&2; exit 1 ;;
    esac
}

while [ $# -gt 0 ]; do
    case "$1" in
        --workspace) need_value "$1" "${2:-}"; WORKSPACE_DIR="$2"; shift 2 ;;
        --dsh-home)  need_value "$1" "${2:-}"; DSH_HOME_ARG="$2"; shift 2 ;;
        --dry-run)   DRY_RUN=true; shift ;;
        --quiet|-q)  QUIET=true; shift ;;
        --help|-h)
            grep '^#' "$0" | head -30
            exit 0
            ;;
        *)
            echo "ERROR: Unknown argument: $1" >&2
            exit 1
            ;;
    esac
done

if [ -z "$WORKSPACE_DIR" ]; then
    echo "ERROR: --workspace обязателен" >&2
    exit 1
fi

say() { $QUIET || echo "$@"; }

WORKSPACE_DIR="${WORKSPACE_DIR/#\~/$HOME}"
DSH_HOME_DIR="${DSH_HOME_ARG:-${DSH_HOME:-$HOME/.dsh}}"
DSH_HOME_DIR="${DSH_HOME_DIR/#\~/$HOME}"
SKILLS_DIR="$WORKSPACE_DIR/.claude/skills"

# The 0.42.1–0.43 entry still works in the DSH command line, but there it shows
# every skill, author ones included. Reported even with --quiet: only the user
# can tell whether the file holds their own settings next to ours.
report_old_bridge_entry() {
    local patch_file="$DSH_HOME_DIR/cordis.patch.yml"
    if [ -f "$patch_file" ] && grep -qF "# $OLD_BRIDGE_MARKER" "$patch_file" 2>/dev/null \
        && grep -q 'customSkillDirs' "$patch_file" 2>/dev/null; then
        echo "  ⚠ DSH: в ${patch_file} осталась прежняя запись моста (комментарий «# ${OLD_BRIDGE_MARKER}» и запись skill-filesystem под ним)."
        echo "    Она больше не нужна, а в командной строке DSH показывает все навыки, включая авторские — удалите этот блок."
    fi
}

# No skills in the workspace (partial checkout): nothing to link, not an error.
if [ ! -d "$SKILLS_DIR" ]; then
    say "  ○ DSH: каталог навыков не найден ($SKILLS_DIR) — подключение пропущено."
    exit 0
fi

# DSH is optional: an installation without it must not grow a .dsh folder.
if [ ! -d "$DSH_HOME_DIR/profiles" ]; then
    say "  ○ DSH не установлен ($DSH_HOME_DIR/profiles) — подключать нечего."
    exit 0
fi

report_old_bridge_entry

if ! PYTHON=$("$TEMPLATE_DIR/scripts/lib/find-python3.sh" 2>/dev/null); then
    echo "ERROR: DSH: нет python3 с PyYAML — навыки не подключены." >&2
    exit 2
fi

link_args=(--workspace "$WORKSPACE_DIR" --agent dsh)
$DRY_RUN && link_args+=(--dry-run)
if ! LINK_OUTPUT=$("$PYTHON" "$TEMPLATE_DIR/scripts/skill_links.py" "${link_args[@]}" 2>&1); then
    printf '%s\n' "$LINK_OUTPUT" >&2
    exit 2
fi

if $QUIET; then
    printf '%s\n' "$LINK_OUTPUT" | grep -E '^(unlink|CONFLICT|REFUSED)' | sed 's/^/  DSH: /' || true
else
    printf '%s\n' "$LINK_OUTPUT" | sed 's/^/  DSH: /'
    $DRY_RUN || say "  Навыки — в $WORKSPACE_DIR/.dsh/skills; перезапустите DSH, чтобы они появились в новой сессии."
fi
