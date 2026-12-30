---
valid_from: 2026-04-13
originSessionId: 9a0e726a-951e-4408-9e02-94d7eeffbf74

type: reference
horizon: warm
domains: [reference]
status: active
owner: platform
schema_version: 1

name: "navigation"
description: "Операционный файл памяти IWE"
---
# Навигация по репозиториям (Слой 3)

> `{{GOVERNANCE_REPO}}` в путях ниже — имя репозитория управления из `.exocortex.env` (`GOVERNANCE_REPO`); подставьте значение своей установки.

## Ключевые файлы

| Тема | Файл |
|------|------|
| Различения (жёсткие пары) | `memory/hard-distinctions.md` |
| FPF (навигация, принципы) | `memory/fpf-reference.md` |
| Правила по типам репо | `memory/repo-type-rules.md` |
| Чеклисты | `memory/checklists.md` |
| Правила запроса на слияние (pull request) | `memory/change-request-rules.md` |
| Создатель карты заинтересованных лиц — поручение помощнику и форма результата | [Карта заинтересованных лиц](reference/stakeholder-map.md) |
| Список проектов — поручение помощнику и форма списка | [Список проектов](reference/projects-list.md) |
| SOTA-практики (18 шт.) | `memory/sota-reference.md` |
| Протокол Open (WP Gate, Ритуал) | `memory/protocol-open.md` |
| Протокол Close (маршрутизация, Quick Close) | `memory/protocol-close.md` |
| Day Close (полный алгоритм) | `.claude/skills/day-close/SKILL.md` |
| Week Close (полный алгоритм) | `.claude/skills/week-close/SKILL.md` |
| Шаблоны DayPlan/WeekPlan | `memory/templates-dayplan.md` |
| Нулевые принципы + иерархия | `ZP/README.md` |
| Кодирование сущностей | `SPF/spec/SPF.SPEC.001-entity-coding.md` |
| Масштабируемость Pack | `SPF/spec/SPF.SPEC.003-pack-scalability.md` |

## Репозитории

| Репо | Путь |
|------|------|
<!-- Добавьте свои DS-репо. Пример: -->
<!-- | Мой бот (READ-ONLY) | `your-org/your-bot/` | -->
<!-- | Монорепо ИИ-систем | `your-org/ai-systems/` | -->
| Шаблонизатор | `FMT-exocortex-template/setup.sh` |
| Личная онтология | `{{GOVERNANCE_REPO}}/ontology.md` |
| Программа обучения | `DS-principles-curriculum/` |
| Сессии агентов (если заведён) | `MC-sessions/` |
| Личные данные: персона, дело жизни, мастерство (если заведён; нет — `/repo-new`, первая запись) | `PD-persona/` |
| Личные данные: питание, измерения, здоровье (если заведён; нет — `/repo-new`, первая запись) | `PD-metrics/` |

## Pack-репо

| Pack | Путь |
|------|------|
| PACK-personal | Личностное развитие |
| PACK-verification | Верификация и приёмка (трансдоменный) |
| PACK-autonomous-agents | Автономные агенты (BC, различения, методы) |

## Ключевые документы (Pack DP)

| Документ | Код |
|----------|-----|
| Тиры обслуживания | DP.ARCH.002 |
| Каталог ролей (Role-Centric) | DP.ROLE.001 § 3.2 |
| Role-Centric Architecture | DP.D.033 |
| Реестр исполнителей | DP.ROLE.001 § 3.1 |
| Runbook ошибок бота | DP.RUNBOOK.001 |

## MCP

| MCP | Путь |
|-----|------|
<!-- | Activity Hub | `your-org/activity-hub/` | -->
| Автономные агенты (код) | `DS-autonomous-agents/` |
| Данные агентов (workspace) | `DS-agent-workspace/` |

## Стратегия

| Файл | Путь |
|------|------|
| Стратегия | `{{GOVERNANCE_REPO}}/docs/Strategy.md` |
| Реестр всех РП (WP-1…WP-85+) | `{{GOVERNANCE_REPO}}/docs/WP-REGISTRY.md` |
| WeekPlan | `{{GOVERNANCE_REPO}}/current/` |
| Личная карта маршрутизации (ключевые места, что куда класть, свои источники, области) | `{{GOVERNANCE_REPO}}/docs/Routing-Map.md` |
| Отложенное с условием возврата | `{{GOVERNANCE_REPO}}/docs/Backlog.md` |

## GitHub-организации (НЕ путать!)

| Org | Какие репо | Примеры |
|-----|-----------|---------|
| `ailev` | FPF | `ailev/FPF` |

> **Правило:** При генерации GitHub-ссылки → проверь org по этой таблице. НЕ подставляй `aisystant` по умолчанию.

## WP Context Files

> Все context files: `{{GOVERNANCE_REPO}}/inbox/WP-{N}/WP-{N}.md` (всегда папка — WP-434)
> Архив: `{{GOVERNANCE_REPO}}/archive/wp-contexts/`
