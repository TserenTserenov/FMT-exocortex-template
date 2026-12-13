#!/usr/bin/env bash
# test_iwe_secret.sh - tests for scripts/iwe-secret.sh (WP-529 F290 stage 2).
#
# Part A runs everywhere: refusals happen before sops is called (a fake sops on
# PATH records any call). Part B needs real sops (>= 3.10) and age on PATH and is
# reported as skipped otherwise: store, issue, isolation, tamper, recovery.
#
# Usage: bash scripts/tests/test_iwe_secret.sh
# Exit: 0 all executed checks passed, 1 a check failed.

set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOL="$HERE/../iwe-secret.sh"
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
names = sorted(k for k in os.environ if k not in ("PWD", "SHLVL", "_"))
ok = os.environ.get("TEST_API_KEY") == sys.argv[1]
print("names=" + ",".join(names))
print("match=" + ("yes" if ok else "no"))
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
printf '# consumer\tsecret\tinterpreter\tscript\tsha256\n' > "$A_STORE/inventory.tsv"
: > "$A_STORE/vault/TEST_API_KEY.sops.json"
runA() { PATH="$FAKEBIN:$PATH" IWE_SECRETS_DIR="$A_STORE" bash "$TOOL" "$@" >"$TMP/out" 2>&1; echo $?; }

check "unknown consumer is refused (3)" '[ "$(runA run test-consumer x)" = 3 ]'
check "bad consumer name is refused" '[ "$(runA run "../x")" = 3 ]'
check "relative interpreter refused by allow" '[ "$(runA allow test-consumer TEST_API_KEY python3 "$CONSUMER")" = 3 ]'
check "shell -c style interpreter (env) refused by allow" '[ "$(runA allow test-consumer TEST_API_KEY "$(command -v env)" "$CONSUMER")" = 3 ]'
ln -s "$CONSUMER" "$TMP/link.py"
check "symlinked script refused by allow" '[ "$(runA allow test-consumer TEST_API_KEY "$PY" "$TMP/link.py")" = 3 ]'
check "allow records the consumer" '[ "$(runA allow test-consumer TEST_API_KEY "$PY" "$CONSUMER")" = 0 ] && grep -q "^test-consumer	TEST_API_KEY	" "$A_STORE/inventory.tsv"'
check "argument with shell metacharacters refused" '[ "$(runA run test-consumer "a;id")" = 3 ]'
cp "$CONSUMER" "$TMP/consumer.bak"; echo "# changed" >> "$CONSUMER"
check "changed script refused (hash)" '[ "$(runA run test-consumer x)" = 3 ] && grep -q "изменился" "$TMP/out"'
cp "$TMP/consumer.bak" "$CONSUMER"
chmod 755 "$A_STORE"
check "store with mode 755 refused" '[ "$(runA run test-consumer x)" = 3 ]'
chmod 700 "$A_STORE"
check "add with an empty file descriptor is refused" '[ "$(PATH="$FAKEBIN:$PATH" IWE_SECRETS_DIR="$A_STORE" bash "$TOOL" add TEST_API_KEY --from-fd 3 3</dev/null >"$TMP/out" 2>&1; echo $?)" = 3 ]'
check "lowercase secret name refused" '[ "$(runA add test_key --from-fd 3)" = 3 ]'
check "no command prints a value (no show/get subcommand)" '[ "$(runA show TEST_API_KEY)" = 2 ] && [ "$(runA get TEST_API_KEY)" = 2 ]'
check "refused runs never asked sops to decrypt or encrypt" '[ ! -f "$TMP/sops-calls" ] || ! grep -Eq "exec-env|exec-file|decrypt|encrypt" "$TMP/sops-calls"'

echo "== B: real sops and age"
SV=$(sops --version --disable-version-check 2>/dev/null | awk '/^sops /{print $2; exit}')
if ! command -v age >/dev/null 2>&1 || ! command -v age-keygen >/dev/null 2>&1 || [ -z "$SV" ]; then
  SKIP=1; echo "  skipped: sops >= 3.10 and age are not on PATH"
else
  B_STORE="$TMP/b-store"
  export IWE_SECRETS_DIR="$B_STORE" IWE_SECRET_KEY_BACKEND=file
  REC_KEY=$(age-keygen 2>/dev/null | grep '^AGE-SECRET-KEY-')
  REC_PUB=$(printf '%s\n' "$REC_KEY" | age-keygen -y)
  check "init creates the store with mode 700" 'bash "$TOOL" init --recovery-recipient "$REC_PUB" >/dev/null 2>&1 && [ "$(stat -c %a "$B_STORE" 2>/dev/null || stat -f %Lp "$B_STORE")" = 700 ]'
  check "init refuses a second time" '! bash "$TOOL" init >/dev/null 2>&1'
  check "add stores from a file descriptor" 'bash "$TOOL" add TEST_API_KEY --from-fd 3 3<<<"$FAKE_VALUE" >"$TMP/add.out" 2>&1'
  check "value is not in the encrypted file" '! grep -q "$FAKE_VALUE" "$B_STORE/vault/TEST_API_KEY.sops.json"'
  check "value is not in the add output" '! grep -q "$FAKE_VALUE" "$TMP/add.out"'
  bash "$TOOL" allow test-consumer TEST_API_KEY "$PY" "$CONSUMER" >/dev/null 2>&1
  bash "$TOOL" run test-consumer "$FAKE_VALUE" >"$TMP/run.out" 2>"$TMP/run.err" || true
  check "consumer gets the right value" 'grep -q "^match=yes" "$TMP/run.out"'
  check "consumer sees only its secret plus HOME, LANG, TZ" 'grep -qx "names=HOME,LANG,TEST_API_KEY,TZ" "$TMP/run.out"'
  bash "$TOOL" add OTHER_API_KEY --from-fd 3 3<<<"other-value" >/dev/null 2>&1
  bash "$TOOL" run test-consumer "$FAKE_VALUE" >"$TMP/run2.out" 2>&1 || true
  check "a second stored secret is not given to this consumer" '! grep -q OTHER_API_KEY "$TMP/run2.out"'
  check "run does not print the value on stderr" '! grep -q "$FAKE_VALUE" "$TMP/run.err"'
  mv "$B_STORE/age-key.txt" "$TMP/key.moved"
  check "no key: run refuses, no fallback" '! bash "$TOOL" run test-consumer "$FAKE_VALUE" >"$TMP/run3.out" 2>&1 && ! grep -q "^match=" "$TMP/run3.out"'
  check "recovery recipient decrypts the secret" 'SOPS_AGE_KEY="$REC_KEY" sops --disable-version-check --config /dev/null decrypt --extract "[\"TEST_API_KEY\"]" "$B_STORE/vault/TEST_API_KEY.sops.json" 2>/dev/null | grep -qx "$FAKE_VALUE"'
  mv "$TMP/key.moved" "$B_STORE/age-key.txt"
  check "add keeps the previous version as .bak" 'bash "$TOOL" add TEST_API_KEY --from-fd 3 3<<<"new-value" >/dev/null 2>&1 && [ -f "$B_STORE/vault/TEST_API_KEY.sops.json.bak" ]'
  bash "$TOOL" doctor >"$TMP/doctor.out" 2>&1 || true
  check "doctor reports the file key honestly" 'grep -q "уровень А выполнен частично" "$TMP/doctor.out"'
  check "list shows names only" 'bash "$TOOL" list >"$TMP/list.out" 2>&1 && grep -q "test-consumer -> TEST_API_KEY" "$TMP/list.out" && ! grep -q "$FAKE_VALUE\|new-value" "$TMP/list.out"'
fi

echo "passed: $PASS, failed: $FAIL$([ "$SKIP" = 1 ] && echo ", part B skipped")"
[ "$FAIL" -eq 0 ]
