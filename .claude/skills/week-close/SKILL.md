---
name: week-close
description: "Протокол закрытия недели (Week Close). Ретро 7 дней + carry-over в новую неделю + платформенные шаги (бэкап, dirty repos)."
argument-hint: ""
version: 1.3.1
layer: L1
status: active
browser_safe: false
triggers:
  slash: [/week-close]
  phrases: []
routing:
  executor: sonnet
  deterministic: false
agents: single
interaction: multi-step
gates_required: []
gates_enforced: []
gates_rationale: "операционный скилл; WP Gate применим только при создании нового РП, не для операционных вызовов"
audience: user
runs_on: [claude, kimi]
---

# Week Close (протокол закрытия недели)

> **Роль:** Плановик (DP.ROLE.066) ведёт недельный ритуал; Стратег (R1) подключается по триггеру пересмотра приоритетов (DP.SC.051). **Бюджет:** ~30 мин.
> **Принцип:** SKILL.md = L1 платформенный файл. Пользователь не редактирует напрямую — только через `extensions/`.
> **Стиль текста:** ретро недели и новый WeekPlan читает пилот → весь текст синтезировать в базе разговорного стиля (S0 база + S1 автор, источник DP.SC.050): русский, без машинных меток, главная мысль первой, код РП и путь только в скобках, всё описано словами.

## When to use

Протокол закрытия недели (Week Close). Ретро 7 дней + carry-over в новую неделю + платформенные шаги (бэкап, dirty repos).

## БЛОКИРУЮЩЕЕ: пошаговое исполнение

Week Close = протокол. Блокирующее требование — наблюдаемое свойство: **ни один шаг не пропущен молча**; каждый шаг отмечается ДО перехода к следующему.
**Шаг 0 — ПЕРВОЕ действие:** зафиксировать список шагов прямо сейчас (до любых других действий) — в списке задач (см. следующую строку).
Каждый шаг алгоритма → отдельная задача (pending → in_progress → completed). Список задач — инструмент, который выдан в этой сессии: TodoWrite или TaskCreate/TaskUpdate (в части сборок Claude Code при `CLAUDE_CODE_ENABLE_TODO_TOOLS=1` выдаётся только второй; отложенный инструмент сначала загрузить поиском инструментов). Ручная нумерация («Шаг X из Y: <название> — выполнен») — только если нет ни того, ни другого: сообщить пилоту одной строкой и записать факт замены в отчёт (issues #561, #563, #1743).

## Algorithm

### 0. Extensions (before)
Загрузить: `bash .claude/scripts/load-extensions.sh week-close before`. Exit 0 → `Read` каждый файл из вывода (alphabetic) → выполнить как первые шаги. Exit 1 → пропустить. Поддерживает `extensions/week-close.before.md` И `extensions/week-close.before.<suffix>.md`.

### 0а. Session-guard: привязка к РП-1 (S-68 — каждый коммит обязан нести реальный РП)
Week Close сам по себе не рабочий продукт (см. `gates_rationale` выше — исключение из WP Gate уже заявлено для этого скилла), но `session-open-gate.sh` (отдельный, более узкий гейт именно на `git commit`/`push`, S-68) исключения не делает — финальный коммит протокола без привязки к `--wp` будет отклонён. Если сессия уже привязана к другому РП, вторая привязка не нужна:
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
[ "$ALREADY_BOUND" = 1 ] || bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" open --housekeeping week-close --agent "$AGENT" 2>&1 || true
```
`session-open-gate.sh` принимает `housekeeping: week-close` как легитимную привязку — это закрытый список из 4 операционных протоколов, не произвольная причина (S-68 запрещает именно произвольные `--housekeeping`-обходы, не эти четыре). Отказ открытия (коллизия с параллельной сессией) не блокирует протокол.

### 0б. Свободное ретро недели [[gate]]

До механического сбора данных задать пилоту одним сообщением два вопроса: «Что на этой неделе сработало хорошо?» и «Что не сработало, какой был главный блокер?». Ответ записать дословно; не выводить его из списка коммитов или статусов РП. Если пилот пропустил один из вопросов, для соответствующего поля записать «нет ответа».

Сформировать JSON стандартной библиотекой Python (`json.dumps`, без ручной подстановки ответа в код или JSON-строку) с полями `subtype: preclose_retro`, `retro_worked` и `retro_failed`. После ответа пилота записать событие:

Журнал пишется в ту копию governance-репо, из которой шаг 11 делает коммит (`WC_REPO`; по умолчанию основная копия, а если сессия работает в изолированной копии — её путь). Путь по умолчанию в `ledger-append.sh` указывает на основную копию, поэтому `IWE_LEDGER_DIR` задаётся явно (issue #1550):

```bash
WEEK=$(date +%Y-W%V)
WC_REPO="${WC_REPO:-${IWE_WORKSPACE:-$HOME/IWE}/${IWE_GOVERNANCE_REPO:-DS-strategy}}"
export IWE_LEDGER_DIR="$WC_REPO/machine/ledger"
bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/ledger-append.sh" week "$WEEK" pilot_answer "$RETRO_JSON" week-close
LEDGER_WEEK_REL="machine/ledger/$(. "${IWE_SCRIPTS:-$HOME/IWE/scripts}/lib/ledger-path.sh" && ledger_path_rel week "$WEEK")"
```

`RETRO_JSON` — сформированный выше JSON с ответами; не вызывать запись до получения ответа. Отказ записи останавливает Week Close, а не превращается в завершённую рефлексию. Проверить в недельном ledger (`$WC_REPO/$LEDGER_WEEK_REL`), что событие `pilot_answer/preclose_retro` действительно записано.

**Шаг 0б здесь ещё не выполнен** — он выполнен только после шага 11, когда файл журнала вошёл в коммит закрытия недели и этот коммит опубликован. Строка `PUBLISH_TRIGGER_FAIL` после записи на обычной установке ожидаема: службы-отправщика журнала (`ledger-publish.service`) в поставке шаблона нет, её вызов из `scripts/lib/ledger-publish-kick.sh` срабатывает только там, где служба установлена отдельно. Сохранение журнала делает шаг 11, не служба.

### 1. Сбор данных за 7 дней

**Коммиты:**
```bash
for repo in $(ls ${IWE_WORKSPACE:-$HOME/IWE}/); do
  if [ -d ${IWE_WORKSPACE:-$HOME/IWE}/$repo/.git ]; then
    commits=$(git -C ${IWE_WORKSPACE:-$HOME/IWE}/$repo log --since="last monday 00:00" --until="today 00:00" --oneline --no-merges 2>/dev/null)
    [ -n "$commits" ] && echo "=== $repo ===" && echo "$commits"
  fi
done
```

**Календарь недели:**
```bash
bash ${IWE_WORKSPACE:-$HOME/IWE}/scripts/server-calendar.sh --week $(date -v-mon +%Y-%m-%d 2>/dev/null || date -d "last monday" +%Y-%m-%d)
```
Сверить запланированные встречи/задачи с фактом: что состоялось, что перенеслось, что отменилось. Для задач с отчётами (🔧 backup stress-test и т.п.) — проверить наличие артефакта.

Сопоставить коммиты и календарь с РП в WeekPlan → определить статусы (done/partial/not started).

### 2. Headless week-review (если включён launchd Пн 00:00)

> **Условный шаг:** если запущен через `strategist.sh week-review` (Пн 00:00 launchd) — алгоритм идёт через `{{IWE_TEMPLATE}}/roles/strategist/prompts/week-review.md`. В интерактивном режиме `/week-close` (вечер Вс) — выполнять следующие шаги вручную.

### 3. Ретро (closed/partial/not_started/blocked)

**3a.** Закрытые РП: что сделано, ключевые артефакты, мультипликатор за неделю.
**3b.** Частичные: % выполнения, что осталось, перенос в W+1.
**3c.** Не стартовавшие: причина, перенос или закрытие.
**3d.** Заблокированные: блокер, ETA снятия.

### 4. Метрики недели

- Completion rate: X/Y РП (N%)
- Коммитов всего, активных дней
- WakaTime итог недели (физическое время)
- Бюджет закрыт (сумма done × бюджет + partial % × бюджет)
- Мультипликатор недели = Бюджет закрыт / WakaTime
- **Калибровка гипотез (WP-496, из шага 6a):** сверено N записей за неделю; из них с уверенностью ≥80% — доля подтвердившихся (порог: ≥0.9 от заявленной уверенности, иначе «уверенность завышена» — явно отметить в WeekReport). Если сверок не было на этой неделе — не считать, пропустить строку.

### 5. Carry-over → W+1

Незавершённые РП с pending/in_progress статусами → перенести в новый WeekPlan W{N+1} (создаст session-prep автоматически в Пн 04:00 либо вручную).

### 5b. Pending фазы внутри активных РП (B-005)

> **Зачем:** carry-over §5 работает на уровне РП (status: in_progress → перенос). Pending **фазы** внутри Ф-таблиц context-файлов могут потеряться: если родительский РП в `in_progress` — pending-фаза не выделяется автоматически; если родительский ушёл в `done` — фаза теряется вместе с context-файлом.

```bash
bash ${IWE_SCRIPTS}/pending-phases-sweep.sh
```

Скрипт обходит все `${IWE_WORKSPACE:-$HOME/IWE}/${IWE_GOVERNANCE_REPO:-DS-strategy}/inbox/WP-*.md` со `status: in_progress` (или без явного status), извлекает строки Ф-таблицы со статусом `⏳ pending` / `pending`, выводит сводку формата:

```
WP-NNN: pending-фазы (M):
  Фx — <описание фазы>
  Фy — <описание фазы>
```

Для каждой pending-фазы решить: **(a)** делать на этой неделе → добавить в W{N+1} как явный пункт; **(b)** переоценить (блокер? устарела?); **(c)** оставить как есть (если ожидание внешнего события — записать ожидаемый триггер).

Если скрипта нет — fallback: `grep -l "status: in_progress" ${IWE_WORKSPACE:-$HOME/IWE}/${IWE_GOVERNANCE_REPO:-DS-strategy}/inbox/WP-*.md` → для каждого `grep -E "⏳.*pending|Ф[0-9]+.*pending"`.

### 6. Captures и уроки

- Просмотреть `inbox/fleeting-notes.md` за неделю → маршрутизировать невыключенные.
- Уроки сессий памяти — см. §7d ниже (`memory-bleed.sh`, issue #1314: прежняя формулировка здесь ссылалась на несуществующую секцию «Уроки» в MEMORY.md и дублировала §7d).
- Drift-scan недели: что в MEMORY.md устарело за 7 дней.
- **Проверка полноты переноса перед архивацией (WP-5, 2026-07-10):** `bash {{IWE_SCRIPTS}}/check-wp-transfer-completeness.sh --all "${IWE_ROOT:-$HOME/IWE}"` по `inbox/WP-N/` — выводит `results_not_captured`-флаги (проставленные при закрытии без заполненного `results_in`) и файлы в подпапках без учёта в основном контекст-файле. Для каждого warning — пилот решает: (a) действительно нужен перенос знания, найти куда; (b) файл технический/устарел, можно оставить; (c) `results_in` заполнить постфактум. Не блокирует Close.

### 6a. Сверка журнала гипотез (LPF, WP-496)

> Регламент: `memory/lpf-hypothesis-log.md`. Журнал: `${IWE_GOVERNANCE_REPO:-DS-strategy}/current/hypotheses-log.md`.

1. Прочитать `hypotheses-log.md` — отфильтровать записи со статусом «на сверке» И датой сверки ≤ сегодня. Записи со статусом «черновик» (не подтверждённые пилотом Note-Review) — пропустить, они не в цикле сверки.
2. Для каждой найденной записи: сверить критерий фальсификации с доступной фактурой (коммиты недели, `domain_event`, инфраструктурные логи, факты из ретро §3-4 этого протокола).
3. Предложить вердикт: подтверждена / опровергнута / частично подтверждена / неприменимо (если условие критерия физически не выполнено — например, зависимый артефакт не был доставлен — гипотеза не проверяема, не «опровергнута»).
4. Пилот утверждает или правит вердикт → записать **новой** записью в конец журнала со ссылкой на исходную (`Сверка H-NNN`). Исходную запись не редактировать.
5. Для каждого вердикта — явное действие (обновить уверенность на будущее / добавить шаг в чек-лист / завести РП / зафиксировать кандидат в паттерн — §6 Capture-to-Pack). Вердикт без действия = «повисший», не закрывать неделю с повисшими вердиктами.
6. Если сверенных записей нет — пометить явно «сверка гипотез: 0 записей с наступившей датой» в WeekReport (не пропускать шаг молча).

### 6b. Проактивная сверка каденции архивации карточек (WP-545 Ф3)

> **Зачем:** протокол Close (§ 5c) — реактивный: предлагает архивацию только когда агент случайно касается конкретной карточки. Прецедент WP-7 — механизм архива существовал, но использование прекратилось на 2 месяца, пока карточка не была замечена вручную. Этот шаг закрывает разрыв: сканирует весь `inbox/` безусловно каждую неделю.

```bash
S="${IWE_SCRIPTS:-$HOME/IWE/scripts}"
PY3="$(bash "$S/lib/find-python3.sh")" && "$PY3" "$S/archive-cadence-sweep.py" --format md
```

Критерий (тот же, что и в § 5c, не переизобретается): `created` >14 дней И карточка >400 строк, при отсутствии `inbox/WP-N/WP-N-archive.md`. Отказ пилота (`archive_declined: YYYY-MM-DD`) уважается 14 дней от отметки.

Вывод — список кандидатов, отложенных по cooldown и (диагностически) расхождений `archive:`-поля с фактом файла. **Не архивировать автоматически** — только вставить список в WeekReport (§8) как явную рекомендацию; решение по каждой карточке пилот принимает при следующем открытии (через § 5c реактивного механизма).

### 7. Платформенные шаги

#### 7a. Проверка здоровья бэкапов

> Обязательный шаг перед бэкапом. Запускает `iwe-backup-check.sh` (WP-317 supplement).
> **issue #880:** `backup_enabled: false` в `params.yaml` → пользователь ведёт свой бэкап через собственное расширение (`week-close.after.*.md`) — пропустить 7a и 7b целиком, не запускать встроенную проверку/бэкап вообще.

```bash
grep -qE '^backup_enabled:[[:space:]]*false([[:space:]]*(#.*)?)?$' "${WORKSPACE_DIR}/params.yaml" 2>/dev/null && BACKUP_DISABLED=1 || BACKUP_DISABLED=0
```

`BACKUP_DISABLED=1` → пропустить 7a и 7b, перейти к 7c. Иначе:

```bash
bash ${IWE_SCRIPTS}/iwe-backup-check.sh
```

Если вернул ❌ (exit 2) — устранить критичные gaps ДО бэкапа (устаревший бэкап >14 дней, недоступная цель бэкапа — iCloud Drive по умолчанию либо `backup_dir` из `params.yaml`, если задан: не включён iCloud Drive, том не подключён или папка только для чтения).  
Если вернул ⚠️ (exit 1) — зафиксировать warnings в WeekReport, продолжить. Предупреждение «архивов пока нет» (первая неделя на новой установке или новый `backup_dir`) — не повод пропускать 7b: именно 7b создаёт первый архив.  
Если ✅ (exit 0) — бэкап в норме.

#### 7b. Бэкап IWE в архив

> Условный шаг: только если цель бэкапа задана — iCloud Drive на macOS по умолчанию или `backup_dir` из `params.yaml` на любой ОС (issue #1349), и только если `BACKUP_DISABLED=0` (см. 7a). Запускать ТОЛЬКО если 7a не вернул ❌; при предупреждении «архивов пока нет» — выполнять, это и создаёт первый архив. Цели нет (не macOS и `backup_dir` пуст; 7a пишет N/A) — шаг пропустить.

```bash
${IWE_SCRIPTS}/backup-icloud.sh
```

Архив всех файлов IWE (без `.git`, `node_modules`, `.venv`) → цель бэкапа (`backup_dir` или iCloud Drive). Хранит 4 последних архива.

#### 7c. Скан незакоммиченных файлов

```bash
${IWE_SCRIPTS}/check-dirty-repos.sh
```

Если есть грязные репо → закоммитить и запушить ДО завершения Week Close.

#### 7c-bis. Забытые наработки вне текущей ветки

```bash
${IWE_SCRIPTS}/check-repo-residue.sh
```

Дополняет 7c, не заменяет: 7c видит незакоммиченное и незапушенное в текущей ветке, эта проверка — то, что исчезнет вместе с рабочей копией: отложенные правки (stash), ветки с коммитами, которых нет на сервере, дампы и файлы доступа вне git (в том числе внутри неотслеживаемых и игнорируемых папок; папки зависимостей вроде `node_modules` и `.venv` обычный прогон пропускает, `--deep` проверяет и их). Плюс две проверки по всей машине: **вторая рабочая копия** того же репозитория и **просроченный архив** (истёк срок в `RETENTION.yaml` папки бэкапов, по умолчанию `~/backups`, другая папка — переменная `REPO_RESIDUE_BACKUPS`). Печатаются только класс находки и путь, содержимое файлов не читается. Код 0 — ничего нового, код 2 — есть находки.

1. Находки записать в WeekReport отдельным разделом «Забытые наработки» (репо, класс, что найдено). Первый запуск на давно работающей установке может дать десятки находок — это накопленное за всё время, не сбой; разбирать можно по частям, неразобранное вернётся через неделю.
2. По каждой находке пользователь решает: сохранить наработку (закоммитить, опубликовать ветку, перенести файл) — или принять находку. Принять = строка в `${IWE_GOVERNANCE_REPO:-DS-strategy}/machine/repo-residue-accepted.tsv`: `репо<TAB>класс<TAB>что<TAB>причина<TAB>ГГГГ-ММ-ДД`. «Что» — какая именно находка принята: её ключ, точный виден в поле item вывода --json (имя ветки, путь файла, id отложенной правки, адрес с копиями, имя архива), `-` у находки, которая у репо бывает одна. Строка скрывает только эту находку: новая ветка или новый файл того же класса покажутся; `*` осознанно скрывает весь класс в репо — только по прямой просьбе пользователя. Последняя колонка — срок повторного решения; после него находка вернётся с пометкой «просрочено». Строки старого формата (четыре колонки, без «что») ничего не скрывают и поднимаются с пометкой «старый-формат» — спросить пользователя, что именно было принято, и дописать третью колонку. Строку дописывает агент только со слов пользователя — с причиной и сроком. Файла нет (установка старше этой версии) → создать его с шапкой из `seed/strategy/machine/repo-residue-accepted.tsv` шаблона.
3. **Ничего не удалять автоматически** — ни stash, ни ветки, ни файлы, ни копии. Удаление — только отдельным явным решением пользователя по конкретной находке; перед удалением рабочей копии — прогон с `--deep` (добавляет поиск оторванных коммитов, которые не попадают ни в бэкап, ни в зеркало).

#### 7d. Memory Validate (T22b, WP-217 Ф10.2)

```bash
bash ${IWE_SCRIPTS}/memory-bleed.sh
```

**Нарушения** (HOT-лимит, orphans, superseded_by без ссылки) → исправить до коммита Week Close.
**Кандидаты на понижение горизонта** → информативно, пользователь решает при следующем Month Close.

#### 7e. ТО памяти (T, SC.024.3 §5)

> Проверка здоровья статической нагрузки контекста. Флаги — информативно, пользователь решает.

```bash
IWE_ROOT="${IWE_ROOT:-$HOME/IWE}"
MEMORY_DIR="$IWE_ROOT/memory"
echo "=== distinctions.md ===" && wc -l ${IWE_WORKSPACE:-$HOME/IWE}/.claude/rules/distinctions.md
echo "=== MEMORY.md ===" && wc -l "$MEMORY_DIR/MEMORY.md"
echo "=== memory/ файлы (mtime >14д) ===" && find "$MEMORY_DIR" -name "*.md" -mtime +14 -not -name "MEMORY.md" -not -path "*/archive/*" | sort
```

| Метрика | Порог | Действие |
|---------|-------|---------|
| distinctions.md строк | **> 150** | Drift-флаг (порог синхронизирован с исполняемым `verify-context-budget.sh` — issue #736, тот же файл, тот же канон, не два расходящихся числа). Зафиксировать в Week Report, добавить задачу в техдолг. |
| MEMORY.md строк | **> 200** | Флаг превышения лимита. Предложить архивацию старых feedback в `archive/`. |
| memory/*.md без обращения > 14д | **> 5 файлов** | Предложить понизить `horizon: warm` (пользователь решает при Month Close). |

#### 7f. Hindsight health check (только при явном подключении)

> Hindsight — опциональное L2-расширение. Week Close проверяет уже подключённый
> сервис, но не запускает его автоматически и не превращает отсутствие сервиса
> в ошибку закрытия недели.

```bash
HINDSIGHT_CONFIGURED=0
[ -f "$HOME/.iwe/hindsight.env" ] && HINDSIGHT_CONFIGURED=1
[ "${IWE_HINDSIGHT_RETAIN:-}" = "1" ] && HINDSIGHT_CONFIGURED=1

if [ "$HINDSIGHT_CONFIGURED" -eq 0 ]; then
  echo "N/A: Hindsight не настроен (опциональное расширение)"
elif ! command -v docker >/dev/null 2>&1; then
  echo "⚠️ Hindsight подключён, но Docker недоступен — запускать только после решения пользователя"
else
  echo "=== Hindsight container ==="
  docker ps --format "table {{.Names}}\t{{.Status}}" | grep iwe-hindsight || \
    echo "⚠️ Container not running — запускать только после решения пользователя"
  echo "=== Hindsight log (last 20) ==="
  tail -20 "$HOME/.iwe/hindsight.log" 2>/dev/null || echo "⚠️ No log file"
  if docker ps --format "{{.Names}}" | grep -qx iwe-hindsight; then
    docker exec iwe-hindsight ls -lh /data/hindsight.db
  fi
fi
```

**Проверки при подключённом Hindsight:**
- Container `iwe-hindsight` → статус `Up`; если не запущен — сообщить пользователю, не запускать автоматически
- Лог без `FAIL` за неделю. Если есть FAIL → `docker logs iwe-hindsight` → диагностика (OpenAI key? network? disk?)
- Размер БД: если >100MB → флаг ротации
- **Whitelist review:** нужно ли добавить новые скиллы в `RECALL_SKILLS` (созданные за неделю)?

#### 7g. Секреты открытыми файлами (WP-529 Ф290, этап 1)

> Только чтение, значения не показываются. Включено по умолчанию (решение пилота 09.12, РП-616 Ф24); `secrets_report_enabled: false` в `params.yaml` выключает шаг. Ключа в файле нет = включено.

```bash
grep -qE '^secrets_report_enabled:[[:space:]]*false([[:space:]]*(#.*)?)?$' "${WORKSPACE_DIR}/params.yaml" 2>/dev/null && SECRETS_REPORT_DISABLED=1 || SECRETS_REPORT_DISABLED=0
[ "$SECRETS_REPORT_DISABLED" = 1 ] || bash "${IWE_SCRIPTS}/iwe-secret-report.sh" --signal || true
```

Команда печатает одну строку только при находках (число файлов с открытыми секретами и сколько из них с правами шире 600), без имён и значений. Строку сказать человеку в чате. В WeekReport и в коммит её не записывать. Строки нет: молчать. Подробности человек запускает сам в терминале: `bash scripts/iwe-secret-report.sh` (имена: `--names`).

### 8. Запись итогов в WeekReport (split, ОПТ-5)

> **Split (WP-297 ОПТ-5):** факты недели живут в `WeekReport W{N}`, не в WeekPlan. WeekPlan — только намерения.

1. Открой текущий `WeekReport W{N} YYYY-MM-DD.md` (если нет — создай при следующем session-prep, см. CLAUDE.md §9 правило split).
2. Дополни секцию «Итоги W{N}» (структура — см. `roles/strategist/prompts/week-review.md`).
3. Также дополни секцию **«Сверка РП↔НЭП»** в WeekPlan W{N}: для каждого закрытого РП — какая НЭП снята / какой R-результат продвинут? Это вход в Strategy Session W{N+1}. **Не оставляй строку-заглушку** (`| ... | ... |`) без хотя бы одной реальной строки — пройди список закрытых РП недели (шаг 5) и для каждого сверься с `docs/Dissatisfactions.md` на явную связь (поле «Связанный РП» в реестре НЭП или обратная ссылка в контексте РП); нет связи → «нет» в столбце, не пропуск строки.
4. Заполни секцию **«Рекомендации изменений в НЭП и Стратегию»** в WeekPlan W{N} — что узнали на этой неделе → что менять в `Dissatisfactions.md` / `Strategy.md`.

### 9. Extensions (after)

Загрузить: `bash .claude/scripts/load-extensions.sh week-close after`. Exit 0 → `Read` каждый файл из вывода (alphabetic) → выполнить. Exit 1 → пропустить. Поддерживает `extensions/week-close.after.md` И `extensions/week-close.after.<suffix>.md`.

### 10. Оценка качества недели (WP-310 Gap-А)

Спросить пользователя: **«Оцени качество недели 1-5:  
1 = механически (шёл по инерции, голова не работала)  
2 = поверхностно (что было, что сделано — без анализа паттернов)  
3 = норма (осознанно, видишь паттерны, без прорывов)  
4 = хорошо (конкретные решения, что-то понято по-новому)  
5 = прорывная (изменилось понимание системы, ключевые решения)»**

Ответ N → включить `q:N` в commit message следующего шага.  
Если пользователь пропускает → commit без `q:`.

### 11. Закоммитить governance-репо

```bash
WEEK=$(date +%Y-W%V)  # shell variables of step 0б do not survive between calls: recompute
WC_REPO="${WC_REPO:-${IWE_WORKSPACE:-$HOME/IWE}/${IWE_GOVERNANCE_REPO:-DS-strategy}}"
LEDGER_WEEK_REL="machine/ledger/$(. "${IWE_SCRIPTS:-$HOME/IWE/scripts}/lib/ledger-path.sh" && ledger_path_rel week "$WEEK")"
(cd "$WC_REPO"
git status --short
# НЕ git add -A/git add ./git add -u — AGENTS.md CRITICAL (может захватить работу других агентов)
# Стейджить ТОЛЬКО файлы, изменённые в шагах 1-10 (в массив для pathspec):
WC_FILES=(<каждый файл явным путём: WeekPlan, WeekReport, WP-REGISTRY, inbox/WP-*.md и т.д.> "$LEDGER_WEEK_REL")
git add "${WC_FILES[@]}"
git diff --cached --name-only  # проверить scope — только week-close файлы
# pathspec после `--`: commit ТОЛЬКО свои файлы, не подметаем чужой индекс
git commit -m "week-close: W{N} итоги q:{score}" -- "${WC_FILES[@]}"
git push
)
```

Команды выше выполняются в `$WC_REPO` (та же копия, что в шаге 0б). Если правки идут через изолированную копию и публикацию (`ds-publish.sh`), файл журнала публикуется вместе с остальными файлами закрытия тем же вызовом.

**Проверка шага 0б (issue #1550).** После публикации:

```bash
# issue #1705: the branch is the remote default (origin/HEAD), "main" only when that
# symref is missing - the same rule as #1209 (a governance repo whose branch is master
# has no remote branch named main, and the check always answered "not saved").
DEFAULT_BRANCH="$(git -C "$WC_REPO" symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's#^refs/remotes/origin/##' || true)"
DEFAULT_BRANCH="${DEFAULT_BRANCH:-main}"
git -C "$WC_REPO" fetch -q origin "$DEFAULT_BRANCH"
# Saved = the file in the working copy is byte-identical to the one on origin/<default branch>.
# A ledger published earlier this week and appended again since does not count.
if git -C "$WC_REPO" show "origin/$DEFAULT_BRANCH:$LEDGER_WEEK_REL" 2>/dev/null | cmp -s - "$WC_REPO/$LEDGER_WEEK_REL"; then
  echo "0б: журнал недели сохранён ($(git -C "$WC_REPO" log -1 --format=%h "origin/$DEFAULT_BRANCH" -- "$LEDGER_WEEK_REL"))"
else
  echo "0б: ЖУРНАЛ НЕДЕЛИ НЕ СОХРАНЁН: $WC_REPO/$LEDGER_WEEK_REL"
fi
```

Только при первом исходе отметить шаг 0б выполненным. При втором шаг 0б остаётся невыполненным, а итоговая сводка закрытия недели прямо говорит пилоту, что журнал ретро не сохранён, и печатает полный путь файла — его можно сохранить отдельным коммитом. Проверка сравнивает файл в рабочей копии с версией на основной ветке сервера (`origin/HEAD`; запасной вариант — `main`, обращение #1705: у репозитория управления с веткой `master` проверка всегда отвечала «не сохранён»): перестроенная при публикации история (rebase) засчитывается, а журнал, опубликованный раньше на этой неделе и дописанный после, — нет.

### 12. Верификация (Haiku R23)

Запустить sub-agent Haiku в роли R23 Верификатор (context isolation).
Передать: чеклист, итоги недели, список обновлённых файлов.

---

## Чеклист Week Close

- [ ] Пилот ответил на свободное ретро недели; `pilot_answer/preclose_retro` записан в недельный ledger (шаг 0б)
- [ ] Все изменения закоммичены и запушены (по всем репо)
- [ ] Ретро 7 дней: closed/partial/not_started/blocked разобраны
- [ ] Метрики посчитаны (completion rate, мультипликатор)
- [ ] Carry-over → W+1 (или явно «нет»)
- [ ] Pending фазы активных РП обойдены (`pending-phases-sweep.sh` или fallback grep) — решения зафиксированы
- [ ] Каденция архивации карточек сверена (`archive-cadence-sweep.py`) — список в WeekReport
- [ ] Backlog `docs/Backlog.md` обойдён в следующую Strategy Session (либо триггеры активированы, либо явно «B-NNN живёт без триггеров»)
- [ ] Captures маршрутизированы, уроки записаны
- [ ] Drift-scan недели: устаревшие факты обновлены
- [ ] Проверка бэкапов (iwe-backup-check.sh) выполнена
- [ ] Бэкап в архив выполнен (если задана цель: iCloud Drive на macOS или `backup_dir`)
- [ ] Dirty repos: 0 (или явно проигнорированы)
- [ ] Забытые наработки (`check-repo-residue.sh`): находки в WeekReport, по каждой — действие или принятие с причиной и сроком; ничего не удалено без явного решения
- [ ] ТО памяти: distinctions.md/MEMORY.md/memory/*.md проверены, флаги зафиксированы (или «норма»)
- [ ] Итоги W{N} записаны в WeekPlan
- [ ] Extensions `.after.md` выполнены (если есть)
- [ ] Hindsight: `N/A` (не настроен) или при явном подключении проверены container/log/размер БД; автозапуска не было
- [ ] Оценка качества недели q:N задана (1-5) и включена в commit message
- [ ] Governance-репо закоммичено
- [ ] Peer-сессии недели: WP Gate проверен (только сессии с 2026-06-09):
  ```bash
  # #1773: new sessions live in MC-sessions when it exists, older ones in the governance repo.
  find ${IWE_WORKSPACE:-$HOME/IWE}/MC-sessions ${IWE_WORKSPACE:-$HOME/IWE}/${IWE_GOVERNANCE_REPO:-DS-strategy}/sessions -type f -name "peer-prompt.md" 2>/dev/null \
    | awk -F/ '{d=$(NF-1); match(d,/^[0-9]{4}-[0-9]{2}-[0-9]{2}/); print substr(d,RSTART,RLENGTH) " " $0}' \
    | awk '$1 >= "2026-06-09" {print $2}' \
    | xargs -I{} sh -c 'grep -q "Открытие (WP Gate)" "{}" || echo "WP-GATE-MISS: {}"'
  # Пропуски фиксировать в inbox/bugs/bug-YYYY-MM-DD-wp-gate-miss.md или «нет пропусков»
  ```

Все ✅ → «Неделя закрыта.» Иначе — указать что осталось.

<!-- USER-SPACE -->
<!-- /USER-SPACE -->
