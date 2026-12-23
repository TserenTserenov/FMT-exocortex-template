#!/usr/bin/env bash
# windows-role-schedule.sh — tell a Windows (Git Bash) user that IWE roles are not scheduled
# and print ready Task Scheduler commands (issue #1917).
#
# Role installers know launchd (macOS) and systemd/cron (Linux) only. On Windows they used
# to print one line and exit 0, so nobody noticed that the morning plan, the strategy-session
# prep and the week review never ran. This script prints a loud notice and one `schtasks`
# command per task, to be run in the Windows command prompt (cmd.exe).
#
# Two tasks are enough: the synchronizer dispatcher keeps its own per-day / per-week state
# (roles/synchronizer/scripts/scheduler.sh: ran_today / ran_this_week) and starts the
# strategist scenarios itself, so running it hourly is a catch-up, not a repeat; the
# extractor inbox check runs every 3 hours, as its systemd timer does.
#
# Usage: windows-role-schedule.sh [--workspace DIR] [--bash-exe WINDOWS_PATH]
# Exit: 0 printed, 2 bad arguments, 3 a path cannot be quoted safely.
set -euo pipefail

WORKSPACE="${IWE_WORKSPACE:-}"
BASH_EXE='C:\Program Files\Git\bin\bash.exe'
while [ "$#" -gt 0 ]; do
    case "$1" in
        --workspace) [ "$#" -ge 2 ] || { echo "windows-role-schedule: --workspace requires a value" >&2; exit 2; }
            WORKSPACE="$2"; shift 2 ;;
        --bash-exe) [ "$#" -ge 2 ] || { echo "windows-role-schedule: --bash-exe requires a value" >&2; exit 2; }
            BASH_EXE="$2"; shift 2 ;;
        *) echo "windows-role-schedule: unknown argument '$1'" >&2; exit 2 ;;
    esac
done
[ -n "$WORKSPACE" ] || { echo "windows-role-schedule: workspace unknown (set IWE_WORKSPACE or pass --workspace)" >&2; exit 2; }
RUNTIME="${IWE_RUNTIME:-$WORKSPACE/.iwe-runtime}"

# Paths go inside single quotes for bash and inside double quotes for schtasks. cmd.exe
# does not know the \" escape, so the inner part of /TR is outside cmd's quotes: a quote,
# a cmd operator (& | < > ^ ( ) !) or a %VAR% in a path would be run or expanded by cmd.
for value in "$WORKSPACE" "$RUNTIME" "$BASH_EXE"; do
    case "$value" in
        *"'"*|*'"'*|*'&'*|*'|'*|*'<'*|*'>'*|*'^'*|*'%'*|*'('*|*')'*|*'!'*)
            echo "windows-role-schedule: path contains a character cmd.exe would interpret, create the tasks by hand: $value" >&2
            exit 3 ;;
    esac
done

# The tasks may already be there (the person ran the commands earlier).
if command -v schtasks >/dev/null 2>&1 && MSYS_NO_PATHCONV=1 schtasks /Query /TN 'IWE\synchronizer-dispatch' >/dev/null 2>&1; then
    echo "✅ Windows: расписание ролей IWE поставлено (задание IWE\\synchronizer-dispatch есть в Планировщике)."
    exit 0
fi

# Task Scheduler rejects a /TR value longer than 261 characters.
TR_LIMIT=261

# One schtasks line. $1 task name, $2 schedule flags, $3 role script relative to the runtime, $4 its argument.
task_line() {
    local inner tr
    # No redirection here: cmd.exe would take `2>` as its own. Non-interactive bash reports a
    # missing .iwe-paths and goes on.
    inner=". '$WORKSPACE/.iwe-paths'; exec bash '$RUNTIME/$3' $4"
    tr="\"$BASH_EXE\" -lc \"$inner\""
    if [ "${#tr}" -gt "$TR_LIMIT" ]; then
        echo "   ⚠ команда задания «$1» длиннее ${TR_LIMIT} знаков (${#tr}), Windows её не примет;"
        echo "     заведите задание вручную в «Планировщике заданий»: программа $BASH_EXE, аргументы -lc \"$inner\""
        return
    fi
    printf 'schtasks /Create /F /TN "IWE\\%s" %s /TR "%s"\n' "$1" "$2" "${tr//\"/\\\"}"
}

cat <<EOF
⚠️  Windows: расписание ролей IWE НЕ установлено.
   Без него не запускаются сами: утренний план дня, подготовка к стратегической сессии,
   разбор недели и разбор входящих заметок. Открытие дня по фразе «открывай» работает.
   Лучший путь: WSL2. Там IWE работает как на Linux и ставит расписание сам
   (docs/PLATFORM-COMPAT.md). Git Bash поддерживается без гарантий.
   Остаться в Git Bash: выполните в командной строке Windows (cmd.exe, не Git Bash)
   две команды ниже. Задания запустят Git Bash и роли IWE от вашего имени.

EOF
task_line "synchronizer-dispatch" "/SC HOURLY /MO 1 /ST 00:05" "roles/synchronizer/scripts/scheduler.sh" "dispatch"
task_line "extractor-inbox-check" "/SC HOURLY /MO 3 /ST 00:15" "roles/extractor/scripts/extractor.sh" "inbox-check"
cat <<EOF

   Проверить: schtasks /Query /TN "IWE\\synchronizer-dispatch"
   Убрать:    schtasks /Delete /F /TN "IWE\\synchronizer-dispatch"  (и так же для второго)
   Пропущенный запуск при выключенном компьютере Windows по умолчанию не повторяет:
   включите «Запускать задачу как можно скорее после пропуска» в свойствах задания.
EOF
