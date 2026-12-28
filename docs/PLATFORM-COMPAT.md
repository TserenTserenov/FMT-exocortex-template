# Platform Compatibility Checklist

> Шаблон должен работать на macOS и Linux. Перед коммитом проверяй этот чеклист.

## Windows

| Способ запуска | Статус | Комментарий |
|---|---|---|
| WSL2 | Полная поддержка | Это Linux — тот же путь, что и обычный Linux-чеклист ниже |
| Git Bash | Best-effort, без гарантий | Гибридная среда: `bash`/GNU-утилиты из MSYS, но `python3` обычно резолвится в нативный Windows-интерпретатор, не понимающий MSYS-пути (например, `/c/Users/.../IWE`) — известное ограничение (issue #799), чинить точечно не будем |
| Нативный Windows (cmd/PowerShell без Git Bash) | Не поддерживается | Скрипты — bash, альтернативы нет |

**Расписание ролей в Git Bash (issue #1917).** Установщики ролей знают только launchd и systemd/cron, поэтому в Git Bash расписание не ставится: утренний план, подготовка к стратсессии и разбор недели сами не запускаются. Установка печатает об этом предупреждение и две команды Планировщика заданий; получить их ещё раз: `bash <папка шаблона>/scripts/windows-role-schedule.sh --workspace <папка IWE>`. В WSL2 расписание ставится как на Linux.

**Коммиты в Git Bash (issue #1281).** Хук `session-open-gate.sh` требует открытую сессию с номером РП, а в Git Bash её открыть нельзя, поэтому `git commit` и `git push` блокируются. Человек может временно снять проверку ключом `session_open_gate_skip_until: ГГГГ-ММ-ДД` в `params.yaml` (не дальше 30 дней вперёд; формат и правила — в `params.yaml.example`). На Linux, macOS и WSL2 ключ не действует. Каждый пропущенный коммит печатает предупреждение и пишет строку в `.iwe-runtime/session-open-gate-skip.log`. Остаточные риски, принятые осознанно: (1) агент с правом записи в `params.yaml` может сам поставить или продлить ключ; (2) запись `OSTYPE` в блоке `env` файла `.claude/settings.local.json` может выставить `msys` или `cygwin` для сессий агента в этом каталоге, и тогда ключ подействует и на Linux/macOS. От намеренного злоупотребления агентом с правом записи защиты нет: основной контроль этого класса риска — видимость (предупреждение при каждом пропуске и журнал). Формат, календарная дата и срок не дальше 30 дней в коде проверяются; «ключ ставит человек» — правило, а не техническое ограничение. Журнал пишется по возможности: его отсутствие не доказывает, что пропусков не было. В каждой строке журнала рядом с `ostype=` стоит `uname_s=` — вывод `uname -s` из системного PATH по умолчанию (`command -p`), который не зависит ни от `OSTYPE`, ни от пользовательского `PATH`; в Git for Windows он начинается с `MINGW64_NT`, `MINGW32_NT` или `MSYS_NT`, в Cygwin с `CYGWIN_NT` (сравнивается семейство платформы, не строка). `ostype=msys` или `ostype=cygwin` при `uname_s=Linux` или `uname_s=Darwin` — признак подмены.

Сверка раз в неделю, пока ключ используется: нет ли в `params.yaml` ключа, который вы не ставили; нет ли в журнале записей за дни, когда вы не работали в Git Bash, или записей с расхождением `ostype=`/`uname_s=`; нет ли `OSTYPE` в блоке `env` файла `.claude/settings.local.json`. При аномалии: удалить ключ из `params.yaml`, убрать `OSTYPE` из `env`, сообщить владельцу установки.

Постоянное решение (блокировка, работающая в Git Bash) не сделано. Рекомендуемое условие его запуска: два и более разных агента или пять и более пропусков за 7 дней (числа можно поменять).

**Сессии без РП — только чтение (WP-7 Ф274, решение пилота 29.10.2026).** Сессия агента, не открытая на РП, может читать, исследовать и делать обратимые локальные проверки; `git commit` и `git push` хук `session-open-gate.sh` пропускает только при открытой сессии на РП (`session-guard.sh open --wp WP-N`), при протоколе из закрытого списка (`day-open`, `day-close`, `week-close`, `month-close`, `update-delivery`) или, только у не-Claude агентов, при плановом запуске. Отдельного режима «только чтение» нет: им и является сессия без привязки к РП. Зонтичный РП техдолга — только для работы, которая и есть техдолг; хук этого не проверяет, это договорённость. Правило одинаково для Claude и для других агентов (Kimi и прочие, у которых хук ищет любой открытый семафор агента): прежний пропуск таких агентов без открытой сессии снят. Своим считается семафор, в котором ровно одна строка `agent:` и она равна имени агента: имя-префикс (`kimi` и `kimi-peer`) чужие семафоры не находит. Имя агента (`IWE_AGENT`) вне набора `A-Z a-z 0-9 . _ -` блокирует коммит, иначе символы шаблона поиска нашли бы семафоры чужих агентов. Имена `claude` и `claude-code` — один агент, как в охраннике сессий: `IWE_AGENT=claude` считается `claude-code`, а семафор `claude-<id>.open` со строкой `agent: claude` засчитывается беседе Claude (WP-7 Ф275). Claude без пригодного идентификатора сессии (`session_id` в запросе хука пуст или содержит символы вне `A-Za-z0-9._-`, а при пустом нет и `CLAUDE_CODE_SESSION_ID`) коммитить не может: это сбой окружения, раньше такой коммит пропускался; пропуск Git Bash по ключу действует и здесь. Цена в Git Bash без ключа пропуска: сессию на РП там открыть нельзя, поэтому коммит делается из WSL2 или другой среды. Плановые запуски не-Claude агентов без РП (`housekeeping: sched-<id>`, очередь Kimi; для Claude такая причина не привязка) пропускаются при полном совпадении причины с `sched-[A-Za-z0-9._-]+`, без обрезки пробелов и с учётом регистра; каждый такой пропуск пишет строку в `.iwe-runtime/session-open-gate-sched.log`. Это осознанно оставленная лазейка, которую агент может подтвердить сам: хук не отличает настоящий идентификатор очереди от придуманного (`sched-research`). Использование `sched-` вне планового запуска — нарушение политики; контроль — журнал и недельная сверка (записи с причиной, которой нет в очереди планировщика, — повод разобраться). Второй остаточный риск: для не-Claude агентов хук не отличает живую сессию от брошенной, поэтому семафор на РП или плановый запуск, оставшийся после сбоя, держит коммиты открытыми, пока охранник сессий его не уберёт.

Известная проблема: `update.sh` падает в Git Bash на шаге, где `python3` получает MSYS-путь (issue #799). Обход: используй WSL2 для запуска `update.sh` и других скриптов шаблона, даже если редактируешь файлы через Git Bash/VS Code на Windows.

## Запрещённые конструкции (без обёртки)

| Конструкция | Проблема | Замена |
|-------------|----------|--------|
| `sed -i '' ...` | GNU sed не принимает `''` | `sed_inplace` (определена в setup.sh, update.sh) |
| `date -v-Nd` | BSD-only (macOS) | `portable_date_offset N` (определена в скриптах ролей) |
| `osascript` | macOS-only | `osascript \|\| notify-send \|\| true` |
| `launchctl` | macOS-only | Оборачивать в `command -v launchctl` guard |
| `readlink -f` | BSD readlink не поддерживает `-f` | `cd "$(dirname "$0")" && pwd` |
| `grep -P` | GNU-only (Perl regex) | `grep -E` (Extended regex) |
| `stat -c` / `stat -f` | GNU vs BSD | Избегать; использовать `wc`, `ls -l`, `find` |
| `mktemp -d -t` | Разное поведение | `mktemp -d` (без шаблона) |
| `timeout N cmd` | GNU coreutils/Homebrew-only — `command not found` на стоковой macOS без Homebrew (issue #1108) | `iwe_timeout` (`lib/common.sh`) — делегирует реальному `timeout`, иначе perl-полифил |
| `md5sum` | GNU-only, без macOS-замены (issue #1108) | `iwe_md5` (`lib/common.sh`) — делегирует `md5sum`, иначе BSD `md5` |
| `sha256sum` | GNU-only; есть в `/sbin` только на macOS 26+, на более старых версиях отсутствует (issue #1108) | `iwe_sha256` (`lib/common.sh`) — делегирует `sha256sum`, иначе `shasum -a 256` |
| `flock -n/-x/-s ...` | util-linux/Homebrew-only, отсутствует на стоковой macOS — голый вызов падает `command not found`, что код ошибочно принимал за «лок уже занят» (issue #1108) | `command -v flock` guard + mkdir-fallback lock (образец: `scripts/ledger-append.sh`, `scripts/wp-pool-cascade.sh`) |
| `${var,,}` / `${var^^}` | bash 4+ (lowercase/uppercase expansion) — `bad substitution` на bash 3.2, дефолтный `/bin/bash` стоковой macOS (issue #1108) | `$(printf '%s' "$var" \| tr '[:upper:]' '[:lower:]')` |

## Обёртки (copy-paste в начало скрипта)

### sed_inplace

```bash
if sed --version >/dev/null 2>&1; then
    sed_inplace() { sed -i "$@"; }
else
    sed_inplace() { sed -i '' "$@"; }
fi
```

### portable_date_offset

```bash
# portable_date_offset <days_back> [format]
portable_date_offset() {
    local days="$1"
    local fmt="${2:-%Y-%m-%d}"
    date -v-${days}d +"$fmt" 2>/dev/null || date -d "$days days ago" +"$fmt" 2>/dev/null
}
```

### notify (desktop)

```bash
notify() {
    local title="$1" message="$2"
    printf 'display notification "%s" with title "%s"' "$message" "$title" | osascript 2>/dev/null \
        || notify-send "$title" "$message" 2>/dev/null \
        || true
}
```

### portable_lowercase (замена `${var,,}`)

```bash
# не copy-paste функция — однострочная замена на месте использования
lower=$(printf '%s' "$var" | tr '[:upper:]' '[:lower:]')
```

### timeout / md5 / sha256 — через lib/common.sh, не copy-paste

В отличие от обёрток выше (локальные, без внешних зависимостей), эти три
достаточно сложны (perl-полифил `timeout`, GNU/BSD-ветвление) и уже
централизованы в `scripts/lib/common.sh` — не дублировать inline:

```bash
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
iwe_timeout 30 some_cmd   # вместо bare `timeout 30 some_cmd`
iwe_sha256 < "$FILE"      # вместо bare `sha256sum`
echo -n "$x" | iwe_md5    # вместо bare `md5sum`
```

Путь к `lib/common.sh` относительно вызывающего скрипта (`scripts/*.sh` →
`lib/common.sh`; вне `scripts/` — see `.claude/lib/capture_writer.sh` для
примера относительного пути из другой директории).

### flock — guard + mkdir-fallback, не copy-paste

`flock(1)` отсутствует на стоковой macOS, а голый `command not found` легко
принять за «лок уже занят» (issue #1108). Готового `iwe_*`-хелпера нет — лок
завязан на конкретный `$LOCK_FILE` и семантику блокирующего/неблокирующего
ожидания вызывающего скрипта, поэтому шаблон не параметризован в
`lib/common.sh`. Эталонные реализации (копировать и адаптировать, не
изобретать заново): `scripts/ledger-append.sh` (блокирующий `-w 10`, с
reclaim мёртвых локов по PID+hostname) и `scripts/wp-pool-cascade.sh`
(неблокирующий `-n`, та же reclaim-логика, без retry-цикла).

## Архитектурные ограничения

- **launchd / .plist** — macOS-only. На Linux нужен cron или systemd timer. Setup.sh пропускает шаг 5 на Linux.
- **~/Library/LaunchAgents** — macOS path. Install-скрипты ролей пока macOS-only.
- **/opt/homebrew/bin** — Apple Silicon macOS. В plist PATH — подставляется шаблоном, но не универсален.
- **Предотвращение сна** — скрипты определяют ОС автоматически: `caffeinate -diu` (macOS) / `systemd-inhibit` (Linux). На macOS **не используется** флаг `-s` — он игнорируется когда Optimized Battery Charging переключает профиль питания на батарею.
- **Пробуждение ноутбука** — macOS: `pmset repeat wakeorpoweron`, Linux: `rtcwake` / systemd timer `WakeSystem=true`, Windows: Task Scheduler. Для macOS-ноутбуков рекомендуется `pmset -b sleep 0` (запрет idle sleep на батарейном профиле).
- **`scripts/kimi-whisper-safe.sh`** — опциональные зависимости `ffmpeg` + `openai-whisper` (Python-пакет), не входят в базовую установку шаблона. Скрипт сам проверяет `ffprobe`/`whisper` в PATH и завершается с понятной ошибкой, если их нет — устанавливать по необходимости.

## Как проверить

```bash
# Найти все потенциальные проблемы:
grep -rn "sed -i ''" --include="*.sh" .
grep -rn "date -v" --include="*.sh" .
grep -rn "osascript" --include="*.sh" .
grep -rn "launchctl" --include="*.sh" .
grep -rn "readlink -f" --include="*.sh" .
grep -rn "grep -P" --include="*.sh" .
grep -rn "\btimeout [\"\$0-9]" --include="*.sh" .
grep -rn "\bsha256sum\b\|\bmd5sum\b" --include="*.sh" .
grep -rnE '\bflock -[a-zA-Z]' --include="*.sh" .
grep -rnE '\$\{[A-Za-z_][A-Za-z0-9_]*(,,?|\^\^?)\}' --include="*.sh" .
```

Либо напрямую: `bash scripts/check-platform-compat.sh` — тот же чеклист как CI-гейт (`check_guarded`/`check_forbidden` по каждой строке таблицы выше), а не только список для ручной проверки.

---

*Последнее обновление: 2026-10-05 (issue #1108: timeout/md5sum/sha256sum/flock/bash4-isms)*
