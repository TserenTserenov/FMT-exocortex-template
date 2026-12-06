#!/bin/bash
# routing: executor=script  deterministic=true  skill=consent  optimization_priority=1
# see DP.SC.159, DP.ROLE.059
# iwe-consent.sh
# WP-253 Block 2 Phase 0.6 — opt-in / opt-out / status for learning.tracking_consent.
# WP-602 F16 (06.12.2026): a refusal is kept as a row, as in the bot (aist_bot db/queries/consent.py).
#
# Usage:
#   iwe-consent.sh status                 # show the current consent
#   iwe-consent.sh opt-in [scope1,scope2] # default: stage_evaluation; restores a revoked data_analysis grant
#   iwe-consent.sh opt-out                # refusal: opt_in=FALSE, data_analysis grant revoked
#   iwe-consent.sh revoke                 # revoke everything: opt_in=FALSE, empty scope, all grants revoked
#
# Neither opt-out nor revoke deletes the row: a subscription counts as consent (pilot
# decision 06.12.2026), and without a «no» row a subscriber who refused would be
# counted again. The refusal row holds only account_id and «no», no personal data.
#
# Env:
#   IWE_OWNER_ORY_UUID                  — account_id (required)
#   DATABASE_URL_CONSENT_WRITER         — preferred (migrations 113, 322)
#   DATABASE_URL_LEARNING_DIRECT        — fallback

set -euo pipefail

ACTION="${1:-status}"
SCOPE="${2:-stage_evaluation}"

if [ -z "${IWE_OWNER_ORY_UUID:-}" ]; then
  echo "ERROR: IWE_OWNER_ORY_UUID env var required" >&2
  exit 2
fi
# The id goes into SQL text: accept only a UUID.
if ! [[ "$IWE_OWNER_ORY_UUID" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]; then
  echo "ERROR: IWE_OWNER_ORY_UUID is not a UUID" >&2
  exit 2
fi

URL="${DATABASE_URL_CONSENT_WRITER:-${DATABASE_URL_LEARNING_DIRECT:-}}"

if [ -z "$URL" ]; then
  echo "ERROR: DATABASE_URL_CONSENT_WRITER or DATABASE_URL_LEARNING_DIRECT required" >&2
  exit 2
fi

case "$ACTION" in
  status)
    psql "$URL" --quiet -c "SELECT account_id, opt_in, scope, opted_at FROM learning.tracking_consent WHERE account_id = '${IWE_OWNER_ORY_UUID}'::uuid;"
    ;;
  opt-in)
    if ! [[ "$SCOPE" =~ ^[a-z_]+(,[a-z_]+)*$ ]]; then
      echo "ERROR: scope must be comma-separated names of [a-z_]" >&2
      exit 2
    fi
    SCOPE_ARR=$(echo "$SCOPE" | tr ',' '|' | awk -F'|' '{for(i=1;i<=NF;i++) printf "'\''%s'\''%s", $i, (i<NF?",":"")}')
    # Opting in again also restores the person's own data_analysis grant revoked by an
    # earlier opt-out: the stage evaluator reads that grant (consent_writer may UPDATE it,
    # migration 322, but not INSERT a new one).
    psql "$URL" --quiet -v ON_ERROR_STOP=1 --single-transaction <<SQL
UPDATE learning.consent_grant
   SET granted = TRUE, revoked_at = NULL
 WHERE account_id = '${IWE_OWNER_ORY_UUID}'::uuid AND scope = 'data_analysis'
   AND (NOT granted OR revoked_at IS NOT NULL);
INSERT INTO learning.tracking_consent (account_id, opt_in, scope)
VALUES ('${IWE_OWNER_ORY_UUID}'::uuid, TRUE, ARRAY[${SCOPE_ARR}])
ON CONFLICT (account_id) DO UPDATE
SET opt_in = TRUE, scope = EXCLUDED.scope, opted_at = NOW();
SQL
    ACTIVE_GRANTS=$(psql "$URL" -X -A -t -v ON_ERROR_STOP=1 -c "SELECT count(*) FROM learning.consent_grant WHERE account_id = '${IWE_OWNER_ORY_UUID}'::uuid AND scope = 'data_analysis' AND granted AND revoked_at IS NULL;")
    if [ "$ACTIVE_GRANTS" = "0" ]; then
      echo "[consent] согласия на анализ данных нет — для расчёта ступени дайте его в боте (/consent) или через платформу"
    fi
    echo "[consent] opt-in OK: scope=[${SCOPE}]"
    ;;
  opt-out)
    # Same as the bot's opt_out_consent: one transaction, the refusal row is kept.
    psql "$URL" --quiet -v ON_ERROR_STOP=1 --single-transaction <<SQL
UPDATE learning.consent_grant
   SET granted = FALSE, revoked_at = NOW()
 WHERE account_id = '${IWE_OWNER_ORY_UUID}'::uuid AND scope = 'data_analysis'
   AND granted = TRUE AND revoked_at IS NULL;
INSERT INTO learning.tracking_consent (account_id, opt_in, scope, opted_at)
VALUES ('${IWE_OWNER_ORY_UUID}'::uuid, FALSE, '{}'::text[], NOW())
ON CONFLICT (account_id) DO UPDATE
SET opt_in = FALSE,
    opted_at = COALESCE(learning.tracking_consent.opted_at, EXCLUDED.opted_at);
SQL
    echo "[consent] opt-out OK (отказ сохранён строкой; согласие на анализ данных снято)"
    ;;
  revoke)
    # Same as the bot's revoke_consent: every grant revoked, the refusal row is kept.
    psql "$URL" --quiet -v ON_ERROR_STOP=1 --single-transaction <<SQL
UPDATE learning.consent_grant
   SET granted = FALSE, revoked_at = NOW()
 WHERE account_id = '${IWE_OWNER_ORY_UUID}'::uuid AND granted = TRUE;
INSERT INTO learning.tracking_consent (account_id, opt_in, scope, opted_at)
VALUES ('${IWE_OWNER_ORY_UUID}'::uuid, FALSE, '{}'::text[], NOW())
ON CONFLICT (account_id) DO UPDATE
SET opt_in = FALSE, scope = '{}'::text[],
    opted_at = COALESCE(learning.tracking_consent.opted_at, EXCLUDED.opted_at);
SQL
    echo "[consent] revoke OK (все согласия сняты; сохранена только отметка «нет» без данных)"
    ;;
  *)
    echo "ERROR: unknown action '$ACTION'. Use: status | opt-in [scope] | opt-out | revoke" >&2
    exit 1
    ;;
esac
