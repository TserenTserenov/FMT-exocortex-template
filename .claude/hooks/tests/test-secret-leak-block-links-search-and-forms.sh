#!/bin/bash
# test-secret-leak-block-links-search-and-forms.sh — the Bash secret guard judged only the
# text of a path and a short list of commands (WP-529: finding N3 of the rc.2 attack on 0.42.2,
# finding F3 of the attack on the released 0.42.2). These calls used to print a secret file:
#   1. a symbolic link with an innocent name (cat notes/tips.md -> ../.env);
#   2. a recursive search over a folder that holds a secret file (grep -r KEY .);
#   3. names missing from the list (.npmrc, .envrc, .aws/credentials, id_ecdsa, .git-credentials)
#      and a "template" suffix inside a secrets folder (.secrets/api.example);
#   4. command forms: diff <secret> /dev/null, while read ... done < <secret>, cp to an
#      ordinary name, python3 -c "open(<secret>)".
# Ordinary work next to secrets must stay possible, so every group has allowed neighbours.
#
# Run: bash .claude/hooks/tests/test-secret-leak-block-links-search-and-forms.sh
# HOOK_UNDER_TEST=<path> checks another copy of the hook (its library and analyzer must sit
# next to it); used to confirm that the test fails on the version before the fix.

set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOK="${HOOK_UNDER_TEST:-$HOOK_DIR/secret-leak-block.sh}"
READ_HOOK="$(dirname "$HOOK")/secret-file-read-block.sh"
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT
export IWE_ROOT="$TMP_DIR/iwe"
mkdir -p "$IWE_ROOT/.claude/logs"

PASS=0
FAIL=0

decision_of() {
  # decision_of <hook> <stdin>
  local out rc
  out=$(printf '%s' "$2" | bash "$1" 2>/dev/null)
  rc=$?
  # Matched by the shell itself: a separate program that fails to start on a loaded
  # machine would turn a denial into "allow".
  if [ "$rc" -ne 0 ]; then
    printf 'rc%s' "$rc"
  else
    case "$out" in
      *'"permissionDecision": "deny"'*) printf 'deny' ;;
      ''|*'"systemMessage"'*) printf 'allow' ;;
      *) printf 'unknown' ;;
    esac
  fi
}

report() {
  # report <name> <expected> <got>
  if [ "$2" = "$3" ]; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
    printf 'FAIL %s: expected=%s got=%s\n' "$1" "$2" "$3" >&2
  fi
}

# check <name> <expected: deny|allow> <command> [cwd]
check() {
  local payload
  payload=$(jq -n --arg c "$3" --arg d "${4:-$WS}" \
    '{hook_event_name:"PreToolUse",session_id:"t",cwd:$d,tool_name:"Bash",tool_input:{command:$c}}')
  report "$1" "$2" "$(decision_of "$HOOK" "$payload")"
}

# check_read <name> <expected> <path>
check_read() {
  report "$1" "$2" "$(decision_of "$READ_HOOK" \
    "$(jq -n --arg p "$3" --arg d "$WS" '{cwd:$d,tool_name:"Read",tool_input:{file_path:$p}}')")"
}

# Fixtures hold no real secrets.
WS="$TMP_DIR/ws"
mkdir -p "$WS/notes" "$WS/docs" "$WS/.secrets" "$WS/clean/node_modules/ca" "$WS/dir with space"
for f in .env .npmrc .envrc .secrets/api .secrets/api.example notes/guide.md docs/a.md \
  .env.example clean/readme.md clean/node_modules/ca/cacert.pem "dir with space/.env"; do
  printf 'KEY=fixture\n' > "$WS/$f"
done
ln -s ../.env "$WS/notes/tips.md"
ln -s guide.md "$WS/notes/same.md"
ln -s ../.secrets "$WS/notes/vault"
ln -s ../.env "$WS/notes/env.example"
ln -s ../missing/.env "$WS/notes/broken.md"
ln -s loop-b "$WS/notes/loop-a"
ln -s loop-a "$WS/notes/loop-b"
# Kept apart: a search over the whole workspace above must not meet these files.
EXTRA="$TMP_DIR/extra"
mkdir -p "$EXTRA/links" "$EXTRA/typed" "$WS/config/secrets"
ln -s "$WS/.env" "$EXTRA/links/tips.md"
printf '{"KEY":"fixture"}\n' > "$EXTRA/typed/credentials.json"
printf 'KEY: fixture\n' > "$EXTRA/typed/app.yaml"
printf 'KEY: fixture\n' > "$WS/config/secrets/prod.example.yaml"

# 1. Links.
check link_relative_denied deny 'cat notes/tips.md'
check link_absolute_denied deny "cat $WS/notes/tips.md"
check link_after_cd_denied deny 'cd notes && cat tips.md'
check link_after_two_cd_denied deny 'cd docs && cd ../notes && head -3 tips.md'
check link_folder_inside_path_denied deny 'cat notes/vault/api'
check link_template_name_denied deny 'cat notes/env.example'
check link_broken_to_secret_denied deny 'cat notes/broken.md'
check link_through_variable_denied deny 'F=notes/tips.md; cat "$F"'
check link_input_redirect_denied deny 'wc -l < notes/tips.md'
check link_to_plain_file_allowed allow 'cat notes/same.md'
check link_loop_does_not_hang allow 'cat notes/loop-a'
check plain_file_allowed allow 'cat notes/guide.md'
check link_listing_allowed allow 'ls -l notes/tips.md'

# 2. Recursive search.
check grep_r_dot_denied deny 'grep -r KEY .'
check grep_r_no_path_denied deny 'grep -rn KEY'
check grep_long_option_denied deny 'grep --recursive KEY .'
check grep_R_absolute_denied deny "grep -R KEY $WS"
check grep_r_pattern_option_denied deny 'grep -r -e KEY .'
check grep_r_after_cd_denied deny "cd $WS && grep -rn KEY ." "$TMP_DIR"
check grep_r_quoted_folder_denied deny 'grep -r KEY "dir with space"'
check grep_r_glob_denied deny 'grep -r KEY *' "$TMP_DIR"
check rg_hidden_denied deny 'rg --hidden KEY .'
check rg_unrestricted_denied deny 'rg -uu KEY'
check rg_secret_file_denied deny 'rg KEY .env'
check grep_r_clean_folder_allowed allow 'grep -r KEY docs'
check grep_r_names_only_allowed allow 'grep -rl KEY .'
check grep_r_count_allowed allow 'grep -rc KEY .'
check grep_r_quiet_allowed allow 'grep -rq KEY .'
check grep_r_include_allowed allow "grep -rn --include='*.md' KEY docs clean"
check grep_r_include_whole_workspace_allowed allow "grep -rn --include='*.md' KEY ."
check grep_r_exclude_allowed allow \
  "grep -rn --exclude='.env*' --exclude=.npmrc --exclude-dir=.secrets KEY ."
check grep_r_partial_exclude_denied deny "grep -rn --exclude='.env*' KEY ."
check grep_r_dependency_certificates_allowed allow 'grep -r KEY clean'
check grep_without_r_allowed allow 'grep KEY docs/a.md'
check rg_default_skips_hidden_allowed allow 'rg KEY .'
check rg_hidden_glob_exclude_allowed allow \
  "rg --hidden -g '!.env*' -g '!.npmrc' -g '!.secrets' KEY ."

# rg leaves out files ignored by git, so an ignored .env is not a reason to refuse.
git init -q "$WS/repo"
printf 'KEY=fixture\n' > "$WS/repo/.env"
check rg_hidden_untracked_secret_denied deny 'rg --hidden KEY repo'
printf '.env\n' > "$WS/repo/.gitignore"
check rg_hidden_ignored_secret_allowed allow 'rg --hidden KEY repo'
check rg_hidden_no_ignore_denied deny 'rg --hidden --no-ignore KEY repo'
check rg_braces_glob_allowed allow "rg --hidden --no-ignore -g '*.{md,txt}' KEY repo"
check grep_r_ignores_gitignore_denied deny 'grep -r KEY repo'
# A pattern that asks for the secret file is a read of it, wherever the search runs.
check grep_include_secret_unknown_folder_denied deny 'cd "$SOMEWHERE" && grep -r --include=.env KEY .'
check grep_include_secret_other_folder_denied deny "grep -r --include=.env KEY $WS/docs"
check ugrep_glob_secret_denied deny 'grep -r KEY -g .env'
check ugrep_long_glob_secret_denied deny 'grep --glob .env KEY'
check grep_exclude_unknown_folder_allowed allow 'cd "$SOMEWHERE" && grep -r --exclude=.env KEY .'
check rg_attached_glob_exclude_allowed allow "rg -g'!.env' KEY docs"
check grep_color_without_value_denied deny 'grep --color -rn KEY .'
check grep_R_follows_link_denied deny 'grep -R KEY links' "$EXTRA"
check grep_r_does_not_follow_link_allowed allow 'grep -r KEY links' "$EXTRA"
check cat_glob_reaches_link_denied deny 'cat links/*' "$EXTRA"
check head_glob_reaches_link_denied deny 'head -3 links/*.md' "$EXTRA"
check cat_glob_plain_allowed allow 'cat docs/*'
check grep_regexp_pattern_allowed allow "grep '.*KEY' docs/a.md"
# rg reads a hidden file or a file of a type when a glob or a type asks for it.
check rg_glob_secret_without_hidden_denied deny "rg -g '.env' KEY"
check rg_glob_star_env_denied deny "rg -g '*env*' KEY repo"
check rg_type_json_denied deny 'rg -t json KEY typed' "$EXTRA"
check rg_type_attached_denied deny 'rg -tjson KEY typed' "$EXTRA"
check rg_type_python_allowed allow 'rg -t py KEY .'
check rg_type_yaml_without_secret_allowed allow 'rg --type yaml KEY typed' "$EXTRA"
# One git call per folder: many ignored key files must not hold the command.
mkdir -p "$WS/repo/many"
printf '*.pem\n.env\n' > "$WS/repo/.gitignore"
for i in $(seq 1 600); do : > "$WS/repo/many/$i.pem"; done
started=$SECONDS
check rg_many_ignored_keys_allowed allow 'rg KEY repo'
report rg_many_ignored_keys_is_fast yes "$([ $((SECONDS - started)) -le 4 ] && echo yes || echo no)"
# The folder of a subshell does not leak into the next command.
check cd_in_subshell_restored_denied deny '(cd docs && ls); grep -r KEY .'
check cd_to_clean_folder_allowed allow 'cd docs && grep -r KEY .'
check cd_to_unknown_folder_allowed allow 'cd "$SOMEWHERE" && grep -r KEY .'

# 3. Names, in both guards.
for name in .npmrc .envrc /home/u/.npmrc /home/u/.aws/credentials /home/u/.ssh/id_ecdsa \
  /home/u/.git-credentials .secrets/api.example; do
  check "name_bash_denied[$name]" deny "cat $name"
  check_read "name_read_denied[$name]" deny "$name"
done
for name in .env.example .npmrc.example /home/u/.aws/config /home/u/.aws/credentials.example \
  package.json; do
  check "name_bash_allowed[$name]" allow "cat $name"
  check_read "name_read_allowed[$name]" allow "$name"
done

# 4. Command forms.
check diff_denied deny 'diff .env /dev/null'
check diff_second_operand_denied deny 'diff -u /dev/null .env'
check diff_brief_allowed allow 'diff -q .env .env.example'
check diff_plain_allowed allow 'diff docs/a.md notes/guide.md'
check sort_denied deny 'sort .env'
check while_read_denied deny 'while read -r line; do echo "$line"; done < .env'
check while_read_ifs_denied deny 'while IFS= read -r line; do printf "%s\n" "$line"; done <.env'
check for_loop_redirect_denied deny 'for i in 1 2; do read -r l; echo "$l"; done < .env'
check brace_group_redirect_denied deny '{ read -r l; echo "$l"; } < .env'
check if_block_redirect_denied deny 'if true; then read -r l; echo "$l"; fi < .env'
check while_read_plain_allowed allow 'while read -r line; do echo "$line"; done < docs/a.md'
check cp_to_plain_name_denied deny 'cp .env /tmp/x.txt'
check cp_then_read_denied deny 'cp .env x.txt && cat x.txt'
check cp_target_option_denied deny 'cp -t /tmp .secrets/api'
check mv_to_plain_name_denied deny 'mv .env notes/x.txt'
check ln_to_plain_name_denied deny 'ln -s ../.env notes/y.md'
check cp_link_source_denied deny 'cp notes/tips.md docs/tips.md'
check cp_template_to_env_allowed allow 'cp .env.example .env'
check cp_env_backup_same_protection_allowed allow 'cp .env .env.bak'
check cp_env_into_folder_allowed allow 'cp .env docs/'
check cp_plain_allowed allow 'cp docs/a.md docs/b.md'
check python_open_denied deny "python3 -c \"print(open('.env').read())\""
check python_path_read_denied deny \
  "python3 -c 'from pathlib import Path; print(Path(\".env\").read_text())'"
check python_iterate_denied deny "python3 -c \"[print(l) for l in open('.env')]\""
check node_read_denied deny "node -e \"console.log(require('fs').readFileSync('.env','utf8'))\""
check python_link_denied deny "python3 -c \"print(open('notes/tips.md').read())\""
check python_plain_allowed allow "python3 -c \"print(open('docs/a.md').read())\""
check python_exists_allowed allow "python3 -c \"import os; print(os.path.exists('.env'))\""
check node_exists_allowed allow "node -e \"console.log(require('fs').existsSync('.env'))\""
check python_load_dotenv_allowed allow "python3 -c \"from dotenv import load_dotenv; load_dotenv('.env'); import app\""
check python_dotenv_values_denied deny "python3 -c \"from dotenv import dotenv_values; print(dotenv_values('.env'))\""
check template_in_secrets_folder_bash_allowed allow 'cat config/secrets/prod.example.yaml'
check_read template_in_secrets_folder_read_allowed allow config/secrets/prod.example.yaml
check_read secrets_folder_read_denied deny config/secrets/prod.yaml

printf 'secret-leak-block (links, search, command forms): %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
