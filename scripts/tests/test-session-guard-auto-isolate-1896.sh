#!/usr/bin/env bash
# Regression for issue #1896: with the default freeze (governance repo + workspace root) a WP
# session opened from the workspace root could not commit to the governance repo: plain open
# was refused and --isolate isolated the root, which does not contain the separate governance
# repository. open now goes to the governance repo and isolates it itself.
# Every case checks the exit code and, where the canon is involved, that the canonical
# governance checkout stays clean. Temp-only, no network.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
fail=0
pass() { echo "  ✅ PASS: $*"; }
fail_test() { echo "  ❌ FAIL: $*" >&2; fail=1; }
check() { # $1 = description; rest = test command
    local d=$1; shift
    if "$@"; then pass "$d"; else fail_test "$d (rc=$rc) $out"; fi
}

# Workspace: root repo (with its own origin) holding the template clone; the governance repo
# DS-strategy is a separate repo with its own origin. Built once per case.
build_ws() { # $1 = case dir
    local ws="$1/IWE"
    mkdir -p "$ws/FMT-exocortex-template"
    git init -q -b main "$ws"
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
    mkdir -p "$ws/DS-strategy/inbox/WP-1" "$ws/DS-strategy/inbox/WP-2"
    printf -- '---\nwp: 1\nhypothesis_relation: tests\n---\n# WP-1\n' > "$ws/DS-strategy/inbox/WP-1/WP-1.md"
    printf -- '---\nwp: 2\nhypothesis_relation: tests\n---\n# WP-2\n' > "$ws/DS-strategy/inbox/WP-2/WP-2.md"
    git -C "$ws/DS-strategy" add inbox && git -C "$ws/DS-strategy" commit -q -m seed
    git -C "$ws/DS-strategy" branch -M main
    git -C "$ws/DS-strategy" push -q origin main 2>/dev/null
    git -C "$ws/DS-strategy" remote set-head origin main 2>/dev/null
    printf '%s\n' "$ws"
}

# guard <cwd> [VAR=value ...] -- <guard arguments>. Output in $out, code in $rc.
# The conversation id is $CONV (one per case unless a case changes it).
guard() {
    local cwd=$1; shift
    local extra=()
    while [ "$1" != -- ]; do extra+=("$1"); shift; done
    shift
    out=$(cd "$cwd" && env -u IWE_ROOT -u IWE_WORKSPACE -u IWE_SCRIPTS -u IWE_FROZEN_CANONICAL_PATH \
        -u IWE_SESSION_ID -u IWE_GOVERNANCE_REPO IWE_ROOT="$WS" HOME="$CASE/home" IWE_AGENT=claude-code \
        CLAUDE_CODE_SESSION_ID="$CONV" ${extra[@]+"${extra[@]}"} \
        bash "$WS/FMT-exocortex-template/scripts/session-guard.sh" "$@" 2>&1)
    rc=$?
}
wt_of() { printf '%s\n' "$out" | sed -n 's/.*"worktree_path": "\([^"]*\)".*/\1/p' | tail -1; }
common_dir() { (cd "$1" && realpath "$(git rev-parse --git-common-dir)"); }
is_gov_copy() { [ -n "$1" ] && [ "$(common_dir "$1")" = "$(realpath "$WS/DS-strategy/.git")" ]; }
canon_clean() { [ -z "$(git -C "$WS/DS-strategy" status --porcelain)" ]; }
sem_count() { find "$WS/.iwe-runtime/sessions" -maxdepth 1 -name 'claude-code-*.open' 2>/dev/null | wc -l | tr -d ' '; }
copy_count() { find "$WS/.iwe-runtime/isolated-worktrees" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' '; }
noticed() { case "$out" in *"открываю для него отдельную копию сам"*) return 0 ;; esac; return 1; }

new_case() { CASE="$TMP/$1"; CONV="conv-$1"; mkdir -p "$CASE/home"; WS=$(build_ws "$CASE"); }

# 1. From the workspace root: the governance repo is isolated, not the root.
new_case root
guard "$WS" -- open --wp WP-1 --agent claude-code --task t --slug c1
wt=$(wt_of)
check "root: open isolates the governance repo" eval '[ "$rc" -eq 0 ] && is_gov_copy "$wt"'
check "root: says it isolated by itself" noticed
check "root: canonical governance checkout untouched" canon_clean

# 2. Re-entry from the same conversation, same WP and slug: the same copy, no new semaphore.
sems=$(sem_count)
guard "$WS" -- open --wp WP-1 --agent claude-code --task t --slug c1
check "re-entry: same copy, no second semaphore, canon clean" \
    eval '[ "$rc" -eq 0 ] && [ "$(wt_of)" = "$wt" ] && [ "$(sem_count)" = "$sems" ] && canon_clean'

# 2b. Same WP and slug from another conversation: not re-entry, a fresh copy, canon clean.
CONV=conv-other
guard "$WS" -- open --wp WP-1 --agent claude-code --task t --slug c1
check "other conversation: its own copy, canon clean" \
    eval '[ "$rc" -eq 0 ] && is_gov_copy "$(wt_of)" && [ "$(wt_of)" != "$wt" ] && canon_clean'

# 2c. A stable session id reused for another WP is refused, the first session is unchanged.
new_case stable
guard "$WS" IWE_SESSION_ID=fixedid1 -- open --wp WP-1 --agent claude-code --task t --slug a
first_rc=$rc
guard "$WS" IWE_SESSION_ID=fixedid1 -- open --wp WP-2 --agent claude-code --task t --slug b
check "stable id, other WP: refused, first session keeps WP-1" \
    eval '[ "$first_rc" -eq 0 ] && [ "$rc" -ne 0 ] && grep -qx "wp: WP-1" "$WS/.iwe-runtime/sessions/claude-code-fixedid1.open"'

# 3. From the canonical governance checkout: isolated too.
new_case gov
guard "$WS/DS-strategy" -- open --wp WP-1 --agent claude-code --task t --slug c3
check "governance checkout: isolated" eval '[ "$rc" -eq 0 ] && is_gov_copy "$(wt_of)" && canon_clean'

# 4. From another repository inside the root: old behaviour (plain open), no auto-isolation.
new_case other
git init -q -b main "$WS/other" && git -C "$WS/other" commit -q --allow-empty -m o
guard "$WS/other" -- open --wp WP-1 --agent claude-code --task t --slug c4
check "other repo: plain open, no copy" eval '[ "$rc" -eq 0 ] && ! noticed && [ -z "$(wt_of)" ] && [ "$(sem_count)" = 1 ]'

# 5. --canonical-owner from the root: no isolation, one session.
new_case owner
guard "$WS" -- open --wp WP-1 --agent claude-code --task t --slug c5 --canonical-owner test-reason
check "--canonical-owner: no copy, one session" eval '[ "$rc" -eq 0 ] && [ -z "$(wt_of)" ] && [ "$(sem_count)" = 1 ]'

# 6. Explicit --isolate from the root keeps isolating the root (unchanged).
new_case explicit
guard "$WS" -- open --wp WP-1 --agent claude-code --task t --slug c6 --isolate
wt=$(wt_of)
check "explicit --isolate: root isolated as before" \
    eval '[ "$rc" -eq 0 ] && [ -n "$wt" ] && [ "$(common_dir "$wt")" = "$(realpath "$WS/.git")" ]'

# 7. Dirty canonical governance checkout: the change stays, the copy starts from origin.
new_case dirty
printf 'local edit\n' >> "$WS/DS-strategy/inbox/WP-1/WP-1.md"
guard "$WS" -- open --wp WP-1 --agent claude-code --task t --slug c7
wt=$(wt_of)
check "dirty checkout: opened, local change kept, copy from origin" \
    eval '[ "$rc" -eq 0 ] && is_gov_copy "$wt" && grep -q "local edit" "$WS/DS-strategy/inbox/WP-1/WP-1.md" && ! grep -q "local edit" "$wt/inbox/WP-1/WP-1.md"'

# 7b. Re-entry while the canon is dirty: the same copy, the canon's change untouched.
guard "$WS" -- open --wp WP-1 --agent claude-code --task t --slug c7
check "dirty checkout, re-entry: same copy, change kept" \
    eval '[ "$rc" -eq 0 ] && [ "$(wt_of)" = "$wt" ] && grep -q "local edit" "$WS/DS-strategy/inbox/WP-1/WP-1.md"'

# 7c. --force from another conversation does not ride on an isolated session into the canon.
CONV=conv-forcer
guard "$WS" -- open --wp WP-1 --agent claude-code --task t --slug c7 --force
check "--force next to an isolated session: refused, no canonical session" \
    eval '[ "$rc" -ne 0 ] && ! grep -lq "^governance_worktree: $WS/DS-strategy\$" "$WS"/.iwe-runtime/sessions/claude-code-*.open'

# 8. Unreachable origin: refused, no semaphore, says why.
new_case offline
git -C "$WS/DS-strategy" remote set-url origin "$CASE/missing.git"
guard "$WS" -- open --wp WP-1 --agent claude-code --task t --slug c8
check "unreachable origin: refused, no semaphore" eval '[ "$rc" -ne 0 ] && [ "$(sem_count)" = 0 ]'
check "unreachable origin: says origin is unavailable" eval 'case "$out" in *"недоступен"*) true ;; *) false ;; esac'

# 9. Housekeeping from the root: unchanged, no governance copy.
new_case hk
guard "$WS" -- open --housekeeping day-close --agent claude-code
check "housekeeping: opened without a copy" eval '[ "$rc" -eq 0 ] && ! noticed && [ -z "$(wt_of)" ]'

# 10. --force from the root: the plain freeze refusal, no copy.
new_case force
guard "$WS" -- open --wp WP-1 --agent claude-code --task t --slug c10 --force
check "--force: freeze refusal kept, no copy" eval '[ "$rc" -ne 0 ] && ! noticed && [ "$(copy_count)" = 0 ]'

# 11. From inside an isolated copy: not moved, no new copy.
new_case store
guard "$WS" -- open --wp WP-1 --agent claude-code --task t --slug c11a
wt=$(wt_of)
copies=$(copy_count)
guard "$wt" -- open --wp WP-2 --agent claude-code --task t --slug c11b
check "isolated copy: no auto-isolation, no new copy" eval '[ -n "$wt" ] && [ "$rc" -eq 0 ] && ! noticed && [ "$(copy_count)" = "$copies" ]'

# 12. Freeze switched off (IWE_FROZEN_CANONICAL_PATH empty): plain open, no copy.
new_case nofreeze
guard "$WS" IWE_FROZEN_CANONICAL_PATH= -- open --wp WP-1 --agent claude-code --task t --slug c12
check "no freeze: plain open, no copy" eval '[ "$rc" -eq 0 ] && ! noticed && [ "$(copy_count)" = 0 ]'

# 13. Freeze on the governance repo only: from the root the governance repo is still isolated.
new_case govonly
guard "$WS" IWE_FROZEN_CANONICAL_PATH="$WS/DS-strategy" -- open --wp WP-1 --agent claude-code --task t --slug c13
check "governance-only freeze: isolated from the root" eval '[ "$rc" -eq 0 ] && is_gov_copy "$(wt_of)" && canon_clean'

# 14. Workspace root that is not a git repository: the governance repo is isolated.
new_case nogitroot
mv "$WS/.git" "$CASE/root-git-moved"
guard "$WS" -- open --wp WP-1 --agent claude-code --task t --slug c14
check "non-git root: governance repo isolated, canon clean" eval '[ "$rc" -eq 0 ] && is_gov_copy "$(wt_of)" && canon_clean'

exit "$fail"
