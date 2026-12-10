# INBOX-CONVENTION — правила папки входящих для рабочих продуктов

> **Применимость:** репозиторий стратегии (`inbox/`) и любой другой репозиторий с папкой `inbox/WP-N/`.
> **Кто читает:** агент при создании и правке РП, `scripts/create-wp.sh` (создаёт карточку по шаблону), `scripts/check-wp-card-schema.py` (проверка карточек, только отчёт).
> Свою копию этого файла можно править: проверка читает перечни из `docs/INBOX-CONVENTION.md` вашего репозитория, а если файла нет — из копии шаблона IWE.

## Принцип: один РП = одна папка

Все материалы одного рабочего продукта (РП) лежат в **одной папке** `inbox/WP-{N}/` с основным файлом `WP-{N}.md`.

**Папка заводится всегда**, даже если у РП один файл. Плоские файлы `inbox/WP-{N}*.md` рядом с папками запрещены: такой РП не находят скрипты, которые ищут папки, и при росте его приходится переносить вручную.

## Формат папки

```
inbox/WP-316/
├── WP-316.md              ← основной файл: карточка РП (обязателен)
├── INBOX.md               ← почтовый ящик РП (обязателен, может быть пустым)
├── f2-poc/                ← подпапки по фазам и темам (по желанию)
└── README.md              ← по желанию, если структуру папки нужно объяснить
```

**Основной файл `WP-{N}.md`:**
- имя — только номер, без названия (название — в поле `title:` шапки);
- шапка (frontmatter) обязательна, обязательные поля: `wp`, `title`, `status`, `created`.

**Дополнительные материалы РП** — внутри той же папки: `inbox/WP-{N}/<тема>.md`, без префикса `WP-{N}-` (номер уже в пути).

**Подпапки:** `f{N}-<тема>/` — фаза РП; `data/` — данные; `scripts/` — скрипты этого РП.

## Запрещённые варианты

| Вариант | Пример | Почему плохо |
|---|---|---|
| Плоский файл вместо папки | `inbox/WP-316.md`, `inbox/WP-316-foo.md` | нарушает «всегда папка», РП не находят скрипты |
| Файл и папка одновременно | `WP-250.md` + `WP-250/` | неясно, где карточка |
| Несколько папок одного РП | `WP-316-f2/`, `WP-316-f8/` | материалы разбросаны |
| Папка без основного файла | `WP-316/` без `WP-316.md` | карточку не находят |
| Служебные папки в inbox | `.venv/`, `node_modules/` | раздувают репозиторий |

## Шаблон карточки РП

Карточка нужна агенту, чтобы быстро понять: о чём РП, что создаётся, для кого, какой статус, какие фазы открыты, что пришло во входящие, сколько времени ушло. `scripts/create-wp.sh` создаёт карточку уже по шаблону.

**Шапка (frontmatter), по блокам:**

| Блок | Поля |
|---|---|
| Паспорт | `wp`, `title`, `status`, `created`, `last_session`, `priority`, `budget`, `budget_spent`, `deadline` |
| Что создаётся и для кого | `artifact` (результат с критерием готовности), `artifact_kind`, `artifact_home` (где будет лежать результат), `audience` (для кого) |
| Связи с другими РП | `related`, `derived_from` |
| Ставка и проверка | `hypothesis`, `verification_class` |
| Фазы | `phases` |
| Входящие, архив, чтение | `inbox`, `archive`, `agent_scope`, `activation` |

- `budget_spent` — израсходованное время в часах (`6.5h`); агент прибавляет время сессии при её закрытии.
- `artifact_kind` — вид результата, значение из перечня в блоке ниже.
- `inbox: INBOX.md`, `archive: WP-N-archive.md` — адреса соседних файлов папки.

**Почтовый ящик обязателен у каждого РП:** рядом с карточкой лежит `inbox/WP-N/INBOX.md`, он создаётся вместе с карточкой; записи в него добавляет `scripts/wp-inbox.sh`. Пустой ящик допустим, отсутствующий — нет.

**Тело карточки, порядок разделов:** `# WP-N: Название` → «Суть в трёх строках» (что это, что создаётся, для кого) → «Проблема» → «Артефакт» → «Связки с РП» → «Фазы реализации» → «Входящие» → «Что узнали» → «Осталось».

Поля шаблона проверяются отдельно от четырёх обязательных и только отчётом: незаполненное поле шаблона не делает карточку «не прошедшей». Перечень полей и значений проверка читает из блока ниже:

<!-- card-template:begin -->
```yaml
# template fields a card should fill (the four required fields are checked separately)
fields: [artifact_kind, artifact_home, inbox, budget_spent]
enums:
  artifact_kind: [code, document, course, message, config, decision]
```
<!-- card-template:end -->

## Жизненный цикл карточки

Карточка РП в `inbox/` — рабочий документ на время работы. После закрытия РП она переезжает в архив.

### Перечень статусов РП (закрытый список)

Поле `status:` карточки принимает только значения из блока. Хвостовой комментарий (`status: in_progress  # заметка`) частью значения не считается. Новый статус вводится правкой этого блока, не карточкой.

<!-- wp-status-list:begin -->
```yaml
groups:
  # active: work is going on
  active: [in_progress, active]
  # waiting: the WP is open, work waits for a queue, the pilot or an external condition
  waiting: [pending, blocked, awaiting-batch, pending-pilot-decision]
  # closing: the WP is closed, the card waits for archiving
  closing: [done, closed, completed, resolved-externally]
  # archived: after git mv into archive/wp-contexts/
  archived: [archived]
```
<!-- wp-status-list:end -->

### Перечень статусов фаз (закрытый список)

Запись фазы в блоке `phases:` шапки (`Ф12: in_progress` или `- id: Ф12` + `status: in_progress`) принимает только слова из блока. Подробность хода («ждёт решения», «передана в РП-12») пишется в тексте раздела фазы, а не в статусе. Слово вне блока проверка называет отдельной строкой отчёта.

<!-- phase-status-list:begin -->
```yaml
groups:
  # open: work waits or is going on
  open: [pending, in_progress, blocked, implemented, implemented-partial]
  # parked: deliberately postponed, not archived
  parked: [deferred, defer]
  # closed: may be archived
  closed: [done, closed, archived, completed, merged, superseded, cancelled]
# closed with a pointer to where the work went: moved-to-<WP>, e.g. moved-to-wp-530
closed_prefixes: [moved-to-]
```
<!-- phase-status-list:end -->

| Слово | Что значит |
|---|---|
| `pending` | в очереди, работа ещё не начата |
| `in_progress` | работа идёт |
| `blocked` | ждёт конкретного блокера |
| `implemented` | сделано, ждёт приёмки |
| `implemented-partial` | сделано частично, остальное ждёт приёмки |
| `deferred` (`defer` — то же) | отложено осознанно; условие возврата — в тексте раздела |
| `done`, `completed`, `closed` | выполнено |
| `merged` | слита в другую фазу или РП |
| `superseded` | заменена другой фазой (номер — в тексте раздела) |
| `cancelled` | отменена, работа не нужна |
| `archived` | раздел перенесён в архив карточки |
| `moved-to-<РП>` | работа передана в другой РП (`moved-to-wp-530`) |

### Архивация

При закрытии РП (`status: done | closed | completed`) агент на ближайшем закрытии сессии:

```bash
git mv inbox/WP-N archive/wp-contexts/WP-N
# then in the card: status: archived, archived_at: YYYY-MM-DD
```

- Архив плоский: `archive/wp-contexts/WP-N/`, без группировки по месяцам.
- Перенос только через `git mv`, чтобы сохранилась история.
- РП с выполненной основной частью и отложенными фазами архивируется сразу, а хвост уходит в новый РП с `derived_from: WP-N`.

## Проверка

`scripts/check-wp-card-schema.py` (в копии шаблона IWE) проверяет только основные файлы `inbox/WP-N/WP-N.md` и плоские `inbox/WP-N*.md`. Режим один — отчёт: проверка ничего не блокирует, код возврата всегда 0.

```bash
python3 <шаблон IWE>/scripts/check-wp-card-schema.py --repo <репозиторий стратегии> --all
python3 <шаблон IWE>/scripts/check-wp-card-schema.py --repo <репозиторий стратегии> --staged
```

Выключить: `IWE_CARD_SCHEMA_CHECK=off`.

**Чек-лист агента** перед созданием или правкой РП:
- [ ] есть папка `inbox/WP-{N}/` и в ней `WP-{N}.md` с шапкой;
- [ ] рядом лежит почтовый ящик `INBOX.md`;
- [ ] нет плоского `inbox/WP-{N}*.md` рядом с папкой;
- [ ] статус РП и слова статусов фаз — из перечней выше.
