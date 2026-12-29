#!/usr/bin/env bash
# session-guard-isolate-lib.sh — thin isolate helpers for FMT session-guard (WP-485 Phase 14, а∩г)
# Sourced by scripts/session-guard.sh. Requires: fail(), IWE_ROOT, ISOLATE_LOCK_DIR, ISOLATE_LOCK_TTL_SEC.
# Do not hardcode personal governance repo names.

isolate_entropy_suffix() {
  # `... && return` on a zero-exit-but-empty-output pipe (e.g. xxd installed
  # but the read returns nothing) would return an EMPTY suffix here -- the
  # exact collision this function exists to prevent, only silent instead of
  # loud (cold-context review, WP-530 peer-session 2026-08-15-10). Capture
  # and check for non-empty output explicitly instead of trusting exit code.
  local suffix
  if [ -r /dev/urandom ]; then
    suffix=$(head -c 2 /dev/urandom 2>/dev/null | xxd -p 2>/dev/null)
    if [ -n "$suffix" ]; then
      printf '%s' "$suffix"
      return
    fi
  fi
  printf '%04x' "$RANDOM"
}


validate_isolate_slug() {
  local slug="$1"
  [[ "$slug" =~ ^[a-zA-Z0-9._-]+$ ]] \
    || fail "--isolate: slug '$slug' содержит недопустимые символы (разрешены: буквы, цифры, точка, подчёркивание, дефис) — не может использоваться в пути worktree или имени ветки" 1
}

with_isolate_lock() {
  local session_id="$1"; shift
  mkdir -p "$ISOLATE_LOCK_DIR"
  local lock_path="$ISOLATE_LOCK_DIR/${session_id}.lockdir"
  local attempt=0
  while ! mkdir "$lock_path" 2>/dev/null; do
    # cold-context review (2026-08-14, this same session): TTL-only reclaim
    # here had a real race -- a stale holder's `rm -rf` right before a THIRD
    # process wins a concurrent `mkdir` in that same window deletes the
    # third process's freshly-taken lock out from under it, leaving two
    # processes both convinced they hold the lock for one session_id
    # (exactly the invariant this primitive exists to prevent). Same fix
    # already proven for session semaphores (sweep_orphaned_semaphores()
    # above): PID liveness first, TTL only as fallback when no PID is
    # recorded -- age alone never triggers a deletion by itself anymore.
    if [ -f "$lock_path/pid" ]; then
      local held_pid
      held_pid=$(cat "$lock_path/pid" 2>/dev/null || echo "")
      if [[ "$held_pid" =~ ^[0-9]+$ ]] && ! kill -0 "$held_pid" 2>/dev/null; then
        rm -rf "$lock_path"
        continue
      fi
    elif [ -f "$lock_path/locked_at" ]; then
      local held_at held_epoch age
      held_at=$(cat "$lock_path/locked_at" 2>/dev/null || echo "")
      held_epoch=$(date -u -j -f "%Y-%m-%dT%H:%M:%SZ" "$held_at" +%s 2>/dev/null \
        || date -u -d "$held_at" +%s 2>/dev/null || echo 0)
      age=$(( $(date +%s) - held_epoch ))
      if [ "$age" -gt "$ISOLATE_LOCK_TTL_SEC" ]; then
        rm -rf "$lock_path"
        continue
      fi
    fi
    attempt=$((attempt + 1))
    if [ "$attempt" -gt 30 ]; then
      fail "with_isolate_lock: сессия '$session_id' заблокирована другим параллельным open --isolate >30с — повтори позже" 1
    fi
    sleep 1
  done
  now_iso > "$lock_path/locked_at"
  echo $$ > "$lock_path/pid"
  # Both exits out of the critical section have to release the lock, and neither
  # did before (WP-530, peer session 2026-09-05-34 with Kimi):
  #   - a non-zero return from the callback killed the script right here under
  #     `set -euo pipefail` (line 63), before the release below ever ran;
  #   - `fail()` (line 149) is "message + exit", so a callback failing deep
  #     inside it leaves the function entirely -- which a RETURN trap would not
  #     catch either, the reason this is an EXIT trap and not that.
  # Nothing about waiting changes: a dead owner's lock is already reclaimed by
  # the PID-liveness branch above on the next contender's first pass, so what
  # leaked here was a stale directory on disk, not a window of protection.
  # The trap is installed for the critical section only and cleared right after
  # it -- this file's global EXIT trap belongs to another command
  # (wp-context-guarded-edit), and leaving ours armed would take it over.
  # The trap releases EVERY lock this process holds, not just this one. A
  # process has a single EXIT trap, so a nested call that armed its own would
  # disarm the outer one and leak the outer lock on an abort (cold review of
  # this change, Medium). Holding the paths in one stack keeps the trap correct
  # at any depth -- no call site nests today, and none has to remember not to.
  _ISOLATE_LOCKS_HELD+=("$lock_path")
  trap release_isolate_locks EXIT
  local rc=0
  "$@" || rc=$?
  # Normal path releases only this call's own lock; an outer holder's lock is
  # its own business and stays until that call returns.
  unset "_ISOLATE_LOCKS_HELD[$(( ${#_ISOLATE_LOCKS_HELD[@]} - 1 ))]"
  rm -rf "$lock_path"
  if [ "${#_ISOLATE_LOCKS_HELD[@]}" -eq 0 ]; then
    trap - EXIT
  fi
  return $rc
}

release_isolate_locks() {
  local held
  for held in ${_ISOLATE_LOCKS_HELD[@]+"${_ISOLATE_LOCKS_HELD[@]}"}; do
    [ -n "$held" ] && rm -rf "$held"
  done
  _ISOLATE_LOCKS_HELD=()
}

# warn_edits_left_in_main_checkout <semaphore> <isolated-copy>
# Close delivers only the isolated copy. A file of this session edited by its absolute path in
# the main checkout stays unsent, and the copy looks clean (WP-616 Phase 30). Prints a warning
# with the names; never refuses and never fails the close. Must run before the copy is removed.
warn_edits_left_in_main_checkout() {
  python3 - "$1" "$2" <<'PY' || echo "⚠️  не удалось проверить, остались ли в общей папке неотправленные правки этой сессии" >&2 || true
import datetime, os, subprocess, sys

semaphore, copy = sys.argv[1:]
env = dict(os.environ, GIT_LITERAL_PATHSPECS="1", GIT_OPTIONAL_LOCKS="0")
SHOWN = 5
# One line with the reason instead of a traceback in the close output.
sys.excepthook = lambda kind, exc, trace: print("%s: %s" % (kind.__name__, exc), file=sys.stderr)


def git(directory, *args):
    done = subprocess.run(["git", "-C", directory, *args], env=env, capture_output=True)
    if done.returncode:
        sys.exit(done.stderr.decode("utf-8", "replace").strip() or "git %s failed" % args[0])
    return done.stdout.decode("utf-8", "surrogateescape")


def published_tip():
    for ref in ("refs/remotes/origin/HEAD", "refs/remotes/origin/main", "@{u}"):
        done = subprocess.run(["git", "-C", copy, "rev-parse", "--verify", "--quiet", ref + "^{commit}"],
                              env=env, capture_output=True, text=True)
        if done.returncode == 0:
            return done.stdout.strip()
    return None


def unpushed(paths):
    """Paths changed by commits of the main checkout that neither a server branch nor the
    session copy has: clean for `status`, still not sent. A pushed branch of another task is
    not an unsent edit; without server branches the history shared with the copy is not either."""
    names = git(main_dir, "log", "--format=", "--name-only", "-z", "-m", "--no-renames",
                "HEAD", "--not", "--remotes", git(copy, "rev-parse", "HEAD").strip(), "--", *paths)
    return {name.lstrip("\n") for name in names.split("\0")} - {""}


def repo_relative(path):
    """Path inside the repository; None for a claim outside it. A file claimed after it was
    deleted is recorded by its absolute path, from the copy (`../..`) or from the workspace
    repository (with the name of this one in front)."""
    if path.startswith(os.path.basename(main_dir) + os.sep):
        path = os.path.join(os.path.dirname(main_dir), path)
    elif os.path.normpath(path).split(os.sep)[0] != ".." and not os.path.isabs(path):
        return path
    full = os.path.normpath(os.path.join(copy, path))
    real = os.path.join(os.path.realpath(os.path.dirname(full)), os.path.basename(full))
    # The copy may live under the main checkout, so it is tried first.
    for root in map(os.path.realpath, (copy, main_dir)):
        if real.startswith(root + os.sep):
            return os.path.relpath(real, root)
    return None


def changed_at(full):
    """ctime: `cp -p` and `mv` keep an old mtime. A deleted file is dated by its directory."""
    while not os.path.lexists(full):
        full = os.path.dirname(full)
    return os.lstat(full).st_ctime


def unsent(path):
    full, twin = os.path.join(main_dir, path), os.path.join(copy, path)
    if changed_at(full) < started:
        return False
    if not os.path.lexists(full):
        return os.path.lexists(twin)
    if os.path.islink(full) or not os.path.isfile(full):
        return True
    blob = git(main_dir, "hash-object", "--", path).strip()
    if os.path.isfile(twin) and git(copy, "hash-object", "--", path).strip() == blob:
        return False
    # The main checkout may lag behind: a version from published history is not an edit.
    return not (tip and git(copy, "log", "-1", "--format=%H", "--find-object=" + blob, tip, "--", path))


common = git(copy, "rev-parse", "--path-format=absolute", "--git-common-dir").strip()
main_dir = os.path.dirname(common)
started, claimed = 0.0, []
with open(semaphore, encoding="utf-8") as stream:
    for line in stream.read().splitlines():
        if line.startswith("opened_at: "):
            stamp = line.split(": ", 1)[1].strip().replace("Z", "+00:00")
            started = datetime.datetime.fromisoformat(stamp).timestamp()
        elif line.startswith("file: "):
            path = repo_relative(line[len("file: "):])
            # The open log is written by this guard itself.
            if path not in (None, "inbox/open-sessions.log"):
                claimed.append(path)
if claimed and os.path.basename(common) == ".git" and not os.path.samefile(main_dir, copy):
    entries = git(main_dir, "status", "--porcelain=v1", "-z", "-uall", "--no-renames", "--", *claimed)
    changed = {entry[3:] for entry in entries.split("\0") if entry}
    tip = published_tip()
    left = [path for path in sorted(changed | unpushed(claimed)) if unsent(path)]
    if left:
        names = ", ".join(left[:SHOWN]) + (" и ещё %d" % (len(left) - SHOWN) if len(left) > SHOWN else "")
        message = ("⚠️  В общей папке %s остались неотправленные правки файлов этой сессии: %s. "
                   "Закрытие отправляет только отдельную копию сессии. Файлы на месте; чтобы отправить их, "
                   "откройте сессию и перенесите правки в её копию.\n" % (main_dir, names))
        sys.stderr.buffer.write(message.encode("utf-8", "surrogateescape"))
PY
}
