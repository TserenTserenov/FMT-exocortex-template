#!/usr/bin/env bash
set +x  # never trace: values and the age key pass through variables below
# routing: utility  deterministic=true
# see DP.SC.159, DP.ROLE.059
#
# iwe-secret.sh - encrypted storage and issuing of secrets by the inventory
# (stage 2 of agent access to secrets, level A).
#
# WP-529 F290 stage 2, DRR WP-616 F24, PACK-digital-platform DP.ARCH.001 9.7.
# Composition approved by the pilot 13.12.2026 (peer session
# 2026-12-13-01-wp529-secrets-stage2-codex).
#
# Each secret is a separate SOPS + age file, so a consumer gets exactly one
# secret. The age key is handed to sops by a command (SOPS_AGE_KEY_CMD,
# sops >= 3.10): from the macOS Keychain, the Linux Secret Service, or - when
# neither exists - a 0600 key file (doctor says so plainly).
#
# Usage:
#   iwe-secret.sh init [--recovery-recipient age1...]   create the key and the store
#   iwe-secret.sh add NAME [--from-fd N]                store a value; typed from the
#                                                        terminal without echo, or read
#                                                        from file descriptor N (one line)
#   iwe-secret.sh add-recipient age1...                  add a recovery recipient to an
#                                                        existing store: every stored file is
#                                                        re-encrypted (sops rotate) for it too
#   iwe-secret.sh recovery-key                          make a recovery key, hand its secret
#                                                        half to a password manager through
#                                                        the clipboard, check what was saved,
#                                                        and only then add it (add-recipient)
#   iwe-secret.sh allow CONSUMER NAME INTERPRETER SCRIPT  allow CONSUMER to get NAME;
#                                                        records the script's sha256
#   iwe-secret.sh run CONSUMER [ARG...]                 run the consumer with its secret
#   iwe-secret.sh list                                  consumers and secret names, no values
#   iwe-secret.sh doctor                                tools, key place, permissions, inventory
#   iwe-secret.sh report [...]                          the stage 1 report (iwe-secret-report.sh)
#
# Recovery key: the easy way is `bash scripts/iwe-secret.sh recovery-key` - it
# copies the secret half to the clipboard, waits while you paste it into the
# Password field of a new password-manager entry, clears the clipboard, waits
# while you copy the saved password back, checks it, and
# adds the key to the store only when the saved value matches; nothing is shown.
# The clipboard is cleared between saving and copying back, so the check sees the
# saved value, not the script's own copy. A clipboard-history app may keep a copy.
# By hand: keep the secret half off this computer (password manager, USB stick)
# and store a single line - AGE-SECRET-KEY-... - not the whole file: a password
# app may reformat a multi-line note. Delete the key file only after checking
#   [ "$(pbpaste | age-keygen -y)" = "$(age-keygen -y KEYFILE)" ] && echo same
# then give the store the public half:
#   bash scripts/iwe-secret.sh add-recipient "$(age-keygen -y KEYFILE)"
# age-keygen 1.4 makes a post-quantum key by default (age1pq1..., 1959 chars).
# Move a value from a file without showing it (the file has a line NAME=value,
# no quotes, no "export"; a quoted value is refused); type each line
# separately - zsh does not take "#" lines as comments:
#   bash scripts/iwe-secret.sh add NAME --from-fd 3 3< <(sed -n 's/^NAME=//p' FILE)
# Interpreter for allow: a stable python3 path such as /usr/bin/python3 or the
# Homebrew link in its bin folder - not one from a virtual environment, conda,
# pyenv or a versioned Homebrew Cellar folder: when it is deleted or upgraded,
# run refuses until allow is done again.
# WakaTime: a key that WakaTime accepts only as an editor plugin key (HTTP 403
# on summaries) gives today only. If scripts/wakatime-day-total.py run directly
# counts past days because WAKATIME_OAUTH_TOKEN is set, store that token under
# its own name and allow the consumer with WAKATIME_OAUTH_TOKEN; otherwise store
# as WAKATIME_API_KEY the key from the file the direct run reads.
#
# Boundary (level A, said plainly): the inventory and the sha256 protect against
# mistakes of an honest agent and an unnoticed change of a consumer. They do NOT
# protect against an agent under injection running as the same OS user: it can
# edit the inventory or this script. That protection is level B (separate OS
# user), see WP-544. There is no command that prints a value.
#
# No silent fallback: a failure of the store refuses; it never reads the old
# open file. Turning the store off is a human edit of params.yaml.
# The consumer starts with an empty environment plus HOME, LANG and TZ (when
# set): proxy variables and other tokens are not passed.
#
# Env: IWE_SECRETS_DIR (default ~/.config/iwe/secrets), IWE_SECRET_KEY_BACKEND
#      (keychain | secret-service | file) for init.
# Exit: 0 ok, 64 usage, 65 refused (inventory, hash, input), 66 store or tool
#       failure found by this script; when sops itself fails (wrong or missing key)
#       run returns sops's own code (often 128); run returns the consumer's own exit
#       code when it started. The
#       tool prints its errors on stderr only, so empty stdout = consumer did not run.
# Compatible: bash 3.2+, macOS and Linux (Windows is not supported in stage 2).

set -uo pipefail
umask 077
ulimit -c 0 2>/dev/null || true

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STORE="${IWE_SECRETS_DIR:-$HOME/.config/iwe/secrets}"
VAULT="$STORE/vault"
INVENTORY="$STORE/inventory.tsv"
RECIPIENTS="$STORE/recipients.txt"
BACKEND_FILE="$STORE/key-backend"
KEY_FILE="$STORE/age-key.txt"
SOPS_HOME="$STORE/sops-home"   # empty HOME for sops: no default keys file is found
KEYCHAIN_SERVICE="iwe-age-key"
SOPS_MIN="3.10.0"
MAX_VALUE_LEN=4096
MAX_ARG_LEN=256
NAME_RE='^[A-Z][A-Z0-9_]{1,63}$'
CONSUMER_RE='^[a-z][a-z0-9-]{1,63}$'
ARG_RE='^[A-Za-z0-9._:/=@+-]*$'
RECIPIENT_RE='^age1[0-9a-z]{58}$'
# age 1.3+ (default in age-keygen 1.4) makes post-quantum hybrid keys: age1pq1...,
# about 1960 characters. macOS regex allows at most 255 repeats, so the length is
# checked apart from the pattern.
# An age1pq1 key is ML-KEM-768 + X25519 in bech32: always 1959 characters. sops
# reads such keys from 3.12.0 on; older sops would take one for a plugin recipient
# and fail at the first encryption.
RECIPIENT_PQ_RE='^age1pq1[0-9a-z]+$'
RECIPIENT_PQ_LEN=1959
SOPS_PQ_MIN="3.12.0"

die() { echo "iwe-secret: $1" >&2; exit "${2:-66}"; }
is_pq_recipient() { [[ "$1" =~ $RECIPIENT_PQ_RE ]] && [ "${#1}" -eq "$RECIPIENT_PQ_LEN" ]; }
is_recipient() { [[ "$1" =~ $RECIPIENT_RE ]] || is_pq_recipient "$1"; }
# Called after require_tools: a post-quantum recipient needs sops 3.12+.
check_recipient_usable() {
  is_pq_recipient "$1" || return 0
  version_ge "$(sops_version)" "$SOPS_PQ_MIN" \
    || refuse "ключ age1pq1... (устойчивый к квантовым компьютерам) sops понимает с версии $SOPS_PQ_MIN, у вас $(sops_version): обновите sops или сделайте обычный ключ: age-keygen -pq=false"
}
# Long keys are shown by their start and end only.
short_recipient() { if [ "${#1}" -gt 70 ]; then printf '%s...%s' "${1:0:16}" "${1: -8}"; else printf '%s' "$1"; fi; }
refuse() { die "$1" 65; }
usage() {
  cat <<'USAGE'
iwe-secret.sh — зашифрованное хранилище секретов: программа получает только тот ключ,
который вы ей разрешили. Команды, которая печатает значение, нет.

Команды:
  init [--recovery-recipient age1...]     создать ключ хранилища и само хранилище
  add ИМЯ [--from-fd N]                   сохранить значение: ввод в терминале не виден на
                                          экране, либо одна строка из файлового дескриптора N
  allow ПРОГРАММА ИМЯ ИНТЕРПРЕТАТОР ФАЙЛ  разрешить программе один секрет; отпечаток файла
                                          запоминается: файл изменился — разрешите заново
  run ПРОГРАММА [АРГУМЕНТЫ]               запустить программу с её секретом
  recovery-key                            сделать запасной ключ и сохранить его в менеджере паролей
  add-recipient age1...                   добавить готовый запасной ключ к хранилищу
  list                                    программы и имена секретов, без значений
  doctor                                  проверить инструменты, место ключа, права, список
  report [...]                            отчёт о секретах в открытых файлах

WakaTime в закрытии дня (в папке шаблона, строки вводите по одной):
  bash scripts/iwe-secret.sh init
  bash scripts/iwe-secret.sh add WAKATIME_API_KEY
  bash scripts/iwe-secret.sh allow wakatime-day-total WAKATIME_API_KEY /usr/bin/python3 "$PWD/scripts/wakatime-day-total.py"
  затем в params.yaml: secrets_vault_enabled: true
  Без первых трёх шагов эта настройка отключит подсчёт WakaTime: открытый файл уже не читается.
  Ключ, который WakaTime принимает только как ключ расширения редактора, даёт лишь сегодняшний
  день. Если прошедшие дни считались благодаря WAKATIME_OAUTH_TOKEN, сохраните и разрешите его.

Перенести значение из файла, не показывая (в файле строка ИМЯ=значение, без кавычек и export):
  bash scripts/iwe-secret.sh add ИМЯ --from-fd 3 3< <(sed -n 's/^ИМЯ=//p' ФАЙЛ)

Интерпретатор: постоянный путь, например /usr/bin/python3, не из виртуального окружения,
conda, pyenv и не из папки с номером версии: после его обновления run откажет до нового allow.

Запасной ключ: проще всего recovery-key. Вручную: храните секретную половину вне этого
компьютера, одной строкой AGE-SECRET-KEY-..., не файлом целиком; файл ключа удаляйте только
после проверки: [ "$(pbpaste | age-keygen -y)" = "$(age-keygen -y ФАЙЛ_КЛЮЧА)" ] && echo совпал
Хранилищу передайте открытую половину:
  bash scripts/iwe-secret.sh add-recipient "$(age-keygen -y ФАЙЛ_КЛЮЧА)"

От чего защищает: от ошибки честного агента и от незаметной подмены программы. Не защищает от
агента, которым управляет злоумышленник под вашей же учётной записью. Если хранилище не выдало
ключ, программа получает отказ; к открытому файлу она не возвращается.

Совместимость: bash 3.2 и новее, macOS и Linux; Windows не поддерживается.
Коды: 0 успех, 64 неверная команда, 65 отказ (список, отпечаток, ввод), 66 хранилище или инструмент.
USAGE
}

# POSIX single-quote form: safe for /bin/sh (dash) in any locale, unlike %q.
shq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

owner_of() { stat -c %u "$1" 2>/dev/null || stat -f %u "$1"; }
mode_of() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }

has_control_chars() { case "$1" in *[[:cntrl:]]*) return 0 ;; *) return 1 ;; esac; }

# A path this tool trusts: absolute, exists, not a symlink, owned by us.
check_own_file() {
  local p="$1" what="$2"
  case "$p" in /*) ;; *) refuse "$what: нужен абсолютный путь: $p" ;; esac
  has_control_chars "$p" && refuse "$what: в пути управляющие символы"
  [ -L "$p" ] && refuse "$what: символическая ссылка не допускается: $p"
  [ -f "$p" ] || refuse "$what: файла нет: $p"
  [ "$(owner_of "$p")" = "$(id -u)" ] || refuse "$what: файл принадлежит другому пользователю: $p"
}

check_own_dir() {  # check_own_dir DIR MODE
  [ -d "$1" ] || die "нет папки $1: выполните «iwe-secret.sh init»"
  [ -L "$1" ] && refuse "папка — символическая ссылка: $1"
  [ "$(owner_of "$1")" = "$(id -u)" ] || refuse "папка принадлежит другому пользователю: $1"
  [ "$(mode_of "$1")" = "$2" ] || refuse "права папки не $2: $1"
}

check_store_dir() {
  check_own_dir "$STORE" 700
  check_own_dir "$VAULT" 700
  if [ "$(cat "$BACKEND_FILE" 2>/dev/null)" = file ]; then
    check_own_file "$KEY_FILE" "файл ключа"
    [ "$(mode_of "$KEY_FILE")" = 600 ] || refuse "права файла ключа не 600: $KEY_FILE"
  fi
}

version_ge() {  # version_ge A B: A >= B (numeric dotted)
  [ "$(printf '%s\n%s\n' "$2" "$1" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" = "$2" ]
}

sops_version() {
  sops --version --disable-version-check 2>/dev/null | awk '/^sops /{print $2; exit}'
}

require_tools() {
  command -v sops >/dev/null 2>&1 || die "нет программы sops (нужна версия ${SOPS_MIN} или новее): см. «iwe-secret.sh doctor»"
  command -v age >/dev/null 2>&1 || die "нет программы age: см. «iwe-secret.sh doctor»"
  local v
  v=$(sops_version)
  if [ -z "$v" ] || ! version_ge "$v" "$SOPS_MIN"; then
    die "sops ${v:-неизвестной версии}: нужна ${SOPS_MIN} или новее (выдача ключа командой)"
  fi
}

backend() {
  [ -f "$BACKEND_FILE" ] || die "не записано место ключа: выполните «iwe-secret.sh init»"
  cat "$BACKEND_FILE"
}

# The command sops runs to get the age key (never the key itself). It gets the
# real HOME back, because sops itself runs with an empty one.
key_cmd_for() {
  case "$1" in
    keychain) printf '%s HOME=%s /usr/bin/security find-generic-password -a %s -s %s -w' \
      "$(shq "$(command -v env)")" "$(shq "$HOME")" "$(shq "$(id -un)")" "$(shq "$KEYCHAIN_SERVICE")" ;;
    secret-service) printf '%s HOME=%s %s lookup service %s' \
      "$(shq "$(command -v env)")" "$(shq "$HOME")" "$(shq "$(command -v secret-tool)")" "$(shq "$KEYCHAIN_SERVICE")" ;;
    file) printf '%s %s' "$(shq "$(command -v cat)")" "$(shq "$KEY_FILE")" ;;
    *) die "неизвестное место ключа: $1" ;;
  esac
}

# sops with an explicit short environment: our key command, no other key or KMS
# variables, an empty HOME (no ~/.config/sops/age/keys.txt), no config search.
run_sops() {
  local kc
  kc=$(key_cmd_for "$(backend)") || exit 66
  mkdir -p "$SOPS_HOME" && chmod 700 "$SOPS_HOME" || die "не удалось создать $SOPS_HOME"
  env -i PATH="$PATH" HOME="$SOPS_HOME" XDG_CONFIG_HOME="$SOPS_HOME" \
    ${DBUS_SESSION_BUS_ADDRESS:+DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"} \
    ${XDG_RUNTIME_DIR:+XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR"} \
    SOPS_AGE_KEY_CMD="$kc" \
    sops --disable-version-check --config /dev/null "$@"
}

pick_backend() {
  if [ -n "${IWE_SECRET_KEY_BACKEND:-}" ]; then
    printf '%s' "$IWE_SECRET_KEY_BACKEND"
  elif [ "$(uname -s)" = Darwin ] && [ -x /usr/bin/security ]; then
    printf keychain
  elif command -v secret-tool >/dev/null 2>&1 && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    printf secret-service
  else
    printf file
  fi
}

store_key() {  # store_key BACKEND KEY KEYFILE - the key travels only through stdin
  case "$1" in
    keychain)
      printf 'add-generic-password -U -a %s -s %s -w %s\n' "$(id -un)" "$KEYCHAIN_SERVICE" "$2" \
        | /usr/bin/security -i >/dev/null ;;
    secret-service)
      printf '%s' "$2" | secret-tool store --label="IWE age key" service "$KEYCHAIN_SERVICE" ;;
    file)
      ( set -C; printf '%s\n' "$2" > "$3" ) && chmod 600 "$3" ;;
  esac
}

cmd_init() {
  local recovery=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --recovery-recipient) [ $# -ge 2 ] || refuse "--recovery-recipient ожидает ключ age1..."; recovery="$2"; shift 2 ;;
      *) refuse "init: неизвестный аргумент: $1" ;;
    esac
  done
  [ -z "$recovery" ] || is_recipient "$recovery" || refuse "получатель восстановления не похож на ключ age1..."
  local be
  be=$(pick_backend)
  case "$be" in keychain|secret-service|file) ;; *) refuse "неизвестное место ключа: $be (keychain | secret-service | file)" ;; esac
  require_tools
  [ -z "$recovery" ] || check_recipient_usable "$recovery"
  command -v age-keygen >/dev/null 2>&1 || die "нет программы age-keygen (идёт вместе с age)"
  [ -e "$STORE" ] && refuse "хранилище уже есть: $STORE"
  if [ "$be" != file ] && eval "$(key_cmd_for "$be")" >/dev/null 2>&1; then
    refuse "в месте «$be» уже есть ключ $KEYCHAIN_SERVICE (другое хранилище?): новый ключ его затёр бы"
  fi
  # Build next to the final place and rename only when everything succeeded.
  local parent build key pub readback
  parent=$(dirname "$STORE")
  mkdir -p "$parent" || die "не удалось создать $parent"
  build=$(mktemp -d "$parent/.iwe-secrets-init.XXXXXX") || die "не удалось создать временную папку"
  mkdir "$build/vault" && chmod 700 "$build" "$build/vault" || die "не удалось подготовить $build"
  key=$(age-keygen 2>/dev/null | grep '^AGE-SECRET-KEY-') || die "age-keygen не выдал ключ"
  pub=$(printf '%s\n' "$key" | age-keygen -y) || die "не удалось получить открытый ключ"
  # age-keygen 1.4 makes a post-quantum key by default; with sops older than 3.12
  # make a classic one instead, or the store could not encrypt anything.
  if is_pq_recipient "$pub" && ! version_ge "$(sops_version)" "$SOPS_PQ_MIN"; then
    key=$(age-keygen -pq=false 2>/dev/null | grep '^AGE-SECRET-KEY-') || die "age-keygen -pq=false не выдал ключ"
    pub=$(printf '%s\n' "$key" | age-keygen -y) || die "не удалось получить открытый ключ"
  fi
  if ! store_key "$be" "$key" "$build/age-key.txt"; then
    key=""
    die "не удалось записать ключ ($be); хранилище не создано, временная папка: $build"
  fi
  key=""
  # Read the key back through the same command sops will use and compare the public part.
  if [ "$be" = file ]; then
    readback=$(age-keygen -y "$build/age-key.txt" 2>/dev/null)
  else
    readback=$(eval "$(key_cmd_for "$be")" 2>/dev/null | age-keygen -y 2>/dev/null)
  fi
  [ "$readback" = "$pub" ] || die "ключ не читается обратно из места «$be»; хранилище не создано, временная папка: $build"
  printf '%s\n' "$be" > "$build/key-backend"
  { printf '%s\n' "$pub"; [ -z "$recovery" ] || printf '%s\n' "$recovery"; } > "$build/recipients.txt"
  printf '# consumer\tsecret\tinterpreter\tscript\tsha256\n' > "$build/inventory.tsv"
  mv "$build" "$STORE" || die "не удалось переименовать $build в $STORE"
  echo "Хранилище создано: $STORE (ключ: $be)."
  [ "$be" = file ] && echo "Внимание: ключ лежит файлом $KEY_FILE — уровень А выполнен частично."
  [ -n "$recovery" ] || echo "Совет: сделайте ключ восстановления — bash scripts/iwe-secret.sh recovery-key: без него потеря ключа = потеря секретов."
}

read_value() {  # read_value FD-or-empty: sets VALUE
  local fd="$1" rest=""
  if [ -n "$fd" ]; then
    { [[ "$fd" =~ ^[0-9]+$ ]] && [ "$fd" -ge 3 ]; } || refuse "--from-fd ожидает номер дескриптора 3 или больше"
    IFS= read -r VALUE <&"$fd" || [ -n "${VALUE:-}" ] || refuse "дескриптор $fd пуст"
    # One line only: a second line means a multi-line value, which is refused, not cut.
    if IFS= read -r rest <&"$fd" || [ -n "$rest" ]; then
      VALUE=""; rest=""
      refuse "значение из нескольких строк не поддерживается"
    fi
  else
    [ -r /dev/tty ] || refuse "нет терминала: значение вводит человек, для автоматизации — --from-fd N"
    IFS= read -rs -p "Значение (ввод скрыт): " VALUE < /dev/tty || refuse "значение не прочитано"
    echo >&2
  fi
  [ -n "$VALUE" ] || refuse "пустое значение"
  [ "${#VALUE}" -le "$MAX_VALUE_LEN" ] || { VALUE=""; refuse "значение длиннее $MAX_VALUE_LEN знаков"; }
  has_control_chars "$VALUE" && { VALUE=""; refuse "в значении управляющие символы (перевод строки, табуляция)"; }
  case "$VALUE" in
    [[:space:]]*|*[[:space:]]) VALUE=""; refuse "значение начинается или кончается пробелом" ;;
    \"*\"|\'*\') VALUE=""; refuse "значение в кавычках: уберите их (при переносе из файла кавычки попадают в значение)" ;;
  esac
}

# The recipients, one per line: CR stripped, blank lines skipped, a last line
# without a newline kept.
recipients_list() {
  local r
  [ -f "$RECIPIENTS" ] || return 1
  while IFS= read -r r || [ -n "$r" ]; do
    r=${r%$'\r'}
    [ -n "$r" ] && printf '%s\n' "$r"
  done < "$RECIPIENTS"
}

# One writer at a time: add and add-recipient both replace vault files, and a
# value added while add-recipient rotates copies would be overwritten by an old
# copy. mkdir is atomic on every local file system.
LOCK_DIR=""
WORK_DIR=""
cleanup() {
  [ "${CLIP_DIRTY:-0}" = 1 ] && clip_clear 2>/dev/null
  [ -n "$WORK_DIR" ] && rm -rf -- "$WORK_DIR"
  [ -n "$LOCK_DIR" ] && rmdir -- "$LOCK_DIR" 2>/dev/null
  return 0
}
trap cleanup EXIT
trap 'exit 130' INT TERM
lock_store() {
  mkdir -- "$STORE/.lock" 2>/dev/null \
    || refuse "хранилище занято другой командой (папка $STORE/.lock); если такой команды нет, удалите эту папку"
  LOCK_DIR="$STORE/.lock"
}

cmd_add() {
  local name="${1:-}" fd=""
  [ $# -ge 1 ] && shift
  [[ "$name" =~ $NAME_RE ]] || refuse "имя секрета — заглавные латинские буквы, цифры и _, как переменная окружения: ${name:-<пусто>}"
  while [ $# -gt 0 ]; do
    case "$1" in
      --from-fd) [ $# -ge 2 ] || refuse "--from-fd ожидает номер"; fd="$2"; shift 2 ;;
      *) refuse "add: неизвестный аргумент: $1" ;;
    esac
  done
  check_store_dir
  require_tools
  local VALUE="" escaped recips target tmp
  read_value "$fd"
  escaped=${VALUE//\\/\\\\}
  escaped=${escaped//\"/\\\"}
  VALUE=""
  lock_store
  recips=$(recipients_list | paste -sd, -)
  [ -n "$recips" ] || die "нет списка получателей $RECIPIENTS"
  target="$VAULT/$name.sops.json"
  tmp="$VAULT/.$name.$$.tmp"
  # The plaintext goes to sops through a pipe (printf is a shell builtin, not in ps).
  if ! printf '{"%s": "%s"}' "$name" "$escaped" \
      | run_sops encrypt --age "$recips" --input-type json --output-type json /dev/stdin > "$tmp"; then
    escaped=""
    rm -f "$tmp"
    die "шифрование не удалось, прежняя версия не тронута"
  fi
  escaped=""
  [ -f "$target" ] && cp -p "$target" "$target.bak"
  mv "$tmp" "$target" || die "не удалось записать $target"
  echo "Секрет $name сохранён (зашифрован). Значение нигде не показывается."
}

# An interpreter path that disappears on its own: a virtual environment (pyvenv.cfg)
# or conda environment (conda-meta/) one level above bin/, a pyenv folder, or a
# versioned Homebrew Cellar folder (gone after brew upgrade).
interp_unstable() {
  local env_root
  env_root=$(dirname "$(dirname "$1")")
  [ -f "$env_root/pyvenv.cfg" ] || [ -d "$env_root/conda-meta" ] && return 0
  case "$1" in */.pyenv/*|*/Cellar/*) return 0 ;; esac
  return 1
}

interpreter_allowed() {
  case "$(basename "$1")" in
    python3|python3.[0-9]|python3.[0-9][0-9]|bash) return 0 ;;
    *) return 1 ;;
  esac
}

# Interpreter flags that keep the consumer from loading code outside its hashed
# script: python -I (no script dir on sys.path, no PYTHON* env), bash without rc files.
interpreter_flags() {
  case "$(basename "$1")" in
    bash) printf '%s' '--noprofile --norc' ;;
    *) printf '%s' '-I' ;;
  esac
}

# Sets ROW_* for CONSUMER or refuses.
lookup() {
  local consumer="$1" n=0 c s i p h
  check_own_file "$INVENTORY" "опись"
  while IFS=$'\t' read -r c s i p h; do
    case "$c" in ''|'#'*) continue ;; esac
    if [ "$c" = "$consumer" ]; then
      ROW_SECRET="$s"; ROW_INTERP="$i"; ROW_SCRIPT="$p"; ROW_SHA="$h"; n=$((n + 1))
    fi
  done < "$INVENTORY"
  [ "$n" -eq 1 ] || refuse "потребитель $consumer не вписан в опись (или вписан $n раз)"
}

# Re-encrypt the stored files for one more age recipient. Idempotent: files that
# already carry the recipient are skipped, so a run cut short is finished by running
# the same command again (and doctor's advice works). Copies are rotated in a work
# folder first; only when every copy succeeded is the recipient recorded (before
# the files move, so a half-finished move is visible to doctor) and are the copies
# moved over the live files.
cmd_add_recipient() {
  [ $# -eq 1 ] || refuse "add-recipient age1..."
  local r="$1" f base n=0 listed=no tmp
  is_recipient "$r" || refuse "получатель не похож на ключ age1..."
  check_store_dir
  require_tools
  check_recipient_usable "$r"
  [ -n "$(recipients_list)" ] || die "нет списка получателей $RECIPIENTS"
  recipients_list | grep -qxF "$r" && listed=yes
  lock_store
  WORK_DIR=$(mktemp -d "$VAULT/.rotate.XXXXXX") || die "не удалось создать рабочую папку"
  for f in "$VAULT"/*.sops.json "$VAULT"/*.sops.json.bak; do
    [ -f "$f" ] || continue
    grep -qF "$r" "$f" && continue
    base=$(basename "$f")
    cp -p "$f" "$WORK_DIR/$base" || die "не удалось скопировать $base"
    if ! run_sops rotate --in-place --add-age "$r" --input-type json --output-type json "$WORK_DIR/$base" >/dev/null \
        || ! grep -qF "$r" "$WORK_DIR/$base"; then
      die "перешифровка $base не удалась, хранилище не изменено"
    fi
    n=$((n + 1))
  done
  if [ "$listed" = no ]; then
    tmp="$RECIPIENTS.$$.tmp"
    { recipients_list; printf '%s\n' "$r"; } > "$tmp" && mv "$tmp" "$RECIPIENTS" \
      || { rm -f "$tmp"; die "не удалось записать $RECIPIENTS, хранилище не изменено"; }
  fi
  for f in "$WORK_DIR"/*; do
    [ -f "$f" ] || continue
    mv "$f" "$VAULT/" || die "не удалось заменить $(basename "$f"): выполните ту же команду ещё раз"
  done
  if [ "$listed" = yes ] && [ "$n" -eq 0 ]; then
    echo "Получатель уже есть, все файлы открываются и им — менять нечего."
  else
    echo "Получатель восстановления записан, перешифровано файлов: $n. Закрытую половину ключа восстановления храните вне этого компьютера."
  fi
}

# The clipboard: pbcopy/pbpaste on macOS, wl-copy/wl-paste under Wayland, xclip
# under X11. CLIP holds which one; CLIP_DIRTY=1 while it may hold a secret, so the
# EXIT trap clears it on Ctrl-C too.
CLIP=""
CLIP_DIRTY=0
clip_tool() {
  if command -v pbcopy >/dev/null 2>&1 && command -v pbpaste >/dev/null 2>&1; then echo mac
  elif [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wl-copy >/dev/null 2>&1 && command -v wl-paste >/dev/null 2>&1; then echo wayland
  elif [ -n "${DISPLAY:-}" ] && command -v xclip >/dev/null 2>&1; then echo x11
  else return 1
  fi
}
# xclip stays alive as the selection owner: detach its output, or a caller that
# reads ours (pipe, $(...)) would wait for it.
clip_copy() { case "$CLIP" in mac) pbcopy ;; wayland) wl-copy ;; x11) xclip -selection clipboard >/dev/null 2>&1 ;; esac; }
clip_paste() { case "$CLIP" in mac) pbpaste ;; wayland) wl-paste --no-newline ;; x11) xclip -selection clipboard -o ;; esac; }
clip_clear() { case "$CLIP" in mac) printf '' | pbcopy ;; wayland) wl-copy --clear ;; x11) printf '' | clip_copy ;; esac; }

# Public half of the first secret key found in the clipboard, or nothing.
clip_public_key() { clip_paste 2>/dev/null | LC_ALL=C grep -o 'AGE-SECRET-KEY-[0-9A-Z-]*' | head -1 | age-keygen -y 2>/dev/null; }

# Make a recovery key and add it only after the person proved it is saved. Two
# phases, so the check cannot pass on the script's own copy: (1) the secret half
# goes to the clipboard (never to the screen), the person saves it in a password
# manager and presses Enter; the script then clears the clipboard; (2) the person
# copies the saved value back and presses Enter; its public half must equal the
# key's. Live case 13.12.2026: a step list let the key file be deleted before
# saving, and a password app mangled a multi-line note.
cmd_recovery_key() {
  [ $# -eq 0 ] || refuse "recovery-key: без аргументов"
  local keyfile pub attempt pending="$STORE/recovery-pending.pub"
  check_store_dir
  require_tools
  command -v age-keygen >/dev/null 2>&1 || die "нет программы age-keygen (идёт вместе с age)"
  # Everything add-recipient will need is checked before a key exists, so a
  # confirmed key is not left without a store to go into.
  [ -n "$(recipients_list)" ] || die "нет списка получателей $RECIPIENTS"
  [ -e "$STORE/.lock" ] && refuse "хранилище занято другой командой (папка $STORE/.lock); если такой команды нет, удалите эту папку"
  CLIP=$(clip_tool) || refuse "нет буфера обмена (pbcopy, wl-copy или xclip): сделайте ключ вручную по справке (help) и добавьте его командой add-recipient"
  WORK_DIR=$(mktemp -d "$STORE/.recovery.XXXXXX") || die "не удалось создать временную папку"
  keyfile="$WORK_DIR/key.txt"
  age-keygen -o "$keyfile" 2>/dev/null || die "age-keygen не сделал ключ"
  pub=$(age-keygen -y "$keyfile") || die "не удалось получить открытый ключ"
  if is_pq_recipient "$pub" && ! version_ge "$(sops_version)" "$SOPS_PQ_MIN"; then
    rm -f "$keyfile"
    age-keygen -pq=false -o "$keyfile" 2>/dev/null || die "age-keygen -pq=false не сделал ключ"
    pub=$(age-keygen -y "$keyfile") || die "не удалось получить открытый ключ"
  fi
  CLIP_DIRTY=1
  grep '^AGE-SECRET-KEY-' "$keyfile" | tr -d '\n' | clip_copy || die "не удалось скопировать ключ в буфер обмена"
  rm -f "$keyfile"   # from here on only the clipboard holds the secret half
  cat >&2 <<'MSG'
Закрытая половина ключа восстановления скопирована в буфер обмена (на экран не выводится).
Шаг 1. Создайте запись в менеджере паролей (например, «Пароли»): название «IWE ключ восстановления»,
       вставьте ключ в поле «Пароль» и сохраните. Затем вернитесь сюда и нажмите Enter.
MSG
  IFS= read -r _ || refuse "ввод закрыт: в хранилище ничего не добавлено"
  clip_clear || echo "iwe-secret: внимание: буфер обмена не очистился — очистите его сами" >&2
  [ -z "$(clip_public_key)" ] || echo "iwe-secret: внимание: буфер обмена не очистился — очистите его сами" >&2
  cat >&2 <<'MSG'
Буфер обмена очищен.
Шаг 2. Скопируйте пароль из сохранённой записи (в «Паролях»: правый щелчок по паролю → «Скопировать пароль»)
       и нажмите здесь Enter. Так проверяется, что сохранилось именно то, что нужно.
MSG
  for attempt in 1 2 3; do
    IFS= read -r _ || break
    if [ "$(clip_public_key)" = "$pub" ]; then
      clip_clear
      CLIP_DIRTY=0
      echo "Сохранённый ключ совпадает с созданным. Добавляю его в хранилище." >&2
      rm -rf -- "$WORK_DIR"
      WORK_DIR=""
      # If adding fails, the saved key must not be orphaned: keep its public half.
      printf '%s\n' "$pub" > "$pending"
      cmd_add_recipient "$pub"
      rm -f "$pending"
      return
    fi
    [ "$attempt" -lt 3 ] && echo "В буфере нет сохранённого ключа (попытка $attempt из 3): скопируйте пароль из записи и нажмите Enter." >&2
  done
  refuse "ключ не подтверждён: в хранилище ничего не добавлено; запись в менеджере паролей с этим ключом можно удалить"
}

cmd_allow() {
  [ $# -eq 4 ] || refuse "allow CONSUMER NAME INTERPRETER SCRIPT"
  local consumer="$1" name="$2" interp="$3" script="$4" sum
  [[ "$consumer" =~ $CONSUMER_RE ]] || refuse "имя потребителя — строчные латинские буквы, цифры и дефис: $consumer"
  [[ "$name" =~ $NAME_RE ]] || refuse "неверное имя секрета: $name"
  check_store_dir
  case "$interp" in /*) ;; *) refuse "интерпретатор: нужен абсолютный путь: $interp" ;; esac
  has_control_chars "$interp" && refuse "интерпретатор: в пути управляющие символы"
  [ -x "$interp" ] || refuse "интерпретатор не исполняемый: $interp"
  interpreter_allowed "$interp" || refuse "интерпретатор не из разрешённых (python3, bash): $interp"
  interp_unstable "$interp" && echo "iwe-secret: внимание: $interp — из виртуального окружения или версионной папки Python; если её удалить или обновить, выдача откажет. Надёжнее постоянный путь, например /usr/bin/python3: выполните allow заново с ним" >&2
  check_own_file "$script" "скрипт потребителя"
  sum=$(sha256_of "$script") || die "не удалось посчитать sha256"
  local tmp="$INVENTORY.$$.tmp"
  if ! { grep -v "^${consumer}	" "$INVENTORY"
         printf '%s\t%s\t%s\t%s\t%s\n' "$consumer" "$name" "$interp" "$script" "$sum"
       } > "$tmp"; then
    rm -f "$tmp"; die "не удалось записать опись"
  fi
  mv "$tmp" "$INVENTORY" || die "не удалось записать опись"
  local ROW_SECRET ROW_INTERP ROW_SCRIPT ROW_SHA
  lookup "$consumer"
  [ "$ROW_SCRIPT" = "$script" ] && [ "$ROW_SHA" = "$sum" ] || die "строка описи не читается обратно для $consumer"
  echo "Потребитель $consumer получает $name: $script (sha256 записан)."
}

cmd_run() {
  local consumer="${1:-}"
  [ $# -ge 1 ] && shift
  [[ "$consumer" =~ $CONSUMER_RE ]] || refuse "run: неверное имя потребителя: ${consumer:-<пусто>}"
  check_store_dir
  local ROW_SECRET ROW_INTERP ROW_SCRIPT ROW_SHA
  lookup "$consumer"
  [[ "$ROW_SECRET" =~ $NAME_RE ]] || refuse "опись: неверное имя секрета у $consumer"
  case "$ROW_INTERP" in /*) ;; *) refuse "опись: интерпретатор не абсолютный" ;; esac
  { interpreter_allowed "$ROW_INTERP" && [ -x "$ROW_INTERP" ]; } || refuse "опись: интерпретатор не разрешён или не исполняемый: $ROW_INTERP"
  check_own_file "$ROW_SCRIPT" "скрипт потребителя"
  [ "$(sha256_of "$ROW_SCRIPT")" = "$ROW_SHA" ] \
    || refuse "скрипт $ROW_SCRIPT изменился после разрешения: проверьте его и выполните allow заново"
  local a cmd vault_file
  for a in "$@"; do
    [ "${#a}" -le "$MAX_ARG_LEN" ] && [[ "$a" =~ $ARG_RE ]] || refuse "аргумент вне разрешённого набора символов или длиннее $MAX_ARG_LEN"
  done
  vault_file="$VAULT/$ROW_SECRET.sops.json"
  check_own_file "$vault_file" "зашифрованный секрет"
  require_tools
  # sops runs this string through /bin/sh with an empty environment (--pristine):
  # the consumer sees its one secret plus HOME, LANG and TZ (only when set).
  cmd="$(shq "$(command -v env)") HOME=$(shq "$HOME") LANG=C.UTF-8"
  [ -z "${TZ:-}" ] || cmd="$cmd TZ=$(shq "$TZ")"
  cmd="$cmd $(shq "$ROW_INTERP") $(interpreter_flags "$ROW_INTERP") $(shq "$ROW_SCRIPT")"
  for a in "$@"; do cmd="$cmd $(shq "$a")"; done
  run_sops exec-env --pristine "$vault_file" "$cmd"
}

cmd_list() {
  check_store_dir
  [ -f "$INVENTORY" ] || { echo "опись пуста"; return 0; }
  awk -F'\t' '!/^#/ && NF >= 2 { printf "%s -> %s\n", $1, $2 }' "$INVENTORY"
  local f
  for f in "$VAULT"/*.sops.json; do
    [ -e "$f" ] && basename "$f" .sops.json | sed 's/^/хранится: /'
  done
}

doctor_tools() {
  local v rc=0
  if command -v sops >/dev/null 2>&1; then
    v=$(sops_version)
    if [ -n "$v" ] && version_ge "$v" "$SOPS_MIN"; then echo "sops $v — подходит"; else echo "sops ${v:-?} — нужна ${SOPS_MIN}+"; rc=66; fi
  else
    echo "sops — нет (macOS: brew install sops; Linux: пакет sops ${SOPS_MIN}+ из менеджера пакетов или выпуск getsops с проверкой контрольной суммы)"; rc=66
  fi
  if command -v age >/dev/null 2>&1; then echo "age $(age --version 2>/dev/null) — есть"; else echo "age — нет (brew install age / пакет age)"; rc=66; fi
  return "$rc"
}

doctor_store() {
  local rc=0 d f
  for d in "$STORE" "$VAULT"; do
    if [ -L "$d" ] || [ "$(owner_of "$d")" != "$(id -u)" ] || [ "$(mode_of "$d")" != 700 ]; then
      echo "папка $d: должна быть своей, не ссылкой, с правами 700 (сейчас $(mode_of "$d"))"; rc=65
    fi
  done
  for f in "$INVENTORY" "$RECIPIENTS" "$BACKEND_FILE"; do
    if [ -L "$f" ] || [ ! -f "$f" ] || [ "$(owner_of "$f")" != "$(id -u)" ]; then
      echo "файл $f: должен существовать, быть своим и не ссылкой"; rc=65
    fi
  done
  case "$(cat "$BACKEND_FILE" 2>/dev/null)" in
    keychain) echo "ключ: Связка ключей macOS" ;;
    secret-service) echo "ключ: хранилище паролей Linux (Secret Service)" ;;
    file)
      echo "ключ: файл $KEY_FILE — уровень А выполнен частично (ключ рядом с агентом)"
      [ "$(mode_of "$KEY_FILE" 2>/dev/null)" = 600 ] || { echo "  права файла ключа должны быть 600"; rc=65; } ;;
    *) echo "ключ: место не записано"; rc=66 ;;
  esac
  if [ "$(recipients_list | grep -c .)" -ge 2 ]; then
    echo "восстановление: второй получатель есть"
  else
    echo "восстановление: второго получателя нет — потеря ключа = потеря секретов (iwe-secret.sh recovery-key)"
  fi
  doctor_vault_recipients || rc=$?
  if [ -f "$STORE/recovery-pending.pub" ]; then
    echo "  ключ восстановления сохранён человеком, но не добавлен в хранилище: bash scripts/iwe-secret.sh add-recipient \"\$(cat $STORE/recovery-pending.pub)\""; rc=65
  fi
  return "$rc"
}

# Every stored file must be encrypted for every recipient in recipients.txt: a file
# made before add-recipient, or a half-finished add-recipient, would not open with
# the recovery key. sops writes each age recipient in the file's metadata as is.
doctor_vault_recipients() {
  local rc=0 f r
  [ -f "$RECIPIENTS" ] || return 0
  for f in "$VAULT"/*.sops.json "$VAULT"/*.sops.json.bak; do
    [ -f "$f" ] && [ -s "$f" ] || continue
    while IFS= read -r r; do
      grep -qF "$r" "$f" || { echo "  файл $(basename "$f") зашифрован не для получателя $(short_recipient "$r"): выполните add-recipient с этим ключом (он в $RECIPIENTS)"; rc=65; break; }
    done < <(recipients_list)
  done
  return "$rc"
}

doctor_inventory() {
  local rc=0 c s i p h
  [ -f "$INVENTORY" ] || return 0
  while IFS=$'\t' read -r c s i p h; do
    case "$c" in ''|'#'*) continue ;; esac
    if [ -f "$p" ] && [ ! -L "$p" ] && [ "$(sha256_of "$p")" = "$h" ]; then
      echo "потребитель $c ($s): скрипт совпадает с разрешённым"
    else
      echo "потребитель $c ($s): скрипт изменён или пропал — выдача будет отказана"; rc=65
    fi
    if [ ! -x "$i" ]; then
      echo "  интерпретатор $i пропал или не исполняется — выдача будет отказана, выполните allow заново"; rc=65
    elif interp_unstable "$i"; then
      echo "  интерпретатор $i — из виртуального окружения или версионной папки Python: при её удалении или обновлении выдача откажет"
    fi
    [ -f "$VAULT/$s.sops.json" ] || { echo "  секрета $s в хранилище нет"; rc=65; }
  done < "$INVENTORY"
  return "$rc"
}

cmd_doctor() {
  local rc=0
  doctor_tools || rc=$?
  if [ ! -d "$STORE" ]; then echo "хранилище — не создано (iwe-secret.sh init)"; return "$rc"; fi
  echo "хранилище: $STORE"
  doctor_store || rc=$?
  doctor_inventory || rc=$?
  return "$rc"
}

sub="${1:-}"
[ $# -ge 1 ] && shift
case "$sub" in
  init) cmd_init "$@" ;;
  add) cmd_add "$@" ;;
  add-recipient) cmd_add_recipient "$@" ;;
  recovery-key) cmd_recovery_key "$@" ;;
  allow) cmd_allow "$@" ;;
  run) cmd_run "$@" ;;
  list) cmd_list ;;
  doctor) cmd_doctor ;;
  report) exec bash "$SCRIPT_DIR/iwe-secret-report.sh" "$@" ;;
  -h|--help|help) usage ;;
  *) usage >&2; exit 64 ;;
esac
