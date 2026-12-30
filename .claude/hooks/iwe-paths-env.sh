#!/usr/bin/env bash
# SessionStart: copy the IWE_* path variables from the workspace's .iwe-paths into Claude
# Code's session environment file (CLAUDE_ENV_FILE). Claude Code runs that file before every
# Bash command of the session, so skills find the template's scripts through IWE_SCRIPTS even
# in a non-interactive shell that never reads ~/.bashrc or ~/.zshenv (issue #1785: Windows Git
# Bash, where every `${IWE_SCRIPTS:-$HOME/IWE/scripts}` fell back to a folder without them).
#
# .iwe-paths is parsed, never sourced or executed. A line is taken only if it is exactly
#   export IWE_NAME="value"
# with no double quote, backquote or backslash inside the value, and every `$` in it is a
# reference $IWE_X or ${IWE_X} to a variable defined on an earlier line; the reference is
# substituted here. Anything else is skipped with a note on stderr. The value written to
# CLAUDE_ENV_FILE is re-quoted with printf %q, never copied from the source line.
# A variable already set in the environment is kept, not overwritten (an explicit choice of
# the user wins); later references use that value. The block is written once per session file:
# resume, clear and compact run SessionStart again and find it.
# Best effort: any problem exits 0 and never blocks the start of a session.
set -uo pipefail

ENV_FILE="${CLAUDE_ENV_FILE:-}"
[ -n "$ENV_FILE" ] || exit 0
PATHS_FILE="${CLAUDE_PROJECT_DIR:-$PWD}/.iwe-paths"
[ -f "$PATHS_FILE" ] || exit 0

MARK="# iwe-paths-env (#1785): IWE_* paths from .iwe-paths"
if [ -f "$ENV_FILE" ] && grep -qxF -- "$MARK" "$ENV_FILE"; then
    exit 0
fi

# POSIX classes, not A-Z / a-z ranges: a range follows the locale's collation and may take in
# the other case.
LINE_RE='^export (IWE_[[:upper:][:digit:]_]+)="([^"`\\]*)"$'
REF_RE='^([^$]*)[$](\{(IWE_[[:upper:][:digit:]_]+)\}|(IWE_[[:upper:][:digit:]_]+))(.*)$'

skip() {
    echo "⚠️ [iwe-paths-env] строка ${1} файла .iwe-paths пропущена: ${2}" >&2
}

# resolve_value RAW — RAW with every $IWE_X / ${IWE_X} replaced by the value known for it;
# fails when a reference is unknown or a `$` of any other kind remains.
resolve_value() {
    local rest="$1" value="" ref known
    while [[ "$rest" =~ $REF_RE ]]; do
        ref="${BASH_REMATCH[3]:-${BASH_REMATCH[4]}}"
        known="_iwe_known_${ref}"
        [ -n "${!known+x}" ] || return 1
        value+="${BASH_REMATCH[1]}${!known}"
        rest="${BASH_REMATCH[5]}"
    done
    case "$rest" in *'$'*) return 1 ;; esac
    printf '%s' "${value}${rest}"
}

# A bare reference followed by a lower-case letter ($IWE_WORKSPACEfoo) is a different, unset
# variable for bash; refuse it rather than read it as $IWE_WORKSPACE + "foo".
BARE_REF_GLUED_RE='[$]IWE_[[:upper:][:digit:]_]*[[:lower:]]'

exports=()
line_no=0
while IFS= read -r line || [ -n "$line" ]; do
    line_no=$((line_no + 1))
    line="${line%$'\r'}"
    case "$line" in '' | '#'*) continue ;; esac
    if ! [[ "$line" =~ $LINE_RE ]]; then
        skip "$line_no" "не вида export IWE_ИМЯ=\"путь\""
        continue
    fi
    name="${BASH_REMATCH[1]}"
    raw="${BASH_REMATCH[2]}"
    if [[ "$raw" =~ $BARE_REF_GLUED_RE ]] || ! value=$(resolve_value "$raw"); then
        skip "$line_no" "в значении ${name} есть \$, который не ссылается на заданную выше IWE_-переменную"
        continue
    fi
    if [ -n "${!name:-}" ]; then
        value="${!name}"   # already set by the user: keep it, and let later references use it
    elif [ -n "$value" ]; then
        printf -v quoted '%q' "$value"
        exports+=("export ${name}=${quoted}")
    fi
    printf -v "_iwe_known_${name}" '%s' "$value"
done < "$PATHS_FILE"

[ "${#exports[@]}" -gt 0 ] || exit 0
{
    # Another hook may have left the shared file without a final newline: start on a new line,
    # or the mark sticks to that hook's last variable and corrupts it.
    if [ -s "$ENV_FILE" ] && [ -n "$(tail -c 1 "$ENV_FILE")" ]; then
        printf '\n'
    fi
    printf '%s\n' "$MARK"
    printf '%s\n' "${exports[@]}"
} >> "$ENV_FILE" 2>/dev/null || echo "⚠️ [iwe-paths-env] не удалось записать пути в файл окружения сессии" >&2
exit 0
