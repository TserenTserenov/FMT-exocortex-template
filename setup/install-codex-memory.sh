#!/bin/bash
# install-codex-memory.sh — let Codex write into the memory folder it shares with Claude Code.
#
# Why: <workspace>/memory is a link to a folder outside the workspace, and the Codex sandbox
# writes only inside the workspace. The person runs this when switching to Codex: it widens
# the sandbox with a path of their own machine, so neither setup.sh nor update.sh does it.
#
# Codex does not add up writable_roots of ~/.codex/config.toml and of the project config:
# the project list replaces the user's one (checked 2026-12-08, codex-cli 0.169). So the
# section is written only while no other list exists, and removed once the user has one.
#
# Usage:  install-codex-memory.sh --workspace DIR
# Exit 0: the command opened the memory itself (or it needs no opening). Exit 1: it opened
# nothing, the output says what to check. The user's own sandbox settings are never read as
# proof of access: telling that from TOML takes a parser, and a wrong "done" is the worse error.
# Safe to re-run: after the memory folder moved it replaces the old path.
set -euo pipefail

GRANT_BEGIN='# >>> IWE shared memory: written by setup/install-codex-memory.sh, do not edit inside'
GRANT_END='# <<< IWE shared memory'
UPDATED_CONFIG=""
trap 'rm -f "$UPDATED_CONFIG"' EXIT

# The config without the section, matched only in the exact shape write_config() gives it.
without_grant() {
    awk -v begin="$GRANT_BEGIN" -v end="$GRANT_END" '
        { line[NR] = $0 }
        END {
            for (i = 1; i <= NR; i++) {
                if (line[i] == begin && line[i+1] == "[sandbox_workspace_write]" \
                    && line[i+2] ~ /^writable_roots = \["[^"]*"\]$/ && line[i+3] == end) { i += 3; continue }
                print line[i]
            }
        }' "$1"
}

has_grant() { [ "$(without_grant "$1" | awk 'END { print NR }')" -lt "$(awk 'END { print NR }' "$1")" ]; }

# mentions PATTERN — stdin has PATTERN (extended regexp) outside TOML comments.
mentions() { sed 's/#.*//' | grep -E -- "$1" >/dev/null; }

# how_to_add FILE MEMORY — what to type into FILE. A second [sandbox_workspace_write]
# section makes the whole file unreadable for Codex, so it is offered only when there is none.
how_to_add() {
    if [ -f "$1" ] && mentions 'writable_roots' <"$1"; then
        printf '    В файле %s в списке writable_roots должна быть строка (дописывается через запятую):\n      "%s"\n' "$1" "$2"
    elif [ -f "$1" ] && mentions 'sandbox_workspace_write' <"$1"; then
        printf '    В файле %s к вашим настройкам sandbox_workspace_write добавьте строку (второй такой раздел не создавайте):\n      writable_roots = ["%s"]\n' "$1" "$2"
    else
        printf '    В конец файла %s добавьте две строки:\n      [sandbox_workspace_write]\n      writable_roots = ["%s"]\n' "$1" "$2"
    fi
    printf '    Если это там уже есть, больше ничего делать не нужно.\n'
}

# refuse REASON [FILE MEMORY] — with FILE the person is told how to add the path there.
refuse() {
    printf '  ✗ Команда доступ к памяти не открывала: %s\n' "$1" >&2
    if [ $# -eq 3 ]; then how_to_add "$2" "$3" >&2; fi
    exit 1
}

# write_config CONFIG [MEMORY] — CONFIG without the section, plus a new one for MEMORY if given.
write_config() {
    local config="$1" memory="${2:-}"
    UPDATED_CONFIG=$(mktemp "$(dirname "$config")/.config.toml.XXXXXX" 2>/dev/null) \
        || refuse "нет прав на запись в папку $(dirname "$config")."
    cp -p "$config" "$UPDATED_CONFIG"
    {
        without_grant "$config"
        if [ -n "$memory" ]; then
            printf '%s\n[sandbox_workspace_write]\nwritable_roots = ["%s"]\n%s\n' "$GRANT_BEGIN" "$memory" "$GRANT_END"
        fi
    } >"$UPDATED_CONFIG"
    mv -f "$UPDATED_CONFIG" "$config"
}

grant() {
    local workspace="$1" config user_config memory workspace_real
    config="$workspace/.codex/config.toml"
    user_config="${CODEX_HOME:-$HOME/.codex}/config.toml"
    [ -f "$config" ] || refuse "нет файла $config (запустите установку или обновление IWE)."
    [ -f "$workspace/memory/MEMORY.md" ] || refuse "нет файла $workspace/memory/MEMORY.md."
    memory=$(cd "$workspace/memory" && pwd -P)
    workspace_real=$(cd "$workspace" && pwd -P)
    case "$memory/" in
        "$workspace_real"/*) echo "  ✓ Память лежит внутри рабочей папки, Codex уже может писать в неё."; return 0 ;;
    esac
    # Only the folder setup.sh creates is opened without asking: a link to anything else
    # (a home folder, a notes vault) would hand Codex far more than the memory.
    local expected=true
    case "$memory" in */.claude/projects/*/memory) ;; *) expected=false ;; esac
    # Git Bash on Windows: Codex needs the drive-letter form of the path.
    if command -v cygpath >/dev/null 2>&1; then memory=$(cygpath -m "$memory"); fi
    case "$memory" in
        *[[:cntrl:]\"\\]*) refuse "в пути к памяти есть кавычка, обратная черта или перевод строки." ;;
    esac
    $expected || refuse "memory ведёт не в папку памяти Claude Code, а в $memory." "$config" "$memory"
    if [ -L "$config" ] || [ -L "$workspace/.codex" ]; then
        refuse "$config подключён ссылкой, это ваш файл." "$config" "$memory"
    fi

    # Any sandbox setting of the user's wins. A list in the project config replaces the one
    # in the user config, so our section would silently disable theirs, and a second
    # section in the same file breaks it: ours goes away first.
    local theirs=""
    if without_grant "$config" | mentions 'sandbox_workspace_write|writable_roots'; then
        theirs="$config"
    elif [ -f "$user_config" ] && mentions 'writable_roots' <"$user_config"; then
        theirs="$user_config"
    fi
    if [ -n "$theirs" ]; then
        if has_grant "$config"; then
            write_config "$config"
            echo "  Раздел IWE убран из $config: у вас появились свои настройки песочницы."
        fi
        refuse "в $theirs есть ваши настройки песочницы, команда их не меняет." "$theirs" "$memory"
    fi
    write_config "$config" "$memory"
    echo "  ✓ Путь к памяти добавлен: $memory"
    echo "    Перезапустите Codex. Действует в доверенном проекте, когда песочница разрешает запись (workspace-write)."
}

[ $# -eq 2 ] && [ "$1" = --workspace ] || { echo "usage: install-codex-memory.sh --workspace DIR" >&2; exit 2; }
grant "$2"
