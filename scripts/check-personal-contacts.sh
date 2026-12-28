#!/usr/bin/env bash
# routing: utility  deterministic=true
#
# check-personal-contacts.sh — no person's e-mail or phone number in any text file of a tree
# (WP-526 Ф17, pilot decision 2026-12-25; rules: PACK-digital-platform DP.M.643 §4а, 1 and 7).
#
# Allowed: service mailboxes with no person behind them and placeholder domains. CI logs are
# public, so only "path:line" is printed, never the contact itself.
# Phones: Russian mobile numbers only (+7 9…, 8 9…); foreign and landline numbers are not detected.
#
# Usage: bash scripts/check-personal-contacts.sh [DIR]
# Exit codes: 0 clean · 1 contacts found · 2 cannot scan

set -uo pipefail

ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

EMAIL_RE='[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}'
PHONE_REST_RE='[ (-]*9[0-9]{2}[ )-]*[0-9]{3}[ -]?[0-9]{2}[ -]?[0-9]{2}'
# A letter or "_" may touch a "+7" number on either side: a false alarm inside a token is cheaper
# than a missed contact. A bare 8 is common inside hashes and ids, so that form must stand alone.
PHONE_PLUS7_RE="\\+7${PHONE_REST_RE}(\\b|[[:alpha:]_])"
PHONE_8_RE="\\b8${PHONE_REST_RE}\\b"
SERVICE_MAILBOX_RE=':(git|tok|noreply|no-reply|support|info|security|hello)@[^:@]+$'
PLACEHOLDER_DOMAIN_RE='@([a-z0-9-]+\.)*(example|invalid|test|local|example\.(com|org|net|ru)|(a|t|ex|domain|company)\.com|users\.noreply\.github\.com|ep-xyz\.neon\.tech)$'

if ! cd "$ROOT"; then
    echo "ERROR: папка $ROOT недоступна" >&2
    exit 2
fi
found=$(grep -rnIoE --exclude-dir=.git --exclude-dir=.backups \
    --exclude-dir=.iwe-runtime --exclude-dir=node_modules -e "$EMAIL_RE" \
    -e "$PHONE_PLUS7_RE" -e "$PHONE_8_RE" .)
rc=$?
if [ "$rc" -gt 1 ]; then
    echo "ERROR: не удалось прочитать $ROOT целиком" >&2
    exit 2
fi

hits=$(printf '%s\n' "$found" | grep -viE -e "$SERVICE_MAILBOX_RE" -e "$PLACEHOLDER_DOMAIN_RE" \
    | sed -nE 's/^\.\/(.*:[0-9]+):[^:]*$/\1/p' | sort -u)
if [ -n "$hits" ]; then
    echo "FAIL: почта или телефон человека (сам контакт не печатается):"
    printf '%s\n' "$hits" | sed 's/^/  /'
    exit 1
fi
echo "PASS: почты и телефонов людей нет"
