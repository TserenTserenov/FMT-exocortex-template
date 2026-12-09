#!/usr/bin/env bash
# Issue #1677: day-open-scaffold.sh read the role logs under $HOME/logs as if they
# belonged to whichever installation ran it. Two installations of one user share
# that directory, so the day plan of installation B reported installation A's
# scheduler failure and A's weekly-review status as its own.
#
# Fixture: two workspaces A and B, one shared fake HOME. The launchd units in it
# were rendered for A (IWE_WORKSPACE=A) and A's logs carry a scheduler failure
# and a recovered weekly review. B's day plan must not show any of it; A's must.
# Units naming no installation keep the previous behaviour (logs are read).
# Nothing outside the temp dir is read or written; launchctl is a stub.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
SCRIPT="${SCAFFOLD_UNDER_TEST:-$ROOT/scripts/day-open-scaffold.sh}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FAILS=0
ok()   { echo "  ok: $1"; }
fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }
assert_contains() { case "$2" in *"$3"*) ok "$1" ;; *) fail "$1 (want «$3»; got «$2»)" ;; esac; }
assert_lacks()    { case "$2" in *"$3"*) fail "$1 (unexpected «$3» in «$2»)" ;; *) ok "$1" ;; esac; }

# A non-strategy weekday: the fixture has no day-rhythm config either way.
TODAY=2026-09-26
FAKE_HOME="$TMP/home"
SYNC_LOGS="$FAKE_HOME/logs/synchronizer"
AGENTS="$FAKE_HOME/Library/LaunchAgents"
mkdir -p "$SYNC_LOGS" "$FAKE_HOME/logs/strategist" "$AGENTS" "$TMP/bin"

new_ws() {
  local ws="$TMP/$1/ws"
  mkdir -p "$ws/DS-strategy/current" "$ws/memory"
  ln -s "$ROOT/scripts" "$ws/scripts"
  echo "$ws"
}
WS_A=$(new_ws a)
WS_B=$(new_ws b)

# write_plist LABEL WORKSPACE — a unit as the role installers render it; an empty
# WORKSPACE writes a legacy/hand-made unit that names no installation.
write_plist() {
  local label="$1" ws="$2" env=""
  [ -n "$ws" ] && env="    <key>EnvironmentVariables</key>
    <dict>
        <key>IWE_WORKSPACE</key>
        <string>$ws</string>
    </dict>"
  cat > "$AGENTS/$label.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$label</string>
    <key>StandardOutPath</key>
    <string>$FAKE_HOME/logs/strategist/launchd-$label.log</string>
$env
</dict>
</plist>
EOF
}

# A's evidence in the shared per-user logs.
printf '[%s 06:00:00] [scheduler] WARN: strategist morning failed (rc=1)\n' "$TODAY" > "$SYNC_LOGS/scheduler-$TODAY.log"
printf '%s\tSUCCESS\n' "$TODAY" > "$FAKE_HOME/logs/strategist/week-review-last-status"

cat > "$TMP/bin/launchctl" <<'EOF'
#!/usr/bin/env bash
printf 'PID\tStatus\tLabel\n-\t0\tcom.exocortex.scheduler\n-\t1\tcom.strategist.weekreview\n'
EOF
chmod +x "$TMP/bin/launchctl"

scaffold() {
  env -i PATH="$TMP/bin:$PATH" HOME="$FAKE_HOME" IWE_ROOT="$1" IWE_WORKSPACE="$1" \
    IWE_GOVERNANCE_REPO=DS-strategy DAY_OPEN_FORCE_STRATEGY_DAY=1 \
    DAY_OPEN_SCAFFOLD_READ_ONLY=1 bash "$SCRIPT" "$TODAY" 2>/dev/null
}
row() { printf '%s\n' "$1" | grep -F "| $2 |" | head -1; }

echo "== units rendered for installation A"
write_plist com.exocortex.scheduler "$WS_A"
write_plist com.strategist.weekreview "$WS_A"

out=$(scaffold "$WS_B")
sched=$(row "$out" 'Scheduler/триаж')
agents=$(row "$out" 'LaunchAgents')
assert_lacks "B: A's scheduler failure is not B's" "$sched" "🔴"
assert_lacks "B: scheduler row does not cite the shared log" "$sched" "$SYNC_LOGS"
assert_lacks "B: A's weekly-review agent is not listed" "$agents" "com.strategist.weekreview"
assert_contains "B: agents of another installation are named as such" "$agents" "другой установке"

out=$(scaffold "$WS_A")
sched=$(row "$out" 'Scheduler/триаж')
agents=$(row "$out" 'LaunchAgents')
assert_contains "A: its own scheduler failure is red" "$sched" "🔴"
assert_contains "A: the row cites its scheduler log" "$sched" "$SYNC_LOGS/scheduler-$TODAY.log"
assert_contains "A: its weekly-review status file is read" "$agents" "com.strategist.weekreview(exit=1"
assert_contains "A: recovered status comes from the status file" "$agents" "recovered"

echo "== symlinked root of A still counts as A"
ln -s "$WS_A" "$TMP/a-link"
out=$(scaffold "$TMP/a-link")
assert_contains "A via symlink: own scheduler failure is red" "$(row "$out" 'Scheduler/триаж')" "🔴"

echo "== legacy units name no installation: previous behaviour"
write_plist com.exocortex.scheduler ""
write_plist com.strategist.weekreview ""
out=$(scaffold "$WS_B")
assert_contains "legacy: B still reads the per-user scheduler log" "$(row "$out" 'Scheduler/триаж')" "🔴"
assert_contains "legacy: B still checks the agent" "$(row "$out" 'LaunchAgents')" "com.strategist.weekreview(exit=1"

echo
if [ "$FAILS" -eq 0 ]; then echo "PASS"; else echo "FAILED: $FAILS"; exit 1; fi
