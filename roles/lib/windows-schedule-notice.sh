#!/usr/bin/env bash
# windows-schedule-notice.sh — sourced by roles/*/install.sh (issue #1917).
# On Windows (Git Bash / MSYS) role installers cannot schedule anything; instead of the
# former one-line skip they print the loud notice with ready Task Scheduler commands.
# Returns 0 when it handled Windows (the caller then exits 0), 1 on any other platform.

iwe_windows_schedule_notice() {
    case "$(uname -s)" in
        MINGW*|MSYS*|CYGWIN*) ;;
        *) return 1 ;;
    esac
    local lib_dir hint
    lib_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    # Template clone: roles/lib -> scripts/. Runtime copy: fall back to IWE_TEMPLATE.
    hint="$lib_dir/../../scripts/windows-role-schedule.sh"
    [ -f "$hint" ] || hint="${IWE_TEMPLATE:-}/scripts/windows-role-schedule.sh"
    if [ -f "$hint" ]; then
        bash "$hint" ${IWE_WORKSPACE:+--workspace "$IWE_WORKSPACE"} \
            || echo "  ⚠ подсказка по расписанию Windows не напечаталась (код $?): bash \"$hint\" --workspace <папка IWE>" >&2
    else
        echo "  ⚠ Windows: расписание ролей IWE НЕ установлено, подсказки нет (не найден windows-role-schedule.sh)." >&2
    fi
    return 0
}
