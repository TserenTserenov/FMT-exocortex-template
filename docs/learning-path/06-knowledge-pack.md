# 6. Знания: Pack и экстракция

> Путь изучения IWE, глава 6 из 11. [Оглавление](../LEARNING-PATH.md)

## 6.1. Что такое Pack

Pack — формализованный паспорт предметной области. **Единственный source-of-truth** для доменного знания.

**Содержит:**
- Bounded Context (границы области)
- Различения (что нельзя путать)
- Онтология (сущности и связи)
- Роли (кто действует)
- Методы (как действовать)
- Рабочие продукты (результаты методов)
- Failure Modes (типичные ошибки)
- SOTA-аннотации (актуальность знания)

**Живой пример:** [PACK-digital-platform](https://github.com/TserenTserenov/PACK-digital-platform) (40+ сущностей)

## 6.2. Создание Pack (11 стадий SPF)

SPF определяет процесс создания Pack:

| # | Стадия | Суть |
|---|--------|------|
| 01 | Выбор домена | Определить и ограничить область |
| 02 | Bounded Context | Установить семантические границы |
| 03 | Работа с различениями | Какие пары нельзя путать |
| 04 | Идентификация сущностей | Роли, объекты, ограничения |
| 05 | Приём информации | Ввод материалов для анализа |
| 06 | Анализ и формализация | Формализация через различения |
| 07 | Извлечение методов и РП | Методы → рабочие продукты |
| 08 | Извлечение failure modes | Типичные ошибки интерпретации |
| 09 | SOTA-аннотации | current / hypothesis / deprecated |
| 10 | Обслуживание карты | Граф связей между сущностями |
| 11 | Цикл ревью и эволюции | Протокол непрерывного обновления |

**Быстрый старт:** `/pack-new` — скилл проведёт через выбор домена, имя Pack, создаст scaffold и покажет дорожную карту Ф1-Ф6.

**Где изучить:**
- [SPF/process/](https://github.com/TserenTserenov/SPF/tree/main/process) — все 11 стадий
- [SPF/pack-template/](https://github.com/TserenTserenov/SPF/tree/main/pack-template) — шаблон структуры
- [docs/PACK-CREATION.md](../PACK-CREATION.md) — практический гайд для новичков

## 6.3. Структура Pack

```
PACK-{область}/
├── 00-pack-manifest.md           # Заголовок: имя, версия, BC
├── 01-domain-contract/
│   ├── 01A-bounded-context.md    # Семантическая рамка
│   ├── 01B-distinctions.md       # Ключевые различения
│   └── 01C-ontology.md           # Сущности и связи
├── 02-domain-entities/
│   ├── 02A-roles.md              # Роли в области
│   ├── 02B-objects-of-attention.md
│   ├── 02C-methods-index.md      # Индекс методов
│   └── 02D-tools-index.md        # Индекс инструментов
├── 03-methods/                    # Карточки методов
├── 04-work-products/              # Карточки рабочих продуктов
├── 05-failure-modes/              # Типичные ошибки
├── 06-sota/                       # SOTA-аннотации
└── 07-map/                        # Навигационная карта
```

## 6.4. Экстрактор знаний (R2)

**Роль:** Трансформирует информацию в формализованные сущности Pack.

**Пайплайн:** `классифицировать → маршрутизировать → формализовать → валидировать`

| Сценарий | Триггер | Когда ты видишь результат |
|----------|---------|--------------------------|
| Session-Close | Протокол Close | При закрытии сессии Claude предложит новые Pack-сущности |
| On-Demand | Твоя команда | Немедленно в Claude Code |
| Bulk-Extraction | Обработка документов | После анализа — Extraction Report |
| Inbox-Check | Расписание | В DayPlan (если есть новое) |

**Ключевое правило:** Экстрактор всегда **предлагает** — никогда не пишет без одобрения.

**Как это работает для тебя:**
1. Работаешь в Claude Code → по ходу сессии появляются captures
2. При Close → Claude активирует роль Экстрактора (R2) и показывает Extraction Report
3. Ты одобряешь → сущности записываются в Pack

**Inbox-Check работает без тебя** — headless-запуск по расписанию (каждые 3 часа) не может использовать твой интерактивный вход в Claude Code, ему нужен отдельный долгоживущий токен подписки. Подключается один раз: `cd ~/IWE/FMT-exocortex-template && bash roles/extractor/scripts/connect.sh` (после `roles/extractor/install.sh`, см. [roles/extractor/README.md](../../roles/extractor/README.md)). Session-Close, On-Demand и Bulk-Extraction работают в твоей уже открытой сессии — подключения не требуют.

**Где изучить:**
- Протокол Close (§ 5.1) — когда активируется Экстрактор
- [DP.ROLE.001](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/02-domain-entities/DP.ROLE.001-platform-roles.md) R2 — полное описание роли

## 6.5. MCP-серверы знаний

Claude Code подключается к Gateway MCP-серверу платформы (через https://claude.ai/settings/connectors). Gateway `iwe-knowledge` (`mcp.aisystant.com/mcp`) агрегирует все бэкенды — одна точка подключения для всех знаниевых инструментов.

### knowledge — поиск по базе знаний

Hybrid search (vector + keyword) по всем Pack-репозиториям и документации. ~5400 документов.

| Инструмент | Что делает | Пример |
|------------|-----------|--------|
| `knowledge_search` | Семантический + keyword поиск | `knowledge_search("тиры обслуживания", source_type="pack")` → DP.ARCH.002 |
| `knowledge_get_document` | Конкретный документ по имени | `knowledge_get_document("DP.ROLE.001-platform-roles.md")` |
| `knowledge_list_sources` | Список всех источников | Показывает количество документов по категориям |

**Типы источников:** `pack` (доменные знания), `guides` (руководства), `ds` (процессы).

> Поиск по руководствам: `knowledge_search("запрос", source_type="guides")`. Отдельный guides-сервер не нужен — Gateway объединяет все источники.

### digital-twin — цифровой двойник участника

Метамодель данных участника: цели, самооценка, контекст, прогресс.

| Инструмент | Что делает | Пример |
|------------|-----------|--------|
| `dt_describe_by_path` | Структура метамодели | `dt_describe_by_path("/")` → 4 категории IND.1-4 |
| `dt_read_digital_twin` | Чтение данных | `dt_read_digital_twin("1_declarative/1_2_goals")` → цели участника |
| `dt_write_digital_twin` | Запись в IND.1 | `dt_write_digital_twin("1_declarative/...", data)` |

> **IND.1 (Declarative)** — единственная записываемая категория. IND.2 (Collected), IND.3 (Derived), IND.4 (Generated) — только чтение.

### Когда какой инструмент использовать

| Ситуация | Инструмент Gateway |
|----------|---------------|
| Доменный вопрос, паттерн, архитектура | `knowledge_search(query, source_type="pack")` |
| Конкретный документ по коду (DP.ROLE.001) | `knowledge_get_document("filename")` |
| Обучение, методология, руководства | `knowledge_search(query, source_type="guides")` |
| Цели участника, самооценка | `dt_read_digital_twin("path")` |
| Перед записью в Pack — проверка дубликатов | `knowledge_search` + `knowledge_get_document` |

## 6.6. Онтология: граф знаний

Онтология — граф понятий и связей. Каждый уровень имеет свою:

| Уровень | Где | Что |
|---------|-----|-----|
| SPF-level | `SPF/ontology.md` | Универсальные понятия фреймворка |
| Pack-level | `PACK-{}/01-domain-contract/01C-ontology.md` | Сущности конкретного Pack |
| Экосистемная | `DS-ecosystem-development/ontology.md` (локальный репо) | 31 понятие: платформа + экосистема |
| Личная | `DS-strategy/ontology.md` | Личное развитие + кросс-связи |

**Принцип:** SPF наследует FPF → Pack расширяет SPF → Downstream ссылается на Pack.

**Где изучить:**
- [SPF/ontology.md](https://github.com/TserenTserenov/SPF/blob/main/ontology.md) — SPF-level
- [SPF/docs/conceptual-model.md](https://github.com/TserenTserenov/SPF/blob/main/docs/conceptual-model.md) — концептуальная карта

---

← [5. Повседневная работа](05-daily-work.md) · [Оглавление](../LEARNING-PATH.md) · [7. Роли и ИИ-агенты](07-roles-and-agents.md) →
