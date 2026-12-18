
Выполни **полный** Day Open для роли Стратег (R1) **автономно**.

## Алгоритм (skill /day-open, шаги 0-7)

> **Эта промпт-ветка — ручной путь** (`strategist.sh day-plan`, ответ без LLM в автоматическом прогоне не нужен). Автоматический рассветный прогон использует детерминированный `scripts/day-open-pipeline.sh`, который читает `day-open.before/.after/.checks` механически через `day-open-hooks-runner.sh` (extensions/README.md) — там этот шаг не нужен повторно.

### Шаг -1 — Extensions (before)

issue #884: тот же класс дефекта, что был у `week-review.md` (см. шаг 5b там) — пользовательские расширения `day-open.before.*` подключены к интерактивному скиллу `/day-open`, но этот ручной сценарий (`strategist.sh day-plan`) их не читал вовсе.

`bash .claude/scripts/load-extensions.sh day-open before` → Exit 0: `Read` каждый файл из вывода (alphabetic), выполнить как первые шаги. Exit 1: расширений нет, продолжить как обычно.

### Шаг 0 — Scaffold (детерминированный каркас, БЛОКИРУЮЩЕЕ)

```bash
DATE=$(date +%Y-%m-%d)
_IWE="${IWE_WORKSPACE:-$HOME/IWE}"
DAYPLAN_FILE="$_IWE/{{GOVERNANCE_REPO}}/current/DayPlan $DATE.md"

# Если файла нет — создать через scaffold (если доступен)
if [ ! -f "$DAYPLAN_FILE" ]; then
  _SCAFFOLD="${IWE_SCRIPTS:-$_IWE/FMT-exocortex-template/scripts}/day-open-scaffold.sh"
  if [ -f "$_SCAFFOLD" ]; then
    bash "$_SCAFFOLD" "$DATE" > "$DAYPLAN_FILE"
    SCAFFOLD_EXIT=$?
    if [ "$SCAFFOLD_EXIT" -eq 2 ]; then
      rm -f "$DAYPLAN_FILE"
      echo "Сегодня strategy_day, DayPlan не создаётся (план в WeekPlan)."
      exit 0
    fi
  else
    echo "WARN: day-open-scaffold.sh not found at $_SCAFFOLD — создаю минимальный DayPlan, PENDING-маркеры заполнит LLM"
    cat > "$DAYPLAN_FILE" <<FRONTMATTER
---
type: daily-plan
date: $DATE
status: active
agent: Стратег
generated_by: fallback (scaffold missing)
---
FRONTMATTER
  fi
fi
```

### Шаги 1-6 — заполнение PENDING-маркеров (LLM-синтез)

**Прочитай созданный DayPlan**, найди ВСЕ `<!-- PENDING: ... -->` маркеры. Для каждого:

1. **План на сегодня (today_plan)** — синтез из:
   - `{{GOVERNANCE_REPO}}/current/WeekPlan W{N}.md` (текущий план недели)
   - `{{GOVERNANCE_REPO}}/inbox/WP-*.md` (контекстные файлы РП с `status: active`)
   - Carry-over из вчерашнего DayPlan (секция «Завтра начать с»)
   - `day-rhythm-config.yaml → mandatory_daily_wps` (обязательные)
   - Budget spread по дням до конца недели
   Результат: таблица с 5-12 РП, бюджетом, приоритетами (🔴/🟡/🟢/⚪).

2. **Итоги вчера** — `git log --since="yesterday 00:00" --until="today 00:00"` по ВСЕМ репо в `{{WORKSPACE_DIR}}/`:
   - Группировка по репо
   - Сопоставление коммитов с РП
   - 1-3 ключевых результата (синтез)

3. **Carry-over** — цитата секции «Завтра начать с» из `archive/day-plans/DayPlan {вчера}.md`. Если первый день — «нет».

3a. **Календарь** (issue #581 — единый источник: календарный коннектор):
   - Если в системном контексте сказано «Календарь отключён» — пропусти шаг целиком (issue #942); если «только из server-calendar.sh» — коннектор не запрашивай, сразу второй пункт.
   - Если в этой сессии доступны инструменты календарного коннектора (имя содержит «calendar» без учёта регистра, напр. `mcp__claude_ai_Google_Calendar__* — фактические имена из списка инструментов): получить список календарей (свои + подключённые общие), затем события каждого за сегодня (00:00–23:59 МСК). Показать ВСЕ события: таблица «Время | Событие | Длит. | Связь с РП» + строка свободных блоков ≥1h (в рамках 09:00–22:00).
   - Коннектора нет — фоллбэк: `bash $IWE_SCRIPTS/server-calendar.sh $DATE` (есть свой файл ключей у установки). Его ответ «Google credentials не настроены» — факт об отсутствии файла ключей у СКРИПТА, не о календаре: в этом случае секция «Календарь недоступен (ни коннектор, ни файл ключей)», а не пустые таблицы.

4. **Бюджет дня** — СТРОГИЙ формат для прохождения protocol-artifact-validate.sh hook. Строку бюджета пиши ровно один раз, форма зависит от настройки `multiplier_enabled` в `params.yaml`:
   - `multiplier_enabled: false` — только часы РП, без физического времени, WakaTime и мультипликатора:
     ```
     **Бюджет дня:** ~Xh РП всего; мультипликатор не считаю
     ```
     Слова «мультипликатор не считаю» обязательны: без них проверка коммита отклоняет план дня (FMT #1893). Правила про Y и N.N ниже в этой форме не применяются.
   - настройка не задана, задана `true` или файла нет — полная форма:
   ```
   **Бюджет дня:** ~Xh РП / ~Yh физ / Плановый мультипликатор ~N.Nx
   ```
   - X = aggregate бюджет всех РП дня (одно число, не диапазон)
   - Y = физическое время (одно число или диапазон 6-8 — ОК)
   - N.N = мультипликатор как одно число `~2.75x` (НЕ диапазон `~2.5-3x` — hook fail)
   - НЕ писать "aggregate" перед "РП" (hook regex ищет `~Xh РП`)

5. **Mandatory check** — проверить наличие в плане: каждый РП из `day-rhythm-config.yaml → mandatory_daily_wps` (если список пуст или файла нет — пропустить) + ≥1 контентный РП.

5a. **Здоровье платформы (валидация формата)** — секция `<details><summary>Здоровье ...</summary>` ОБЯЗАНА содержать markdown-таблицу с **числовыми ячейками** ИЛИ явный текст «нет данных». Hook regex: `\| *[0-9]|нет данных`. Например:
   ```markdown
   | Метрика | Значение |
   |---------|----------|
   | Triage 7d | <реальное число> |
   | Open Issues | <реальное число или «не проверено»> |
   ```
   Светофор-таблица (`| Scheduler | 🟢 | ...`) **не проходит** валидацию (после pipe идёт буква, не цифра).

6. **Inbox Triage** (если нужно):
   - Прочитать `{{GOVERNANCE_REPO}}/inbox/fleeting-notes.md` — есть ли **жирные** заметки?
   - Если есть — классифицировать по 7 категориям (НЭП / Задача / Знание / Черновик / Личные / Шум).
   - НЕ помечать заметки и НЕ архивировать (разбор заметок — только по команде пилота, сценарий Note-Review; автозапуска по расписанию нет, решение владельца шаблона, июль 2026).

### Шаг 6b — Extensions (after)

`bash .claude/scripts/load-extensions.sh day-open after` → Exit 0: `Read` каждый файл из вывода (alphabetic), выполнить. Exit 1: расширений нет, продолжить.

### Шаг 7 — сохранение и коммит

```bash
REPO_DIR="${IWE_WORKSPACE:-$HOME/IWE}/{{GOVERNANCE_REPO}}"
git -C "$REPO_DIR" add current/DayPlan*.md
git -C "$REPO_DIR" commit -m "day-plan: $DATE автономный полный (strategist morning)"
git -C "$REPO_DIR" pull --rebase  # на случай если Mac тоже что-то закоммитил
git -C "$REPO_DIR" push
```

## АВТОНОМНЫЙ РЕЖИМ (БЛОКИРУЮЩЕЕ)

- ❌ **НЕ задавать вопросов** «что от меня нужно?» / «вариант A/B/C?»
- ❌ **НЕ останавливаться** если файл DayPlan уже существует — заполни PENDING секции (не пересоздавай)
- ❌ **НЕ просить подтверждения** — все решения по алгоритму
- ✅ Все решения принимай по skill /day-open (`${IWE_WORKSPACE:-{{WORKSPACE_DIR}}}/.claude/skills/day-open/SKILL.md`)
- ✅ Финал: SUCCESS + git push (Telegram-уведомление отправляет strategist.sh автоматически после завершения)

## Источники

- HUB: `{{WORKSPACE_DIR}}/{{GOVERNANCE_REPO}}/current/`
- SPOKES: `{{WORKSPACE_DIR}}/*/WORKPLAN.md`
- MEMORY: `~/.claude/projects/{{CLAUDE_PROJECT_SLUG}}/memory/`
- Skill: `{{WORKSPACE_DIR}}/.claude/skills/day-open/SKILL.md`
- Templates: `~/.claude/projects/{{CLAUDE_PROJECT_SLUG}}/memory/templates-dayplan.md`
- Scaffold: `{{WORKSPACE_DIR}}/FMT-exocortex-template/scripts/day-open-scaffold.sh` (резолвится через `$IWE_SCRIPTS`)
- Extensions: `{{WORKSPACE_DIR}}/extensions/day-open.before.md`, `.after.md`, `.checks.md`

## Если что-то отсутствует

- Файлы или репо нет → log warning, продолжай с тем что есть. НЕ падай.
- Calendar: не ставь ложный диагноз «Mac-only». Сначала пробуй доступный серверный скрипт / MCP / fallback-путь; если проверить нельзя — пиши «календарь не проверен», а не «недоступен».
- GitHub Issues: ложный ноль хуже, чем «не проверено». Считай реально через `gh issue list` / GitHub API; если проверить нельзя — пиши «не проверено», а не `0`.
- Видео: если scaffold нашёл 0 файлов — секция «нет новых видео сегодня».

Результат: DayPlan в `current/` с заполненными PENDING-секциями, закоммичен и запушен.
