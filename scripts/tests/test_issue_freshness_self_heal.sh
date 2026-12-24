#!/usr/bin/env bash
# Finding N4 of the 0.43.2 rc.1 macOS check (WP-529): step 1.3 of day-open-pipeline.sh
# ("Input freshness self-heal") compared the origin blob with the working file through
# command substitution, which strips the last newline. A file that already matched origin
# looked stale and was rewritten WITHOUT its final newline, every morning.
#
# This runs the real loop of both shipped copies in a throwaway repository with an "origin":
#   1. a working file equal to origin stays untouched (same bytes, same inode content, "already fresh");
#   2. a stale working file becomes the origin blob byte for byte, final newline included;
#   3. an unreadable origin ref is skipped and leaves the file alone.
# Temp-only, no network. Bash 3.2 compatible.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
FAILS=0
ok()   { echo "  PASS: $1"; }
fail() { echo "  FAIL: $1" >&2; FAILS=$((FAILS + 1)); }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

for rel in scripts/day-open-pipeline.sh seed/strategy/scripts/day-open-pipeline.sh; do
  echo "== $rel"
  LOOP="$TMP/loop.sh"
  sed -n '/^for _f_rel in current\/priorities.yaml/,/^done$/p' "$ROOT/$rel" > "$LOOP"
  grep -q '^done$' "$LOOP" || { fail "$rel: freshness loop not found"; continue; }

  R="$TMP/$(echo "$rel" | tr '/' '_')"
  mkdir -p "$R"
  git init -q --bare "$R/origin.git"
  git clone -q "$R/origin.git" "$R/gov" 2>/dev/null
  mkdir -p "$R/gov/current" "$R/gov/docs"
  printf 'week: W50\n\n' > "$R/gov/current/priorities.yaml"      # two trailing newlines on purpose
  printf '| 1 | WP |\n' > "$R/gov/docs/WP-REGISTRY.md"
  git -C "$R/gov" add -- current/priorities.yaml docs/WP-REGISTRY.md
  git -C "$R/gov" commit -q -m seed
  git -C "$R/gov" branch -M main
  git -C "$R/gov" push -q origin main 2>/dev/null
  git -C "$R/gov" fetch -q origin

  run_loop() {  # <branch> -> prints the loop output
    DS_STRATEGY="$R/gov" GOV_BRANCH="$1" bash "$LOOP" 2>&1
  }

  before=$(cksum < "$R/gov/current/priorities.yaml")
  out=$(run_loop main)
  after=$(cksum < "$R/gov/current/priorities.yaml")
  if [ "$before" = "$after" ] && printf '%s' "$out" | grep -qF 'already fresh: current/priorities.yaml'; then
    ok "a working file equal to origin is left as it was (final newlines kept)"
  else
    fail "a matching file was rewritten or misreported: $out"
  fi

  printf 'week: STALE\n' > "$R/gov/current/priorities.yaml"
  out=$(run_loop main)
  if cmp -s "$R/gov/current/priorities.yaml" <(git -C "$R/gov" show origin/main:current/priorities.yaml) \
     && printf '%s' "$out" | grep -qF 'refreshed from origin/main (local was stale): current/priorities.yaml'; then
    ok "a stale file becomes the origin blob byte for byte"
  else
    fail "stale file not restored exactly: $out"
  fi

  # issue #1917: --probe reports a stale input but leaves the tree exactly as it was,
  # tracked files and untracked ones alike.
  printf 'week: STALE\n' > "$R/gov/current/priorities.yaml"
  git -C "$R/gov" commit -q -am "local stale commit"
  status_before=$(git -C "$R/gov" status --porcelain --untracked-files=all)
  out=$(DS_STRATEGY="$R/gov" GOV_BRANCH=main PROBE=true bash "$LOOP" 2>&1)
  status_after=$(git -C "$R/gov" status --porcelain --untracked-files=all)
  if [ "$(cat "$R/gov/current/priorities.yaml")" = "week: STALE" ] && [ -z "$status_before" ] && [ -z "$status_after" ] \
     && printf '%s' "$out" | grep -qF 'would refresh from origin/main (probe: not written, this probe plans from the stale local copy): current/priorities.yaml'; then
    ok "--probe reports a stale input and writes nothing (#1917)"
  else
    fail "--probe touched the tree or did not report: before=[$status_before] after=[$status_after] out=$out"
  fi
  git -C "$R/gov" reset -q --hard origin/main

  printf 'keep me\n' > "$R/gov/docs/WP-REGISTRY.md"
  out=$(run_loop no-such-branch)
  if [ "$(cat "$R/gov/docs/WP-REGISTRY.md")" = "keep me" ] && printf '%s' "$out" | grep -qF 'skipped (origin/no-such-branch unreadable'; then
    ok "an unreadable origin ref is skipped and the file stays"
  else
    fail "unreadable origin was not skipped cleanly: $out"
  fi
done

echo
if [ "$FAILS" -eq 0 ]; then echo "PASS: input freshness self-heal (N4, WP-529)"; else echo "FAILED: $FAILS check(s)" >&2; exit 1; fi
