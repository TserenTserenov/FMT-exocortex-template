# Поддержка skills в FMT

## Добавление нового skill

1. Создать директорию `.claude/skills/<name>/`
2. Написать `SKILL.md` с frontmatter:
   ```yaml
   ---
   name: <name>
   description: "..."
   version: 1.0.0
   layer: L1 | L2 | L3
   status: active | experimental | deprecated
   triggers:
     slash: [/<name>]
     phrases: ["..."]
   ---
   ```
3. Добавить skill в `docs/skills-catalog.md`
4. Запустить `python3 scripts/iwe-catalog-list.py` для проверки

## Изменение вопросов диагностики

Навык `/diagnose` не хранит вопросов: опрос ведёт платформа (инструмент `diagnostic_step`). Тексты вопросов и ответов меняются в паке «Личное развитие», файл `PD.FORM.089-survey.yaml`; сервис учебного контекста собирает из него снимок. Копию вопросов в навык не добавлять.

## Удаление skill

1. Пометить `status: deprecated` в SKILL.md
2. Указать `sunset: "FMT vX.Y"` или `sunset_condition: "..."`
3. Добавить запись в CHANGELOG
4. Удалить файлы в следующем major релизе
