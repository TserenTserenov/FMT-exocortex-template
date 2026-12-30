#!/bin/bash
# routing: helper  skill=day-close  called-by=haiku
# see DP.SC.159, DP.ROLE.059
# day-close.sh — Automatic Day Close steps (backup + reindex + sessions)
#
# Called by Claude from the Day Close protocol (protocol-close.md § Day, step 4).
# Combines three mechanical operations into one command.
#
# Usage:
#   day-close.sh                # all three steps
#   day-close.sh --backup       # backup only
#   day-close.sh --reindex      # reindex only
#   day-close.sh --linear       # own Linear sync script only (linear_sync_path in params.yaml)
#   day-close.sh --sessions     # day's session consolidation only (DAP1-B, WP-7)
#
# Configuration: Paths are set via the variables below — configure at installation.

set -euo pipefail

# === CONFIGURATION (configure at installation) ===
# Load unified environment: WORKSPACE_DIR, IWE_ROOT, IWE_SCRIPTS, etc.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/../.claude/lib/iwe-env-bootstrap.sh" || exit 1
# issue #545: iwe_sessions_dir (resolver of the journals root per the writer's contract)
source "$SCRIPT_DIR/lib/common.sh" || {
  echo "FATAL: lib/common.sh not found next to $0 — промотированная копия устарела, обновите её вместе с шаблоном" >&2
  exit 1
}
GOVERNANCE_REPO="${GOVERNANCE_REPO:-${IWE_GOVERNANCE_REPO:-DS-strategy}}"
DS_STRATEGY="$WORKSPACE_DIR/$GOVERNANCE_REPO"
# iwe_claude_project_slug PATH — the directory name Claude Code uses under
# ~/.claude/projects for PATH: every character that is not an ASCII letter or
# digit becomes "-" (so "/", ".", "_" and " " all do): /Users/alice/IWE → -Users-alice-IWE.
# issue #869: three scripts used three different rules ("tr /", "tr /_.",
# "tr /_ "), and none converted a Git Bash path ("/f/notes") to the native form
# Claude Code actually sees ("F:\notes"). On Windows the native path comes from
# cygpath; the drive-letter case does not matter there, the file system is
# case-insensitive. A non-ASCII character becomes one dash (python3 counts characters
# whatever the locale - launchd and cron run with none; the sed fallback does the same
# only under a UTF-8 locale). Not verified against Claude Code for non-ASCII paths.
# KEEP IN SYNC with setup.sh and update.sh — the same function body;
# scripts/tests/test_issue_869_claude_slug.sh fails when the copies diverge.
iwe_claude_project_slug() {
    local path="$1" native=""
    if command -v cygpath >/dev/null 2>&1; then
        native=$(cygpath -w "$path" 2>/dev/null) || native=""
        [ -n "$native" ] && path="$native"
    fi
    if command -v python3 >/dev/null 2>&1 \
       && python3 -c 'import os, re, sys; sys.stdout.write(re.sub("[^A-Za-z0-9]", "-", os.fsencode(sys.argv[1]).decode("utf-8", "replace")))' "$path" 2>/dev/null; then
        return 0
    fi
    printf '%s' "$path" | sed 's/[^A-Za-z0-9]/-/g'
}

# Slug derived from WORKSPACE_DIR (not $HOME) so it matches Claude's project key
# regardless of workspace location. Override via IWE_MEMORY_SRC if needed.
WORKSPACE_SLUG=$(iwe_claude_project_slug "$WORKSPACE_DIR")
MEMORY_SRC="${IWE_MEMORY_SRC:-$HOME/.claude/projects/${WORKSPACE_SLUG}/memory}"
# issue #1401: the backup reads the same memory the agents write. Agents and
# .claude/hooks/memory-exocortex-sync.sh go through the $WORKSPACE_DIR/memory
# link (CLAUDE.md §4); when the slug guess points at a different, stale
# project folder, the backup used to copy that folder's old files over the
# fresh mirror. The link wins, as in the hook; a disagreement is reported.
MEMORY_SRC_MISMATCH=""
if [ -z "${IWE_MEMORY_SRC:-}" ] && [ -d "$WORKSPACE_DIR/memory" ]; then
  _link_memory=$(cd -P -- "$WORKSPACE_DIR/memory" 2>/dev/null && pwd -P) || _link_memory=""
  _slug_memory=$(cd -P -- "$MEMORY_SRC" 2>/dev/null && pwd -P) || _slug_memory=""
  if [ -n "$_link_memory" ]; then
    if [ -n "$_slug_memory" ] && [ "$_slug_memory" != "$_link_memory" ]; then
      MEMORY_SRC_MISMATCH="$_slug_memory"
    fi
    MEMORY_SRC="$_link_memory"
  fi
  unset _link_memory _slug_memory
fi
EXOCORTEX_DST="$DS_STRATEGY/exocortex"
# MCP reindex — an optional component (WP-187 iwe-knowledge Gateway replaces the local knowledge-mcp).
# The path can be overridden via env IWE_SELECTIVE_REINDEX.
# do_reindex() exit code for "some branches indexed, some failed" (see do_reindex).
readonly RC_REINDEX_PARTIAL=3
# A step that cannot run (missing script/dir/interpreter) is a SKIP, not an
# ok: the summary and log must distinguish "done" from "not attempted" (#559).
readonly RC_STEP_SKIPPED=90
SELECTIVE_REINDEX="${IWE_SELECTIVE_REINDEX:-$WORKSPACE_DIR/DS-MCP/knowledge-mcp/scripts/selective-reindex.sh}"
SOURCES_JSON="${IWE_SOURCES_JSON:-$WORKSPACE_DIR/DS-MCP/knowledge-mcp/scripts/sources.json}"
SOURCES_PERSONAL_JSON="${IWE_SOURCES_PERSONAL_JSON:-$WORKSPACE_DIR/DS-MCP/knowledge-mcp/scripts/sources-personal.json}"
# issue #463: linear_sync_path and the day-rhythm-config.yaml guard below are read via
# python3+yaml with a fallback to an empty string — without pyyaml this does not fail but quietly
# returns an empty string, indistinguishable from "the field is not in the config". One explicit
# warning here instead of a bare ModuleNotFoundError on every individual call.
#
# Evgenii Red Team review 2026-08-19 (defect #5 class): resolve python3+PyYAML
# ONCE via the F6 shared resolver (scripts/lib/find-python3.sh, #453/#463),
# reuse RESOLVED_PYTHON3 for every python3 call in this file below — a bare
# `python3 -c "import yaml"` probe only sees PATH's own python3, which can
# lack PyYAML on the same Apple Silicon machine where the resolver's own
# Homebrew-path candidate (see find-python3.sh) does have it.
RESOLVER="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/find-python3.sh"
RESOLVED_PYTHON3=""
if ! RESOLVED_PYTHON3=$("$RESOLVER" 2>/dev/null); then
  echo "⚠ pyyaml не найден — linear sync будет пропущен, а отличающийся day-rhythm-config.yaml сохранён без перезаписи. Установите: pip3 install --user pyyaml" >&2
fi
# The ownership manifest uses only Python's standard library. It must remain
# available even when PyYAML is absent; otherwise stale-file deletion would
# silently fall back to the unsafe historical rsync --delete behaviour (#536).
STDLIB_PYTHON3=""
for _stdlib_python_candidate in python3 python; do
  if command -v "$_stdlib_python_candidate" >/dev/null 2>&1 && \
     "$_stdlib_python_candidate" -c 'import sys; raise SystemExit(sys.version_info[0] != 3)' >/dev/null 2>&1; then
    STDLIB_PYTHON3="$_stdlib_python_candidate"
    break
  fi
done
unset _stdlib_python_candidate
BACKUP_MANIFEST_NAME=".day-close-backup-manifest.json"
BACKUP_QUARANTINE_NAME=".day-close-backup-incomplete"
readonly RC_BACKUP_WARNING=4
BACKUP_WARNING=false
# Linear sync: the path is read from params.yaml (key linear_sync_path)
PARAMS_YAML="$WORKSPACE_DIR/params.yaml"
LINEAR_SYNC=""
if [ -n "$RESOLVED_PYTHON3" ] && [ -f "$PARAMS_YAML" ]; then
  _raw=$("$RESOLVED_PYTHON3" -c "import yaml,sys; d=yaml.safe_load(open(sys.argv[1])); print(d.get('linear_sync_path') or '')" "$PARAMS_YAML" 2>/dev/null || echo "")
  if [ -n "$_raw" ]; then
    LINEAR_SYNC="${_raw/#\~/$HOME}"
  fi
fi
LOG_FILE="${IWE_DAY_CLOSE_LOG:-$HOME/logs/day-close.log}"
# === /CONFIGURATION ===

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

log() { echo -e "${GREEN}[day-close]${NC} $1"; }
warn() { echo -e "${YELLOW}[day-close]${NC} $1"; }
err() { echo -e "${RED}[day-close]${NC} $1" >&2; }

atomic_copy_file() {
  local src="$1" dst="$2" label="$3" parent tmp
  parent=$(dirname "$dst")
  mkdir -p "$parent"

  if [ -e "$dst" ] && [ ! -f "$dst" ] && [ ! -L "$dst" ]; then
    warn "  $label: назначение не является обычным файлом — сохранено без изменений: $dst"
    return 1
  fi

  tmp=$(mktemp "$parent/.$(basename "$dst").tmp.XXXXXX") || {
    err "  $label: не удалось создать временный файл"
    return 1
  }
  if ! cp -p "$src" "$tmp"; then
    rm -f -- "$tmp"
    err "  $label: не удалось подготовить атомарную копию"
    return 1
  fi
  # Never follow a receiver-side final symlink. Remove only the link itself;
  # os/files behind it remain untouched, then mv creates a regular file.
  if [ -L "$dst" ] && ! rm -- "$dst"; then
    rm -f -- "$tmp"
    err "  $label: не удалось убрать конечный симлинк"
    return 1
  fi
  if ! mv -f -- "$tmp" "$dst"; then
    rm -f -- "$tmp"
    err "  $label: атомарная замена не удалась"
    return 1
  fi
}

atomic_instruction_backup() {
  local src="$1" dst="$2" label="$3" rendered rc=0
  rendered=$(mktemp "$EXOCORTEX_DST/.${label}.render.XXXXXX") || {
    err "  $label: не удалось создать временный файл для подстановки HOME"
    return 1
  }
  if ! sed "s|$HOME|{{HOME_DIR}}|g" "$src" > "$rendered"; then
    rm -f -- "$rendered"
    err "  $label: подстановка HOME не выполнена"
    return 1
  fi
  atomic_copy_file "$rendered" "$dst" "$label" || rc=$?
  rm -f -- "$rendered"
  return "$rc"
}

sync_owned_memory_files() {
  if [ -z "$STDLIB_PYTHON3" ]; then
    err "  Backup ownership: python3 не найден — копирование памяти остановлено безопасно"
    return 1
  fi

  # Bash 3.2 + `set -u` treats an empty array expansion as unbound. Build the
  # always-nonempty Python argv through the function's positional parameters
  # so a backup with no special targets remains portable on stock macOS.
  local params_backup_source=""
  [ -f "$WORKSPACE_DIR/params.yaml" ] && \
    params_backup_source="$WORKSPACE_DIR/params.yaml"
  set -- \
    "$MEMORY_SRC" \
    "$EXOCORTEX_DST" \
    "$EXOCORTEX_DST/$BACKUP_MANIFEST_NAME" \
    "$EXOCORTEX_DST/$BACKUP_QUARANTINE_NAME" \
    "$params_backup_source"
  [ -f "$WORKSPACE_DIR/params.yaml" ] && set -- "$@" "params.yaml"
  [ -f "$MEMORY_SRC/day-rhythm-config.yaml" ] && \
    set -- "$@" "day-rhythm-config.yaml"
  [ -f "$WORKSPACE_DIR/CLAUDE.md" ] && set -- "$@" "CLAUDE.md"
  [ -f "$WORKSPACE_DIR/AGENTS.md" ] && set -- "$@" "AGENTS.md"

  "$STDLIB_PYTHON3" - "$@" <<'PYEOF'
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import sys
import time
import unicodedata
import uuid

# issue #933/#1099: fcntl does not exist on Windows. The POSIX transaction
# journal below (fcntl.flock at the lock acquisition near the bottom of this
# script) never runs on Windows -- dispatch exits through main_windows()
# first -- but the unconditional import used to crash before that dispatch
# was even reached, which took out the already-reviewed Windows branch along
# with it (WP-7 F171, #911).
if os.name != "nt":
    import fcntl


source_root = Path(sys.argv[1])
destination_root = Path(sys.argv[2])
manifest_path = Path(sys.argv[3])
quarantine_path = Path(sys.argv[4])
quarantine_root = destination_root / ".day-close-backup-quarantine"
lock_path = destination_root / ".day-close-backup.lock"
params_source = Path(sys.argv[5]) if sys.argv[5] else None
active_special_targets = set(sys.argv[6:])
protected_files = {
    "CLAUDE.md",
    "AGENTS.md",
    "day-rhythm-config.yaml",
    "params.yaml",
    manifest_path.name,
    quarantine_path.name,
    lock_path.name,
}
protected_roots = {
    ".git",
    quarantine_root.name,
    "extensions",
    "agent-fault-profile",
    "hindsight",
    "decisions",
    "rules",
}
hash_pattern = re.compile(r"[0-9a-f]{64}")

# issue #911: the POSIX implementation below needs fcntl and os.*(dir_fd=...),
# neither available on Windows Python, and cannot run there at all. This
# branch is a deliberately smaller Windows counterpart, not a port: consensus
# from peer review (WP-7 F171, 24.09) was to under-promise rather than fake
# parity with the POSIX transaction journal (hardlink quarantine, TOCTOU
# hardening, NFKC+casefold path canonicalization) --
#   - no deletion of stale files and no carrying their entries forward in the
#     new manifest (a carried-forward entry can go stale itself between the
#     hash check and the manifest write, with nothing here to catch it --
#     the same race a reviewer found in an earlier draft of this branch);
#   - cooperative locking is the existing precopy marker file, not a second,
#     Windows-only lock primitive (msvcrt.locking) nothing else honors;
#   - os.replace() is not atomic on Windows when the destination is held
#     open by another process; a locked destination is skipped with a
#     warning, not treated as a fatal error for the whole run.
# The manifest this branch writes is always a SUBSET of what a POSIX run
# would produce (only files this run actually copied) -- files it does not
# mention are simply untracked, never silently deleted, by this branch or by
# a later POSIX run reading its manifest.
def is_windows_shell():
    return os.name == "nt"


def main_windows():
    if not destination_root.is_dir():
        warn(f"destination root is not a directory: {destination_root}")
        raise SystemExit(1)

    reserved_stems = {
        "CON", "PRN", "AUX", "NUL",
        *(f"COM{i}" for i in range(1, 10)),
        *(f"LPT{i}" for i in range(1, 10)),
    }

    def reject_unsafe_component(component):
        if (
            not component
            or component in {".", ".."}
            or component != component.strip()
            or component.endswith(".")
            or any(ch in component for ch in '<>:"|?*')
            or any(ord(ch) < 32 for ch in component)
        ):
            raise ValueError(f"unsafe path component for Windows: {component!r}")
        stem = component.rsplit(".", 1)[0].upper()
        if stem in reserved_stems:
            raise ValueError(f"reserved Windows device name: {component!r}")

    def owned_relative_windows(raw):
        if not isinstance(raw, str) or not raw or "\\" in raw or ":" in raw:
            raise ValueError(f"unsafe manifest path: {raw!r}")
        relative = PurePosixPath(raw)
        if relative.is_absolute():
            raise ValueError(f"unsafe manifest path: {raw!r}")
        parts = relative.parts
        if not parts or any(part in {"", ".", ".."} for part in parts):
            raise ValueError(f"unsafe manifest path: {raw!r}")
        for part in parts:
            reject_unsafe_component(part)
        head = parts[0]
        # Cold review, WP-7 F171: an exact-string check here missed a
        # same-named-but-different-case file (e.g. "Day-Rhythm-Config.yaml"),
        # which is the SAME filesystem object as the real, protected one on
        # any case-insensitive filesystem -- Windows always, and this
        # machine's own APFS by default. protected_alias()/canonical_
        # component() (defined above, NFKC+casefold) are the same check the
        # POSIX branch already uses in validate_owned_relative() -- reuse
        # them instead of a second, weaker one.
        if head in protected_roots or (len(parts) == 1 and head in protected_files):
            raise ValueError(f"manifest path is protected: {raw!r}")
        if protected_alias(parts) is not None:
            raise ValueError(f"manifest path aliases a protected path: {raw!r}")
        return relative

    def is_reparse_point(path):
        try:
            st = path.lstat()
        except OSError:
            return False
        attrs = getattr(st, "st_file_attributes", 0)
        return path.is_symlink() or bool(attrs & getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", 0x400))

    def discover_windows():
        discovered = {}
        for directory, subdirectories, filenames in os.walk(source_root, followlinks=False):
            relative_dir = Path(directory).relative_to(source_root)
            parts = relative_dir.parts
            kept = []
            for name in sorted(subdirectories):
                child = Path(directory) / name
                if not parts and name in protected_roots:
                    continue
                # Cold review, WP-7 F171: this warning used to only fire for
                # a reparse point below the top level -- a top-level one
                # (e.g. memory/ itself symlinked, or an early sibling) hit
                # the protected_roots branch above and was skipped silently.
                if is_reparse_point(child):
                    warn(f"skipped reparse point directory: {child}")
                    continue
                kept.append(name)
            subdirectories[:] = kept
            for name in sorted(filenames):
                if Path(name).suffix not in {".md", ".yaml", ".yml"}:
                    continue
                if not parts and name in protected_files:
                    continue
                path = Path(directory) / name
                if is_reparse_point(path):
                    warn(f"skipped reparse point file: {path}")
                    continue
                raw = PurePosixPath(*parts, name).as_posix()
                try:
                    owned_relative_windows(raw)
                except ValueError as error:
                    warn(f"source file skipped ({error}): {raw}")
                    continue
                discovered[raw] = path
        return discovered

    def atomic_write_windows(target, data):
        temporary = target.with_name(f".{target.name}.tmp-{os.getpid()}")
        try:
            # Cold review, WP-7 F171: mkdir() used to sit outside this try,
            # so a stale non-directory at an intermediate path component
            # crashed the whole run instead of skipping this one file, same
            # as the write/replace failures below already handle.
            target.parent.mkdir(parents=True, exist_ok=True)
            with open(temporary, "wb") as stream:
                stream.write(data)
                stream.flush()
                os.fsync(stream.fileno())
            os.replace(temporary, target)
            return True
        except OSError as error:
            # Not atomic on Windows when the destination is held open by
            # another process (Codex, WP-7 F171 review) -- degrade to a
            # skip-with-warning for this one file, not a fatal run.
            warn(f"could not publish {target.name} (destination busy?): {error}")
            return False
        finally:
            if temporary.exists():
                try:
                    temporary.unlink()
                except OSError:
                    pass

    lock_marker = destination_root / lock_path.name
    if lock_marker.exists():
        warn(
            f"lock marker present ({lock_marker.name}) -- another backup may be "
            "running, or one crashed and left it behind; refusing to start. If no "
            "backup is actually running, delete this file and retry."
        )
        raise SystemExit(1)
    try:
        lock_marker.write_text("windows-backup\n", encoding="ascii")
    except OSError as error:
        # Cold review, WP-7 F171: write_text() is open+write+close, not
        # atomic -- a failure partway through (e.g. ENOSPC) can leave a
        # partial file that then permanently blocks every future run with
        # no diagnostic pointing at this one. Clean up before exiting.
        try:
            lock_marker.unlink()
        except FileNotFoundError:
            pass
        warn(f"could not create lock marker: {error}")
        raise SystemExit(1)

    try:
        write_precopy_journal_windows()
        sources = discover_windows()
        copied = {}
        for raw, path in sources.items():
            try:
                data = path.read_bytes()
            except OSError as error:
                warn(f"source file unreadable, skipped: {raw} ({error})")
                continue
            digest = hashlib.sha256(data).hexdigest()
            target = destination_root.joinpath(*PurePosixPath(raw).parts)
            if atomic_write_windows(target, data):
                copied[raw] = digest
        if params_source is not None and "params.yaml" in active_special_targets:
            try:
                atomic_write_windows(destination_root / "params.yaml", params_source.read_bytes())
            except OSError as error:
                warn(f"params.yaml not published: {error}")
        manifest_path.write_bytes(manifest_payload(copied))
        try:
            quarantine_path.unlink()
        except FileNotFoundError:
            pass
        except OSError as error:
            # Cold review, WP-7 F171: copying and the manifest write above
            # already succeeded -- a transient failure on this purely
            # cosmetic cleanup step must not turn a real success into a
            # reported "backup failed" by escalating to the outer handler.
            warn(f"precopy marker left behind (harmless, cleared on next run): {error}")
        print(f"owned memory files (windows compatibility mode): {len(copied)}", file=sys.stderr)
    finally:
        try:
            lock_marker.unlink()
        except FileNotFoundError:
            pass


def write_precopy_journal_windows():
    quarantine_path.write_bytes(b'{"schema_version":1,"state":"precopy"}\n')


# Dispatch happens at the bottom of the script, after every function this
# branch calls (manifest_payload among them) is defined -- see the matching
# `if is_windows_shell():` right before the POSIX module-level flow starts.


class PreflightError(RuntimeError):
    pass


def warn(message):
    print(f"⚠ day-close backup: {message}", file=sys.stderr)


def canonical_component(component):
    normalized = unicodedata.normalize(
        "NFKC", unicodedata.normalize("NFKC", component).casefold()
    )
    if (
        not normalized
        or normalized in {".", ".."}
        or "/" in normalized
        or "\\" in normalized
        or any(
            ord(character) < 32
            or ord(character) == 127
            or 0xD800 <= ord(character) <= 0xDFFF
            for character in normalized
        )
    ):
        raise ValueError(f"unsafe canonical path component: {component!r}")
    return normalized


def canonical_path(parts):
    return tuple(canonical_component(part) for part in parts)


protected_file_keys = {
    canonical_component(name): name for name in protected_files
}
protected_root_keys = {
    canonical_component(name): name for name in protected_roots
}


def validate_lexical(raw):
    if not isinstance(raw, str) or not raw or "\\" in raw:
        raise ValueError("path must be a non-empty POSIX relative path")
    if any(ord(character) < 32 or ord(character) == 127 for character in raw):
        raise ValueError("path contains a control character")
    raw_parts = raw.split("/")
    if any(part in {"", ".", ".."} for part in raw_parts):
        raise ValueError("path contains an empty/dot/traversal segment")
    relative = PurePosixPath(raw)
    if relative.is_absolute():
        raise ValueError("absolute path")
    root = os.path.abspath(destination_root)
    candidate = os.path.abspath(os.path.join(root, relative.as_posix()))
    if os.path.commonpath((root, candidate)) != root:
        raise ValueError("path escapes destination root")
    return relative


def is_exact_protected(parts):
    return len(parts) == 1 and (
        parts[0] in protected_files or parts[0] in protected_roots
    )


def protected_alias(parts):
    first_key = canonical_component(parts[0])
    if first_key in protected_root_keys and parts[0] != protected_root_keys[first_key]:
        return protected_root_keys[first_key]
    if len(parts) == 1:
        file_key = canonical_component(parts[0])
        if file_key in protected_file_keys and parts[0] != protected_file_keys[file_key]:
            return protected_file_keys[file_key]
    return None


def validate_owned_relative(raw):
    relative = validate_lexical(raw)
    parts = relative.parts
    if len(parts) == 1 and parts[0] in protected_files:
        raise ValueError("protected path")
    if parts[0] in protected_roots:
        raise ValueError("protected path")
    alias = protected_alias(parts)
    if alias is not None:
        raise ValueError(f"path aliases protected path {alias!r}")
    return relative


def stat_identity(value):
    return (
        value.st_dev,
        value.st_ino,
        value.st_mode,
        value.st_size,
        getattr(value, "st_mtime_ns", int(value.st_mtime * 1_000_000_000)),
        getattr(value, "st_ctime_ns", int(value.st_ctime * 1_000_000_000)),
    )


def same_file_content_identity(actual, expected):
    # Creating the retained hard link legitimately updates ctime. Device,
    # inode, mode, size and mtime still identify the exact inspected bytes.
    return tuple(actual[:5]) == tuple(expected[:5])


def exact_entry_stat(parent_descriptor, component):
    matches = [
        name
        for name in os.listdir(parent_descriptor)
        if canonical_component(name) == canonical_component(component)
    ]
    if not matches:
        return None
    if len(matches) != 1 or matches[0] != component:
        names = ", ".join(repr(name) for name in matches)
        raise PreflightError(
            f"destination alias collision for {component!r}: {names}"
        )
    try:
        return os.stat(component, dir_fd=parent_descriptor, follow_symlinks=False)
    except FileNotFoundError as error:
        raise PreflightError(
            f"destination entry changed during inspection: {component}"
        ) from error


def open_destination_parent(relative, create_parents):
    parts = validate_lexical(relative).parts
    descriptor = os.dup(destination_root_descriptor)
    try:
        for component in parts[:-1]:
            entry_stat = exact_entry_stat(descriptor, component)
            if entry_stat is None:
                if not create_parents:
                    os.close(descriptor)
                    return None
                os.mkdir(component, mode=0o700, dir_fd=descriptor)
                os.fsync(descriptor)
                # direct stat avoids os.listdir fd-position issue on btrfs (issue #1181)
                try:
                    entry_stat = os.stat(component, dir_fd=descriptor, follow_symlinks=False)
                except FileNotFoundError:
                    entry_stat = None
            if entry_stat is None or not stat.S_ISDIR(entry_stat.st_mode):
                raise PreflightError(
                    f"destination intermediate component is not a directory: {component}"
                )
            child_descriptor = os.open(
                component,
                os.O_RDONLY
                | getattr(os, "O_DIRECTORY", 0)
                | getattr(os, "O_NOFOLLOW", 0),
                dir_fd=descriptor,
            )
            child_stat = os.fstat(child_descriptor)
            if (
                child_stat.st_dev != entry_stat.st_dev
                or child_stat.st_ino != entry_stat.st_ino
                or not stat.S_ISDIR(child_stat.st_mode)
            ):
                os.close(child_descriptor)
                raise PreflightError(
                    f"destination directory changed during traversal: {component}"
                )
            os.close(descriptor)
            descriptor = child_descriptor
        return descriptor, parts[-1]
    except Exception:
        try:
            os.close(descriptor)
        except OSError:
            pass
        raise


def open_bound_regular(parent_descriptor, component, expected_identity=None):
    entry_stat = exact_entry_stat(parent_descriptor, component)
    if entry_stat is None:
        return None
    if not stat.S_ISREG(entry_stat.st_mode):
        raise PreflightError(f"destination entry is not a regular file: {component}")
    descriptor = os.open(
        component,
        os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0),
        dir_fd=parent_descriptor,
    )
    opened_stat = os.fstat(descriptor)
    opened_identity = stat_identity(opened_stat)
    if opened_identity != stat_identity(entry_stat) or (
        expected_identity is not None and opened_identity != expected_identity
    ):
        os.close(descriptor)
        raise PreflightError(f"destination identity changed before open: {component}")
    current_stat = exact_entry_stat(parent_descriptor, component)
    if current_stat is None or stat_identity(current_stat) != opened_identity:
        os.close(descriptor)
        raise PreflightError(f"destination identity changed after open: {component}")
    return descriptor, opened_identity


def digest_descriptor(descriptor):
    result = hashlib.sha256()
    os.lseek(descriptor, 0, os.SEEK_SET)
    while True:
        chunk = os.read(descriptor, 1024 * 1024)
        if not chunk:
            break
        result.update(chunk)
    return result.hexdigest()


def read_bound_bytes(parent_descriptor, component):
    bound_file = open_bound_regular(parent_descriptor, component)
    if bound_file is None:
        return None
    descriptor, identity = bound_file
    try:
        chunks = []
        while True:
            chunk = os.read(descriptor, 1024 * 1024)
            if not chunk:
                break
            chunks.append(chunk)
        if stat_identity(os.fstat(descriptor)) != identity:
            raise PreflightError(f"destination changed while reading: {component}")
    finally:
        os.close(descriptor)
    current_stat = exact_entry_stat(parent_descriptor, component)
    if current_stat is None or stat_identity(current_stat) != identity:
        raise PreflightError(f"destination identity changed after read: {component}")
    return b"".join(chunks)


def create_temporary_file(parent_descriptor, mode):
    for _attempt in range(100):
        temporary_name = f".day-close-tmp-{uuid.uuid4().hex}"
        try:
            descriptor = os.open(
                temporary_name,
                os.O_WRONLY
                | os.O_CREAT
                | os.O_EXCL
                | getattr(os, "O_NOFOLLOW", 0),
                mode,
                dir_fd=parent_descriptor,
            )
            return descriptor, temporary_name
        except FileExistsError:
            continue
    raise PreflightError("could not allocate a unique destination temporary file")


def test_barrier(point, relative):
    if os.environ.get("IWE_DAY_CLOSE_TESTING") != "1":
        return
    if os.environ.get("IWE_DAY_CLOSE_TEST_POINT") != f"{point}:{relative}":
        return
    if os.environ.get("IWE_DAY_CLOSE_TEST_FAILURE") == "1":
        raise PreflightError(f"injected test failure: {point}:{relative}")
    raw_directory = os.environ.get("IWE_DAY_CLOSE_TEST_BARRIER")
    if not raw_directory:
        raise PreflightError("test barrier directory is missing")
    directory = Path(raw_directory)
    if not directory.is_dir() or directory.is_symlink():
        raise PreflightError("test barrier directory is unsafe")
    ready = directory / "ready"
    release = directory / "release"
    ready.write_text(f"{point}:{relative}\n", encoding="utf-8")
    deadline = time.monotonic() + 15
    while not release.exists():
        if time.monotonic() >= deadline:
            raise PreflightError(f"test barrier timed out: {point}:{relative}")
        time.sleep(0.01)


def capture_identity(path):
    try:
        link_stat = path.lstat()
        target_stat = path.stat()
    except OSError as error:
        raise PreflightError(f"source stat failed: {path} ({error})") from error
    return stat_identity(link_stat), stat_identity(target_stat)


def verify_identity(path, expected_link, expected_target):
    current_link, current_target = capture_identity(path)
    if current_link != expected_link or current_target != expected_target:
        raise PreflightError(f"source identity changed during backup: {path}")


def reject_duplicate_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate JSON key: {key!r}")
        result[key] = value
    return result


def load_json_bytes(content):
    return json.loads(
        content.decode("utf-8"), object_pairs_hook=reject_duplicate_keys
    )


def load_previous_manifest():
    try:
        manifest_stat = exact_entry_stat(
            destination_root_descriptor, manifest_path.name
        )
        if manifest_stat is None:
            return {}
        if stat.S_ISLNK(manifest_stat.st_mode):
            warn(
                "manifest is a symlink; stale deletion disabled and the link will be replaced"
            )
            return {}
        content = read_bound_bytes(destination_root_descriptor, manifest_path.name)
        if content is None:
            return {}
        payload = load_json_bytes(content)
        if not isinstance(payload, dict) or payload.get("schema_version") != 1:
            raise ValueError("schema_version must equal 1")
        files = payload.get("files")
        if not isinstance(files, dict):
            raise ValueError("files must be an object")
        validated = {}
        canonical_entries = {}
        for raw_path, old_hash in files.items():
            relative = validate_owned_relative(raw_path)
            if not isinstance(old_hash, str) or not hash_pattern.fullmatch(old_hash):
                raise ValueError(f"invalid sha256 for {raw_path!r}")
            key = canonical_path(relative.parts)
            if key in canonical_entries and canonical_entries[key] != relative.as_posix():
                raise ValueError(
                    f"manifest path collision: {canonical_entries[key]!r} / {relative.as_posix()!r}"
                )
            canonical_entries[key] = relative.as_posix()
            validated[relative.as_posix()] = old_hash
        return validated
    except (OSError, UnicodeError, json.JSONDecodeError, ValueError) as error:
        warn(f"manifest invalid ({error}); stale deletion disabled")
        return {}


def discover_sources():
    discovered = {}
    directory_identities = {}
    canonical_entries = {}
    source_namespace = {}

    root_link, root_target = capture_identity(source_root)
    if not stat.S_ISDIR(root_target[2]):
        raise PreflightError(f"memory source is not a directory: {source_root}")
    directory_identities[source_root] = (root_link, root_target)

    def register(relative, entry_kind):
        raw = relative.as_posix()
        validate_lexical(raw)
        parts = relative.parts
        if not is_exact_protected(parts):
            alias = protected_alias(parts)
            if alias is not None:
                raise PreflightError(
                    f"source path {raw!r} aliases protected path {alias!r}"
                )
        key = canonical_path(parts)
        previous = canonical_entries.get(key)
        if previous is not None and previous != (raw, entry_kind):
            raise PreflightError(
                "source path collision after NFKC+casefold: "
                f"{previous[0]!r} ({previous[1]}) / {raw!r} ({entry_kind})"
            )
        canonical_entries[key] = (raw, entry_kind)
        if not is_exact_protected(parts):
            source_namespace[raw] = entry_kind

    def scan(directory, relative_parts):
        try:
            with os.scandir(directory) as iterator:
                entries = sorted(list(iterator), key=lambda item: item.name)
        except OSError as error:
            raise PreflightError(f"source directory scan failed: {directory} ({error})") from error

        for entry in entries:
            relative = PurePosixPath(*(relative_parts + (entry.name,)))
            raw = relative.as_posix()
            try:
                link_stat = entry.stat(follow_symlinks=False)
            except OSError as error:
                raise PreflightError(f"source lstat failed: {raw} ({error})") from error

            if is_exact_protected(relative.parts):
                register(relative, "protected")
                continue

            if stat.S_ISLNK(link_stat.st_mode):
                try:
                    target_stat = entry.stat(follow_symlinks=True)
                except OSError as error:
                    raise PreflightError(f"source symlink target stat failed: {raw} ({error})") from error
                if stat.S_ISDIR(target_stat.st_mode):
                    register(relative, "directory-symlink")
                    raise PreflightError(
                        f"unprotected source directory symlink is unsupported: {raw}"
                    )
                if stat.S_ISREG(target_stat.st_mode):
                    entry_kind = "file"
                else:
                    entry_kind = "special"
            elif stat.S_ISDIR(link_stat.st_mode):
                entry_kind = "directory"
                target_stat = link_stat
            elif stat.S_ISREG(link_stat.st_mode):
                entry_kind = "file"
                target_stat = link_stat
            else:
                entry_kind = "special"
                target_stat = link_stat

            register(relative, entry_kind)
            if entry_kind == "directory":
                path = Path(entry.path)
                directory_identities[path] = (
                    stat_identity(link_stat),
                    stat_identity(target_stat),
                )
                scan(path, relative_parts + (entry.name,))
                continue
            if entry_kind == "special":
                if Path(entry.name).suffix in {".md", ".yaml", ".yml"}:
                    raise PreflightError(f"source backup candidate is not a regular file: {raw}")
                continue
            source = Path(entry.path)
            if source.suffix not in {".md", ".yaml", ".yml"}:
                continue
            discovered[raw] = {
                "path": source,
                "link_identity": stat_identity(link_stat),
                "target_identity": stat_identity(target_stat),
            }

    scan(source_root, ())
    return discovered, directory_identities, source_namespace


def preflight_destination_target(relative, final_kind="file"):
    components = validate_lexical(relative).parts
    parent_descriptor = os.dup(destination_root_descriptor)
    try:
        for index, component in enumerate(components):
            entry_stat = exact_entry_stat(parent_descriptor, component)
            if entry_stat is None:
                return
            is_final = index == len(components) - 1
            if not is_final:
                if not stat.S_ISDIR(entry_stat.st_mode):
                    raise PreflightError(
                        "destination intermediate component is not a directory: "
                        f"{relative}"
                    )
                child_descriptor = os.open(
                    component,
                    os.O_RDONLY
                    | getattr(os, "O_DIRECTORY", 0)
                    | getattr(os, "O_NOFOLLOW", 0),
                    dir_fd=parent_descriptor,
                )
                child_stat = os.fstat(child_descriptor)
                if (
                    child_stat.st_dev != entry_stat.st_dev
                    or child_stat.st_ino != entry_stat.st_ino
                    or not stat.S_ISDIR(child_stat.st_mode)
                ):
                    os.close(child_descriptor)
                    raise PreflightError(
                        f"destination directory changed during preflight: {relative}"
                    )
                os.close(parent_descriptor)
                parent_descriptor = child_descriptor
                continue
            if final_kind == "file" and stat.S_ISDIR(entry_stat.st_mode):
                raise PreflightError(
                    f"destination type mismatch (directory vs file): {relative}"
                )
            if final_kind == "file" and not (
                stat.S_ISREG(entry_stat.st_mode)
                or stat.S_ISLNK(entry_stat.st_mode)
            ):
                raise PreflightError(f"destination is non-regular: {relative}")
            if final_kind == "directory" and not stat.S_ISDIR(entry_stat.st_mode):
                raise PreflightError(
                    f"destination type mismatch (file vs directory): {relative}"
                )
    finally:
        os.close(parent_descriptor)


def preflight_destination(source_namespace, previous_files):
    for relative, entry_kind in sorted(source_namespace.items()):
        if entry_kind == "directory":
            preflight_destination_target(relative, final_kind="directory")
        elif entry_kind == "file":
            preflight_destination_target(relative)
    for relative in sorted(previous_files):
        preflight_destination_target(relative)
    reserved_file_targets = protected_files | active_special_targets
    for target in sorted(reserved_file_targets):
        preflight_destination_target(target)
    for target in sorted(protected_roots):
        preflight_destination_target(target, final_kind="directory")


def verify_source_tree(directory_identities):
    for path, identities in directory_identities.items():
        verify_identity(path, identities[0], identities[1])


def atomic_copy(record, relative):
    parent_descriptor, destination_name = open_destination_parent(
        relative, create_parents=True
    )
    descriptor = None
    temporary_name = None
    try:
        destination_stat = exact_entry_stat(parent_descriptor, destination_name)
        if destination_stat is not None and not (
            stat.S_ISLNK(destination_stat.st_mode)
            or stat.S_ISREG(destination_stat.st_mode)
        ):
            warn(f"non-regular destination preserved; copy skipped: {relative}")
            return None
        destination_identity = (
            None if destination_stat is None else stat_identity(destination_stat)
        )

        descriptor, temporary_name = create_temporary_file(parent_descriptor, 0o600)
        source = record["path"]
        verify_identity(source, record["link_identity"], record["target_identity"])
        source_descriptor = os.open(source, os.O_RDONLY)
        try:
            opened_identity = stat_identity(os.fstat(source_descriptor))
            verify_identity(source, record["link_identity"], record["target_identity"])
        except Exception:
            os.close(source_descriptor)
            raise
        if opened_identity != record["target_identity"]:
            os.close(source_descriptor)
            raise PreflightError(f"source identity changed before open: {relative}")
        copied_digest = hashlib.sha256()
        os.fchmod(descriptor, stat.S_IMODE(record["target_identity"][2]))
        with os.fdopen(source_descriptor, "rb") as source_stream, os.fdopen(descriptor, "wb") as target_stream:
            for chunk in iter(lambda: source_stream.read(1024 * 1024), b""):
                target_stream.write(chunk)
                copied_digest.update(chunk)
            target_stream.flush()
            os.fsync(target_stream.fileno())
        verify_identity(source, record["link_identity"], record["target_identity"])
        test_barrier("copy-before-publish", relative)
        current_stat = exact_entry_stat(parent_descriptor, destination_name)
        current_identity = None if current_stat is None else stat_identity(current_stat)
        if current_identity != destination_identity:
            raise PreflightError(
                f"destination changed while copy was staged: {relative}"
            )
        # Descriptor-relative replace binds the operation to the inspected
        # directory. Replacing a final symlink replaces only its entry.
        os.replace(
            temporary_name,
            destination_name,
            src_dir_fd=parent_descriptor,
            dst_dir_fd=parent_descriptor,
        )
        os.fsync(parent_descriptor)
        return copied_digest.hexdigest()
    except Exception:
        if descriptor is not None:
            try:
                os.close(descriptor)
            except OSError:
                pass
        if temporary_name is not None:
            try:
                os.unlink(temporary_name, dir_fd=parent_descriptor)
            except FileNotFoundError:
                pass
        raise
    finally:
        os.close(parent_descriptor)


def build_stale_plan(previous, current_paths, txid):
    entries = []
    for relative, expected_hash in sorted(previous.items()):
        if relative in current_paths:
            continue
        bound_parent = open_destination_parent(relative, create_parents=False)
        if bound_parent is None:
            continue
        parent_descriptor, destination_name = bound_parent
        try:
            destination_stat = exact_entry_stat(parent_descriptor, destination_name)
            if destination_stat is None:
                continue
            if not stat.S_ISREG(destination_stat.st_mode):
                warn(f"stale non-regular path preserved: {relative}")
                continue
            bound_file = open_bound_regular(parent_descriptor, destination_name)
            if bound_file is None:
                raise PreflightError(f"stale path vanished during planning: {relative}")
            file_descriptor, destination_identity = bound_file
            try:
                actual_hash = digest_descriptor(file_descriptor)
                if stat_identity(os.fstat(file_descriptor)) != destination_identity:
                    raise PreflightError(
                        f"stale file changed while hashing: {relative}"
                    )
            finally:
                os.close(file_descriptor)
            current_stat = exact_entry_stat(parent_descriptor, destination_name)
            if (
                current_stat is None
                or stat_identity(current_stat) != destination_identity
            ):
                raise PreflightError(f"stale path changed during planning: {relative}")
            if actual_hash != expected_hash:
                warn(f"modified formerly-owned file preserved: {relative}")
                continue
            entries.append(
                {
                    "path": relative,
                    "sha256": expected_hash,
                    "destination_identity": list(destination_identity),
                    "quarantine_rel": f"{txid}/{relative}",
                }
            )
        finally:
            os.close(parent_descriptor)
    return entries


def atomic_write(path, content, mode):
    if path.parent != destination_root:
        raise PreflightError(f"atomic root write has an invalid target: {path}")
    parent_descriptor = os.dup(destination_root_descriptor)
    descriptor = None
    temporary_name = None
    try:
        destination_stat = exact_entry_stat(parent_descriptor, path.name)
        destination_identity = (
            None if destination_stat is None else stat_identity(destination_stat)
        )
        descriptor, temporary_name = create_temporary_file(parent_descriptor, mode)
        os.fchmod(descriptor, mode)
        with os.fdopen(descriptor, "wb") as stream:
            stream.write(content)
            stream.flush()
            os.fsync(stream.fileno())
        current_stat = exact_entry_stat(parent_descriptor, path.name)
        current_identity = None if current_stat is None else stat_identity(current_stat)
        if current_identity != destination_identity:
            raise PreflightError(f"root target changed while staging: {path.name}")
        os.replace(
            temporary_name,
            path.name,
            src_dir_fd=parent_descriptor,
            dst_dir_fd=parent_descriptor,
        )
        os.fsync(parent_descriptor)
    except Exception:
        if descriptor is not None:
            try:
                os.close(descriptor)
            except OSError:
                pass
        if temporary_name is not None:
            try:
                os.unlink(temporary_name, dir_fd=parent_descriptor)
            except FileNotFoundError:
                pass
        raise
    finally:
        os.close(parent_descriptor)


def write_precopy_journal():
    atomic_write(
        quarantine_path,
        b'{"schema_version":1,"state":"precopy"}\n',
        0o600,
    )


def clear_quarantine():
    journal_stat = exact_entry_stat(
        destination_root_descriptor, quarantine_path.name
    )
    if journal_stat is None or not stat.S_ISREG(journal_stat.st_mode):
        raise PreflightError("quarantine journal changed before clear")
    os.unlink(quarantine_path.name, dir_fd=destination_root_descriptor)
    os.fsync(destination_root_descriptor)


def manifest_payload(files):
    validated_files = {}
    for raw_path, content_hash in files.items():
        relative = validate_owned_relative(raw_path)
        if not hash_pattern.fullmatch(content_hash):
            raise ValueError(f"invalid sha256 for {raw_path!r}")
        validated_files[relative.as_posix()] = content_hash
    return json.dumps(
        {"schema_version": 1, "files": dict(sorted(validated_files.items()))},
        ensure_ascii=False,
        indent=2,
    ).encode("utf-8") + b"\n"


def validate_journal_entry(entry, txid):
    if not isinstance(entry, dict):
        raise ValueError("journal entry must be an object")
    relative = validate_owned_relative(entry.get("path"))
    expected_hash = entry.get("sha256")
    identity = entry.get("destination_identity")
    quarantine_rel = entry.get("quarantine_rel")
    if not isinstance(expected_hash, str) or not hash_pattern.fullmatch(expected_hash):
        raise ValueError("journal entry has invalid sha256")
    if not (
        isinstance(identity, list)
        and len(identity) == 6
        and all(isinstance(value, int) for value in identity)
    ):
        raise ValueError("journal entry has invalid destination identity")
    expected_quarantine = f"{txid}/{relative.as_posix()}"
    if quarantine_rel != expected_quarantine:
        raise ValueError("journal quarantine path does not match transaction/path")
    return {
        "path": relative.as_posix(),
        "sha256": expected_hash,
        "destination_identity": identity,
        "quarantine_rel": quarantine_rel,
    }


def load_active_journal():
    journal_stat = exact_entry_stat(
        destination_root_descriptor, quarantine_path.name
    )
    if journal_stat is None:
        return None
    if stat.S_ISLNK(journal_stat.st_mode):
        raise PreflightError("quarantine journal must not be a symlink")
    if not stat.S_ISREG(journal_stat.st_mode):
        raise PreflightError("quarantine journal is not a regular file")
    content = read_bound_bytes(destination_root_descriptor, quarantine_path.name)
    if content is None:
        raise PreflightError("quarantine journal vanished during read")
    payload = load_json_bytes(content)
    if not isinstance(payload, dict) or payload.get("schema_version") != 1:
        raise ValueError("quarantine journal schema_version must equal 1")
    state = payload.get("state")
    if state in {"precopy", "incomplete"}:
        return {"schema_version": 1, "state": "precopy"}
    if state != "planned":
        raise ValueError("quarantine journal state is invalid")
    txid = payload.get("txid")
    target_hash = payload.get("target_manifest_sha256")
    raw_entries = payload.get("entries")
    if not isinstance(txid, str) or not re.fullmatch(r"[0-9a-f]{32}", txid):
        raise ValueError("quarantine journal txid is invalid")
    if not isinstance(target_hash, str) or not hash_pattern.fullmatch(target_hash):
        raise ValueError("quarantine journal target manifest hash is invalid")
    if not isinstance(raw_entries, list):
        raise ValueError("quarantine journal entries must be an array")
    entries = [validate_journal_entry(entry, txid) for entry in raw_entries]
    paths = [entry["path"] for entry in entries]
    if len(paths) != len(set(paths)):
        raise ValueError("quarantine journal contains duplicate paths")
    return {
        "schema_version": 1,
        "state": "planned",
        "txid": txid,
        "target_manifest_sha256": target_hash,
        "entries": entries,
    }


def write_planned_journal(txid, target_hash, entries):
    payload = json.dumps(
        {
            "schema_version": 1,
            "state": "planned",
            "txid": txid,
            "target_manifest_sha256": target_hash,
            "entries": entries,
        },
        ensure_ascii=False,
        indent=2,
    ).encode("utf-8") + b"\n"
    atomic_write(quarantine_path, payload, 0o600)


def open_quarantine_parent(entry, create_parents):
    relative = f"{quarantine_root.name}/{entry['quarantine_rel']}"
    return open_destination_parent(relative, create_parents=create_parents)


def retained_entry_exists(entry):
    bound_parent = open_quarantine_parent(entry, create_parents=False)
    if bound_parent is None:
        return False
    parent_descriptor, retained_name = bound_parent
    try:
        return exact_entry_stat(parent_descriptor, retained_name) is not None
    finally:
        os.close(parent_descriptor)


def move_stale_to_quarantine(entry):
    relative = entry["path"]
    expected_hash = entry["sha256"]
    expected_identity = tuple(entry["destination_identity"])
    live_parent = open_destination_parent(relative, create_parents=False)
    retained_parent = open_quarantine_parent(entry, create_parents=True)
    retained_parent_descriptor, retained_name = retained_parent
    live_parent_descriptor = None
    try:
        if live_parent is not None:
            live_parent_descriptor, live_name = live_parent
            live_stat = exact_entry_stat(live_parent_descriptor, live_name)
        else:
            live_name = PurePosixPath(relative).name
            live_stat = None
        retained_stat = exact_entry_stat(
            retained_parent_descriptor, retained_name
        )
        if retained_stat is not None:
            if live_stat is not None:
                if not (
                    stat.S_ISREG(live_stat.st_mode)
                    and stat.S_ISREG(retained_stat.st_mode)
                    and live_stat.st_dev == retained_stat.st_dev
                    and live_stat.st_ino == retained_stat.st_ino
                    and same_file_content_identity(
                        stat_identity(live_stat), expected_identity
                    )
                ):
                    raise PreflightError(
                        f"stale path exists both live and quarantined: {relative}"
                    )
                retained_file = open_bound_regular(
                    retained_parent_descriptor, retained_name
                )
                if retained_file is None:
                    raise PreflightError(
                        f"quarantined stale bytes vanished: {relative}"
                    )
                retained_descriptor, retained_identity = retained_file
                try:
                    retained_hash = digest_descriptor(retained_descriptor)
                finally:
                    os.close(retained_descriptor)
                current_live_stat = exact_entry_stat(
                    live_parent_descriptor, live_name
                )
                if (
                    retained_hash != expected_hash
                    or not same_file_content_identity(
                        retained_identity, expected_identity
                    )
                    or current_live_stat is None
                    or current_live_stat.st_dev != retained_stat.st_dev
                    or current_live_stat.st_ino != retained_stat.st_ino
                ):
                    raise PreflightError(
                        f"partial quarantine link changed during recovery: {relative}"
                    )
                os.unlink(live_name, dir_fd=live_parent_descriptor)
                os.fsync(live_parent_descriptor)
                os.fsync(retained_parent_descriptor)
                return
            retained_file = open_bound_regular(
                retained_parent_descriptor, retained_name
            )
            if retained_file is None:
                raise PreflightError(
                    f"quarantined stale bytes vanished: {relative}"
                )
            retained_descriptor, retained_identity = retained_file
            try:
                retained_hash = digest_descriptor(retained_descriptor)
            finally:
                os.close(retained_descriptor)
            if (
                retained_hash != expected_hash
                or not same_file_content_identity(
                    retained_identity, expected_identity
                )
            ):
                raise PreflightError(
                    f"quarantined stale bytes are ambiguous: {relative}"
                )
            return
        if live_stat is None or live_parent_descriptor is None:
            raise PreflightError(f"stale path vanished before quarantine move: {relative}")
        if not stat.S_ISREG(live_stat.st_mode):
            warn(f"stale non-regular path preserved during quarantine move: {relative}")
            return
        if stat_identity(live_stat) != expected_identity:
            warn(f"stale path changed before quarantine move and was preserved: {relative}")
            return
        live_file = open_bound_regular(
            live_parent_descriptor, live_name, expected_identity=expected_identity
        )
        if live_file is None:
            raise PreflightError(f"stale path vanished before quarantine move: {relative}")
        live_descriptor, live_identity = live_file
        try:
            live_hash = digest_descriptor(live_descriptor)
            if stat_identity(os.fstat(live_descriptor)) != live_identity:
                raise PreflightError(
                    f"stale file changed while verifying quarantine move: {relative}"
                )
        finally:
            os.close(live_descriptor)
        if live_hash != expected_hash:
            warn(f"stale path changed before quarantine move and was preserved: {relative}")
            return
        current_stat = exact_entry_stat(live_parent_descriptor, live_name)
        if current_stat is None or stat_identity(current_stat) != expected_identity:
            raise PreflightError(f"stale path changed before quarantine link: {relative}")
        test_barrier("stale-before-link", relative)

        # Link first with an exclusive destination name. This binds retained
        # bytes to the inspected inode before the live name is removed.
        os.link(
            live_name,
            retained_name,
            src_dir_fd=live_parent_descriptor,
            dst_dir_fd=retained_parent_descriptor,
            follow_symlinks=False,
        )
        retained_file = open_bound_regular(
            retained_parent_descriptor,
            retained_name,
        )
        if retained_file is None:
            raise PreflightError(f"stale quarantine link vanished: {relative}")
        retained_descriptor, retained_identity = retained_file
        try:
            retained_hash = digest_descriptor(retained_descriptor)
        finally:
            os.close(retained_descriptor)
        if (
            not same_file_content_identity(retained_identity, expected_identity)
            or retained_hash != expected_hash
        ):
            os.unlink(retained_name, dir_fd=retained_parent_descriptor)
            raise PreflightError(f"stale quarantine verification failed: {relative}")
        current_stat = exact_entry_stat(live_parent_descriptor, live_name)
        if current_stat is None or not same_file_content_identity(
            stat_identity(current_stat), expected_identity
        ):
            warn(f"stale path changed after quarantine link and was preserved: {relative}")
            return
        os.unlink(live_name, dir_fd=live_parent_descriptor)
        os.fsync(live_parent_descriptor)
        os.fsync(retained_parent_descriptor)
    finally:
        if live_parent_descriptor is not None:
            os.close(live_parent_descriptor)
        os.close(retained_parent_descriptor)


def recover_active_journal(journal):
    if journal is None:
        return False
    if journal["state"] == "precopy":
        warn("previous incomplete backup detected before commit")
        return True

    manifest_stat = exact_entry_stat(
        destination_root_descriptor, manifest_path.name
    )
    manifest_content = None
    if manifest_stat is not None and stat.S_ISREG(manifest_stat.st_mode):
        manifest_content = read_bound_bytes(
            destination_root_descriptor, manifest_path.name
        )
    manifest_committed = (
        manifest_content is not None
        and hashlib.sha256(manifest_content).hexdigest()
        == journal["target_manifest_sha256"]
    )
    if manifest_committed:
        for entry in journal["entries"]:
            move_stale_to_quarantine(entry)
        warn("previous committed backup transaction recovered")
        return True

    for entry in journal["entries"]:
        if retained_entry_exists(entry):
            raise PreflightError(
                "uncommitted transaction has quarantined bytes; manual recovery required"
            )
    warn("previous uncommitted backup transaction aborted without deletion")
    return True


destination_root.mkdir(parents=True, exist_ok=True)

if is_windows_shell():
    warn(
        "Windows compatibility mode: no descriptor-bound TOCTOU protection, no "
        "hardlink quarantine, no POSIX NFKC+casefold path canonicalization; "
        "stale files are not removed in this mode."
    )
    try:
        main_windows()
    except (OSError, UnicodeError, ValueError) as error:
        warn(f"backup failed ({error})")
        raise SystemExit(1)
    raise SystemExit(0)

if destination_root.is_symlink():
    raise SystemExit("destination exocortex root must not be a symlink")
try:
    destination_root_descriptor = os.open(
        destination_root,
        os.O_RDONLY
        | getattr(os, "O_DIRECTORY", 0)
        | getattr(os, "O_NOFOLLOW", 0),
    )
    if not stat.S_ISDIR(os.fstat(destination_root_descriptor).st_mode):
        raise PreflightError("destination exocortex root is not a directory")
    destination_root_stat = os.fstat(destination_root_descriptor)
    destination_root_identity = (
        destination_root_stat.st_dev,
        destination_root_stat.st_ino,
    )
except (OSError, PreflightError) as error:
    warn(f"destination root open failed ({error}); no files copied")
    raise SystemExit(1)


def verify_destination_root_path():
    try:
        current = os.lstat(destination_root)
    except OSError as error:
        raise PreflightError("destination root path changed during backup") from error
    if (
        stat.S_ISLNK(current.st_mode)
        or (current.st_dev, current.st_ino) != destination_root_identity
    ):
        raise PreflightError("destination root path changed during backup")

# Serialize cooperating backup processes. O_NOFOLLOW prevents a hostile lock
# symlink from redirecting the open; the canonical alias check runs before the
# lock file is created so case-insensitive targets are never opened by mistake.
try:
    preflight_destination_target(lock_path.name)
    lock_flags = os.O_RDWR | os.O_CREAT | getattr(os, "O_NOFOLLOW", 0)
    lock_descriptor = os.open(
        lock_path.name,
        lock_flags,
        0o600,
        dir_fd=destination_root_descriptor,
    )
    fcntl.flock(lock_descriptor, fcntl.LOCK_EX)
except (OSError, ValueError, PreflightError) as error:
    warn(f"backup lock failed ({error}); no files copied")
    raise SystemExit(1)

try:
    source_files, directory_identities, source_namespace = discover_sources()
    params_record = None
    if params_source is not None:
        params_link_identity, params_target_identity = capture_identity(params_source)
        if not stat.S_ISREG(params_target_identity[2]):
            raise PreflightError("params.yaml source is not a regular file")
        params_record = {
            "path": params_source,
            "link_identity": params_link_identity,
            "target_identity": params_target_identity,
        }
    previous_files = load_previous_manifest()
    active_journal = load_active_journal()
    recovery_paths = dict(previous_files)
    if active_journal is not None and active_journal["state"] == "planned":
        for entry in active_journal["entries"]:
            recovery_paths.setdefault(entry["path"], entry["sha256"])
    preflight_destination(source_namespace, recovery_paths)
    verify_source_tree(directory_identities)
    recovered_incomplete = recover_active_journal(active_journal)
except (OSError, UnicodeError, ValueError, PreflightError) as error:
    warn(f"backup preflight failed ({error}); no files copied")
    raise SystemExit(1)

try:
    write_precopy_journal()
    copied_files = {}
    for relative, record in sorted(source_files.items()):
        copied_hash = atomic_copy(record, relative)
        if copied_hash is None:
            raise PreflightError(f"current source was not copied: {relative}")
        copied_files[relative] = copied_hash

    # params.yaml is published while the inspected exocortex dirfd and backup
    # lock are still held. A path swap after the memory transaction therefore
    # cannot redirect this special root artefact outside the bound directory.
    if params_record is not None:
        if atomic_copy(params_record, "params.yaml") is None:
            raise PreflightError("params.yaml was not copied")
    verify_destination_root_path()

    second_files, second_directories, second_namespace = discover_sources()
    if (
        second_files != source_files
        or second_directories != directory_identities
        or second_namespace != source_namespace
    ):
        raise PreflightError("source tree snapshot changed after copy")
    verify_source_tree(second_directories)
    preflight_destination(second_namespace, recovery_paths)

    target_manifest = manifest_payload(copied_files)
    target_manifest_hash = hashlib.sha256(target_manifest).hexdigest()
    txid = uuid.uuid4().hex
    if recovered_incomplete:
        stale_entries = []
        warn("previous incomplete backup detected; stale deletion skipped once")
    else:
        stale_entries = build_stale_plan(previous_files, set(source_files), txid)
    write_planned_journal(txid, target_manifest_hash, stale_entries)
    atomic_write(manifest_path, target_manifest, 0o600)
    for stale_entry in stale_entries:
        move_stale_to_quarantine(stale_entry)
    preflight_destination(second_namespace, recovery_paths)
    verify_destination_root_path()
    clear_quarantine()
except (OSError, UnicodeError, ValueError, PreflightError) as error:
    warn(f"backup incomplete ({error}); quarantine marker retained")
    raise SystemExit(1)
raise SystemExit(0)
PYEOF
}

backup_day_rhythm_config() {
  local rhythm_src="$MEMORY_SRC/day-rhythm-config.yaml"
  local rhythm_dst="$EXOCORTEX_DST/day-rhythm-config.yaml"
  local action

  [ -f "$rhythm_src" ] || return 0
  if [ ! -e "$rhythm_dst" ] || [ -L "$rhythm_dst" ]; then
    atomic_copy_file "$rhythm_src" "$rhythm_dst" "day-rhythm-config.yaml"
    return
  fi
  if cmp -s "$rhythm_src" "$rhythm_dst"; then
    return 0
  fi
  if [ -z "$RESOLVED_PYTHON3" ]; then
    warn "  day-rhythm-config.yaml: байты различаются, но pyyaml недоступен — существующий бэкап сохранён"
    BACKUP_WARNING=true
    return 0
  fi

  if ! action=$("$RESOLVED_PYTHON3" - "$rhythm_src" "$rhythm_dst" <<'PYEOF'
import sys
import yaml


def calendar_ids(path):
    with open(path, encoding="utf-8") as stream:
        document = yaml.safe_load(stream) or {}
    if not isinstance(document, dict):
        return []
    if "calendar_ids" in document:
        return document.get("calendar_ids") or []
    day_open = document.get("day_open") or {}
    if not isinstance(day_open, dict):
        return []
    return day_open.get("calendar_ids") or []


source_ids = calendar_ids(sys.argv[1])
destination_ids = calendar_ids(sys.argv[2])
print("preserve" if not source_ids and destination_ids else "copy")
PYEOF
  ); then
    warn "  day-rhythm-config.yaml: YAML не разобран — существующий бэкап сохранён"
    BACKUP_WARNING=true
    return 0
  fi

  if [ "$action" = "preserve" ]; then
    warn "  day-rhythm-config.yaml: source calendar_ids пуст, destination непуст — бэкап сохранён; сверьте оба файла и перенесите нужные calendar_ids вручную"
    BACKUP_WARNING=true
    return 0
  fi
  atomic_copy_file "$rhythm_src" "$rhythm_dst" "day-rhythm-config.yaml"
}

# resolve_memory_src_fallback — issue #637: WORKSPACE_SLUG matches Claude's
# project key only when the CLI was launched from WORKSPACE_DIR itself; launched
# from a parent (e.g. workspace at ~/projects/IWE, CLI started in ~/projects)
# the key slugs the launch cwd instead and the primary guess misses by one
# level. Tries, in order: (1) the exact WORKSPACE_SLUG match already computed
# into MEMORY_SRC, (2) the sole memory/ dir among ~/.claude/projects/*/ if
# there is exactly one (ambiguous with 2+, so skipped rather than guessed),
# (3) $GOVERNANCE_REPO/memory (the memory/ symlink CLAUDE.md §4 documents).
# Prints which tier matched to stderr so a chosen fallback is never silent.
resolve_memory_src_fallback() {
  local d candidates=()
  for d in "$HOME"/.claude/projects/*/memory; do
    [ -d "$d" ] && candidates+=("$d")
  done
  if [ "${#candidates[@]}" -eq 1 ]; then
    warn "  memory source: WORKSPACE_SLUG guess missed, using sole match ${candidates[0]}"
    printf '%s\n' "${candidates[0]}"
    return 0
  fi
  if [ -d "$DS_STRATEGY/memory" ]; then
    warn "  memory source: WORKSPACE_SLUG guess missed, using $DS_STRATEGY/memory"
    printf '%s\n' "$DS_STRATEGY/memory"
    return 0
  fi
  return 1
}

# --- Step 1: Backup memory/ + CLAUDE.md → exocortex/ ---
# do_backup [TARGET] — copies into TARGET (default: the canon's exocortex/). The
# helpers below read EXOCORTEX_DST, so the local shadows the global for them too.
# A frozen canon is never written: main() routes that case to do_backup_frozen
# (issue #1279), which calls this function with a snapshot directory as TARGET.
do_backup() {
  local EXOCORTEX_DST="${1:-$EXOCORTEX_DST}"
  log "Шаг 1/3: Backup memory/ → $EXOCORTEX_DST/"

  if [ ! -d "$MEMORY_SRC" ]; then
    # issue #536 regression test asserts an explicit IWE_MEMORY_SRC override
    # that doesn't exist is a real misconfiguration (hard fail, not silent
    # skip) — the fallback chain below is only for the auto-guessed default
    # missing its target, not for a caller who named a specific path.
    if [ -n "${IWE_MEMORY_SRC:-}" ]; then
      err "Memory source not found: $MEMORY_SRC"
      return 1
    fi
    local fallback
    if fallback="$(resolve_memory_src_fallback)"; then
      MEMORY_SRC="$fallback"
    else
      warn "Memory source not found: $MEMORY_SRC (no unambiguous fallback either) — backup skipped"
      return "$RC_STEP_SKIPPED"
    fi
  fi

  if [ -n "$MEMORY_SRC_MISMATCH" ]; then
    warn "  memory source: беру $MEMORY_SRC (ссылка memory/ рабочей установки), а не $MEMORY_SRC_MISMATCH (папка по имени проекта) — они разошлись, проверьте, какая из них устарела (issue #1401)"
    BACKUP_WARNING=true
  fi

  mkdir -p "$EXOCORTEX_DST"

  # Historical installs may contain exocortex/memory/, but the current backup
  # has no ownership ledger for those bytes. Preserve it: recursive cleanup
  # cannot prove either provenance or an unchanged receiver hash (#536).
  if [ -e "$EXOCORTEX_DST/memory" ] || [ -L "$EXOCORTEX_DST/memory" ]; then
    warn "  legacy exocortex/memory сохранён: нет ownership/hash-доказательства для удаления"
    BACKUP_WARNING=true
  fi

  # Mirror *.md/*.yaml/*.yml from auto-memory. Deletion is ownership-ledger
  # based: a disappeared source is pruned only while receiver bytes still
  # match the sha256 recorded by the previous successful backup (#536).
  # exocortex/ is a multi-writer destination: extensions/, fault-profile, hindsight,
  # and legacy decision logs are primary data written by other platform mechanisms.
  # Root-anchored protected paths are ownership boundaries, not copy masks.
  # CLAUDE.md/AGENTS.md, params.yaml and day-rhythm-config.yaml are excluded
  # from this owned set and copied by their dedicated contracts below. Source
  # file symlinks are dereferenced, matching the historical rsync -L contract;
  # destination symlinks are never followed.
  # Python stdlib handles the copy as well as the manifest so receiver-side
  # symlinks cannot redirect writes/deletes outside exocortex.
  sync_owned_memory_files || return 1

  # #380: rules may carry an explicitly legal USER-SPACE block. Mirror them to
  # a dedicated subtree so recovery never confuses platform rules with memory.
  if [ -d "$WORKSPACE_DIR/.claude/rules" ]; then
    mkdir -p "$EXOCORTEX_DST/rules"
    if command -v rsync >/dev/null 2>&1; then
      rsync -a --delete "$WORKSPACE_DIR/.claude/rules/" "$EXOCORTEX_DST/rules/"
    else
      # issue #1099: Git Bash ships no rsync. Copy into a sibling first and swap
      # only after the copy succeeded, so a failed copy never leaves the mirror
      # empty. The trailing "/." copies dotfiles as well.
      rules_tmp="$EXOCORTEX_DST/rules.new.$$"
      rules_old="$EXOCORTEX_DST/rules.old.$$"
      rm -rf "$rules_tmp" "$rules_old"
      if ! { mkdir -p "$rules_tmp" \
             && cp -pR "$WORKSPACE_DIR/.claude/rules/." "$rules_tmp/"; }; then
        rm -rf "$rules_tmp"
        echo "ERROR: rules mirror copy failed without rsync" >&2
        return 1
      fi
      # Set the previous mirror aside before the swap, so a failed move can put
      # it back instead of leaving no mirror at all.
      if [ -e "$EXOCORTEX_DST/rules" ] && ! mv "$EXOCORTEX_DST/rules" "$rules_old"; then
        rm -rf "$rules_tmp"
        echo "ERROR: rules mirror swap failed without rsync" >&2
        return 1
      fi
      if ! mv "$rules_tmp" "$EXOCORTEX_DST/rules"; then
        [ -e "$rules_old" ] && mv "$rules_old" "$EXOCORTEX_DST/rules"
        rm -rf "$rules_tmp"
        echo "ERROR: rules mirror swap failed without rsync" >&2
        return 1
      fi
      rm -rf "$rules_old"
    fi
  fi

  # day-rhythm is also a separate root artefact. Exact bytes win except for a
  # legacy safety case: an empty source calendar list must not erase a non-empty
  # destination list. No YAML parser means preserve rather than guess.
  backup_day_rhythm_config || return 1

  # issue #217: reverse substitution $HOME -> {{HOME_DIR}} makes the backup OS-agnostic
  # (symmetric to the forward substitution in setup.sh and restore-from-exocortex.sh).
  if [ -f "$WORKSPACE_DIR/CLAUDE.md" ]; then
    atomic_instruction_backup \
      "$WORKSPACE_DIR/CLAUDE.md" "$EXOCORTEX_DST/CLAUDE.md" "CLAUDE.md" || return 1
  fi

  if [ -f "$WORKSPACE_DIR/AGENTS.md" ]; then
    atomic_instruction_backup \
      "$WORKSPACE_DIR/AGENTS.md" "$EXOCORTEX_DST/AGENTS.md" "AGENTS.md" || return 1
  fi

  local count
  count=$(find "$EXOCORTEX_DST" -maxdepth 1 -type f \( -name '*.md' -o -name '*.yaml' -o -name '*.yml' \) | wc -l | tr -d ' ')
  log "  Синхронизировано: $count файлов → $EXOCORTEX_DST/"
  if $BACKUP_WARNING; then
    return "$RC_BACKUP_WARNING"
  fi
}

# issue #1279: the same freeze condition as session-guard.sh FROZEN_CANONICAL_PATHS
# and .claude/hooks/memory-exocortex-sync.sh (duplicated, KEEP IN SYNC): frozen by
# default, IWE_FROZEN_CANONICAL_PATH="" disables it, another path freezes that one.
# A run holding --canonical-owner (IWE_CANONICAL_OWNER, set by strategist.sh) may
# write the canon directly.
exocortex_canon_frozen() {
  [ -z "${IWE_CANONICAL_OWNER:-}" ] || return 1
  if [ -n "${IWE_FROZEN_CANONICAL_PATH+x}" ] && [ -z "$IWE_FROZEN_CANONICAL_PATH" ]; then
    return 1
  fi
  local frozen="${IWE_FROZEN_CANONICAL_PATH:-$DS_STRATEGY}" frozen_real canon_real
  frozen_real=$(cd "$frozen" 2>/dev/null && pwd -P) || return 1
  canon_real=$(cd "$DS_STRATEGY" 2>/dev/null && pwd -P) || return 1
  [ "$frozen_real" = "$canon_real" ]
}

# Frozen canon: a durable snapshot is taken synchronously (local, fast) and the
# publish through an isolated worktree + ds-publish.sh runs in the background
# (scripts/exocortex-publish.sh). The previous attempt's outcome is surfaced
# here, so a failing publish is never hidden behind a green step.
do_backup_frozen() {
  local publisher="$SCRIPT_DIR/exocortex-publish.sh" rc=0 last=""
  log "Шаг 1/3: Backup memory/ → снимок (копия памяти публикуется в обход рабочей папки $GOVERNANCE_REPO; итоги дня пиши в неё как обычно)"
  if [ ! -f "$publisher" ]; then
    err "  exocortex-publish.sh не найден рядом с day-close.sh — бэкап памяти не выполнен"
    return 1
  fi
  bash "$publisher" snapshot || rc=$?
  case "$rc" in
    0) ;;
    "$RC_STEP_SKIPPED") return "$RC_STEP_SKIPPED" ;;
    *) err "  снимок памяти не сохранён (код $rc)"; return 1 ;;
  esac
  local prev_rc=0
  last=$(bash "$publisher" status 2>/dev/null) || prev_rc=$?
  if bash "$publisher" publish --background >/dev/null 2>&1; then
    log "  снимок памяти сохранён, публикация запущена в фоне (или поставлена в очередь)"
  else
    warn "  снимок памяти сохранён, но фоновую публикацию запустить не удалось — повтор при следующем запуске"
    BACKUP_WARNING=true
  fi
  if [ "$prev_rc" -eq 3 ]; then
    warn "  ⚠ $last"
    BACKUP_WARNING=true
  elif [ -n "$last" ]; then
    log "  предыдущая попытка: $last"
  fi
  if $BACKUP_WARNING; then
    return "$RC_BACKUP_WARNING"
  fi
}

# iwe_repo_dirs — prints subdirectories with .git, deduplicated by real
# physical path (a repo-symlink alias would otherwise count as a separate repository
# alongside the original — a double reindex of one source, found 2026-07-17).
iwe_repo_dirs() {
  local repo real seen=""
  for repo in "$@"; do
    [ -d "$repo/.git" ] || continue
    real=$(cd -P "$repo" 2>/dev/null && pwd) || continue
    case " $seen " in
      *" $real "*) continue ;;
    esac
    seen="$seen $real"
    echo "$repo"
  done
}

# --- Step 2: Knowledge-MCP reindex ---
do_reindex() {
  log "Шаг 2/3: Knowledge-MCP reindex"

  if [ ! -x "$SELECTIVE_REINDEX" ]; then
    warn "  selective-reindex.sh не найден: $SELECTIVE_REINDEX — пропуск"
    return "$RC_STEP_SKIPPED"
  fi

  if [ -z "$RESOLVED_PYTHON3" ]; then
    warn "  reindex: пропущено — pyyaml не найден (см. предупреждение выше)"
    return "$RC_STEP_SKIPPED"
  fi

  # Mapping dir→source+config from L2 (sources.json) and L4 (sources-personal.json)
  # Python resolves path→git-root to link the repo dirname with the source name.
  local dir_map
  dir_map=$("$RESOLVED_PYTHON3" - "$SOURCES_JSON" "$SOURCES_PERSONAL_JSON" << 'PYEOF'
import sys, json, os
for config_path in sys.argv[1:]:
    if not os.path.exists(config_path):
        continue
    for s in json.load(open(config_path)):
        resolved = os.path.expanduser(s["path"])
        while not os.path.isdir(os.path.join(resolved, ".git")) and resolved != "/":
            resolved = os.path.dirname(resolved)
        if resolved == "/":
            continue
        print(f"{os.path.basename(resolved)}\t{s['source']}\t{config_path}")
PYEOF
  ) || { warn "  Mapping build failed — пропуск reindex"; return 0; }

  # Determine which Pack/DS were changed today
  local l2_sources="" l4_sources=""
  while IFS= read -r repo; do
    local repo_name
    repo_name=$(basename "$repo")
    local today_commits
    today_commits=$(git -C "$repo" log --since="today 00:00" --oneline --no-merges 2>/dev/null | wc -l | tr -d ' ')
    if [ "$today_commits" -gt 0 ]; then
      local match
      match=$(echo "$dir_map" | awk -F'\t' -v d="$repo_name" '$1==d {print $2"\t"$3; exit}')
      if [ -n "$match" ]; then
        local src cfg
        src=$(echo "$match" | cut -f1)
        cfg=$(echo "$match" | cut -f2)
        if [ "$cfg" = "$SOURCES_JSON" ]; then
          l2_sources="$l2_sources $src"
        else
          l4_sources="$l4_sources $src"
        fi
      else
        log "  ⚠ $repo_name: не в sources — пропуск"
      fi
    fi
  done < <(iwe_repo_dirs "$WORKSPACE_DIR"/PACK-* "$WORKSPACE_DIR"/DS-*)

  if [ -z "$l2_sources" ] && [ -z "$l4_sources" ]; then
    log "  Нет изменений в индексируемых источниках — пропуск reindex"
    return 0
  fi

  # Each call keeps its own exit code: under `set -e` a bare failing call would abort
  # do_reindex() before the next step ever runs, and collapsing both into one status
  # blocks the whole Day Close on a single failed branch (WP-7 02.08 — 31.07 and 01.08
  # stalled on a failed L4 while L2 had already indexed 3078/2116 docs).
  local l2_rc=0 l4_rc=0 ran=0 failed=0

  # Call 1: L2 sources (sources.json — the selective-reindex default)
  if [ -n "$l2_sources" ]; then
    log "  L2 источники:$l2_sources"
    ran=$((ran + 1))
    # shellcheck disable=SC2086
    "$SELECTIVE_REINDEX" $l2_sources || l2_rc=$?
    if [ "$l2_rc" -ne 0 ]; then
      failed=$((failed + 1))
      warn "  L2 reindex отказал (код $l2_rc)"
    fi
  fi

  # Call 2: L4 sources (sources-personal.json via SOURCES_CONFIG)
  if [ -n "$l4_sources" ]; then
    log "  L4 источники:$l4_sources"
    ran=$((ran + 1))
    # shellcheck disable=SC2086
    SOURCES_CONFIG="$SOURCES_PERSONAL_JSON" "$SELECTIVE_REINDEX" $l4_sources || l4_rc=$?
    if [ "$l4_rc" -ne 0 ]; then
      failed=$((failed + 1))
      warn "  L4 reindex отказал (код $l4_rc)"
    fi
  fi

  if [ "$failed" -eq 0 ]; then
    return 0
  elif [ "$failed" -lt "$ran" ]; then
    warn "  reindex: отказала часть веток ($failed из $ran) — Day Close продолжается"
    return "$RC_REINDEX_PARTIAL"
  else
    return 1
  fi
}

# --- Step 3: Linear sync ---
do_linear() {
  log "Синхронизация Linear (linear_sync_path в params.yaml)"

  if [ ! -x "$LINEAR_SYNC" ]; then
    warn "  linear-sync.sh не найден: $LINEAR_SYNC — пропуск"
    return "$RC_STEP_SKIPPED"
  fi

  "$LINEAR_SYNC"
}

# --- Step 4: Consolidation of the day's sessions (DAP1-B, WP-7) ---
do_session_consolidation() {
  log "Шаг 3/3: Консолидация сессий дня"

  if [ -z "$RESOLVED_PYTHON3" ]; then
    warn "  Консолидация сессий: пропущено — pyyaml не найден (см. предупреждение выше)"
    return "$RC_STEP_SKIPPED"
  fi

  local today
  today=$(date +%Y-%m-%d)
  local month_dir
  month_dir=$(date +%Y-%m)
  # issue #545: journals root — by the same contract as the writer
  # (session-guard.sh): MC-sessions after migration, legacy otherwise.
  local sessions_base
  if ! sessions_base=$(iwe_sessions_dir); then
    warn "  IWE_SESSIONS_ROOT=${IWE_SESSIONS_ROOT:-} недоступен — консолидация читает legacy-путь"
    sessions_base="$DS_STRATEGY/sessions"
  fi
  local sessions_root="$sessions_base/$month_dir"
  local output_file="$DS_STRATEGY/current/sessions-today.md"

  if [ ! -d "$sessions_root" ]; then
    warn "  Папка $sessions_root не найдена — пропуск"
    return "$RC_STEP_SKIPPED"
  fi

  # session-guard writes ordinary sessions as flat Markdown ORZ files. Peer
  # sessions additionally have meta.yaml under YYYY-MM/DD/SESSION_ID. Read both
  # formats once and let a valid meta.yaml replace its matching flat ORZ row.
  local entries
  if ! entries=$("$RESOLVED_PYTHON3" - "$sessions_root" "$today" <<'PY'
from pathlib import Path
import re
import sys

import yaml

root = Path(sys.argv[1])
today = sys.argv[2]
day = today[-2:]
by_session = {}


def read_yaml(path, content):
    try:
        data = yaml.safe_load(content) or {}
    except (OSError, yaml.YAMLError) as exc:
        print(f"WARN: cannot parse session {path}: {exc}", file=sys.stderr)
        return None
    if not isinstance(data, dict):
        print(f"WARN: session data is not a mapping: {path}", file=sys.stderr)
        return None
    return data


def add_session(session_id, data, description):
    if str(data.get("date", "")) != today:
        return
    wp = str(data.get("task_id") or data.get("wp") or "")
    # «WP-044» and «WP-44» name one work product (0.43.1 tester, finding 1; same class as #1788).
    number = re.fullmatch(r"WP-0*([1-9][0-9]*)", wp)
    if not number:
        return
    wp = f"WP-{number.group(1)}"
    start = str(data.get("start_time") or "")
    time = start[11:16] if len(start) >= 16 else "—"
    description = re.sub(r"\s+", " ", str(description or "")).replace("|", r"\|")
    if len(description) > 80:
        description = description[:80] + "..."
    by_session[session_id] = (time, wp, description)


for path in sorted(root.glob(f"{today}-*.md")):
    try:
        lines = path.read_text(encoding="utf-8").splitlines()
    except OSError as exc:
        print(f"WARN: cannot read session {path}: {exc}", file=sys.stderr)
        continue
    if not lines or lines[0] != "---":
        continue
    try:
        end = lines.index("---", 1)
    except ValueError:
        print(f"WARN: unclosed frontmatter: {path}", file=sys.stderr)
        continue
    data = read_yaml(path, "\n".join(lines[1:end]))
    if data is None:
        continue
    title = next((line[2:] for line in lines[end + 1:] if line.startswith("# ")), "")
    description = title.split(" — ", 1)[-1] if title else ""
    add_session(str(data.get("session_id") or path.stem), data, description)

# Both legacy YYYY-MM/SESSION_ID/meta.yaml and current YYYY-MM/DD/SESSION_ID/meta.yaml.
meta_paths = sorted((*root.glob(f"{today}-*/meta.yaml"),
                     *(root / day).glob(f"{today}-*/meta.yaml")))
for path in meta_paths:
    try:
        data = read_yaml(path, path.read_text(encoding="utf-8"))
    except OSError as exc:
        print(f"WARN: cannot read session {path}: {exc}", file=sys.stderr)
        continue
    if data is None:
        continue
    add_session(str(data.get("session_id") or path.parent.name), data,
                data.get("task_description") or "")

for session_id in sorted(by_session):
    time, wp, description = by_session[session_id]
    print(f"| {time} | {wp} | {description} |")
PY
  ); then
    warn "  Консолидация сессий: не удалось прочитать журналы"
    return 1
  fi

  if [ -z "$entries" ]; then
    log "  Нет WP-сессий за $today — sessions-today.md не записан"
    return 0
  fi

  mkdir -p "$(dirname "$output_file")"
  {
    echo "<!-- sessions-today: $today — auto-generated by day-close.sh -->"
    echo "## Сессии дня $today"
    echo ""
    echo "| Время | РП | Задача |"
    echo "|-------|----|--------|"
    printf '%s\n' "$entries"
    echo ""
  } > "$output_file"

  local count
  count=$(printf '%s\n' "$entries" | wc -l | tr -d ' ')
  log "  Записано $count сессий → $(basename "$output_file")"
}

# --- Log ---
write_log() {
  local date_str
  date_str=$(date "+%Y-%m-%d %H:%M")
  mkdir -p "$(dirname "$LOG_FILE")"
  echo "$date_str | day-close | backup=$1 reindex=$2 linear=$3 sessions=$4" >> "$LOG_FILE"
}

# --- Main ---
main() {
  # Internal mode for scripts/exocortex-publish.sh: step 1 only, into the given
  # snapshot directory instead of the canon; no day-close log line.
  if [ "${1:-}" = "--exocortex-snapshot" ]; then
    [ "$#" -eq 2 ] && [ -n "$2" ] || { err "Использование: day-close.sh --exocortex-snapshot DIR"; return 1; }
    do_backup "$2"
    return $?
  fi

  local do_all=true
  local run_backup=false
  local run_reindex=false
  local run_linear=false
  local run_sessions=false

  for arg in "$@"; do
    case "$arg" in
      --backup)   run_backup=true; do_all=false ;;
      --reindex)  run_reindex=true; do_all=false ;;
      --linear)   run_linear=true; do_all=false ;;
      --sessions) run_sessions=true; do_all=false ;;
      --help|-h)
        echo "Использование: day-close.sh [--backup] [--reindex] [--linear] [--sessions]"
        echo "  Без аргументов — все четыре шага"
        exit 0
        ;;
      *)
        err "Неизвестный аргумент: $arg"
        exit 1
        ;;
    esac
  done

  if $do_all; then
    run_backup=true
    run_reindex=true
    # Linear is not a step of the day close (WP-592); a script the person configured still runs.
    [ -z "$LINEAR_SYNC" ] || run_linear=true
    run_sessions=true
  fi

  log "=== Day Close (автоматические шаги) ==="

  local backup_status="skip" reindex_status="skip" linear_status="skip" sessions_status="skip"

  if $run_backup; then
    local backup_rc=0
    if exocortex_canon_frozen; then
      do_backup_frozen || backup_rc=$?
    else
      do_backup || backup_rc=$?
    fi
    case "$backup_rc" in
      0)                     backup_status="ok" ;;
      "$RC_BACKUP_WARNING") backup_status="warn" ;;
      "$RC_STEP_SKIPPED")    backup_status="skip" ;;
      *)                     backup_status="fail" ;;
    esac
  fi

  if $run_reindex; then
    local reindex_rc=0
    do_reindex || reindex_rc=$?
    case "$reindex_rc" in
      0)                     reindex_status="ok" ;;
      "$RC_REINDEX_PARTIAL") reindex_status="partial" ;;
      "$RC_STEP_SKIPPED")    reindex_status="skip" ;;
      *)                     reindex_status="fail" ;;
    esac
  fi

  # skip must not read as fail: a template install legitimately lacks the
  # optional components these steps need (#559 follow-up — cold review found
  # the RC_STEP_SKIPPED returns landed without this mapping, turning the old
  # false-ok into a false-FAIL with exit 1).
  if $run_linear; then
    local linear_rc=0
    do_linear || linear_rc=$?
    case "$linear_rc" in
      0)                  linear_status="ok" ;;
      "$RC_STEP_SKIPPED") linear_status="skip" ;;
      *)                  linear_status="fail" ;;
    esac
  fi

  if $run_sessions; then
    local sessions_rc=0
    do_session_consolidation || sessions_rc=$?
    case "$sessions_rc" in
      0)                  sessions_status="ok" ;;
      "$RC_STEP_SKIPPED") sessions_status="skip" ;;
      *)                  sessions_status="fail" ;;
    esac
  fi

  write_log "$backup_status" "$reindex_status" "$linear_status" "$sessions_status"

  log "=== Готово ==="
  log "  backup=$backup_status  reindex=$reindex_status  linear=$linear_status  sessions=$sessions_status"

  # A warning or partial reindex is an observable degraded success. A real
  # operation failure must reach the caller instead of being hidden by the
  # final logging command's zero exit status (#536).
  local final_status
  for final_status in "$backup_status" "$reindex_status" "$linear_status" "$sessions_status"; do
    [ "$final_status" = "fail" ] && return 1
  done
  return 0
}

main "$@"
