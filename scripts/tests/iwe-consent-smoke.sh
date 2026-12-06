#!/usr/bin/env bash
# Smoke test for scripts/iwe-consent.sh (WP-602 F16): a refusal is kept as a row.
# Needs a local Postgres (psql, createdb, dropdb); without one it prints SKIP and exits 0.
set -euo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/iwe-consent.sh"
DB="iwe_consent_smoke_$$"

if ! command -v createdb >/dev/null 2>&1 || ! createdb "$DB" 2>/dev/null; then
  echo "SKIP: local Postgres is not available"
  exit 0
fi
trap 'dropdb --if-exists "$DB" >/dev/null 2>&1 || true' EXIT

URL="postgresql:///$DB"
q() { psql "$URL" -X -A -t -v ON_ERROR_STOP=1 -c "$1"; }
uuid() { printf '%08d-0000-4000-8000-%012d' "$1" "$1"; }
fail() { echo "FAIL: $*" >&2; exit 1; }
run() {
  env -u DATABASE_URL_CONSENT_WRITER DATABASE_URL_LEARNING_DIRECT="$URL" \
    IWE_OWNER_ORY_UUID="$1" bash "$SCRIPT" "${@:2}" >/dev/null
}

q "CREATE SCHEMA learning;
   CREATE TABLE learning.tracking_consent (
     account_id uuid PRIMARY KEY, opt_in boolean NOT NULL,
     scope text[] NOT NULL DEFAULT '{}', opted_at timestamptz DEFAULT now());
   CREATE TABLE learning.consent_grant (
     account_id uuid NOT NULL, scope text NOT NULL, granted boolean NOT NULL,
     consent_version text NOT NULL DEFAULT 'v1', revoked_at timestamptz);" >/dev/null

# 1. opt-out without any prior row must still leave a refusal row (the old UPDATE left nothing).
A=$(uuid 1)
run "$A" opt-out
[ "$(q "SELECT opt_in FROM learning.tracking_consent WHERE account_id = '$A'")" = "f" ] \
  || fail "opt-out without a prior row left no refusal"

# 2. opt-out revokes the active data_analysis grant and keeps other scopes.
B=$(uuid 2)
q "INSERT INTO learning.tracking_consent VALUES ('$B', true, '{stage_evaluation}');
   INSERT INTO learning.consent_grant (account_id, scope, granted) VALUES
     ('$B', 'data_analysis', true), ('$B', 'text_analysis', true);" >/dev/null
run "$B" opt-out
[ "$(q "SELECT opt_in FROM learning.tracking_consent WHERE account_id = '$B'")" = "f" ] \
  || fail "opt-out did not set opt_in=false"
[ "$(q "SELECT count(*) FROM learning.consent_grant WHERE account_id = '$B' AND scope = 'data_analysis' AND revoked_at IS NOT NULL AND NOT granted")" = "1" ] \
  || fail "opt-out did not revoke data_analysis"
[ "$(q "SELECT count(*) FROM learning.consent_grant WHERE account_id = '$B' AND scope = 'text_analysis' AND granted AND revoked_at IS NULL")" = "1" ] \
  || fail "opt-out touched another scope"

# 3. revoke keeps the row (no delete), empties the scope and revokes every grant.
C=$(uuid 3)
q "INSERT INTO learning.tracking_consent VALUES ('$C', true, '{stage_evaluation}');
   INSERT INTO learning.consent_grant (account_id, scope, granted) VALUES
     ('$C', 'data_analysis', true), ('$C', 'text_analysis', true);" >/dev/null
run "$C" revoke
[ "$(q "SELECT opt_in || ':' || cardinality(scope) FROM learning.tracking_consent WHERE account_id = '$C'")" = "false:0" ] \
  || fail "revoke did not keep a refusal row with an empty scope"
[ "$(q "SELECT count(*) FROM learning.consent_grant WHERE account_id = '$C' AND (granted OR revoked_at IS NULL)")" = "0" ] \
  || fail "revoke left an active grant"

# 4. revoke without a prior row also leaves a refusal row.
D=$(uuid 4)
run "$D" revoke
[ "$(q "SELECT opt_in FROM learning.tracking_consent WHERE account_id = '$D'")" = "f" ] \
  || fail "revoke without a prior row left no refusal"

# 5. A malformed account id is rejected before any SQL, with its own message.
if out=$(env -u DATABASE_URL_CONSENT_WRITER DATABASE_URL_LEARNING_DIRECT="$URL" \
    IWE_OWNER_ORY_UUID="not-a-uuid' OR true --" bash "$SCRIPT" opt-out 2>&1); then
  fail "a malformed account id was accepted"
fi
case "$out" in *"not a UUID"*) ;; *) fail "malformed id rejected for another reason: $out" ;; esac

# 6. A malformed opt-in scope is rejected before any SQL.
if out=$(env -u DATABASE_URL_CONSENT_WRITER DATABASE_URL_LEARNING_DIRECT="$URL" \
    IWE_OWNER_ORY_UUID="$(uuid 6)" bash "$SCRIPT" opt-in "x'], ARRAY['y" 2>&1); then
  fail "a malformed scope was accepted"
fi
case "$out" in *"scope must be"*) ;; *) fail "malformed scope rejected for another reason: $out" ;; esac

# 7. opt-out then opt-in restores the person's data_analysis grant (the stage evaluator
#    reads it), and opt-out keeps the first consent date.
E=$(uuid 7)
q "INSERT INTO learning.tracking_consent VALUES ('$E', true, '{stage_evaluation}', '2026-01-01');
   INSERT INTO learning.consent_grant (account_id, scope, granted) VALUES ('$E', 'data_analysis', true);" >/dev/null
run "$E" opt-out
[ "$(q "SELECT opted_at::date FROM learning.tracking_consent WHERE account_id = '$E'")" = "2026-01-01" ] \
  || fail "opt-out overwrote the first consent date"
run "$E" opt-in
[ "$(q "SELECT count(*) FROM learning.consent_grant WHERE account_id = '$E' AND scope = 'data_analysis' AND granted AND revoked_at IS NULL")" = "1" ] \
  || fail "opt-in did not restore the data_analysis grant"
[ "$(q "SELECT opt_in FROM learning.tracking_consent WHERE account_id = '$E'")" = "t" ] \
  || fail "opt-in did not set opt_in=true"

echo "OK: iwe-consent smoke (7 cases)"
