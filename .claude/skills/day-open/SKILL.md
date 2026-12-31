---
name: day-open
description: "Day Open protocol. Collects yesterday's commits, issues, notes, calendar, bot QA, Scout, world events — builds DayPlan and compact dashboard."
argument-hint: ""
version: 1.2.7
layer: L1
status: active
browser_safe: false
triggers:
  slash: [/day-open]
  phrases: [открывай]
routing:
  executor: sonnet
  deterministic: false
audience: user
method_id: PD.METHOD.012
method_relation: environment-protocol
runs_on: [claude, kimi, codex]
---

# Day Open (протокол открытия дня)

> **Метод:** PD.METHOD.012 «Открытие и закрытие дня и сессии», стадия «Открытие».
> **Метод и протокол.** Здесь описана работа среды IWE по методу. Человек хочет освоить сам метод или пройти его без протокола IWE → вести по карточке PD.METHOD.012 из библиотеки методов (`method-library`); нет библиотеки в беседе → сказать об этом.
> **Роль:** Плановик (DP.ROLE.066) ведёт план дня; Стратег (R1) подключается при пересмотре приоритетов. **Два выхода:** DayPlan (git, 80+ строк) + compact dashboard (VS Code, 20-30 строк).
> **Порядок:** сначала DayPlan → потом compact. **Дата:** ПЕРВОЕ действие = `date`.
> **Режим:** `memory/day-rhythm-config.yaml` → `interactive: false` = одним блоком, решения → «Требует внимания».
> **Фильтр свежести:** issues, видео, заметки — за 2 дня. Urgent — всегда.
> **Issues — только actionable:** пропускать read-only репо и upstream без push-доступа.
> **Шаблоны:** `.claude/skills/day-open/templates.md` (читать перед шагами 7a и 7d).
> **Детали шагов:** `day-open/day-open-details.md`

## БЛОКИРУЮЩЕЕ: пошаговое исполнение

Day Open = протокол. Блокирующее требование — наблюдаемое свойство: **ни один шаг не пропущен молча**; каждый шаг отмечается ДО перехода к следующему.
Каждый шаг → отдельная задача (pending → in_progress → completed). Список задач — инструмент, который выдан в этой сессии: TodoWrite или TaskCreate/TaskUpdate (в части сборок Claude Code при `CLAUDE_CODE_ENABLE_TODO_TOOLS=1` выдаётся только второй; отложенный инструмент сначала загрузить поиском инструментов). Ручная нумерация («Шаг X из Y: <название> — выполнен») — только если нет ни того, ни другого: сообщить пилоту одной строкой и записать факт замены в отчёт (issues #561, #563, #1743). Протокол «в уме» не вести: при ручной нумерации каждый шаг отмечать перед переходом к следующему.
Шаг невозможен → blocked (не пропускать молча).
**Почему:** без явного трекинга агент пропускает шаги из-за загрязнения контекста (SOTA.002). Правило сформулировано через свойство, а не через конкретный инструмент: доступность инструментов контролирует клиент, не шаблон (issues #561, #563).

## Алгоритм

### 0. Extensions (before)
`bash .claude/scripts/load-extensions.sh day-open before` → Exit 0: Read каждый файл, выполнить. Exit 1: пропустить.
<!-- Детали: day-open-details.md § Шаг 0 -->

### 0а. Session-guard: привязка к РП-1 (S-68 — каждый коммит обязан нести реальный РП)
Кими открывает отметку по разделу «Служебная отметка в Кими» ниже; блок команд здесь — для остальных агентов.

Day Open сам по себе не рабочий продукт, но `session-open-gate.sh` (S-68) не делает для него исключения — коммит шага 7c без привязки к `--wp` будет отклонён. Если сессия уже привязана к другому РП, вторая привязка не нужна:
```bash
HARNESS_ID=$(bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" whoami --field harness 2>/dev/null) || HARNESS_ID="${CLAUDE_CODE_SESSION_ID:-}"
SESSION_DIR="${IWE_ROOT:-$HOME/IWE}/.iwe-runtime/sessions"
AGENT=$(bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" whoami --field agent 2>/dev/null) && [ -n "$AGENT" ] || AGENT="${IWE_AGENT:-claude-code}"
ALREADY_BOUND=0
if [ -n "$HARNESS_ID" ]; then
  while IFS= read -r sem; do
    [ -z "$sem" ] && continue
    grep -qE '^wp: .+' "$sem" 2>/dev/null && { ALREADY_BOUND=1; break; }
  done < <(grep -lxF "harness_session_id: $HARNESS_ID" "$SESSION_DIR/${AGENT}"-*.open 2>/dev/null)
fi
[ "$ALREADY_BOUND" = 1 ] || bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" open --housekeeping day-open --agent "$AGENT" 2>&1 || true
```
`session-open-gate.sh` принимает `housekeeping: day-open` как легитимную привязку — это закрытый список из 4 операционных протоколов, не произвольная причина (S-68 запрещает именно произвольные `--housekeeping`-обходы, не эти четыре). Отказ открытия (коллизия с параллельной сессией) не блокирует протокол.

### 1. Вчера
Прочитать вчерашний DayPlan (только секции «Итоги», «Завтра начать с», «Требует внимания»). Коммиты за вчера по всем `$IWE_WORKSPACE/*/` репо.
<!-- Детали (адресное чтение, fallback): day-open-details.md § Шаг 1 -->

### 1b. GitHub Issues
`day-open-scaffold.sh` (`render_repo_issues`) делает свип. Скрипт печатает в stdout весь скелет DayPlan, не только задачи: запускать его в шаге 7a с перенаправлением в файл плана, а не отдельно ради свипа (issue #1488). Critical FMT issues: `bash ${IWE_SCRIPTS:-$HOME/IWE/scripts}/fmt-critical-alert.sh --no-telegram`.
<!-- Детали (фильтры, кэш): day-open-details.md § Шаг 1b -->

### 1c. Inbox Triage
Разобрать `inbox/fleeting-notes.md`, `inbox/captures.md`, `inbox/extraction-reports/*.md` (pending-review). Категоризировать по PD.FORM.083. Знание доменное без маркера «Экстрактору» → таблица **Кандидаты Экстрактору** в DayPlan. Каждая заметка в DayPlan — markdown-ссылка на источник.
<!-- Детали (гиперссылки, блокирующие правила): day-open-details.md § Шаг 1c -->

### 2. План на сегодня
Приоритет: (1) carry-over из Day Close → все без обрезки; (2) WeekPlan: in_progress + pending → проверить релевантность, бюджет (Budget Spread); (3) MEMORY.md «РП текущей недели»; (4) `mandatory_daily_wps`. Слот 1 = саморазвитие.
<!-- Детали (Budget Spread алгоритм, экономия контекста): day-open-details.md § Шаг 2 -->

### 3. Саморазвитие
Руководство, где остановился, черновики (`<governance-repo>/drafts/`).

### 4. Стратегирование
Если `strategy_day` → DayPlan НЕ создавать, план в WeekPlan. Пропустить шаг 7.

### 4b. Помидорки
Из `day-rhythm-config.yaml → pomodoro`.

### 4c. Календарь
Единый источник — подключённый календарный коннектор (MCP-инструменты календаря; имена зависят от установки, имя содержит «calendar» без учёта регистра, напр. `mcp__claude_ai_Google_Calendar__*`): список календарей → события каждого за день → секция «Календарь» для DayPlan (Встречи + Напоминания).
Если коннектора нет — фоллбэк: `bash ${IWE_SCRIPTS:-$HOME/IWE/scripts}/server-calendar.sh YYYY-MM-DD`. NB: его ответ «Google credentials не настроены» — факт о скрипте (он ходит за собственным файлом ключей `~/.secrets/google-calendar`), не о календаре; при работающем коннекторе скрипт не нужен (issue #581).
Если `strategy_day`: та же логика для недели (у фоллбэка — `--week YYYY-MM-DD`) → секция «Календарь недели» в WeekPlan.
<!-- Детали (алгоритм классификации, формат): day-open-details.md § Шаг 4c -->

### 5. IWE за ночь (светофор)
`(cd "$IWE_TEMPLATE" && bash update.sh --check --fast)` + проверка Base-репо (FPF, SPF, ZP) на отставание от origin. Обновления → «Требует внимания». Scout report не проревьюен → «Требует внимания».
<!-- Детали (bash-скрипты): day-open-details.md § Шаг 5 -->

### 5a2. Видео
`video.enabled: true` → показать только новые файлы за сегодня (`-mtime 0`). `false` → пропустить.
<!-- Детали: day-open-details.md § Шаг 5a2 -->

### 5c. Редактор контента
`content_editor.enabled: true` → топ-3 черновика из `drafts/` по актуальности/свежести/полноте → таблица в DayPlan. Сигнал готовых постов → «Требует внимания». Любое другое значение, включая отсутствие секции `content_editor` (issue #804) → пропустить.
<!-- Детали (полный алгоритм оценки): day-open-details.md § Шаг 5c -->

### 6. Мир
`news.enabled: false` → пропустить. Иначе: Feeds/WebSearch → заголовки с URL. Субагент Haiku (context isolation) анализирует заголовки + топ-5 РП → «Вывод: 2-4 предложения» в начале секции.
<!-- Детали (промпт субагента, формат секции): day-open-details.md § Шаг 6 -->

### 6b. Требует внимания
Собрать из шагов 1–6. Нет → не выводить.

### 6b2. Разметка ТВС
Пометить каждый РП режимом Текущее / Важное / Срочное. Хотя бы один блок Важного обязателен. Срочное — только угроза остановки конвейера.
<!-- Детали (правила ТВС, различения): day-open-details.md § Шаг 6b2 -->

### 6c. Extensions (after)
`bash .claude/scripts/load-extensions.sh day-open after` → Exit 0: Read каждый файл, выполнить. Exit 1: пропустить.

### 7. Запись

> ⚠️ **Перед шагами 7a и 7d:** `Read .claude/skills/day-open/templates.md`. Файл не найден → сообщить пилоту, не продолжать.
> Прочитать `params.yaml → multiplier_enabled` (нет ключа = `true`). При
> `false` выбрать только ветки `multiplier:off`: не выводить физическое время,
> WakaTime, плановый/фактический мультипликатор и соответствующую подсекцию Week Close;
> строку бюджета закончить словами «мультипликатор не считаю» — без них проверка коммита
> план дня не пропустит.

**7a.** DayPlan: `<governance-repo>/current/DayPlan YYYY-MM-DD.md`. Основа файла — скелет генератора (issue #1488). Скрипт только печатает скелет в stdout и сам файл не создаёт, сохраняет вызывающий. Уже существующий план дня (повторное открытие) не перезаписывается — дописывать в него; сбой генератора или пустой вывод останавливают шаг:
```bash
DAYPLAN="<governance-repo>/current/DayPlan YYYY-MM-DD.md"
if [ -e "$DAYPLAN" ]; then
  echo "DayPlan уже есть, не перезаписываю: $DAYPLAN" >&2
else
  PLAN_TMP=$(mktemp)
  if bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/day-open-scaffold.sh" YYYY-MM-DD > "$PLAN_TMP" && test -s "$PLAN_TMP"; then
    mv "$PLAN_TMP" "$DAYPLAN"
  else
    rm -f "$PLAN_TMP"
    echo "DayPlan не записан: шаг 7a не выполнен" >&2
    false
  fi
fi
```
Строки, которые напечатал генератор (статусы платформы, задачи, Scout), не переписывать своими словами. По `templates.md` дописываются только содержательные разделы: план дня, разбор заметок, «Требует внимания». Если наборы секций скелета и `templates.md` расходятся, основой остаётся скелет. Предыдущий DayPlan → `archive/day-plans/`.
**7a2.** Session Log: `<корень записей сессий>/YYYY-MM-DD.md`; корень записей сессий: `MC-sessions` в папке IWE, если он есть, иначе `<governance-repo>/sessions/` (то же правило, что у `iwe_sessions_dir` в `scripts/lib/common.sh`). Если существует — не перезаписывать.
<!-- Шаблон Session Log: day-open-details.md § Шаг 7a2 -->
**7a3.** Сверка таблицы плана дня с планом недели (выпуск 0.43). Запускать после того, как таблица «План на сегодня» дописана, и до шага 7b. Программа сама пересобирает таблицу: дела из приоритетов дня и вчерашнего переноса получают часы и пометки из плана недели; обязательные ежедневные РП остаются как есть; остальные строки остаются с пометкой «вне плана недели» или «не в приоритетах дня»; расхождения записываются строкой в «Требует внимания», а сбой — красной строкой в «🚨 Срочное». Агент таблицу после программы не переписывает и вывод программы не пересказывает. Часы в таблице меняет только человек, сам или через агента по прямой просьбе:
- **Служебная строка.** Под таблицей программа оставляет комментарий `week-sync-hours`: часы, которые она записала. В готовом виде страницы его не видно. Не удалять и не править, даже если план открыт повторно: без него программа не отличит часы человека от своих и вернёт часы плана недели.
- **Часы, которые человек вписал после сверки,** при повторном запуске остаются. Если они отличаются от плана недели, программа называет их в «Требует внимания» рядом с часами плана недели. Это не ошибка: обратно не менять.
- **Когда вписанные часы не сохраняются.** При первой сверке, когда служебной строки ещё нет, и если строка повреждена, программа берёт часы плана недели. Значение, которое она не смогла прочитать, тоже заменяется. О повреждённой строке и непрочитанном значении она пишет в «Требует внимания»; тогда спросить человека, какие часы верны.

Команда сверки:
```bash
GOV="<governance-repo>"
DAYPLAN="$GOV/current/DayPlan YYYY-MM-DD.md"
WEEKPLAN=$(bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/lib/week-label.sh" plan-file YYYY-MM-DD "$GOV") || WEEKPLAN=""
[ -n "$WEEKPLAN" ] || echo "Сверка с планом недели пропущена: плана недели, в которую входит YYYY-MM-DD, нет" >&2
if PY=$(bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/lib/find-python3.sh"); then
  SCOPE=""
  if [ -n "$WEEKPLAN" ]; then
    SCOPE=$("$PY" "${IWE_SCRIPTS:-$HOME/IWE/scripts}/day-open-week-sync-patch.py" \
      --dayplan "$DAYPLAN" --priorities "$GOV/current/priorities.yaml" --weekplan "$WEEKPLAN" \
      --inbox "$GOV/inbox" --day-rhythm-config "${IWE_ROOT:-$HOME/IWE}/memory/day-rhythm-config.yaml") || true
  fi
  case "$SCOPE" in *hours-scope=week*) HOURS_SCOPE=week ;; *) HOURS_SCOPE=day ;; esac
  "$PY" "${IWE_SCRIPTS:-$HOME/IWE/scripts}/day-open-budget-patch.py" --dayplan "$DAYPLAN" \
    --priorities "$GOV/current/priorities.yaml" --hours-scope "$HOURS_SCOPE" \
    --weekplan "$WEEKPLAN" --day-rhythm-config "${IWE_ROOT:-$HOME/IWE}/memory/day-rhythm-config.yaml" \
    --params "${IWE_ROOT:-$HOME/IWE}/params.yaml" || true
else
  echo "Шаг 7a3 не выполнен: не найден python3 с PyYAML (причина выше)" >&2
fi
```
План недели выбирается по неделе, в которую входит день (то же определение недели, что у черновика плана дня; правило — `resolve_week_plan_file` в `scripts/lib/week-label.sh`, его же берёт утренняя программа), а не самый свежий файл; библиотека запускается отдельной программой bash, потому что оболочка агента может быть zsh. Если блок напечатал «Сверка с планом недели пропущена», записать это строкой в «Требует внимания»: часы остаются дневными. Если блок напечатал «Шаг 7a3 не выполнен», план дня не сверен с планом недели: записать это красной строкой в «🚨 Срочное» вместе с причиной, которую напечатал поиск python3. Путь плана дня задаётся в самом блоке: переменные шага 7a в отдельный запуск команды не переходят. Переменную с запасным `python3` здесь не заводить: сверке нужен PyYAML, а защитная проверка шаблона отказывает команде, чья программа задана переменной с двумя возможными значениями (И-40, 0.43).
**7b.** `bash .claude/scripts/load-extensions.sh day-open checks` → Exit 0: выполнить верификацию. БЛОКИРУЮЩЕЕ: commit запрещён до прохождения всех checks.
**7c.** `git commit` + `git push`. Журнал дня из шага 7a2 сохраняется в том хранилище, где он лежит: при `MC-sessions` — отдельным коммитом в `MC-sessions`, в хранилище стратегии его не добавлять (проверка `pre-commit-deny-legacy-sessions.sh` отклонит новый файл в `sessions/`).
**7d.** Compact dashboard → вывести в VS Code по шаблону «Шаблон compact dashboard» из `templates.md`.
**7e.** Снять служебную отметку шага 0а (issue #1506; Кими — по разделу «Служебная отметка в Кими» ниже, блок команд здесь для остальных агентов): без этого она остаётся в `.iwe-runtime/sessions/` до следующего дня, и каждое `session-guard.sh open` предупреждает о сессии без прав на коммит. Закрывается только отметка `day-open`, записанная этим же разговором (строка `harness_session_id` совпадает; `--only-own-harness` сверяет её внутри `session-guard.sh` под блокировкой, код 3 — отметка не наша): если шаг 0а не открыл свою отметку, потому что её уже держала параллельная сессия того же агента, чужая отметка не трогается. Нет отметки — команда ничего не делает; отметка чужая или нет номера разговора — `session-guard.sh` отказывает с кодом 3 и ничего не меняет:
```bash
AGENT=$(bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" whoami --field agent 2>/dev/null) && [ -n "$AGENT" ] || AGENT="${IWE_AGENT:-claude-code}"
HK_SEM="${IWE_ROOT:-$HOME/IWE}/.iwe-runtime/sessions/${AGENT}-housekeeping-day-open.open"
[ ! -f "$HK_SEM" ] || bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-open --agent "$AGENT" --only-own-harness
```

**7f.** Отметка открытия дня от шлюза (РП-427 Ф10.12, РП-529). Если в сессии есть инструмент `mark_iwe_day` (сервер Aisystant подключён), вызвать его один раз, последним действием открытия дня: `mark_iwe_day(kind="open", date=<сегодня, YYYY-MM-DD>)`. Аккаунт шлюз берёт из токена вызова, во входе его нет. Так отметка открытия дня появляется в учёте и у тех, кто не подключал GitHub. Повторный вызов за тот же день безопасен: шлюз держит одну отметку на день. Инструмента нет или вызов упал: одной строкой предупредить пилота («отметка дня не записана: <причина>») и идти дальше, протокол дня из-за этого не останавливается. Вызывать только из этого шага: автономный утренний план по расписанию инструмент не вызывает (у него нет токена сервера).

### Служебная отметка в Кими
Номер разговора Кими знает только защитная проверка (`docs/KIMI-SETUP.md`, «Защитные проверки»), поэтому команда отметки проходит через неё с одноразовым номером запроса.

**Открыть (шаг 0а).** Найти абсолютный путь к `session-guard.sh` в папке `IWE_SCRIPTS`; получить номер запроса: `python3 -c 'import uuid; print(uuid.uuid4().hex)'`. Отдельным вызовом Shell, без `cd`, `&&`, `|` и переменных, с буквальными значениями: `bash <путь к session-guard.sh> open --housekeeping day-open --agent kimi --kimi-call <номер>`.

Путь с пробелом — в двойных кавычках. 

**Снять (шаг 7e),** если шаг 0а открыл отметку: новый номер и `bash <путь к session-guard.sh> close --housekeeping day-open --agent kimi --kimi-call <новый номер> --only-own-harness`.

**Отказ открытия → остановиться до записи плана дня (DayPlan)** и назвать пилоту причину:
- «не подтверждён номер текущего разговора Кими» — повторить один раз с новым номером. Тот же отказ → проверить подключение из рабочей папки: `"$(bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/lib/find-python3.sh" --stdlib-only)" FMT-exocortex-template/setup/install-kimi-guards.py --workspace "$PWD" --check`. Код 0 (подключено) → назвать пилоту текст отказа и остановиться. Иначе пересказать пилоту ответ программы и предложить подключить по `docs/KIMI-SETUP.md` (в Kimi Code, расширение VS Code, этот путь не проверен). Продолжать без отметки — только по явному слову пилота; тогда шаг 7e пропускается, а в итог записать «отметка дня не ставилась: защитные проверки Кими не подключены».
- «отметка Кими уже открыта» — осталась от прошлого открытия (в том числе от версии до этого исправления) или её держит другой разговор Кими. Если другого открытия сейчас нет, пилот снимает её сам в терминале командой из текста отказа. Самому Кими её не снимать.

<!-- USER-SPACE -->
<!-- /USER-SPACE -->
