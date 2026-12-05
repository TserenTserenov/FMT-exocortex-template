---
title: Подключение Kimi к IWE
scope: FMT-exocortex-template
status: active
updated: 2026-06-17
---

# Подключение Kimi к IWE

> Для кого: пилот, который форкнул шаблон `FMT-exocortex-template` и хочет работать с IWE через Kimi Code.
> Время: ~15 минут.
> Source-of-truth: `AGENTS.md`, `.claude/skills/kimi-peer-writer/SKILL.md`, `.claude/skills/peer-conversation/SKILL.md`.

## Что получится

- Kimi Code при открытии репо будет читать `AGENTS.md` и применять правила IWE.
- Kimi увидит IWE-скиллы (`/kimi-peer-writer`, `/peer-conversation` и другие).
- Сможете запускать peer-сессии, где Kimi — писатель или напарник.

## Предварительные требования

- VS Code.
- Установленное расширение **Kimi Code** (Moonshot AI).
- Форкнутый и склонированный шаблон `FMT-exocortex-template`.
- Установленный **Claude Code CLI** (`claude`) — он нужен для peer-сессий, когда Kimi вызывает Claude.

Проверьте, что `claude` доступен:

```bash
which claude
```

Если команда ничего не вернула — установите Claude Code CLI до начала peer-сессий.

## Как Kimi узнаёт правила IWE

Файл `AGENTS.md` в корне репо читается Kimi Code автоматически при открытии репозитория в VS Code. В нём собраны:

- WP Gate — ритуал открытия каждой задачи.
- Правила git-стейджинга.
- Стиль ответов пилоту.
- Правила коммитов с участием Kimi.
- Координация через MCP Gateway.

Кастомизации именно для Kimi выносятся в `extensions/` или `AGENTS-agent-blocks.md`.

## Настройка скиллов IWE

По умолчанию Kimi Code ищет скиллы в стандартных путях (`~/.kimi/skills/`, `<git-root>/.kimi/skills/`). IWE-скиллы лежат в `.claude/skills/` вашего репо, поэтому их нужно подключить вручную.

Откройте файл `~/.kimi/config.toml` и добавьте путь к `.claude/skills` вашего репо в массив `extra_skill_dirs`:

```toml
merge_all_available_skills = true
extra_skill_dirs = [
  "/путь/к/FMT-exocortex-template/.claude/skills",
  # другие пути, если они уже были
]
```

Важно:

- `~/.kimi/config.toml` — персональный файл на вашей машине, он **не коммитится** в репо.
- Если `extra_skill_dirs` уже содержит пути (например, к `.kimi/skills` вашего governance-репо) — **добавьте** новый путь в массив, не заменяйте существующие.
- В массиве должен быть путь к `.claude/skills` **вашего репо**, а не к `.kimi/skills`. Это разные директории.
- Если путь содержит пробелы или спецсимволы, заключите его в кавычки.
- После сохранения перезапустите окно Kimi Code или обновите список скиллов.

## Проверка подключения (smoke-тест)

Выполните три проверки:

1. **Claude CLI доступен**:

   ```bash
   which claude
   ```

2. **Файлы IWE-скиллов на месте**:

   ```bash
   ls /путь/к/FMT-exocortex-template/.claude/skills/kimi-peer-writer/SKILL.md
   ls /путь/к/FMT-exocortex-template/.claude/skills/peer-conversation/SKILL.md
   ```

3. **Скилл откликается в Kimi Code**:

   В чате Kimi введите:

   ```
   /kimi-peer-writer --list
   ```

   Если скилл подключён, вы увидите журнал peer-сессий из `sessions/00-index.md`.

Если `/kimi-peer-writer --list` не сработал, проверьте, что в `extra_skill_dirs` указан именно путь к `.claude/skills`, и что `merge_all_available_skills = true`.

## Режимы работы

### Kimi = писатель, Claude = напарник

Скилл: `/kimi-peer-writer` (`.claude/skills/kimi-peer-writer/SKILL.md`).

Триггеры:

- «начни peer-сессию»
- «вместе с Клодом»
- «с Клодом»
- «привлеки Клода»
- slash `/peer-writer`

Kimi инициирует сессию, пишет начальную позицию, вызывает Claude через `scripts/claude-peer-adapter.sh`, ведёт turn-loop до консенсуса и по решению пилота реализует результат.

### Kimi = напарник, Claude = писатель

Скилл: `/peer-conversation` (`.claude/skills/peer-conversation/SKILL.md`).

Триггеры:

- «начни peer-сессию»
- «peer-сессия»
- slash `/peer-conversation`

Claude инициирует сессию и вызывает Kimi через `scripts/kimi-peer-adapter.sh`.

### Kimi standalone (без Клода)

Kimi работает один, без напарника — для headless-задач по расписанию (`kimi-wp-queue.sh`) или ручных standalone-сессий.

- `scripts/session-guard.sh open --wp WP-N --task "..." --agent kimi` — обязательное открытие сессии до правок.
- `scripts/kimi-standalone-preflight.sh` — hard gate: проверяет, что сессия открыта и не устарела (порог `IWE_SESSION_STALE_THRESHOLD`, по умолчанию 30 мин), останавливает работу если нет.
- `scripts/kimi-auto-heartbeat.sh --interval 120` — фоновый heartbeat сразу после открытия сессии, чтобы `kimi-session-watchdog.sh` не считал сессию зависшей.
- `scripts/kimi-whisper-safe.sh` — безопасная обёртка транскрипции аудио (см. `docs/PLATFORM-COMPAT.md`, опциональные зависимости `ffmpeg`/`openai-whisper`).

## Защитные проверки

Kimi читает свои проверки только из вашего личного файла настроек, поэтому установка и обновление IWE их не подключают: это делаете вы, одной командой из рабочей папки (нужен Python 3.11 или новее):

```bash
python3 FMT-exocortex-template/setup/install-kimi-guards.py --workspace "$PWD" --dry-run
```

```bash
python3 FMT-exocortex-template/setup/install-kimi-guards.py --workspace "$PWD"
```

Команда добавляет один блок в `~/.kimi/config.toml` (Kimi в терминале) и `~/.kimi-code/config.toml` (расширение VS Code), какие из них есть; прежнюю версию файла сохраняет рядом. `--check` показывает, подключено ли, `--remove` убирает блок. После этого перезапустите Kimi (для расширения перезагрузите окно VS Code) и попросите его: «Выполни `bash .claude/scripts/guard-readiness.sh begin` и сделай, что она напечатает». Ожидаемый итог — `ready`.

**Что проверяется** внутри рабочей папки: необратимые команды, вывод секретов, чтение файлов с секретами, правка платформенных файлов и самих проверок, режим репетиции, коммит и отправка только при открытой сессии.

**Чего эта защита не делает:**
- Проверки обращений к MCP и проверка SQL с личными данными к Kimi не подключены.
- Проверка коммита и отправки смотрит на отметки агента, а не разговора: их пропускает и открытая сессия, и служебная отметка из закрытого списка (открытие и закрытие дня, недели, месяца и другие) из другого разговора Kimi. Свою отметку открытия или закрытия дня Kimi сам не снимает, и пока она висит, коммит и отправка проходят без сессии по рабочему продукту; срок отметки этого не ограничивает. После открытия или закрытия дня снимите её сами: `bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" close --housekeeping day-open --agent kimi` (после закрытия дня — то же с `day-close`). Так отметка называется, если до запуска Kimi задано `export IWE_AGENT=kimi`; без этого она записана за Claude Code, проверку коммита Kimi не открывает, а снимается с `--agent claude-code`.
- Разговор Kimi, начатый вне рабочей папки, не проверяется (кроме команд и файлов, где путь рабочей папки назван прямо).
- Kimi запрещает действие только по явному отказу проверки. Если Kimi сам не запустил проверку или она не уложилась в его предел времени, действие разрешается. Это не граница безопасности.
- Запрет команды оболочки, которая называет файл настроек Kimi (`~/.kimi/config.toml`, `~/.kimi-code/config.toml`), срабатывает только на буквальное написание пути. Другое написание того же файла проходит молча: двойной слеш, `/./`, кавычки внутри пути, `..`, шаблон со знаком `?` или `*`, `"$HOME"/…`, переход `cd` в каталог и чтение по короткому имени. Так командой оболочки можно и прочитать ключи из этого файла, и изменить его: например, убрать блок подключения проверок и тем самым выключить их. Инструменты чтения Kimi (`ReadFile`, `Read`, `Grep`) читают этот файл без отказа даже при буквальном написании пути. Запись файла инструментами записи Kimi отклоняется при любом написании. Не доверяйте этой проверке ни как защите ключей, ни как защите самих проверок.
- Работу расширения VS Code проверьте командой готовности сами: живой проверкой шаблона покрыта только Kimi в терминале.
- Проверки привязаны к пути рабочей папки: переименовали или перенесли её — Kimi молча работает без них, запустите команду подключения заново.
- Новый инструмент записи, который появится в Kimi, проверяться не будет, пока шаблон его не узнает: после обновления Kimi повторите проверку готовности.
- Там, где Claude Code спросил бы подтверждение (например, `git log > файл`), Kimi получает отказ: выполните такую команду сами.
- На Windows не подключается.

## Handoff с Claude

Когда задача передаётся между Kimi и Claude, используйте один из механизмов из `docs/inter-agent-handoff.md`:

- **Git-commits + `Co-Authored-By`** — для задач >30 мин:

  ```bash
  git commit -m "feat: ..." \
    --trailer "Co-Authored-By: Kimi <noreply@moonshot.ai>" \
    --trailer "Co-Authored-By: Claude <noreply@anthropic.com>"
  ```

- **`.handoff.md` файл-мост** — для быстрой итерации 5–15 мин.
- **Branch-based relay** — для сложных задач с несколькими агентами.

## Если что-то не работает

1. Проверьте путь в `extra_skill_dirs` — он должен вести к `.claude/skills` вашего репо.
2. Убедитесь, что `merge_all_available_skills = true`.
3. Перезапустите окно Kimi Code.
4. Проверьте, что `claude` CLI установлен (`which claude`).
5. Посмотрите журнал peer-сессий: `sessions/00-index.md`.

## Связанные документы

- `AGENTS.md` — правила для всех агентов.
- `docs/inter-agent-handoff.md` — передача контекста между агентами.
- `.claude/skills/kimi-peer-writer/SKILL.md` — Kimi как писатель.
- `.claude/skills/peer-conversation/SKILL.md` — Kimi как напарник.
- `docs/skills-catalog.md` и `docs/scripts-catalog.md` — каталоги скиллов и скриптов.
