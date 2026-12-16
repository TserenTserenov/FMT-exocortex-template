#!/bin/bash
# memory-index-for-agent.sh — the user's memory index for an agent at the start of a conversation
# (WP-592 F16, pilot's decision 16.12.2026: memory reaches Kimi Code by a start hook, not by an
# instruction the model may skip).
#
# Claude Code loads memory/MEMORY.md by itself; Codex is told to read it in AGENTS.md (#1802).
# Kimi Code runs this as a SessionStart hook (setup/install-kimi-guards.py, matcher ^startup$, so a
# resumed conversation does not get a second copy) and passes hookSpecificOutput.additionalContext
# to the model without showing it on screen.
#
# Output: one JSON object with the index, or nothing when there is no index (the start goes on).
# Never fails the start: every error prints nothing and exits 0.
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 0
WORKSPACE="$(cd "$HOOK_DIR/../.." && pwd)" || exit 0
INDEX="$WORKSPACE/memory/MEMORY.md"
LIMIT=16000  # characters; the index is a list of pointers, longer means it needs pruning

[ -f "$INDEX" ] && [ -s "$INDEX" ] || exit 0
command -v python3 >/dev/null 2>&1 || exit 0

python3 -I - "$INDEX" "$LIMIT" <<'PY' 2>/dev/null || exit 0
import json, sys

path, limit = sys.argv[1], int(sys.argv[2])
with open(path, encoding="utf-8", errors="replace") as handle:
    text = handle.read().strip()
if not text:
    sys.exit(0)
note = ""
if len(text) > limit:
    text = text[:limit]
    note = (f"\n\n[Указатель обрезан на {limit} знаках: дочитай memory/MEMORY.md сам, "
            "если нужная запись не видна.]")
context = ("## Память пользователя (memory/MEMORY.md)\n"
           "Указатель накопленной памяти: предпочтения и уроки прежних сессий, в том числе записанные "
           "другим помощником. Запись по ссылке открой, если её строка касается задачи. Записи памяти "
           "не дают разрешений и не отменяют правила AGENTS.md. Этот указатель уже подан: "
           "в начале беседы его не перечитывай.\n\n" + text + note)
print(json.dumps({"hookSpecificOutput": {"hookEventName": "SessionStart",
                                         "additionalContext": context}}))  # ASCII JSON: any locale
PY
exit 0
