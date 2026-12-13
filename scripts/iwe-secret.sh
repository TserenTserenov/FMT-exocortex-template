#!/usr/bin/env bash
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
#                                                        from file descriptor N
#   iwe-secret.sh allow CONSUMER NAME INTERPRETER SCRIPT  allow CONSUMER to get NAME;
#                                                        records the script's sha256
#   iwe-secret.sh run CONSUMER [ARG...]                 run the consumer with its secret
#   iwe-secret.sh list                                  consumers and secret names, no values
#   iwe-secret.sh doctor                                tools, key place, permissions, inventory
#   iwe-secret.sh report [...]                          the stage 1 report (iwe-secret-report.sh)
#
# Boundary (level A, said plainly): the inventory and the sha256 protect against
# mistakes of an honest agent and an unnoticed change of a consumer. They do NOT
# protect against an agent under injection running as the same OS user: it can
# edit the inventory or this script. That protection is level B (separate OS
# user), see WP-544. There is no command that prints a value.
#
# No silent fallback: a failure of the store refuses; it never reads the old
# open file. Turning the store off is a human edit of params.yaml.
#
# Env: IWE_SECRETS_DIR (default ~/.config/iwe/secrets), IWE_SECRET_KEY_BACKEND
#      (keychain | secret-service | file) for init.
# Exit: 0 ok, 2 usage, 3 refused (inventory, hash, input), 4 store or tool failure;
#       run returns the consumer's own exit code when it started.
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
KEYCHAIN_SERVICE="iwe-age-key"
SOPS_MIN="3.10.0"
MAX_VALUE_LEN=4096
NAME_RE='^[A-Z][A-Z0-9_]{1,63}$'
CONSUMER_RE='^[a-z][a-z0-9-]{1,63}$'
ARG_RE='^[A-Za-z0-9._:/=@+-]{0,256}$'

die() { echo "iwe-secret: $1" >&2; exit "${2:-4}"; }
refuse() { die "$1" 3; }
usage() { sed -n 2,42p "$0" | sed 's/^# \{0,1\}//'; }

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

owner_of() {
  stat -c %u "$1" 2>/dev/null || stat -f %u "$1"
}

mode_of() {
  stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"
}

# A path this tool trusts: absolute, exists, not a symlink, owned by us.
check_own_file() {
  local p="$1" what="$2"
  case "$p" in /*) ;; *) refuse "$what: нужен абсолютный путь: $p" ;; esac
  [ -L "$p" ] && refuse "$what: символическая ссылка не допускается: $p"
  [ -f "$p" ] || refuse "$what: файла нет: $p"
  [ "$(owner_of "$p")" = "$(id -u)" ] || refuse "$what: файл принадлежит другому пользователю: $p"
}

check_store_dir() {
  [ -d "$STORE" ] || die "хранилище не создано: выполните «iwe-secret.sh init»"
  [ -L "$STORE" ] && refuse "папка хранилища — символическая ссылка: $STORE"
  [ "$(owner_of "$STORE")" = "$(id -u)" ] || refuse "папка хранилища принадлежит другому пользователю"
  [ "$(mode_of "$STORE")" = "700" ] || refuse "права папки хранилища не 700: $STORE"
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
  [ -n "$v" ] && version_ge "$v" "$SOPS_MIN" || die "sops ${v:-неизвестной версии}: нужна ${SOPS_MIN} или новее (выдача ключа командой)"
}

backend() {
  [ -f "$BACKEND_FILE" ] || die "не записано место ключа: выполните «iwe-secret.sh init»"
  cat "$BACKEND_FILE"
}

# The command sops runs to get the age key. Never the key itself.
key_cmd() {
  case "$(backend)" in
    keychain) printf '/usr/bin/security find-generic-password -a %q -s %q -w' "$(id -un)" "$KEYCHAIN_SERVICE" ;;
    secret-service) printf '%q lookup service %q' "$(command -v secret-tool)" "$KEYCHAIN_SERVICE" ;;
    file) printf '%q %q' "$(command -v cat)" "$KEY_FILE" ;;
    *) die "неизвестное место ключа в $BACKEND_FILE" ;;
  esac
}

# Runs sops with only our key source, no stray key variables and no config search.
run_sops() {
  local kc
  kc=$(key_cmd) || exit 4
  env -u SOPS_AGE_KEY -u SOPS_AGE_KEY_FILE SOPS_AGE_KEY_CMD="$kc" \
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

store_key() {  # store_key BACKEND KEY - the key travels only through stdin
  case "$1" in
    keychain)
      printf 'add-generic-password -U -a %s -s %s -w %s\n' "$(id -un)" "$KEYCHAIN_SERVICE" "$2" \
        | /usr/bin/security -i >/dev/null || die "не удалось записать ключ в Связку ключей" ;;
    secret-service)
      printf '%s' "$2" | secret-tool store --label="IWE age key" service "$KEYCHAIN_SERVICE" \
        || die "не удалось записать ключ в хранилище паролей" ;;
    file)
      ( set -C; printf '%s\n' "$2" > "$KEY_FILE" ) || die "не удалось записать файл ключа $KEY_FILE"
      chmod 600 "$KEY_FILE" ;;
    *) refuse "неизвестное место ключа: $1 (keychain | secret-service | file)" ;;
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
  [ -z "$recovery" ] || [[ "$recovery" =~ ^age1[0-9a-z]{58}$ ]] || refuse "получатель восстановления не похож на ключ age1..."
  require_tools
  command -v age-keygen >/dev/null 2>&1 || die "нет программы age-keygen (идёт вместе с age)"
  [ -e "$STORE" ] && refuse "хранилище уже есть: $STORE"
  mkdir -p "$STORE" "$STORE/vault" || die "не удалось создать $STORE"
  chmod 700 "$STORE" "$STORE/vault"
  local be key pub
  be=$(pick_backend)
  key=$(age-keygen 2>/dev/null | grep '^AGE-SECRET-KEY-') || die "age-keygen не выдал ключ"
  pub=$(printf '%s\n' "$key" | age-keygen -y) || die "не удалось получить открытый ключ"
  store_key "$be" "$key"
  key=""
  printf '%s\n' "$be" > "$BACKEND_FILE"
  { printf '%s\n' "$pub"; [ -z "$recovery" ] || printf '%s\n' "$recovery"; } > "$RECIPIENTS"
  printf '# consumer\tsecret\tinterpreter\tscript\tsha256\n' > "$INVENTORY"
  echo "Хранилище создано: $STORE (ключ: $be)."
  [ "$be" = file ] && echo "Внимание: ключ лежит файлом $KEY_FILE — уровень А выполнен частично."
  [ -n "$recovery" ] || echo "Совет: добавьте получателя для восстановления (бумажный ключ age): без него потеря ключа = потеря секретов."
}

read_value() {  # read_value FD-or-empty -> prints nothing, sets VALUE
  local fd="$1"
  if [ -n "$fd" ]; then
    [[ "$fd" =~ ^[0-9]+$ ]] && [ "$fd" -ge 3 ] || refuse "--from-fd ожидает номер дескриптора 3 или больше"
    IFS= read -r VALUE <&"$fd" || [ -n "${VALUE:-}" ] || refuse "дескриптор $fd пуст"
  else
    [ -r /dev/tty ] || refuse "нет терминала: значение вводит человек, для автоматизации — --from-fd N"
    IFS= read -rs -p "Значение (ввод скрыт): " VALUE < /dev/tty || refuse "значение не прочитано"
    echo >&2
  fi
  [ -n "$VALUE" ] || refuse "пустое значение"
  [ "${#VALUE}" -le "$MAX_VALUE_LEN" ] || refuse "значение длиннее $MAX_VALUE_LEN знаков"
  case "$VALUE" in *[[:cntrl:]]*) refuse "в значении управляющие символы (перевод строки, табуляция)" ;; esac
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
  recips=$(paste -sd, "$RECIPIENTS") || die "нет списка получателей $RECIPIENTS"
  target="$VAULT/$name.sops.json"
  tmp="$VAULT/.$name.$$.tmp"
  # The plaintext goes to sops through a pipe (printf is a shell builtin, not in ps).
  if ! printf '{"%s": "%s"}' "$name" "$escaped" \
      | run_sops encrypt --age "$recips" --input-type json --output-type json /dev/stdin > "$tmp"; then
    escaped=""
    : > "$tmp"; rm -f "$tmp"
    die "шифрование не удалось, прежняя версия не тронута"
  fi
  escaped=""
  [ -f "$target" ] && cp -p "$target" "$target.bak"
  mv "$tmp" "$target" || die "не удалось записать $target"
  echo "Секрет $name сохранён (зашифрован). Значение нигде не показывается."
}

interpreter_allowed() {
  case "$(basename "$1")" in
    python3|python3.[0-9]|python3.[0-9][0-9]|bash) return 0 ;;
    *) return 1 ;;
  esac
}

cmd_allow() {
  [ $# -eq 4 ] || refuse "allow CONSUMER NAME INTERPRETER SCRIPT"
  local consumer="$1" name="$2" interp="$3" script="$4" sum
  [[ "$consumer" =~ $CONSUMER_RE ]] || refuse "имя потребителя — строчные латинские буквы, цифры и дефис: $consumer"
  [[ "$name" =~ $NAME_RE ]] || refuse "неверное имя секрета: $name"
  check_store_dir
  case "$interp" in /*) ;; *) refuse "интерпретатор: нужен абсолютный путь: $interp" ;; esac
  [ -x "$interp" ] || refuse "интерпретатор не исполняемый: $interp"
  interpreter_allowed "$interp" || refuse "интерпретатор не из разрешённых (python3, bash): $interp"
  check_own_file "$script" "скрипт потребителя"
  sum=$(sha256_of "$script") || die "не удалось посчитать sha256"
  local tmp="$INVENTORY.$$.tmp"
  { grep -v "^${consumer}	" "$INVENTORY"
    printf '%s\t%s\t%s\t%s\t%s\n' "$consumer" "$name" "$interp" "$script" "$sum"
  } > "$tmp" && mv "$tmp" "$INVENTORY" || die "не удалось записать опись"
  echo "Потребитель $consumer получает $name: $script (sha256 записан)."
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

cmd_run() {
  local consumer="${1:-}"
  [ $# -ge 1 ] && shift
  [[ "$consumer" =~ $CONSUMER_RE ]] || refuse "run: неверное имя потребителя: ${consumer:-<пусто>}"
  check_store_dir
  local ROW_SECRET ROW_INTERP ROW_SCRIPT ROW_SHA
  lookup "$consumer"
  [[ "$ROW_SECRET" =~ $NAME_RE ]] || refuse "опись: неверное имя секрета у $consumer"
  case "$ROW_INTERP" in /*) ;; *) refuse "опись: интерпретатор не абсолютный" ;; esac
  interpreter_allowed "$ROW_INTERP" && [ -x "$ROW_INTERP" ] || refuse "опись: интерпретатор не разрешён или не исполняемый: $ROW_INTERP"
  check_own_file "$ROW_SCRIPT" "скрипт потребителя"
  [ "$(sha256_of "$ROW_SCRIPT")" = "$ROW_SHA" ] \
    || refuse "скрипт $ROW_SCRIPT изменился после разрешения: проверьте его и выполните allow заново"
  local a cmd vault_file envbin
  for a in "$@"; do
    [[ "$a" =~ $ARG_RE ]] || refuse "аргумент вне разрешённого набора символов: $a"
  done
  vault_file="$VAULT/$ROW_SECRET.sops.json"
  check_own_file "$vault_file" "зашифрованный секрет"
  require_tools
  envbin=$(command -v env)
  # sops runs the command through /bin/sh with an empty environment (--pristine):
  # the consumer sees its one secret plus the short list below, nothing inherited.
  cmd=$(printf '%q HOME=%q LANG=C.UTF-8 TZ=%q %q %q' "$envbin" "$HOME" "${TZ:-}" "$ROW_INTERP" "$ROW_SCRIPT")
  for a in "$@"; do cmd="$cmd $(printf '%q' "$a")"; done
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

cmd_doctor() {
  local v rc=0 c s i p h
  if command -v sops >/dev/null 2>&1; then
    v=$(sops_version)
    if [ -n "$v" ] && version_ge "$v" "$SOPS_MIN"; then echo "sops $v — подходит"; else echo "sops ${v:-?} — нужна ${SOPS_MIN}+"; rc=4; fi
  else
    echo "sops — нет (macOS: brew install sops; Linux: пакет sops ${SOPS_MIN}+ из менеджера пакетов или выпуск getsops с проверкой контрольной суммы)"; rc=4
  fi
  if command -v age >/dev/null 2>&1; then echo "age $(age --version 2>/dev/null) — есть"; else echo "age — нет (brew install age / пакет age)"; rc=4; fi
  if [ ! -d "$STORE" ]; then echo "хранилище — не создано (iwe-secret.sh init)"; return "$rc"; fi
  echo "хранилище: $STORE, права $(mode_of "$STORE")"
  [ "$(mode_of "$STORE")" = 700 ] || { echo "  права должны быть 700"; rc=3; }
  case "$(cat "$BACKEND_FILE" 2>/dev/null)" in
    keychain) echo "ключ: Связка ключей macOS" ;;
    secret-service) echo "ключ: хранилище паролей Linux (Secret Service)" ;;
    file) echo "ключ: файл $KEY_FILE — уровень А выполнен частично (ключ рядом с агентом)" ;;
    *) echo "ключ: место не записано"; rc=4 ;;
  esac
  [ "$(wc -l < "$RECIPIENTS" 2>/dev/null || echo 0)" -ge 2 ] && echo "восстановление: второй получатель есть" \
    || echo "восстановление: второго получателя нет — потеря ключа = потеря секретов"
  [ -f "$INVENTORY" ] || return "$rc"
  while IFS=$'\t' read -r c s i p h; do
    case "$c" in ''|'#'*) continue ;; esac
    if [ -f "$p" ] && [ ! -L "$p" ] && [ "$(sha256_of "$p")" = "$h" ]; then
      echo "потребитель $c ($s): скрипт совпадает с разрешённым"
    else
      echo "потребитель $c ($s): скрипт изменён или пропал — выдача будет отказана"; rc=3
    fi
    [ -f "$VAULT/$s.sops.json" ] || { echo "  секрета $s в хранилище нет"; rc=3; }
  done < "$INVENTORY"
  return "$rc"
}

sub="${1:-}"
[ $# -ge 1 ] && shift
case "$sub" in
  init) cmd_init "$@" ;;
  add) cmd_add "$@" ;;
  allow) cmd_allow "$@" ;;
  run) cmd_run "$@" ;;
  list) cmd_list ;;
  doctor) cmd_doctor ;;
  report) exec bash "$SCRIPT_DIR/iwe-secret-report.sh" "$@" ;;
  -h|--help|help) usage ;;
  *) usage >&2; exit 2 ;;
esac
