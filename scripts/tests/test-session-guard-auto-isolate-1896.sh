#!/usr/bin/env bash
# Regression for issue #1896: with the default freeze (governance repo + workspace root) a WP
# session opened from the workspace root could not commit to the governance repo: plain open
# was refused and --isolate isolated the root, which does not contain the separate governance
# repository. open now goes to the governance repo and isolates it itself. Covered: open from
# the root, from the canonical governance checkout, from another repository, --canonical-owner,
# explicit --isolate, a dirty governance checkout, re-entry, and an unreachable origin.
# Temp-only, no network.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
fail=0
pass() { echo "  ✅ PASS: $*"; }
fail_test() { echo "  ❌ FAIL: $*" >&2; fail=1; }

# Workspace: root repo with the template clone; governance repo DS-strategy is a separate repo
# with its own origin. Built once per case so cases do not see each other's state.
build_ws() { # $1 = case dir
    local ws="$1/IWE"
    mkdir -p "$ws"
    git init -q -b main "$ws"
    mkdir -p "$ws/FMT-exocortex-template"
    cp -R "$ROOT/scripts" "$ws/FMT-exocortex-template/"
    cp "$ROOT/update-manifest.json" "$ws/FMT-exocortex-template/"
    printf 'DS-strategy/\n.iwe-runtime/\nFMT-exocortex-template/\nother/\n' > "$ws/.gitignore"
    git -C "$ws" add .gitignore && git -C "$ws" commit -q -m root
    git init -q --bare -b main "$1/root-origin.git"
    git -C "$ws" remote add origin "$1/root-origin.git"
    git -C "$ws" push -q origin main 2>/dev/null
    git -C "$ws" remote set-head origin main 2>/dev/null
    git init -q --bare -b main "$1/gov-origin.git"
    git clone -q "$1/gov-origin.git" "$ws/DS-strategy" 2>/dev/null
    mkdir -p "$ws/DS-strategy/inbox/WP-1"
    printf -- '---\nwp: 1\nhypothesis_relation: tests\n---\n# WP-1\n' > "$ws/DS-strategy/inbox/WP-1/WP-1.md"
    git -C "$ws/DS-strategy" add inbox && git -C "$ws/DS-strategy" commit -q -m seed
    git -C "$ws/DS-strategy" branch -M main
    git -C "$ws/DS-strategy" push -q origin main 2>/dev/null
    git -C "$ws/DS-strategy" remote set-head origin main 2>/dev/null
    printf '%s\n' "$ws"
}

guard() { # $1 = cwd; rest = guard arguments. Output in $out, code in $rc.
    local cwd=$1; shift
    out=$(cd "$cwd" && env -u IWE_ROOT -u IWE_WORKSPACE -u IWE_SCRIPTS -u IWE_FROZEN_CANONICAL_PATH \
        -u IWE_SESSION_ID -u IWE_GOVERNANCE_REPO IWE_ROOT="$WS" HOME="$CASE/home" IWE_AGENT=claude-code \
        CLAUDE_CODE_SESSION_ID="conv-$RANDOM" bash "$WS/FMT-exocortex-template/scripts/session-guard.sh" "$@" 2>&1)
    rc=$?
}
wt_of() { printf '%s\n' "$out" | sed -n 's/.*"worktree_path": "\([^"]*\)".*/\1/p' | tail -1; }
common_dir() { (cd "$1" && realpath "$(git rev-parse --git-common-dir)"); }

new_case() { CASE="$TMP/$1"; mkdir -p "$CASE/home"; WS=$(build_ws "$CASE"); }

# 1. From the workspace root: the governance repo is isolated, not the root.
new_case root
guard "$WS" open --wp WP-1 --agent claude-code --task t --slug c1
wt=$(wt_of)
if [ "$rc" -eq 0 ] && [ -n "$wt" ] && [ "$(common_dir "$wt")" = "$(realpath "$WS/DS-strategy/.git")" ]; then
    pass "root: open isolates the governance repo"
else
    fail_test "root: rc=$rc wt=$wt out=$out"
fi
case "$out" in *"открываю для него отдельную копию сам"*) pass "root: says it isolated by itself" ;; *) fail_test "root: no notice" ;; esac
[ -z "$(git -C "$WS/DS-strategy" status --porcelain)" ] && pass "root: canonical governance checkout untouched" || fail_test "root: canonical checkout dirty"

# 2. Re-entry of the live session (same WP and slug) keeps its semaphore and opens no
#    second copy, as the freeze block allows (same rule as the author's guard).
sems_before=$(ls "$WS/.iwe-runtime/sessions/"claude-code-*.open 2>/dev/null)
copies_before=$(ls -d "$WS/.iwe-runtime/isolated-worktrees/"*/ 2>/dev/null | wc -l)
guard "$WS" open --wp WP-1 --agent claude-code --task t --slug c1
copies_after=$(ls -d "$WS/.iwe-runtime/isolated-worktrees/"*/ 2>/dev/null | wc -l)
first_kept=true
for s in $sems_before; do [ -f "$s" ] || first_kept=false; done
if [ "$rc" -eq 0 ] && [ "$copies_after" -eq "$copies_before" ] && $first_kept && [ -z "$(wt_of)" ]; then
    pass "re-entry: semaphore kept, no second copy"
else
    fail_test "re-entry: rc=$rc copies $copies_before->$copies_after kept=$first_kept out=$out"
fi

# 3. From the canonical governance checkout: isolated too.
new_case gov
guard "$WS/DS-strategy" open --wp WP-1 --agent claude-code --task t --slug c3
wt=$(wt_of)
[ "$rc" -eq 0 ] && [ -n "$wt" ] && [ "$(common_dir "$wt")" = "$(realpath "$WS/DS-strategy/.git")" ] \
    && pass "governance checkout: isolated" || fail_test "governance checkout: rc=$rc out=$out"

# 4. From another repository inside the root: old behaviour, no auto-isolation.
new_case other
git init -q -b main "$WS/other" && git -C "$WS/other" commit -q --allow-empty -m o
guard "$WS/other" open --wp WP-1 --agent claude-code --task t --slug c4
case "$out" in *"открываю для него отдельную копию сам"*) fail_test "other repo: auto-isolated ($out)" ;; *) pass "other repo: not auto-isolated (rc $rc)" ;; esac

# 5. --canonical-owner from the root: no isolation, the owner path stays.
new_case owner
guard "$WS" open --wp WP-1 --agent claude-code --task t --slug c5 --canonical-owner test-reason
if [ -z "$(wt_of)" ]; then pass "--canonical-owner: no isolated copy (rc $rc)"; else fail_test "--canonical-owner: isolated anyway: $out"; fi

# 6. Explicit --isolate from the root keeps isolating the root (unchanged).
new_case explicit
guard "$WS" open --wp WP-1 --agent claude-code --task t --slug c6 --isolate
wt=$(wt_of)
if [ -n "$wt" ] && [ "$(common_dir "$wt")" = "$(realpath "$WS/.git")" ]; then
    pass "explicit --isolate: root isolated as before"
else
    fail_test "explicit --isolate: rc=$rc wt=$wt out=$out"
fi

# 7. Dirty canonical governance checkout: the uncommitted change stays where it was.
new_case dirty
printf 'local edit\n' >> "$WS/DS-strategy/inbox/WP-1/WP-1.md"
guard "$WS" open --wp WP-1 --agent claude-code --task t --slug c7
grep -q 'local edit' "$WS/DS-strategy/inbox/WP-1/WP-1.md" && pass "dirty checkout: local change kept (rc $rc)" || fail_test "dirty checkout: local change lost"
wt=$(wt_of)
[ -z "$wt" ] || ! grep -q 'local edit' "$wt/inbox/WP-1/WP-1.md" && pass "dirty checkout: copy starts from origin" || fail_test "dirty checkout: change leaked into the copy"

# 8. Unreachable origin: refused, no semaphore, an offline hint.
new_case offline
git -C "$WS/DS-strategy" remote set-url origin "$CASE/missing.git"
guard "$WS" open --wp WP-1 --agent claude-code --task t --slug c8
if [ "$rc" -ne 0 ] && ! ls "$WS/.iwe-runtime/sessions/"*.open >/dev/null 2>&1; then
    pass "unreachable origin: refused, no open semaphore"
else
    fail_test "unreachable origin: rc=$rc out=$out"
fi
case "$out" in *"недоступен"*) pass "unreachable origin: says origin is unavailable" ;; *) fail_test "unreachable origin: no reason: $out" ;; esac

# 9. Housekeeping from the root: unchanged, no governance copy (exits before the WP open).
new_case hk
guard "$WS" open --housekeeping day-close --agent claude-code
case "$out" in *"открываю для него отдельную копию сам"*) fail_test "housekeeping: auto-isolated ($out)" ;; *)
    [ "$rc" -eq 0 ] && [ -z "$(wt_of)" ] && pass "housekeeping: no auto-isolation" || fail_test "housekeeping: rc=$rc out=$out" ;; esac

# 10. --force from the root: the old freeze refusal, no auto-isolation.
new_case force
guard "$WS" open --wp WP-1 --agent claude-code --task t --slug c10 --force
case "$out" in *"открываю для него отдельную копию сам"*) fail_test "--force: auto-isolated ($out)" ;; *)
    [ "$rc" -ne 0 ] && [ -z "$(wt_of)" ] && pass "--force: plain freeze refusal kept" || fail_test "--force: rc=$rc out=$out" ;; esac

# 11. From inside another session's isolated copy: not moved, no new governance copy.
new_case store
guard "$WS" open --wp WP-1 --agent claude-code --task t --slug c11a
wt=$(wt_of)
if [ -n "$wt" ]; then
    guard "$wt" open --wp WP-1 --agent claude-code --task t --slug c11b
    case "$out" in *"открываю для него отдельную копию сам"*) fail_test "store: auto-isolated from an isolated copy ($out)" ;; *) pass "store: no auto-isolation from an isolated copy (rc $rc)" ;; esac
else
    fail_test "store: setup copy missing: $out"
fi

exit "$fail"
