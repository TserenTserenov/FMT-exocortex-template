#!/usr/bin/env bash
# WP-592 F6: setup/install-codex-memory.sh lets Codex write into the memory folder it shares
# with Claude Code. The person runs it when switching to Codex.
#   S  on a real setup.sh --core install: setup itself opens nothing; the command adds one
#      writable root and nothing else; a repeated command and a repeated setup change nothing.
#   C  what the command must leave closed, and when it takes its own section back.
#
# Usage: bash scripts/tests/test_codex_memory_access.sh   (KEEP=1 keeps the temp dir)
set -uo pipefail
case "${1:-}" in
    -h|--help) echo "usage: bash $0   (one real setup.sh --core run into a temp workspace)"; exit 0 ;;
esac

TEMPLATE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
GRANT="$TEMPLATE_DIR/setup/install-codex-memory.sh"
CONFIG=.codex/config.toml
TEST_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/iwe-codex-memory.XXXXXX") && TEST_ROOT=$(cd "$TEST_ROOT" && pwd -P) \
    && [ -n "$TEST_ROOT" ] || { echo "cannot create a temp dir" >&2; exit 1; }
PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); echo "  ✅ PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  ❌ FAIL: $1" >&2; }
# check NAME CMD [ARG...] — CMD's exit status decides.
check() { local name="$1"; shift; if "$@"; then ok "$name"; else bad "$name"; fi; }

# shellcheck disable=SC2329  # invoked by the trap below
cleanup() { local rc=$?; [ "${KEEP:-0}" = "1" ] || rm -rf "${TEST_ROOT:?}"; exit "$rc"; }
trap cleanup EXIT INT TERM

root_line() { printf 'writable_roots = ["%s"]' "$1"; }
has_root() { grep -qxF "$(root_line "$2")" "$1"; }
sections() { grep -c '^\[sandbox_workspace_write\]$' "$1"; }
# run_grant HOME WORKSPACE LOG — a clean environment: no CODEX_HOME or HOME of this machine.
run_grant() { env -i HOME="$1" PATH="$PATH" "$BASH" "$GRANT" --workspace "$2" >"$3" 2>&1; }
# toml_grants FILE PATH — FILE parses and names PATH as its only writable root.
toml_grants() {
    python3 -c '
import sys, tomllib
data = tomllib.load(open(sys.argv[1], "rb"))
assert data["sandbox_workspace_write"]["writable_roots"] == [sys.argv[2]]
assert data["shell_environment_policy"]["set"]["IWE_AGENT"] == "codex"
' "$1" "$2"
}
check_toml() {
    if python3 -c 'import tomllib' 2>/dev/null; then check "$1" toml_grants "$2" "$3"
    else echo "  -- SKIP: $1 (no tomllib in $(python3 -V 2>&1))"; fi
}

echo "== S: a real setup.sh --core =="
S="$TEST_ROOT/s"
mkdir -p "$S/workspace" "$S/home" "$S/tmp"
run_setup() {
    env -i HOME="$S/home" PATH="$PATH" TMPDIR="$S/tmp" LANG=en_US.UTF-8 SETUP_CI=1 \
        GITHUB_USER=memory-test WORKSPACE_DIR="$S/workspace" GOVERNANCE_REPO=DS-strategy \
        GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid \
        "$BASH" "$TEMPLATE_DIR/setup.sh" --core > "$1" 2>&1
}
run_setup "$S/setup1.log"
[ -f "$S/workspace/$CONFIG" ] || { echo "FATAL: setup did not deliver $CONFIG" >&2; tail -20 "$S/setup1.log" >&2; exit 2; }
check "setup alone does not widen the Codex sandbox" cmp -s "$TEMPLATE_DIR/$CONFIG" "$S/workspace/$CONFIG"
MEMORY=$(cd "$S/workspace/memory" && pwd -P)
check "the command succeeds" run_grant "$S/home" "$S/workspace" "$S/grant1.log"
check "it names the memory folder" has_root "$S/workspace/$CONFIG" "$MEMORY"
check "and leaves the template's lines as they were" \
    cmp -s "$TEMPLATE_DIR/$CONFIG" <(head -n "$(awk 'END { print NR }' "$TEMPLATE_DIR/$CONFIG")" "$S/workspace/$CONFIG")
check_toml "the file is valid TOML with this writable root" "$S/workspace/$CONFIG" "$MEMORY"
cp "$S/workspace/$CONFIG" "$S/after-grant"
run_grant "$S/home" "$S/workspace" "$S/grant2.log"
check "a repeated command keeps the file byte for byte" cmp -s "$S/after-grant" "$S/workspace/$CONFIG"
run_setup "$S/setup2.log"
check "a repeated setup keeps the file byte for byte" cmp -s "$S/after-grant" "$S/workspace/$CONFIG"

echo "== C: what stays closed =="
# new_case NAME [MEMORY_REL] — workspace with the template config and a memory link leading to
# $C/MEMORY_REL (default: the layout setup.sh makes).
new_case() {
    C="$TEST_ROOT/c/$1"
    M="$C/${2:-home/.claude/projects/p/memory}"
    mkdir -p "$C/workspace/.codex" "$C/home/.codex" "$M"
    : > "$M/MEMORY.md"
    ln -s "$M" "$C/workspace/memory"
    cp "$TEMPLATE_DIR/$CONFIG" "$C/workspace/$CONFIG"
}
# refused NAME — the command fails and the project config stays byte for byte.
refused() {
    cp -L "$C/workspace/$CONFIG" "$C/before"
    if run_grant "$C/home" "$C/workspace" "$C/log"; then bad "$1: exit 0"; return; fi
    check "$1" cmp -s "$C/before" "$C/workspace/$CONFIG"
}

new_case foreign-target notes-vault
refused "a link to a folder that is not Claude Code memory stays closed"
check "and the lines to add are printed" grep -qF "$(root_line "$M")" "$C/log"

new_case home-target home
refused "a link to the home folder stays closed"

new_case own-sandbox
printf '[sandbox_workspace_write]\nnetwork_access = true\n' >> "$C/workspace/$CONFIG"
refused "a config with the user's sandbox settings stays"
check "and the advice does not offer a second section" test "$(grep -c '^ *\[sandbox_workspace_write\]$' "$C/log")" = 0

new_case path-elsewhere
printf '[mcp_servers.m]\nargs = ["--dir", "%s"]\n[sandbox_workspace_write]\nwritable_roots = ["/opt/own"]\n' "$M" >> "$C/workspace/$CONFIG"
refused "the memory path in an unrelated key is no success"
check "and no second section is offered" test "$(grep -c '^ *\[sandbox_workspace_write\]$' "$C/log")" = 0

new_case section-added-later
run_grant "$C/home" "$C/workspace" "$C/log"
printf '[sandbox_workspace_write]\nnetwork_access = true\n' >> "$C/workspace/$CONFIG"
if run_grant "$C/home" "$C/workspace" "$C/log"; then bad "own section added later: exit 0"; fi
check "our section leaves a file where the user added their own one" \
    cmp -s <(cat "$TEMPLATE_DIR/$CONFIG"; printf '[sandbox_workspace_write]\nnetwork_access = true\n') "$C/workspace/$CONFIG"

new_case codex-home
mkdir -p "$C/elsewhere"
printf '[sandbox_workspace_write]\nwritable_roots = ["/opt/own"]\n' > "$C/elsewhere/config.toml"
if env -i HOME="$C/home" CODEX_HOME="$C/elsewhere" PATH="$PATH" "$BASH" "$GRANT" --workspace "$C/workspace" >"$C/log" 2>&1
then bad "CODEX_HOME list: exit 0"
else check "the list of a moved Codex home is seen" cmp -s "$TEMPLATE_DIR/$CONFIG" "$C/workspace/$CONFIG"; fi

new_case lines-after
run_grant "$C/home" "$C/workspace" "$C/log"
printf '[mcp_servers.mine]\ncommand = "true"\n' >> "$C/workspace/$CONFIG"
printf '[sandbox_workspace_write]\nwritable_roots = ["/opt/own"]\n' > "$C/home/.codex/config.toml"
run_grant "$C/home" "$C/workspace" "$C/log"
check "taking the section back keeps the lines the user added after it" \
    cmp -s <(cat "$TEMPLATE_DIR/$CONFIG"; printf '[mcp_servers.mine]\ncommand = "true"\n') "$C/workspace/$CONFIG"

new_case commented
printf '# writable_roots = ["%s"]\n' "$M" > "$C/home/.codex/config.toml"
check "a commented list in the user config is no list" run_grant "$C/home" "$C/workspace" "$C/log"
check "so the section is written" has_root "$C/workspace/$CONFIG" "$M"

new_case user-list
printf '[sandbox_workspace_write]\nwritable_roots = ["/opt/own"]\n' > "$C/home/.codex/config.toml"
refused "the user's own list is not replaced by ours"
check "the output points at the user config" grep -qF "$C/home/.codex/config.toml" "$C/log"

new_case list-added-later
run_grant "$C/home" "$C/workspace" "$C/log"
printf '[sandbox_workspace_write]\nwritable_roots = ["/opt/own"]\n' > "$C/home/.codex/config.toml"
run_grant "$C/home" "$C/workspace" "$C/log"
check "a list added later makes the command take its section back" cmp -s "$TEMPLATE_DIR/$CONFIG" "$C/workspace/$CONFIG"

new_case linked-config
mv "$C/workspace/$CONFIG" "$C/own-config.toml"
ln -s "$C/own-config.toml" "$C/workspace/$CONFIG"
refused "a linked config stays"
check "the link stays a link" test -L "$C/workspace/$CONFIG"

new_case linked-folder
mv "$C/workspace/.codex" "$C/own-codex"
ln -s "$C/own-codex" "$C/workspace/.codex"
refused "a linked .codex folder stays"

new_case inside
rm "$C/workspace/memory"
mkdir "$C/workspace/memory"
: > "$C/workspace/memory/MEMORY.md"
check "memory inside the workspace needs nothing" run_grant "$C/home" "$C/workspace" "$C/log"
check "and nothing is written" cmp -s "$TEMPLATE_DIR/$CONFIG" "$C/workspace/$CONFIG"

new_case no-index
rm "$M/MEMORY.md"
refused "a folder without MEMORY.md stays closed"

new_case newline-in-path "$(printf 'home/.claude/projects/a\nb/memory')"
refused "a line break in the path does not reach the config"

new_case odd-names 'home dir/память [x]/.claude/projects/p/memory'
check "spaces and Cyrillic in the path are fine" run_grant "$C/home" "$C/workspace" "$C/log"
check_toml "and the file stays valid TOML" "$C/workspace/$CONFIG" "$M"

new_case moved
run_grant "$C/home" "$C/workspace" "$C/log"
mv "$C/home/.claude/projects/p" "$C/home/.claude/projects/q"
rm "$C/workspace/memory"
ln -s "$C/home/.claude/projects/q/memory" "$C/workspace/memory"
run_grant "$C/home" "$C/workspace" "$C/log"
check "a moved memory folder replaces the old path" has_root "$C/workspace/$CONFIG" "$C/home/.claude/projects/q/memory"
check "with one section, not two" test "$(sections "$C/workspace/$CONFIG")" = 1

echo ""
echo "Result: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
