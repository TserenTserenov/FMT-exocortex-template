---
name: day-close
description: "Протокол закрытия дня (Day Close). Алиас для /run-protocol close day — симметрия с /day-open."
argument-hint: ""
version: 1.2.0
layer: L1
status: active
browser_safe: false
triggers:
  slash: [/day-close]
  phrases: []
routing:
  executor: haiku
  deterministic: false
audience: user
method_id: PD.METHOD.012
method_relation: environment-protocol
runs_on: [claude, kimi, codex]
---

# Day Close (протокол закрытия дня)

> **Метод:** PD.METHOD.012 «Открытие и закрытие дня и сессии», стадия «Закрытие».
> **Метод и протокол.** Здесь описана работа среды IWE по методу. Человек хочет освоить сам метод или пройти его без протокола IWE → вести по карточке PD.METHOD.012 из библиотеки методов (`method-library`); нет библиотеки в беседе → сказать об этом.
> **Роль:** R1 Стратег. **Бюджет:** ~10 мин.
> **Принцип:** SKILL.md = L1 платформенный файл. Пользователь не редактирует напрямую — только через `extensions/`.

## БЛОКИРУЮЩЕЕ: пошаговое исполнение

Day Close = протокол. Блокирующее требование — наблюдаемое свойство: **ни один шаг не пропущен молча**; каждый шаг отмечается ДО перехода к следующему.
**Шаг 0 — ПЕРВОЕ действие:** зафиксировать список шагов прямо сейчас (до любых других действий) — в списке задач (см. следующую строку).
Каждый шаг алгоритма → отдельная задача (pending → in_progress → completed). Список задач — инструмент, который выдан в этой сессии: TodoWrite или TaskCreate/TaskUpdate (в части сборок Claude Code при `CLAUDE_CODE_ENABLE_TODO_TOOLS=1` выдаётся только второй; отложенный инструмент сначала загрузить поиском инструментов). Ручная нумерация («Шаг X из Y: <название> — выполнен») — только если нет ни того, ни другого: сообщить пилоту одной строкой и записать факт замены в отчёт (issues #561, #563, #1743).
Переход к следующему — ТОЛЬКО после отметки текущего. Шаг невозможен → blocked (не пропускать молча).

## Алгоритм

### 0. Extensions (before)
`bash .claude/scripts/load-extensions.sh day-close before` → exit 0: `Read` каждый файл из вывода (alphabetic) → выполнить как первые шаги. Exit 1/3 (нет совпадений / нет каталога `extensions/` — штатно для новой установки, либо каталог повреждён) → пропустить молча. Поддерживает `extensions/day-close.before.md` И `extensions/day-close.before.<suffix>.md`.

### 0б. Дайджест — token discipline (issue #234)
`IWE_PATHS="${IWE_PATHS_FILE:-}"; if [ -z "$IWE_PATHS" ]; then for _c in "$PWD/.iwe-paths" "${IWE_WORKSPACE:-$HOME/IWE}/.iwe-paths" "$HOME/.iwe-paths"; do [ -r "$_c" ] && { IWE_PATHS="$_c"; break; }; done; fi; [ -n "$IWE_PATHS" ] && . "$IWE_PATHS" 2>/dev/null; bash "$IWE_SCRIPTS/day-close-prepare.sh"` — источник переменных явный (issue #688: верхнеуровневый Bash-вызов не проходит `.bashrc`/`.zshenv`/`BASH_ENV`, `$IWE_SCRIPTS` может быть пуст без явного `.`), один вызов вместо ~10 скан-запросов. **Закрытие после полуночи:** добавь `--date <закрываемый день>` (или задай `day_boundary` в `memory/day-rhythm-config.yaml`); дату из заголовка сводки бери и для остальных шагов (`week-draft-append.sh --date`, архив DayPlan, `--verify --date`). Пронумерованные секции дайджеста ЗАМЕНЯЮТ скан-команды внутри шагов ниже (сами шаги исполняются — но берут данные из дайджеста, не перезапускают сканы): §1→шаг 1, §2→10b, §3→2d, §4→4б, §5→4в, §6→4, §7→6, §8→6 (prerequisite), §9-10→3, §11→2f. Реагировать только на flagged-пункты; drift-хит, который реально «ждёт X», — не drift. Скрипт отсутствует → legacy: inline-команды шагов.
**Субагентное исполнение (рекомендуется при большой сессии дня):** родитель выполняет только дайджест → диспетчеризацию → согласование (шаг 8) → верификацию; шаги 1-7 исполняет ОДИН general-purpose субагент (sonnet, context isolation) с дайджестом в промпте, шаги 9-10a — субагент-финализатор; сверку 10a-1 (R23) диспетчеризует родитель — субагент не может звать субагентов; после неё шаги 10b и 10b-1 (`day-close-prepare.sh --verify` вместо inline-grep 9a/9b) выполняет финализатор или сам родитель (в Кими — только родитель: отметка дня привязана к его разговору). Fallback: Agent tool недоступен / субагент упал дважды → исполнять inline, всё равно с дайджестом.
<!-- Детали фаз: day-close-details.md § Шаг 0б -->

> **Best practice:** запускать `/day-close` в свежей сессии, не хвостом рабочей — протоколу нужны файлы на диске, а не разговор за день.

### 0в. Strategy_day guard (issue #286)
Проверить `day_open.strategy_day` в `day-rhythm-config.yaml` (тот же ключ, что читает `/day-open`, по умолчанию `monday`) против дня недели сегодня. Симметрично `/day-open` (SKILL.md шаг 4: «Если `strategy_day` → DayPlan НЕ создавать»): в стратегический день `current/DayPlan <дата>.md` не создавался — шаги 1, 2b, 3, 9a **неприменимы** (не FAIL), см. пометки внутри них. Итоги дня идут только в WeekReport (шаг 9b), как и предписывает § ниже.
<!-- Детали: day-close-details.md § Шаг 0в -->

### 0г. Session-guard: привязка к РП-1 (S-68 — каждый коммит обязан нести реальный РП)
Кими открывает отметку по разделу «Служебная отметка в Кими» ниже; блок команд здесь — для остальных агентов.

Day Close сам по себе не рабочий продукт, но `session-open-gate.sh` (S-68) не делает для него исключения — финальный коммит шага 3 ниже без привязки к `--wp` будет отклонён. Если сессия уже привязана к другому РП, вторая привязка не нужна:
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
[ "$ALREADY_BOUND" = 1 ] || bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" open --housekeeping day-close --agent "$AGENT" 2>&1 || true
```
`session-open-gate.sh` принимает `housekeeping: day-close` как легитимную привязку — это закрытый список из 4 операционных протоколов, не произвольная причина (S-68 запрещает именно произвольные `--housekeeping`-обходы, не эти четыре). Отказ открытия (коллизия с параллельной сессией) не блокирует протокол.

### 1. Сбор данных
**Strategy_day (шаг 0в) → неприменимо, пропустить** (нет DayPlan, сверять таблицу «На сегодня» не с чем). Иначе: запустить bash-скрипт сбора коммитов за день по всем git-репо в `${IWE_WORKSPACE:-$HOME/IWE}/`. Сопоставить с таблицей «На сегодня» из DayPlan → определить статусы.
<!-- Детали: day-close-details.md § Шаг 1 -->

### 2. Governance batch
**2a.** WeekPlan (`current/Plan W{N}...`): обновить статусы РП — grep по номеру РП, обновить ВСЕ упоминания.
**2b.** **Strategy_day (шаг 0в) → неприменимо, пропустить** (DayPlan не создавался). Иначе: DayPlan `current/DayPlan YYYY-MM-DD.md`: статусы ВСЕХ строк (РП + ad-hoc). Done → зачеркнуть.
**2c.** `docs/WP-REGISTRY.md`: статусы + даты.
**2d.** `inbox/open-sessions.log` — накопительный журнал открытий (`session-guard.sh open` только дописывает строку; аудит и сбор метрик считают историю): строки **не удалять**. Сверить сессии сегодняшнего дня с журналами сессий; зависшие семафоры закрывать через `session-guard.sh close`, а не правкой журнала (issue #1266).
**2e.** Новые репо/сервисы за день? → REPOSITORY-REGISTRY, navigation.md, MAP.002.
**2f.** WeekReport — сначала `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/week-report-ensure.sh" --date {закрываемый день YYYY-MM-DD}` (issue #886: создаёт парный каркас `WeekReport W{N} YYYY-MM-DD.md`, если файла ещё нет, и ничего не трогает, если он есть), затем: добавить `<details><summary><b>Итоги {День} {Дата}</b></summary>` **перед** предыдущими итогами (обратная хронология).
<!-- Детали 2f: day-close-details.md § Шаг 2f -->

**EXTENSION POINT (checks):** `bash .claude/scripts/load-extensions.sh day-close checks` → exit 0: `Read` каждый файл → выполнить. Exit 1/3 (нет совпадений / нет каталога `extensions/` — штатно для новой установки, либо каталог повреждён) → пропустить молча.

### 3. Архивация
- **Strategy_day (шаг 0в) → архивацию DayPlan сегодня пропустить** (не создавался — нечего архивировать). DayPlan'ы прошлых дней в `current/` (мусор) — заархивировать в любом случае.
- Иначе: DayPlan сегодня → `git mv current/DayPlan $(date +%Y-%m-%d).md archive/day-plans/`.
- Done WP context files → `mv inbox/WP-{N}-*.md → archive/wp-contexts/`
- Done РП → удалить строку из раздела «РП текущей недели» в MEMORY.md: он хранит ТОЛЬКО активные РП. Раздела нет → ничего не делать и раздел не создавать.

### 4б. Memory Drift Scan
Две независимые проверки (issue #326 — лексическая одна пропускала расхождения статуса без триггерных слов):
1. **Структурная:** `IWE_PATHS="${IWE_PATHS_FILE:-}"; if [ -z "$IWE_PATHS" ]; then for _c in "$PWD/.iwe-paths" "${IWE_WORKSPACE:-$HOME/IWE}/.iwe-paths" "$HOME/.iwe-paths"; do [ -r "$_c" ] && { IWE_PATHS="$_c"; break; }; done; fi; [ -n "$IWE_PATHS" ] && . "$IWE_PATHS" 2>/dev/null; T="${IWE_TEMPLATE:-$HOME/IWE/FMT-exocortex-template}"; PY3="$(bash "$T/.claude/lib/find-python3.sh")" && "$PY3" "$T/.claude/scripts/memory-drift-scan.py"` — сверяет колонку «Статус» MEMORY.md с полем `status` WP-context по номеру РП. Exit 1 → для каждой найденной строки обновить устаревшее.
2. **Лексическая:** Grep MEMORY.md на паттерны «ждёт/блокер/blocked/остановлен» (ловит текстовые блокеры без изменения статуса — отдельный класс, скрипт п.1 их не видит). Для каждого: найти WP-context, проверить статус, обновить устаревшее.
Анонс при 0 расхождений по обеим проверкам: *«Drift-scan: N паттернов + M структурных, устаревших нет»*.
<!-- Детали: day-close-details.md § Шаг 4б -->

### 4в. Index Health Check
`IWE_PATHS="${IWE_PATHS_FILE:-}"; if [ -z "$IWE_PATHS" ]; then for _c in "$PWD/.iwe-paths" "${IWE_WORKSPACE:-$HOME/IWE}/.iwe-paths" "$HOME/.iwe-paths"; do [ -r "$_c" ] && { IWE_PATHS="$_c"; break; }; done; fi; [ -n "$IWE_PATHS" ] && . "$IWE_PATHS" 2>/dev/null; T="${IWE_TEMPLATE:-$HOME/IWE/FMT-exocortex-template}"; PY3="$(bash "$T/.claude/lib/find-python3.sh")" && "$PY3" "$T/.claude/scripts/check-index-health.py"` — для каждого FAIL/WARN: диагностика (дамп vs жанр) → перенести или пометить skip.
<!-- Детали: day-close-details.md § Шаг 4в -->

### 4. Lesson Hygiene
`IWE_PATHS="${IWE_PATHS_FILE:-}"; if [ -z "$IWE_PATHS" ]; then for _c in "$PWD/.iwe-paths" "${IWE_WORKSPACE:-$HOME/IWE}/.iwe-paths" "$HOME/.iwe-paths"; do [ -r "$_c" ] && { IWE_PATHS="$_c"; break; }; done; fi; [ -n "$IWE_PATHS" ] && . "$IWE_PATHS" 2>/dev/null; bash "$IWE_SCRIPTS/memory-bleed.sh" --hot-only` — HOT-лимит памяти (issue #1314: прежний текст ссылался на несуществующую секцию «Уроки» в MEMORY.md и на `lessons_*.md` по имени файла; современная схема — frontmatter `type`/`horizon`/`status`, `memory/memory-lifecycle-spec.md`). Превышен → перевести часть файлов из `horizon: hot` в `warm` до коммита. Полный скан дормантных кандидатов (HOT→WARM/WARM→COLD/COLD→archive) — не здесь, это уже делают Week Close §7d и Month Close §1f на своей каденции.

### 5. Автоматические шаги
`IWE_PATHS="${IWE_PATHS_FILE:-}"; if [ -z "$IWE_PATHS" ]; then for _c in "$PWD/.iwe-paths" "${IWE_WORKSPACE:-$HOME/IWE}/.iwe-paths" "$HOME/.iwe-paths"; do [ -r "$_c" ] && { IWE_PATHS="$_c"; break; }; done; fi; [ -n "$IWE_PATHS" ] && . "$IWE_PATHS" 2>/dev/null; "$IWE_SCRIPTS/day-close.sh"` — источник переменных явный (issue #688, см. шаг 0б), Linear sync, backup (memory/ + CLAUDE.md), reindex, консолидация сессий дня. Обновление платформы (`update.sh`) сюда НЕ входит (issue #945): это сетевая операция со своим ритуалом; о доступном обновлении сообщает таблица состояния IWE при Day Open (`update.sh --check --fast`), применяется отдельно (`/iwe-update`).

### 6. Мультипликатор IWE
> Условный шаг: если `params.yaml → multiplier_enabled: false` → пропустить и
> при записи итогов выбрать только ветку `multiplier:off` из шаблона. Не добавлять
> WakaTime, физическое время, формулу или заглушку «мультипликатор не посчитан».

WakaTime за закрываемый день — `T="${IWE_TEMPLATE:-$HOME/IWE/FMT-exocortex-template}"; "$(bash "$T/scripts/lib/find-python3.sh" --stdlib-only)" "$T/scripts/wakatime-day-total.py" YYYY-MM-DD` (секунды по сводке WakaTime; не `wakatime-cli --today`: та отвечает только за текущие сутки, без категории AI Coding и на части установок пустой строкой, issues #859, #1414) или Neon-fallback → Бюджет ПО ФАКТУ / WakaTime = мультипликатор `N.Nx`. Prerequisite: прочитать `sessions/00-index.md` (grep сегодня) → список peer-сессий с числом ходов. Sanity check: <1.5x при ≥10 peer-сессий → пересчитать.
<!-- Детали: day-close-details.md § Шаг 6 -->

### 7. Черновик итогов (показать пользователю)
Обзор (РП × статус) + Что нового узнал + Похвала + Не забыто (dirty repos, /slot часы, мысли, обещания) + Видео + Draft-list + Задел на завтра + **Утренние приоритеты (priorities.yaml)**.
<!-- Детали: day-close-details.md § Шаг 7 -->

### 8. Согласование
Пользователь читает черновик → корректирует → одобряет.

### 9. Запись итогов
**9a.** **Strategy_day (шаг 0в) → неприменимо, пропустить целиком** (DayPlan не создавался — писать «Итоги дня» некуда, postcondition-grep недостижим по конструкции дня, не FAIL). Итоги стратегического дня идут только в 9b/WeekReport, как обычный день — только факты, плановые строки не копировать (day-close-details.md § strategy_day). Иначе: дописать «Итоги дня» в DayPlan (шаблон: `memory/templates-dayplan.md`, ветка по `multiplier_enabled`). Валидация: «Завтра начать с» непустое + каждый pending РП с конкретным next action. Postcondition: bash-grep по паттерну `Итоги дня|Day summary` (оба языка — issue #234: при `language: english` заголовок DayPlan «Day summary», русский grep всегда FAIL) → `9a OK/FAIL`.

При архивации DayPlan (шаг 3) — frontmatter `status: active` → `status: closed`:
```bash
TODAY_DAYPLAN="${IWE_GOVERNANCE_REPO:-DS-strategy}/archive/day-plans/DayPlan $(date +%Y-%m-%d).md"
[ -f "$TODAY_DAYPLAN" ] && sed -i.bak 's/^status: active$/status: closed/' "$TODAY_DAYPLAN" && rm -f "$TODAY_DAYPLAN.bak"
```
Не путать с шагом 10c ниже (P1, WP-5 Ubuntu-audit): гард day-open-pipeline.sh проверяет присутствие архивного DayPlan в git, не это поле — `status: closed` служит только людям/сторонним инструментам, не текущей реализации гарда.
**9b.** Дописать сводку в WeekReport (`<details>`, обратная хронология). Fallback на WeekPlan только если `week-report-ensure.sh` отказал (нет `current/`). Postcondition: bash-grep по паттерну `Сводка|Results` (оба языка — issue #234) → `9b OK/FAIL`.
`*a/*b FAIL` → НЕ помечать completed, вернуться к записи.
<!-- Детали postconditions: day-close-details.md § Шаг 9 -->

### 10. Rule Classifier
`SCRIPT="${IWE_WORKSPACE:-$HOME/IWE}/.claude/scripts/rule-classifier.py"; [ -f "$SCRIPT" ] && python3 "$SCRIPT" || echo "skip: rule-classifier.py требует ручной установки (claude CLI + PACK-agent-rules)"` (идемпотентно, kill если >60 сек). **ДО коммита** — иначе его правки уходят в незакоммиченный хвост (issue #249).

### 10a. Extensions (after)
`bash .claude/scripts/load-extensions.sh day-close after` → exit 0: `Read` каждый файл из вывода (alphabetic) → выполнить. Exit 1/3 (нет совпадений / нет каталога `extensions/` — штатно для новой установки, либо каталог повреждён) → пропустить. Поддерживает `extensions/day-close.after.md` И `extensions/day-close.after.<suffix>.md`. Симметрично week-close (шаг 9): вызывается ДО финального коммита (10b), чтобы правки расширений попадали в тот же коммит, не оставались незакоммиченным хвостом (issue #320/#322).

### 10a-1. Верификация до отправки (Haiku R23)
Сверка идёт ДО коммита и отправки шага 10b: найденное исправляется в том же коммите, а не поверх уже отправленного закрытия.

Sub-agent Haiku R23 (context isolation): передать полный раздел «Чеклист Day Close» ниже, черновик итогов и список обновлённых файлов. Свой сокращённый список и заранее выставленные оценки делают проверку недействительной. Проверяющий отвечает по каждому пункту: для неприменимого называет основание из протокола, для непроверенного — недостающее свидетельство. Пункты с пометкой «после отправки» он отмечает «ждёт отправки», это не ❌; их закрывают шаги 10b-1 и 11. По ❌ — исправить и повторить сверку исправленного, до этого к шагу 10b не переходить. Проверяющий недоступен или не получил полный вход → назвать пилоту, какая проверка не выполнена; «День закрыт» тогда не писать.

**Проверяющий только читает** (#1808): в задании дословно передай условие «не создавай и не правь файлы, в том числе временные; сверку „было/стало“ делай чтением — `git diff`, `git show <ревизия>:<путь>`». Запись файла проверяющим в автоматическом режиме разрешений поднимает окно подтверждения посреди уже согласованного закрытия.

**Запасной путь, если у агента нет запуска помощника с чистым контекстом** (нет субагента — Codex, Kimi Code; в терминальном Кими помощник есть, это инструмент `Agent`): тот же, что в шаге 4 скилла `run-protocol` — `"$(bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/lib/find-python3.sh" --stdlib-only)" "${IWE_SCRIPTS:-$HOME/IWE/scripts}/close_verify_fallback.py" --verifier <другой агент> --closer <ты> --checklist <полный чеклист Day Close> --files <список обновлённых файлов> --summary <черновик итогов>`; коды возврата, правило «ненулевой код, кроме 10, не значит прошло» и обязательные строки о применимости пунктов в резюме (раннер не запускался, возраст и размер карточек, статусы РП) — там же. Не тот же поставщик, что закрывающий, — иначе вердикт со слабой независимостью. В Kimi Code (расширение VS Code) путь не проверен.

При неполной сверке статусов РП записать в итог число непроверенных РП и причину из дайджеста; «0 расхождений» — только после полной сверки.

**EXTENSION POINT (checks):** `bash .claude/scripts/load-extensions.sh day-close checks` → exit 0: `Read` каждый файл → выполнить. Exit 1/3 (нет совпадений / нет каталога `extensions/` — штатно для новой установки, либо каталог повреждён) → пропустить молча.

### 10b. Финальный коммит (все затронутые репозитории, не только governance)
`git status --short` по КАЖДОМУ репо, который сессия трогала за день — как минимум workspace root (`${IWE_WORKSPACE:-$HOME/IWE}/`, там физически лежат `MEMORY.md` и `memory/*.md`, их правят шаги 4б/4) и `${IWE_GOVERNANCE_REPO:-DS-strategy}` (WeekPlan/DayPlan/WP-REGISTRY). Незафиксированное (включая правки шага 10a) стадировать и коммитить только одной fail-closed командой ниже: ненулевой код = СТОП, отдельный `git commit` после него запрещён. Начинать только после сверки 10a-1; переходить к шагу 10c только после проверки доставки 10b-1.

<!-- issue-511-guard:start -->
```bash
# issue #1176: helper functions live in day-close-helpers.sh, not inline here,
# so Claude Code skill-arg substitution does not corrupt $1/$2 in function bodies.
# Relative to the workspace root, same convention as step 0's load-extensions.sh call.
source .claude/skills/day-close/day-close-helpers.sh
```
<!-- issue-511-guard:end -->

The two helper functions (`assert_staged_scope_or_stop`, `stage_and_commit_or_stop`) are defined in `day-close-helpers.sh` in this directory. Source that file before calling them. Their full bodies and postconditions remain unchanged.


> **Двойной сторож коммита (#511, дважды воспроизведённый класс «git mv + правка → пустой/устаревший дифф»):** механизм 21.08 доказан — `git mv` уже положил rename в индекс, правка нового пути осталась только в worktree, `git add` старого пути упал, но отдельный commit проигнорировал ошибку и зафиксировал прежний staged rename. Функция выше устраняет именно этот путь: commit недостижим после failed add. Механизм 18.08 по имеющейся фактуре всё ещё не установлен, поэтому issue остаётся открытым.
> 1. ПЕРЕД commit: функция сначала запрещает staged-пути вне явного списка, затем сама проверяет код `git add`, непустой общий staged diff и непустой staged-контент каждого явно переданного пути (`git diff --cached -- <path>`). `git add -- <явные пути>` после этой проверки не может добавить чужой путь; повторная проверка по именам после add дала бы ложный отказ для rename, который Git переклассифицировал в delete+add после изменения содержимого. Не повторять commit вручную после отказа функции.
> 1a. **После `git mv` в этом же ходе передавать ТОЛЬКО новый (текущий) путь файла** — старый путь больше не существует на диске, `git add` по нему падает (код 68) и коммит корректно останавливается. Для staged-rename проверка области видимости сверяет обе стороны переименования и принимает новый путь (issue #557, замечание к архивации DayPlan).
> 2. ПОСЛЕ commit: сверить, что правки реально в HEAD — `git show HEAD --stat` содержит перемещённый файл, и `git diff HEAD -- <файл>` пуст (на диске нет незакоммиченных остатков правок).
> 3. Любое срабатывание → СТОП + собрать диагностику в отчёт дня: `git status`, `git diff`, `git log -1 --stat`, точная последовательность выполненных команд — и сообщить пилоту. Индекс намеренно не сбрасывать автоматически: там может быть доказательство инцидента или ранее сделанный `git mv`. После диагностики исправить список путей и повторить единую функцию. Это материал для установления корня #511.

### 10b-1. Проверка доставки (сразу после отправки, до снятия отметки)
Без помощника, командами. Отметка дня ещё стоит, поэтому исправление можно закоммитить.
1. `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/day-close-prepare.sh" --verify --date <закрываемый день>` — итоги на месте, незакоммиченного нет. На strategy_day ожидаем только `9a FAIL` (шаг 0в).
2. В каждом репозитории, который менялся за день (в том числе при повторе после неудачной отправки): `git -C <репо> fetch <удалённый адрес, обычно origin> <ветка> && git -C <репо> merge-base --is-ancestor HEAD FETCH_HEAD`. Код 0 — последний коммит есть в удалённой ветке. Любой другой код, в том числе от `fetch` (нет связи, ветки на сервере нет), — доставка не подтверждена. Репозиторий только на этом компьютере (`git -C <репо> remote` ничего не печатает) → пункт неприменим, назвать его в итоге.
3. Пункт чеклиста «Синхронизация рабочих копий»: статус программы синхронизации, если она настроена, и протухшие семафоры. Закрыть его здесь, до снятия отметки.

Своё не закоммичено или не отправлено → исправить, повторить шаг 10b и эту проверку. Изменил содержание итогов → снова пройти 10a-1. Чужие незакоммиченные файлы не трогать, назвать их пилоту. Отправить не удалось → остановиться здесь: шаги 10c–10e не выполнять, назвать пилоту репозиторий и причину.

### 10c. Heartbeat для Day Open guard
Пишется ПОСЛЕ push шага 10b — DayPlan уже реально закоммичен. Это отметка успешного закрытия для своих программ; штатный day-open-pipeline.sh проверяет архивный DayPlan в git, а не этот файл.

Номер коммита передаётся в `jq` по конвейеру, а не через `$(…)`: кавычки вокруг пути внутри `$(…)` не дают проверке опасных команд разобрать запись через `>`, и она просит ручное подтверждение (#1799). Кавычки вокруг пути не убирать — без них путь с пробелом ломается. Если git не прочитал репозиторий, отметка остаётся пустой (а не «success» без коммита): сообщить об этом пользователю.
```bash
mkdir -p ~/.claude/state
git -C "${IWE_GOVERNANCE_REPO:-DS-strategy}" rev-parse HEAD | jq -R \
  --arg date "$(date +%Y-%m-%d)" \
  --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  '{date: $date, commit_hash: ., timestamp: $ts, status: "success"}' \
  > ~/.claude/state/day-close-last-success.json
```

### 10d. Снять служебную отметку шага 0г (issue #1506)
Кими снимает отметку по разделу «Служебная отметка в Кими» ниже; блок команд здесь — для остальных агентов.

После проверки доставки 10b-1 коммитов в этом протоколе больше нет. Отметка `day-close` этого агента, открытая на шаге 0г, иначе остаётся в `.iwe-runtime/sessions/`, и следующее `session-guard.sh open` предупреждает о сессии без прав на коммит. Закрывается только отметка, записанная этим же разговором (строка `harness_session_id` совпадает; `--only-own-harness` сверяет её внутри `session-guard.sh` под блокировкой, код 3 — отметка не наша), чтобы не снять отметку параллельной сессии того же агента. Нет отметки — команда ничего не делает; отметка чужая или нет номера разговора — `session-guard.sh` отказывает с кодом 3 и ничего не меняет:
```bash
AGENT=$(bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" whoami --field agent 2>/dev/null) && [ -n "$AGENT" ] || AGENT="${IWE_AGENT:-claude-code}"
HK_SEM="${IWE_ROOT:-$HOME/IWE}/.iwe-runtime/sessions/${AGENT}-housekeeping-day-close.open"
[ ! -f "$HK_SEM" ] || bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-close --agent "$AGENT" --only-own-harness
```

### 10e. Отметка закрытия дня от шлюза (РП-427 Ф10.12, РП-529)
Если в сессии есть инструмент `mark_iwe_day` (сервер Aisystant подключён), вызвать его один раз: `mark_iwe_day(kind="close", date=<закрываемый день, YYYY-MM-DD>)`. Дата — день, который закрывается (не обязательно сегодняшний, если закрытие идёт после полуночи). Аккаунт шлюз берёт из токена вызова. Повтор за тот же день безопасен. Инструмента нет или вызов упал: одной строкой предупредить пилота («отметка дня не записана: <причина>») и идти дальше, закрытие дня из-за этого не останавливается.

### 11. Итог закрытия
Сверка уже пройдена (10a-1), доставка подтверждена (10b-1). Здесь только проверить, что шаг 10d снял свою отметку, и закрыть пункты чеклиста с пометкой «после отправки». Файлы на этом шаге не менять. Отметка осталась → сказать об этом пилоту вместе с командой снятия.

### Служебная отметка в Кими
Номер разговора Кими знает только защитная проверка (`docs/KIMI-SETUP.md`, «Защитные проверки»), поэтому команда отметки проходит через неё с одноразовым номером запроса.

**Открыть (шаг 0г).** Найти абсолютный путь к `session-guard.sh` в папке `IWE_SCRIPTS`; получить номер запроса: `python3 -c 'import uuid; print(uuid.uuid4().hex)'`. Отдельным вызовом Shell, без `cd`, `&&`, `|` и переменных, с буквальными значениями: `bash <путь к session-guard.sh> open --housekeeping day-close --agent kimi --kimi-call <номер>`.

Путь с пробелом — в двойных кавычках. 

**Снять (шаг 10d),** если шаг 0г открыл отметку: новый номер и `bash <путь к session-guard.sh> close --housekeeping day-close --agent kimi --kimi-call <новый номер> --only-own-harness`.

**Отказ открытия → остановиться до записи итогов дня** и назвать пилоту причину:
- «не подтверждён номер текущего разговора Кими» — повторить один раз с новым номером. Тот же отказ → проверить подключение из рабочей папки: `"$(bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/lib/find-python3.sh" --stdlib-only)" FMT-exocortex-template/setup/install-kimi-guards.py --workspace "$PWD" --check`. Код 0 (подключено) → назвать пилоту текст отказа и остановиться. Иначе пересказать пилоту ответ программы и предложить подключить по `docs/KIMI-SETUP.md` (в Kimi Code, расширение VS Code, этот путь не проверен). Продолжать без отметки — только по явному слову пилота; тогда шаг 10d пропускается, а в итог записать «отметка дня не ставилась: защитные проверки Кими не подключены».
- «отметка Кими уже открыта» — осталась от прошлого закрытия (в том числе от версии до этого исправления) или её держит другой разговор Кими. Если другого закрытия сейчас нет, пилот снимает её сам в терминале командой из текста отказа. Самому Кими её не снимать.

---

## Чеклист Day Close

- [ ] Все изменения закоммичены и запушены (по всем репо) — **после отправки** (шаг 10b-1)
- [ ] MEMORY.md: если раздел «РП текущей недели» есть, done-РП из него удалены, активные актуальны; drift-scan выполнен (шаг 4б)
- [ ] Index Health Check (шаг 4в): все FAIL/WARN разобраны или помечены skip
- [ ] WP-REGISTRY.md обновлён
- [ ] WeekPlan обновлён (grep по номерам РП — ВСЕ упоминания)
- [ ] DayPlan обновлён (статусы ВСЕХ строк: РП + ad-hoc) — **N/A на strategy_day** (шаг 0в)
- [ ] Сессии дня сверены по open-sessions.log (журнал не правится), зависшие семафоры закрыты через session-guard
- [ ] Captures за день применены (все Quick Close → KE пройден)
- [ ] Утренние приоритеты (шаг 7з): `current/priorities.yaml` → `last_updated` = день после закрываемого, ИЛИ в отчёте закрытия явно записано «приоритеты не обновлены (пропущено пилотом)». Ни того ни другого → вернуться к шагу 7з и спросить пилота (issue #944)
- [ ] **Синхронизация рабочих копий (поручение пилота 21.08) — после отправки (шаг 10b-1):** все машины/копии установки ↔ GitHub синхронизированы, за исключением работающих сейчас сессий. Проверка: `git status -sb` в governance-репо (без ahead/behind) + статус sync-скрипта вторичных копий (если настроен, напр. `remote-git-sync.sh --status`). «Deferred из-за живого семафора» — норма для реально работающей сессии; протухший семафор при запушенном отчёте — аномалия: закрыть семафор до завершения Day Close.
- [ ] Linear sync: статусы соответствуют git. Кол-во active РП в REGISTRY = active issues в Linear
- [ ] Repo CLAUDE.md: feat-коммиты → новые правила?
- [ ] DayPlan сегодня → `archive/day-plans/` (старые DayPlan'ы в `current/` тоже) — **DayPlan сегодня N/A на strategy_day** (шаг 0в), старые — архивировать в любом случае
- [ ] WP context: done → `mv inbox/ → archive/wp-contexts/`
- [ ] Lesson Hygiene: HOT-лимит памяти (`memory-bleed.sh --hot-only`) в норме
- [ ] Draft-list: Pack обогащён → черновик предложен?
- [ ] Видео: обработанные помечены (если video.enabled)
- [ ] Governance: REPOSITORY-REGISTRY, navigation.md, MAP.002
- [ ] Backup: `day-close.sh` выполнен
- [ ] **Rule-engine FP-stats** (WP-272 Ф2.5): `[ -f ${IWE_WORKSPACE:-$HOME/IWE}/.claude/scripts/fp-stats.py ] && python3 ${IWE_WORKSPACE:-$HOME/IWE}/.claude/scripts/fp-stats.py --date $(date +%Y-%m-%d) || echo "skip: fp-stats.py не найден (rule-classifier.py для него не нужен)"` → если есть `⚠️ REVISE` → **спросить пилота по факту флага** (WP-545 Ф5, 21.08 — заменяет прежний еженедельный R8-вопрос, который спрашивал вслепую по расписанию, не по конкретному сигналу): «правило `<X>` — это ложные срабатывания детектора, или реальный, но неудобный сигнал?» Ответ → в «Завтра начать с» вместе с решением (переформулировать правило / оставить как есть)
- [ ] Верификация compliance: /verify запускался сегодня?
- [ ] WakaTime + Мультипликатор: часы / бюджет ПО ФАКТУ (`00-index.md` корня записей сессий перечислен; ad-hoc оценены по ходам; сверхплановое — по факту); sanity check ≥10 peer-сессий
- [ ] Итоги дня записаны в DayPlan **(postcondition 9a: grep подтверждён)** — **N/A на strategy_day** (шаг 0в)
- [ ] Handoff-валидация: «Завтра начать с» содержит ВСЕ pending РП с конкретным next action — на strategy_day проверять в WeekReport (шаг 9b), в остальные дни в DayPlan (шаг 9a)
- [ ] Сводка итогов записана в WeekReport (`<details>`, обратная хронология) **(postcondition 9b: grep подтверждён)**
- [ ] Новое репо → MAPSTRATEGIC.md + Strategy.md

Все ✅ → «День закрыт.» Иначе — указать что осталось.

<!-- USER-SPACE -->
<!-- /USER-SPACE -->
