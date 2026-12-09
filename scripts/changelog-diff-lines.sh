#!/usr/bin/env bash
# routing: helper  skill=notify-update,validate-template
# changelog-diff-lines.sh — extracts the added lines of CHANGELOG.md over
# a commit range, with an optional filter for urgent security entries.
#
# Used by .github/workflows/notify-security.yml (WP-7 Phase 62 item 4). Extracted from
# three independent copies found by code review 13.08.2026 (DP.SC.172 P2:
# third repetition → function); a duplication bug was found there too — a bare
# `grep '\[security\]'` matched the substring anywhere in the commit text, not
# only the position of the prefix tag (false "🔒 urgent" alerts on commits like
# "fix: drop obsolete [security]-only migration shim").
#
# Usage:
#   bash changelog-diff-lines.sh <base-sha|""> [--act-now-only]
#
# --act-now-only keeps "- [security] [act-now] (#N) " entries: fixes the reader has
# to act on before the next release (WP-529). The PR number right after the markers
# identifies the entry: one the base already carried was announced before, so
# editing it does not send it again. An added act-now entry without that number
# is an error, never a silent send or skip.
#
# base-sha empty or all zeros → no valid base (initial push/new
# branch): take the whole top block of CHANGELOG.md (up to the next "## [").

set -uo pipefail

FMT_DIR="${IWE_TEMPLATE:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
CHANGELOG="$FMT_DIR/CHANGELOG.md"
base="${1:-}"
case "${2:-}" in
    "") act_now_only=false ;;
    --act-now-only) act_now_only=true ;;
    *) echo "ERROR: unknown argument: $2" >&2; exit 2 ;;
esac
has_base=false
[[ -n "$base" && "$base" != "0000000000000000000000000000000000000000" ]] && has_base=true

if [[ ! -f "$CHANGELOG" ]]; then
    echo "ERROR: CHANGELOG.md is missing: $CHANGELOG" >&2
    exit 1
fi

if ! $has_base; then
    if ! lines=$(awk '/^## \[/{n++} n==1' "$CHANGELOG"); then
        echo "ERROR: CHANGELOG.md extraction failed" >&2
        exit 1
    fi
else
    # #1727: after a force-push or a rollback the push event's "before" commit may be
    # unreachable and absent from the clone. Try to fetch it by SHA; if it is still
    # missing, nothing can be compared: warn and report no new lines. The top block is
    # no fallback here — on a rollback it would resend entries already announced.
    # A malformed base is not this case and still fails closed below.
    if [[ "$base" =~ ^[0-9a-f]{40}$ ]] && ! git -C "$FMT_DIR" cat-file -e "${base}^{commit}" 2>/dev/null; then
        git -C "$FMT_DIR" fetch -q --no-tags origin "$base" >/dev/null 2>&1 || true
        if ! git -C "$FMT_DIR" cat-file -e "${base}^{commit}" 2>/dev/null; then
            echo "::warning::CHANGELOG base commit $base is unreachable (force-push or rollback?): no new lines are taken from this push" >&2
            exit 0
        fi
    fi
    if ! diff_output=$(git -C "$FMT_DIR" diff --unified=0 "$base"..HEAD -- CHANGELOG.md 2>&1); then
        echo "ERROR: git diff failed (base=$base): $diff_output" >&2
        exit 1
    fi
    if ! lines=$(printf '%s\n' "$diff_output" | awk '
        substr($0, 1, 1) == "+" && substr($0, 1, 3) != "+++" { print substr($0, 2) }
    '); then
        echo "ERROR: CHANGELOG diff parsing failed" >&2
        exit 1
    fi
fi

if $act_now_only; then
    # Anchor on the position of the prefix tags, not a bare substring.
    if ! lines=$(printf '%s\n' "$lines" | awk '/^- \[security\] \[act-now\]/'); then
        echo "ERROR: CHANGELOG act-now filter failed" >&2
        exit 1
    fi
    if ! unnumbered=$(printf '%s\n' "$lines" | awk 'NF && !/^- \[security\] \[act-now\] \(#[0-9]+\) /'); then
        echo "ERROR: CHANGELOG act-now number check failed" >&2
        exit 1
    fi
    if [[ -n "$unnumbered" ]]; then
        echo "ERROR: act-now entry must start with \"- [security] [act-now] (#N) \": $unnumbered" >&2
        exit 1
    fi
    if $has_base && [[ -n "$lines" ]]; then
        if ! base_changelog=$(git -C "$FMT_DIR" show "$base:CHANGELOG.md" 2>&1); then
            echo "ERROR: cannot read CHANGELOG.md of the base (base=$base): $base_changelog" >&2
            exit 1
        fi
        if ! lines=$(awk '
            function entry_key(line) {
                return match(line, /^- \[security\] \[act-now\] \(#[0-9]+\)/) ? substr(line, 1, RLENGTH) : ""
            }
            NR == FNR { if (entry_key($0) != "") announced[entry_key($0)] = 1; next }
            !(entry_key($0) in announced)
        ' <(printf '%s\n' "$base_changelog") <(printf '%s\n' "$lines")); then
            echo "ERROR: CHANGELOG act-now comparison with the base failed" >&2
            exit 1
        fi
    fi
fi

printf '%s\n' "$lines"
