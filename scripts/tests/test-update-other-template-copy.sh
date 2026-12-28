#!/usr/bin/env bash
# update.sh started from a second copy of the template must not touch the workspace
# (25.12.2026: a search mirror next to the installed template replaced CLAUDE.md and AGENTS.md).
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
FAILED=0

check() { # <name> <expected status> <actual status>
    if [ "$2" = "$3" ]; then echo "PASS: $1"; else echo "FAIL: $1 (ждали $2, получили $3)"; FAILED=1; fi
}

WS="$TMP/ws"
mkdir -p "$WS/Main Template" "$WS/mirror" "$TMP/home"
for copy in "Main Template" mirror; do
    cp "$ROOT/update.sh" "$WS/$copy/update.sh"
    echo "from $copy" > "$WS/$copy/CLAUDE.md"
done
echo "workspace instructions" > "$WS/CLAUDE.md"
cp "$WS/CLAUDE.md" "$WS/AGENTS.md"

# The real script, up to the first lines after the guard: exit 0 means "let through".
MARK='RULES_BACKUP_RUN=""'
guard_only() { # <template dir>
    awk -v mark="$MARK" '$0 == mark { print "exit 0"; exit } { print }' "$ROOT/update.sh" > "$1/guard.sh"
}
run_guard() { # <template dir> [VAR=value]
    local dir="$1"; shift
    guard_only "$dir"
    env HOME="$TMP/home" "$@" bash "$dir/guard.sh" >"$TMP/out" 2>&1
}
grep -Fxq "$MARK" "$ROOT/update.sh" || { echo "FAIL: метка конца проверки не найдена в update.sh"; exit 1; }

run_guard "$WS/mirror"; check "нет записи об установке: пропуск" 0 $?

printf 'WORKSPACE_DIR="%s"\n' "$WS" > "$WS/.exocortex.env"
run_guard "$WS/mirror"; check "запись без шаблона: пропуск" 0 $?

printf 'IWE_TEMPLATE="%s"\n' "$WS/Main Template" >> "$WS/.exocortex.env"
run_guard "$WS/Main Template"; check "установленный шаблон: пропуск" 0 $?
run_guard "$WS/mirror"; check "соседняя копия: отказ" 1 $?
grep -Fq "$WS/Main Template/update.sh" "$TMP/out"; check "отказ называет нужную команду" 0 $?
run_guard "$WS/mirror" IWE_ALLOW_FOREIGN_TEMPLATE=1; check "осознанная смена: пропуск" 0 $?

# The whole script: refused before any download or write.
for args in "" "--check"; do
    # shellcheck disable=SC2086
    env HOME="$TMP/home" bash "$WS/mirror/update.sh" $args >"$TMP/out" 2>&1
    check "целая программа ${args:-без параметров}: отказ" 1 $?
    grep -Fq "не из той копии шаблона" "$TMP/out"; check "причина отказа та самая" 0 $?
done
grep -Fxq "workspace instructions" "$WS/CLAUDE.md" && cmp -s "$WS/CLAUDE.md" "$WS/AGENTS.md"
check "инструкции рабочей папки целы" 0 $?

ln -s "$WS/Main Template" "$WS/link"
printf 'IWE_TEMPLATE=%s\n' "$WS/link" > "$WS/.exocortex.env"
run_guard "$WS/Main Template"; check "запись через символическую ссылку: пропуск" 0 $?
printf "IWE_TEMPLATE='%s'\n" "$WS/gone" > "$WS/.exocortex.env"
run_guard "$WS/mirror"; check "папки шаблона больше нет: пропуск" 0 $?

# A disposable copy of the whole workspace keeps the record of the original (issue #768).
printf 'IWE_TEMPLATE=%s\n' "$WS/Main Template" > "$WS/.exocortex.env"
cp -R "$WS" "$TMP/ws-copy"
run_guard "$TMP/ws-copy/Main Template"; check "копия всей рабочей папки: пропуск" 0 $?

exit "$FAILED"
