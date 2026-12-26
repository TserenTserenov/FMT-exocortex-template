#!/usr/bin/env bash
# test_template_hygiene_checks.sh — проверки check-copy-pairs.sh и
# check-shipped-config-secrets.sh ловят то, ради чего написаны
# (WP-7, чистка шаблона 2026-11-01).
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

fail=0
pass() { echo "  ✓ $1"; }
fail() { echo "  ✗ $1"; fail=1; }

expect() {
    local label="$1" want_rc="$2" want_text="$3"; shift 3
    local out rc
    out=$("$@" 2>&1); rc=$?
    if [ "$rc" -eq "$want_rc" ] && printf '%s' "$out" | grep -qF -- "$want_text"; then
        pass "$label"
    else
        fail "$label (код $rc, ожидался $want_rc; вывод: $out)"
    fi
}

echo "--- check-copy-pairs.sh ---"
expect "настоящий шаблон: все пары совпадают" 0 "PASS:" \
    bash "$ROOT/scripts/check-copy-pairs.sh" "$ROOT"

# Минимальная копия шаблона: только файлы из списка пар.
FMT="$TMP/fmt"
pairs=$(awk '/^PAIRS=\(/{f=1; next} f && /^\)/{exit} f' "$ROOT/scripts/check-copy-pairs.sh" | tr -d ' "')
while IFS='|' read -r orig copy; do
    [ -z "$orig" ] && continue
    mkdir -p "$FMT/$(dirname "$orig")" "$FMT/$(dirname "$copy")"
    cp "$ROOT/$orig" "$FMT/$orig"
    cp "$ROOT/$copy" "$FMT/$copy"
done <<< "$pairs"
expect "копия шаблона: пары совпадают" 0 "PASS:" \
    bash "$ROOT/scripts/check-copy-pairs.sh" "$FMT"

printf '\n# local edit\n' >> "$FMT/seed/strategy/scripts/isolate-push.sh"
expect "разошедшаяся копия без пометки SNAPSHOT поймана" 1 "seed/strategy/scripts/isolate-push.sh разошёлся" \
    bash "$ROOT/scripts/check-copy-pairs.sh" "$FMT"
cp "$ROOT/scripts/isolate-push.sh" "$FMT/seed/strategy/scripts/isolate-push.sh"

rm "$FMT/.claude/lib/find-python3.sh"
expect "пропавший файл пары пойман" 1 "одного из файлов нет" \
    bash "$ROOT/scripts/check-copy-pairs.sh" "$FMT"
cp "$ROOT/.claude/lib/find-python3.sh" "$FMT/.claude/lib/find-python3.sh"

mkdir -p "$FMT/roles/demo"
cp "$ROOT/scripts/install-hooks.sh" "$FMT/roles/demo/install-hooks.sh"
expect "новая незарегистрированная копия поймана" 1 "roles/demo/install-hooks.sh побайтово совпадает" \
    bash "$ROOT/scripts/check-copy-pairs.sh" "$FMT"
rm -r "$FMT/roles/demo"

mkdir -p "$FMT/scripts/tests"
cp "$ROOT/scripts/install-hooks.sh" "$FMT/scripts/tests/fixture-copy.sh"
expect "одинаковые файлы в тестах не считаются копиями" 0 "PASS:" \
    bash "$ROOT/scripts/check-copy-pairs.sh" "$FMT"

echo "--- check-shipped-config-secrets.sh ---"
expect "настоящий шаблон: настройки чистые" 0 "PASS:" \
    bash "$ROOT/scripts/check-shipped-config-secrets.sh" "$ROOT"

CFG="$TMP/cfg"
mkdir -p "$CFG/extensions" "$CFG/.claude"
printf '{"mcpServers": {"iwe-knowledge": {"type": "http", "url": "https://mcp.aisystant.com/mcp"}}}\n' > "$CFG/.mcp.json"
printf '{"mcpServers": {}}\n' > "$CFG/extensions/mcp-user.json"
printf '{"hooks": {}}\n' > "$CFG/.claude/settings.json"
expect "чистые настройки проходят" 0 "PASS: 3 файл" \
    bash "$ROOT/scripts/check-shipped-config-secrets.sh" "$CFG"

cp "$CFG/.mcp.json" "$CFG/.mcp.json.clean"
printf '{"mcpServers": {"ext-railway": {"command": "{{HOME_DIR}}/.secrets/mcp-railway.sh"}}}\n' > "$CFG/.mcp.json"
expect "заготовка пути к секретам в .mcp.json поймана (прежний railway)" 1 "FAIL: .mcp.json" \
    bash "$ROOT/scripts/check-shipped-config-secrets.sh" "$CFG"
mv "$CFG/.mcp.json.clean" "$CFG/.mcp.json"

printf '{"mcpServers": {"x": {"command": "/Users/someone/bin/x.sh"}}}\n' > "$CFG/extensions/extra.json"
expect "личная папка macOS в extensions/*.json поймана" 1 "FAIL: extensions/extra.json" \
    bash "$ROOT/scripts/check-shipped-config-secrets.sh" "$CFG"
rm "$CFG/extensions/extra.json"
printf '{"mcpServers": {"x": {"command": "/home/someone/bin/x.sh"}}}\n' > "$CFG/extensions/extra.json"
expect "личная папка Linux в extensions/*.json поймана" 1 "FAIL: extensions/extra.json" \
    bash "$ROOT/scripts/check-shipped-config-secrets.sh" "$CFG"
rm "$CFG/extensions/extra.json"

printf '{"mcpServers": {"x": {"command": "{{HOME_DIR}}/.secrets/x.sh"}}}\n' > "$CFG/extensions/mcp-x.json.sample"
expect "образцы *.sample не проверяются" 0 "PASS:" \
    bash "$ROOT/scripts/check-shipped-config-secrets.sh" "$CFG"

echo "--- check-personal-contacts.sh ---"
# Contacts are assembled from parts so that this file does not trip the check itself.
CONTACTS="$TMP/contacts"
mkdir -p "$CONTACTS"
PERSON_MAIL="ivan.petrov""@""mail.ru"
PERSON_PHONE="+7"" 916 000-11-22"

expect_contacts() {
    # $1: label, $2: exit code, $3: expected text, $4: file name, $5: file content
    printf '%s\n' "$5" > "$CONTACTS/$4"
    expect "$1" "$2" "$3" bash "$ROOT/scripts/check-personal-contacts.sh" "$CONTACTS"
    rm "$CONTACTS/$4"
}
expect "настоящий шаблон без контактов людей" 0 "PASS:" \
    bash "$ROOT/scripts/check-personal-contacts.sh" "$ROOT"
expect_contacts "почта человека поймана" 1 "probe.yaml:1" probe.yaml "owner: $PERSON_MAIL"
expect_contacts "телефон пойман в файле без расширения" 1 "probe:1" probe "call $PERSON_PHONE"
expect_contacts "телефон с восьмёркой пойман" 1 "probe.md:1" probe.md "call 8""9160001122"
expect_contacts "телефон с +7 вплотную к букве пойман" 1 "probe.md:1" probe.md "${PERSON_PHONE}x"
expect_contacts "телефон с +7 вплотную к русской букве пойман" 1 "probe.md:1" probe.md "тел${PERSON_PHONE}доб"
expect_contacts "телефон с +7 вплотную к подчёркиванию пойман" 1 "probe.md:1" probe.md "_${PERSON_PHONE}_"
expect_contacts "телефон с +7 сразу после буквы и подчёркивания пойман" 1 "probe.md:2" probe.md \
    "text"$'\n'"tel_${PERSON_PHONE}"
expect_contacts "телефон с +7 сразу после цифры пойман" 1 "probe.md:1" probe.md "1${PERSON_PHONE}"
expect_contacts "телефон с +7 перед двоеточием пойман" 1 "probe.md:1" probe.md "${PERSON_PHONE}: Ivan"
expect_contacts "длинное число — не телефон" 0 "PASS:" probe.md "id 1289160001122345"
expect_contacts "лишняя цифра после +7 — не телефон" 0 "PASS:" probe.md "${PERSON_PHONE}3"
expect_contacts "цифры внутри хеша — не телефон" 0 "PASS:" probe.md "a89160001122f"
expect "недоступная папка — ошибка, а не «чисто»" 2 "ERROR:" \
    bash "$ROOT/scripts/check-personal-contacts.sh" "$TMP/no-such-dir"
expect_contacts "личная почта рядом со служебной поймана" 1 "probe.md:1" probe.md \
    "support@system-school.ru, $PERSON_MAIL"
expect_contacts "служебные и вымышленные адреса проходят" 0 "PASS:" probe.md \
    "support@system-school.ru git@github.com user@example.com x@host.invalid"
printf '%s\n' "$PERSON_MAIL" > "$CONTACTS/probe.md"
if bash "$ROOT/scripts/check-personal-contacts.sh" "$CONTACTS" 2>&1 | grep -qF "$PERSON_MAIL"; then
    fail "сам контакт попал в вывод проверки"
else
    pass "сам контакт в вывод не попадает"
fi

exit "$fail"
