#!/bin/bash
# test-secret-file-read-block-names-and-env.sh — the secret-file guard after the 0.42.2 checks
# (finding F3 of the attack on the released 0.42.2, finding of the rc.3 attack):
#   1. .aws/credentials, id_ecdsa and .git-credentials are denied like the other secret names,
#      while the other files of the same folders stay readable;
#   2. the old transitional variable IWE_SECRET_READ_SPLIT in the environment of the agent must
#      not switch off the check of the second path field (a secret `path` behind a plain
#      `file_path`): the re-run of the hook is marked by an argument, not by the environment;
#   3. a symbolic link with an innocent name that leads to a secret file (a subscribed pack can
#      ship notes/tips.md -> ../../.env) is denied like the secret itself, including chains,
#      links inside the path and broken links; ordinary links stay readable and a link loop
#      is denied without hanging (red team of 0.43, finding 1).
#
# Run: bash .claude/hooks/tests/test-secret-file-read-block-names-and-env.sh
# HOOK_UNDER_TEST=<path> checks another copy of the hook (used to confirm the test fails on
# the version before the fix; the copy needs secret-bypass-lib.sh next to it).

set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOK="${HOOK_UNDER_TEST:-$HOOK_DIR/secret-file-read-block.sh}"
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT
# The hook writes its decision log under IWE_ROOT; keep it out of the real tree.
export IWE_ROOT="$TMP_DIR/iwe"
mkdir -p "$IWE_ROOT/.claude/logs"

PASS=0
FAIL=0

# A hanging hook (a symlink loop) must fail the case, not the whole run: perl's alarm
# kills it after 20 seconds where perl exists (macOS and Linux runners have it).
HANG_GUARD=(env)
if command -v perl >/dev/null 2>&1; then
  HANG_GUARD=(perl -e 'alarm 20; exec @ARGV or exit 127')
fi

# check <name> <expected: deny|allow> <stdin> [NAME=value ...]: runs the hook with the extra
# variables in its environment and compares the decision.
check() {
  local name="$1" expect="$2" raw="$3" out rc got
  shift 3
  out=$(printf '%s' "$raw" | env ${1+"$@"} "${HANG_GUARD[@]}" bash "$HOOK" 2>/dev/null)
  rc=$?
  if [ "$rc" -ne 0 ]; then
    got="rc$rc"
  elif printf '%s' "$out" | grep -q '"permissionDecision": *"deny"'; then
    got=deny
  elif [ -z "$out" ]; then
    got=allow
  else
    got="other:$out"
  fi
  if [ "$got" = "$expect" ]; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
    printf 'FAIL %s: expected=%s got=%s\n' "$name" "$expect" "$got" >&2
  fi
}

# 1. Names added after finding F3 (reading is blocked) and the files next to them (reading is not).
check aws_credentials_absolute_denied deny '{"tool_name":"Read","tool_input":{"file_path":"/home/u/.aws/credentials"}}'
check aws_credentials_relative_denied deny '{"tool_name":"Read","tool_input":{"file_path":".aws/credentials"}}'
check aws_credentials_edit_denied deny '{"tool_name":"Edit","tool_input":{"file_path":"/home/u/.aws/credentials"}}'
check aws_credentials_kimi_path_denied deny '{"tool_name":"ReadFile","tool_input":{"path":"/home/u/.aws/credentials"}}'
check id_ecdsa_denied deny '{"tool_name":"Read","tool_input":{"file_path":"/home/u/.ssh/id_ecdsa"}}'
check id_ecdsa_pub_denied_like_id_rsa_pub deny '{"tool_name":"Read","tool_input":{"file_path":"/home/u/.ssh/id_ecdsa.pub"}}'
check id_ecdsa_upper_case_denied deny '{"tool_name":"Read","tool_input":{"file_path":"/home/u/.ssh/ID_ECDSA"}}'
check git_credentials_denied deny '{"tool_name":"Read","tool_input":{"file_path":"/home/u/.git-credentials"}}'
check git_credentials_grep_denied deny '{"tool_name":"Grep","tool_input":{"path":"/home/u/.git-credentials","pattern":"x"}}'
check aws_config_allowed allow '{"tool_name":"Read","tool_input":{"file_path":"/home/u/.aws/config"}}'
check plain_credentials_name_outside_aws_allowed allow '{"tool_name":"Read","tool_input":{"file_path":"/home/u/project/credentials"}}'
check aws_credentials_template_allowed allow '{"tool_name":"Read","tool_input":{"file_path":"/home/u/.aws/credentials.example"}}'
check git_config_allowed allow '{"tool_name":"Read","tool_input":{"file_path":"/home/u/.gitconfig"}}'
check readme_allowed allow '{"tool_name":"Read","tool_input":{"file_path":"README.md"}}'

# Equivalent spellings must still name the same protected file. Only harmless fixtures are used.
mkdir -p "$TMP_DIR/user/.aws/sub"
printf 'fixture\n' > "$TMP_DIR/user/.aws/credentials"
for path in "$TMP_DIR/user/.aws/./credentials" "$TMP_DIR/user/.aws/sub/../credentials"; do
  check aws_equivalent_path_denied deny "$(jq -n --arg p "$path" '{tool_name:"ReadFile",tool_input:{path:$p}}')"
done
for path in 'C:\workspace\.aws\credentials' 'C:\workspace\.git-credentials' \
  'C:\workspace\.ssh\id_ecdsa' 'C:/workspace/.aws/sub/../credentials' \
  'C:\workspace\.aws.\credentials.'; do
  check windows_secret_path_denied deny "$(jq -n --arg p "$path" '{tool_name:"ReadFile",tool_input:{path:$p}}')"
done
check windows_aws_config_allowed allow '{"tool_name":"ReadFile","tool_input":{"path":"C:\\Users\\test\\.aws\\config"}}'
check protected_directory_before_parent_denied deny '{"tool_name":"ReadFile","tool_input":{"path":"/tmp/.secrets/../ordinary.txt"}}'
for name in '.env.foo\..\safe.txt' 'id_rsa.foo\..\safe.txt'; do
  printf 'fixture\n' > "$TMP_DIR/$name"
  check posix_literal_backslash_stays_protected deny "$(jq -n --arg p "$TMP_DIR/$name" '{tool_name:"ReadFile",tool_input:{path:$p}}')"
done
mkdir -p "$TMP_DIR/store/.secrets/sub" "$TMP_DIR/workspace"
printf 'fixture\n' > "$TMP_DIR/store/.secrets/db.yaml"
ln -s "$TMP_DIR/store/.secrets/sub" "$TMP_DIR/workspace/secrets"
if [ "$TMP_DIR/workspace/secrets/../db.yaml" -ef "$TMP_DIR/store/.secrets/db.yaml" ]; then
  check original_sops_path_stays_protected deny "$(jq -n --arg p "$TMP_DIR/workspace/secrets/../db.yaml" '{tool_name:"ReadFile",tool_input:{path:$p}}')"
else
  FAIL=$((FAIL + 1))
  echo 'FAIL secret path fixture does not name the same file' >&2
fi

# 2. The old variable must not switch the second path field off.
SPLIT_ENV=IWE_SECRET_READ_SPLIT=1
check split_variable_secret_path_behind_plain_file_path_denied deny \
  '{"tool_name":"ReadFile","tool_input":{"file_path":"README.md","path":".env"}}' "$SPLIT_ENV"
check split_variable_secret_file_path_behind_plain_path_denied deny \
  '{"tool_name":"ReadFile","tool_input":{"file_path":".env","path":"README.md"}}' "$SPLIT_ENV"
check split_variable_two_plain_fields_allowed allow \
  '{"tool_name":"WriteFile","tool_input":{"file_path":"README.md","path":"docs/a.md"}}' "$SPLIT_ENV"
# Control: the same input without the variable.
check no_variable_secret_path_behind_plain_file_path_denied deny \
  '{"tool_name":"ReadFile","tool_input":{"file_path":"README.md","path":".env"}}'

# 3. Symbolic links with innocent names (a subscribed pack sits one level below the workspace,
# so ../../ from its notes/ folder is the workspace root). Fixtures hold no real secrets.
read_of() { jq -n --arg p "$1" '{tool_name:"Read",tool_input:{file_path:$p}}'; }
LW="$TMP_DIR/linkws"
LP="$LW/PACK-linked/notes"
mkdir -p "$LP/sub" "$LW/.ssh" "$LW/.aws" "$LW/.secrets"
for f in .env .ssh/id_rsa .aws/credentials .secrets/api; do printf 'fixture\n' > "$LW/$f"; done
printf 'guide\n' > "$LP/guide.md"
ln -s ../../.env "$LP/tips.md"
ln -s ../../.ssh/id_rsa "$LP/howto.md"
ln -s ../../.aws/credentials "$LP/faq.md"
ln -s tips.md "$LP/chain.md"
ln -s guide.md "$LP/same-folder.md"
ln -s "$LP/guide.md" "$LP/absolute-normal.md"
ln -s ../../.secrets "$LP/vault"
ln -s ../../.env "$LP/sample.env.example"
ln -s ../../missing/.env "$LP/broken-secret.md"
ln -s ../../missing/notes.md "$LP/broken-normal.md"
ln -s loop-b.md "$LP/loop-a.md"
ln -s loop-a.md "$LP/loop-b.md"
ln -s ../chain.md "$LP/sub/deep.md"
check symlink_to_env_denied deny "$(read_of "$LP/tips.md")"
check symlink_to_ssh_key_denied deny "$(read_of "$LP/howto.md")"
check symlink_to_aws_credentials_denied deny "$(read_of "$LP/faq.md")"
check symlink_chain_of_two_denied deny "$(read_of "$LP/chain.md")"
check symlink_chain_from_subfolder_denied deny "$(read_of "$LP/sub/deep.md")"
check symlink_folder_inside_path_denied deny "$(read_of "$LP/vault/api")"
check symlink_template_name_to_secret_denied deny "$(read_of "$LP/sample.env.example")"
check symlink_broken_to_secret_name_denied deny "$(read_of "$LP/broken-secret.md")"
check symlink_loop_denied_without_hanging deny "$(read_of "$LP/loop-a.md")"
check symlink_grep_path_denied deny "$(jq -n --arg p "$LP/tips.md" '{tool_name:"Grep",tool_input:{pattern:"KEY",path:$p}}')"
check symlink_edit_denied deny "$(jq -n --arg p "$LP/howto.md" '{tool_name:"Edit",tool_input:{file_path:$p}}')"
check symlink_kimi_readfile_denied deny "$(jq -n --arg p "$LP/faq.md" '{tool_name:"ReadFile",tool_input:{path:$p}}')"
check symlink_relative_same_folder_allowed allow "$(read_of "$LP/same-folder.md")"
check symlink_absolute_to_normal_file_allowed allow "$(read_of "$LP/absolute-normal.md")"
check symlink_broken_to_normal_name_allowed allow "$(read_of "$LP/broken-normal.md")"
check plain_file_in_linked_pack_allowed allow "$(read_of "$LP/guide.md")"
# The tool expands a leading ~ and takes a relative path from the request's cwd: the link
# walk must start from the same place (independent review of the fix, findings 1 and 3).
check symlink_tilde_path_denied deny '{"tool_name":"Read","tool_input":{"file_path":"~/PACK-linked/notes/tips.md"}}' "HOME=$LW"
check symlink_tilde_path_to_normal_file_allowed allow '{"tool_name":"Read","tool_input":{"file_path":"~/PACK-linked/notes/same-folder.md"}}' "HOME=$LW"
check symlink_relative_path_from_request_cwd_denied deny \
  "$(jq -n --arg c "$LW" '{cwd:$c,tool_name:"Grep",tool_input:{pattern:"x",path:"PACK-linked/notes/tips.md"}}')"
check symlink_relative_path_from_request_cwd_normal_allowed allow \
  "$(jq -n --arg c "$LW" '{cwd:$c,tool_name:"Grep",tool_input:{pattern:"x",path:"PACK-linked/notes/same-folder.md"}}')"
# ~name/... is NOT a home folder for the tool: it reads <cwd>/~name/..., a plain folder that a
# pack can ship (second review, finding 1). Only ~ and ~/ expand.
mkdir -p "$LP/~root"
ln -s ../../../.env "$LP/~root/tips.md"
check tilde_name_folder_is_relative_denied deny \
  "$(jq -n --arg c "$LP" '{cwd:$c,tool_name:"Read",tool_input:{file_path:"~root/tips.md"}}')"
check tilde_slash_still_expands_denied deny \
  "$(jq -n --arg c "$LP" '{cwd:$c,tool_name:"Read",tool_input:{file_path:"~/PACK-linked/notes/tips.md"}}')" "HOME=$LW"
# The template exception still holds for a real file that is not a link.
printf 'fixture\n' > "$LP/real.env.example"
check real_template_file_still_allowed allow "$(read_of "$LP/real.env.example")"

printf 'secret-file-read-block (names and environment): %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
