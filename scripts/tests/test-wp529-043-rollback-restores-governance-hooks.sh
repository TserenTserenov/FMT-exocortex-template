#!/usr/bin/env bash
# shellcheck disable=SC2034  # the subshells set variables that functions sourced from update.sh read
# WP-529, 0.43 rc.2 rollback row: after a confirmed ROLLBACK to 0.42.2 the governance repository
# kept the candidate's pre-commit/pre-push, which call wp-inbox-close-gate.sh that 0.42.2 does not
# deliver. Contract: a hook the user never edited is replaced with the target release's copy, an
# edited one stays and is named, and the installer of an older release is not handed a flag it
# reads as a path. Drives the real functions of update.sh against a throwaway folder (no network).
# 0.43 code audit, finding install-2: the hooks are returned before Step 6e writes the older release's
# manifest, so a run interrupted after that write leaves the older hooks, and the rerun (which sees no
# rollback any more) has nothing left to restore.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
UPDATE_SH="${UPDATE_SH:-$ROOT/update.sh}"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/iwe-043-rollback-hooks.XXXXXX")
trap 'rm -rf "${TMP:?}"' EXIT

FAILS=0
ok()   { echo "  ok: $1"; }
fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

FUNCS="$TMP/funcs.sh"
for fn in hash_file effective_governance_repo atomic_copy_executable \
  remember_untouched_governance_hooks restore_rolled_back_governance_hooks \
  restore_rollback_hooks_before_manifest backfill_platform_hooks; do
  awk -v signature="$fn() {" '$0 == signature { found=1 } found { print } found && /^}$/ { exit }' \
    "$UPDATE_SH" >> "$FUNCS"
  grep -q "^$fn() {" "$FUNCS" || { echo "FATAL: $fn not found in update.sh" >&2; exit 2; }
done

NEWER_HOOK='#!/bin/sh
exec bash wp-inbox-close-gate.sh'
OLDER_HOOK='#!/bin/sh
exit 0'

# make_install DIR: a template of the newer release and a governance repository wired to its hooks.
make_install() {
  local tpl="$1/FMT-exocortex-template" gov="$1/DS-strategy" hook
  mkdir -p "$tpl/seed/strategy/.githooks" "$tpl/seed/strategy/scripts" "$tpl/scripts" "$gov/.githooks"
  git -C "$gov" init -q
  for hook in pre-commit pre-push; do
    printf '%s\n' "$NEWER_HOOK" > "$tpl/seed/strategy/.githooks/$hook"
    printf '%s\n' "$NEWER_HOOK" > "$gov/.githooks/$hook"
  done
  echo "# newer gate" > "$tpl/scripts/wp-inbox-close-gate.sh"
}

# to_older_release DIR: what apply leaves behind after a rollback.
to_older_release() {
  local tpl="$1/FMT-exocortex-template" hook
  for hook in pre-commit pre-push; do
    printf '%s\n' "$OLDER_HOOK" > "$tpl/seed/strategy/.githooks/$hook"
  done
  rm -f "$tpl/scripts/wp-inbox-close-gate.sh" "$tpl/scripts/governance-hooks-history.sha256"
  # The 0.42.2 installer knows no flags: its first argument is the repository.
  cat > "$tpl/seed/strategy/scripts/install-hooks.sh" <<'EOF'
#!/bin/bash
[ -d "$1/.git" ] || { echo "Not a git repo: $1"; exit 1; }
EOF
}

# rollback DIR [interrupted]: remember, apply the older release, return the hooks (before Step 6e),
# run the hook backfill. With "interrupted" the run stops after Step 6e, and a rerun that sees no
# rollback (the manifest already names the older release) runs the backfill alone.
rollback() (
  # shellcheck disable=SC1090
  . "$FUNCS"
  WORKSPACE_DIR="$1"; SCRIPT_DIR="$1/FMT-exocortex-template"; ROLLBACK_DETECTED=true
  ROLLBACK_UNTOUCHED_HOOKS=""; SECRET_SCAN_GAPS=(); ENV_GOVERNANCE_REPO=DS-strategy
  ROLLBACK_HOOKS_STATE="$SCRIPT_DIR/.rollback-untouched-hooks"
  remember_untouched_governance_hooks
  to_older_release "$1"
  restore_rollback_hooks_before_manifest 2>&1 || exit 1
  if [ "${2:-}" = interrupted ]; then
    ROLLBACK_DETECTED=false; ROLLBACK_UNTOUCHED_HOOKS=""
  fi
  backfill_platform_hooks 2>&1
)

echo "== untouched hooks return to the older release =="
make_install "$TMP/a"
out=$(rollback "$TMP/a"); rc=$?
[ "$rc" -eq 0 ] && ok "backfill succeeds" || fail "rc=$rc: $out"
for hook in pre-commit pre-push; do
  [ "$(cat "$TMP/a/DS-strategy/.githooks/$hook")" = "$OLDER_HOOK" ] && [ -x "$TMP/a/DS-strategy/.githooks/$hook" ] \
    && ok "$hook is the older release's copy, executable" || fail "$hook: $(cat "$TMP/a/DS-strategy/.githooks/$hook")"
done
grep -q 'Not a git repo' <<<"$out" && fail "older installer got the newer flag: $out" || ok "older installer got no unknown flag"

echo "== an edited hook stays and is named =="
make_install "$TMP/b"
echo "# mine" >> "$TMP/b/DS-strategy/.githooks/pre-commit"
out=$(rollback "$TMP/b")
grep -q '^# mine' "$TMP/b/DS-strategy/.githooks/pre-commit" && ok "edited pre-commit untouched" || fail "user edit lost"
grep -q 'pre-commit репозитория управления изменён вами' <<<"$out" && ok "warning names pre-commit and the way out" \
  || fail "no warning: $out"
[ "$(cat "$TMP/b/DS-strategy/.githooks/pre-push")" = "$OLDER_HOOK" ] && ok "untouched pre-push still restored" \
  || fail "pre-push not restored"

echo "== an earlier shipped version counts as untouched =="
make_install "$TMP/c"
printf '#!/bin/sh\n# earlier release\n' > "$TMP/c/DS-strategy/.githooks/pre-push"
( . "$FUNCS"; printf '%s  pre-push\n' "$(hash_file "$TMP/c/DS-strategy/.githooks/pre-push")" ) \
  > "$TMP/c/FMT-exocortex-template/scripts/governance-hooks-history.sha256"
rollback "$TMP/c" >/dev/null
[ "$(cat "$TMP/c/DS-strategy/.githooks/pre-push")" = "$OLDER_HOOK" ] && ok "listed version replaced" \
  || fail "listed version kept"

echo "== no rollback, nothing replaced =="
make_install "$TMP/d"
(
  # shellcheck disable=SC1090
  . "$FUNCS"
  WORKSPACE_DIR="$TMP/d"; SCRIPT_DIR="$TMP/d/FMT-exocortex-template"; ROLLBACK_DETECTED=false
  ROLLBACK_UNTOUCHED_HOOKS=""; SECRET_SCAN_GAPS=(); ENV_GOVERNANCE_REPO=DS-strategy
  to_older_release "$TMP/d"
  backfill_platform_hooks >/dev/null 2>&1
)
[ "$(cat "$TMP/d/DS-strategy/.githooks/pre-push")" = "$NEWER_HOOK" ] && ok "ordinary run keeps the hook" \
  || fail "hook replaced without rollback"

grep -q '^    remember_untouched_governance_hooks$' "$UPDATE_SH" && ok "confirmed rollback remembers hooks before apply" \
  || fail "remember_untouched_governance_hooks is not called at confirmation"

echo "== interrupted after the older manifest is written (audit install-2) =="
make_install "$TMP/e"
out=$(rollback "$TMP/e" interrupted); rc=$?
[ "$rc" -eq 0 ] && ok "rerun backfill succeeds" || fail "rc=$rc: $out"
for hook in pre-commit pre-push; do
  [ "$(cat "$TMP/e/DS-strategy/.githooks/$hook")" = "$OLDER_HOOK" ] \
    && ok "$hook is the older release's copy after the rerun" || fail "$hook kept the newer copy"
done
echo "== interrupted after apply, before the hooks were returned (0.43.1 code audit, P1) =="
make_install "$TMP/f"
# The first run remembers the hooks and applies the older release (seed and history replaced), then stops.
(
  # shellcheck disable=SC1090
  . "$FUNCS"
  WORKSPACE_DIR="$TMP/f"; SCRIPT_DIR="$TMP/f/FMT-exocortex-template"; ENV_GOVERNANCE_REPO=DS-strategy
  ROLLBACK_UNTOUCHED_HOOKS=""; ROLLBACK_HOOKS_STATE="$SCRIPT_DIR/.rollback-untouched-hooks"
  remember_untouched_governance_hooks
  to_older_release "$TMP/f"
)
# The rerun is a rollback again (the manifest was not written) and starts with an empty list.
out=$(
  # shellcheck disable=SC1090
  . "$FUNCS"
  WORKSPACE_DIR="$TMP/f"; SCRIPT_DIR="$TMP/f/FMT-exocortex-template"; ROLLBACK_DETECTED=true
  ROLLBACK_UNTOUCHED_HOOKS=""; SECRET_SCAN_GAPS=(); ENV_GOVERNANCE_REPO=DS-strategy
  ROLLBACK_HOOKS_STATE="$SCRIPT_DIR/.rollback-untouched-hooks"
  remember_untouched_governance_hooks
  restore_rollback_hooks_before_manifest 2>&1 || exit 1
  backfill_platform_hooks 2>&1
); rc=$?
[ "$rc" -eq 0 ] && ok "rerun succeeds" || fail "rc=$rc: $out"
for hook in pre-commit pre-push; do
  [ "$(cat "$TMP/f/DS-strategy/.githooks/$hook")" = "$OLDER_HOOK" ] \
    && ok "$hook is the older release's copy after the rerun" || fail "$hook kept the newer copy"
done
[ ! -e "$TMP/f/FMT-exocortex-template/.rollback-untouched-hooks" ] && ok "the remembered list is removed after the hooks return" \
  || fail "the remembered list stays: $(cat "$TMP/f/FMT-exocortex-template/.rollback-untouched-hooks")"

echo "== a link in place of the temporary list is not written through (0.43.1 code audit on rc.3) =="
make_install "$TMP/g"
echo "mine" > "$TMP/personal.txt"
ln -s "$TMP/personal.txt" "$TMP/g/FMT-exocortex-template/.rollback-untouched-hooks.tmp"
rollback "$TMP/g" >/dev/null
[ "$(cat "$TMP/personal.txt")" = mine ] && ok "the linked file keeps its content" \
  || fail "the linked file was overwritten: $(cat "$TMP/personal.txt")"
[ "$(cat "$TMP/g/DS-strategy/.githooks/pre-push")" = "$OLDER_HOOK" ] && ok "hooks still return" || fail "hooks kept the newer copy"

restore_line=$(grep -n '^if ! restore_rollback_hooks_before_manifest; then$' "$UPDATE_SH" | cut -d: -f1)
# shellcheck disable=SC2016  # the pattern is the literal text of update.sh
manifest_line=$(grep -n '^    cp "$MANIFEST" "$SCRIPT_DIR/update-manifest.json"' "$UPDATE_SH" | tail -1 | cut -d: -f1)
[ -n "$restore_line" ] && [ -n "$manifest_line" ] && [ "$restore_line" -lt "$manifest_line" ] \
  && ok "hooks are returned before Step 6e writes the manifest" \
  || fail "order: restore at line ${restore_line:-none}, manifest at line ${manifest_line:-none}"

echo
if [ "$FAILS" -gt 0 ]; then
  echo "FAILED: $FAILS check(s)"
  exit 1
fi
echo "PASS"
