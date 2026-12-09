#!/bin/bash
# WP-5 F81.6 part D: reading the report of .claude/scripts/codex-hooks-merge.py, moved out of
# update.sh. Sourced, never executed. Bash 3.2 compatible: update.sh has to keep working on a
# stock macOS.
#
# Delivery and loading (decision record of WP-5 F81.6, risks 1 and 2):
# - the manifest delivers this file (SETUP_EXPLICIT_INCLUDE in generate-manifest.sh);
#   update.sh loads it only after Step 2 has downloaded the update, so the run that first
#   needs it already has it;
# - update.sh checks CODEX_HOOKS_REPORT_LIB_VERSION before anything is written and refuses an
#   older library;
# - contract: a function here is only ever widened (new optional arguments, a new function),
#   never narrowed or changed for the arguments it already takes, for at least one release.
#   A change that breaks a caller raises the version and the minimum in update.sh together.
#
# Pure: no writes, the result is printed on stdout only.

# shellcheck disable=SC2034  # read by load_codex_hooks_report_lib in update.sh
CODEX_HOOKS_REPORT_LIB_VERSION=1

# codex_hooks_merge_entries KIND REPORT — "N: a; b" for the KIND lines of the merge report
# (codex-hooks-merge.py prints "<kind><TAB><entry>"), empty when there are none.
codex_hooks_merge_entries() {
    printf '%s\n' "$2" | awk -F '\t' -v kind="$1" '
        $1 == kind { list = list (n++ ? "; " : "") substr($0, length(kind) + 2) }
        END { if (n) printf "%d: %s", n, list }'
}
