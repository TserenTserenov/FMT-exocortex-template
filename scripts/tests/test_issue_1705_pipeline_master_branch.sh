#!/usr/bin/env bash
# Issue #1705 (remainder): day-open-pipeline.sh hard-coded the branch `main` in
# about ten places. A governance repo whose default branch is `master` broke
# them: the fast-forward of the shared copy, the Sunday "week closed?" guard
# (it failed closed with exit 8), the input freshness self-heal and the
# version check. The branch now comes from origin/HEAD, as in #1713.
#
# Real local repositories, production code extracted from the pipeline
# (running the whole pipeline would render plans and send notifications).
# ROOT may be overridden to run the same checks against another tree.
set -uo pipefail

ROOT="${TEST_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
PIPELINE="$ROOT/scripts/day-open-pipeline.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail=0
pass() { echo "  PASS: $*"; }
fail_test() { echo "  FAIL: $*" >&2; fail=1; }

g() { git -c user.email=t@t -c user.name=t -c init.defaultBranch=master "$@"; }

# --- Fixture: origin on master (origin/HEAD -> master), a clone and a peer ---
g init -q --bare "$TMP/origin.git"
g -C "$TMP/origin.git" symbolic-ref HEAD refs/heads/master
g clone -q "$TMP/origin.git" "$TMP/peer" 2>/dev/null
g -C "$TMP/peer" checkout -q -b master
mkdir -p "$TMP/peer/current" "$TMP/peer/docs"
printf 'base\n' > "$TMP/peer/current/priorities.yaml"
printf '# registry\n' > "$TMP/peer/docs/WP-REGISTRY.md"
g -C "$TMP/peer" add -A
g -C "$TMP/peer" commit -qm base
g -C "$TMP/peer" push -q origin master
g clone -q "$TMP/origin.git" "$TMP/gov"
GOV="$TMP/gov"
[ "$(git -C "$GOV" symbolic-ref refs/remotes/origin/HEAD)" = "refs/remotes/origin/master" ] \
    || { echo "fixture: origin/HEAD is not master" >&2; exit 2; }
git -C "$GOV" rev-parse --verify --quiet refs/remotes/origin/main >/dev/null \
    && { echo "fixture: origin/main must not exist" >&2; exit 2; }

# Peer publishes a newer state: fresh inputs and the closed week's report.
printf 'fresh\n' > "$TMP/peer/current/priorities.yaml"
printf '# report\n' > "$TMP/peer/current/WeekReport W50 2026-12-07.md"
g -C "$TMP/peer" add -A
g -C "$TMP/peer" commit -qm "peer: week close"
g -C "$TMP/peer" push -q origin master
PEER_TIP="$(git -C "$TMP/peer" rev-parse HEAD)"

# --- Production pieces of the pipeline ---
helpers="$TMP/helpers.sh"
{
    echo 'set -uo pipefail'
    awk '/^day_open_[a-z_]*\(\) \{$/ {on=1} on {print} on && /^\}$/ {on=0}' "$PIPELINE"
    awk '/^portable_date_field\(\) \{$/ {on=1} on {print} on && /^\}$/ {on=0}' "$PIPELINE"
    echo 'tg_notify() { printf "%s\n" "$1" >> "$TG_LOG"; }'
    echo '[ -f "$SCRIPT_HOME/lib/week-label.sh" ] && . "$SCRIPT_HOME/lib/week-label.sh"'
    grep '^GOV_BRANCH=' "$PIPELINE" || true
} > "$helpers"

# From "TARGET_DOW=" to the "fi" that closes the guard (after its "proceeding" line).
week_guard="$(awk '/^TARGET_DOW=\$\(portable_date_field/ {on=1} on {print} on && /already closed/ {last=1} on && last && /^fi$/ {exit}' "$PIPELINE")"
freshness="$(awk '/^for _f_rel in current\/priorities.yaml/ {on=1} on {print} on && /^done$/ {exit}' "$PIPELINE")"
[ -n "$week_guard" ] || fail_test "week-closed guard block not found in the pipeline"
[ -n "$freshness" ] || fail_test "input freshness block not found in the pipeline"

# run_piece <body>: the helpers, then body, in the governance repo's environment.
run_piece() {
    (cd "$TMP" && env SCRIPT_HOME="$ROOT/scripts" DS_STRATEGY="$GOV" TG_LOG="$TMP/tg.log" \
        DAY_OPEN_STATE_DIR="$TMP/state" IWE="$TMP" IWE_TZ="" \
        bash -c ". \"$helpers\"
$1")
}

# 1. The default branch is read from origin/HEAD.
got="$(run_piece 'day_open_default_branch "$DS_STRATEGY"' 2>/dev/null)"
[ "$got" = "master" ] && pass "default branch resolved from origin/HEAD: master" \
    || fail_test "default branch: '$got' (expected master)"

# 2. Fast-forward of the shared copy with the default arguments (as step 6 calls it).
run_piece 'day_open_fast_forward "$DS_STRATEGY"' >/dev/null 2>&1
[ "$(git -C "$GOV" rev-parse HEAD)" = "$PEER_TIP" ] \
    && pass "shared copy fast-forwarded to origin/master" \
    || fail_test "shared copy not fast-forwarded on a master repo"

# 3. Sunday after 23:00, the closed week is found on origin/master (no exit 8).
# Local copy behind: the report exists only on origin.
git -C "$GOV" reset -q --hard "${PEER_TIP}~1" 2>/dev/null || true
: > "$TMP/tg.log"
out="$(run_piece 'date() { if [ "$*" = "+%H" ]; then echo 23; else command date "$@"; fi; }
FORCE=false; DATE=2026-12-13
'"$week_guard" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q "already closed"; then
    pass "week-closed guard finds the report on origin/master"
else
    fail_test "week-closed guard on master: exit $rc, output: $out"
fi

# 4. Input freshness self-heal reads origin/master.
printf 'stale\n' > "$GOV/current/priorities.yaml"
run_piece "$freshness" >/dev/null 2>&1
[ "$(cat "$GOV/current/priorities.yaml")" = "fresh" ] \
    && pass "input freshness refreshed priorities.yaml from origin/master" \
    || fail_test "priorities.yaml not refreshed from origin/master: $(cat "$GOV/current/priorities.yaml")"

# 5. The version check compares against the branch the pipeline passes.
if grep -q -- '--upstream "origin/${GOV_BRANCH}"' "$PIPELINE"; then
    PY="$(bash "$ROOT/scripts/lib/find-python3.sh" --stdlib-only 2>/dev/null)" || PY=""
    if [ -z "$PY" ]; then
        fail_test "no python3 for the version check"
    else
        cat > "$TMP/DayPlan.md" <<'EOF'
<details>
<summary><b>Требует внимания</b></summary>

</details>
EOF
        "$PY" "$ROOT/scripts/day-open-version-check-patch.py" --dayplan "$TMP/DayPlan.md" \
            --repo "$GOV" --upstream origin/master >/dev/null 2>&1
        grep -q "отстал от общего репозитория на 1" "$TMP/DayPlan.md" \
            && pass "version check counts commits behind origin/master" \
            || fail_test "version check did not report the copy behind origin/master"
    fi
else
    fail_test "pipeline does not pass the default branch to the version check"
fi

# 6. No hard-coded main left in the pipeline's git commands.
left="$(grep -nE '(origin/main|heads/main|origin main)' "$PIPELINE" | grep -vE '^[0-9]+:[[:space:]]*#' || true)"
[ -z "$left" ] && pass "no hard-coded main in git commands" \
    || fail_test "hard-coded main left: $left"

[ "$fail" -eq 0 ] && echo "issue #1705 pipeline master branch: all checks passed"
exit "$fail"
