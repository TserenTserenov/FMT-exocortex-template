#!/usr/bin/env bash
# Regression test for the light onboarding "new person" predicate (WP-406 Ф40,
# light onboarding v1.0.2): .claude/scripts/light-onboarding-state.sh and the
# branch of .claude/hooks/wp-gate-reminder.sh that uses it.
#
# Cases: fresh workspace -> active; working state (wp-numbers or a WP row in the
# registry) -> inactive, also after deleting `done`; with working state a bare `reset` is
# refused and only `reset --confirm` -> active (issue #1570); `done` -> inactive and clears `force`; the hook injects the
# onboarding reminder only while active and the WP Gate reminder otherwise.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$SCRIPT_DIR/../.."
STATE_SH="$ROOT/.claude/scripts/light-onboarding-state.sh"
HOOK="$ROOT/.claude/hooks/wp-gate-reminder.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FAILED=0
fail() { echo "FAIL: $1"; FAILED=$((FAILED + 1)); }

new_ws() {
    local ws="$TMP/$1"
    mkdir -p "$ws/.claude/scripts" "$ws/.claude/hooks" "$ws/DS-my-strategy/docs"
    cp "$STATE_SH" "$ws/.claude/scripts/"
    cp "$HOOK" "$ws/.claude/hooks/"
    printf '| # | P | Название | Ст | Репо | Бюджет |\n|---|---|---|---|---|---|\n| — | — | — | — | — | — |\n' \
        > "$ws/DS-my-strategy/docs/WP-REGISTRY.md"
    echo "$ws"
}

status_of() { (cd "$1" && env -u IWE_GOVERNANCE_REPO IWE_WORKSPACE="$1" bash .claude/scripts/light-onboarding-state.sh status); }
run_state() { (cd "$1" && env -u IWE_GOVERNANCE_REPO IWE_WORKSPACE="$1" bash .claude/scripts/light-onboarding-state.sh "$2" >/dev/null); }
hook_ctx() {
    printf '{"prompt":"%s"}' "$2" \
        | env -u IWE_GOVERNANCE_REPO -u IWE_WORKSPACE CLAUDE_PROJECT_DIR="$1" bash "$1/.claude/hooks/wp-gate-reminder.sh" \
        | jq -r '.hookSpecificOutput.additionalContext'
}

# 1. Fresh workspace: active, hook leads to /onboarding.
WS=$(new_ws fresh)
[ "$(status_of "$WS")" = active ] || fail "fresh workspace must be active"
hook_ctx "$WS" "Подключилось?" | grep -q "НОВЫЙ ЧЕЛОВЕК" || fail "hook must inject the onboarding reminder on a fresh workspace"
hook_ctx "$WS" "Подключилось?" | grep -q "WP GATE" && fail "hook must not inject WP Gate on a fresh workspace"

# 2. wp-numbers present: inactive, hook gives WP Gate.
WS=$(new_ws numbers)
mkdir -p "$WS/.claude/state/wp-numbers"
[ "$(status_of "$WS")" = inactive ] || fail "wp-numbers must make onboarding inactive"
hook_ctx "$WS" "Что ты умеешь?" | grep -q "WP GATE" || fail "hook must inject WP Gate when work state exists"
# #1871: the reminder names the open command literally, before the first edit.
# shellcheck disable=SC2016
hook_ctx "$WS" "Что ты умеешь?" | grep -qF 'bash "${IWE_SCRIPTS:-$HOME/IWE/scripts}/session-guard.sh" open --wp WP-<номер>' \
    || fail "WP Gate reminder must show the session open command literally (#1871)"
hook_ctx "$WS" "Что ты умеешь?" | grep -q "Перед первой правкой" \
    || fail "WP Gate reminder must ask to open the session before the first edit (#1871)"

# 3. A WP row in the registry: inactive even without wp-numbers.
WS=$(new_ws registry)
printf '| 7 | P2 | Отчёт | 🔄 | DS-my-strategy | 2h |\n' >> "$WS/DS-my-strategy/docs/WP-REGISTRY.md"
[ "$(status_of "$WS")" = inactive ] || fail "a registry row must make onboarding inactive"

# 4. Deleting `done` with work state does not bring onboarding back. Neither does a bare
#    `reset` (issue #1570): it is refused, and the hook keeps the WP Gate reminder;
#    only `reset --confirm` (the person's explicit choice) reactivates it.
run_state "$WS" "done"
rm -f "$WS/.claude/state/light-onboarding-done"
[ "$(status_of "$WS")" = inactive ] || fail "deleting done must not reactivate when work state exists"
rc=0; run_state "$WS" "reset" 2>/dev/null || rc=$?
[ "$rc" -eq 3 ] || fail "reset without --confirm must be refused with exit 3 when work state exists (got $rc)"
[ "$(status_of "$WS")" = inactive ] || fail "reset without --confirm must not reactivate onboarding when work state exists"
[ -e "$WS/.claude/state/light-onboarding-force" ] && fail "a refused reset must not create the force file"
hook_ctx "$WS" "Что дальше?" | grep -q "WP GATE" || fail "after a refused reset the hook must keep the WP Gate reminder"
(cd "$WS" && env -u IWE_GOVERNANCE_REPO IWE_WORKSPACE="$WS" bash .claude/scripts/light-onboarding-state.sh reset --confirm >/dev/null) \
    || fail "reset --confirm must succeed with work state"
[ "$(status_of "$WS")" = active ] || fail "reset --confirm must reactivate onboarding even with work state"
grep -q "Отчёт" "$WS/DS-my-strategy/docs/WP-REGISTRY.md" || fail "reset must not touch the registry"

# 4a. On a fresh install (no work) a bare reset still works, e.g. after `done`.
WS_FRESH=$(new_ws freshreset)
run_state "$WS_FRESH" "done"
run_state "$WS_FRESH" "reset" || fail "reset without work state must succeed"
[ "$(status_of "$WS_FRESH")" = active ] || fail "reset without work state must reactivate onboarding"

# 4b. reset is not pre-approved: it must go through a prompt (issue #1570).
grep -qF 'light-onboarding-state.sh reset' "$ROOT/.claude/settings.json" \
    && fail "reset must not be in the pre-approved commands of .claude/settings.json"

# 5. `done` ends onboarding and clears `force`.
run_state "$WS" "done"
[ "$(status_of "$WS")" = inactive ] || fail "done must make onboarding inactive"
[ -e "$WS/.claude/state/light-onboarding-force" ] && fail "done must remove the force file"

# 6. Fresh workspace after `done`: inactive.
WS=$(new_ws passed)
run_state "$WS" "done"
[ "$(status_of "$WS")" = inactive ] || fail "done on a fresh workspace must make onboarding inactive"

# 7. Day Open trigger keeps its own branch; for a new person it asks to lift onboarding first.
WS=$(new_ws dayopen)
hook_ctx "$WS" "открывай день" | grep -q "DAY OPEN" || fail "day-open trigger must keep its branch"
hook_ctx "$WS" "открывай день" | grep -q "light-onboarding-state.sh done" || fail "day-open for a new person must ask to lift onboarding"
mkdir -p "$WS/.claude/state/wp-numbers"
hook_ctx "$WS" "открывай день" | grep -q "ЛЁГКИЙ ОНБОРДИНГ" && fail "day-open with work state must not mention onboarding"

# 7a. Explicit practicum requests use the same route before and after the light onboarding.
for workspace in "$WS" "$WS_FRESH"; do
    for prompt in "Помоги пройти онбординг S2." "Помоги мне пройти онбординг S3" "Начнём онбординг S2" "Продолжим подготовку к S2" \
        "Помоги мне подготовиться к практикуму S3." "Пройди онбординг практикума" \
        "Помоги мне пройти онбординг на S0" "Помоги мне пройти онбординг на S1" \
        "Помоги мне пройти онбординг на S2" "Помоги мне пройти онбординг на S3" \
        "Помоги мне пройти онбординг на С2" "Помоги пройти онбординг к практикуму S3" \
        "Привет! Помоги мне пройти онбординг S1" "Доброе утро! Помоги пройти онбординг на S2" \
        "Помоги, пожалуйста, пройти онбординг на S2" "Пожалуйста, помоги мне пройти онбординг на S1" \
        "«Помоги мне пройти онбординг на S2»" "Помоги  мне  пройти онбординг на S2" \
        "Давай пройдём онбординг на S2" "Хочу пройти онбординг на S3" "Продолжим подготовку к С1." \
        "Начнём онбординг S0" "Продолжим подготовку к S0" "/onboarding S0" "/onboarding S1" "/practicum-onboarding S2"; do
        hook_ctx "$workspace" "$prompt" | grep -qF '.claude/skills/practicum-onboarding/SKILL.md' \
            || fail "practicum route missing for '$prompt'"
        (export LC_ALL=C; hook_ctx "$workspace" "$prompt") | grep -qF '.claude/skills/practicum-onboarding/SKILL.md' \
            || fail "practicum route missing for '$prompt' under LC_ALL=C"
    done
    for reply in "Хочу закончить черновик письма" "План от 20 декабря у меня есть"; do
        context=$(hook_ctx "$workspace" "$reply")
        case "$context" in
            *"продолжай по навыку practicum-onboarding"*"Для остальных сообщений:"*) ;;
            *) fail "follow-up must retain the active practicum in the current conversation" ;;
        esac
    done
    hook_ctx "$workspace" "Цитата для документа: начнём онбординг S2" | grep -qF 'ОНБОРДИНГ ПРАКТИКУМА' \
        && fail "a quoted practicum request must not start onboarding"
    for prompt in "Помоги пройти онбординг на новой работе" "Помоги пройти онбординг на практикуме по йоге" \
        "Помоги подготовиться к с1 экзамену" "Начни онбординг для с0 клиента" "Запусти онбординг по S3"; do
        hook_ctx "$workspace" "$prompt" | grep -qF 'ОНБОРДИНГ ПРАКТИКУМА' \
            && fail "'$prompt' must not start the practicum route"
    done
done
hook_ctx "$WS" "/onboarding" | grep -qF 'ОНБОРДИНГ ПРАКТИКУМА' \
    && fail "plain onboarding must retain its existing route"

# 7b. The skill carries the checklists itself: the source repository is closed to participants.
#     The browser client can cut a tool result at about 4900 characters, so every file stays under 4800.
#     Both languages must have the same files and the agreed number of items in every checklist.
python3 - "$ROOT" <<'PY' || fail "practicum or diagnostics files are missing, too long or differ between languages"
import re
import sys
from pathlib import Path

PARTS = ["SKILL.md", "repository.md", "s0.md", "s1.md", "s2.md", "s3.md"]
ITEMS = {"s0.md": [3, 3, 3], "s1.md": [4, 3, 3], "s2.md": [10, 4, 5], "s3.md": [6, 5, 5]}
for name in (".claude/skills", "templates/en-distribution"):
    folder = Path(sys.argv[1]) / name / "practicum-onboarding"
    texts = {path.name: path.read_text(encoding="utf-8") for path in sorted(folder.glob("*.md"))}
    if sorted(texts) != sorted(PARTS):
        sys.exit(f"{name}: files {sorted(texts)}")
    too_long = {part: len(text) for part, text in texts.items() if len(text) >= 4800}
    if too_long:
        sys.exit(f"{name}: too long {too_long}")
    if "source=" in texts["SKILL.md"]:
        sys.exit(f"{name}: the publisher rewrites the repository name, the server then finds no file")
    for part, expected in ITEMS.items():
        tables = [re.findall(r"(?m)^\| (\d+) \|", table) for table in texts[part].split("|---|---|---|")[1:]]
        numbers = [number for table in tables for number in table]
        if [len(table) for table in tables] != expected or numbers != [str(i + 1) for i in range(sum(expected))]:
            sys.exit(f"{name}/{part}: item numbers {tables}")
# The site cuts the middle out of a longer tool reply; it is served the English edition.
diagnose = Path(sys.argv[1]) / "templates/en-distribution/diagnose/SKILL.md"
length = len(diagnose.read_text(encoding="utf-8"))
if length >= 4800:
    sys.exit(f"diagnose, English edition: too long, {length}")
PY

# 8. Every registry row format create-wp.sh recognises counts as work.
for row in '| ~~12~~ |' '| **12** |' '| WP-12 |'; do
    WS=$(new_ws "row$RANDOM")
    printf '%s P2 | x | ✅ | r | 1h |\n' "$row" >> "$WS/DS-my-strategy/docs/WP-REGISTRY.md"
    [ "$(status_of "$WS")" = inactive ] || fail "registry row '$row' must count as work"
done

# 9. A WP card in inbox/ or a DayPlan in current/ counts as work (user without registry rows).
WS=$(new_ws inboxcard)
mkdir -p "$WS/DS-my-strategy/inbox/WP-3"
[ "$(status_of "$WS")" = inactive ] || fail "an inbox WP card must count as work"
WS=$(new_ws dayplan)
mkdir -p "$WS/DS-my-strategy/current"
touch "$WS/DS-my-strategy/current/DayPlan 2026-11-01.md" "$WS/DS-my-strategy/current/WeekPlan W1.md"
[ "$(status_of "$WS")" = inactive ] || fail "a DayPlan must count as work"
WS=$(new_ws weekplanonly)
mkdir -p "$WS/DS-my-strategy/current" "$WS/DS-my-strategy/inbox"
touch "$WS/DS-my-strategy/current/WeekPlan W1.md" "$WS/DS-my-strategy/inbox/fleeting-notes.md"
[ "$(status_of "$WS")" = active ] || fail "the seed WeekPlan and fleeting notes alone must not count as work"

# 10. Governance repo with a non-DS name: found via the setup env file and via IWE_GOVERNANCE_REPO.
WS=$(new_ws customgov)
mkdir -p "$WS/my-plans/docs"
printf '| 5 | P2 | x | ✅ | r | 1h |\n' > "$WS/my-plans/docs/WP-REGISTRY.md"
printf 'GITHUB_USER=x\nGOVERNANCE_REPO="my-plans"\n' > "$WS/.exocortex.env"
[ "$(status_of "$WS")" = inactive ] || fail "governance repo named in the setup env file must be checked"
rm -f "$WS/.exocortex.env"
[ "$(status_of "$WS")" = inactive ] || fail "without a configured name every repo of the workspace must be scanned"
[ "$(cd "$WS" && IWE_GOVERNANCE_REPO=my-plans IWE_WORKSPACE="$WS" bash .claude/scripts/light-onboarding-state.sh status)" = inactive ] \
    || fail "IWE_GOVERNANCE_REPO must be honoured"
[ "$(cd "$WS" && IWE_GOVERNANCE_REPO=DS-my-strategy IWE_WORKSPACE="$WS" bash .claude/scripts/light-onboarding-state.sh status)" = active ] \
    || fail "IWE_GOVERNANCE_REPO must restrict the check to the named repo"

if [ "$FAILED" -gt 0 ]; then
    echo "light onboarding state: $FAILED check(s) failed"
    exit 1
fi
echo "light onboarding state: all checks passed"
