#!/usr/bin/env bash
# Regression coverage for issue #1743: the protocol skills named TodoWrite the default tool and
# manual numbering the fallback, while some Claude Code builds with
# CLAUDE_CODE_ENABLE_TODO_TOOLS=1 give TaskCreate/TaskUpdate instead of TodoWrite. Every agent
# then reported "TodoWrite is unavailable" and ran the protocol without a task list.
# Every protocol skill must carry the same normative sentence (whichever task tool the session
# gives; manual numbering only when neither is given), and no skill may keep the old wording.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
SKILLS="${SKILLS_DIR:-$ROOT/.claude/skills}"
PROTOCOLS="${PROTOCOLS_DIR:-$ROOT/memory}"

CANON='Список задач — инструмент, который выдан в этой сессии: TodoWrite или TaskCreate/TaskUpdate (в части сборок Claude Code при `CLAUDE_CODE_ENABLE_TODO_TOOLS=1` выдаётся только второй; отложенный инструмент сначала загрузить поиском инструментов). Ручная нумерация («Шаг X из Y: <название> — выполнен») — только если нет ни того, ни другого: сообщить пилоту одной строкой и записать факт замены в отчёт (issues #561, #563, #1743).'

PROTOCOL_SKILLS=(day-open/SKILL.md day-close/SKILL.md week-close/SKILL.md month-close/SKILL.md run-protocol/SKILL.md)
OLD_WORDING=(
    'Инструмент по умолчанию — TodoWrite'
    'Инструмент по умолчанию — список задач сессии (TodoWrite)'
    'TodoWrite недоступен'
    'через TodoWrite'
    'в TodoWrite, а при его недоступности'
    'шаги в TodoWrite'
    'SKILL.md + TodoWrite'
)

fail=0
for rel in "${PROTOCOL_SKILLS[@]}"; do
    file="$SKILLS/$rel"
    if [ ! -f "$file" ]; then
        echo "  ❌ FAIL: $rel: file is missing" >&2
        fail=1
        continue
    fi
    count=$(grep -cF -- "$CANON" "$file")
    if [ "$count" = 1 ]; then
        echo "  ✅ PASS: $rel carries the normative task-list sentence once"
    else
        echo "  ❌ FAIL: $rel carries the normative task-list sentence $count times, expected 1" >&2
        fail=1
    fi
done

for old in "${OLD_WORDING[@]}"; do
    hits=$(grep -rlF -- "$old" "$SKILLS" "$PROTOCOLS" 2>/dev/null || true)
    if [ -z "$hits" ]; then
        echo "  ✅ PASS: no skill or protocol says «${old}»"
    else
        echo "  ❌ FAIL: old wording «${old}» remains in: $(printf '%s' "$hits" | tr '\n' ' ')" >&2
        fail=1
    fi
done

if [ "$fail" -eq 0 ]; then
    echo "test-1743-task-tools: all passed"
else
    echo "test-1743-task-tools: FAILED" >&2
fi
exit "$fail"
