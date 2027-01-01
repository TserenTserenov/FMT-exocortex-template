#!/usr/bin/env bash
# routing: helper  skill=wp-close  called-by=agent
# WP closure: strikes through the row in REGISTRY, appends ## Closure to the WP card
# (to archive/wp-contexts/ when there is no card), marks the row of the week plan done
# see DP.SC.159, DP.ROLE.037
#
# Usage:
#   bash close-wp.sh --wp 374 --summary "Summary: AR.3+AR.4 ready, 39 tests PASS"
#   bash close-wp.sh --wp 374 --summary "..." --reason "All phases completed"
#
# Compatibility: bash 3.2+ (macOS), bash 4+ (Linux)

set -uo pipefail

# Issue #1991 (same cause as #1787 in create-wp.sh): on a Windows console (cp1251) the inline Python
# steps died printing "✅", and the slug read from Python's stdout came back mis-encoded. Every Python
# this script starts writes UTF-8, whatever the console or the caller set.
export PYTHONIOENCODING=utf-8

# A failed step must not end with "closed" (issue #1991). The steps before it are already on disk.
step_failed() {
  echo "❌ $1: the step failed (see the message above), the WP is not fully closed. Fix the cause and repeat the command" >&2
  exit 1
}

IWE="${IWE_ROOT:-$HOME/IWE}"
GOV_REPO="${IWE_GOVERNANCE_REPO:-DS-strategy}"
STRATEGY="$IWE/$GOV_REPO"
REGISTRY="$STRATEGY/docs/WP-REGISTRY.md"
ARCHIVE_DIR="$STRATEGY/archive/wp-contexts"

_WPN_ROOT_UP=".."
_WPN_OPTIONAL=""
# >>> wp-num locate
# Find scripts/lib/wp-num.sh (issue #954) from THIS file's own location with symlinks
# resolved, never from IWE_WORKSPACE / IWE_ROOT / STRATEGY_DIR: callers point those at
# fixtures. Candidates, in order: lib/ next to the file, <root>/scripts/lib, the template
# clone next to a delivered workspace (<root>/IWE), the explicit
# IWE_TEMPLATE. <root> is _WPN_ROOT_UP above the file's directory (set by each consumer
# just above this block: the only per-file difference, checked by test_issue_954_locate.sh).
# The library is mandatory: not finding it is an installation error, not "WP not found",
# hence exit 4 and not 1 (memory/protocol-open.md reads exit 1 as "WP not found").
# A consumer that must keep working without the library (session-guard: its hypothesis gate
# warns and checks the exact card names, it never blocks a session over a missing library)
# sets _WPN_OPTIONAL=1 next to _WPN_ROOT_UP: WP_NUM_LIB then stays empty and nothing is sourced.
_wpn_src="${BASH_SOURCE[0]}"
_wpn_hops=0
while [ -L "$_wpn_src" ] && [ "$_wpn_hops" -lt 40 ]; do
  _wpn_link="$(readlink "$_wpn_src")"
  case "$_wpn_link" in
    /*) _wpn_src="$_wpn_link" ;;
    *) _wpn_src="$(dirname "$_wpn_src")/$_wpn_link" ;;
  esac
  _wpn_hops=$((_wpn_hops + 1))
done
_wpn_dir="$(cd -P "$(dirname "$_wpn_src")" && pwd)"
_wpn_root="$(cd -P "$_wpn_dir/$_WPN_ROOT_UP" && pwd)"
WP_NUM_LIB=""
for _wpn_cand in "$_wpn_dir/lib/wp-num.sh" \
                 "$_wpn_root/scripts/lib/wp-num.sh" \
                 "$_wpn_root/IWE/scripts/lib/wp-num.sh" \
                 ${IWE_TEMPLATE:+"$IWE_TEMPLATE/scripts/lib/wp-num.sh"}; do
  if [ -r "$_wpn_cand" ]; then
    WP_NUM_LIB="$_wpn_cand"
    break
  fi
done
if [ -z "$WP_NUM_LIB" ] && [ -z "${_WPN_OPTIONAL:-}" ]; then
  echo "❌ wp-num.sh not found (installation error, this is not «WP not found»): required scripts/lib/wp-num.sh. Searched: ${_wpn_dir}/lib, ${_wpn_root}/scripts/lib, ${_wpn_root}/IWE/scripts/lib, IWE_TEMPLATE=${IWE_TEMPLATE:-not set}. Update the template: bash update.sh" >&2
  exit 4
fi
if [ -n "$WP_NUM_LIB" ]; then
  # shellcheck source=/dev/null
  . "$WP_NUM_LIB"
fi
# <<< wp-num locate
LIB_DIR=$(dirname "$WP_NUM_LIB")
wp_formats_check "nothing was changed" || exit 4

WP_NUM=""
SUMMARY=""
REASON=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --wp)      WP_NUM="$2";   shift 2 ;;
    --summary) SUMMARY="$2";  shift 2 ;;
    --reason)  REASON="$2";   shift 2 ;;
    *) echo "Unknown flag: $1" >&2; exit 1 ;;
  esac
done

if [[ -z "$WP_NUM" ]]; then
  echo "Usage: $0 --wp NNN --summary \"Summary\" [--reason \"Reason\"]" >&2
  exit 1
fi

# Public files use the canonical three-digit ID (WP-009), while the registry
# stores the bare number (9).  Normalise the CLI once so closing a freshly
# created card does not create a second WP-9 archive or miss WP-009.md.
# The reader is shared with the other WP scripts (issue #954): 9, 009, WP-9, WP-009, wp-009.
if ! WP_NUM=$(wp_num_normalize "$WP_NUM"); then
  echo "Invalid WP number: use a number or WP-N" >&2
  exit 1
fi
WP_ID=$(wp_num_padded "$WP_NUM")
# The registry's "#" cell as it may be written: 9, 009, WP-009, ~~WP-009~~ (not 90 or 0090).
CELL_RE=$(wp_num_registry_cell_regex "$WP_NUM")

TODAY=$(date +%Y-%m-%d)

# --- Step 0: resolve the archive slug BEFORE the registry is touched ---
# issue #1558: the slug used to be read from a fixed position (parts[3], "3rd column").
# create-wp.sh writes rows by the table HEADER, so a registry whose columns are ordered
# differently (| # | Name | Status | P | ...) gave a slug built from the status cell and
# the closure landed in a stray archive file. The name column is now found by the header
# of the table that holds the row; a missing column or an empty name is an error raised
# here, before step 1 strikes the row, so a failed close leaves the registry untouched.
# A struck row gives the slug too when no active one exists: a repeat after a failed step 2 or 3
# must find the same archive name (issue #1991).
# Exit codes of the helper: 0 = slug printed, 2 = row not found (abort: a mistyped number
# must not close a card, issue #1991),
# 3 = no name column / empty name (abort).
SLUG=$(PYTHONPATH="$LIB_DIR" python3 - "$REGISTRY" "$CELL_RE" <<'PYEOF2'
import sys, re

from document_formats import load_format

registry_path, cell_re = sys.argv[1], sys.argv[2]
SEPARATOR = re.compile(r"^\|\s*:?-{3,}")

def cells(line):
    return [c.strip() for c in line.strip().strip("|").split("|")]

with open(registry_path, "r", encoding="utf-8") as f:
    lines = f.readlines()

header = None
struck = None
for i, line in enumerate(lines):
    nxt = lines[i + 1] if i + 1 < len(lines) else ""
    if line.lstrip().startswith("|") and SEPARATOR.match(nxt.lstrip()):
        header = cells(line)
        continue
    if not line.lstrip().startswith("|"):
        header = None
        continue
    row = re.match(r"^\|\s*(" + cell_re + r")\s*\|", line)
    if not row:
        continue
    if "~~" in row.group(1):
        struck = struck or (header, line)
        continue
    break
else:
    if struck is None:
        sys.exit(2)
    header, line = struck

idx = load_format("registry").positions(header or []).get("title")
if idx is None:
    print("column 'Name' not found in the header of the registry table", file=sys.stderr)
    sys.exit(3)
row_cells = cells(line)
name = row_cells[idx].strip("~").strip("*").strip() if idx < len(row_cells) else ""
if not name:
    print("empty WP name in the 'Name' column", file=sys.stderr)
    sys.exit(3)
slug = re.sub(r"[^\w\s-]", "", name.lower())
slug = re.sub(r"\s+", "-", slug.strip())[:40].strip("-")
print(slug or "context")
PYEOF2
)
SLUG_RC=$?
if [[ $SLUG_RC -eq 3 ]]; then
  echo "❌ REGISTRY: cannot read the name of WP-${WP_NUM} (see the message above) — the registry is unchanged, closing stopped" >&2
  exit 1
fi
if [[ $SLUG_RC -eq 2 ]]; then
  echo "❌ REGISTRY: WP-${WP_NUM} not found in $REGISTRY — nothing is changed, check the number" >&2
  exit 1
fi
if [[ $SLUG_RC -ne 0 ]]; then
  echo "❌ REGISTRY: error reading $REGISTRY (code $SLUG_RC) — the registry is unchanged" >&2
  exit 1
fi

# --- Step 1: strike through the row in REGISTRY ---
echo "1/4 Updating REGISTRY..."

PYTHONPATH="$LIB_DIR" python3 - "$REGISTRY" "$WP_NUM" "$CELL_RE" <<'PYEOF' || step_failed "REGISTRY"
import sys, re

from document_formats import load_format

registry_path, wp_num, cell_re = sys.argv[1], sys.argv[2], sys.argv[3]
SEPARATOR = re.compile(r"^\|\s*:?-{3,}")

# newline="": the file keeps its own line endings, LF or CRLF, on every system
with open(registry_path, "r", encoding="utf-8", newline="") as f:
    lines = f.readlines()

changed = False
status_idx = None
for i, line in enumerate(lines):
    if line.startswith("|") and i + 1 < len(lines) and SEPARATOR.match(lines[i + 1]):
        header = [c.strip() for c in line.split("|")]
        status_idx = load_format("registry").positions(header).get("status")
        continue
    # The active row of this WP (without ~~NNN~~). The "#" cell may be 9, 009, WP-009, 13★:
    # the pattern is shared with wp-sync-bundle.sh (#954), 90/0090 do not match.
    m = re.match(r"^(\|\s*)(" + cell_re + r")(\s*\|)", line)
    pipe_pos = line.find("|", 1)
    if m and (pipe_pos == -1 or "~~" not in line[:pipe_pos]):
        # Strike through all fields: | N | P | Name | ... |
        # Split by | and wrap each cell in ~~...~~ (except the emoji status)
        def strikethrough_cell(cell):
            stripped = cell.strip()
            # Leave untouched: empty cells, emoji statuses (✅ ↗️ 📦 ⏳), separators ---
            if not stripped or stripped in ("✅", "↗️", "📦", "⏳", "🔄"):
                return " " + stripped + " "
            # Remove existing ** around the content
            stripped = re.sub(r"^\*\*(.+)\*\*$", r"\1", stripped)
            # Remove closure notes INSIDE ~~ (if any)
            # Drop everything after ~~ — closed or ~~ (details
            stripped = re.sub(r"~~(.+?)~~\s*(?:—\s*closed\b.*|—\s*Phase\s*\d[^$]*|\((?:peer-session|PHASE)[^)]*\).*)?$",
                              r"~~\1~~", stripped, flags=re.DOTALL)
            if stripped.startswith("~~") and stripped.endswith("~~"):
                return " " + stripped + " "
            # Remove closure notes from the name
            clean = re.sub(r"\s*—\s*closed\b.*$", "", stripped, flags=re.DOTALL)
            clean = re.sub(r"\s*—\s*closed-partial\b.*$", "", clean, flags=re.DOTALL)
            clean = re.sub(r"\s*—\s*Phase\s*\d[^|]*$", "", clean, flags=re.DOTALL)
            clean = re.sub(r"\s*\((?:peer-session|PHASE\d|backlinks)[^)]*\).*$", "", clean, flags=re.DOTALL)
            clean = clean.strip()
            if clean:
                return " ~~" + clean + "~~ "
            return " " + stripped + " "

        parts = line.rstrip("\n").split("|")
        new_parts = []
        for j, part in enumerate(parts):
            if j == 0 or j == len(parts) - 1:
                new_parts.append(part)
            elif j == status_idx:  # formatting.md, the "Done" row: the icon without ~~ (issue #1991)
                new_parts.append(part if part.strip().startswith(("✅", "↗", "📦")) else " ✅ ")
            else:
                new_parts.append(strikethrough_cell(part))
        lines[i] = "|".join(new_parts) + "\n"
        changed = True
        break

if not changed:
    print(f"   ⚠️  Row WP-{wp_num} not found or already struck through", file=sys.stderr)
    sys.exit(0)

with open(registry_path, "w", encoding="utf-8", newline="") as f:
    f.writelines(lines)

print(f"   ✅ REGISTRY: WP-{wp_num} struck through")
if status_idx is None:
    print("   ⚠️  Status column ('St', 'Status') not found, correct the status icon yourself", file=sys.stderr)
PYEOF

# --- Step 2: write the closing section ---
# The section goes into the card itself: archiving moves the card to archive/wp-contexts, and a
# separate file written there now would leave two contexts of one WP. Only a WP without a card
# gets a flat file in the archive.
echo "2/4 Writing the closing result..."

# The folder card in either spelling (WP-044/ is canonical, WP-44/ legacy), else a flat legacy
# card WP-044-<slug>.md / WP-44.md in inbox (#954: the flat spelling with zeros was not found).
INBOX_FILE=$(wp_num_card_path "$STRATEGY/inbox" "$WP_NUM" || true)
if [[ -z "$INBOX_FILE" ]]; then
  INBOX_FILE=$(wp_num_flat_cards "$STRATEGY/inbox" "$WP_NUM" | head -1)
fi
ARCHIVED_CARD=$(wp_num_card_path "$ARCHIVE_DIR" "$WP_NUM" || true)

mkdir -p "$ARCHIVE_DIR" || step_failed "archive/wp-contexts"

CANONICAL_CONTEXT_FILE="$ARCHIVE_DIR/WP-${WP_ID}-${SLUG}.md"
# An older context written under another title (or with the number spelled differently,
# WP-044-old-title.md vs WP-44-old-title.md) is appended to, not shadowed by a second file (#954).
LEGACY_CONTEXT_FILE=$(wp_num_flat_cards "$ARCHIVE_DIR" "$WP_NUM" | head -1)
if [[ -n "$INBOX_FILE" ]]; then
  CONTEXT_FILE="$INBOX_FILE"
elif [[ -n "$ARCHIVED_CARD" ]]; then
  CONTEXT_FILE="$ARCHIVED_CARD"
elif [[ -f "$CANONICAL_CONTEXT_FILE" ]]; then
  CONTEXT_FILE="$CANONICAL_CONTEXT_FILE"
elif [[ -n "$LEGACY_CONTEXT_FILE" ]]; then
  CONTEXT_FILE="$LEGACY_CONTEXT_FILE"
else
  CONTEXT_FILE="$CANONICAL_CONTEXT_FILE"
fi
CONTEXT_REL="${CONTEXT_FILE#"$STRATEGY"/}"
if [[ -f "$CONTEXT_FILE" ]]; then
  echo "   ℹ️  Appending to $CONTEXT_REL"
else
  cat > "$CONTEXT_FILE" <<CTXEOF || step_failed "$CONTEXT_REL"
---
wp: ${WP_NUM}
created: ${TODAY}
---

# WP-${WP_NUM} — Context

CTXEOF
  echo "   ✅ New file created: $(basename "$CONTEXT_FILE")"
fi

# Check whether a Closure section already exists
# ("## Closure phases" of a card is another section).
if grep -qE "^## Closure[[:space:]]*($|—|[(:0-9])" "$CONTEXT_FILE" 2>/dev/null; then
  echo "   ℹ️  Section '## Closure' already present, appending..."
  # Append to the existing section
  python3 - "$CONTEXT_FILE" "$TODAY" "$SUMMARY" "$REASON" <<'PYEOF3' || step_failed "$CONTEXT_REL"
import re, sys
path, today, summary, reason = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
with open(path, "r", encoding="utf-8", newline="") as f:
    content = f.read()
nl = "\r\n" if "\r\n" in content else "\n"
entry = [f"**Date:** {today}"]
if summary:
    entry.append(f"**Summary:** {summary}")
if reason:
    entry.append(f"**Closing reason:** {reason}")
addition = nl.join(entry)
if re.search(re.escape(addition) + r"(?=\r?\n|\Z)", content):  # whole lines, not the start of a longer result
    print("   ℹ️  This result is already written, the file is unchanged")
    sys.exit(0)
# The section ends at the next H2 or at the end of the file; its old text stays.
section = re.search(r"^## Closure[ \t]*(?:\r?$|[(—:0-9]).*?(?=^## |\Z)", content, re.MULTILINE | re.DOTALL)
tail = content[section.end():]
content = content[:section.end()].rstrip() + nl * 2 + addition + nl + (nl + tail if tail else "")
with open(path, "w", encoding="utf-8", newline="") as f:
    f.write(content)
print("   ✅ Appended to the existing section")
PYEOF3
else
  # Append a section to the end of the file, with the line endings the file already has
  EOL=""
  if grep -q $'\r$' "$CONTEXT_FILE"; then EOL='\r'; fi
  {
    echo ""
    echo "## Closure"
    echo ""
    echo "**Date:** ${TODAY}"
    [[ -n "$SUMMARY" ]] && echo "**Summary:** ${SUMMARY}"
    [[ -n "$REASON" ]] && echo "**Closing reason:** ${REASON}"
    echo ""
  } | awk -v eol="$EOL" '{ printf "%s%s\n", $0, eol }' >> "$CONTEXT_FILE" || step_failed "$CONTEXT_REL"
  echo "   ✅ Section '## Closure' added"
fi

# --- Step 3: update the status in inbox/WP-NNN*.md ---
echo "3/4 Updating inbox/WP-${WP_ID}..."

if [[ -n "$INBOX_FILE" ]]; then
  python3 - "$INBOX_FILE" "$TODAY" "$WP_NUM" <<'PYEOF4' || step_failed "inbox/WP-${WP_ID}"
import sys, re
path, today, wp_num = sys.argv[1:4]
with open(path, "r", encoding="utf-8", newline="") as f:
    content = f.read()
nl = "\r\n" if "\r\n" in content else "\n"
head = re.match(r"\ufeff?---[ \t]*\r?\n(.*?)(?=^---[ \t]*\r?$)", content, re.MULTILINE | re.DOTALL)
if head:
    before, fields, after = content[:head.start(1)], head.group(1), content[head.end(1):]
else:  # a card without frontmatter gets one: the date must land somewhere
    bom = "\ufeff" if content.startswith("\ufeff") else ""
    before, fields, after = bom + "---" + nl, f"wp: {wp_num}" + nl, "---" + nl * 2 + content[len(bom):]


def set_field(fields, name, value):
    """Replace the field, or add it after `created`, or at the end when there is no `created`."""
    line = f"{name}: {value}"
    fields, found = re.subn(rf"^{name}:[^\r\n]*", line, fields, count=1, flags=re.MULTILINE)
    if not found:
        fields, found = re.subn(r"^created:[^\r\n]*\r?\n", lambda m: m.group() + line + nl, fields,
                                count=1, flags=re.MULTILINE)
    return fields if found else fields + line + nl


fields = set_field(fields, "status", "done")
fields = set_field(fields, "closed_date", today)
content = before + fields + after
with open(path, "w", encoding="utf-8", newline="") as f:
    f.write(content)
print(f"   ✅ inbox: status=done, closed_date={today}")
PYEOF4
elif [[ -n "$ARCHIVED_CARD" ]]; then
  echo "   ℹ️  The card is already in the archive, its status is left as is"
else
  echo "   ⚠️  inbox/WP-${WP_ID}*.md not found — update manually"
fi

# --- Step 4: the row of the week plan ---
# Never fails the close: the card and the registry are already consistent, and the plan is the
# person's own document. A row that cannot be read for sure is named, not changed.
echo "4/4 Updating the week plan..."
# shellcheck source=lib/week-label.sh
if ! . "$LIB_DIR/week-label.sh"; then
  echo "   ⚠️  No week-label.sh in $LIB_DIR (installation error: bash update.sh), mark the WP in the week plan yourself" >&2
elif WEEKPLAN=$(find_week_plan "$STRATEGY"); [[ -z "$WEEKPLAN" ]]; then
  echo "   ℹ️  No week plan (current/WeekPlan*.md), no row to change"
else
  { PYTHON3=$(bash "$LIB_DIR/find-python3.sh" --stdlib-only) \
      && "$PYTHON3" "$LIB_DIR/week_plan_done.py" "$WEEKPLAN" "$WP_NUM"; } \
    || echo "   ⚠️  $(basename "$WEEKPLAN") is not updated (see the message above), mark the WP in it yourself" >&2
fi

echo ""
echo "✅ WP-${WP_ID} closed"
echo "   Result written to: $CONTEXT_REL"
if [[ -n "$INBOX_FILE" ]]; then
  echo "   Next step: move the card to the archive with this command, then git add + commit:"
  echo "   IWE_GOVERNANCE_REPO=\"$GOV_REPO\" bash \"$_wpn_dir/archive-done-wp.sh\" $WP_NUM \"$IWE\""
else
  echo "   Next step: git add + commit"
fi
