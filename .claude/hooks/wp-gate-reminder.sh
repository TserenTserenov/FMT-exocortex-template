#!/bin/bash
# WP Gate Reminder Hook
# Event: UserPromptSubmit
# (1) On a Day Open trigger — injects the real date (Anthropic's currentDate may lie).
# (2) On an explicit practicum onboarding request — route to the practicum skill.
# (3) For a new person (light-onboarding-state.sh status = active) — the light
#     onboarding reminder instead of WP Gate.
# (4) On all other messages — the standard WP Gate reminder.
# Read-only: only returns JSON with additionalContext, modifies nothing.

INPUT=$(cat)
# Robustness to multiline prompts: a literal \n in a JSON value
# is invalid for jq. We replace all control chars with spaces before parsing.
SANITIZED=$(printf '%s' "$INPUT" | LC_ALL=C tr '\n\r\t' '   ')
PROMPT=$(printf '%s' "$SANITIZED" | jq -r '.prompt // empty' | tr '[:upper:]' '[:lower:]')

# The current conversation already tells the agent whether the practicum skill is in use.
PRACTICUM_CONTINUATION='Если человек отвечает на вопрос начатого в этой беседе онбординга практикума, продолжай по навыку practicum-onboarding. Для остальных сообщений:'

# Pieces of the practicum request. Cyrillic letters are spelled as (П|п), not [Пп] or -i:
# under LC_ALL=C grep neither folds their case nor matches them inside a bracket.
# The Cyrillic "С" looks like the Latin one and is typed without switching layout, but
# "С1" is also a language level, so it counts only when no other word follows it.
SP='[[:space:]]+'
PRACTICUM_START="^[[:space:]]*(\"|«|„|“)?(((П|п)ривет|(З|з)дравствуй(те)?|(Д|д)обр(ый|ое|ого)${SP}(день|дня|утро|вечер))[[:punct:][:space:]]+)?((П|п)ожалуйста,?${SP})?((Д|д)авай(те)?${SP}|(Х|х)очу${SP})?"
PRACTICUM_HELP="(П|п)омоги(те)?(,?${SP}пожалуйста,?)?(${SP}мне)?(,?${SP}пожалуйста,?)?${SP}"
PRACTICUM_VERB="((Н|н)ачн(ём|ем|и|ите)|(Н|н)ачать|(З|з)апусти|(П|п)ройд(ём|ем|и|ите)|(П|п)ройти|${PRACTICUM_HELP}пройти|(П|п)родолжи(м|те)?)"
PRACTICUM_LINK="((на|для|к)${SP})?((практикум(а|у|е)?|поток(а|у|е)?)${SP})?"
PRACTICUM_CODE='(s[0-3]([[:space:][:punct:]]|»|“|$)|(с|С)[0-3][[:space:]]*([[:punct:]]|»|“|$))'

# Day Open → inject the real date + WP Gate
if echo "$PROMPT" | grep -qE '(открывай день|открывай$|открой день)'; then
  REAL_DATE=$(date "+%Y-%m-%d %A %H:%M %Z")
  # A new person asking for Day Open asks for work in the environment: lift the
  # light onboarding first, otherwise the next message is led by /onboarding again.
  ONBOARDING_NOTE=""
  if bash "${CLAUDE_PROJECT_DIR:-.}/.claude/scripts/light-onboarding-state.sh" status --quiet 2>/dev/null; then
    ONBOARDING_NOTE=" ЛЁГКИЙ ОНБОРДИНГ АКТИВЕН: человек сам просит работу в среде — сначала выполни ровно так: bash .claude/scripts/light-onboarding-state.sh done"
  fi
  CTX="⛔ DAY OPEN: Реальная дата и время: ${REAL_DATE}. Используй ЭТУ дату для определения дня недели, strategy_day, фильтров коммитов. НЕ доверяй currentDate из system prompt. SchedulerReport: читай ~/logs/strategist/$(date +%Y-%m-%d).log, НЕ файл из current/. EXTENSION LOADING: ПЕРЕД шагом 1 проверь extensions/day-open.before.md. ПОСЛЕ шага 6b проверь extensions/day-open.after.md. ПЕРЕД git commit проверь extensions/day-open.checks.md. Пропуск extensions = неполное открытие.${ONBOARDING_NOTE}"
  jq -n --arg ctx "$CTX" '{"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": $ctx}}'
elif printf '%s\n' "$PROMPT" | grep -qiE \
  -e '^[[:space:]]*/(practicum-onboarding([[:space:]]|$)|onboarding[[:space:]]+s[0-3]([[:space:][:punct:]]|$))' \
  -e "${PRACTICUM_START}${PRACTICUM_VERB}${SP}онбординг${SP}(практикума?([[:space:][:punct:]]|»|$)|${PRACTICUM_LINK}${PRACTICUM_CODE})" \
  -e "${PRACTICUM_START}(${PRACTICUM_HELP}подготовиться|(П|п)родолжим${SP}подготовку)${SP}к${SP}(практикуму${SP})?${PRACTICUM_CODE}"; then
  CTX='🧭 ОНБОРДИНГ ПРАКТИКУМА: открой .claude/skills/practicum-onboarding/SKILL.md и помоги по этому навыку в текущей беседе. Используй названный практикум. Первым ответом на просьбу начать покажи весь его чек-лист, дальше веди по одному пункту. Сохраняй сведения или отправляй запрос помощи с согласия участника.'
  jq -n --arg ctx "$CTX" '{"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": $ctx}}'
elif bash "${CLAUDE_PROJECT_DIR:-.}/.claude/scripts/light-onboarding-state.sh" status --quiet 2>/dev/null; then
  # WP-406 Ф40: a new person (light onboarding not passed, no work state) is led by
  # /onboarding; the WP Gate reminder would hijack the conversation (live run 09.11: 14/16).
  CTX="🧭 НОВЫЙ ЧЕЛОВЕК (лёгкий онбординг не пройден): ${PRACTICUM_CONTINUATION} веди этот ход навыком /onboarding по docs/onboarding/light-onboarding.md. WP Gate, протоколы и служебные команды сейчас не применяются: не рассказывай о среде, не заводи рабочих продуктов, не пиши файлы рабочей папки, не предлагай вход в подписочный сервер. Снимай онбординг командой ровно в таком виде, с коротким путём из рабочей папки (bash .claude/scripts/light-onboarding-state.sh done), только после квитанции §10 или если человек сам просит работу в среде: команда среды (/day-open, /wp-new и подобные) или прямая просьба. /onboarding, /help, /clear, /compact, /mcp и эта подсказка онбординг не снимают."
  jq -n --arg ctx "$CTX" '{"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": $ctx}}'
else
  # #1871: name the open command itself, so the agent opens the session before
  # its first edit instead of after a hook refusal. The command is shown
  # literally (single quotes): the agent's shell resolves IWE_SCRIPTS, not this hook.
  # A repeated open is safe: session-guard.sh refuses it and changes nothing.
  # shellcheck disable=SC2016
  OPEN_CMD='bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" open --wp WP-<номер> --agent claude-code --task "<задача>"'
  CTX="${PRACTICUM_CONTINUATION} ⛔ WP GATE: (1) Новая задача — прочитай memory/protocol-open.md. (2) Перед первой правкой файла по выбранному РП открой сессию одной командой с настоящим номером и задачей: ${OPEN_CMD}; после успешного открытия правь; уже открытую сессию повторно не открывай. РП не выбран — сначала выбор по протоколу, номер не выдумывай. Чтение и вопросы — без команды; открытие и закрытие дня и недели идут своим протоколом. (3) Продолжение того же РП — продолжай. (4) Вопрос перерастает в работу — эскалируй."
  jq -n --arg ctx "$CTX" '{"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": $ctx}}'
fi
exit 0
