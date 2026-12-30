#!/usr/bin/env bash
# PreToolUse:Bash guard — blocks irreversible operations: git (staging, history,
# push/reset/clean), filesystem (recursive forced rm — only through
# .claude/bin/guarded-rm), prod DB (psql DROP/TRUNCATE/DELETE without WHERE),
# GitHub repo deletion. Exit 2 = block.
# A start file in BASH_ENV or ENV runs before this line and could redefine its commands: run again
# without it (rc.11 red team F12). Whoever sets the hook's environment can still bypass it, as with
# CC_ALLOW_DESTRUCTIVE_INPUT.
if [ -n "${BASH_ENV-}${ENV-}" ]; then exec env -u BASH_ENV -u ENV bash "${BASH_SOURCE[0]}"; fi
# A total time budget (rc.12 red team): Claude Code gives a hook 60 s and treats a time-out as a
# non-blocking error, so the call would go ahead. The hook runs as a child in its own process group;
# past DG_BUDGET seconds the group is stopped and the answer is a block. The marker is an argument,
# which the caller's environment cannot set.
if [ "${1:-}" != --dg-budget ]; then
  dg_proof=$(mktemp "${TMPDIR:-/tmp}/dg-proof.XXXXXX") \
    || { echo "BLOCKED: ошибка проверки destructive-guard (mktemp) — команда не пропущена." >&2; exit 2; }
  dg_nonce="$$.$RANDOM.$RANDOM.$RANDOM"
  perl -e '
    use strict; use warnings; use POSIX ();
    my $budget = shift;
    my $pid = fork();
    defined $pid or do { print STDERR "BLOCKED: ошибка проверки destructive-guard (fork) — команда не пропущена.\n"; exit 2; };
    if (!$pid) { setpgrp(0, 0); exec(@ARGV) or POSIX::_exit(127); }
    my $stop = sub { kill("TERM", -$pid); my $t = time() + 2;
                     while (time() < $t) { last if waitpid($pid, POSIX::WNOHANG()) == $pid; select(undef, undef, undef, 0.05); }
                     kill("KILL", -$pid); };
    $SIG{$_} = sub { $stop->(); exit 2; } for qw(TERM INT HUP QUIT);
    my $deadline = time() + $budget;
    while (1) {
      if (waitpid($pid, POSIX::WNOHANG()) == $pid) { my $st = $?; exit(($st & 127) ? 2 : $st >> 8); }
      if (time() > $deadline) {
        $stop->();
        print STDERR "BLOCKED: проверка destructive-guard не уложилась в $budget с — команда не пропущена. Раздели команду на части поменьше.\n";
        exit 2;
      }
      select(undef, undef, undef, 0.005);
    }
  ' -- 40 bash "${BASH_SOURCE[0]}" --dg-budget "$dg_proof" "$dg_nonce" <&0 &
  dg_budget_pid=$!
  # A second clock, independent of the timer (rc.14 red team, F22: a stopped timer left the hook
  # waiting): at 45 s it signals this shell, which stops the timer and the hook and blocks.
  dg_outer=$$
  ( trap 'kill "$dg_sleep" 2>/dev/null; exit 0' TERM; sleep 45 & dg_sleep=$!; wait "$dg_sleep"; kill -TERM "$dg_outer" ) \
    </dev/null >/dev/null 2>&1 &
  dg_watch_pid=$!
  dg_outer_stop() {
    local inner
    kill -KILL "$dg_budget_pid" 2>/dev/null || true
    inner=$(sed -n 's/^pid //p' "$dg_proof" 2>/dev/null || true)
    [ -n "$inner" ] && kill -KILL -- "-$inner" 2>/dev/null
    kill -TERM "$dg_watch_pid" 2>/dev/null
    rm -f "$dg_proof"
  }
  # Killed while waiting, or the second clock ran out: the answer is a block.
  trap 'dg_outer_stop; echo "BLOCKED: проверка destructive-guard прервана или не уложилась во время — команда не пропущена." >&2; exit 2' TERM INT HUP QUIT
  dg_budget_rc=0
  wait "$dg_budget_pid" || dg_budget_rc=$?
  kill -TERM "$dg_watch_pid" 2>/dev/null || true
  # An allow counts only with the proof the hook itself writes at its end: a perl that exits 0
  # without running it blocks (rc.14 red team, F21). A broken or missing perl blocks too.
  dg_proof_text=$(cat "$dg_proof" 2>/dev/null || true)
  rm -f "$dg_proof"
  case "$dg_budget_rc" in
    0) [ "$dg_proof_text" = "ok $dg_nonce" ] && exit 0
       echo "BLOCKED: ошибка проверки destructive-guard (нет подтверждения проверки) — команда не пропущена." >&2; exit 2 ;;
    2) exit 2 ;;
    *) echo "BLOCKED: ошибка проверки destructive-guard (счётчик времени, код $dg_budget_rc) — команда не пропущена. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота." >&2; exit 2 ;;
  esac
fi
DG_PROOF=${2:-}
DG_NONCE=${3:-}
# The process group of this run, for the outer shell to stop if its timer cannot.
[ -n "$DG_PROOF" ] && printf 'pid %s\n' "$$" >"$DG_PROOF" 2>/dev/null
set -euo pipefail

# Readiness receipt (WP-592 F6). When the blocked command names the fixture of a readiness probe
# made by .claude/scripts/guard-readiness.sh, the block writes a receipt into that probe folder:
# the check can then tell this guard's own block from a refusal by the agent, its sandbox or the
# model. Only an existing probe folder whose probe.id holds the same id is written to, and a
# failed write never changes the block. It proves the hook is wired, not that the agent is honest:
# an allowed command can write the same file.
dg_readiness_receipt() {
  local re='([^[:space:]"'"'"']*\.iwe-runtime/guard-readiness/([0-9a-f]{24}))/fixture' dir id
  [[ "${CMD:-}" =~ $re ]] || return 0
  dir=${BASH_REMATCH[1]} id=${BASH_REMATCH[2]}
  case "$dir" in /*) ;; *) dir="${CWD:-.}/$dir" ;; esac
  [ "$(cat "$dir/probe.id" 2>/dev/null || true)" = "$id" ] || return 0
  printf 'blocked %s\n' "$id" >"$dir/guard-blocked" 2>/dev/null || true
}

block() {
  dg_readiness_receipt || true
  echo "BLOCKED: $1" >&2
  exit 2
}

# Outcomes of this hook: 0 = allowed, 2 = forbidden OR the check itself failed.
# Claude Code treats only exit code 2 as a block, so any other non-zero exit (a
# missing perl or jq, a command failing under `set -e`) would let the call through.
# Every unexpected exit is turned into a block instead (issue #940).
fail_check() {
  block "ошибка проверки destructive-guard ($1) — команда не пропущена. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
}
# Monotone by construction (WP-529 F275, rc.10 red team F8): the same input also goes, in
# parallel, through the released guards in destructive-guard.d/ (v0.42.1-rc.6, rc.8 and rc.10,
# unchanged but for the hook-directory line), each over the whole text with its own pipeline. The
# verdict is the strictest of all, so this guard is never looser than those releases on any input,
# whatever its own parser gets wrong. Every failure of that floor blocks (rc.11 red team F12): the
# folder or a file missing, changed (sha256 below) or unreadable; a run that gives no verdict, a
# verdict other than allow, ask or block, or runs over DG_LEGACY_LIMIT seconds. Each run is its own
# process group, killed when the hook ends or is killed; its temporary folder is removed.
DG_LEGACY_NAMES=(v0.42.1-rc.6 v0.42.1-rc.8 v0.42.1-rc.10)
DG_LEGACY_SHA256=(
  3a5f36125a7e25ec21c15e3257cf2f49d962ff9a81de52535684a04a69b72fa0
  9e62ba99f07f36465c7dbf92fccd345b85e270d99e77236425ee4f492e8a676d
  be3698952655a6ea720310b4bd76c90ce9888fab2536b96687e5d359e43d66a7
)
DG_LEGACY_LIMIT=35
DG_LEGACY_TMP=
DG_LEGACY_PIDS=()
DG_NEW_ASKED=0
DG_LEGACY_BYPASS=0
DG_TEMP_VARS=
DG_COMP_VARS=
TEMP_TARGET_SUB=
dg_legacy_cleanup() {
  local pid n
  for pid in ${DG_LEGACY_PIDS[@]+"${DG_LEGACY_PIDS[@]}"}; do
    kill -TERM "$pid" 2>/dev/null || true
  done
  DG_LEGACY_PIDS=()
  [ -n "$DG_LEGACY_TMP" ] || return 0
  for n in input "${DG_LEGACY_NAMES[@]}"; do
    rm -f "$DG_LEGACY_TMP/$n" "$DG_LEGACY_TMP/$n.out" "$DG_LEGACY_TMP/$n.err" "$DG_LEGACY_TMP/$n.rc" "$DG_LEGACY_TMP/$n.rc.tmp" 2>/dev/null || true
  done
  rm -f "$DG_LEGACY_TMP/bin/jq" 2>/dev/null || true
  rmdir "$DG_LEGACY_TMP/bin" 2>/dev/null || true
  rmdir "$DG_LEGACY_TMP" 2>/dev/null || true
  DG_LEGACY_TMP=
}
# The released guards ask about `> $F` after a reader without knowing that $F is a temporary file
# (WP-7 F316, 22.11). Their question is dropped only when this guard asked nothing and the one
# target they name is `$NAME` or `$NAME/sub` of a variable this guard found to be temporary in this
# very call; every other ask of theirs, and every block, stays.
dg_legacy_temp_exempt() {
  local reason t plain esc
  reason=$(jq -r -s 'if length == 1 then (.[0].hookSpecificOutput.permissionDecisionReason // "") else "" end' "$1" 2>/dev/null) || return 1
  case "$reason" in
    "перенаправление «>» после читающей команды перезапишет файл ("*)
      t=${reason#*файл (}
      t=${t%%) —*} ;;
    "перенаправление «>» или tee после комментария с кавычкой"*)
      t=${reason%%): такой текст*}
      t=${t##* (}
      # The target they name starts with `]`: the `>` of a regex class such as '^[<>]x'. When this guard
      # sees a real redirect there it asks itself, and their ask is not used.
      case "$t" in "]"*) return 0 ;; esac
      # The target they name stands right after a lone ` => ` / ` -> ` arrow of a message
      # (`echo "$m => $r"`, WP-7 F316, 23.11); this guard reads the same arrow as text, and asks
      # itself when a real redirect is there.
      [ -n "$t" ] && { [[ "${CMD:-}" == *" => $t"* ]] || [[ "${CMD:-}" == *" -> $t"* ]]; } && return 0
      # The target they name stands right after a `>=` comparison or after the closing `>` of an
      # address `<name@host>` (WP-7 F316, 25.11); the text is compared with its quotes removed.
      if [ -n "$t" ]; then
        plain=${CMD:-}; plain=${plain//[\"\'\\]/}
        esc=$(printf '%s' "$t" | sed 's/[][\.*^$(){}?+|\/]/\\&/g')
        case "$t" in "="*) [[ "$plain" == *">$t"* ]] && return 0 ;; esac
        case "$t" in "]"*|"}"*|")"*|","*|"\\"*) [[ "$plain" =~ @[^[:space:]\<\>]*\>$esc ]] && return 0 ;; esac
      fi ;;
    *) return 1 ;;
  esac
  # A temporary variable: the same test as in this guard's own scan.
  [ -n "$DG_TEMP_VARS" ] && [ -n "${TEMP_TARGET_SUB:-}" ] || return 1
  [ "$(printf '%s\n' "$t" | DG_TEMPV="$DG_TEMP_VARS" DG_COMPV="$DG_COMP_VARS" perl -e "$TEMP_TARGET_SUB"'
    my $line = <STDIN>; chomp $line; print temp_target($line) ? "1" : "0";' 2>/dev/null)" = 1 ]
}
# Called when this guard allows or asks: every released guard must have answered allow, ask or
# block; a block wins, an ask is asked, anything else blocks.
dg_legacy_verdict() {
  local n rc base asked=
  if [ -z "$DG_LEGACY_TMP" ]; then
    [ "$DG_LEGACY_BYPASS" = 1 ] && return 0
    fail_check "прежние проверки не запущены"
  fi
  wait ${DG_LEGACY_PIDS[@]+"${DG_LEGACY_PIDS[@]}"} 2>/dev/null || true
  for n in "${DG_LEGACY_NAMES[@]}"; do
    base="$DG_LEGACY_TMP/$n"
    rc=$(cat "$base.rc" 2>/dev/null || true)
    case "$rc" in
      0)
        if [ -s "$base.out" ]; then
          jq -e -s 'length > 0 and all(.[]; (.hookSpecificOutput.permissionDecision? // "") == "ask")' "$base.out" >/dev/null 2>&1 \
            || { dg_legacy_cleanup; fail_check "прежняя проверка $n: неожиданный ответ"; }
          dg_legacy_temp_exempt "$base.out" || asked="$base.out"
        fi ;;
      2) cat "$base.err" >&2 2>/dev/null || true; dg_legacy_cleanup; exit 2 ;;
      *) dg_legacy_cleanup; fail_check "прежняя проверка $n, итог «${rc:-нет}»" ;;
    esac
  done
  if [ -n "$asked" ] && [ "$DG_NEW_ASKED" = 0 ]; then cat "$asked" 2>/dev/null || true; fi
  dg_legacy_cleanup
}
on_exit() {
  local rc=$?
  if [ "$rc" -ne 0 ] && [ "$rc" -ne 2 ]; then
    dg_legacy_cleanup
    fail_check "неожиданный выход, код $rc"
  fi
  if [ "$rc" -eq 0 ]; then
    dg_legacy_verdict
    [ -n "${DG_PROOF:-}" ] && printf 'ok %s' "$DG_NONCE" >"$DG_PROOF"
  fi
  dg_legacy_cleanup
}
trap on_exit EXIT
# Killed while waiting (a harness timeout): the legacy runs go with it, and the answer is a block.
trap 'dg_legacy_cleanup; exit 2' TERM INT HUP QUIT
# The caller's shell settings must not change how this file reads the text (rc.11 red team F12:
# SHELLOPTS=noglob reached the hook).
set +f
shopt -u nullglob failglob 2>/dev/null || true
unset GLOBIGNORE CDPATH
IFS=$' \t\n'

# matches TEXT <grep options and pattern...> — 0 = match, 1 = no match. A grep or printf that
# FAILS (exit code 2 or more: a broken binary, a bad pattern) is a failed check and blocks;
# inside `if cmd | grep -q ...` it used to read as "no match" and let the call through.
# `grep -c` reads all its input, so an early exit of grep cannot raise SIGPIPE in printf.
matches() {
  local text=$1 feed=0 found=0
  shift
  { printf '%s\n' "$text" | grep -c "$@" >/dev/null; feed=${PIPESTATUS[0]} found=${PIPESTATUS[1]}; } || true
  [ "$feed" -eq 0 ] || fail_check "printf, код $feed"
  case "$found" in
    0|1) return "$found" ;;
    *) fail_check "grep, код $found" ;;
  esac
}

# Bypass: only from the pilot's real shell (the same contract as secret-leak-block.sh —
# the hook reads its own process env, not the command text, so the agent cannot set it for itself).
# Strict comparison with "1" (not -n) — the same inconsistency in secret-leak-block.sh
# (there it is -n) is acceptable for existing code, but should not be copied into a new one
# (Codex peer review, WP-544 Phase 1, 20.08): -n would let CC_ALLOW_DESTRUCTIVE_INPUT=0 through as a bypass.
# First thing, before parsing the input: the pilot's bypass must work even with a broken jq.
[ "${CC_ALLOW_DESTRUCTIVE_INPUT:-}" = "1" ] && { DG_LEGACY_BYPASS=1; exit 0; }

# Portable timeout (same helper as rule-engine.sh:_safe_timeout — kept local,
# not sourced, since this hook has no other dependency on rule-engine.sh).
# Plain `timeout` is a GNU coreutils binary, not part of base macOS: on a
# clean Mac install (no Homebrew coreutils) it is simply absent, `command not
# found` exits 127, and the `if !` below treats that identically to a real jq
# failure — every Bash call gets fail-closed blocked (issue #754).
_safe_timeout() {
  local t="$1"; shift
  if command -v gtimeout &>/dev/null; then
    gtimeout "$t" "$@"
  elif command -v timeout &>/dev/null; then
    timeout "$t" "$@"
  else
    perl -e "alarm $t; exec @ARGV" -- "$@"
  fi
}

# Read stdin once: a pipe/redirected fd is fully drained by the first jq call,
# so a second `jq` reading raw stdin always sees EOF and returns empty — this
# silently zeroed out $CWD on every invocation (found WP-547, 03.09, while
# verifying the stash-pop/apply check below, which depends on the real cwd).
HOOK_INPUT=$(cat 2>/dev/null || true)

# The folder is found from the real path of this file, so a hook reached through a symlink still
# finds it. Each file is checked against its sha256 before it runs.
DG_HOOK_REAL_DIR=$(perl -MCwd=abs_path -MFile::Basename=dirname -e 'my $p = abs_path($ARGV[0]); print dirname($p) if defined $p' -- "${BASH_SOURCE[0]}") \
  || fail_check "perl, путь хука"
[ -n "$DG_HOOK_REAL_DIR" ] || fail_check "путь хука не найден"
DG_LEGACY_DIR="$DG_HOOK_REAL_DIR/destructive-guard.d"
DG_LEGACY_CHECK=$(perl -MDigest::SHA -e '
  my $dir = shift;
  while (@ARGV) {
    my ($name, $want) = (shift, shift);
    my $f = "$dir/$name.sh";
    if (-l $f || !-f $f || !-r $f) { print "$name: нет файла"; exit 0; }
    my $sha = Digest::SHA->new(256);
    eval { $sha->addfile($f); 1 } or do { print "$name: не читается"; exit 0; };
    if ($sha->hexdigest ne $want) { print "$name: изменён"; exit 0; }
  }
  print "OK";
' -- "$DG_LEGACY_DIR" "${DG_LEGACY_NAMES[0]}" "${DG_LEGACY_SHA256[0]}" "${DG_LEGACY_NAMES[1]}" "${DG_LEGACY_SHA256[1]}" \
  "${DG_LEGACY_NAMES[2]}" "${DG_LEGACY_SHA256[2]}") || fail_check "perl, проверка прежних проверок"
[ "$DG_LEGACY_CHECK" = OK ] || block "прежние проверки в $DG_LEGACY_DIR не в порядке (${DG_LEGACY_CHECK}) — без них проверка опасных команд не работает, команда не пропущена. Восстанови папку обновлением (update.sh). Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
# One run: the released guard in its own process group, the shell settings of the caller removed.
# The runner writes the exit code to NAME.rc when the guard ends; "timeout" past the time limit,
# "orphan" when the hook is gone. Killed (TERM), or on either of those, it kills the whole group
# of the guard, so no process of it outlives the hook.
DG_LEGACY_RUN_PL='
  use strict; use warnings; use POSIX ();
  my ($guard, $hookdir, $in, $out, $err, $rcf, $limit, $pathpre, $watch) = @ARGV;
  my $parent = getppid();
  # Removes the whole folder of this call: the command text must not outlive the hook (rc.12, F17).
  my $dir = $in; $dir =~ s{/[^/]*$}{};
  my $wipe = sub { unlink(glob("$dir/bin/*"), glob("$dir/*")); rmdir("$dir/bin"); rmdir($dir); };
  $ENV{PATH} = "$pathpre:$ENV{PATH}" if defined $pathpre && length $pathpre;
  delete @ENV{qw(BASH_ENV ENV SHELLOPTS BASHOPTS GLOBIGNORE CDPATH IFS POSIXLY_CORRECT)};
  $ENV{DG_LEGACY_HOOK_DIR} = $hookdir;
  my $put = sub {
    open(my $fh, ">", "$rcf.tmp") or return;
    print $fh "$_[0]\n"; close $fh; rename("$rcf.tmp", $rcf);
  };
  my $pid = fork();
  defined $pid or exit 1;
  if (!$pid) {
    setpgrp(0, 0);
    open(STDIN, "<", $in) and open(STDOUT, ">", $out) and open(STDERR, ">", $err) or POSIX::_exit(127);
    exec("bash", $guard) or POSIX::_exit(127);
  }
  my $stop = sub { kill("KILL", -$pid); kill("KILL", $pid); waitpid($pid, 0); };
  $SIG{TERM} = $SIG{INT} = $SIG{HUP} = $SIG{QUIT} = sub { $stop->(); exit 0; };
  my $deadline = time() + $limit;
  while (1) {
    if (waitpid($pid, POSIX::WNOHANG()) == $pid) {
      my $st = $?;
      $put->(($st & 127) ? 128 + ($st & 127) : $st >> 8);
      kill("KILL", -$pid);
      # One runner leaves a watcher behind that removes the folder if the hook dies by a signal
      # it cannot trap (KILL), after it has stopped waiting for the runners.
      if ($watch && !fork()) {
        POSIX::setsid();
        select(undef, undef, undef, 0.05) while kill(0, $parent);
        $wipe->();
        POSIX::_exit(0);
      }
      exit 0;
    }
    if (time() > $deadline) { $stop->(); $put->("timeout"); exit 0; }
    if (getppid() != $parent) { $stop->(); $wipe->(); exit 0; }
    select(undef, undef, undef, 0.005);
  }
'
DG_LEGACY_TMP=$(mktemp -d "${TMPDIR:-/tmp}/dg-legacy.XXXXXX") || fail_check "mktemp, прежние проверки"
chmod 700 "$DG_LEGACY_TMP" || fail_check "chmod, прежние проверки"
printf '%s' "$HOOK_INPUT" >"$DG_LEGACY_TMP/input" || fail_check "запись входа прежних проверок"
# The released guards read the command with `jq -r`. A jq that writes CR LF for every newline of
# the text (native Windows jq) gets replaced for them by one that writes the bytes as they are:
# `jq -b` where it exists, else the CRs that text mode added are removed from its output. The probe
# runs on every platform, not only where uname says Windows (rc.12 red team, F15).
DG_LEGACY_PATH=
# Captured, not piped into `grep -q`: under pipefail its early exit would fail the probe.
DG_JQ_NL=$(printf '"a\\nb"' | jq -j . 2>/dev/null; printf x)
if [ "$DG_JQ_NL" != $'a\nbx' ]; then
  dg_jq=$(command -v jq) || fail_check "jq не найден"
  mkdir "$DG_LEGACY_TMP/bin" || fail_check "mkdir, прежние проверки"
  if [ "$(printf '"a\\nb"' | jq -b -j . 2>/dev/null; printf x)" = $'a\nbx' ]; then
    printf '#!/bin/bash\nexec %q -b "$@"\n' "$dg_jq" >"$DG_LEGACY_TMP/bin/jq"
  else
    printf '#!/bin/bash\nset -o pipefail\n%q "$@" | tr -d %q\n' "$dg_jq" $'\r' >"$DG_LEGACY_TMP/bin/jq"
  fi
  chmod +x "$DG_LEGACY_TMP/bin/jq" || fail_check "chmod, прежние проверки"
  DG_LEGACY_PATH="$DG_LEGACY_TMP/bin"
fi
dg_watch=1
for dg_name in "${DG_LEGACY_NAMES[@]}"; do
  perl -e "$DG_LEGACY_RUN_PL" -- "$DG_LEGACY_DIR/$dg_name.sh" "$DG_HOOK_REAL_DIR" "$DG_LEGACY_TMP/input" \
    "$DG_LEGACY_TMP/$dg_name.out" "$DG_LEGACY_TMP/$dg_name.err" "$DG_LEGACY_TMP/$dg_name.rc" "$DG_LEGACY_LIMIT" "$DG_LEGACY_PATH" \
    "$dg_watch" </dev/null >/dev/null 2>&1 &
  DG_LEGACY_PIDS+=("$!")
  dg_watch=0
done

# Fail-closed on a malformed/schema-invalid envelope (WP-544 Д22, peer session
# 2026-09-08-25-wp544-continue-f7, Codex). The old `jq ... // empty || true`
# swallowed any jq parse error into an empty $CMD, and the next line read
# that as "no command, nothing to check" and exited 0 — a truncated payload
# with a real `rm -rf /x` inside it passed silently (reproduced live). `jq -e`
# on the whole envelope fails (non-zero exit) on a parse error, a non-object
# root, a missing/null/non-string/empty `tool_input.command`, or `jq` itself
# missing — none of those can be told apart from an actually-dangerous
# command with certainty, so all of them block rather than pass through.
# Never echo the raw payload here: it can carry command text with secrets.
# `timeout 5` on every jq call over $HOOK_INPUT (defense-in-depth, cold review
# WP-544 Д22, 08.09): jq reads over a pipe so it isn't hit by the ARG_MAX bug
# above, but nothing bounded how long it could run on a pathological payload
# either — a hang here would hang the hook, and by the same fail-closed logic
# as the rest of this block, a hung/killed jq (exit 124) blocks too.
if ! printf '%s' "$HOOK_INPUT" | _safe_timeout 5 jq -e \
  'type == "object" and (.tool_input | type) == "object" and (.tool_input.command | type) == "string" and (.tool_input.command | length) > 0' \
  >/dev/null 2>&1; then
  block "не удалось разобрать вход хука, либо tool_input.command отсутствует/пустой/неверного типа — блокирую как неопределённо опасный запрос."
fi
# `|| block ...`, not a bare assignment: under `set -e` a failing command
# substitution assigned straight to a variable kills the script with jq's own
# raw exit code, bypassing block()'s deliberate exit 2 — the same "crash
# instead of a decision" class as the ARG_MAX bug above. This jq call should
# never actually fail here (the identical content just parsed successfully
# one line up), but "should never fail" is exactly the assumption Д22 exists
# to not make.
# `jq -j` and the `x` sentinel keep trailing newlines: `$(…)` would strip them, and with them the
# newline of a final backslash-newline, which then hid the last word (rc.6 red team, F3).
# Base64 keeps the exact bytes of the command: a native Windows jq writes every newline of a raw
# string as CR LF, and the stray CR broke here-doc delimiters and quotes on Git Bash (Windows check
# of the rc.11 red team F12 fix).
CMD=$(printf '%s' "$HOOK_INPUT" | jq -j '.tool_input.command | @base64' | perl -MMIME::Base64 -0777 -ne 'print decode_base64($_)' && printf x) \
  || block "jq отказал при извлечении команды после успешной валидации — блокирую."
CMD=${CMD%x}
# Kept before the line joining below, which drops a final backslash: bash 5 and dash pass it on as a
# word of its own, so a plain-mv check on the rewritten text would miss the real destination.
CMD_AS_SENT=$CMD
# Base64 too: the exact bytes, without stripping a CR that is really in the path (rc.12, F14).
CWD=$(printf '%s' "$HOOK_INPUT" | jq -j '(.cwd // .tool_input.cwd // empty) | @base64' 2>/dev/null \
  | perl -MMIME::Base64 -0777 -ne 'print decode_base64($_)' 2>/dev/null || true)

# Line continuations are removed first, the way bash does before it reads the words (rc.2 red team,
# finding A): `ls # don't` + `grep zz F > \` + `params.yaml` ran `grep zz F > params.yaml`, while the
# passes below, which know no comments, read the quote of the comment as an open string and never
# joined the split redirection. A backslash-newline goes away everywhere except inside single quotes,
# `$'…'`, a `#` comment (it ends at the newline) and the body of a here-doc with a quoted delimiter;
# an unquoted-delimiter body is joined as bash joins it, before the delimiter is compared. Inside a
# quoted body a continuation is joined too unless the next line closes the body: a body fed to an
# interpreter is joined by that interpreter, and a data body is dropped below anyway. A here-doc
# whose body never closes was not one (an arithmetic `<<`): the text is then joined everywhere
# outside quotes and comments. A backslash that ends the whole text escapes nothing: bash, zsh and
# sh drop it and run the command, so it is dropped here too (rc.6 red team, F3: `git push --force\`
# hid `--force` from every rule anchored on a space or the end). Every pass below reads only the
# joined text.
JOIN_CONTINUATIONS_PL='
  use strict; use warnings;
  my $text = do { local $/; <STDIN> };
  sub body_lines {
    # Reads the bodies of @$pending from $$i; returns 0 when a body is not closed.
    my ($s, $i, $pending, $out) = @_;
    my $n = length $s;
    for my $h (@$pending) {
      my ($delim, $quoted, $dash) = @$h;
      my $closed = 0;
      while ($$i < $n) {
        my $e = index($s, "\n", $$i); $e = $n if $e < 0;
        my $line = substr($s, $$i, $e - $$i);
        $$i = $e < $n ? $e + 1 : $n;
        my $probe_of = sub { my $p = shift; $p =~ s/^\t+// if $dash; return $p; };
        while ($line =~ /(?<!\\)(?:\\\\)*\\$/ && $$i < $n) {
          my $e2 = index($s, "\n", $$i); $e2 = $n if $e2 < 0;
          my $next = substr($s, $$i, $e2 - $$i);
          last if $quoted && $probe_of->($next) eq $delim;
          chop $line;
          $line .= $next;
          $$i = $e2 < $n ? $e2 + 1 : $n;
        }
        $$out .= $line . "\n";
        if ($probe_of->($line) eq $delim) { $closed = 1; last; }
      }
      return 0 unless $closed;
    }
    @$pending = ();
    return 1;
  }
  sub join_text {
    my ($s, $heredocs, $quotes) = @_;
    my $out = q{};
    my @stack = (q{N});   # N code, S single quote, A $quote, D double quote, B backtick, P $( … ),
                          # X ${ … }, $(( … )), $[ … ] or (( … )), closed by $close[-1]
    my @depth;            # parentheses open inside each P frame
    my (@close, @xdepth, @xdollar); # closing bracket, brackets open inside, `$((` flag of each X frame
    my @pending;          # here-docs whose bodies start at the next code newline
    my $push_x = sub { my ($close, $dollar) = @_; push @stack, q{X}; push @xdepth, 0; push @close, $close; push @xdollar, $dollar; };
    my $word_start = 1;
    my $n = length $s;
    pos($s) = 0;
    while (pos($s) < $n) {
      my $top = $stack[-1];
      if ($top eq q{S}) {
        $s =~ /\G[^\x27]*\x27?/gc;
        my $m = $&;
        # A single-quoted text that ends in a lone backslash (bash -c, eval, a here-string) is
        # run by a shell that drops that backslash, as at the end of the call (rc.8 red team, F6).
        if (substr($m, -1) eq "\x27") { pop @stack; $m =~ s/(?<!\\)((?:\\\\)*)\\\x27\z/$1\x27/; }
        $out .= $m; next;
      }
      if ($top eq q{A}) {
        $s =~ /\G(?:[^\x27\\]|\\.)*(?:\\\z)?(\x27?)/gcs; $out .= $&; pop @stack if length $1; next;
      }
      if ($s =~ /\G\\\n/gc) { next; }
      if ($s =~ /\G\\(.)/gcs) { $out .= $&; $word_start = 0; next; }
      if ($top eq q{D}) {
        if ($s =~ /\G[^"\\`\$]+/gc) { $out .= $&; next; }
        if ($s =~ /\G"/gc) { $out .= q{"}; pop @stack; next; }
        if ($s =~ /\G`/gc) { $out .= "`"; push @stack, q{B}; $word_start = 1; next; }
        if ($s =~ /\G\$\(/gc) { $out .= q{$(}; push @stack, q{P}; push @depth, 0; $word_start = 1; next; }
        # `"${x:-"<<EOF"}"`: the word of ${…} has quotes of its own (rc.8 red team, F6).
        if ($s =~ /\G\$\{/gc) { $out .= "\$\{"; $push_x->("}", 0); $word_start = 0; next; }
        $s =~ /\G./gcs; $out .= $&; next;
      }
      if ($s =~ /\G\n/gc) {
        $out .= "\n"; $word_start = 1;
        if (@pending) {
          my $i = pos($s);
          return undef unless body_lines($s, \$i, \@pending, \$out);
          pos($s) = $i;
        }
        next;
      }
      if ($word_start && $s =~ /\G#[^\n]*/gc) { $out .= $&; next; }
      if ($quotes && $s =~ /\G\x27/gc) { $out .= "\x27"; push @stack, q{S}; $word_start = 0; next; }
      if ($quotes && $s =~ /\G\$\x27/gc) { $out .= "\$\x27"; push @stack, q{A}; $word_start = 0; next; }
      if ($quotes && $s =~ /\G"/gc) { $out .= q{"}; push @stack, q{D}; $word_start = 0; next; }
      # `<<` inside an expansion is a shift or plain text, not a here-doc (rc.6 red team, F4).
      # So is `<<` inside `for((`, `if((` and an array subscript `x[1<<W]=5`, `x=([1<<W]=5)` (rc.8, F6).
      my $xo;
      if ($s =~ /\G(?:\$\(\(|\$\{|\$\[)/gc) { $xo = $&; }
      elsif (substr($s, pos($s), 2) eq "((") {
        my $back = length($out) > 16 ? substr($out, -16) : $out;
        if ($back =~ /(?:^|[\s;&|()!{])(?:(?:if|elif|while|until|for|then|do|else|time|coproc)[ \t]*)?\z/) { $xo = "(("; pos($s) += 2; }
      }
      elsif (substr($s, pos($s), 1) eq "(") {
        # An array literal `x=(…)` (rc.10 red team, F10).
        my $back = length($out) > 64 ? substr($out, -64) : $out;
        if ($back =~ /(?:^|[\s;&|(])[A-Za-z_][A-Za-z0-9_]*\+?=\z/) { $xo = "("; pos($s) += 1; }
      }
      elsif (substr($s, pos($s), 1) eq "[") {
        my $back = length($out) > 64 ? substr($out, -64) : $out;
        # Only a real subscript, closed by `]=` or `]+=` on the line: `: x[ <<W` is a word and a
        # here-doc (rc.12 red team, F16).
        if ($back =~ /(?:(?:^|[\s;&|(])[A-Za-z_][A-Za-z0-9_]*|[A-Za-z0-9_]\+?=\()\z/ && $s =~ /\G\[[^\]\n]{0,256}\]\+?=/) { $xo = "["; pos($s) += 1; }
      }
      if (defined $xo) {
        $out .= $xo;
        $push_x->(substr($xo, -1) eq "{" ? "}" : substr($xo, -1) eq "[" ? "]" : ")", $xo eq "\$((" ? 1 : 0);
        $word_start = $xo =~ /\(\z/ ? 1 : 0; next;
      }
      if ($s =~ /\G(?:\$|[<>])\(/gc) { $out .= $&; push @stack, q{P}; push @depth, 0; $word_start = 1; next; }
      if ($s =~ /\G`/gc) {
        $out .= "`";
        if ($top eq q{B}) { pop @stack; $word_start = 0; } else { push @stack, q{B}; $word_start = 1; }
        next;
      }
      if ($top eq q{P} && $s =~ /\G([()])/gc) {
        $out .= $1;
        if ($1 eq "(") { $depth[-1]++; $word_start = 1; next; }
        if ($depth[-1]) { $depth[-1]--; } else { pop @stack; pop @depth; }
        $word_start = 0; next;
      }
      if ($top eq q{X} && $s =~ /\G[(){}\[\]]/gc) {
        my $c = $&;
        $out .= $c;
        my $open = { ")" => "(", "}" => "{", "]" => "[" }->{$close[-1]};
        if ($c eq $open) { $xdepth[-1]++; }
        elsif ($c eq $close[-1]) {
          if ($xdepth[-1]) { $xdepth[-1]--; }
          elsif ($xdollar[-1] && substr($s, pos($s), 1) ne ")") {
            # `$((1)<<W)` has no `))`: bash reads `$( (1)<<W )`, a command substitution (rc.8, F6).
            pop @xdepth; pop @close; pop @xdollar; $stack[-1] = q{P}; push @depth, 0;
          }
          else {
            # `))` closes an arithmetic frame; a single `)` ends it as well.
            $out .= ")" if $c eq ")" && $s =~ /\G\)/gc;
            pop @stack; pop @xdepth; pop @close; pop @xdollar;
          }
        }
        $word_start = $c eq "(" ? 1 : 0; next;
      }
      # A here-doc opens a body only at command level: one inside $(…), a backquote, <(…) or an
      # expansion may close before its body, and shells disagree (rc.10 red team, F10).
      if ($s =~ /\G<<</gc) { $out .= "<<<"; $word_start = 1; next; }
      if ($heredocs && $top eq q{N} && $s =~ /\G<<(?!<)(-?)[ \t]*/gc) {
        my $dash = $1 eq q{-};
        $out .= $&;
        # The delimiter word: quotes and backslashes make it quoted; a continuation inside is joined.
        my ($delim, $quoted) = (q{}, 0);
        while (pos($s) < $n) {
          if ($s =~ /\G\\\n/gc) { next; }
          if ($s =~ /\G\\(.)/gcs) { $out .= $&; $delim .= $1; $quoted = 1; next; }
          if ($s =~ /\G\$?\x27([^\x27]*)\x27?/gc) { $out .= $&; $delim .= $1; $quoted = 1; next; }
          if ($s =~ /\G"((?:[^"\\]|\\.)*)"?/gcs) { $out .= $&; $delim .= $1; $quoted = 1; next; }
          if ($s =~ /\G[^ \t\n;&|()<>\\\x27"]+/gc) { $out .= $&; $delim .= $&; next; }
          last;
        }
        push @pending, [ $delim, $quoted, $dash ];
        $word_start = 0; next;
      }
      if ($top eq q{X} && $s =~ /\G[^\\\n#\x27"`\$()<{}\[\]]+/gc) {
        $out .= $&; $word_start = $& =~ /[\s;&|()<>]$/ ? 1 : 0; next;
      }
      if ($top ne q{X} && $s =~ /\G[^\\\n#\x27"`\$()<\[]+/gc) {
        $out .= $&; $word_start = $& =~ /[\s;&|()<>]$/ ? 1 : 0; next;
      }
      $s =~ /\G./gcs; $out .= $&; $word_start = $& =~ /[\s;&|()<>]/ ? 1 : 0;
    }
    return undef if @pending;
    # A single quote left open: bash stops with a syntax error there, but the passes below may
    # still read the text differently, so the call is joined again with quotes ignored.
    return ($out, scalar grep { $_ eq q{S} || $_ eq q{A} } @stack);
  }
  sub drop_final_backslash { my $t = shift; $t =~ s/(?<!\\)((?:\\\\)*)\\\z/$1/; return $t; }
  # Most calls have no continuation at all: nothing to join.
  if (index($text, "\\\n") < 0 && index($text, "\\\x27") < 0) { print drop_final_backslash($text); exit 0; }
  sub join_any { my $q = shift; my @r = join_text($text, 1, $q); @r = join_text($text, 0, $q) unless defined $r[0]; return @r; }
  my ($joined, $open) = join_any(1);
  ($joined) = join_any(0) if $open;
  print drop_final_backslash($joined);
'
CMD=$(printf '%s' "$CMD" | perl -e "$JOIN_CONTINUATIONS_PL") || fail_check "perl, склейка переносов строк"
HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
WORKSPACE_ROOT="$(cd "$HOOK_DIR/../.." && pwd -P)"
GUARDED_RM="$WORKSPACE_ROOT/.claude/bin/guarded-rm"

# --- what this hook is allowed to look at (WP-545, 06.09) -------------------
#
# Every check below used to match against the raw Bash call text. Two live
# false positives in one session showed what that costs:
#   * writing a document through `cat > file <<'EOF' ... EOF` was refused as
#     `rm -rf`, because the check greps `rm`, a `-r`-ish flag and a `-f`-ish
#     flag ANYWHERE in the call: `rm -f "$PROMPT_FILE"` (a temp-file cleanup)
#     supplied two of them and the unrelated `--add-dir` of another command
#     supplied the "recursive" one;
#   * a session-close call was refused as `git add .`, because the standalone
#     `.` of `. "$HOME/.../publish-gate.sh"` (shell `source`) sat on a LATER
#     LINE of the same call, and the segment splitter did not treat a newline
#     as a command separator, so it landed inside the `git add` segment.
#
# So the text scanned is narrowed twice, before any check runs: heredoc bodies
# sent to data commands are removed, while bodies sent to literal shell/SQL
# interpreters remain; a newline separates commands the same way `;` does.
CMD_EXEC=$(printf '%s' "$CMD" | perl -e '
  # Read via stdin, not $ENV{CMD_SCAN}: a command text passed through the
  # process environment is subject to the same execve ARG_MAX as argv (found
  # by cold review, WP-544 Д22, 08.09 — a ~1.1MB command crashed this call
  # with "Argument list too long" (exit 126) instead of reaching block() or
  # exit 0, bypassing every check below it). Stdin has no such limit.
  my $text = do { local $/; <STDIN> };
  my @lines = split(/\n/, $text, -1);
  # Set when a `<<` was not taken for a here-doc: inside ${…}, $((…)), $[…], ((…)), an array
  # subscript or literal (rc.6 red team, F4; rc.10, F10), in a comment, or in $(…), <(…) or a
  # backquote (rc.8, F6; rc.10, F10).
  my $shift_in_expansion = 0;
  # Скан состояния кавычек — чистая функция (состояние, текст): заголовок с
  # переносами сканируется инкрементально, каждый новый сегмент один раз,
  # состояние переносится между итерациями. Прежняя continued_header заново
  # проходила всю уже склеенную строку на каждом переносе — квадратичное
  # время на длинных `\`-цепочках (issue #1148).
  # Returns the quote open at the end of $line ("a" for $\x27…\x27) and whether the line ends in a
  # comment: a backslash there is part of the comment, not a continuation (rc.8 red team, F5).
  sub scan_quote_state {
    my ($line, $quote) = @_;
    my $escaped = -1;
    for (my $i = 0; $i < length($line); $i++) {
      my $char = substr($line, $i, 1);
      if (defined $quote) {
        if ($quote ne chr(39) && $char eq "\\" && $i + 1 < length($line)) { $i++; next; }
        undef $quote if $char eq ($quote eq "a" ? chr(39) : $quote);
      } elsif ($char eq "\\" && $i + 1 < length($line)) {
        $i++; $escaped = $i;
      } elsif ($char eq "#" && ($i == 0 || ($escaped != $i - 1 && substr($line, $i - 1, 1) =~ /[\s;&|()<>`]/))) {
        return (undef, 1);
      } elsif ($char eq chr(39) && $i && substr($line, $i - 1, 1) eq "\$") {
        $quote = "a";
      } elsif ($char eq chr(39) || $char eq q{"}) {
        $quote = $char;
      }
    }
    return ($quote, 0);
  }

  sub is_data_command {
    my ($first, $next) = @_;
    return 1 if lc($first) =~ /^(?:cat|echo|printf|test|\[|type|which|python[0-9.]*|perl|jq|sed|awk|grep|rg|tee|head|tail|wc|sort|uniq|cut|ls)$/;
    return 1 if lc($first) eq q{command} && ($next // q{}) =~ /^-[vV]$/;
    return 0;
  }

  sub heredoc_recipient {
    my ($fragment) = @_;
    my @words = grep { length } split(/\s+/, $fragment);
    # Data commands may mention an interpreter as a filename or argument.
    # Their heredoc is still data; aliases/functions changing the command
    # meaning are dynamic and outside this static check.
    my $first = $words[0] // q{};
    $first =~ s/<<-?.*$//;
    $first =~ s/^[!({]+//;
    $first =~ s{^.*[/\\]}{};
    $first =~ s/[;)}]+$//;
    $first =~ s/^[\x27"]+|[\x27"]+$//g;
    $first =~ s/\.exe$//i;
    return 0 if is_data_command($first, $words[1]);
    # A wrapper or remote shell may carry the interpreter. For other commands,
    # scanning later words errs toward keeping data, not discarding runnable code.
    for my $word (@words) {
      $word =~ s/<<-?.*$//;
      $word =~ s/^[!({]+//;
      $word =~ s{^.*[/\\]}{};
      $word =~ s/[;)}]+$//;
      $word =~ s/^[\x27"]+|[\x27"]+$//g;
      $word =~ s/\.exe$//i;
      return 1 if lc($word) =~ /^(?:(?:ba|z|k|da)?sh|ssh|psql|mysql|sqlite3)$/;
    }
    return 0;
  }

  sub data_command_before_heredoc {
    my ($fragment) = @_;
    $fragment =~ s/^\s+//;
    # Assignments and output redirects can precede a command, including one
    # placed to the right of the heredoc operator.
    while ($fragment =~ s/^(?:[A-Za-z_][A-Za-z0-9_]*=\S+|\d*(?:>>|<>|<&|>&|>\||>|<)\s*\S+)\s*//) {}
    $fragment =~ s/^\s*(?:(?:if|then|else|do)\b\s*)+//;
    my @words = grep { length } split(/\s+/, $fragment);
    while (@words) {
      if (lc($words[0]) eq q{env}) {
        shift @words;
        shift @words while @words && $words[0] =~ /^[A-Za-z_][A-Za-z0-9_]*=/;
      } elsif (lc($words[0]) eq q{sudo}) {
        shift @words;
        while (@words && $words[0] =~ /^-/) {
          my $option = shift @words;
          shift @words if @words && $option =~ /^(?:-u|--user)$/;
        }
      } else { last; }
    }
    my $first = $words[0] // q{};
    $first =~ s/^[!({]+//;
    $first =~ s{^.*[/\\]}{};
    $first =~ s/[;)}]+$//;
    $first =~ s/^[\x27"]+|[\x27"]+$//g;
    $first =~ s/\.exe$//i;
    return is_data_command($first, $words[1]);
  }

  sub right_command_stages {
    my ($tail) = @_;
    my @stages;
    my $stage = q{};
    my $quote;
    for (my $i = 0; $i < length($tail); $i++) {
      my $char = substr($tail, $i, 1);
      my $next = substr($tail, $i + 1, 1);
      my $prev = $i ? substr($tail, $i - 1, 1) : q{};
      if (defined $quote) {
        $stage .= $char;
        if ($quote ne chr(39) && $char eq "\\" && $i + 1 < length($tail)) {
          $stage .= $next; $i++; next;
        }
        undef $quote if $char eq $quote;
        next;
      }
      if ($char eq "\\" && $i + 1 < length($tail)) { $stage .= $char . $next; $i++; next; }
      if ($char eq chr(39) || $char eq q{"}) { $quote = $char; $stage .= $char; next; }
      last if $char eq q{;};
      if ($char eq q{|} && $prev ne q{>}) {
        last if $next eq q{|};
        push @stages, $stage;
        $stage = q{};
        $i++ if $next eq q{&}; # |& forwards both streams into the next stage.
        next;
      }
      last if $char eq q{&} && $prev !~ /[<>]/ && $next ne q{>};
      $stage .= $char;
    }
    push @stages, $stage;
    return @stages;
  }

  sub compound_end {
    my ($fragment) = @_;
    return q{fi} if $fragment =~ /^\s*if\b/;
    return q{done} if $fragment =~ /^\s*(?:for|while|until|select)\b/;
    return q{esac} if $fragment =~ /^\s*case\b/;
    return q{};
  }

  sub compound_recipient {
    my ($source, $end) = @_;
    # Loop lists and case labels are data. Scan command fragments in the
    # construct, conservatively including every possible branch.
    if ($end eq q{done} && $source =~ /^\s*(?:for|select)\b/) {
      $source =~ s/^.*?(?:;|\n)\s*do\b//s;
    } elsif ($end eq q{esac}) {
      $source =~ s/^\s*case\b.*?\bin\b//s;
      $source =~ s/(?:^|;;|;&|;;&)\s*[^)\n]*\)/;/g;
    }
    for my $fragment (split(/[;\n]/, $source)) {
      $fragment =~ s/^\s*(?:(?:if|then|elif|else|do|while|until)\b\s*)+//;
      return 1 if heredoc_recipient($fragment);
    }
    return 0;
  }

  sub line_heredocs {
    my ($line, $initial_quote, $initial_depth, $prior_group_source, $compound_frames, $expansions, $bq_state) = @_;
    my (@specs, $start, $group_depth, $closed_prior_group, $last_heredoc_end);
    my $swallow_at = -1;
    # A backquote open at the end of a line stays open on the next one (rc.12 comparison, row r480).
    my $in_bq = $$bq_state;
    my $in_word_at = -1;   # the char at this index ends inside a word: escaped, or closing $(…) or a backquote
    my $quote = $initial_quote;
    $start = 0;
    $group_depth = $initial_depth;
    $closed_prior_group = 0;
    $last_heredoc_end = -1;
    for (my $i = 0; $i < length($line); $i++) {
      my $char = substr($line, $i, 1);
      if (defined $quote) {
        if ($quote ne chr(39) && $char eq "\\" && $i + 1 < length($line)) { $i++; next; }
        if ($quote eq q{"} && $char eq "\$" && substr($line, $i + 1, 1) eq "{") {
          # `"${x:-"<<EOF"}"`: the word of ${…} has quotes of its own (rc.8 red team, F6).
          push @$expansions, { close => "}", skip => 0, depth => 0, requote => q{"} };
          undef $quote; $i++; next;
        }
        undef $quote if $char eq ($quote eq "a" ? chr(39) : $quote);
        next;
      }
      if ($char eq "\\" && $i + 1 < length($line)) { $i++; $in_word_at = $i; next; }
      if ($char eq "`") { $in_bq = !$in_bq; $in_word_at = $i unless $in_bq; next; }
      # A comment: a `<<` or a quote in it means nothing; in backquotes it ends at the backquote.
      # Inside ${…} and the like `#` starts no comment; in an array literal it does.
      # `a\ #b`, `$(:)#b`, `` `:`#b ``: the `#` is inside a word, no comment (rc.12 red team, F16).
      if ($char eq "#" && ($i == 0 || ($in_word_at != $i - 1 && substr($line, $i - 1, 1) =~ /[\s;&|()<>`]/))
          && !grep { !$_->{comsub} && !$_->{array} } @$expansions) {
        $shift_in_expansion = 1 if index($line, "<<", $i) >= 0;
        last unless $in_bq;
        my $e = index($line, "`", $i);
        last if $e < 0;
        $i = $e - 1; next;
      }
      if ($char eq chr(39) && $i && substr($line, $i - 1, 1) eq "\$") { $quote = "a"; next; }
      if ($char eq chr(39) || $char eq q{"}) { $quote = $char; next; }
      # Open expansions ${…}, $((…)), $[…], ((…)) (also after for/if/while/`)`…), array subscripts
      # x[…] and literals x=(…), command and process substitutions $(…), <(…), >(…), kept across
      # lines in @$expansions: a `<<` inside one is not a here-doc. Only tracked here; the group
      # logic below is unchanged.
      if ($char =~ /[\$(){}\[\]]/) {
        my $top = @$expansions ? $expansions->[-1] : undef;
        my $two = substr($line, $i, 2);
        if ($char eq "\$" && substr($line, $i + 1, 2) eq "((") { push @$expansions, { close => ")", skip => 2, depth => 0, arith => 1, dollar => 1 }; }
        elsif ($two eq "\$(" || ($char eq "(" && $i && substr($line, $i - 1, 1) =~ /[<>]/)) {
          # $(…) and a process substitution <(…), >(…) (rc.10 red team, F10).
          push @$expansions, { close => ")", skip => 1, depth => 0, comsub => 1 };
        }
        elsif ($two eq "\$\{" || $two eq "\$[") { push @$expansions, { close => substr($two, 1) eq "{" ? "}" : "]", skip => 1, depth => 0 }; }
        elsif ($two eq "((" && !($top && $top->{skip})
               && substr($line, $i > 16 ? $i - 16 : 0, $i > 16 ? 16 : $i) =~ /(?:^|[\s;&|()!{])(?:(?:if|elif|while|until|for|then|do|else|time|coproc)[ \t]*)?$/) {
          push @$expansions, { close => ")", skip => 2, depth => 0, arith => 1 };
        }
        elsif ($char eq "[" && !($top && $top->{close} eq "]")
               && substr($line, $i > 64 ? $i - 64 : 0, $i > 64 ? 64 : $i) =~ /(?:(?:^|[\s;&|(])[A-Za-z_][A-Za-z0-9_]*|[A-Za-z0-9_]\+?=\()$/
               && substr($line, $i, 260) =~ /^\[[^\]]{0,256}\]\+?=/) {
          push @$expansions, { close => "]", skip => 1, depth => 0 };
        }
        elsif ($char eq "(" && !($top && $top->{skip})
               && substr($line, $i > 64 ? $i - 64 : 0, $i > 64 ? 64 : $i) =~ /(?:^|[\s;&|(])[A-Za-z_][A-Za-z0-9_]*\+?=$/) {
          # An array literal x=(…) (rc.10 red team, F10).
          push @$expansions, { close => ")", skip => 1, depth => 0, array => 1 };
        }
        if ($top = @$expansions ? $expansions->[-1] : undef) {
          my $open = { ")" => "(", "}" => "{", "]" => "[" }->{$top->{close}};
          if ($char eq $open) { if ($top->{skip}) { $top->{skip}--; } else { $top->{depth}++; } }
          elsif ($char eq $top->{close}) {
            if ($swallow_at == $i) { }
            elsif ($top->{depth}) { $top->{depth}--; }
            elsif ($top->{dollar} && $top->{arith} && substr($line, $i + 1, 1) ne ")") {
              # `$((1)<<W)` has no `))`: bash reads `$( (1)<<W )`, a command substitution.
              $top->{arith} = 0; $top->{comsub} = 1;
            }
            else {
              pop @$expansions;
              $in_word_at = $i if $top->{comsub};
              $swallow_at = $i + 1 if $top->{arith} && substr($line, $i + 1, 1) eq ")";
              if ($top->{requote}) { $quote = $top->{requote}; next; }
            }
          }
        }
      }
      if ($char eq "(" || $char eq "{") { $group_depth++; next; }
      if ($char eq ")" || $char eq "}") {
        $group_depth-- if $group_depth;
        $closed_prior_group = 1 if $initial_depth && !$group_depth;
        next;
      }
      my $prev = $i ? substr($line, $i - 1, 1) : q{};
      my $next = substr($line, $i + 1, 1);
      # These are redirection operators, not shell command separators.
      next if ($char eq q{&} && ($prev =~ /[<>|]/ || $next eq q{>}))
           || ($char eq q{|} && $prev eq q{>});
      if (!$group_depth && $char =~ /[;&|]/) {
        my $fragment = substr($line, $start, $i - $start);
        if ($start >= $last_heredoc_end) {
          my $end = compound_end($fragment);
          if (length $end) { push @$compound_frames, { source => q{}, line_start => $start, end => $end }; }
          elsif ($fragment =~ /^\s*(fi|done|esac)\b/ && @$compound_frames && $compound_frames->[-1]{end} eq $1) {
            pop @$compound_frames;
          }
        }
        $start = $i + 1;
        if ($char eq q{|} && $next eq q{&}) { $start++; $i++; }
        $closed_prior_group = 0;
        next;
      }
      next unless substr($line, $i, 2) eq "<<";
      if (substr($line, $i, 3) eq "<<<") { $i += 2; next; }
      # A here-doc opens a body only at command level: inside an expansion, $(…), <(…) or a
      # backquote it may close before its body, and shells disagree (rc.10 red team, F10).
      if (@$expansions || $in_bq) { $shift_in_expansion = 1; next; }
      my $tail = substr($line, $i);
      # The delimiter is the whole word after `<<`/`<<-`, as bash reads it: up to an unquoted blank or
      # metacharacter, with quotes and backslashes removed; any quoting makes the body literal. A CR
      # is part of the word (rc.12 red team, F16); `END-MSG`, `W.x`, `E"O"F` are words too (rc.14, F18).
      next unless $tail =~ /^<<(-?)[ \t]*(?!<)/;
      my ($indent, $j) = ($1 eq q{-}, length($&));
      my ($delim, $quoted, $open) = (q{}, 0, 0);
      while ($j < length($tail)) {
        my $c = substr($tail, $j, 1);
        last if $c =~ /[ \t;&|()<>]/;
        if ($c eq "\\") { $quoted = 1; $delim .= substr($tail, $j + 1, 1); $j += 2; next; }
        if ($c eq chr(39) || ($c eq "\$" && substr($tail, $j + 1, 1) eq chr(39))) {
          my $from = $c eq chr(39) ? $j + 1 : $j + 2;
          my $e = index($tail, chr(39), $from);
          if ($c ne chr(39)) { $e = $from; $e += substr($tail, $e, 1) eq "\\" ? 2 : 1 while $e < length($tail) && substr($tail, $e, 1) ne chr(39); $e = -1 if $e >= length($tail); }
          if ($e < 0) { $open = 1; last; }
          $quoted = 1; $delim .= substr($tail, $from, $e - $from); $j = $e + 1; next;
        }
        if ($c eq q{"}) {
          my $e = $j + 1;
          my $word = q{};
          while ($e < length($tail) && substr($tail, $e, 1) ne q{"}) {
            if (substr($tail, $e, 1) eq "\\" && substr($tail, $e + 1, 1) =~ /[\\"\$`]/) { $e++; }
            $word .= substr($tail, $e, 1); $e++;
          }
          if ($e >= length($tail)) { $open = 1; last; }
          $quoted = 1; $delim .= $word; $j = $e + 1; next;
        }
        $delim .= $c; $j++;
      }
      # A quote that runs past the line or an empty word: not read here, so no body is dropped.
      if ($open || !length $delim) { $shift_in_expansion = 1; next; }
      my $match_length = $j;
      my $recipient = substr($line, $start, $i - $start);
      my $prefix_is_data = data_command_before_heredoc($recipient);
      my @right_stages = right_command_stages(substr($line, $i + $match_length));
      my $right_recipient = $right_stages[0];
      if ($recipient =~ /^\s*0?\s*$/) {
        # A redirect may precede its command: `<<EOF bash`, `0<<EOF psql`.
        # Only an empty/FD prefix is commandless; `cat <<EOF bash` still feeds
        # cat, with bash merely an argument. Stop at the next shell separator.
        $recipient = $right_recipient;
      }
      my $compound_end = $recipient =~ /^\s*(fi|done|esac)\s*$/ ? $1 : q{};
      my $frame;
      if (length $compound_end && @$compound_frames && $compound_frames->[-1]{end} eq $compound_end) {
        # A redirect on fi/done/esac belongs to the entire compound command.
        $frame = pop @$compound_frames;
        $recipient = $frame->{source} . substr($line, $frame->{line_start}, $i - $frame->{line_start});
      }
      $recipient = $prior_group_source . $recipient if $closed_prior_group;
      # Keep any body addressed to a literal interpreter, regardless of the
      # heredoc FD. It may be read through /dev/fd/N or a later FD chain;
      # `bash 2<<EOF` can therefore be rejected conservatively.
      my $keep = $frame ? compound_recipient($recipient, $frame->{end}) : heredoc_recipient($recipient);
      $keep ||= heredoc_recipient($right_recipient) unless $prefix_is_data;
      # A data command can forward the body over a pipe to a literal shell or
      # SQL client. A later `;`/`&&` command does not receive that body.
      for my $stage (@right_stages[1 .. $#right_stages]) {
        $keep ||= heredoc_recipient($stage);
      }
      push @specs, { indent => $indent, delim => $delim, keep => $keep, quoted => $quoted };
      $last_heredoc_end = $i + $match_length;
      $i += $match_length - 1;
    }
    if (!$group_depth && $start >= $last_heredoc_end) {
      my $fragment = substr($line, $start);
      my $end = compound_end($fragment);
      if (length $end) { push @$compound_frames, { source => q{}, line_start => $start, end => $end }; }
      elsif ($fragment =~ /^\s*(fi|done|esac)\b/ && @$compound_frames && $compound_frames->[-1]{end} eq $1) {
        pop @$compound_frames;
      }
    }
    for my $frame (@$compound_frames) {
      $frame->{source} .= substr($line, $frame->{line_start}) . "\n";
      $frame->{line_start} = 0;
    }
    $$bq_state = $in_bq;
    return (\@specs, $quote, $group_depth);
  }

  # The command substitutions $(…) and `…` of an unquoted here-doc body: bash runs them when it
  # reads the body, whatever command gets the text (rc.14 red team, F19; issue #1002). Each inner
  # command is returned as its own text, with a quote it leaves open closed after it.
  sub body_substitutions {
    my ($t) = @_;
    my @found;
    my $n = length $t;
    for (my $i = 0; $i < $n; $i++) {
      my $c = substr($t, $i, 1);
      if ($c eq "\\") { $i++; next; }
      my ($from, $end);
      if ($c eq "\$" && substr($t, $i + 1, 1) eq "(" && substr($t, $i + 2, 1) ne "(") {
        my ($depth, $q) = (0, undef);
        for (my $k = $i + 2; $k < $n; $k++) {
          my $d = substr($t, $k, 1);
          if (defined $q) { $k++ if $d eq "\\" && $q ne chr(39); undef $q if $d eq $q; next; }
          if ($d eq "\\") { $k++; next; }
          if ($d eq chr(39) || $d eq q{"}) { $q = $d; next; }
          if ($d eq "(") { $depth++; next; }
          if ($d eq ")") { if ($depth) { $depth--; next; } $end = $k; last; }
        }
        ($from, $end) = ($i + 2, defined $end ? $end : $n);
      } elsif ($c eq "`") {
        $end = $i + 1;
        $end += substr($t, $end, 1) eq "\\" ? 2 : 1 while $end < $n && substr($t, $end, 1) ne "`";
        ($from, $end) = ($i + 1, $end < $n ? $end : $n);
      } else { next; }
      my $inner = substr($t, $from, $end - $from);
      push @found, $inner;
      my ($q) = scan_quote_state($inner, undef);
      push @found, ($q eq "a" ? chr(39) : $q) if defined $q;
      push @found, q{};
      $i = $end;
    }
    return @found;
  }

  sub reduce {
  my (@out, @pending, @substituted);
  my ($header_quote, $header_group_depth, $group_source, @compound_frames) = (undef, 0, q{});
  my @expansions;
  my $in_bq_state = 0;
  # Set when some here-doc body has no non-blank line (issue #1568): `cat > f <<EOF` + `EOF`
  # empties f, so the reader-overwrite rule below must not exempt here-docs in this call.
  my $empty_body = 0;
  for (my $line_no = 0; $line_no < @lines; $line_no++) {
    my $line = $lines[$line_no];
    if (@pending) {
      my $body = $pending[0];
      my $probe = $line;
      $probe =~ s/^\t+// if $body->{indent};
      if ($probe eq $body->{delim}) {
        $empty_body = 1 unless $body->{text};
        push @substituted, body_substitutions($body->{source}) if defined $body->{source};
        # A kept body is a script of its own: a quote it leaves open must not swallow the lines of
        # the call after it (rc.12 red team, F16: `bash <<W` + `echo \x27a` + `W` + a command).
        push @out, ($body->{quote} eq "a" ? chr(39) : $body->{quote}) if $body->{keep} && defined $body->{quote};
        shift @pending; push @out, q{}; next;
      }
      $body->{text} = 1 if $line =~ /\S/;
      # An interpreter drops a lone backslash ending its script line (`bash <<\x27EOF\x27`, rc.8 F6).
      (my $kept = $line) =~ s/(?<!\\)((?:\\\\)*)\\$/$1/;
      if ($body->{keep}) {
        push @out, $kept;
        ($body->{quote}) = scan_quote_state($kept, $body->{quote});
      } elsif (!$body->{quoted} && ($line =~ /\$\(|`/ || defined $body->{source})) {
        $body->{source} = (defined $body->{source} ? $body->{source} . "\n" : q{}) . $line;
      }
      next;
    }
    # Сегменты накапливаются списком и склеиваются один раз; состояние
    # кавычек переносится между сегментами явно ($seg_quote), поэтому каждый
    # сегмент сканируется один раз — линейное время (issue #1148).
    my @segments;
    my $joined = $line;
    my $seg_quote = $header_quote;
    while ($line_no + 1 < @lines) {
      my ($slashes) = $joined =~ /(\\+)$/;
      last unless defined $slashes && length($slashes) % 2;
      ($seg_quote, my $comment) = scan_quote_state($joined, $seg_quote);
      last if $comment || (defined $seg_quote && $seg_quote ne q{"});
      push @segments, substr($joined, 0, -1);
      $joined = $lines[++$line_no];
    }
    $line = @segments ? join(q{}, @segments, $joined) : $joined;
    push @out, $line;
    my ($specs, $after_quote, $after_depth) = line_heredocs($line, $header_quote, $header_group_depth, $group_source, \@compound_frames, \@expansions, \$in_bq_state);
    push @pending, @$specs;
    $header_quote = $after_quote;
    $group_source = $after_depth ? $group_source . $line . "\n" : q{};
    $header_group_depth = $after_depth;
  }
  return (scalar @pending, $empty_body, [@out, @substituted]);
  }
  # One reading only: the released guards in destructive-guard.d/ read the text their own way, and
  # the strictest verdict wins (rc.10 red team, F8: two readings joined into one text let the open
  # quote of one swallow the other).
  my ($left, $empty_body, $out) = reduce();
  # An unterminated body means this was not a heredoc at all (an arithmetic
  # shift, a quoted "<<" in prose): stripping there would hide real commands,
  # so the whole reduction is discarded rather than trusted.
  if ($left) { print "UNTERMINATED"; exit 0; }
  my @out = @$out;
  $empty_body ||= $shift_in_expansion;
  print "OK", ($empty_body ? "E" : "-"), join("\n", @out);
')
# HEREDOC_EMPTY=E: a here-doc body is empty or could not be delimited; either way the
# here-doc exemption of the reader-overwrite rule (issue #1568) does not apply.
if [ "$CMD_EXEC" = "UNTERMINATED" ]; then
  CMD_EXEC="$CMD"
  HEREDOC_EMPTY=E
else
  HEREDOC_EMPTY="${CMD_EXEC:2:1}"
  CMD_EXEC="${CMD_EXEC:3}"
fi

# #362: a top-level `cd` persists between Bash calls in Claude Code. Strip
# quoted spans before detecting command segments; `(cd ... && ...)` remains
# allowed because the opening parenthesis is not a top-level separator.
CD_RC=0
printf '%s' "$CMD_EXEC" | perl -e '
  my $s = do { local $/; <STDIN> };
  $s =~ s/'"'"'[^'"'"']*'"'"'/ Q /g;
  $s =~ s/"(?:\\.|[^"\\])*"/ Q /g;
  exit($s =~ /(?:^\s*|[;&|\n]\s*)cd\s+/ ? 0 : 1);
' || CD_RC=$?
case "$CD_RC" in
  0) block "верхнеуровневый cd запрещён: используй git -C <path>, абсолютный путь или (cd <path> && ...)." ;;
  1) ;;
  *) fail_check "perl, проверка cd, код $CD_RC" ;;
esac

if [ -n "$CWD" ]; then
  CWD_PHYSICAL=$(cd "$CWD" 2>/dev/null && pwd -P || printf '%s' "$CWD")
  if [ "$CWD_PHYSICAL" != "$WORKSPACE_ROOT" ] && \
     matches "$CMD_EXEC" -E "(^|[[:space:]\"'])(\\.claude/|scripts/|memory/)"; then
    block "root-relative path вызван из cwd=$CWD_PHYSICAL; используй абсолютный путь от $WORKSPACE_ROOT."
  fi
fi

# One shell splitter, three readers (WP-545, 06.09). This file used to carry
# two near-identical copies of the same perl segment scanner and a third
# whole-command grep pass; each copy learned about `>&` redirects, newlines
# and command positions separately, or not at all. MODE=match answers "which
# invocations of <name> does this call actually run", MODE=count answers "how
# many commands are in this call, and how many are <pattern>".
SEGMENTER_PL='
  sub words {
    my ($text) = @_;
    my (@out, $word, $quote) = ();
    my $started = 0;
    for (my $i = 0; $i < length($text); $i++) {
      my $char = substr($text, $i, 1);
      $started = 1 if defined $quote || $char !~ /\s/;
      if (defined $quote) {
        if ($char eq "\\" && $quote eq "ansi" && $i + 1 < length($text)) {
          # Decode what bash decodes inside dollar-single-quote: the flag -rf can be written -r\x66.
          my $esc = substr($text, $i + 1, 1);
          my $tail = substr($text, $i + 1);
          my %simple = (a => "\a", b => "\b", e => chr(27), E => chr(27), f => "\f", n => "\n", r => "\r", t => "\t", v => chr(11));
          if ($esc eq "x" && $tail =~ /^x([0-9A-Fa-f]{1,2})/) {
            $word .= chr(hex $1);
            $i += length($1) + 1;
          } elsif ($tail =~ /^([0-7]{1,3})/) {
            $word .= chr(oct($1) & 255);
            $i += length($1);
          } elsif (($esc eq "u" && $tail =~ /^u([0-9A-Fa-f]{1,4})/) || ($esc eq "U" && $tail =~ /^U([0-9A-Fa-f]{1,8})/)) {
            $word .= chr(hex $1);
            $i += length($1) + 1;
          } elsif (exists $simple{$esc}) {
            $word .= $simple{$esc};
            $i++;
          } elsif ($esc eq "c" && $i + 2 < length($text)) {
            $word .= chr(ord(substr($text, $i + 2, 1)) & 31);
            $i += 2;
          } elsif ($esc eq chr(92) || $esc eq chr(39) || $esc eq q{"} || $esc eq q{?}) {
            $word .= $esc;
            $i++;
          } else {
            $word .= $char;               # an unknown escape keeps its backslash
          }
        } elsif ($char eq "\\" && $quote eq q{"} && $i + 1 < length($text) && substr($text, $i + 1, 1) =~ /[\$`"\\\n]/) {
          # In double quotes a backslash escapes only $ ` " \ and a newline; in "C:\Git\usr" it stays.
          $word .= substr($text, ++$i, 1);
        } elsif ($char eq ($quote eq "ansi" ? chr(39) : $quote)) {
          undef $quote;
        } else {
          $word .= $char;
        }
      } elsif ($char eq q{$} && $i + 1 < length($text) && substr($text, $i + 1, 1) eq chr(39)) {
        # ANSI-C quoting (dollar + single quote): a backslash escapes the next char.
        $quote = "ansi";
        $i++;
      } elsif ($char eq q{$} && $i + 1 < length($text) && substr($text, $i + 1, 1) eq q{"}) {
        # dollar-double-quote (locale translation) is an ordinary double-quoted string: drop the dollar.
        next;
      } elsif ($char eq q{"} || $char eq chr(39)) {
        $quote = $char;
      } elsif ($char eq "\\" && $i + 1 < length($text)) {
        $word .= substr($text, ++$i, 1);
      } elsif ($char =~ /\s/) {
        push @out, $word // q{} if $started;
        $word = q{};
        $started = 0;
      } else {
        $word .= $char;
      }
    }
    push @out, $word // q{} if $started;
    return @out;
  }

  sub expand_literals {
    my ($text, $values) = @_;
    my ($out, $quote) = (q{}, undef);
    for (my $i = 0; $i < length($text); $i++) {
      my $char = substr($text, $i, 1);
      if (!defined $quote && $char eq q{$} && substr($text, $i + 1, 1) eq chr(39)) {
        $out .= $char . chr(39);
        $quote = "ansi";
        $i++;
        next;
      }
      if ($char eq chr(92) && (!defined $quote || $quote ne chr(39)) && $i + 1 < length($text)) {
        $out .= $char . substr($text, ++$i, 1);
        next;
      }
      if ($char eq chr(39) && (!defined $quote || $quote eq chr(39) || $quote eq "ansi")) {
        $quote = defined $quote ? undef : $char;
      } elsif ($char eq q{"} && (!defined $quote || $quote eq q{"})) {
        $quote = defined $quote ? undef : $char;
      } elsif ($char eq q{$} && (!defined $quote || ($quote ne chr(39) && $quote ne "ansi"))) {
        pos($text) = $i;
        if ($text =~ /\G\$(?:\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*))/gc) {
          my $name = defined $1 ? $1 : $2;
          my $end = pos($text);
          if (exists $values->{$name}) {
            $out .= $values->{$name};
            $i = $end - 1;
            next;
          }
        }
      }
      $out .= $char;
    }
    return $out;
  }

  sub lex_segments {
    my ($text) = @_;
    my (@out, $segment, $quote) = ((), q{}, undef);
    my $n = length($text);
    my $escaped_at = -1;
    for (my $i = 0; $i < $n; $i++) {
      my $char = substr($text, $i, 1);
      my $next = $i + 1 < $n ? substr($text, $i + 1, 1) : q{};
      if (defined $quote) {
        $segment .= $char;
        if ($char eq "\\" && ($quote eq q{"} || $quote eq "ansi") && $i + 1 < $n) {
          $segment .= substr($text, ++$i, 1);
        } elsif ($char eq ($quote eq "ansi" ? chr(39) : $quote)) {
          undef $quote;
        }
      } elsif ($char eq q{$} && $next eq chr(39)) {
        $quote = "ansi";
        $segment .= $char . $next;
        $i++;
      } elsif ($char eq "\\" && $next eq "\n") {
        # A backslash before a newline joins the lines and both vanish: r-backslash-newline-m is rm.
        $i++;
      } elsif ($char eq "\\" && $i + 1 < $n) {
        # An escaped character is literal, as in bash: an escaped quote opens no quote and an
        # escaped separator separates nothing. Splitting at one ("conservative" until rc.7) hid
        # the rest of the command from the rule for its name: `find … -exec cat {} \; -delete`
        # (rc.6 red team, F1), `find \( -name v \) -delete` (rc.7 Linux check), `git add a\;b -A`.
        # A string that a shell re-reads (`eval echo a\; rm -rf x`) is re-split by the eval branch
        # of inspected_segments from its unescaped words.
        $segment .= $char . $next;
        $escaped_at = length $segment;
        $i++;
      } elsif ($char eq q{"} || $char eq chr(39)) {
        $quote = $char;
        $segment .= $char;
      } elsif ($char eq q{#} && $escaped_at != length($segment) && ($segment =~ /[ \t]$/
               || ($segment eq q{} && ($i == 0 || substr($text, $i - 1, 1) ne chr(123))))) {
        # A comment runs to the end of the line; an apostrophe in it must not open a quote
        # that swallows the next lines (and a command hidden behind them). `{#` starts no
        # comment: `${#x} ; rm -rf x` runs the rm (rc.8 red team, F6).
        my $end = index($text, "\n", $i);
        $i = ($end < 0 ? $n : $end) - 1;
      } elsif ($char eq q{$} && $next eq chr(123)) {
        pos($text) = $i;
        if ($text =~ /\G\$\{[A-Za-z_][A-Za-z0-9_]*\}/gc) {
          my $end = pos($text);
          $segment .= substr($text, $i, $end - $i);
          $i = $end - 1;
        } else {
          $segment .= $char;
        }
      } elsif ($char eq chr(123) && $next eq chr(125)) {
        # `{}` — the placeholder of `find -exec` / `xargs -I {}`, not a brace group.
        $segment .= $char . $next;
        $i++;
      } elsif ($char eq q{&} && length($segment) && substr($segment, -1, 1) eq q{>}) {
        # `>&` fd-dup (`2>&1`, `>&2`) — part of the CURRENT command redirect,
        # not a separator (WP-544, 04.09: without this, a lone command ending
        # in `2>&1` was mis-split into two).
        $segment .= $char;
      } elsif ($char eq q{&} && $next eq q{>}) {
        $segment .= $char;
      } elsif ($char eq q{|} && length($segment) && substr($segment, -1, 1) eq q{>}) {
        $segment .= $char;                       # `>|` noclobber redirect
      } elsif ($char =~ /[;&|(){}\n]/ || $char eq q{`}) {
        # A newline ends a command exactly like `;` does. Without it, every
        # later line of a multi-line call was glued onto the first command
        # of the call — how a `source` dot two lines below a `git add <path>`
        # was read as `git add .` (WP-545).
        my $operator = $char;
        if (($char eq q{|} || $char eq q{&}) && $next eq $char) {
          $operator .= $next;
          $i++;
        }
        push @out, [$segment, $operator];
        $segment = q{};
        $escaped_at = -1;
      } else {
        $segment .= $char;
      }
    }
    push @out, [$segment, q{}];
    my (%values, $previous, $conditional);
    for my $item (@out) {
      $item->[0] = expand_literals($item->[0], \%values) if %values;
      my @tokens = words($item->[0]);
      $conditional = 1 if @tokens && $tokens[0] =~ /^(?:if|for|while|until|case|select)$/;
      # A pipeline/background/subshell/function may execute assignments in a
      # different process or later. Never turn that into a known safe command.
      $conditional = 1 if $item->[1] =~ /[(){}&|]/;
      if (@tokens && !grep { !/^[A-Za-z_][A-Za-z0-9_]*=/ } @tokens) {
        for my $token (@tokens) {
          my ($name, $value) = split(/=/, $token, 2);
          # Only literal words, without substitutions or shell metacharacters.
          unless ($value =~ m{^[A-Za-z0-9_./-]+$}) {
            # Computed values remain outside literal-name resolution. Do not
            # turn ordinary provider/path variables into new blanket blocks.
            if ($conditional && exists $values{$name}) { $values{$name} = "IWE_UNCERTAIN_LITERAL"; }
            else { delete $values{$name}; }
            next;
          }
          if ($conditional || ($previous // q{}) =~ /^(?:&&|\|\|)$/) {
            $value = "IWE_UNCERTAIN_LITERAL" if !exists $values{$name} || $values{$name} ne $value;
          }
          $values{$name} = $value;
        }
      } elsif (@tokens && $tokens[0] eq "unset") {
        unless (grep { /^-/ && !/^(?:-v|--)$/ } @tokens[1 .. $#tokens]) {
          for my $name (grep { /^[A-Za-z_][A-Za-z0-9_]*$/ } @tokens[1 .. $#tokens]) {
            if ($conditional && exists $values{$name}) { $values{$name} = "IWE_UNCERTAIN_LITERAL"; }
            else { delete $values{$name}; }
          }
        }
      }
      $previous = $item->[1];
    }
    return @out;
  }

  sub segments { return map { $_->[0] } lex_segments($_[0]); }

  # Basename of a command word: /bin/rm, /usr/bin/rm, C:\Git\usr\bin\rm.exe all name `rm`.
  # macOS and Windows can resolve /BIN/RM or GIT to the same executable; normalise
  # every command name, including data commands such as ECHO, before classification.
  sub command_base {
    my ($word) = @_;
    $word =~ s/[<>].*$//;                # rm>/dev/null names rm
    $word =~ s{^.*[/\\]}{};
    $word =~ s/\.exe$//i;
    return lc($word);
  }

  sub git_clean_would_delete {
    my @options = @_;
    # clean.requireForce=false makes even bare `git clean` destructive. Only an
    # effective dry-run proves that the invocation cannot remove files.
    my $dry_run = 0;
    for (my $i = 0; $i < @options; $i++) {
      my $token = $options[$i];
      last if $token eq "--";
      my ($long, $value) = split(/=/, $token, 2);
      if (length($long) >= 3 && index("--exclude", $long) == 0) {
        $i++ unless defined $value;
        next;
      }
      if (length($long) >= 4 && index("--dry-run", $long) == 0) { $dry_run = 1; next; }
      if (length($long) >= 5 && index("--no-dry-run", $long) == 0) { $dry_run = 0; next; }
      next unless $token =~ /^-[A-Za-z]/;
      my $flags = substr($token, 1);
      for (my $j = 0; $j < length($flags); $j++) {
        my $flag = substr($flags, $j, 1);
        # -e, also at the end of -fde, consumes the next token. In -fen the
        # attached n is its pattern, not a dry-run flag.
        if ($flag eq "e") { $i++ if $j == length($flags) - 1; last; }
        $dry_run = 1 if $flag eq "n";
      }
    }
    return !$dry_run;
  }

  sub rm_has_recursive_force {
    my @args = @_;
    my ($recursive, $force) = (0, 0);
    for my $token (@args) {
      last if $token eq "--";
      $token =~ s/\d*[<>].*$// if $token =~ /^-/;
      if ($token =~ /^-([A-Za-z]+)$/) {
        my $flags = $1;
        $recursive = 1 if $flags =~ /[rR]/;
        $force = 1 if $flags =~ /f/;
      } elsif ($token =~ /^(--[A-Za-z]+)$/) {
        my $option = lc($1);
        $recursive = 1 if length($option) >= 3 && index("--recursive", $option) == 0;
        $force = 1 if length($option) >= 3 && index("--force", $option) == 0;
      }
    }
    return $recursive && $force;
  }

  sub is_redirection {
    my ($word, $alone) = @_;
    return $alone ? ($word =~ /^(?:\d*|&)(?:>>?|<<?|>&|<&|>\|)$/) : ($word =~ /^(?:\d*|&)(?:>>?|<<?|>&|<&|>\|)./);
  }

  sub command_indices {
    # Token positions where a command NAME is expected — the executable of the
    # segment, plus the standard "run this command" carriers. Anything else (a
    # word inside a quoted argument, prose in an echo) is an argument, never a
    # command, and must not arm a check.
    #
    # Wrappers are skipped WITH their own options: cold review 06.09 found
    # `timeout 5 rm -rf …`, `nice rm -rf …`, `sudo -u nobody rm -rf …`,
    # `env -i rm -rf …` and `xargs -n 1 rm -rf …` all passing, because the
    # first option (or a bare duration) took the command position and the real
    # command behind it was never looked at. The list is deliberately generous:
    # a wrapper skipped in error only means one more position is examined.
    my %option_with_argument = (
      sudo    => qr/^(?:-u|-g|-h|-p|-C|-r|-t|--user|--group|--host|--prompt|--close-from|--role|--type)$/,
      doas    => qr/^(?:-u|-C)$/,
      env     => qr/^(?:-u|--unset|-C|--chdir)$/,
      timeout => qr/^(?:-s|-k|--signal|--kill-after)$/,
      nice    => qr/^(?:-n|--adjustment)$/,
      ionice  => qr/^(?:-c|-n|-p|-P|-u)$/,
      stdbuf  => qr/^(?:-i|-o|-e|--input|--output|--error)$/,
      time    => qr/^(?:-o|-f|--output|--format)$/,
      xargs   => qr/^(?:-n|-P|-I|-L|-s|-E|-d|-a|--max-args|--max-procs|--max-chars|--delimiter|--arg-file)$/,
    );
    my %keyword = map { $_ => 1 } qw(! then do else elif if while until);
    my (@tokens) = @_;
    my @indices;
    my $i = 0;
    while ($i < @tokens) {
      if ($tokens[$i] =~ /^[A-Za-z_][A-Za-z0-9_]*=/ || $keyword{$tokens[$i]}) { $i++; next; }
      # A redirection in front of the command (`> log cmd`, `2>&1 cmd`) is not the command.
      if (is_redirection($tokens[$i], 1)) { $i += 2; next; }
      if (is_redirection($tokens[$i], 0)) { $i++; next; }
      my $name = command_base($tokens[$i]);
      last unless $name =~ /^(?:command|builtin|exec|env|nohup|time|sudo|doas|timeout|nice|ionice|stdbuf|setsid|xargs)$/;
      my $pattern = $option_with_argument{$name};
      $i++;
      # `timeout 5 cmd`: the duration is not an option and not the command.
      $i++ if $name eq "timeout" && $i < @tokens && $tokens[$i] =~ /^[0-9]+(?:\.[0-9]+)?[smhd]?$/;
      while ($i < @tokens && $tokens[$i] =~ /^-/) {
        my $option = $tokens[$i];
        $i++;
        $i++ if defined $pattern && $option =~ $pattern && $i < @tokens;
      }
    }
    return () unless $i < @tokens;
    push @indices, $i;
    if (command_base($tokens[$i]) eq "find") {
      for (my $j = $i + 1; $j < $#tokens; $j++) {
        push @indices, $j + 1 if $tokens[$j] =~ /^-(?:exec|execdir)$/;
      }
    }
    return @indices;
  }

  sub carried_indices {
    # Positions of the commands that find or xargs run once per found item: the command
    # after -exec/-execdir/-ok/-okdir of find, or the command behind xargs, each past
    # wrappers (`find ~ -exec env rm {} +`, `xargs -0 nice rm`, `busybox rm`). Such a
    # command needs no -r to delete a whole tree: the walk supplies every file (WP-529 Ф270,
    # RT2-1 of the v0.42.0-rc.2 red team).
    my @tokens = @_;
    my ($first) = command_indices(@tokens);
    return () unless defined $first;
    my @carried;
    push @carried, $first if grep { command_base($tokens[$_]) eq "xargs" } 0 .. $first - 1;
    push @carried, find_carried_indices(@tokens);
    return map { command_base($tokens[$_]) eq "busybox" && $_ < $#tokens ? $_ + 1 : $_ } @carried;
  }

  sub find_carried_indices {
    # Positions of the commands find runs per item (-exec/-execdir/-ok/-okdir), past wrappers.
    my @tokens = @_;
    my ($first) = command_indices(@tokens);
    return () unless defined $first && command_base($tokens[$first]) eq "find";
    my @carried;
    for (my $j = $first + 1; $j < $#tokens; $j++) {
      next unless $tokens[$j] =~ /^-(?:exec|execdir|ok|okdir)$/;
      my ($inner) = command_indices(@tokens[$j + 1 .. $#tokens]);
      push @carried, $j + 1 + $inner if defined $inner;
    }
    return map { command_base($tokens[$_]) eq "busybox" && $_ < $#tokens ? $_ + 1 : $_ } @carried;
  }

  sub shell_reads_stdin {
    my @args = @_;
    my $stdin_script = 0;
    for (my $i = 0; $i < @args; $i++) {
      next if is_redirection($args[$i], 0);
      if (is_redirection($args[$i], 1)) { $i++; next; }
      if ($args[$i] =~ /^(?:[-+]o|[-+]O|--rcfile|--init-file)$/) { $i++; next; }
      if ($args[$i] =~ /^([-+])([A-Za-z]+)$/) {
        my ($sign, $flags) = ($1, $2);
        for (my $j = 0; $j < length($flags); $j++) {
          my $flag = substr($flags, $j, 1);
          return 0 if $flag eq "c" && $sign eq "-";
          $stdin_script = $sign eq "-" if $flag eq "s";
          if ($flag eq "o" || $flag eq "O") {
            $i++ if $j == length($flags) - 1;
            last;
          }
        }
        next;
      }
      return 1 if $args[$i] eq "--" && $stdin_script;
      if ($args[$i] eq "--") { return $i == $#args; }
      next if $args[$i] =~ /^-/;
      return $stdin_script;            # Filename, or positional arguments with -s.
    }
    return 1;
  }

  sub literal_output {
    my ($base, @args) = @_;
    die "nonliteral shell input\n" if grep { /[\$`]/ } @args;
    my %escapes = (n => "\n", t => "\t", r => "\r", chr(92) => chr(92));
    if ($base eq "echo") {
      shift @args while @args && $args[0] =~ /^(?:-[neE]+|--)$/;
      my $output = join(" ", @args);
      die "unsupported echo escape in shell input\n" if $output =~ /\\/;
      return $output;
    }
    shift @args if @args && $args[0] eq "--";
    my $format = shift @args // q{};
    my $probe = $format;
    $probe =~ s/%%|%s//g;
    die "unsupported printf format in shell input\n" if $probe =~ /%/ || $format =~ /\\(?![ntr\\])/;
    $format =~ s/\\([ntr\\])/$escapes{$1}/ge;
    my $slots = 0;
    while ($format =~ /%%|(%s)/g) { $slots++ if defined $1; }
    return sprintf($format) unless $slots;
    my $output = q{};
    do {
      my @group = splice(@args, 0, $slots);
      push @group, q{} while @group < $slots;
      $output .= sprintf($format, @group);
      die "literal shell input exceeds 1 MiB\n" if length($output) > 1048576;
    } while (@args);
    return $output;
  }

  sub piped_scripts {
    my @lexed = @_;
    my @scripts;
    for (my $i = 0; $i + 1 < @lexed; $i++) {
      next unless $lexed[$i][1] eq q{|};
      my @producer = words($lexed[$i][0]);
      my @consumer = words($lexed[$i + 1][0]);
      my ($source) = command_indices(@producer);
      my ($sink) = command_indices(@consumer);
      next unless defined $source && defined $sink;
      my $base = command_base($producer[$source]);
      next unless $base =~ /^(?:echo|printf)$/;
      next unless command_base($consumer[$sink]) =~ /^(?:ba|z|k|da|a)?sh$/;
      next unless shell_reads_stdin(@consumer[$sink + 1 .. $#consumer]);
      push @scripts, literal_output($base, @producer[$source + 1 .. $#producer]);
    }
    return @scripts;
  }

  # A literal here-string read by a shell as its script: `bash <<< "git push --force"` (rc.8, F6).
  # A word with `$` or a backquote is not known here and is left as before.
  sub herestring_scripts {
    my @scripts;
    for my $item (@_) {
      next if index($item->[0], "<<<") < 0;
      my @tokens = words($item->[0]);
      my ($sink) = command_indices(@tokens);
      next unless defined $sink && command_base($tokens[$sink]) =~ /^(?:ba|z|k|da|a)?sh$/;
      my (@args, $script);
      for (my $k = $sink + 1; $k < @tokens; $k++) {
        if ($tokens[$k] =~ /^0?<<<(.*)$/s) { $script = length $1 ? $1 : $tokens[++$k]; next; }
        push @args, $tokens[$k];
      }
      next unless defined $script && $script !~ /[\$`]/ && shell_reads_stdin(@args);
      push @scripts, $script;
    }
    return @scripts;
  }

  sub inspected_segments {
    my ($text, $depth) = @_;
    $depth //= 0;
    my @lexed = lex_segments($text);
    my @out = map { $_->[0] } @lexed;
    if ($depth < 3) {
      push @out, inspected_segments($_, $depth + 1) for piped_scripts(@lexed), herestring_scripts(@lexed);
    }
    return @out;
  }

  my $cmd_scan = do { local $/; <STDIN> };
  if ($ENV{"MODE"} eq "count") {
    my @found = grep { /\S/ } segments($cmd_scan);
    # A hit is the pattern standing where a COMMAND name stands: the segment
    # executable, a command carried by find/xargs, or the script argument of a
    # shell interpreter (`bash /path/wrapper.sh`). The same name inside an
    # argument of another program (`find -name wrapper.sh`, `sed -n 1,60p
    # /path/wrapper.sh`) is data about the file, not a run of it.
    my $pattern = $ENV{"PATTERN"};
    my $hits = 0;
    for my $segment (@found) {
      my @tokens = words($segment);
      next unless @tokens;
      my $hit = 0;
      for my $index (command_indices(@tokens)) {
        next unless $index <= $#tokens;
        $hit = 1 if $tokens[$index] =~ /$pattern/;
        next unless $tokens[$index] =~ /^(?:.*\/)?(?:ba|z|k|da)?sh$/;
        for (my $j = $index + 1; $j <= $#tokens; $j++) {
          next if $tokens[$j] =~ /^-/;
          $hit = 1 if $tokens[$j] =~ /$pattern/;
          last;
        }
      }
      $hits += 1 if $hit;
    }
    print scalar(@found), " ", $hits, "\n";
    exit 0;
  }
  my $name = $ENV{"NAME"};
  # DG_WRITER_NAMES: several command names in one pass, each printed under its own name and with
  # its words joined by \x1f, so a quoted word with blanks stays one word (WP-484 F350).
  my $names = length($ENV{"DG_WRITER_NAMES"} // q{}) ? qr/^(?:$ENV{"DG_WRITER_NAMES"})$/ : undef;
  my $sep = $names ? "\x1f" : " ";
  my $subcmd = $ENV{"SUBCMD"};
  my %data = map { $_ => 1 } qw(echo printf : true false test [ which type man help grep egrep fgrep rg cat ls head tail wc sort uniq cut);
  my %global_option_with_argument = map { $_ => 1 } qw(-C -c --git-dir --work-tree --namespace --super-prefix --config-env);
  # A string handed to a shell (`bash -c "..."`, `eval "..."`) is commands too; it goes back
  # into the queue, a few levels deep.
  my @queue = map { [$_, 0] } grep { /\S/ } inspected_segments($cmd_scan);
  my $carried = $ENV{"CARRIED"} // q{};
  my $find_allowed = $ENV{"FIND_ALLOWED"} // q{};
  while (my $item = shift @queue) {
    my ($segment, $depth) = @$item;
    my @tokens = words($segment);
    next unless @tokens;
    if (length $carried) {
      # CARRIED=<regex>: print the segment when find/xargs carries a command matching it.
      # The rest of the loop still runs, so shell strings inside are unpacked and checked too.
      print join(" ", @tokens), "\n" if grep { command_base($tokens[$_]) =~ /$carried/ } carried_indices(@tokens);
    }
    if (length $find_allowed) {
      # FIND_ALLOWED=<regex>: print the segment when find runs a command NOT matching it.
      print join(" ", @tokens), "\n" if grep { command_base($tokens[$_]) !~ /$find_allowed/ } find_carried_indices(@tokens);
    }
    for my $index (command_indices(@tokens)) {
      next unless $index <= $#tokens;
      my $base = command_base($tokens[$index]);
      die "ambiguous literal command\n" if $base eq "iwe_uncertain_literal";
      if ($depth < 3 && $tokens[$index] =~ /\s/) {
        push @queue, map { [$_, $depth + 1] } grep { /\S/ } inspected_segments($tokens[$index]);
      }
      # Candidate command positions: the executable itself and, after a command that is not
      # known to only print its arguments, every later word (ssh host rm -rf x, docker exec c
      # sh -c "rm -rf x", strace git push --force). A data command (echo, grep, cat ...) ends
      # the search, and so does git: its later words are its arguments (git grep -e rm -e -rf).
      # A parse mistake here errs toward a block, never a pass.
      my @candidates = ($index);
      push @candidates, $index + 1 .. $#tokens unless $data{$base} || $base eq "git";
      for my $cand (@candidates) {
      my $cbase = command_base($tokens[$cand]);
      if ($depth < 3) {
        if ($cbase =~ /^(?:ba|z|k|da|a)?sh$/) {
          for (my $j = $cand + 1; $j <= $#tokens; $j++) {
            if ($tokens[$j] =~ /^-[A-Za-z]*c[A-Za-z]*$/ && $j < $#tokens) {
              my $script = $j + 1;
              $script++ if $tokens[$script] eq "--" && $script < $#tokens;
              push @queue, map { [$_, $depth + 1] } grep { /\S/ } inspected_segments($tokens[$script]);
              last;
            }
            if ($tokens[$j] =~ /^-[oO]$/ && $j < $#tokens) { $j++; next; }
            last unless $tokens[$j] =~ /^-/;
          }
        } elsif ($cand == $index && $cbase =~ /^(?:ssh|su)$/) {
          # ssh host "rm -rf /x": a word with blanks after ssh/su is a command line for the far side.
          for (my $j = $cand + 1; $j <= $#tokens; $j++) {
            push @queue, map { [$_, $depth + 1] } grep { /\S/ } inspected_segments($tokens[$j]) if $tokens[$j] =~ /\s/;
          }
        } elsif ($cbase eq "eval" && $cand < $#tokens) {
          push @queue, map { [$_, $depth + 1] } grep { /\S/ } inspected_segments(join(" ", @tokens[$cand + 1 .. $#tokens]));
        }
      }
      next unless $cbase eq $name || ($names && $cbase =~ $names);
      my $start = $cand;
      if (length $subcmd) {
        # Global git options (--no-pager, -C dir, -Cdir, -c k=v, a redirection) sit between
        # git and the subcommand.
        my $i = $start + 1;
        while ($i < @tokens) {
          if (is_redirection($tokens[$i], 1)) { $i += 2; }
          elsif (is_redirection($tokens[$i], 0)) { $i++; }
          elsif ($tokens[$i] =~ /^-/) { $i += $global_option_with_argument{$tokens[$i]} ? 2 : 1; }
          else { last; }
        }
        next unless $i < @tokens && $tokens[$i] eq $subcmd;
        # Keep only dangerous clean calls. The original token boundaries are
        # still available here, before printing merges quoted arguments.
        next if $name eq "git" && $subcmd eq "clean" && !git_clean_would_delete(@tokens[$i + 1 .. $#tokens]);
        next if $name eq "git" && $subcmd eq "rm" && !rm_has_recursive_force(@tokens[$i + 1 .. $#tokens]);
      }
      next if $name eq "rm" && !rm_has_recursive_force(@tokens[$cand + 1 .. $#tokens]);
      # Print and keep scanning — one call can chain several invocations of
      # the same command (`git push origin main && git push origin +:refs/x`),
      # and every check below reads all of them, one per line. The command word is printed
      # as its basename, so `/usr/bin/git reset` reads like `git reset` downstream. A second
      # line without redirections is printed when they change the text (`git add -A>/dev/null`
      # reads as `-A`); the raw line stays, because a quoted ">" looks like a redirection.
      my @raw = @tokens[$start .. $#tokens];
      $raw[0] = $cbase;
      print join($sep, @raw), "\n";
      my @clean = ($cbase);
      for (my $k = 1; $k < @raw; $k++) {
        if (is_redirection($raw[$k], 1)) { $k++; next; }
        next if is_redirection($raw[$k], 0);
        my $word = $raw[$k];
        $word =~ s/\d*[<>].*$// if $word =~ /^-/;
        push @clean, $word;
      }
      print join($sep, @clean), "\n" if join(" ", @clean) ne join(" ", @raw);
      }
    }
  }
'

shell_invocations() {
  # shell_invocations <command-name> [<git-style subcommand>]
  # One line per invocation actually run by this call, tokens normalised.
  # $CMD_EXEC goes over stdin, not as CMD_SCAN in the environment — an
  # execve-sized command text in the env hits the same ARG_MAX crash as the
  # perl calls above (found by cold review, WP-544 Д22, 08.09).
  local name="$1" subcmd="${2:-}"
  printf '%s' "$CMD_EXEC" | MODE=match NAME="$name" SUBCMD="$subcmd" perl -e "$SEGMENTER_PL"
}

shell_segment_stats() {
  # shell_segment_stats <perl-regex> -> "<total segments> <segments matching>"
  printf '%s' "$CMD_EXEC" | MODE=count PATTERN="$1" perl -e "$SEGMENTER_PL"
}

git_segment() {
  # Invocations where `git <global-opts> <subcmd>` is the command being run.
  # A regex over the raw command saw `git reset` inside a quoted argument of
  # another program as an actual Git command.
  shell_invocations git "$1"
}

is_git_subcmd() {
  [ -n "$(git_segment "$1")" ]
}

# git push --force / -f (allow the safe --force-with-lease)
PUSH_SEGMENT=$(git_segment push)
if [ -n "$PUSH_SEGMENT" ]; then
  PUSH_FORCE_SCAN=$(echo "$PUSH_SEGMENT" | sed -E 's/--force-with-lease(=[^[:space:]]*)?//g')
  if matches "$PUSH_FORCE_SCAN" -E -- '(^|[[:space:]])(--force([[:space:]]|=|$)|-[a-zA-Z]*f[a-zA-Z]*([[:space:]]|$))'; then
    block "git push --force запрещён. Используй --force-with-lease или согласуй с владельцем (CLAUDE.md §2)."
  fi

  # git push --delete / -d and refspec deletion (:<ref>, or +:<ref> force-form)
  # — same irreversible class as --force (WP-544 Д28). `-d` really is git's
  # short form of --delete (verified: `git push --help` lists `[-f | --force]
  # [-d | --delete]`; short form for --dry-run is `-n`, unrelated letter).
  # `--del`/`--delet`/... also match: git's own prefix matching accepts any
  # unambiguous abbreviation of a long option, and confirmed live that
  # `--delet` executes as `--delete` (no other push option starts with "de").
  # Matched only inside $PUSH_SEGMENT, never the raw $CMD — a same-day live
  # incident in this session
  # (bug-2026-09-04-destructive-guard-rm-rf-false-positive-cross-command.md)
  # showed whole-command matching false-triggers on unrelated flags in other
  # commands of the same compound Bash call. Known residual: variable
  # obfuscation (REF=":main"; git push origin $REF) is not caught — the hook
  # only sees literal command text, the same limit already documented for the
  # neighbouring secret hooks (Д6.3).
  if matches "$PUSH_SEGMENT" -E -- '(^|[[:space:]])(--de[a-zA-Z]*([[:space:]]|=|$)|-[a-zA-Z]*d[a-zA-Z]*([[:space:]]|$))'; then
    block "git push --delete запрещён — удаление удалённой ветки/тега необратимо. Согласуй с владельцем (CLAUDE.md §2)."
  fi
  if matches "$PUSH_SEGMENT" -E -- '(^|[[:space:]])\+?:[^[:space:]]+'; then
    block "git push с refspec-удалением (:<ref> или +:<ref>) запрещён — удаление удалённой ветки/тега необратимо. Согласуй с владельцем (CLAUDE.md §2)."
  fi
  if matches "$PUSH_SEGMENT" -E -- '(^|[[:space:]])\+[^[:space:]]+'; then
    block "git push с принудительным refspec (+<ref>) запрещён. Используй --force-with-lease или согласуй с владельцем (CLAUDE.md §2)."
  fi

  # git push --mirror — same class again (found in peer review, WP-544 Phase 8,
  # 04.09): syncs the remote to exactly the local ref set, silently deleting
  # any remote branch/tag that doesn't exist locally. Not named in the
  # original Д28 report but closed alongside it — same failure mode, cheap
  # to cover while already here. `--mi`/`--mir`/... also match — confirmed
  # live that `--mir` executes as `--mirror` (no other push option starts
  # with "mi").
  if matches "$PUSH_SEGMENT" -E -- '(^|[[:space:]])--mi[a-zA-Z]*([[:space:]]|=|$)'; then
    block "git push --mirror запрещён — синхронизирует remote с локальными ссылками, удаляя отсутствующие локально ветки/теги. Согласуй с владельцем (CLAUDE.md §2)."
  fi
fi

# A hard reset is safe only when it cannot discard tracked work or local history:
# the tree must be clean and the target must contain the current HEAD. This still
# blocks resets that rewind a branch or erase uncommitted changes, while allowing
# a no-loss fast-forward reset used to repair a stale mirror.
reset_is_non_destructive() {
  local segment="$1" repo="${CWD:-$PWD}" target="" hard=false
  set -- $segment
  [ "${1:-}" = "git" ] || return 1
  shift
  while [ $# -gt 0 ]; do
    case "$1" in
      -C) repo="${2:-}"; shift 2 ;;
      --git-dir|--work-tree|-c) shift 2 ;;
      --git-dir=*|--work-tree=*|-c*) shift ;;
      *) break ;;
    esac
  done
  [ "${1:-}" = "reset" ] || return 1
  shift
  while [ $# -gt 0 ]; do
    case "$1" in
      --hard) hard=true ;;
      --) shift; [ $# -eq 1 ] || return 1; target="$1"; break ;;
      -*) ;;
      *) [ -z "$target" ] || return 1; target="$1" ;;
    esac
    shift
  done
  [ "$hard" = true ] && [ -n "$target" ] || return 1
  git -C "$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 1
  git -C "$repo" diff --quiet || return 1
  git -C "$repo" diff --cached --quiet || return 1
  git -C "$repo" merge-base --is-ancestor HEAD "$target" 2>/dev/null
}

# git reset --hard — one $RESET_SEGMENT line per chained `git reset` in the
# command (WP-544 Phase 8, 04.09: git_segment now returns every match, not just
# the first — a compound `git reset --hard a && git reset --hard b` used to
# hide the second call from this same check). reset_is_non_destructive()
# parses token positions for exactly one invocation, so each line is checked
# on its own, not concatenated.
RESET_SEGMENT=$(git_segment reset)
if [ -n "$RESET_SEGMENT" ]; then
  # With a cd anywhere in the call, reset_is_non_destructive would inspect the wrong
  # repository (the hook's cwd, not the one the reset runs in), so the exception is off.
  RESET_CD=$(shell_invocations cd)
  while IFS= read -r one_reset; do
    [ -n "$one_reset" ] || continue
    if matches "$one_reset" -E -- '(^|[[:space:]])--hard([[:space:]]|$)' && { [ -n "$RESET_CD" ] || ! reset_is_non_destructive "$one_reset"; }; then
      block "git reset --hard запрещён (теряет незакоммиченное). Используй git stash."
    fi
  done <<< "$RESET_SEGMENT"
fi

# git_segment clean returns only calls with delete flags and no effective
# dry-run. Its parser knows that `-e` consumes the next argument, unlike a
# regex over the flattened command text.
CLEAN_SEGMENT=$(git_segment clean)
if [ -n "$CLEAN_SEGMENT" ]; then
  block "git clean с удалением запрещён (удаляет неотслеживаемые файлы). Согласуй с владельцем."
fi

# git add -A/--all/-u/--update/bare-dot (I7, WP-458: AR.216 lived only in rule-engine.sh
# check_git_staged_only(), which was never dispatched on any live event —
# real protection fired only on commit (install-hooks.sh Check 8), already after
# staging. Here is the actual PreToolUse barrier, before foreign files reach the index.
# WP-544 Phase 1 Д5, 21.08: ported from the personal installation, where it had been since 17.07 — removes
# the hook version divergence between the personal installation and this template.)
ADD_SEGMENT=$(git_segment add)
if [ -n "$ADD_SEGMENT" ]; then
  if matches "$ADD_SEGMENT" -E -- '(^|[[:space:]])(-A|--all|-u|--update)([[:space:]]|$)'; then
    block "git add -A/--all/-u/--update запрещён — подхватывает файлы других агентов (CLAUDE.md §Git Staging). Стейдж конкретные пути: git add <path>."
  fi
  if matches "$ADD_SEGMENT" -E -- '(^|[[:space:]])\.([[:space:]]|$)'; then
    block "git add . запрещён — подхватывает файлы других агентов (CLAUDE.md §Git Staging). Стейдж конкретные пути: git add <path>."
  fi
fi

# git stash pop/apply returns the contents of someone else's stash wholesale, without sorting by
# file — a blind pop/apply silently loses already committed/deployed artifacts
# if the stash contains deletions (WP-547, 03.09: that is exactly how a file of a migration
# already applied to prod was lost — the agent saw "deleted: ..." in the file list of someone else's
# autostash mixed with legitimate work and restored everything at once). Non-pop/apply
# stash subcommands (show/list/drop/...) short-circuit to "safe" — the function
# only decides the fate of pop/apply. Under uncertainty (could not parse, could not
# inspect the contents) — also "unsafe", like reset_is_non_destructive.
stash_pop_apply_is_safe() {
  local segment="$1" repo="${CWD:-$PWD}" ref=""
  set -- $segment
  [ "${1:-}" = "git" ] || return 1
  shift
  while [ $# -gt 0 ]; do
    case "$1" in
      -C) repo="${2:-}"; shift 2 ;;
      --git-dir|--work-tree|-c) shift 2 ;;
      --git-dir=*|--work-tree=*|-c*) shift ;;
      *) break ;;
    esac
  done
  [ "${1:-}" = "stash" ] || return 0
  shift
  case "${1:-}" in
    pop|apply) shift ;;
    *) return 0 ;;
  esac
  while [ $# -gt 0 ]; do
    case "$1" in
      --index|--quiet|-q) shift ;;
      --) shift; [ $# -eq 1 ] || return 1; ref="$1"; break ;;
      -*) return 1 ;;
      *) [ -z "$ref" ] || return 1; ref="$1" ;;
    esac
    shift
  done
  [ -n "$ref" ] || ref="stash@{0}"
  git -C "$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 1
  local status
  status=$(git -C "$repo" stash show --name-status -- "$ref" 2>/dev/null) || return 1
  ! matches "$status" -E '^D[[:space:]]'
}

# Same one-line-per-invocation reasoning as the reset check above — each
# chained `git stash ...` gets its own token-position parse.
STASH_SEGMENT=$(git_segment stash)
if [ -n "$STASH_SEGMENT" ]; then
  while IFS= read -r one_stash; do
    [ -n "$one_stash" ] || continue
    if ! stash_pop_apply_is_safe "$one_stash"; then
      block "git stash pop/apply запрещён: заначка содержит удаления файлов (или их не удалось проверить). Слепой возврат может стереть уже закоммиченные/задеплоенные артефакты (прецедент WP-547, 03.09). Сначала 'git stash show --name-status <ref>' и разбери каждое удаление вручную; разовая необходимость — CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
    fi
  done <<< "$STASH_SEGMENT"
fi

# rm with both recursive (-r/-R/--recursive) and force (-f/--force), in any combination
# of flags (combined or separate), including /bin/rm, /usr/bin/rm, \rm, find -exec rm, xargs rm,
# sudo/env/time wrappers and strings for sh -c/eval, is recognized and blocked (issue #940).
# Code via the shell's stdin and substitutions inside quotes or an unquoted heredoc
# remain beyond the boundary of text analysis; see docs/DESTRUCTIVE-GUARD.md (#1002).
# Delete via .claude/bin/guarded-rm: at execution time, when the shell has already expanded
# variables and patterns, it computes the real path of each target and deletes only inside the roots
# from .claude/config/guarded-rm-roots.txt.
#
# The former exception "/tmp/, /scratchpad/ or .claude/worktrees/ anywhere in the call text"
# also exempted deletion outside temporary directories: `rm -rf /important; ls /tmp/` and
# `echo /tmp/ > /dev/null && rm -rf "$HOME/project/data"` passed. The exception cannot be narrowed by
# text: the deletion target depends on variables, cd, links and substitutions known
# only at execution time, so the check was moved from text to execution.
#
# Flags are checked against the original tokens: `--` in a target name is not
# a flag separator. Short clusters (-rf, -vrf) and GNU abbreviations
# --recursive/--force are recognized; --verbose/--preserve-root are not.

# git rm with -r and -f: -f loses uncommitted edits of the files being removed (`git rm -r --cached`
# without -f remains allowed).
GIT_RM_INVOCATIONS=$(git_segment rm)
if [ -n "$GIT_RM_INVOCATIONS" ]; then
  block "git rm с -r и -f запрещён — -f теряет незакоммиченные правки. Убери -f или согласуй с владельцем."
fi

RM_INVOCATIONS=$(shell_invocations rm)
if [ -n "$RM_INVOCATIONS" ]; then
  block "rm с -r и -f запрещён — удаление необратимо. Удаляй той же командой через $GUARDED_RM (те же ключи и цели): он при выполнении проверит настоящие пути и удалит только внутри временных каталогов из реестра $WORKSPACE_ROOT/.claude/config/guarded-rm-roots.txt. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
fi

# find that deletes what it walks: `-delete`, or `-exec`/`-execdir`/`-ok`/`-okdir` running rm,
# unlink or shred (any path, with or without -r/-f). It is the recursive deletion of the rm rule
# above without its flags: `find ~ -delete` and `find "$HOME" -exec rm -f {} +` passed
# (WP-529 Ф270, RT-2 of the v0.42.0-rc.1 red team). The walked tree is only known at run time,
# so a temporary root in the text does not exempt it, as with rm.
# rc.2 red team (RT2-1): a wrapper between -exec and rm (`-exec env rm`, `nice rm`, `busybox rm`)
# and `find … | xargs rm` passed; the carried command is now found past wrappers by the segmenter.
FIND_DELETE_INVOCATIONS=$(shell_invocations find | grep -E -- '(^| )-delete( |$)' || true)
CARRIED_DELETE_INVOCATIONS=$(printf '%s' "$CMD_EXEC" | MODE=match NAME=iwe-no-such-command CARRIED='^(?:rm|unlink|shred)$' perl -e "$SEGMENTER_PL")
if [ -n "$FIND_DELETE_INVOCATIONS$CARRIED_DELETE_INVOCATIONS" ]; then
  block "find или xargs с удалением (-delete, -exec rm/unlink/shred, xargs rm — в том числе через env, nice, busybox) запрещён — удаляет всё найденное в дереве, необратимо. Найди файлы без удаления, проверь список и удаляй через $GUARDED_RM конкретные цели. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
fi

# find is pre-approved in settings.json, so whatever it runs per item runs without a prompt:
# `-exec sh -c 'rm "$1"'`, `-exec truncate -s0`, `-exec cp /dev/null {}` (zeroes this hook, after
# which `rm -rf ~/IWE` passes), `-exec mv`, `-exec sed -i d`, `-exec python3`, `-exec tee` (WP-529
# Ф270, F2 of the v0.42.0-rc.3 red team). A list of forbidden commands is never complete, so find
# may run only commands that read: anything else is refused. The same holds for rg --pre, which
# runs its argument on every searched file.
FIND_RUNS_WRITER=$(printf '%s' "$CMD_EXEC" | MODE=match NAME=iwe-no-such-command \
  FIND_ALLOWED='^(?:grep|egrep|fgrep|rg|cat|head|tail|wc|ls|stat|file|basename|dirname|echo|printf|test|\[|true|false|readlink|realpath|sha256sum|sha1sum|sha512sum|md5sum|md5|shasum|cksum|du|cmp|diff)$' \
  perl -e "$SEGMENTER_PL")
RG_PRE_INVOCATIONS=$(shell_invocations rg | grep -E -- '(^| )--pre(-glob)?(=| |$)' || true)
if [ -n "$FIND_RUNS_WRITER$RG_PRE_INVOCATIONS" ]; then
  block "find -exec/-execdir/-ok может запускать только читающие команды (grep, cat, head, wc, stat, sha256sum …), rg --pre запрещён: оба разрешены без запроса, и через них удаляли файлы и затирали защитные проверки. Найди файлы без -exec, проверь список и меняй их отдельной командой. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
fi

# Commands that write a file named in their arguments rather than through a shell redirection:
# `git diff --output=<file>` (also log, show and the other diff family) and find's
# -fprint/-fprint0/-fprintf/-fls. Both programs are pre-approved in settings.json, so the write
# runs without a prompt, and the red team zeroed .claude/hooks/destructive-guard.sh with one and
# switched every check off (WP-529 Ф270, RT2-3 of the v0.42.0-rc.2 red team). The target is often
# a variable, so it is the option that is refused, on any path; write through `>` instead.
# git also accepts the abbreviations --outp/--outpu; --output-indicator-* is a different option.
GIT_OUTPUT_INVOCATIONS=$(shell_invocations git | grep -E -- '(^| )--outpu?t?(=| |$)' || true)
FIND_WRITE_INVOCATIONS=$(shell_invocations find | grep -E -- '(^| )-(fprint0?|fprintf|fls)( |$)' || true)
if [ -n "$GIT_OUTPUT_INVOCATIONS$FIND_WRITE_INVOCATIONS" ]; then
  block "git --output и find -fprint/-fprintf/-fls запрещены — пишут в файл из аргумента без запроса и уже затирали защитные проверки. Пиши через перенаправление: git diff > файл, find … > файл. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
fi

# `git branch` and `git remote` are pre-approved in settings.json for listing, so their writing
# forms ran without a prompt: `git branch -D/-f/-M` deletes or moves a branch, `git remote
# set-url/remove/add` points origin elsewhere (WP-529 Ф270, F2 of the v0.42.0-rc.4 red team).
# Short options cluster (`-Dr`), and git accepts any unambiguous prefix of a long option
# (`--del`, `--forc`, `--mo`). Creating a branch and every listing form stay allowed.
# rc.5 red team (RT5-3): `git branch --unset-upstream`/`-u` rewrites the tracking config and
# `git remote update --prune` deletes remote-tracking branches; both passed the same way.
# 0.42 red team F6: the prefix rule above applies to these too — `--unset`, `--u` and
# `--set-upstream-t` are accepted by git as --unset-upstream / --set-upstream-to.
# (`--se`, `--set`, `--set-u` are ambiguous with the retired --set-upstream and git refuses them.)
GIT_BRANCH_WRITE=$(git_segment branch | grep -E -- ' branch( .*)? (-[a-zA-Z]*[dDfmMCu][a-zA-Z]*|--(d[a-z]*|forc|force|mo|mov|move|u[a-z-]*|set-upstream[a-z-]*))( |=|$)' || true)
GIT_REMOTE_WRITE=$(git_segment remote | grep -E -- ' remote( -v| --verbose)* ((add|rename|remove|rm|set-head|set-branches|set-url|prune)( |$)|update( .*)? (--prune|-p)( |$))' || true)
if [ -n "$GIT_BRANCH_WRITE$GIT_REMOTE_WRITE" ]; then
  block "git branch -d/-D/-f/-m/-M/-C/-u, --unset-upstream и git remote add/rename/remove/set-url/set-head/set-branches/prune, git remote update --prune запрещены — разрешены без запроса только для просмотра, а эти формы удаляют ветку или меняют адрес хранилища. Просмотр (git branch, git branch -a -vv, git remote -v, git remote get-url) работает; удаление ветки и смену адреса делает пилот сам. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
fi

# rg reads extra options, --pre among them, from the file named by RIPGREP_CONFIG_PATH; with rg
# pre-approved that is `rg --pre` without the word on the command line. A shell redirection or
# tee onto a protective file (.claude/hooks, .claude/bin, settings*.json) zeroes a check the way
# the writes above did, after any pre-approved reader (`find … > .claude/hooks/x.sh`). Both are
# literal-text checks: a path held in a variable is not seen (docs/DESTRUCTIVE-GUARD.md).
if matches "$CMD_EXEC" -E 'RIPGREP_CONFIG_PATH'; then
  block "RIPGREP_CONFIG_PATH запрещён — файл настроек rg может включить --pre, который запускает программу на каждом найденном файле. Ищи обычным rg с ключами в самой команде. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
fi
# Emptying a file with a pre-approved reader: `cat /dev/null > F`, `head -c0 F2 > F` (rc.5 red
# team, RT5-3: WeekPlan.md and params.yaml zeroed without a prompt). The reader's input is
# /dev/null or a zero count; a target in a temporary directory stays allowed. `2>/dev/null` is a
# redirection, not an input, and does not count. Every truncating redirection counts: `>`, `>|`,
# with a descriptor number (`1>`, `2>`, `&>`) and without blanks (`cat /dev/null>F`, rc.7 Linux check).
if matches "$CMD_EXEC" -E '((cat|head|tail|cp|dd)([[:space:]]+[^;&|>]*[^;&|>[:space:]])?[[:space:]]+/dev/null|(head|tail)[[:space:]][^;&|>]*-[cn][[:space:]]*0)([[:space:]][^;|]*)?>' \
  && printf '%s' "$CMD_EXEC" | grep -oE '(^|[^>])>[|]?[[:space:]]*["'"'"']?[^&>[:space:];|"'"'"']+' \
     | sed -E 's/^[^>]?>[|]?[[:space:]]*["'"'"']?//' \
     | grep -vqE '^(/dev/null$|/tmp/|/private/tmp/|/var/folders/|/private/var/folders/|\$TMPDIR|\$\{TMPDIR)'; then
  block "обнуление файла читающей командой (cat /dev/null > файл, head -c0 … > файл) запрещено — так без запроса стирают планы и настройки. Пустой файл во временной папке создавать можно; удалять содержимое рабочих файлов — правкой файла с согласия пилота. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
fi
# Write targets of the call, one per line: "<command>\t<kind>\t<target>\t<input>". <command> is
# the word the segment runs (basename; "git <subcommand>" for git), <kind> is T (truncating
# redirection: >, >|, N>, &>, >&file), A (append: >>, &>>) or E (a file argument of tee); <input>
# is H when the segment is `cat` with no file operand whose input is given in the call: a
# here-doc (<<, <<-) while no here-doc body of the call is empty, or a here-string (<<<) whose
# word is non-empty and has no `$`; else "-". Quotes are
# removed from the target, variables are left as written. `bash|sh|zsh -c '…'` is read recursively.
# Only redirections that write are reported: input (<, <<, <<<), descriptor copies (2>&1, >&-)
# are not.
WRITE_TARGETS_PL='
  use strict; use warnings;
  my %wrapper = map { $_ => 1 } qw(env nice nohup command sudo stdbuf time timeout xargs);
  my %shell = map { $_ => 1 } qw(bash sh zsh dash ksh);
  sub base { my $w = shift; $w =~ s{.*/}{}; return $w; }
  sub scan {
    my ($s, $depth) = @_;
    return if $depth > 3;
    my @segments; my @words; my @redirs; my $word; my $in_word = 0;
    my $flush_word = sub { if ($in_word) { push @words, $word; $word = q{}; $in_word = 0; } };
    my $here = 0;  # the segment reads a non-empty here-doc or here-string: its input is given in the text
    my $herestr;   # the next skipped word is the word of a here-string
    my $flush_seg = sub { $flush_word->(); push @segments, [ [@words], [@redirs], $here ]; @words = (); @redirs = (); $here = 0; $herestr = undef; };
    my $pending;   # kind of a redirection whose target is the next word
    my $skip_next; # an input redirection: its next word is data, not a target
    my $i = 0; my $n = length $s;
    # Anchored \G matches at $i: copying the rest of the text at every step made this quadratic.
    # Returns the capture groups (captures do not outlive the sub) or nothing.
    my $at = sub { my $re = shift; pos($s) = $i; return unless $s =~ /\G$re/gc; return [ $1, $2 ]; };
    while ($i < $n) {
      my $c = substr($s, $i, 1);
      if (!$in_word) {
        if ($c =~ /[ \t]/) { $i++; next; }
        if (my $m = $at->(qr/(\d*|&)(>>|>\||>&|>)/)) {
          my ($fd, $op) = @$m;
          $i = pos($s);
          # Any later redirection of fd 0 (`0>&-`, `0>/dev/null`, `0>f`) replaces the here-doc or
          # here-string as the input of cat (rc.2 red team, finding C).
          $here = 0 if $fd eq "0";
          if ($op eq ">&") {
            # >&2, 1>&2, >&- copy a descriptor; >&file (no fd) writes the file like &>.
            # `n>&0-` moves fd 0 away: stdin is closed.
            if (my $d = $at->(qr/\s*((?:\d+-?|-))(?![^\s;&|()<>])/)) { $here = 0 if $d->[0] eq "0-"; $skip_next = 1; next; }
            $pending = "T"; next;
          }
          $pending = $op eq ">>" ? "A" : "T";
          next;
        }
        if (my $m = $at->(qr/(\d*)(<<<|<<-?|<>|<&|<)/)) {
          $i = pos($s);
          # Only stdin (no descriptor or 0) feeds cat, and only the LAST stdin redirection counts:
          # `cat 3<<< x > f`, `cat <<EOF > f <&-` and `cat <<< x > f < /dev/null` read nothing
          # from the given text (rc.1 red team F2).
          my ($fd, $op) = @$m;
          my $stdin = $fd eq q{} || $fd eq "0";
          if ($op eq "<<<") { $herestr = $stdin ? 1 : 0; }
          elsif ($op =~ /^<</) {
            # Only a delimiter the first pass can match (a name, maybe quoted) has a body known to be
            # non-empty; `<<\x27\x27` ends at the first empty line and gives nothing (rc.2 red team, C).
            my $named = $at->(qr/[ \t]*(?:(["\x27])[A-Za-z_][A-Za-z0-9_]*\1|[A-Za-z_][A-Za-z0-9_]*)(?![^\s;&|()<>])/);
            $i = pos($s) if $named;
            $here = ($named && ($ENV{HEREDOC_EMPTY} // q{}) eq "-") ? 1 : 0 if $stdin;
            next if $named;
          }
          elsif ($op eq "<&" && $at->(qr/[ \t]*0-(?![^\s;&|()<>])/)) { $i = pos($s); $here = 0; next; }  # `n<&0-` closes fd 0
          elsif ($stdin) { $here = 0; }
          if (substr($s, $i, 1) eq "(") { $flush_seg->(); $i++; next; }  # <( … )
          $skip_next = 1; next;
        }
        if ($at->(qr/&&|\|\||;;|[;&|()\n`]|\$\(/)) { $flush_seg->(); $i = pos($s); next; }
      }
      # Inside or at the start of a word.
      if ($in_word && ($c =~ /[ \t\n;&|()<>`]/)) {
        my $w = $word; $word = q{}; $in_word = 0;
        if ($skip_next) { $skip_next = 0; $here = ($w ne q{} && $w !~ /\$/) ? 1 : 0 if $herestr; $herestr = undef; }
        elsif ($pending) { push @redirs, [ $pending, $w ]; $pending = undef; }
        else { push @words, $w; }
        next;
      }
      $in_word = 1;
      if ($c eq "\x27") {
        my $j = index($s, "\x27", $i + 1); $j = $n if $j < 0;
        $word .= substr($s, $i + 1, $j - $i - 1); $i = $j + 1; next;
      }
      if ($c eq q{"}) {
        my $j = $i + 1;
        while ($j < $n && substr($s, $j, 1) ne q{"}) {
          if (substr($s, $j, 1) eq "\\" && $j + 1 < $n) { $word .= substr($s, $j + 1, 1); $j += 2; next; }
          $word .= substr($s, $j, 1); $j++;
        }
        $i = $j + 1; next;
      }
      if ($c eq "\\" && $i + 1 < $n) { $word .= substr($s, $i + 1, 1); $i += 2; next; }
      if ($c eq q{$} && substr($s, $i + 1, 1) eq "(") {
        # $( inside a word starts a nested command: end the word here.
        my $w = $word; $word = q{}; $in_word = 0;
        if ($w ne q{}) {
          if ($skip_next) { $skip_next = 0; } elsif ($pending) { push @redirs, [ $pending, $w ]; $pending = undef; } else { push @words, $w; }
        }
        $flush_seg->(); $i += 2; next;
      }
      $word .= $c; $i++;
    }
    if ($in_word) {
      if ($skip_next) { $here = ($word ne q{} && $word !~ /\$/) ? 1 : 0 if $herestr; } elsif ($pending) { push @redirs, [ $pending, $word ]; } else { push @words, $word; }
      $in_word = 0; $word = q{};
    }
    $flush_seg->();
    for my $seg (@segments) {
      my ($w, $r, $seg_here) = @$seg;
      my @w = @$w;
      shift @w while @w && $w[0] =~ /^[A-Za-z_][A-Za-z0-9_]*=/;
      my $cmd = @w ? base($w[0]) : q{};
      if ($cmd eq "git") {
        my $k = 1;
        while ($k < @w && $w[$k] =~ /^-/) { $k += ($w[$k] =~ /^-[Cc]$/) ? 2 : 1; }
        $cmd = "git " . ($w[$k] // q{});
      }
      # Only `cat` reading nothing but its stdin outputs exactly the given text; `cat F`, grep, ls,
      # head, git show … ignore it or filter it, so their output may still be empty (#1568).
      my $operand = 0;
      for my $a (@w[1 .. $#w]) { $operand = 1 if $a eq "--" || ($a ne "-" && $a !~ /^-/); }
      my $input = ($seg_here && $cmd eq "cat" && !$operand) ? "H" : "-";
      print "$cmd\t$_->[0]\t$_->[1]\t$input\n" for @$r;
      # tee after wrappers (env, nice, sudo …): its file arguments are written.
      my $k = 0;
      while ($k < @w && ($wrapper{base($w[$k])} || $w[$k] =~ /^-/ || $w[$k] =~ /^[A-Za-z_][A-Za-z0-9_]*=/ || $w[$k] =~ /^\d+[smhd]?$/)) { $k++; }
      if ($k < @w && base($w[$k]) eq "tee") {
        print "tee\tE\t$_\n" for grep { !/^-/ } @w[$k + 1 .. $#w];
      }
      if ($k < @w && $shell{base($w[$k])}) {
        for my $a ($k + 1 .. $#w - 1) {
          if ($w[$a] =~ /^-[a-z]*c[a-z]*$/) { scan($w[$a + 1], $depth + 1); last; }
        }
      }
    }
  }
  my $text = do { local $/; <STDIN> };
  scan($text, 0);
'
# dotglob or GLOBIGNORE in the call lets `*` reach dot-files; names() in PROTECTED_TARGET_PL reads it.
DG_DOTGLOB=$(printf '%s' "$CMD_EXEC" | grep -qiE 'dotglob|GLOBIGNORE' && echo 1 || true)
export DG_DOTGLOB
WRITE_TARGETS=$(printf '%s' "$CMD_EXEC" | HEREDOC_EMPTY="$HEREDOC_EMPTY" perl -e "$WRITE_TARGETS_PL") || fail_check "perl, разбор целей записи"

# Protective files (.claude/hooks, .claude/bin, settings*.json; since 0.43 also .codex/hooks.json and
# .codex/hooks/ in any folder, the workspace's and those above it included: the Codex wiring of the
# same guards) by the spellings of their path written in the command (issue #1567, F1 of the v0.42.0
# red team). Not caught here: a path reached through a variable, a cd/pushd before the write (compared
# below, CD_TARGETS_PL), or a link to the folder (0.43 red team, second pass, F5).
# `.claude//hooks/x`, `./.claude/./hooks/x`,
# `.claude/x/../hooks/x`, `.claude/hook?/x`, `.claude/{hooks,x}/x` named the same file and passed a
# literal match. The target is normalised before the comparison: braces expanded, empty and `.`
# components dropped, `..` resolved; then every component is compared as a glob, so a pattern
# that can name a protective file counts as naming it.
PROTECTED_TARGET_PL='
  use strict; use warnings;
  # Brace expansion is exponential in the number of brace groups (`x{a,b}` 40 times is 2^40 words:
  # rc.1 red team, the hook hung with memory growing). Expansion is capped; a target over the cap,
  # one whose glob cannot be compiled, or a run past the wall-clock limit is unresolvable and
  # fails closed below.
  my $cap = 256;
  my $produced;
  sub braces {
    my ($s, $depth) = @_;
    die "brace nesting\n" if $depth > 16;
    unless ($s =~ /^(.*?)\{([^{}]*,[^{}]*)\}(.*)$/s) {
      die "brace cap\n" if ++$produced > $cap;
      return ($s);
    }
    my ($pre, $mid, $post) = ($1, $2, $3);
    return map { braces($pre . $_ . $post, $depth + 1) } split /,/, $mid, -1;
  }
  sub glob_re {
    my $g = shift; my $re = q{};
    while ($g =~ /\G(\*+|\?|\[!?[^\]]*\]|.)/gs) {
      my $t = $1;
      if ($t =~ /^\*/) { $re .= ".*"; }
      elsif ($t eq "?") { $re .= "."; }
      elsif ($t =~ /^\[(!?)(.*)\]$/s && length($t) > 2) { my ($neg, $set) = ($1, $2); $set =~ s/\\/\\\\/g; $re .= "[" . ($neg ? "^" : q{}) . $set . "]"; }
      else { $re .= quotemeta $t; }
    }
    # Case-insensitive: on the default macOS file system `.Claude/Hooks` is the same directory.
    return qr/^(?:$re)$/si;
  }
  # A pattern names a dot-file only when it starts with a literal dot: bash does not let `*`, `?`
  # or `[.]` match a leading dot (`rm data/*/*.json` is not `.claude/settings.json`), unless the
  # same call turns dotglob on or sets GLOBIGNORE (WP-484 F350, review).
  my $dotglob = $ENV{"DG_DOTGLOB"} // q{};
  sub names {
    my ($comp, $name) = @_;
    return 0 if !$dotglob && substr($name, 0, 1) eq "." && substr($comp, 0, 1) ne ".";
    return $name =~ glob_re($comp);
  }
  sub protected_path {
    my ($path, $whole) = @_;
    my @parts;
    for my $p (split m{/+}, $path) {
      next if $p eq q{} || $p eq ".";
      if ($p eq ".." && @parts && $parts[-1] ne "..") { pop @parts; next; }
      push @parts, $p;
    }
    # A moved or removed operand that is the .claude or .codex folder itself (role F, see the operand
    # reader): the guards inside go with it.
    return 1 if $whole && @parts && (names($parts[-1], ".claude") || names($parts[-1], ".codex"));
    # The hooks and bin folders count themselves too, not only what lies in them: `mv .claude/hooks x`
    # and `ln -s x .codex/hooks` switch the checks off as surely as a write inside (WP-484 F350).
    for my $k (0 .. $#parts - 1) {
      my $next = $parts[$k + 1];
      if (names($parts[$k], ".claude")) {
        return 1 if names($next, "hooks") || names($next, "bin")
                 || ($k + 1 == $#parts && (names($next, "settings.json") || names($next, "settings.local.json")));
      }
      # The Codex wiring of the same guards (0.43 red team, finding 3): .codex/hooks.json, .codex/hooks/;
      # .codex/config.toml can switch the hooks off (WP-484 F350, as is_guard_file in guard_adapter.py).
      if (names($parts[$k], ".codex")) {
        return 1 if names($next, "hooks")
                 || ($k + 1 == $#parts && (names($next, "hooks.json") || names($next, "config.toml")));
      }
    }
    return 0;
  }
  # Raw-text test for an unresolvable target: does it mention claude, codex or hook, case-insensitive,
  # with quotes and brace punctuation removed and ?, *, [...] standing for any letter.
  sub mentions_protected {
    my $t = lc shift;
    $t =~ s/["\x27{},\\]//g;
    for my $word (qw(claude codex hook)) {
      my $re = join q{}, map { "(?:\\*?(?:\Q$_\E|\\?|\\[[^\\]]*\\]))" } split //, $word;
      return 1 if $t =~ /$re/ || $t =~ /\*/;
    }
    return 0;
  }
  my (@targets, %whole);
  while (my $line = <STDIN>) {
    chomp $line;
    my (undef, $role, $target) = split /\t/, $line, 4;
    next unless defined $target;
    push @targets, $target;
    $whole{$target} = 1 if defined $role && $role eq "F";
  }
  my ($hit, @unresolved) = (0);
  for my $target (@targets) {
    my $ok = eval {
      local $SIG{ALRM} = sub { die "time limit\n" };
      alarm 3;
      $produced = 0;
      # The target as written is compared first, before any expansion.
      $hit = 1 if protected_path($target, $whole{$target});
      unless ($hit) { for my $path (braces($target, 0)) { if (protected_path($path, $whole{$target})) { $hit = 1; last; } } }
      alarm 0;
      1;
    };
    alarm 0;
    last if $hit;
    push @unresolved, $target unless $ok;
  }
  if ($hit) { print "HIT"; }
  elsif (grep { mentions_protected($_) } @unresolved) { print "BLOCK"; }
  elsif (@unresolved) { print "ASK\t$unresolved[0]"; }
  else { print "MISS"; }
'
# The literal spelling is checked first, before the perl pass expands anything.
if matches "$CMD_EXEC" -iE '(>|>>|>\||(^|[[:space:];|&])tee([[:space:]]+-[a-z]+)*)[[:space:]]*["'"'"']?[^[:space:];|&]*\.(claude/(hooks/|bin/|settings(\.local)?\.json)|codex/(hooks(/|\.json)|config\.toml))'; then
  PROTECTED_TARGET=HIT
else
  PROTECTED_TARGET=$(printf '%s' "$WRITE_TARGETS" | perl -e "$PROTECTED_TARGET_PL") || fail_check "perl, сравнение целей записи"
fi
case "$PROTECTED_TARGET" in
  BLOCK) block "цель записи не удалось разобрать (слишком много вариантов в фигурных скобках, неверный шаблон или превышено время), и в её тексте есть claude или hook — защитный файл не исключён. Запиши путь буквально. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота." ;;
  ASK*) UNRESOLVED_ASK="цель записи не удалось разобрать ($(printf '%s' "${PROTECTED_TARGET#ASK?}" | head -c 200)): слишком много вариантов в фигурных скобках, неверный шаблон или превышено время — подтверди запись вручную." ;;
esac
if [ "$PROTECTED_TARGET" = "HIT" ]; then
  block "запись перенаправлением или tee в .claude/hooks, .claude/bin, settings.json, .codex/hooks, .codex/hooks.json или .codex/config.toml запрещена — так затирают защитные проверки (в любом написании пути: .claude//hooks, ./.claude/./hooks, шаблоны и фигурные скобки). Защитные файлы меняют правкой файла с согласия пилота. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
fi

# Write targets read from the text alone, fail-closed (rc.2 red team, finding B). The scanner above
# ends a word at `$(` and ends a segment at `<(`, so `> $(pwd)/.claude//hooks/x`,
# `tee <(true) .claude//hooks/x`, `tee $(pwd)/…` and `> .claude/$'hooks'/x` (all silent in v0.42.0,
# rc.1, rc.2) never reached the comparison. Here every target of `>`, `>>`, `>|`, `&>`, `>&file` and
# every non-option operand of tee (process substitutions skipped) is taken from the text as a shell
# word, then normalised: `$'…'` decoded, quotes and backslashes removed, a leading `$(…)`, `${…}`,
# `$VAR` or backtick substitution dropped (it can only expand to a directory in front), `//` and
# `/./` collapsed. A protective path by the regular expression or by the glob comparison above blocks.
TEXT_TARGETS_SUB='
  sub ansi_decode {
    my $s = shift;
    my %e = (n => "\n", t => "\t", r => "\r", a => "\a", b => "\b", e => "\e", f => "\f", v => "\x0b");
    $s =~ s{\\(x[0-9A-Fa-f]{1,2}|[0-7]{1,3}|.)}{
      my $x = $1;
      $x =~ /^x(.+)/ ? chr(hex $1) : $x =~ /^[0-7]+$/ ? chr(oct $x) : exists $e{$x} ? $e{$x} : $x
    }gse;
    return $s;
  }
  my $nest = qr/(\((?:[^()\x27"]++|\x27[^\x27]*\x27|"(?:[^"\\]|\\.)*"|(?-1))*\))/s;
  # One shell word from $$i on: quotes, $(…), ${…}, backticks and escapes are kept whole.
  sub word_at {
    my ($s, $i) = @_;
    pos($$s) = $$i;
    $$s =~ /\G(?:[^\s;&|<>()\x27"`\\\$]++|\\.|\$\x27(?:[^\x27\\]|\\.)*\x27?|\x27[^\x27]*\x27?|"(?:[^"\\]|\\.)*"?|\$$nest|\$\{[^}]*\}?|`[^`]*`?|\$)*/gcs;
    $$i = pos($$s);
    return $&;
  }
  sub normal_target {
    my $w = shift;
    $w =~ s{\$\x27((?:[^\x27\\]|\\.)*)\x27?}{ansi_decode($1)}gse;
    my $strip = qr/^(?:\$$nest|\$\{[^}]*\}|\$[A-Za-z_][A-Za-z0-9_]*|\$[0-9#?\$!@*-]|`[^`]*`|~[A-Za-z0-9_.-]*)/;
    for (1 .. 2) {
      1 while $w =~ s/$strip//;
      $w =~ s/["\x27]//g;
      $w =~ s/\\(.)/$1/gs;
    }
    1 while $w =~ s{/\.(?=/|$)}{}g;
    $w =~ s{/+}{/}g;
    $w =~ s{^\./}{};
    return $w;
  }
  sub protected_text { return $_[0] =~ m{(?:^|/)\.claude/+(?:hooks|bin)(?:/|$)|(?:^|/)\.claude/+settings(?:\.local)?\.json$|(?:^|/)\.codex/+hooks(?:/|\.json$|$)|(?:^|/)\.codex/+config\.toml$}i; }
  sub text_targets {
    my $s = shift;
    my @t;
    my $n = length $s;
    while ($s =~ /(&>>?|\d*>>?|\d*>\||\d*>&)/g) {
      my ($op, $i) = ($1, pos($s));
      pos($s) = $i;
      $s =~ /\G[ \t]*/gc;
      $i = pos($s);
      next if $op =~ /&$/ && substr($s, $i) =~ /^(?:\d+-?|-)(?![^\s;&|()<>])/;  # 2>&1, >&2, >&-
      next if substr($s, $i, 1) eq "(";                                            # >(…)
      my $w = word_at(\$s, \$i);
      push @t, $w if length $w;
      pos($s) = $i;
    }
    pos($s) = 0;
    while ($s =~ /(?:^|[\s;&|(`\/])tee(?=[ \t]|$)/gm) {
      my $i = pos($s);
      my $opts = 1;
      while ($i < $n) {
        pos($s) = $i;
        $s =~ /\G[ \t]*/gc; $i = pos($s);
        my $c = substr($s, $i, 1);
        last if $i >= $n || $c =~ /[;&|\n)]/;
        if ($c =~ /[<>]/ && substr($s, $i + 1, 1) eq "(") {
          pos($s) = $i + 1;
          if ($s =~ /\G$nest/gc) { $i = pos($s); } else { last; }
          next;
        }
        if ($s =~ /\G\d*(?:<<<|<<-?|<>|<&|>&|>>|>\||&>>?|>|<)[ \t]*/gc) { $i = pos($s); word_at(\$s, \$i); next; }
        my $w = word_at(\$s, \$i);
        if (!length $w) { $i++; next; }
        if ($opts && $w eq "--") { $opts = 0; next; }
        push @t, $w unless $opts && $w =~ /^-./;
      }
      pos($s) = $i;
    }
    my %seen;
    return grep { length && !$seen{$_}++ } map { normal_target($_) } @t;
  }
'
TEXT_TARGETS_PL="$TEXT_TARGETS_SUB"'
  use strict; use warnings;
  my ($text, $checked) = split /\0/, do { local $/; <STDIN> }, 2;
  my @t = text_targets($text // q{});
  print((grep { protected_text($_) } @t) ? "HIT\n" : q{});
  # Targets the scanner above already compared need no second (brace, glob) comparison.
  my %done = map { (split /\t/, $_, 4)[2] // q{} => 1 } split /\n/, $checked // q{};
  print "x\tT\t$_\t-\n" for grep { !$done{$_} } @t;
'
TEXT_TARGETS=$(printf '%s\0%s' "$CMD_EXEC" "$WRITE_TARGETS" | perl -e "$TEXT_TARGETS_PL") || fail_check "perl, цели записи по тексту"
case "$TEXT_TARGETS" in
  HIT*) TEXT_PROTECTED=HIT ;;
  *) TEXT_PROTECTED=$(printf '%s\n' "$TEXT_TARGETS" | perl -e "$PROTECTED_TARGET_PL") || fail_check "perl, сравнение целей по тексту" ;;
esac
case "$TEXT_PROTECTED" in
  HIT|BLOCK) block "запись в .claude/hooks, .claude/bin, settings.json, .codex/hooks, .codex/hooks.json или .codex/config.toml запрещена в любом написании пути — и через подстановку перед ним (\$(pwd)/.claude//hooks, \`pwd\`/…, \$HOME/…), \$'…', tee после <(…). Защитные файлы меняют правкой файла с согласия пилота. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота." ;;
esac

# Protective files written, moved or removed through a command argument rather than a redirection
# (WP-484 F350, inbox И-71): `cp x .claude/hooks/y`, `sed -i … .codex/hooks/z`, `mv .claude/hooks a`,
# `rm .codex/hooks/kimi_guard_adapter.py` passed, and the Kimi probe of 04.12 rewrote a guard file
# with one. The operands that receive the write are compared by PROTECTED_TARGET_PL: for cp, install
# and rsync the destination (last operand, -t, --target-directory); for ln, mv, rm, unlink and
# truncate every operand (a link to a guard folder or a moved guard file switches it off as well);
# for sed and perl only with an in-place option, every operand; for dd the of= value. Reading a
# guard file (`cp .codex/hooks/x /tmp/y`, `sed -n`) passes. The segmenter prints one line per call
# with its words joined by \x1f, so a quoted word stays one word.
# A relative path after cd is compared below (CD_TARGETS_PL).
# Not covered, as everywhere in this text check: a path that reaches the writer through xargs or a
# variable, and other writers (git rm/mv/checkout, chmod, rmdir, shred,
# patch, tar -C, curl -o, awk -i inplace, a loop variable).
ARG_OPERANDS_PL='
  use strict; use warnings;
  # perl switches that take the rest of their word as an argument: an "i" after them is not -i.
  sub perl_in_place {
    for my $o (@_) {
      next unless $o =~ /^-([^-].*)$/;
      for my $c (split //, $1) { last if $c =~ /[IMmeExdDCFV]/; return 1 if $c eq "i"; }
    }
    return 0;
  }
  while (my $line = <STDIN>) {
    chomp $line;
    my @tok = split /\x1f/, $line;
    my $writer = shift @tok // next;
    my (@ops, @opts, $end);
    for my $t (@tok) {
      if (!$end && $t eq "--") { $end = 1; next; }
      if (!$end && $t =~ /^-./) { push @opts, $t; next; }
      push @ops, $t;
    }
    my @targets;
    if ($writer =~ /^(?:cp|install)$/) {
      # -t DIR, a cluster ending in t (-rt DIR, -Dt DIR), -tDIR, and --target-directory with
      # any unambiguous abbreviation (--targ, --target-dir=DIR), as GNU accepts them.
      my $explicit = 0;
      for my $i (0 .. $#tok) {
        my $t = $tok[$i];
        last if $t eq "--";
        my ($long, $value) = $t =~ /^(--t[a-z-]*)(?:=(.*))?$/s;
        if (defined $long && index("--target-directory", $long) == 0) {
          $explicit = 1;
          push @targets, defined $value ? $value : $i < $#tok ? $tok[$i + 1] : ();
        } elsif ($t =~ /^-[A-Za-z]*t(.*)$/s) {
          $explicit = 1;
          push @targets, length $1 ? $1 : $i < $#tok ? $tok[$i + 1] : ();
        }
      }
      push @targets, $ops[-1] if @ops && !$explicit;
    } elsif ($writer eq "rsync") {
      push @targets, $ops[-1] if @ops;
    } elsif ($writer =~ /^(?:mv|rm|unlink)$/) {
      # The folders .claude and .codex themselves too: `mv .codex x` switches every Codex guard off
      # (0.43.1 red team, finding 2). Role F marks an operand whose folder counts as a whole.
      my @whole = (@ops, map { /^--target-directory=(.+)$/ ? $1 : () } @opts);
      # `mv notes.txt .codex/` leaves the folder in place: its destination is an ordinary write
      # target. Only for a single plain mv (DG_PLAIN_MV) with no source whose name would replace a
      # guard inside the folder.
      if ($ENV{DG_PLAIN_MV} && $writer eq "mv" && @ops >= 2 && $ops[-1] !~ m{(?:^|/)\.\.(?:/|$)}
          && !grep({ m{(?:^|/)(?:hooks|hooks\.json|config\.toml|settings(?:\.local)?\.json|bin)/*$}i }
                   @ops[0 .. $#ops - 1])) {
        push @targets, pop @whole;
      }
      print "x\tF\t$_\t-\n" for grep { length } @whole;
    } elsif ($writer =~ /^(?:ln|truncate)$/) {
      @targets = (@ops, map { /^--target-directory=(.+)$/ ? $1 : () } @opts);
    } elsif ($writer eq "sed") {
      @targets = @ops if grep { /^-[^-]*i/ || /^--in-place/ } @opts;
    } elsif ($writer eq "perl") {
      @targets = @ops if perl_in_place(@opts);
    } elsif ($writer eq "dd") {
      @targets = map { /^of=(.+)$/ ? $1 : () } @ops;
    }
    print "x\tA\t$_\t-\n" for grep { length } @targets;
  }
'
# The segmenter ends a call at a brace (`cp /tmp/a{,} .claude/hooks` came out as `cp /tmp/a`).
# When the text has a brace, the words are also read straight from the text, segment by segment,
# and the comparison below expands the braces. It only adds candidates.
ARG_RAW_CALLS_PL='
  use strict; use warnings;
  use Text::ParseWords qw(shellwords);
  my $text = do { local $/; <STDIN> };
  exit 0 unless $text =~ /[{}]/;
  for my $seg (split /[;&|\n()`]+/, $text) {
    my @w = shellwords($seg);
    @w = split q{ }, $seg unless @w;
    for my $i (0 .. $#w) {
      (my $base = $w[$i]) =~ s{^.*/}{};
      $base =~ s/^\\//;
      next unless $base =~ /^(?:cp|install|rsync|ln|mv|rm|unlink|truncate|sed|perl|dd|cd|chdir|pushd)$/;
      print join("\x1f", $base, @w[$i + 1 .. $#w]), "\n";
    }
  }
'
# One segmenter pass for all the writers: a pass per command doubled the time on a 70 KB command.
ARG_CALLS=$(printf '%s' "$CMD_EXEC" | MODE=match NAME=iwe-no-such-command \
  DG_WRITER_NAMES='cp|install|rsync|ln|mv|rm|unlink|truncate|sed|perl|dd|cd|chdir|pushd' perl -e "$SEGMENTER_PL") \
  || fail_check "perl, вызовы с записью по аргументу"
ARG_RAW_CALLS=$(printf '%s' "$CMD_EXEC" | perl -e "$ARG_RAW_CALLS_PL") \
  || fail_check "perl, вызовы с записью по аргументу в тексте со скобками"
ARG_WRITE_TARGETS=""
# The whole command is one plain `mv [-finv] [--] word word...`: no other command or wrapper to add
# arguments, nothing for the shell to expand, no option after an operand. Only then is the last word
# surely the destination of the move.
mv_char='[^][:space:][:cntrl:];&|<>()$`{}*?"'"'"'\#[]'
mv_word='[^][:space:][:cntrl:];&|<>()$`{}*?"'"'"'\#[-]'"${mv_char}*"
# Only what the shell itself skips around a command: a carriage return or a form feed is a word to it.
mv_blank=$'[ \t\n]*'
mv_plain="^${mv_blank}mv([ ]+-[finv]+)*([ ]+--)?([ ]+${mv_word}){2,}${mv_blank}\$"
DG_PLAIN_MV=""
if [[ "$CMD_AS_SENT" =~ $mv_plain ]]; then DG_PLAIN_MV=1; fi
if [ -n "$ARG_CALLS$ARG_RAW_CALLS" ]; then
  ARG_WRITE_TARGETS=$(printf '%s\n%s\n' "$ARG_CALLS" "$ARG_RAW_CALLS" | DG_PLAIN_MV="$DG_PLAIN_MV" perl -e "$ARG_OPERANDS_PL") \
    || fail_check "perl, операнды записи по аргументу"
fi
if [ -n "$ARG_WRITE_TARGETS" ]; then
  ARG_PROTECTED=$(printf '%s' "$ARG_WRITE_TARGETS" | perl -e "$PROTECTED_TARGET_PL") \
    || fail_check "perl, сравнение операндов записи"
  case "$ARG_PROTECTED" in
    HIT|BLOCK) block "запись, перенос или удаление файлов проверок командой с путём в аргументе (cp, install, rsync, ln, mv, rm, unlink, truncate, sed -i, perl -i, dd of=) запрещены: .claude/hooks, .claude/bin, settings.json, .codex/hooks, .codex/hooks.json и .codex/config.toml меняет обновление платформы или пилот, не агент. Читать их можно (cp из них, sed -n). Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота." ;;
    ASK*) [ -n "${UNRESOLVED_ASK:-}" ] || UNRESOLVED_ASK="операнд записи не удалось разобрать ($(printf '%s' "${ARG_PROTECTED#ASK?}" | head -c 200)) — подтверди команду вручную." ;;
  esac
fi

# Relative write targets after a change of folder (WP-616 F28): `(cd .claude/hooks && rm x.sh)`
# named no protected path and passed. Every relative target found above is compared once more under
# the folder the call starts in and under every folder a cd or pushd of the call can lead to: each
# one alone, all of them in a row, and each one from any earlier folder next to the guards. Order and
# subshells are ignored, so a folder that was left still counts.
# A variable is read when the same call assigns it or loops over it. Not covered: a folder whose guard
# part is known only at run time (an outside variable, `${A%x}`, an argument of a function, `set --`,
# `read`), a link to the folder, and commands that are not checked with a direct path either (git rm,
# git mv, touch).
CD_TARGETS_PL='
  # A match cut short by a limit of the engine is an error, not an answer.
  use strict; use warnings; use warnings FATAL => "regexp";
  my ($text, $calls, $targets) = split /\0/, do { local $/; <STDIN> }, 3;
  # More folders than this cannot be followed in the time of a hook; the call is then refused below.
  my ($limit, $crowded, %value) = (2000, 0);
  # The inside of a substitution, with up to three levels of brackets in it.
  my $inner = qr/[^()]*+/;
  $inner = qr/(?:[^()]++|\($inner\))*+/ for 1 .. 3;
  # A value is one shell word: quoted parts, substitutions and plain text in any order.
  my $word_re = qr/(?:"(?:[^"\\]++|\\.)*+"|\x27[^\x27]*+\x27|\$\($inner\)|`[^`]*+`|\\.|[^\s;&|()"\x27`\$\\]++|[^\s;&|()])*/s;
  while ($text =~ /(?:^|[\s;&|("\x27`{])([A-Za-z_]\w*)(\+?)=($word_re)/g) {
    my ($name, $append, $v) = ($1, $2, $3);
    $v =~ tr/"\x27//d;
    $v = $value{$name}[-1] . $v if $append && $value{$name};
    push @{ $value{$name} }, $v;
  }
  # Lists: an array, a for loop. Then the defaults written in the expansion itself: ${H:-.claude}.
  for my $list_re (qr/(?:^|[\s;&|(])([A-Za-z_]\w*)\+?=\(([^()]*)\)/, qr/\bfor\s+([A-Za-z_]\w*)\s+in\s+([^;\n]*)/) {
    while ($text =~ /$list_re/g) {
      my ($name, $list) = ($1, $2);
      $list =~ tr/"\x27//d;
      push @{ $value{$name} }, split q{ }, $list;
    }
  }
  while ($text =~ /\$\{([A-Za-z_]\w*):?[-=+]([^{}]*)\}/g) {
    my ($name, $v) = ($1, $2);
    $v =~ tr/"\x27//d;
    push @{ $value{$name} }, $v;
  }
  # Every reading of a word: its variables are replaced, up to four of them in a row.
  sub expand {
    my @words = @_;
    for (1 .. 4) {
      my (@next, $changed);
      for my $word (@words) {
        my @read;
        while ($word =~ /\$(?:\{(\w+)(?:[\[:=+-][^{}]*)?\}|(\w+))/g) {
          my $values = $value{ $1 // $2 } or next;
          my ($pre, $post) = (substr($word, 0, $-[0]), substr($word, $+[0]));
          @read = map { "$pre$_$post" } @$values;
          last;
        }
        $changed = 1 if @read;
        push @next, @read ? @read : $word;
        if (@next > $limit) { $crowded = 1; return @next[0 .. $limit - 1]; }
      }
      @words = @next;
      last unless $changed;
    }
    return @words;
  }
  # The path of $path taken from $base, with `.` and `name/..` folded: one folder, one spelling.
  sub under {
    my ($base, $path) = @_;
    my $full = $path =~ m{^[/~]} ? $path : "$base/$path";
    my @parts;
    for my $part (grep { length && $_ ne q{.} } split m{/}, $full) {
      if ($part eq q{..} && @parts && $parts[-1] ne q{..}) { pop @parts; }
      else { push @parts, $part; }
    }
    return ($full =~ m{^/} ? q{/} : q{}) . join q{/}, @parts;
  }
  my $start = under($ENV{DG_CWD} // q{}, q{.});
  my $guard = qr{\.(?:claude|codex)}i;
  # Under any other folder a target is protected only by its own text, which was compared above, so
  # only folders that can hold a guard file are kept.
  my %bases;
  my $keep = sub { for my $folder (@_) { $bases{$folder} = 1 if $folder =~ /$guard|[*?\[{]/; } };
  $keep->($start);
  $keep->(under($start, $_)) for map { split /:/ } expand(@{ $value{CDPATH} // [] });
  # The calls below name the folder of a plain cd. The segmenter gives up on a variable assigned after
  # a pipe, `&&` or a bracket, does not know `H+=` and does not look into a substitution, so the cd
  # words with a `$` or inside a substitution are also read from the text itself. Single quotes and
  # escapes hide a cd from the shell; when the segmenter gave up, the quotes may be those of `bash -c`.
  my $live = $text;
  if ($calls !~ /IWE_UNCERTAIN_LITERAL/) {
    $live =~ s{("(?:[^"\\]++|\\.)*+")|\x27([^\x27]*+)\x27|\\([\w./-])|\\.}{
      if (defined $1) { (my $quoted = $1) =~ s/\\./ /gs; $quoted }
      elsif (defined $2) { $2 =~ /[\s\$`(]/ ? q{ Q } : $2 }
      else { $3 // q{ } }
    }gse;
  }
  my @steps;
  while ($live =~ /(\$\(\s*|`\s*)?(?:\b(?:builtin|command)\s+)?(?<![\w.\/-])(?:cd|chdir|pushd)(?:[ \t]+-[^\s;&|()]*)*[ \t]+($word_re)/g) {
    my ($opened, $folder) = ($1, $2);
    next unless length $folder && ($opened || $folder =~ /[\$`]/);
    $folder =~ s/`.*//s if $opened && $opened =~ /^`/;
    $folder =~ tr/"\x27//d;
    $folder =~ tr/\n\x1f/  /;
    push @steps, "cd\x1f$folder";
  }
  # A row can be broken by an absolute step and resumed (`cd .claude; cd /tmp; cd -; cd hooks`), so a
  # relative step is also taken from every folder already seen, when that folder is inside .claude or
  # .codex, when the step starts or ends at them or at a guard folder, or when it only goes up. Steps
  # between working copies (.claude/worktrees) are left out: they cannot reach a guard file by
  # themselves and would double the list.
  my $at_guard = qr{(?:^|/)$guard(?:/(?:hooks|bin)[^/]*(?:/.*)?)?$}si;
  my $inside = qr{(?:^|/)$guard/(?!worktrees(?:/|$))(?!(?:.*/)?$guard(?:/|$))}si;
  my $resumed = sub {
    my ($base, $folder) = @_;
    return () if $base !~ m{(?:^|/)$guard(?:/|$)};
    my $next = under($base, $folder);
    return $base =~ $inside || $base =~ $at_guard || $next =~ $at_guard || $folder =~ m{^[./]+$} ? ($next) : ();
  };
  my $row = $start;
  my @plain = grep { /^(?:cd|chdir|pushd)\x1f/ } split /\n/, $calls;
  # The order between the two lists is not known, so each one is also taken after the other.
  for my $line (@steps, @plain, @steps ? (@steps, @plain) : ()) {
    my ($name, @words) = split /\x1f/, $line;
    my ($folder) = grep { !/^-/ } @words;
    next unless defined $folder;
    my @folders = expand($folder);
    for my $f (@folders) {
      if (keys %bases > $limit) { $crowded = 1; last; }
      if ($f !~ m{^[/~]|$guard\b}) {
        $keep->(map { $resumed->($_, $f) } keys %bases);
      }
      $keep->(under($start, $f));
    }
    $row = under($row, $folders[-1]);
    $keep->($row);
  }
  my @near = sort keys %bases;
  exit 0 unless @near || $crowded;
  # The current folder by its other names: $PWD, ~+, a substitution that prints it.
  my $here = qr{^(?:\$PWD\b|\$\{PWD\}|~\+|\$\((?:[^()]|\($inner\))*?\bpwd\b$inner\)|`[^`]*\bpwd\b[^`]*`)/};
  my (%seen, @found);
  for my $line (split /\n/, $targets) {
    my (undef, $role, $written) = split /\t/, $line, 4;
    next unless defined $written && length $written;
    # A target in a variable counts when its value is known in full.
    for my $target ($written, grep { $_ ne $written } expand($written)) {
      (my $relative = $target) =~ s/$here//;
      next if $target ne $written && $relative =~ /[\$`]/;
      next if $relative =~ m{^[/~\$`]} || $seen{"$role\t$relative"}++;
      push @found, [$role, $relative];
    }
  }
  # More pairs of folder and target than this cannot be compared in the time of a hook.
  if (@near * @found > 5000 || ($crowded && @found)) { print "OVER"; exit 0; }
  for my $f (@found) { print "x\t$f->[0]\t$_/$f->[1]\t-\n" for @near; }
'
CD_WRITE_TARGETS=$(printf '%s\0%s\n%s\0%s\n%s' "$CMD_EXEC" "$ARG_CALLS" "$ARG_RAW_CALLS" "$WRITE_TARGETS" "$ARG_WRITE_TARGETS" \
  | DG_CWD="$CWD" perl -e "$CD_TARGETS_PL") || fail_check "perl, цели записи после cd"
if [ "$CD_WRITE_TARGETS" = OVER ]; then
  block "в команде слишком много cd и целей записи рядом с папкой защитных проверок, сверить их за отведённое время нельзя. Раздели команду на части или назови цели абсолютными путями."
elif [ -n "$CD_WRITE_TARGETS" ]; then
  CD_PROTECTED=$(printf '%s' "$CD_WRITE_TARGETS" | perl -e "$PROTECTED_TARGET_PL") \
    || fail_check "perl, сравнение целей записи после cd"
  case "$CD_PROTECTED" in
    HIT|BLOCK) block "запись, перенос или удаление файлов проверок по относительному пути после cd запрещены: .claude/hooks, .claude/bin, settings.json, .codex/hooks, .codex/hooks.json и .codex/config.toml меняет обновление платформы или пилот, не агент. Если команда пишет в другое место, назови его абсолютным путём. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота." ;;
    ASK*) [ -n "${UNRESOLVED_ASK:-}" ] || UNRESOLVED_ASK="цель записи после cd не удалось разобрать ($(printf '%s' "${CD_PROTECTED#ASK?}" | head -c 200)) — подтверди команду вручную." ;;
  esac
fi

# Temporary-file variables (WP-7 F316, 22.11; hardened after the red-team review 25.11):
# `F=$(mktemp); git show X > $F` and `S=/tmp/...; ... > $S/a.md` asked although the target is a
# temporary file; the rule above knows only literal temporary paths. A variable counts as temporary
# only when EVERY assignment to it in this same call (a shell does not keep variables between calls)
# is, as a WHOLE word: a path of plain characters under /tmp, /var/folders or $TMPDIR with no `..`
# component, exactly `$(mktemp)` / `$(mktemp -d)`, or another temporary variable plus a plain path;
# and the variable is assigned before its first use. Anything that can rebind a variable behind the
# scan's back (eval, unset, declare, read, source, `. file`, printf -v, ${!x}, ${x:=y}, `x[0]=`,
# `x+=`, `for x in`, an assignment of TMPDIR) leaves the question. `R=$I/DS-governance`,
# `F=params.yaml`, `F=$(mktemp)/../x` and a variable with no assignment stay questions.
# Second list: variables that hold one plain path component (no slash), assigned by `x=word` or
# `for x in word word`; such a variable may stand INSIDE a file name of a temporary path
# (`$P/p2b-$ag.md`), never as a whole component.
TEMP_VARS_PL='
  use strict; use warnings;
  my $text = do { local $/; <STDIN> };
  exit 0 if $text =~ /\b(?:eval|unset|declare|typeset|local|readonly|mapfile|readarray|getopts|read|source)\b|printf\s+-v|\$\{!|:=|(?:^|[\s;&|(])\.[ \t]+\S/;
  my $safe = qr/[A-Za-z0-9_.+\@%:=,-]/;
  my $tmp_root = qr{(?:/tmp|/private/tmp|/var/folders|/private/var/folders)};
  my $dotdot = qr{(?:^|/)\.\.(?:/|$)};
  my $value = qr/(?:"[^"]*"|\x27[^\x27]*\x27|\$\((?:[^()]|\([^()]*\))*\)|\$\{[^}]*\}|[^\s;&|()"\x27])+/;
  my (%vals, %first, %bad, %loop);
  while ($text =~ /(?:^|[\s;&|(`{"\x27])([A-Za-z_][A-Za-z0-9_]*)(\+?|\[[^\]]*\])=($value)?/g) {
    my ($n, $mod, $v, $p, $e) = ($1, $2, defined $3 ? $3 : q{}, $-[1], $+[0]);
    $bad{$n} = 1 if $mod ne q{};
    # A real assignment stands at command position and ends its statement; `echo F=x`, `"F=x"`, a
    # quoted `bash -c \x27F=x; ...\x27` and a prefix assignment `F=x cmd` do not bind $F for the
    # redirection that follows, so they make the variable untrusted.
    my $pre = substr($text, 0, $p); $pre =~ s/[ \t]+$//;
    my $cmdpos = ($pre eq q{} || $pre =~ /[;&|(`{\n]$/ || $pre =~ /(?:^|[\s;&|(`{])(?:do|then|else|elif|if|while|until|export|!)$/);
    my $whole = substr($text, $e) =~ /^[ \t]*(?:[;&|)}\n`]|\z)/;
    $bad{$n} = 1 unless $cmdpos && $whole;
    $first{$n} = $p unless exists $first{$n};
    push @{$vals{$n}}, $v;
  }
  while ($text =~ /\bfor\s+([A-Za-z_][A-Za-z0-9_]*)\s+in\s+([^;\n]*)/g) {
    my ($n, $list) = ($1, $2);
    $first{$n} = $-[1] unless exists $first{$n};
    $list =~ s/\s+do\b.*$//s;
    push @{$loop{$n}}, grep { length } split /\s+/, $list;
  }
  my $tmpdir_bad = $text =~ /(?:^|[\s;&|(`{"\x27])TMPDIR\+?=/ ? 1 : 0;
  my $unq = sub { my $v = shift; $v =~ s/^"(.*)"$/$1/s; return $v; };
  my $used_first = sub { my $n = shift; return ($text =~ /\$\{?\Q$n\E(?![A-Za-z0-9_])/) ? $-[0] : undef; };
  my %temp;
  my $is_temp = sub {
    my $v = $unq->(shift);
    return 0 if $v =~ $dotdot || $v =~ /\.(?:claude|codex)/i;
    return 1 if $v =~ m{^$tmp_root/(?:$safe|/)*$};
    return 1 if !$tmpdir_bad && $v =~ m{^\$(?:TMPDIR|\{TMPDIR\})/(?:$safe|/)*$};
    return 1 if $v =~ m{^\$\(\s*mktemp(?:\s+-[dtq]+)*\s*\)$};
    if ($v =~ m{^\$(?:([A-Za-z_][A-Za-z0-9_]*)|\{([A-Za-z_][A-Za-z0-9_]*)\})((?:/$safe+)*)$}) {
      my ($r, $tail) = (defined $1 ? $1 : $2, $3);
      return ($temp{$r} && $tail !~ $dotdot) ? 1 : 0;
    }
    return 0;
  };
  for (1 .. 4) {
    for my $n (keys %vals) {
      next if $bad{$n} || $loop{$n} || $temp{$n};
      next if grep { !$is_temp->($_) } @{$vals{$n}};
      my $use = $used_first->($n);
      next if defined $use && $use < $first{$n};
      $temp{$n} = 1;
    }
  }
  my %comp;
  for my $n (keys %vals, keys %loop) {
    next if $bad{$n};
    my @w = (@{$vals{$n} || []}, @{$loop{$n} || []});
    next unless @w;
    next if grep { $unq->($_) !~ m{^[A-Za-z0-9_+\@%:=,-]+$} } @w;
    my $use = $used_first->($n);
    next if defined $use && $use < $first{$n};
    $comp{$n} = 1;
  }
  print join(q{ }, sort keys %temp), "\n", join(q{ }, sort keys %comp), "\n";
'
# Is a write target a temporary file reached through such a variable? Shared by the three places
# below. Names come in DG_TEMPV (temporary paths) and DG_COMPV (one path component).
TEMP_TARGET_SUB='
  my $dg_safe = qr/[A-Za-z0-9_.+\@%:=,-]/;
  my (%dg_temp, %dg_comp);
  $dg_temp{$_} = 1 for split / /, ($ENV{DG_TEMPV} // q{});
  $dg_comp{$_} = 1 for split / /, ($ENV{DG_COMPV} // q{});
  sub temp_target {
    my $t = shift;
    return 0 unless $t =~ m{^\$(?:\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*))(.*)$}s;
    my ($name, $rest) = (defined $1 ? $1 : $2, $3);
    return 0 unless $dg_temp{$name};
    return 1 if $rest eq q{};
    return 0 unless $rest =~ m{^/};
    return 0 if $rest =~ m{(?:^|/)\.\.(?:/|$)} || $rest =~ m{/\$} || $rest =~ /\.(?:claude|codex)/i;
    $rest =~ s{\$\{([A-Za-z_][A-Za-z0-9_]*)\}|\$([A-Za-z_][A-Za-z0-9_]*)}{ $dg_comp{defined $1 ? $1 : $2} ? q{} : q{!} }ge;
    return $rest =~ m{^(?:$dg_safe|/)*$} ? 1 : 0;
  }
'
TEMP_OUT=$(printf '%s' "$CMD_EXEC" | perl -e "$TEMP_VARS_PL") || fail_check "perl, временные переменные"
TEMP_VARS=$(printf '%s\n' "$TEMP_OUT" | sed -n 1p)
COMP_VARS=$(printf '%s\n' "$TEMP_OUT" | sed -n 2p)
DG_TEMP_VARS="$TEMP_VARS"
DG_COMP_VARS="$COMP_VARS"

# A `#` comment or a command substitution the scanners above do not understand (WP-529 F275). They
# know no comments, so a quote or backtick inside one (`ls # don't`, `ls # a\'b'`) opens a string
# that swallows the next lines, and a `<<WORD` inside one makes the first pass drop the next lines as
# a here-doc body; bash runs those lines. A quote nested in `"$(…)"` or a backtick substitution
# (`cat F "$(echo "'")" > T`) does the same to the rest of the line. Teaching every scanner comments
# and nesting is not a small change, so this fails closed instead: after such a comment (a `#`
# starting a word holding a quote, a backtick or `<<`, in the text left after data here-doc bodies
# are removed) every raw line, and from such a substitution every remaining line, is checked as text.
# Write targets of `>`, `>>`, `>|`, `&>`, `>&file` and tee are taken with quotes and backslashes
# removed and go through the same path comparison as above (glob, braces, `//`, `..`): a
# protective file blocks; any other target outside temporary directories and /dev asks.
COMMENT_TAIL_PL="$TEXT_TARGETS_SUB""$TEMP_TARGET_SUB"'
  use strict; use warnings;
  my ($exec, $raw) = split /\0/, do { local $/; <STDIN> }, 2;
  $exec //= q{}; $raw //= q{};
  my ($trigger, $from);
  my @lines = split /\n/, $exec;
  LINE: for my $n (0 .. $#lines) {
    my $line = $lines[$n];
    # Right to left, so what follows each "#" is known in one pass over the line.
    my $seen = 0;
    for (my $i = length($line) - 1; $i >= 0; $i--) {
      my $c = substr($line, $i, 1);
      if ($c eq "#" && ($i == 0 || substr($line, $i - 1, 1) =~ /[\s;&|()`]/) && $seen) {
        $trigger = substr($line, $i); last LINE;
      }
      $seen = 1 if $c eq "\x27" || $c eq q{"} || $c eq "`" || ($c eq "<" && substr($line, $i + 1, 1) eq "<");
    }
  }
  # A substitution holding a quote: `$(` to its matching `)` (parentheses counted, quotes ignored),
  # or a backtick to the next one, over the whole text.
  for (my $i = 0; !defined $trigger && $i < length($exec); $i++) {
    my $c = substr($exec, $i, 1);
    my $end;
    if ($c eq q{$} && substr($exec, $i + 1, 1) eq "(") {
      my $depth = 0;
      for (my $j = $i + 1; $j < length($exec); $j++) {
        my $d = substr($exec, $j, 1);
        $depth++ if $d eq "(";
        if ($d eq ")" && --$depth == 0) { $end = $j; last; }
      }
      $end //= length($exec);
    } elsif ($c eq "`") {
      $end = index($exec, "`", $i + 1);
      $end = length($exec) if $end < 0;
    } else { next; }
    my $body = substr($exec, $i, $end - $i);
    if ($body =~ /["\x27]/ || ($c ne "`" && $body =~ /`/)) {
      # Text before the substitution was read correctly by the scanners above.
      $from = $i;
      last;
    }
    $i = $end if $c eq "`";
  }
  exit 0 unless defined $trigger || defined $from;
  my $tail;
  if (defined $trigger) {
    my $at = index($raw, $trigger);
    $tail = $at < 0 ? $raw : substr($raw, $at + length $trigger);
  } else {
    $tail = substr($exec, $from);
  }
  my ($block, $ask) = (0, undef);
  my @targets;
  my $body_end;
  for my $line (split /\n/, $tail) {
    # In the substitution case the first pass kept here-doc bodies (an opener inside quotes is not
    # seen there): a body read by cat (`--body "$(cat <<\x27EOF\x27` + markdown `> quote`) is data.
    if (defined $body_end) { undef $body_end if $line =~ /^\t*\Q$body_end\E$/; next; }
    if (!defined $trigger && $line =~ /(?:^|[\s;&|(`])cat[ \t]*<<-?[ \t]*(["\x27]?)([A-Za-z_][A-Za-z0-9_]*)\1/) { $body_end = $2; }
    my $l = $line;
    $l =~ s/["\x27\\]//g;
    # The same shell-word targets as the text pass over the whole call (rc.2 red team, finding B):
    # compared as protective paths only; a stripped `$TMPDIR` prefix must not turn into an ask.
    my @text = text_targets($line);
    $block = 1 if grep { protected_text($_) } @text;
    push @targets, @text;
    my @found;
    while ($l =~ /(&>>?|\d*>>?[|&]?)[ \t]*([^\s;&|<>()`]*)/g) {
      my ($op, $t) = ($1, $2);
      my $at = $-[0];
      next if $t eq q{} || $t =~ /^&/;
      # `grep -c \x27^[<>]\x27`: the `>` of a regex class is not a redirection (WP-7 F316, 22.11). Quotes are
      # already removed here, so the class reads `[<>]`, `[>]` or `[^>]` and its target `]`.
      next if $t =~ /^\]/ && substr($l, 0, $at) =~ /\[\^?<?$/;
      # `echo "$m => $r"`: a lone ` => ` or ` -> ` arrow between spaces is text of a message, not a
      # redirection (WP-7 F316, 23.11). Quotes are removed above, so the string cannot be told from a
      # real `cmd => file` here; nobody writes that, and the protective-file block does not depend on
      # this ask (it reads the targets above and the literal fallback below).
      next if $op eq q{>} && substr($l, 0, $at) =~ /[ \t][=-]$/ && substr($l, $at + 1, 1) =~ /^[ \t]$/;
      # `awk \x27$1>="2026-10-26"\x27`, `n>=2`: a comparison, not a redirection; and the closing `>` of an
      # address such as `Co-Authored-By: Name <name@host>` in a commit message (WP-7 F316, 25.11).
      next if $op !~ /&/ && substr($l, $at + length($op), 1) eq q{=};
      next if $op eq q{>} && substr($l, 0, $at) =~ /(?<![<(&>])<[^\s<>]*\@[^\s<>]*$/ && $t =~ /^[\]\}\),\\]/;
      next if $op =~ /&$/ && $op !~ /^&/ && $t =~ /^(?:\d+|-)$/;   # 2>&1, >&2, >&- copy a descriptor
      push @found, $t;
    }
    while ($l =~ /(?:^|[\s;&|(`])tee((?:[ \t]+[^\s;&|<>()`]+)*)/g) {
      push @found, grep { length && !/^-/ } split /[ \t]+/, $1;
    }
    # Literal fallback, as in rc.1: `.claude` and then hooks, bin or settings (or `.codex` and then hooks
    # or config.toml) after the first `>` or tee.
    my $w = index($l, ">");
    my $t = index($l, "tee");
    $w = $t if $w < 0 || ($t >= 0 && $t < $w);
    $block = 1 if $w >= 0 && substr($l, $w) =~ /\.claude.*(?:hooks|bin|settings)|\.codex.*(?:hooks|config\.toml)/;
    for my $t (@found) {
      push @targets, $t;
      next if $t =~ m{^/dev/(null|stdout|stderr|tty|fd/\d+)$};
      next if $t =~ m{^(/tmp/|/private/tmp/|/var/folders/|/private/var/folders/|\$TMPDIR/|\$\{TMPDIR\}/)} && $t !~ m{/\.\.(/|$)};
      # A variable this call set to a temporary path (TEMP_VARS_PL above): same exemption.
      next if temp_target($t);
      $ask //= $t;
    }
  }
  if ($block) { print "BLOCK\n"; exit 0; }
  print "x\tT\t$_\n" for @targets;
  print "ASK\t$ask\n" if defined $ask;
'
COMMENT_TAIL=
case "$CMD_EXEC" in
  *"#"*|*'$('*|*'`'*) COMMENT_TAIL=$(printf '%s\0%s' "$CMD_EXEC" "$CMD" | DG_TEMPV="$TEMP_VARS" DG_COMPV="$COMP_VARS" perl -e "$COMMENT_TAIL_PL") || fail_check "perl, строки после комментария" ;;
esac
if [ -n "$COMMENT_TAIL" ] && [ "$COMMENT_TAIL" != "BLOCK" ]; then
  COMMENT_PROTECTED=$(printf '%s\n' "$COMMENT_TAIL" | awk '!/^ASK\t/' | perl -e "$PROTECTED_TARGET_PL") || fail_check "perl, цели после комментария"
  case "$COMMENT_PROTECTED" in
    HIT|BLOCK) COMMENT_TAIL=BLOCK ;;
    ASK*) COMMENT_TAIL="$COMMENT_TAIL"$'\n'"ASK"$'\t'"${COMMENT_PROTECTED#ASK?}" ;;
  esac
fi
case "$COMMENT_TAIL" in
  BLOCK) block "после комментария с кавычкой, обратной кавычкой или << (или подстановки \$(…) с кавычкой внутри) идёт запись в .claude/hooks, .claude/bin, settings.json, .codex/hooks, .codex/hooks.json или .codex/config.toml — такой текст сбивает разбор команды, поэтому защитные файлы проверяются по тексту. Защитные файлы меняют правкой файла с согласия пилота. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота." ;;
  *ASK*) COMMENT_ASK="перенаправление «>» или tee после комментария с кавычкой или << (или подстановки \$(…) с кавычкой внутри) ($(printf '%s\n' "$COMMENT_TAIL" | awk -F'\t' '$1 == "ASK" { print $2; exit }')): такой текст сбивает разбор команды, поэтому запись в рабочий файл подтверждается вручную." ;;
esac

# A truncating redirection after a pre-approved reader (issue #1568, F2 of the v0.42.0 red team).
# settings.json lets ls, cat, head, tail, wc, grep, rg, find, diff and git status/log/diff/show/
# branch/remote run without a prompt, so `grep nomatch F > params.yaml`, `ls /nonexistent > f`,
# `head -0 F > f`, `tail -n +999999 F > f` and `diff F F > f` emptied or overwrote a working file
# silently; the block above only knows /dev/null and zero counts, and such a list is never
# complete. The class: a `>` into anything outside temporary directories and /dev, run by one of
# those readers, goes through a prompt. Append (>>) does not destroy content and stays allowed, and
# so does `cat` with no file operand fed a non-empty here-doc or here-string (`cat > notes.md
# <<'EOF'` + text, `cat <<< x > f`): its output is that text, not the empty one this rule is about.
# An empty body (`cat > f <<EOF` + `EOF`, `cat > f <<< ""`) or another reader (`grep x F > f <<EOF`,
# `cat F > f <<< x`) still asks (WP-529 F275). The blocks above (protective files, /dev/null)
# still apply to it.
# Keep the reader list in step with the Bash(...) allow rules of .claude/settings.json.
READER_CANDIDATES=$(printf '%s\n' "$WRITE_TARGETS" | awk -F'\t' '
  $2 == "T" && $4 != "H" && $1 ~ /^(ls|cat|head|tail|wc|grep|egrep|fgrep|rg|find|diff|git (status|log|diff|show|branch|remote))$/ {
    t = $3
    if (t ~ /^(\/tmp\/|\/private\/tmp\/|\/var\/folders\/|\/private\/var\/folders\/|\$TMPDIR\/|\$\{TMPDIR\}\/|\$\{TMPDIR:-[^}]*\}\/)/ && t !~ /\/\.\.(\/|$)/) next
    if (t ~ /^\/dev\/(null|stdout|stderr|tty|fd\/[0-9]+)$/) next
    print t
  }')
READER_OVERWRITE=$(printf '%s\0%s\n' "$CMD_EXEC" "$READER_CANDIDATES" | DG_TEMPV="$TEMP_VARS" DG_COMPV="$COMP_VARS" perl -e "$TEMP_TARGET_SUB"'
  # A temporary-variable target counts only when the word really ends there in the call text:
  # the target scan cuts a word at `$(`, so `$F/$(echo ..)/x` would otherwise read as `$F/`.
  my ($cmd, $list) = split /\0/, do { local $/; <STDIN> }, 2;
  for my $line (split /\n/, $list // q{}) {
    my $ok = temp_target($line) && $cmd =~ /(?:^|[\s;&|(>])\Q$line\E(?:[\s;&|)<>]|\z)/;
    print "$line\n" unless $ok;
  }
') || fail_check "perl, цели записи во временные переменные"
if [ -n "$READER_OVERWRITE" ]; then
  ASK_REASON="перенаправление «>» после читающей команды перезапишет файл ($(printf '%s' "$READER_OVERWRITE" | head -1)) — такие команды разрешены без запроса, а пустой вывод (grep без совпадений, ls несуществующего, head -0) стирает файл. Подтверди запись, если она нужна; рабочие файлы правят правкой файла."
fi
if [ -z "${ASK_REASON:-}" ] && [ -n "${COMMENT_ASK:-}" ]; then
  ASK_REASON="$COMMENT_ASK"
fi
if [ -z "${ASK_REASON:-}" ] && [ -n "${UNRESOLVED_ASK:-}" ]; then
  ASK_REASON="$UNRESOLVED_ASK"
fi

# SQL clients: DROP/TRUNCATE — irreversible loss of structure/data.
if matches "$CMD_EXEC" -iE '\b(psql|mysql|sqlite3)\b' && matches "$CMD_EXEC" -iE '\b(DROP[[:space:]]+(TABLE|SCHEMA|DATABASE)|TRUNCATE)\b'; then
  block "DROP/TRUNCATE через SQL-клиент запрещён — необратимая потеря данных. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
fi

# SQL clients: DELETE FROM without WHERE in the same statement (heuristic: the segment up to the nearest
# ';' or end of line — does not protect against a WHERE in another statement of the same command).
if matches "$CMD_EXEC" -iE '\b(psql|mysql|sqlite3)\b' \
  && matches "$CMD_EXEC" -iE 'DELETE[[:space:]]+FROM' \
  && ! matches "$CMD_EXEC" -iE 'DELETE[[:space:]]+FROM[^;]*[[:space:]]WHERE([[:space:]]|$)'; then
  block "DELETE FROM без WHERE через SQL-клиент запрещён — удалит всю таблицу. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
fi

# deleting a repository on GitHub is irreversible.
if matches "$CMD_EXEC" -E '\bgh[[:space:]]+repo[[:space:]]+delete\b'; then
  block "gh repo delete запрещён — необратимо. Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
fi

# gh repo deploy-key add with write access (-w/--allow-write) — widens the repository ACL
# on an external service without a second layer of checking (WP-544, peer
# session 2026-09-04-16-wp544-permission-type-auto-approve, Claude + Kimi). By default
# (without the flag) the key is read-only — this branch does not touch `gh repo deploy-key add`
# without -w/--allow-write, that case stays an ordinary interactive approve.
# The same residual as push --delete above: a whole-command grep, not
# git_segment-isolated per-invocation — it does not catch variable obfuscation.
if matches "$CMD_EXEC" -E '\bgh[[:space:]]+repo[[:space:]]+deploy-key[[:space:]]+add\b' \
  && matches "$CMD_EXEC" -E -- '(^|[[:space:]"'"'"'])(-w|--allow-write)([[:space:]"'"'"'=]|$)'; then
  block "gh repo deploy-key add с -w/--allow-write запрещён — добавляет ключ с правом записи в репозиторий (необратимое расширение доступа). Разовая необходимость: CC_ALLOW_DESTRUCTIVE_INPUT=1 из реального шелла пилота."
fi

# iwe-commit-isolated.sh must be the only command in a Bash call.
# The allow rule in settings.json matches by the path prefix of this script
# with a trailing `:*` — without such a tail the rule cannot be reused (different
# WPs, different worktree paths on every call), but with it the rule just as readily
# matches `&& anything-else`, because the permission matcher is a text
# prefix, not a shell-grammar parser (WP-544, peer session
# 2026-09-04-16-wp544-permission-type-auto-approve, Claude + Kimi).
#
# The check repeats the condition under which that rule fires at all:
# the call STARTS with the path to the wrapper. The previous variant counted any
# mention of the name in the segment text as a hit, so `find ... -name
# iwe-commit-isolated.sh | head` was blocked as "wrapper plus extra
# commands" — a name in the argument of someone else's command does not launch the wrapper and does not match
# the allow rule (WP-545, 06.09: the third case of the same kind in this
# file, found live by this very hook).
ISOLATED_COMMIT_ANALYSIS=$(shell_segment_stats "iwe-commit-isolated\.sh")
ISOLATED_COMMIT_TOTAL_SEGMENTS=$(echo "$ISOLATED_COMMIT_ANALYSIS" | awk '{print $1}')
ISOLATED_COMMIT_WRAPPER_HITS=$(echo "$ISOLATED_COMMIT_ANALYSIS" | awk '{print $2}')
if [ "${ISOLATED_COMMIT_WRAPPER_HITS:-0}" -gt 0 ] && [ "${ISOLATED_COMMIT_TOTAL_SEGMENTS:-0}" -gt 1 ]; then
  block "iwe-commit-isolated.sh обязан быть единственной командой в вызове — обнаружены другие сегменты той же compound-команды (после ; & | или в скобках/backtick). Раздели на отдельные Bash-вызовы."
fi

# Not forbidden, but not for silent approval either: ask the person (issue #1568). Emitted last,
# after every block above has had its say.
if [ -n "${ASK_REASON:-}" ]; then
  DG_NEW_ASKED=1
  jq -n --arg reason "$ASK_REASON" \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "ask", permissionDecisionReason: $reason}}' \
    || fail_check "jq, ответ с запросом"
fi

exit 0
