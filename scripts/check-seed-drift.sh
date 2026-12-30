#!/usr/bin/env bash
# routing: utility  deterministic=true
# check-seed-drift.sh — seed/strategy/scripts/ snapshots have not diverged from scripts/
#
# Found by WP-5 (2026-07-22, Ubuntu-audit P3): seed copies of day-open-pipeline.sh/
# day-open-scaffold.sh diverged from scripts/ by hundreds of lines without warning —
# a new user got the old pipeline (it failed on the anti-cheat check of
# «Горлышко недели», archiving after Checks instead of before). Synchronization is manual
# (script-promote.sh does not write to seed/), it drifts silently.
#
# Convention: a file in seed/ marked with the line "# SNAPSHOT — synced manually
# via script-promote.sh from FMT-exocortex-template/scripts/. Do not edit here
# directly." — must be byte-identical to scripts/<basename> after
# subtracting this one marker line. A file without the marker is not checked
# (it does not claim to be in sync, e.g. seed-only scripts).
#
# JSON has no comments to hold the marker: a .json file in seed/ that also exists in
# scripts/ must be byte-identical to it.
#
# Usage: bash scripts/check-seed-drift.sh [--fix] [FMT_DIR]
#
# issue #347: the watchdog printed the instruction "copy manually, keeping the marker
# line" — a manual step after every source edit, and it was the one that was skipped:
# the snapshot lagged three fixes in a row. --fix performs the same operation itself.

set -uo pipefail

FIX=false
ARGS=()
for arg in "$@"; do
    case "$arg" in
        --fix) FIX=true ;;
        *)     ARGS+=("$arg") ;;
    esac
done

FMT_DIR="${ARGS[0]:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
SEED_DIR="$FMT_DIR/seed/strategy/scripts"
SCRIPTS_DIR="$FMT_DIR/scripts"
MARKER="# SNAPSHOT — synced manually via script-promote.sh from FMT-exocortex-template/scripts/. Do not edit here directly."

if [ ! -d "$SEED_DIR" ]; then
    echo "SKIP: $SEED_DIR не найден"
    exit 0
fi

fail=0
checked=0
while IFS= read -r -d '' f; do
    rel="${f#"$SEED_DIR"/}"
    if [[ "$rel" == *.json && -f "$SCRIPTS_DIR/$rel" ]]; then
        checked=$((checked + 1))
        cmp -s "$f" "$SCRIPTS_DIR/$rel" && continue
        if $FIX && cp "$SCRIPTS_DIR/$rel" "$f"; then
            echo "FIXED: seed/strategy/scripts/$rel скопирован из scripts/$rel"
        else
            echo "FAIL: seed/strategy/scripts/$rel разошёлся с scripts/$rel. Фикс: bash scripts/check-seed-drift.sh --fix"
            fail=1
        fi
        continue
    fi
    if ! grep -qF "$MARKER" "$f"; then
        continue
    fi
    src="$SCRIPTS_DIR/$rel"
    if [ ! -f "$src" ]; then
        echo "FAIL: $rel помечен SNAPSHOT, но scripts/$rel отсутствует"
        fail=1
        continue
    fi
    checked=$((checked + 1))
    if ! diff -q <(grep -vF "$MARKER" "$f") "$src" >/dev/null 2>&1; then
        if $FIX; then
            # Marker goes back on line 2, right after the shebang — the same place the
            # convention above expects it and the same place grep -vF strips it from.
            # Built in a temp file first: redirecting straight into "$f" truncates the
            # snapshot before anything is read, so a failure would leave it empty while
            # the script still printed FIXED and returned 0.
            tmp_snapshot="${f}.new.$$"
            if { head -1 "$src"; printf '%s\n' "$MARKER"; tail -n +2 "$src"; } > "$tmp_snapshot" \
               && diff -q <(grep -vF "$MARKER" "$tmp_snapshot") "$src" >/dev/null 2>&1; then
                # Preserve the snapshot's own executable bit, not the source's: a
                # sourced library is 644 in scripts/ but 755 in seed/, and copying the
                # source's mode silently stripped +x there (caught by the repo's
                # pre-commit executable-bit guard).
                [ -x "$f" ] && chmod +x "$tmp_snapshot"
                mv "$tmp_snapshot" "$f"
                echo "FIXED: seed/strategy/scripts/$rel пересобран из scripts/$rel"
            else
                rm -f "$tmp_snapshot"
                echo "FAIL: не удалось пересобрать seed/strategy/scripts/$rel — снимок оставлен без изменений"
                fail=1
            fi
        else
            echo "FAIL: seed/strategy/scripts/$rel разошёлся с scripts/$rel"
            echo "  diff:"
            diff <(grep -vF "$MARKER" "$f") "$src" | head -20 | sed 's/^/    /'
            echo "  Фикс: bash scripts/check-seed-drift.sh --fix"
            fail=1
        fi
    fi
done < <(find "$SEED_DIR" -type f -print0)

if [ "$checked" -eq 0 ]; then
    echo "SKIP: ни один файл в $SEED_DIR не несёт маркер SNAPSHOT"
    exit 0
fi

if [ "$fail" -eq 0 ]; then
    echo "PASS: $checked seed-снапшот(ов) синхронизированы со scripts/"
fi
exit $fail
