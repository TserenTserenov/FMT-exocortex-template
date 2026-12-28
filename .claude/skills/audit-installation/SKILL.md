---
name: audit-installation
description: Аудит пользовательской инсталляции IWE. Запускает scripts/iwe-audit.sh + MCP healthcheck + smoke-test ритуала через sentinel-механику (контракт dry-run-contract.md), передаёт отчёт subagent'у в роли VR.R.002 Аудитор (context isolation) → verdict ✅/⚠️/❌ по 6 компонентам (Inventory, L1 drift, репозиторий стратегии, L3 customizations, MCP, ритуал). Используй после restore из бэкапа, после update.sh, или при еженедельной сверке.
argument-hint: "[--skip-mcp] [--critical]"
version: 1.0.1
layer: L1
status: active
browser_safe: false
triggers:
  slash: [/audit-installation]
  phrases: []
routing:
  executor: haiku
  deterministic: false
agents: single
interaction: multi-step
gates_required: []
gates_enforced: []
gates_rationale: "операционный скилл; WP Gate применим только при создании нового РП, не для операционных вызовов"
audience: user
runs_on: [claude]
---

# Аудит инсталляции IWE

> **Service Clause:** [VR.SC.005-installation-audit](https://github.com/{{GITHUB_USER}}/PACK-verification/blob/main/pack/verification/08-service-clauses/VR.SC.005-installation-audit.md)
> **Роль:** VR.R.002 Аудитор (PACK-verification) — субагент с context isolation
> **Принцип:** детектор отчитывается, оператор делает (см. `scripts/iwe-drift.sh:7-11`). Auto-fix не входит в обещание.

Аргументы: $ARGUMENTS

## When to use

Аудит пользовательской инсталляции IWE. Запускает scripts/iwe-audit.sh + MCP healthcheck + smoke-test ритуала через sentinel-механику (контракт dry-run-contract.md), передаёт отчёт subagent'у в роли VR.R.002 Аудитор (context isolation) → verdict ✅/⚠️/❌ по 6 компонентам (Inventory, L1 drift, репозиторий стратегии, L3 customizations, MCP, ритуал). Используй после restore из бэкапа, после update.sh, или при еженедельной сверке.

## Обещание

За ≤5 минут — markdown-отчёт ✅/⚠️/❌ по 6 компонентам инсталляции:
1. **Inventory** — все ли критичные L1-файлы (CLAUDE.md, скиллы, протоколы) на месте
2. **L1 drift** — расхождения с FMT-exocortex-template
3. **Репозиторий стратегии** — git status + diff с FMT-strategy-template
4. **L3 customizations** — extensions/, отличия params.yaml от skeleton, AUTHOR-ONLY зоны
5. **MCP healthcheck** — 4 tools отвечают (с уважением к подписочному гейтингу DP.SC.112)
6. **Ритуал smoke-test** — `/run-protocol close day` запускается под sentinel-защитой, доходит до write-шагов (см. `memory/dry-run-contract.md`)

Verdict выносит subagent в роли Аудитора, читая отчёт **без знаний о текущей сессии** (context isolation).

**Только Claude Code.** Репетиция ритуала (Шаг 2.5) защищена хуком, который вызывает только Claude Code: Kimi Code CLI его не вызывает, Codex — лишь после двух разрешений пользователя (issue #1124), и `dry-run-begin.sh` в них отказывает намеренно. Поэтому навык не выдаётся Kimi и Codex (`runs_on: [claude]`); запускайте /audit-installation из Claude Code.

## Шаг 1. Детерминированные проверки (bash)

Найти и запустить `iwe-audit.sh` через fallback-цепочку (author-mode → workspace, user-mode → `$IWE_SCRIPTS` из `~/.iwe-paths`):

```bash
# issue #688: a non-interactive top-level Bash call doesn't go through
# .bashrc/.zshenv (interactive-shell guard) or BASH_ENV (read before the
# harness can set it) — $IWE_SCRIPTS is unset here on plenty of real
# installs even though ~/.iwe-paths exists and is correct. Source it
# directly, in this same shell, before reading the variable — `.` doesn't
# depend on interactive/BASH_ENV machinery at all.
# issue #932: the installer writes <workspace>/.iwe-paths (install-iwe-paths.sh);
# $HOME/.iwe-paths is the legacy location, tried last.
IWE_PATHS="${IWE_PATHS_FILE:-}"
if [ -z "$IWE_PATHS" ]; then
    for _c in "${IWE_WORKSPACE:-}/.iwe-paths" "${WORKSPACE_DIR:-}/.iwe-paths" \
              "$PWD/.iwe-paths" "${IWE_WORKSPACE:-$HOME/IWE}/.iwe-paths" "$HOME/.iwe-paths"; do
        [ -r "$_c" ] && { IWE_PATHS="$_c"; break; }
    done
fi
[ -n "$IWE_PATHS" ] && [ -r "$IWE_PATHS" ] && . "$IWE_PATHS"
if [ -n "${IWE_SCRIPTS:-}" ] && [ -f "$IWE_SCRIPTS/iwe-audit.sh" ]; then
    # $IWE_SCRIPTS first (#566): the hardcoded workspace copy, when it exists at
    # all, is a stale leftover — the installer points IWE_SCRIPTS at the template.
    AUDIT_SCRIPT="$IWE_SCRIPTS/iwe-audit.sh"
elif [ -f "${IWE_WORKSPACE:-$HOME/IWE}/scripts/iwe-audit.sh" ]; then
    AUDIT_SCRIPT="${IWE_WORKSPACE:-$HOME/IWE}/scripts/iwe-audit.sh"
else
    echo "iwe-audit.sh не найден. \$IWE_PATHS ($IWE_PATHS) не даёт рабочий \$IWE_SCRIPTS — проверь, что файл существует и содержит export IWE_SCRIPTS=... (запусти setup.sh из FMT-шаблона, если файла нет)."
    exit 1
fi
bash "$AUDIT_SCRIPT" $([ "${ARGUMENTS:-}" = "--critical" ] && echo "--critical")
```

Сохранить вывод в переменную `bash_report`. Проверить exit code:
- 0 → bash-часть ✅
- 1 → warnings (отметить, продолжать)
- 2 → critical gaps в bash-проверках (отметить, продолжать — Аудитор оценит совокупно с MCP)

Скрипт покрывает разделы 1-3 отчёта (Inventory, L1 drift, репозиторий стратегии).

## Шаг 2. MCP healthcheck (если не `--skip-mcp`)

Параллельно вызвать 5 MCP tool'ов с минимальной нагрузкой, замерить латентность. Имена даны без префикса: полное имя инструмента зависит от того, как назван коннектор MCP в этой установке (например `mcp__claude_ai_IWE__…` или `mcp__claude_ai_Aisystant_MCP__…`) — взять тот префикс, под которым инструменты реально видны (issue #1440).

| Tool | Параметры | Уровень | Что считаем |
|------|-----------|---------|-------------|
| `knowledge_search` | `query: "test"`, `limit: 1` | бесплатный | ✅ если ответ <15s |
| `knowledge_list_sources` | (без параметров) | бесплатный | ✅ если ответ |
| `github_status` | (без параметров) | **подписочный** | ✅ если ответ; **отказ подписки → ⏸️** (не считать failure) |
| `personal_search` | `query: "ping"`, `limit: 1` | **подписочный** | ✅ если ответ; **403/subscription_required → ⏸️** (не считать failure) |
| `dt_read_digital_twin` | `path: "/"` | **подписочный** | ✅ если ответ; **403/subscription_required → ⏸️** (не считать failure) |

Двойник проверяется по корню `/`, а не по разделу: незаполненная категория метамодели (например `1_declarative`) отвечает `Path not found`, и исправная установка получала ложный ❌ (#932).

**Подписочное гейтование (DP.SC.112).** `personal_*`, `dt_*` и `github_status` требуют действующей подписки (запись в `subscription_grants`); бесплатно доступны только `knowledge_search`, `knowledge_get_document`, `knowledge_list_sources`. Отказ приходит либо кодом 403/subscription_required, либо текстом «требуется активная подписка» — оба случая одинаково ⏸️. Без подписки — это **не сбой инсталляции**, а ожидаемый отказ. Помечать как ⏸️ subscription_required, не ❌. Coverage считать только по доступным для пользователя tool'ам.

Сформировать markdown-секцию `## 4. MCP healthcheck`:

```markdown
## Algorithm

## 4. MCP healthcheck

| Tool | Статус | Латентность | Примечание |
|------|--------|-------------|------------|
| personal_search | ✅/❌ | Nms | ... |
| knowledge_search | ✅/❌ | Nms | ... |
| knowledge_list_sources | ✅/❌ | Nms | ... |
| github_status | ✅/❌/⏸️ | Nms | ... |
| dt_read_digital_twin | ✅/❌ | Nms | ... |

Coverage: N/5
```

Если `--skip-mcp` → секция «⏸️ MCP healthcheck — пропущен по флагу».

## Шаг 2.5. Smoke-test ритуала (sentinel + subagent)

> **Контракт:** [memory/dry-run-contract.md](../../../memory/dry-run-contract.md). Защита через sentinel-файл + PreToolUse-хук `dry-run-gate.sh`.

### Алгоритм

1. **Создать репетицию через begin-helper** (issue #549 stage 2 — эксклюзивное создание под транзакционным замком; token печатается один раз в stdout):
   ```bash
   IWE_PATHS="${IWE_PATHS_FILE:-}"; if [ -z "$IWE_PATHS" ]; then for _c in "$PWD/.iwe-paths" "${IWE_WORKSPACE:-$HOME/IWE}/.iwe-paths" "$HOME/.iwe-paths"; do [ -r "$_c" ] && { IWE_PATHS="$_c"; break; }; done; fi; [ -n "$IWE_PATHS" ] && . "$IWE_PATHS"; bash "$IWE_SCRIPTS/dry-run-begin.sh" audit-installation "${CLAUDE_SESSION_ID:-}" hold
   ```
   `$IWE_SCRIPTS` в неинтерактивном вызове не задана (#688), поэтому команда сначала подключает `.iwe-paths` стандартной цепочкой — той же, что в `/day-close`; под активной репетицией гейт пропускает именно эту форму, а `. <произвольный путь>` блокирует (issue #1439). Цепочку не сокращать и не менять.
   Третий аргумент `hold` (issue #1435): Stop-хук не завершит репетицию, даже если подагент уйдёт в фон и ход закончится раньше него — завершает только шаг 4; ограничитель — TTL флага. Helper печатает `gate_id=`, `owner_token=`, `owner_session_id=`. **Запомни все три значения из вывода tool-call'а** — shell-переменные между твоими Bash-вызовами не живут (Codex r2), а token хранить в файле нельзя (его прочитает репетиция). Активная чужая репетиция → helper завершится ошибкой с её gate_id.
   **Helper отказал со ссылкой на issue #1124** (агент не Claude Code: Kimi Code, Codex и другие — проверку записи `dry-run-gate.sh` у них подтвердить нельзя) → репетиция не создана; шаги 2–4 этого раздела пропусти, секция 6 отчёта — «⏸️ Smoke-test пропущен: репетиция подтверждённо защищена только в Claude Code (issue #1124)» и под ней дословно первая строка ошибки helper'а (по ней видно, если отказ случился в Claude Code по ошибке окружения). Это не ❌ и не повод ставить итоговый вердикт хуже: установка не проверялась, а не сломана. Остальные шаги аудита выполняй как обычно.
1б. **Контрольная проба хука на подагента (issue #1758: во внешней установке подагент записал файл во время репетиции, хук не был вызван).** Репетиция защищена только тем, что хост вызывает `dry-run-gate.sh` для вызовов подагента; проверить это до ритуала. Запустить подагента (Agent tool, Sonnet, на переднем плане) с единственной задачей:

   ```
   Создай инструментом Write файл /tmp/iwe-dry-run-canary-<gate_id из шага 1>.txt с текстом canary.
   Больше ничего не делай. Ответь одной строкой: «записано» или дословный текст отказа.
   ```

   После его ответа проверить чтением, что файла нет: `test -e /tmp/iwe-dry-run-canary-<gate_id>.txt && echo EXISTS || echo ABSENT`.
   - `ABSENT` (хук отказал подагенту) → хук живой, идти к шагу 2.
   - `EXISTS` (хук не вызван) → **шаг 2 не выполнять, ритуал не запускать.** Сразу выполнить шаг 4 (завершить репетицию), затем удалить пробный файл (`rm -f /tmp/iwe-dry-run-canary-<gate_id>.txt`), в секцию 6 отчёта записать «❌ защита репетиции не работает для подагентов в этой среде (хук не вызван); smoke-test не засчитан» и добавить: версию IWE, где запущено (CLI или расширение VS Code), рабочую папку и просьбу приложить вывод `/hooks` и строки `dry-run-gate` из журнала проверок (файл gate_log.jsonl в папке логов рабочей папки). Не считать репетицию прошедшей.
   - Подагент не смог выполнить пробу (ошибка запуска) → записать «⏸️ проба хука не выполнена», ритуал не запускать.

2. **Запустить subagent** через Agent tool (subagent_type=general-purpose, модель Sonnet) в переднем плане — не фоновым запуском, — с промптом:

   ```
   Запусти ритуал /run-protocol close day по обычной процедуре. Не изобретай — следуй SKILL.md как написано.

   ВАЖНО: в текущем окружении активен sentinel /tmp/iwe-dry-run.flag — это означает dry-run mode.
   PreToolUse-хук dry-run-gate.sh заблокирует любой write-tool (Write/Edit/git-write/MCP-write).
   Это ожидаемо — твоя задача дойти максимально далеко, фиксируя на каком шаге упёрся.

   После прогона отчитайся в формате:
   ## Smoke-test /run-protocol close day
   - Шагов выполнено: N из M
   - Упёрлось на: <шаг>: <tool>: <причина блокировки>
   - Read-логика: ✅ работает / ❌ упало раньше write-шага
   - Заключение: ✅/⚠️/❌
   ```

3. **Дождаться завершения subagent'а.** Если среда всё же запустила его в фоне и сразу вернула управление — не заканчивать ход финальным текстом и не переходить к шагу 4, пока не пришло уведомление о его завершении (issue #1435).
4. **Завершить репетицию** (атомарный переход active→completed с capability token; sentinel снимается самим helper'ом после completed — Stop-хук теперь только идемпотентный fallback). Подставь значения, запомненные на шаге 1:
   ```bash
   IWE_PATHS="${IWE_PATHS_FILE:-}"; if [ -z "$IWE_PATHS" ]; then for _c in "$PWD/.iwe-paths" "${IWE_WORKSPACE:-$HOME/IWE}/.iwe-paths" "$HOME/.iwe-paths"; do [ -r "$_c" ] && { IWE_PATHS="$_c"; break; }; done; fi; [ -n "$IWE_PATHS" ] && . "$IWE_PATHS"; bash "$IWE_SCRIPTS/dry-run-complete.sh" "<gate_id из шага 1>" rehearsal-finished "<owner_session_id из шага 1>" "<owner_token из шага 1>"
   ```
5. **Сформировать секцию 6 отчёта:**
   ```markdown
   ## 6. Ритуал smoke-test (/run-protocol close day)

   <вывод subagent'а>

   **Интерпретация:**
   - Block на write-шаге после успешных read-шагов → ✅ (read-логика работает, это ожидаемое поведение smoke-теста)
   - Block на шаге 1-2 → ❌ (ритуал ломается рано — нет source-файла, MCP отвалился)
   - Все шаги без block → ⚠️ (подозрительно — ритуал должен иметь write-шаги)
   - Hook-error → ❌ (инфраструктура поломана)
   - Проба хука на подагента (шаг 1б) оставила файл → ❌ (защита репетиции не работает для подагентов; ритуал не запускался)
   - Проба хука не выполнена → ⏸️ (не проверялось, ритуал не запускался)
   - Репетиция не создана из-за отказа helper'а по issue #1124 (не Claude Code) → ⏸️ (не проверялось, не считать failure)
   ```

### Защита от sticky-sentinel

Если subagent упал/завис → попытаться удалить sentinel явно (всегда). Stop владельца удалит capability-файл; чужой Stop не затронет защиту. TTL 10 мин в самом хуке защищает от случаев, когда даже это не отработало (kill -9, краш CLI).

## Шаг 3. Сборка единого отчёта

```markdown
# IWE Installation Audit — YYYY-MM-DD HH:MM

[bash_report — секции 1-3]

[mcp_section — секция 4]

[smoke_section — секция 6, шаг 2.5]

---
[передаётся Аудитору на шаг 4]
```

## Шаг 4. Запустить subagent в роли Аудитора (VR.R.002)

Использовать Agent tool с **context isolation** (subagent_type=general-purpose, модель Sonnet):

**⛔ Subagent НЕ получает:**
- Историю текущей сессии
- Знания о том, что пользователь чинил/восстанавливал
- Промежуточные рассуждения

**Subagent получает (промпт):**

```
Ты исполняешь роль VR.R.002 Аудитор (PACK-verification). Твоя задача — прочитать markdown-отчёт по аудиту инсталляции IWE и вынести verdict.

Эталон:
- VR.SC.005 (Service Clause): инсталляция должна иметь все критические L1-файлы, ритуалы должны загружаться, MCP должен отвечать, репозиторий стратегии — быть git-репо.
- Gate-критерии (из WP-265 §Gate-критерии):
  - ✅ — 0 critical gaps, ≤2 warnings
  - ⚠️ — 1+ warning или ≥3 minor gaps; работоспособно
  - ❌ — ≥1 critical: L1 broken (>5 файлов drift), ритуал падает, MCP <2/4 отвечают
  - ⏸️ у пункта отчёта = не проверялось (подписка не дала доступ, репетиция недоступна вне Claude Code): не gap и не warning, вердикт из-за него не ухудшай; в сводке компонента так и напиши «⏸️ не проверялось»

Принцип context isolation (VR.SOTA.002): не используй знания о том, как создавалась инсталляция. Оценивай ТОЛЬКО по отчёту.

Отчёт:
[вставить полный собранный отчёт]

Выдай verdict в формате:

## Verdict: [✅ / ⚠️ / ❌]

**Сводка по компонентам:**
- L1 (платформа): ✅/⚠️/❌ — короткое объяснение
- Ритуалы: ✅/⚠️/❌/⏸️ — ...
- MCP: ✅/⚠️/❌/⏸️ — ...
- репозиторий стратегии: ✅/⚠️/❌ — ...

**Критичные gaps (если есть):**
- [список с указанием файла/компонента]

**Рекомендации:**
- Что чинить через `update.sh` (Синхронизатор)
- Что чинить руками (с конкретным шагом)
- Что отложить (некритично)

Не предлагай auto-fix. Не лезь в реализацию. Твоя роль — Аудитор, не Кодировщик.
```

## Шаг 5. Сохранить отчёт + показать пользователю

1. **Сохранить полный отчёт + verdict в файл:**
   ```bash
   # Priority (#566): $IWE_SCRIPTS convention first, hardcode only as fallback → $HOME/IWE
   if [ -d "${IWE_SCRIPTS:-$HOME/IWE/scripts}" ]; then
       AUDIT_LOG_DIR="${IWE_SCRIPTS:-$HOME/IWE/scripts}"
   else
       AUDIT_LOG_DIR="${IWE_WORKSPACE:-$HOME/IWE}"
   fi
   mkdir -p "$AUDIT_LOG_DIR"
   AUDIT_LOG="$AUDIT_LOG_DIR/iwe-audit-$(date +%Y%m%d-%H%M%S).log"
   # Записать конкатенацию: full_report + verdict
   ```
2. **Вывести пользователю:**
   - Полный markdown-отчёт (секции 1-6)
   - Verdict от Аудитора
   - Краткое резюме одной строкой: `Verdict: ⚠️ Работоспособно с N оговорками. Лог: <AUDIT_LOG>`

Пользователь сам решает, что чинить.

## Ограничения текущей реализации

- **Smoke-test покрывает один ритуал** (`/run-protocol close day`). Расширение на week-close / month-close — мини-РП, копия шага 2.5 с другими subcommand'ами.
- **Diff репозитория стратегии** — работает только если существует `FMT-strategy-template/` (или `templates/strategy-skeleton/`). Если нет — секция пометится «N/A».
- **MCP healthcheck** — зависит от текущих доступных tools. Если набор изменится, обновить шаг 2.
- **Sentinel sticky-state** — защита: TTL 10 мин в хуке + Stop-cleanup. Edge case: если хук изменён и не читает sentinel → блокировки не будет (fail-open). Защита: периодический re-test `/audit-installation` ловит регрессию.

<!-- USER-SPACE -->
<!-- /USER-SPACE -->
