#!/usr/bin/env bash
# install-dsh-skills.sh shows <workspace>/.claude/skills to DeepSeek Harness by
# per-skill links in <workspace>/.dsh/skills (issue #1742: the desktop app never
# applies a customSkillDirs patch, every agent preset scans <project>/.dsh/skills).
#
# Observed facts covered here:
#   1. DSH not installed (no $DSH_HOME/profiles) — exit 0, no .dsh in the
#      workspace and no DSH home created.
#   2. DSH installed — links only for user skills Codex runs (pilot decision
#      2026-12-10), relative, readable through the link; no patch file written.
#   3. Second run changes nothing, so update.sh may call it on every upgrade.
#   4. --dry-run writes nothing.
#   5. --quiet prints nothing when all is well.
#   6. Missing --workspace or a flag without its value is a usage error (exit 1).
#   7. The 0.42.1–0.43 patch entry is reported (also with --quiet) and left
#      byte-identical: only the user knows what else that file holds.
#   8. A foreign folder under a skill name is left untouched and reported.
set -uo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$(cd "$TESTS_DIR/../.." && pwd)/setup/install-dsh-skills.sh"

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
ok()  { echo "  ✅ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ❌ $1 — fact: ${2:-no data}"; FAIL=$((FAIL + 1)); }
check() {  # <description> <command...>: passes when the command succeeds
    local what="$1"; shift
    if "$@"; then ok "$what"; else bad "$what"; fi
}

[ -f "$SCRIPT" ] || { echo "  ❌ FAIL: нет $SCRIPT"; exit 1; }

mk_skill() {  # <workspace> <name> <runs_on> [audience]
    local dir="$1/.claude/skills/$2"
    mkdir -p "$dir"
    printf -- '---\nname: %s\ndescription: test\naudience: %s\nruns_on: %s\n---\n\nBody of %s.\n' \
        "$2" "${4:-user}" "$3" "$2" > "$dir/SKILL.md"
}
mk_workspace() {
    mk_skill "$1" think "[claude, kimi, codex]"
    mk_skill "$1" wp-new "[claude, kimi, codex]"
    mk_skill "$1" day-close "[claude, kimi]"
    mk_skill "$1" author-mode "[claude]" author
}
mk_dsh() { mkdir -p "$1/profiles/desktop"; }
linked() {  # sorted names of the symlinks in <workspace>/.dsh/skills
    [ -d "$1/.dsh/skills" ] || return 0
    find "$1/.dsh/skills" -mindepth 1 -maxdepth 1 -type l -exec basename {} \; | sort | tr '\n' ' '
}

# --- 1. DSH not installed ---------------------------------------------------
WS="$WORK/ws1"; DSH="$WORK/dsh1"
mk_workspace "$WS"
out=$(bash "$SCRIPT" --workspace "$WS" --dsh-home "$DSH" 2>&1); status=$?
[ "$status" -eq 0 ] && ok "DSH отсутствует: код 0" || bad "DSH отсутствует: код $status" "$out"
check "DSH отсутствует: каталог DSH не создан" test ! -e "$DSH"
check "DSH отсутствует: .dsh в рабочей папке не создан" test ! -e "$WS/.dsh"

# --- 2. DSH installed: links for the Codex selection ------------------------
WS="$WORK/ws2"; DSH="$WORK/dsh2"
mk_workspace "$WS"; mk_dsh "$DSH"
out=$(bash "$SCRIPT" --workspace "$WS" --dsh-home "$DSH" 2>&1); status=$?
[ "$status" -eq 0 ] && ok "DSH есть: код 0" || bad "DSH есть: код $status" "$out"
got=$(linked "$WS")
[ "$got" = "think wp-new " ] && ok "ссылки только на навыки из выборки Кодекса" || bad "набор ссылок" "$got"
target=$(readlink "$WS/.dsh/skills/think")
[ "$target" = "../../.claude/skills/think" ] && ok "ссылка относительная" || bad "цель ссылки" "$target"
grep -q 'Body of think' "$WS/.dsh/skills/think/SKILL.md" \
    && ok "навык читается через ссылку" || bad "навык не читается через ссылку"
check "файл настроек DSH не создан" test ! -e "$DSH/cordis.patch.yml"
case "$out" in *"skill links: 2 new"*) ok "итог в выводе" ;; *) bad "итог в выводе" "$out" ;; esac

# --- 3. Second run changes nothing -------------------------------------------
out=$(bash "$SCRIPT" --workspace "$WS" --dsh-home "$DSH" 2>&1); status=$?
case "$out" in
    *"skill links: 0 new, 2 kept, 0 removed"*) [ "$status" -eq 0 ] && ok "повторный запуск ничего не меняет" || bad "повтор: код $status" ;;
    *) bad "повторный запуск" "$out" ;;
esac

# --- 4. --dry-run writes nothing ---------------------------------------------
WS="$WORK/ws4"; DSH="$WORK/dsh4"
mk_workspace "$WS"; mk_dsh "$DSH"
out=$(bash "$SCRIPT" --workspace "$WS" --dsh-home "$DSH" --dry-run 2>&1); status=$?
[ "$status" -eq 0 ] && ok "--dry-run: код 0" || bad "--dry-run: код $status" "$out"
check "--dry-run: .dsh не создан" test ! -e "$WS/.dsh"
case "$out" in *"would link: think"*) ok "--dry-run называет ссылки" ;; *) bad "--dry-run вывод" "$out" ;; esac

# --- 5. --quiet is silent on success -----------------------------------------
WS="$WORK/ws5"; DSH="$WORK/dsh5"
mk_workspace "$WS"; mk_dsh "$DSH"
out=$(bash "$SCRIPT" --workspace "$WS" --dsh-home "$DSH" --quiet 2>&1); status=$?
[ "$status" -eq 0 ] && [ -z "$out" ] && ok "--quiet: тишина при успехе" || bad "--quiet" "код $status, вывод: $out"
[ "$(linked "$WS")" = "think wp-new " ] && ok "--quiet: ссылки созданы" || bad "--quiet: ссылки" "$(linked "$WS")"

# --- 6. Usage errors ---------------------------------------------------------
bash "$SCRIPT" --dsh-home "$DSH" >/dev/null 2>&1; status=$?
[ "$status" -eq 1 ] && ok "без --workspace: код 1" || bad "без --workspace: код $status"
bash "$SCRIPT" --workspace >/dev/null 2>&1; status=$?
[ "$status" -eq 1 ] && ok "--workspace без значения: код 1" || bad "--workspace без значения: код $status"
bash "$SCRIPT" --workspace --quiet >/dev/null 2>&1; status=$?
[ "$status" -eq 1 ] && ok "--workspace, за которым флаг: код 1" || bad "--workspace --quiet: код $status"

# --- 7. The old patch entry is reported, not edited --------------------------
WS="$WORK/ws7"; DSH="$WORK/dsh7"
mk_workspace "$WS"; mk_dsh "$DSH"
printf '%s\n' '# IWE skills bridge: template skills live in .claude/skills, DSH does not look there.' \
    '- id: skill-filesystem' '  config:' '    customSkillDirs:' "      - \"$WS/.claude/skills\"" > "$DSH/cordis.patch.yml"
cp "$DSH/cordis.patch.yml" "$WORK/patch-before"
out=$(bash "$SCRIPT" --workspace "$WS" --dsh-home "$DSH" --quiet 2>&1); status=$?
case "$out" in *"прежняя запись моста"*) ok "старая запись названа и при --quiet" ;; *) bad "старая запись не названа" "$out" ;; esac
cmp -s "$WORK/patch-before" "$DSH/cordis.patch.yml" && ok "файл настроек не изменён" || bad "файл настроек изменён"
[ "$status" -eq 0 ] && ok "старая запись: код 0" || bad "старая запись: код $status"

# --- 8. A foreign folder under a skill name stays ----------------------------
WS="$WORK/ws8"; DSH="$WORK/dsh8"
mk_workspace "$WS"; mk_dsh "$DSH"
mkdir -p "$WS/.dsh/skills/think"; printf 'own\n' > "$WS/.dsh/skills/think/SKILL.md"
out=$(bash "$SCRIPT" --workspace "$WS" --dsh-home "$DSH" 2>&1); status=$?
[ "$(cat "$WS/.dsh/skills/think/SKILL.md")" = "own" ] && ok "чужая папка не тронута" || bad "чужая папка изменена"
case "$out" in *"CONFLICT: think:"*) ok "чужая папка названа" ;; *) bad "чужая папка не названа" "$out" ;; esac
[ "$(linked "$WS")" = "wp-new " ] && ok "остальные ссылки созданы" || bad "ссылки рядом с чужой папкой" "$(linked "$WS")"
out=$(bash "$SCRIPT" --workspace "$WS" --dsh-home "$DSH" --quiet 2>&1); status=$?
case "$out" in *"CONFLICT: think:"*) [ "$status" -eq 0 ] && ok "--quiet: чужая папка названа, код 0" || bad "--quiet конфликт: код $status" ;; *) bad "--quiet: чужая папка не названа" "$out" ;; esac

# --- 9. Links not made: exit 2 -----------------------------------------------
# An unreadable skills folder makes the link program fail; the run must say so.
if [ "$(id -u)" -ne 0 ]; then
    WS="$WORK/ws9"; DSH="$WORK/dsh9"
    mk_workspace "$WS"; mk_dsh "$DSH"
    chmod 000 "$WS/.claude/skills"
    out=$(bash "$SCRIPT" --workspace "$WS" --dsh-home "$DSH" 2>&1); status=$?
    chmod 755 "$WS/.claude/skills"
    [ "$status" -eq 2 ] && ok "сбой программы ссылок: код 2" || bad "сбой программы ссылок: код $status" "$out"
    printf '%s\n' '# IWE skills bridge: old entry' '- id: skill-filesystem' '  config:' '    customSkillDirs: []' > "$DSH/cordis.patch.yml"
    chmod 000 "$WS/.claude/skills"
    out_warn=$(bash "$SCRIPT" --workspace "$WS" --dsh-home "$DSH" 2>&1)
    chmod 755 "$WS/.claude/skills"
    case "$out_warn" in *"прежняя запись"*) ok "старая запись названа и при сбое" ;; *) bad "старая запись не названа при сбое" "$out_warn" ;; esac
    case "$out" in *ERROR*) ok "сбой назван" ;; *) bad "сбой не назван" "$out" ;; esac
fi

# --- 10. A user comment repeating the phrase is not the old entry ------------
WS="$WORK/ws10"; DSH="$WORK/dsh10"
mk_workspace "$WS"; mk_dsh "$DSH"
printf '%s\n' '# my notes about the IWE skills bridge' '[]' > "$DSH/cordis.patch.yml"
out=$(bash "$SCRIPT" --workspace "$WS" --dsh-home "$DSH" --quiet 2>&1)
case "$out" in *"прежняя запись"*) bad "комментарий принят за старую запись" "$out" ;; *) ok "комментарий не принят за старую запись" ;; esac
printf '%s\n' '# IWE skills bridge: kept as a note, entry removed by hand' '[]' > "$DSH/cordis.patch.yml"
out=$(bash "$SCRIPT" --workspace "$WS" --dsh-home "$DSH" --quiet 2>&1)
case "$out" in *"прежняя запись"*) bad "метка без customSkillDirs принята за старую запись" "$out" ;; *) ok "метка без customSkillDirs не принята за старую запись" ;; esac
bash "$SCRIPT" --workspace -q >/dev/null 2>&1; status=$?
[ "$status" -eq 1 ] && ok "--workspace, за которым короткий флаг: код 1" || bad "--workspace -q: код $status"

echo ""
echo "  Итог: $PASS прошло, $FAIL упало"
[ "$FAIL" -eq 0 ]
