#!/usr/bin/env bash
# #1803/#1806 (WP-529 F289): scripts/wp-inbox.sh refuses to mark a request letter
# when $governance/scripts/wp-inbox-decision.py is missing (fail closed), but the
# helper lived only in seed/ and reached new installs only. update.sh now delivers
# it through apply_governance_script_policy(), the content-based policy whose
# general cases (historical release replaced after a backup, authored copy kept)
# test-update-edge-cases.sh T49 covers. This test proves the wiring and runs the
# policy on the real helper: absent, already current, a user's own committed edit.
# Temp-only, no network. Bash 3.2 compatible.
set -uo pipefail

SELF_DIR="$(cd "$(dirname "$0")/../../setup" && pwd)"
REPO_ROOT="$(dirname "$SELF_DIR")"
UPDATE_SH="$REPO_ROOT/update.sh"
REL="scripts/wp-inbox-decision.py"
SEED="$REPO_ROOT/seed/strategy/$REL"

FAILS=0
ok()   { echo "  ✅ PASS: $1"; }
fail() { echo "  ❌ FAIL: $1" >&2; FAILS=$((FAILS + 1)); }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FUNCS="$TMP/funcs.sh"
for fn in hash_file atomic_copy_executable memory_record_size_ok memory_record_put memory_record_get \
    memory_old_hash remember_memory_deployed memory_reason_text memory_copy_verdict saving_cp_command \
    backup_governance_script_before_overwrite apply_governance_script_policy; do
  awk -v sig="$fn() {" '$0 == sig {found=1} found {print} found && /^}$/ {exit}' "$UPDATE_SH" >> "$FUNCS"
  grep -q "^$fn() {" "$FUNCS" || { echo "FATAL: cannot extract $fn" >&2; exit 2; }
done

# run_policy WORKSPACE → RC, OUT (globals as update.sh's top level sets them)
run_policy() {
  OUT=$(SCRIPT_DIR="$REPO_ROOT" WORKSPACE_DIR="$1" EFFECTIVE_GOVERNANCE_REPO=DS-test \
        MEMORY_DEPLOYED_RECORD="$1/.memory-deployed.tsv" \
        bash -c '. "$1"; GOVSCRIPT_BACKUP_RUN=""; GOVSCRIPT_ADDED=(); GOVSCRIPT_REPLACED=(); GOVSCRIPT_KEPT=()
                 apply_governance_script_policy "$2"' _ "$FUNCS" "$REL" 2>&1); RC=$?
}
new_governance() {  # NAME → WS; a governance repo with a scripts/ folder
  WS="$TMP/$1"; mkdir -p "$WS/DS-test/scripts"
  git -C "$WS/DS-test" init -q 2>/dev/null
}

echo "== the helper is part of the delivered payload and wired into the upgrade"
[ -f "$SEED" ] && [ -x "$SEED" ] && ok "seed copy exists and is executable" || fail "seed helper missing or not executable"
grep -q "\"path\": \"seed/strategy/$REL\"" "$REPO_ROOT/update-manifest.json" \
  && ok "update-manifest.json lists it (with a checksum)" || fail "not in update-manifest.json"
# The call must sit in the same block as the other governance scripts, which
# run_post_apply_backfills_or_die runs on every update path.
awk '/^run_post_apply_backfills_or_die\(\) \{$/ {f=1} f && /^}$/ {exit} f' "$UPDATE_SH" \
  | grep -q "apply_governance_script_policy \"$REL\"" \
  && ok "run_post_apply_backfills_or_die calls apply_governance_script_policy for it" \
  || fail "the upgrade chain never delivers $REL"

echo "== absent → delivered, executable, identical to the seed"
new_governance absent
run_policy "$WS"
[ "$RC" -eq 0 ] && ok "exit 0" || fail "exit $RC: $OUT"
[ -x "$WS/DS-test/$REL" ] && cmp -s "$SEED" "$WS/DS-test/$REL" \
  && ok "delivered as an executable copy of the seed" || fail "not delivered: $OUT"

echo "== already current → left as is, no backup"
new_governance current
cp -p "$SEED" "$WS/DS-test/$REL"
run_policy "$WS"
[ "$RC" -eq 0 ] && ok "exit 0" || fail "exit $RC: $OUT"
[ ! -d "$WS/.backups" ] && ok "no backup for an identical copy" || fail "backup made for an identical copy"

echo "== a user's own committed edit → kept, with a diff pointer"
new_governance edited
{ cat "$SEED"; printf '%s\n' "# my committed edit"; } > "$WS/DS-test/$REL"
git -C "$WS/DS-test" -c user.name=t -c user.email=t@e.invalid add -- "$REL"
git -C "$WS/DS-test" -c user.name=t -c user.email=t@e.invalid commit -q -m "my edit"
run_policy "$WS"
[ "$RC" -ne 0 ] && ok "non-zero exit (reported, the caller goes on)" || fail "exit 0 over a committed user edit"
grep -q "# my committed edit" "$WS/DS-test/$REL" && ok "committed edit untouched" || fail "committed edit overwritten"
printf '%s' "$OUT" | grep -qF "$REL — НЕ обновлён: " && ok "the kept file is named with a reason" || fail "no kept-file message: $OUT"

echo "== no governance repo → skipped without an error"
mkdir -p "$TMP/none"; run_policy "$TMP/none"
[ "$RC" -eq 0 ] && ok "exit 0" || fail "exit $RC: $OUT"
[ ! -e "$TMP/none/DS-test" ] && ok "no directory invented" || fail "created a governance directory"

echo
if [ "$FAILS" -eq 0 ]; then echo "PASS: wp-inbox-decision.py delivery (#1803, WP-529 F289)"; else echo "FAILED: $FAILS check(s)"; exit 1; fi
