#!/usr/bin/env bash
# test_iwe_secret.sh - tests for scripts/iwe-secret.sh (WP-529 F290 stage 2).
#
# Part A runs everywhere: refusals happen before sops is asked to decrypt or
# encrypt (a fake sops on PATH records its arguments), plus the params.yaml
# parser used by day-close-prepare.sh. Part B needs real sops (>= 3.10) and age
# on PATH and is reported as skipped otherwise: store, issue, isolation, tamper,
# recovery, traces, locale.
#
# Usage: bash scripts/tests/test_iwe_secret.sh
# Exit: 0 all executed checks passed, 1 a check failed.

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOL="$HERE/../iwe-secret.sh"
DAY_CLOSE="$HERE/../day-close-prepare.sh"
PASS=0
FAIL=0
SKIP=0
FAKE_VALUE="fake-secret-value-7Qx9"

ok() { PASS=$((PASS + 1)); echo "  ok: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

TMP=$(mktemp -d)
trap 'chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT
PY=$(command -v python3)

# A consumer that proves what it received without printing the value.
CONSUMER="$TMP/consumer.py"
cat > "$CONSUMER" <<'PY'
import os, sys
names = sorted(k for k in os.environ if k not in ("PWD", "SHLVL", "_", "__CF_USER_TEXT_ENCODING"))
ok = os.environ.get("TEST_API_KEY") == sys.argv[1]
print("names=" + ",".join(names))
print("match=" + ("yes" if ok else "no"))
sys.exit(int(sys.argv[2]) if len(sys.argv) > 2 else 0)
PY

echo "== A: refusals before sops (fake sops records calls)"
FAKEBIN="$TMP/fakebin"
mkdir -p "$FAKEBIN"
printf '#!/bin/sh\necho "$*" >> "%s/sops-calls"\necho "sops 3.11.0"\n' "$TMP" > "$FAKEBIN/sops"
printf '#!/bin/sh\necho "1.2.1"\n' > "$FAKEBIN/age"
chmod +x "$FAKEBIN/sops" "$FAKEBIN/age"
A_STORE="$TMP/a-store"
mkdir -p "$A_STORE/vault"; chmod 700 "$A_STORE" "$A_STORE/vault"
printf 'file\n' > "$A_STORE/key-backend"
printf 'AGE-SECRET-KEY-NOT-A-REAL-KEY\n' > "$A_STORE/age-key.txt"; chmod 600 "$A_STORE/age-key.txt"
printf '# consumer\tsecret\tinterpreter\tscript\tsha256\n' > "$A_STORE/inventory.tsv"
: > "$A_STORE/vault/TEST_API_KEY.sops.json"
runA() { PATH="$FAKEBIN:$PATH" IWE_SECRETS_DIR="$A_STORE" bash "$TOOL" "$@" >"$TMP/out" 2>&1; echo $?; }
said() { grep -q "$1" "$TMP/out"; }

check "unknown consumer refused (65, «не вписан»)" '[ "$(runA run test-consumer x)" = 65 ] && said "не вписан"'
check "bad consumer name refused" '[ "$(runA run "../x")" = 65 ] && said "неверное имя потребителя"'
check "relative interpreter refused by allow" '[ "$(runA allow test-consumer TEST_API_KEY relative/interp "$CONSUMER")" = 65 ] && said "абсолютный путь"'
check "env as interpreter refused by allow" '[ "$(runA allow test-consumer TEST_API_KEY "$(command -v env)" "$CONSUMER")" = 65 ] && said "не из разрешённых"'
ln -s "$CONSUMER" "$TMP/link.py"
check "symlinked script refused by allow" '[ "$(runA allow test-consumer TEST_API_KEY "$PY" "$TMP/link.py")" = 65 ] && said "символическая ссылка"'
NL_SCRIPT="$TMP/evil
x.py"
cp "$CONSUMER" "$NL_SCRIPT"
check "script path with a newline refused by allow" '[ "$(runA allow test-consumer TEST_API_KEY "$PY" "$NL_SCRIPT")" = 65 ] && said "управляющие символы" && ! grep -q "^x.py" "$A_STORE/inventory.tsv"'
check "allow records the consumer and reads it back" '[ "$(runA allow test-consumer TEST_API_KEY "$PY" "$CONSUMER")" = 0 ] && grep -q "^test-consumer	TEST_API_KEY	" "$A_STORE/inventory.tsv"'
mkdir -p "$TMP/venv/bin"; : > "$TMP/venv/pyvenv.cfg"; ln -s "$PY" "$TMP/venv/bin/python3"
check "allow with a python from a virtual environment warns, still records" '[ "$(runA allow venv-consumer TEST_API_KEY "$TMP/venv/bin/python3" "$CONSUMER")" = 0 ] && said "виртуального окружения" && grep -q "^venv-consumer	" "$A_STORE/inventory.tsv"'
if [ -f "$(dirname "$(dirname "$PY")")/pyvenv.cfg" ]; then
  echo "  skipped: system-python check (the tests run inside a virtual environment)"
else
  check "allow with the system python does not warn" '[ "$(runA allow test-consumer TEST_API_KEY "$PY" "$CONSUMER")" = 0 ] && ! said "виртуального окружения"'
fi
mkdir -p "$TMP/conda/bin" "$TMP/conda/conda-meta"; ln -s "$PY" "$TMP/conda/bin/python3"
check "allow with a python from a conda environment warns" '[ "$(runA allow conda-consumer TEST_API_KEY "$TMP/conda/bin/python3" "$CONSUMER")" = 0 ] && said "виртуального окружения"'
printf 'age1qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq\n' > "$A_STORE/recipients.txt"
check "doctor flags the virtual-environment interpreter, store otherwise healthy" '[ "$(runA doctor)" = 0 ] && said "venv/bin/python3 — из виртуального окружения"'
rm "$TMP/venv/bin/python3"
check "doctor reports a vanished interpreter and fails" '[ "$(runA doctor)" = 65 ] && grep -q "интерпретатор .*venv/bin/python3 пропал" "$TMP/out"'
rm "$A_STORE/recipients.txt"
check "help shows how to move a value from a file unseen" '[ "$(runA help)" = 0 ] && said "add NAME --from-fd 3 3< <(sed" && said "Compatible:"'
check "quoted value refused (quotes would become part of the secret)" '[ "$(PATH="$FAKEBIN:$PATH" IWE_SECRETS_DIR="$A_STORE" bash "$TOOL" add TEST_API_KEY --from-fd 3 3<<<"\"abc\"" >"$TMP/out" 2>&1; echo $?)" = 65 ] && said "в кавычках"'
check "argument with shell metacharacters refused" '[ "$(runA run test-consumer "a;id")" = 65 ] && said "аргумент вне"'
LONG_ARG=$(printf 'a%.0s' $(seq 1 257))
check "argument longer than 256 refused" '[ "$(runA run test-consumer "$LONG_ARG")" = 65 ] && said "аргумент вне"'
cp "$CONSUMER" "$TMP/consumer.bak"; echo "# changed" >> "$CONSUMER"
check "changed script refused (hash)" '[ "$(runA run test-consumer x)" = 65 ] && said "изменился"'
cp "$TMP/consumer.bak" "$CONSUMER"
chmod 755 "$A_STORE"
check "store with mode 755 refused" '[ "$(runA run test-consumer x)" = 65 ] && said "права папки не 700"'
chmod 700 "$A_STORE"
chmod 644 "$A_STORE/age-key.txt"
check "key file with mode 644 refused" '[ "$(runA run test-consumer x)" = 65 ] && said "права файла ключа не 600"'
chmod 600 "$A_STORE/age-key.txt"
check "add with an empty file descriptor refused" '[ "$(PATH="$FAKEBIN:$PATH" IWE_SECRETS_DIR="$A_STORE" bash "$TOOL" add TEST_API_KEY --from-fd 3 3</dev/null >"$TMP/out" 2>&1; echo $?)" = 65 ] && said "пуст"'
check "multi-line value refused, not cut" '[ "$(PATH="$FAKEBIN:$PATH" IWE_SECRETS_DIR="$A_STORE" bash "$TOOL" add TEST_API_KEY --from-fd 3 3< <(printf "line1\nline2\n") >"$TMP/out" 2>&1; echo $?)" = 65 ] && said "нескольких строк"'
check "value with a leading space refused" '[ "$(PATH="$FAKEBIN:$PATH" IWE_SECRETS_DIR="$A_STORE" bash "$TOOL" add TEST_API_KEY --from-fd 3 3<<<" padded" >"$TMP/out" 2>&1; echo $?)" = 65 ] && said "пробелом"'
check "value longer than 4096 refused" '[ "$(PATH="$FAKEBIN:$PATH" IWE_SECRETS_DIR="$A_STORE" bash "$TOOL" add TEST_API_KEY --from-fd 3 3<<<"$(printf "v%.0s" $(seq 1 4097))" >"$TMP/out" 2>&1; echo $?)" = 65 ] && said "длиннее"'
check "lowercase secret name refused" '[ "$(runA add test_key --from-fd 3)" = 65 ] && said "заглавные"'
check "no command prints a value (no show/get subcommand)" '[ "$(runA show TEST_API_KEY)" = 64 ] && [ "$(runA get TEST_API_KEY)" = 64 ]'
check "init with an unknown key place leaves no store" '[ "$(PATH="$FAKEBIN:$PATH" IWE_SECRETS_DIR="$TMP/bogus-store" IWE_SECRET_KEY_BACKEND=bogus bash "$TOOL" init >"$TMP/out" 2>&1; echo $?)" = 65 ] && [ ! -e "$TMP/bogus-store" ]'
check "refused runs never asked sops to decrypt or encrypt" '[ ! -f "$TMP/sops-calls" ] || ! grep -Eq "exec-env|exec-file|decrypt|encrypt" "$TMP/sops-calls"'

echo "== A: add-recipient (fake sops)"
R1=age1aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
R2=age1bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
R_STORE="$TMP/r-store"
mkdir -p "$R_STORE/vault"; chmod 700 "$R_STORE" "$R_STORE/vault"
printf 'file\n' > "$R_STORE/key-backend"
printf 'AGE-SECRET-KEY-NOT-A-REAL-KEY\n' > "$R_STORE/age-key.txt"; chmod 600 "$R_STORE/age-key.txt"
printf '# consumer\tsecret\tinterpreter\tscript\tsha256\n' > "$R_STORE/inventory.tsv"
printf '%s\n' "$R1" > "$R_STORE/recipients.txt"
printf '{"recipient": "%s"}\n' "$R1" > "$R_STORE/vault/K1.sops.json"
printf '{"recipient": "%s"}\n' "$R1" > "$R_STORE/vault/K1.sops.json.bak"
cp -p "$R_STORE/vault/K1.sops.json" "$TMP/k1.before"
runR() { PATH="$1:$PATH" IWE_SECRETS_DIR="$R_STORE" bash "$TOOL" "${@:2}" >"$TMP/out" 2>&1; echo $?; }
check "add-recipient refuses a value that is not an age key" '[ "$(runR "$FAKEBIN" add-recipient not-a-key)" = 65 ] && said "не похож"'
check "add-recipient with a listed recipient every file carries changes nothing" '[ "$(runR "$FAKEBIN" add-recipient "$R1")" = 0 ] && said "менять нечего" && cmp -s "$R_STORE/vault/K1.sops.json" "$TMP/k1.before" && [ "$(grep -c . "$R_STORE/recipients.txt")" = 1 ]'
# The plain fake sops rotates nothing: the new recipient never shows up in the copy.
check "failed rotation leaves files, recipients and no work folder behind" '[ "$(runR "$FAKEBIN" add-recipient "$R2")" = 66 ] && said "не изменено" && cmp -s "$R_STORE/vault/K1.sops.json" "$TMP/k1.before" && [ "$(grep -c . "$R_STORE/recipients.txt")" = 1 ] && [ -z "$(ls -A "$R_STORE/vault" | grep "^\.rotate")" ]'
ROTBIN="$TMP/rotbin"; mkdir -p "$ROTBIN"; cp "$FAKEBIN/age" "$ROTBIN/age"
# A fake sops that "rotates" by writing the added recipient into the last argument (the file).
cat > "$ROTBIN/sops" <<'SH'
#!/bin/sh
case " $* " in *" --version "*) echo "sops 3.11.0"; exit 0 ;; esac
add=""; prev=""; last=""
for a in "$@"; do [ "$prev" = --add-age ] && add="$a"; prev="$a"; last="$a"; done
case " $* " in *" rotate "*) printf '{"recipient": "%s"}\n' "$add" >> "$last" ;; esac
SH
chmod +x "$ROTBIN/sops"
check "add-recipient rotates live files and .bak, then records the recipient" '[ "$(runR "$ROTBIN" add-recipient "$R2")" = 0 ] && grep -qF "$R2" "$R_STORE/vault/K1.sops.json" && grep -qF "$R2" "$R_STORE/vault/K1.sops.json.bak" && grep -qxF "$R2" "$R_STORE/recipients.txt" && said "перешифровано файлов: 2"'
check "doctor: every file carries every recipient" '[ "$(runR "$ROTBIN" doctor)" = 0 ] && said "второй получатель есть" && ! said "не для всех"'
printf '{"recipient": "%s"}\n' "$R1" > "$R_STORE/vault/K2.sops.json"
check "doctor flags a file encrypted without the recovery recipient" '[ "$(runR "$ROTBIN" doctor)" = 65 ] && said "K2.sops.json зашифрован не для получателя $R2"'
check "doctor's advice works: the same add-recipient finishes only the missing file, no duplicate" '[ "$(runR "$ROTBIN" add-recipient "$R2")" = 0 ] && said "перешифровано файлов: 1" && [ "$(grep -cxF "$R2" "$R_STORE/recipients.txt")" = 1 ] && [ "$(grep -cF "$R2" "$R_STORE/vault/K1.sops.json")" = 1 ] && [ "$(runR "$ROTBIN" doctor)" = 0 ]'
mkdir "$R_STORE/.lock"
check "a store held by another command refuses, the other lock is kept" '[ "$(runR "$ROTBIN" add-recipient "$R1")" = 65 ] && said "занято" && [ -d "$R_STORE/.lock" ]'
rmdir "$R_STORE/.lock"
R3=age1cccccccccccccccccccccccccccccccccccccccccccccccccccccccccc
FAILBIN="$TMP/failbin"; mkdir -p "$FAILBIN"; cp "$FAKEBIN/age" "$FAILBIN/age"
# Rotates the first file like ROTBIN, fails on the second; logs every argv.
cat > "$FAILBIN/sops" <<SH
#!/bin/sh
case " \$* " in *" --version "*) echo "sops 3.11.0"; exit 0 ;; esac
echo "\$*" >> "$TMP/fail-argv"
n=\$(( \$(cat "$TMP/fail-count" 2>/dev/null || echo 0) + 1 )); echo \$n > "$TMP/fail-count"
[ \$n -ge 2 ] && exit 1
add=""; prev=""; last=""
for a in "\$@"; do [ "\$prev" = --add-age ] && add="\$a"; prev="\$a"; last="\$a"; done
printf '{"recipient": "%s"}\\n' "\$add" >> "\$last"
SH
chmod +x "$FAILBIN/sops"
for f in "$R_STORE"/vault/*; do cp -p "$f" "$TMP/snap-$(basename "$f")"; done
cp -p "$R_STORE/recipients.txt" "$TMP/snap-recipients"
same_as_snapshot() { for f in "$R_STORE"/vault/*; do cmp -s "$f" "$TMP/snap-$(basename "$f")" || return 1; done; cmp -s "$R_STORE/recipients.txt" "$TMP/snap-recipients"; }
check "sops failing on the second file: first file, recipients, work folder and lock all as before" '[ "$(runR "$FAILBIN" add-recipient "$R3")" = 66 ] && said "не изменено" && same_as_snapshot && [ -z "$(ls -A "$R_STORE/vault" | grep "^\.rotate")" ] && [ ! -e "$R_STORE/.lock" ]'
check "sops gets rotate --in-place --add-age R --input-type json --output-type json FILE" 'head -1 "$TMP/fail-argv" | grep -q "rotate --in-place --add-age $R3 --input-type json --output-type json .*/\.rotate\.[^/]*/K1\.sops\.json"'
printf '%s\r\n%s' "$R1" "$R2" > "$R_STORE/recipients.txt"
check "recipients.txt with CRLF and no final newline: doctor reads both, add-recipient appends on its own line" '[ "$(runR "$ROTBIN" doctor)" = 0 ] && said "второй получатель есть" && [ "$(runR "$ROTBIN" add-recipient "$R3")" = 0 ] && [ "$(grep -c . "$R_STORE/recipients.txt")" = 3 ] && grep -qxF "$R2" "$R_STORE/recipients.txt" && grep -qxF "$R3" "$R_STORE/recipients.txt"'

PQ_OK="age1pq1$(printf 'q%.0s' $(seq 1 1952))"
FAKE312="$TMP/fake312"; mkdir -p "$FAKE312"; cp "$FAKEBIN/age" "$FAKE312/age"
printf '#!/bin/sh\necho "sops 3.12.0"\n' > "$FAKE312/sops"; chmod +x "$FAKE312/sops"
check "a post-quantum recipient (age1pq1..., 1959 chars) with sops 3.12 passes both checks" '[ "${#PQ_OK}" = 1959 ] && [ "$(runR "$FAKE312" add-recipient "$PQ_OK")" = 66 ] && said "не изменено" && ! said "не похож" && ! said "с версии"'
check "the same recipient with sops 3.11 is refused with the version named" '[ "$(runR "$FAKEBIN" add-recipient "$PQ_OK")" = 65 ] && said "с версии 3.12.0"'
check "age1pq1 of 1958 or 1960 characters, or in upper case, is not a key" '[ "$(runR "$FAKE312" add-recipient "${PQ_OK%q}")" = 65 ] && said "не похож" && [ "$(runR "$FAKE312" add-recipient "${PQ_OK}q")" = 65 ] && said "не похож" && [ "$(runR "$FAKE312" add-recipient "$(printf %s "$PQ_OK" | tr a-z A-Z)")" = 65 ] && said "не похож"'
check "init with a post-quantum recovery recipient and sops 3.11 refuses before creating anything" '[ "$(PATH="$FAKEBIN:$PATH" IWE_SECRETS_DIR="$TMP/pq-store" IWE_SECRET_KEY_BACKEND=file bash "$TOOL" init --recovery-recipient "$PQ_OK" >"$TMP/out" 2>&1; echo $?)" = 65 ] && said "с версии 3.12.0" && [ ! -e "$TMP/pq-store" ]'

echo "== A: recovery-key (fake age-keygen, fake clipboard, rotating fake sops)"
RKBIN="$TMP/rkbin"; mkdir -p "$RKBIN"; cp "$ROTBIN/sops" "$ROTBIN/age" "$RKBIN/"
# Fake age-keygen: secret AGE-SECRET-KEY-1<58 hex upper>, public age1<same, lower>.
cat > "$RKBIN/age-keygen" <<'SH'
#!/bin/sh
if [ "$1" = -o ]; then
  s=$(od -An -N29 -tx1 /dev/urandom | tr -d ' \n' | tr a-f A-F)
  printf '# created: now\n# public key: age1%s\nAGE-SECRET-KEY-1%s\n' "$(printf %s "$s" | tr A-F a-f)" "$s" > "$2"; exit 0
fi
if [ "$1" = -y ]; then
  if [ -n "$2" ]; then in=$(cat "$2"); else in=$(cat); fi
  k=$(printf '%s\n' "$in" | grep -o 'AGE-SECRET-KEY-1[0-9A-F]*' | head -1)
  [ -n "$k" ] || exit 1
  printf 'age1%s\n' "$(printf %s "${k#AGE-SECRET-KEY-1}" | tr A-F a-f)"; exit 0
fi
exit 1
SH
# Fake clipboard in a file. pbcopy of a non-empty value also puts it into the fake
# password manager (the person pastes and saves). With FAKE_COPY_BACK=1 every pbpaste
# after the first one (the first is the script's "did the clear work" check) hands back
# what the manager holds - the person copied the saved password. FAKE_CLIP_WRONG=1: the
# manager holds another key.
cat > "$RKBIN/pbcopy" <<SH
#!/bin/sh
v=\$(cat); printf '%s' "\$v" > "$TMP/clip"; [ -n "\$v" ] && printf '%s' "\$v" > "$TMP/manager"; exit 0
SH
cat > "$RKBIN/pbpaste" <<SH
#!/bin/sh
n=\$(( \$(cat "$TMP/paste-count" 2>/dev/null || echo 0) + 1 )); echo \$n > "$TMP/paste-count"
if [ -n "\${FAKE_CLIP_WRONG:-}" ]; then echo AGE-SECRET-KEY-1DEADBEEF
elif [ -n "\${FAKE_COPY_BACK:-}" ] && [ \$n -ge 2 ]; then cat "$TMP/manager"
else cat "$TMP/clip"; fi
SH
chmod +x "$RKBIN/age-keygen" "$RKBIN/pbcopy" "$RKBIN/pbpaste"
rk() { rm -f "$TMP/paste-count" "$TMP/manager"; PATH="$RKBIN:$PATH" IWE_SECRETS_DIR="$R_STORE" bash "$TOOL" recovery-key >"$TMP/out" 2>&1; echo $?; }
no_temp() { [ -z "$(ls -A "$R_STORE" | grep "^\.recovery")" ]; }
REC_BEFORE=$(grep -c . "$R_STORE/recipients.txt")
check "recovery-key: Enter without copying the saved key back is refused - the check never sees the script's own copy" '[ "$(printf "\n\n\n\n" | rk)" = 65 ] && said "ничего не добавлено" && [ "$(grep -c . "$R_STORE/recipients.txt")" = "$REC_BEFORE" ] && [ ! -s "$TMP/clip" ] && no_temp'
check "recovery-key: the saved key copied back is added; clipboard emptied, no temp folder, value never on screen" '[ "$(printf "\n\n" | FAKE_COPY_BACK=1 rk)" = 0 ] && said "Буфер обмена очищен" && said "совпадает с созданным" && [ "$(grep -c . "$R_STORE/recipients.txt")" = $((REC_BEFORE + 1)) ] && [ ! -s "$TMP/clip" ] && no_temp && ! grep -q "AGE-SECRET-KEY" "$TMP/out" && [ ! -e "$R_STORE/recovery-pending.pub" ]'
check "recovery-key: the added recipient is the public half of the saved key" 'tail -1 "$R_STORE/recipients.txt" | grep -Eq "^age1[0-9a-f]{58}$" && [ "$(tail -1 "$R_STORE/recipients.txt")" = "$("$RKBIN/age-keygen" -y "$TMP/manager")" ]'
REC_BEFORE=$(grep -c . "$R_STORE/recipients.txt")
check "recovery-key: a wrong key three times adds nothing, clears the clipboard and the temp folder" '[ "$(printf "\n\n\n\n" | FAKE_CLIP_WRONG=1 rk)" = 65 ] && said "попытка 2 из 3" && [ "$(grep -c . "$R_STORE/recipients.txt")" = "$REC_BEFORE" ] && [ ! -s "$TMP/clip" ] && no_temp'
check "recovery-key: closing the input adds nothing and clears clipboard and temp folder" '[ "$(rk </dev/null)" = 65 ] && [ "$(grep -c . "$R_STORE/recipients.txt")" = "$REC_BEFORE" ] && [ ! -s "$TMP/clip" ] && no_temp'
mkdir "$R_STORE/.lock"
check "recovery-key: a busy store is refused before any key is made" '[ "$(printf "\n\n" | FAKE_COPY_BACK=1 rk)" = 65 ] && said "занято" && [ ! -e "$TMP/manager" ]'
rmdir "$R_STORE/.lock"
RKFAIL="$TMP/rkfail"; mkdir -p "$RKFAIL"; cp "$RKBIN"/* "$RKFAIL/"
printf '#!/bin/sh\ncase " $* " in *" --version "*) echo "sops 3.11.0"; exit 0 ;; *" rotate "*) exit 1 ;; esac\n' > "$RKFAIL/sops"; chmod +x "$RKFAIL/sops"
check "recovery-key: a saved key that could not be added is kept as pending and doctor says how to add it" '[ "$(rm -f "$TMP/paste-count" "$TMP/manager"; printf "\n\n" | FAKE_COPY_BACK=1 PATH="$RKFAIL:$PATH" IWE_SECRETS_DIR="$R_STORE" bash "$TOOL" recovery-key >"$TMP/out" 2>&1; echo $?)" = 66 ] && [ -s "$R_STORE/recovery-pending.pub" ] && [ "$(runR "$ROTBIN" doctor)" = 65 ] && said "не добавлен в хранилище"'
rm -f "$R_STORE/recovery-pending.pub"
check "help shows the recovery-key command and the single-line advice" '[ "$(runA help)" = 0 ] && said "recovery-key" && said "AGE-SECRET-KEY-... - not the whole file"'

echo "== A: params.yaml switch parsed by day-close-prepare.sh"
eval "$(sed -n '/^iwe_param_secrets_vault()/,/^}/p' "$DAY_CLOSE")"
param() { mkdir -p "$TMP/p"; printf '%s\n' "$1" > "$TMP/p/params.yaml"; IWE_ROOT="$TMP/p" iwe_param_secrets_vault; }
check "missing key = off" '[ "$(param "other: 1")" = off ]'
check "true, True, \"true\", yes and spaced colon = on" '[ "$(param "secrets_vault_enabled: true")" = on ] && [ "$(param "secrets_vault_enabled: True")" = on ] && [ "$(param "secrets_vault_enabled: \"true\"  # c")" = on ] && [ "$(param "secrets_vault_enabled: yes")" = on ] && [ "$(param "secrets_vault_enabled : true")" = on ]'
check "false = off" '[ "$(param "secrets_vault_enabled: false")" = off ]'
check "CRLF line end and tab before a comment are understood" '[ "$(param "$(printf "secrets_vault_enabled: true\r")")" = on ] && [ "$(param "$(printf "secrets_vault_enabled: true\t# c")")" = on ]'
check "unknown value = invalid (not silently off)" '[ "$(param "secrets_vault_enabled: maybe")" = invalid ]'

eval "$(sed -n '/^wakatime_store_hint()/,/^}/p' "$DAY_CLOSE")"
check "day close explains an HTTP 403 from the stored key" 'wakatime_store_hint "(WakaTime summaries rejected the plugin API key (HTTP 403); past days need X)" | grep -q "store the key from the file"'
check "day close adds nothing to other consumer answers" '[ -z "$(wakatime_store_hint "(no WakaTime entry for 2026-12-12)")" ]'

echo "== B: real sops and age"
SV=$(sops --version --disable-version-check 2>/dev/null | awk '/^sops /{print $2; exit}')
SV_OK=$([ -n "$SV" ] && [ "$(printf '%s\n3.10.0\n' "$SV" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" = 3.10.0 ] && echo yes)
if ! command -v age >/dev/null 2>&1 || ! command -v age-keygen >/dev/null 2>&1 || [ "$SV_OK" != yes ]; then
  SKIP=1; echo "  skipped: sops >= 3.10 and age are not on PATH (sops: ${SV:-none})"
else
  B_STORE="$TMP/b-store"
  export IWE_SECRETS_DIR="$B_STORE" IWE_SECRET_KEY_BACKEND=file
  REC_KEY=$(age-keygen 2>/dev/null | grep '^AGE-SECRET-KEY-')
  REC_PUB=$(printf '%s\n' "$REC_KEY" | age-keygen -y)
  case "$(age --version 2>/dev/null)" in
    v1.[4-9]*|v1.[1-9][0-9]*|v[2-9]*) check "age 1.4+ makes a post-quantum recovery key (age1pq1..., 1959 chars)" '[ "${REC_PUB#age1pq1}" != "$REC_PUB" ] && [ "${#REC_PUB}" = 1959 ]' ;;
  esac
  check "init creates the store with mode 700" 'bash "$TOOL" init --recovery-recipient "$REC_PUB" >/dev/null 2>&1 && [ "$(stat -c %a "$B_STORE" 2>/dev/null || stat -f %Lp "$B_STORE")" = 700 ]'
  check "init refuses a second time" '! bash "$TOOL" init >/dev/null 2>&1'
  check "add stores from a file descriptor" 'bash "$TOOL" add TEST_API_KEY --from-fd 3 3<<<"$FAKE_VALUE" >"$TMP/add.out" 2>&1'
  check "value is not in the encrypted file" '! grep -q "$FAKE_VALUE" "$B_STORE/vault/TEST_API_KEY.sops.json"'
  check "value is not in the add output" '! grep -q "$FAKE_VALUE" "$TMP/add.out"'
  bash -x "$TOOL" add TRACE_KEY --from-fd 3 3<<<"$FAKE_VALUE" >"$TMP/trace.out" 2>&1
  TRACE_RC=$?
  check "bash -x add succeeds and does not print the value" '[ "$TRACE_RC" = 0 ] && ! grep -q "$FAKE_VALUE" "$TMP/trace.out"'
  bash "$TOOL" allow test-consumer TEST_API_KEY "$PY" "$CONSUMER" >/dev/null 2>&1
  (unset TZ; bash "$TOOL" run test-consumer "$FAKE_VALUE" >"$TMP/run.out" 2>"$TMP/run.err") || true
  check "consumer gets the right value" 'grep -q "^match=yes" "$TMP/run.out"'
  check "consumer sees only its secret plus HOME and LANG (no TZ when unset)" 'grep -qx "names=HOME,LANG,TEST_API_KEY" "$TMP/run.out"'
  TZ=Europe/Moscow bash "$TOOL" run test-consumer "$FAKE_VALUE" >"$TMP/runtz.out" 2>&1 || true
  check "TZ is passed when set" 'grep -qx "names=HOME,LANG,TEST_API_KEY,TZ" "$TMP/runtz.out"'
  check "run does not print the value on stderr" '! grep -q "$FAKE_VALUE" "$TMP/run.err"'
  bash "$TOOL" run test-consumer "$FAKE_VALUE" 7 >/dev/null 2>&1
  check "consumer exit code passes through" '[ $? = 7 ]'
  bash "$TOOL" add OTHER_API_KEY --from-fd 3 3<<<"other-value" >/dev/null 2>&1
  bash "$TOOL" run test-consumer "$FAKE_VALUE" >"$TMP/run2.out" 2>&1 || true
  check "a second stored secret is not given to this consumer" 'grep -q "^names=" "$TMP/run2.out" && ! grep -q OTHER_API_KEY "$TMP/run2.out"'
  printf 'import sys; open(%s, "w").write("hijacked")\n' "'$TMP/hijacked'" > "$TMP/json.py"
  printf 'import json\nprint("plain-run")\n' > "$TMP/uses_json.py"
  bash "$TOOL" allow json-consumer TEST_API_KEY "$PY" "$TMP/uses_json.py" >/dev/null 2>&1
  bash "$TOOL" run json-consumer >"$TMP/json.out" 2>&1 || true
  check "python consumer does not load modules from its own folder (-I)" 'grep -qx plain-run "$TMP/json.out" && [ ! -e "$TMP/hijacked" ]'
  mkdir -p "$TMP/каталог"; cp "$CONSUMER" "$TMP/каталог/c.py"
  bash "$TOOL" allow cyr-consumer TEST_API_KEY "$PY" "$TMP/каталог/c.py" >/dev/null 2>&1
  LC_ALL=C bash "$TOOL" run cyr-consumer "$FAKE_VALUE" >"$TMP/cyr.out" 2>&1 || true
  check "non-ASCII script path works under LC_ALL=C" 'grep -q "^match=" "$TMP/cyr.out"'
  # Wrong key in the store, the right one in sops's default place and in SOPS_AGE_KEY:
  # sops must not pick either up, so the consumer must not run.
  mkdir -p "$TMP/home/.config/sops/age"
  mv "$B_STORE/age-key.txt" "$TMP/key.moved"
  cp "$TMP/key.moved" "$TMP/home/.config/sops/age/keys.txt"
  age-keygen 2>/dev/null | grep '^AGE-SECRET-KEY-' > "$B_STORE/age-key.txt"; chmod 600 "$B_STORE/age-key.txt"
  HOME="$TMP/home" SOPS_AGE_KEY="$(cat "$TMP/key.moved")" bash "$TOOL" run test-consumer "$FAKE_VALUE" >"$TMP/run3.out" 2>&1
  RUN3_RC=$?
  check "wrong store key: sops ignores ~/.config/sops/age/keys.txt and SOPS_AGE_KEY, consumer does not run" '[ "$RUN3_RC" != 0 ] && ! grep -q "^match=" "$TMP/run3.out" && ! grep -q "файла нет" "$TMP/run3.out"'
  rm -f "$B_STORE/age-key.txt"
  check "recovery recipient decrypts the secret" 'SOPS_AGE_KEY="$REC_KEY" sops --disable-version-check --config /dev/null decrypt --extract "[\"TEST_API_KEY\"]" "$B_STORE/vault/TEST_API_KEY.sops.json" 2>/dev/null | grep -qx "$FAKE_VALUE"'
  mv "$TMP/key.moved" "$B_STORE/age-key.txt"
  bash "$TOOL" add TEST_API_KEY --from-fd 3 3<<<"new-value" >/dev/null 2>&1
  check ".bak holds the previous value, the live file the new one" 'SOPS_AGE_KEY="$REC_KEY" sops --disable-version-check --config /dev/null decrypt --extract "[\"TEST_API_KEY\"]" "$B_STORE/vault/TEST_API_KEY.sops.json.bak" 2>/dev/null | grep -qx "$FAKE_VALUE" && SOPS_AGE_KEY="$REC_KEY" sops --disable-version-check --config /dev/null decrypt --extract "[\"TEST_API_KEY\"]" "$B_STORE/vault/TEST_API_KEY.sops.json" 2>/dev/null | grep -qx "new-value"'
  # add-recipient on a store made without a recovery recipient: the recovery key
  # then opens a secret stored before it was added.
  C_STORE="$TMP/c-store"
  IWE_SECRETS_DIR="$C_STORE" bash "$TOOL" init >/dev/null 2>&1
  IWE_SECRETS_DIR="$C_STORE" bash "$TOOL" add LATE_KEY --from-fd 3 3<<<"late-value" >/dev/null 2>&1
  check "add-recipient re-encrypts an existing secret for the recovery key" 'IWE_SECRETS_DIR="$C_STORE" bash "$TOOL" add-recipient "$REC_PUB" >/dev/null 2>&1 && SOPS_AGE_KEY="$REC_KEY" sops --disable-version-check --config /dev/null decrypt --extract "[\"LATE_KEY\"]" "$C_STORE/vault/LATE_KEY.sops.json" 2>/dev/null | grep -qx "late-value"'
  IWE_SECRETS_DIR="$C_STORE" bash "$TOOL" add LATE_KEY --from-fd 3 3<<<"later-value" >/dev/null 2>&1
  check "add after add-recipient encrypts for the recovery key too" 'SOPS_AGE_KEY="$REC_KEY" sops --disable-version-check --config /dev/null decrypt --extract "[\"LATE_KEY\"]" "$C_STORE/vault/LATE_KEY.sops.json" 2>/dev/null | grep -qx "later-value"'
  check "after add-recipient the store key still opens the secret" 'SOPS_AGE_KEY="$(cat "$C_STORE/age-key.txt")" sops --disable-version-check --config /dev/null decrypt --extract "[\"LATE_KEY\"]" "$C_STORE/vault/LATE_KEY.sops.json" 2>/dev/null | grep -qx "later-value"'
  check "a .bak rotated by add-recipient opens with the recovery key" 'SOPS_AGE_KEY="$REC_KEY" sops --disable-version-check --config /dev/null decrypt --input-type json --output-type json --extract "[\"LATE_KEY\"]" "$C_STORE/vault/LATE_KEY.sops.json.bak" 2>/dev/null | grep -qx "late-value"'
  check "doctor after add-recipient: recovery present, all files consistent" 'IWE_SECRETS_DIR="$C_STORE" bash "$TOOL" doctor >"$TMP/cdoc.out" 2>&1 && grep -q "второй получатель есть" "$TMP/cdoc.out"'
  bash "$TOOL" doctor >"$TMP/doctor.out" 2>&1 || true
  check "doctor reports the file key honestly" 'grep -q "уровень А выполнен частично" "$TMP/doctor.out"'
  check "list shows names only" 'bash "$TOOL" list >"$TMP/list.out" 2>&1 && grep -q "test-consumer -> TEST_API_KEY" "$TMP/list.out" && ! grep -q "$FAKE_VALUE\|new-value" "$TMP/list.out"'
fi

echo "passed: $PASS, failed: $FAIL$([ "$SKIP" = 1 ] && echo ", part B skipped")"
[ "$FAIL" -eq 0 ]
