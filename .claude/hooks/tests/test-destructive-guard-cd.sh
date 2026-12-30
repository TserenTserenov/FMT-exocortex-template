#!/bin/bash
# test-destructive-guard-cd.sh — WP-616 F28, WP-529.
# A relative write after cd or pushd onto a guard file is refused: `(cd .claude/hooks && rm x)`
# named no protected path and passed. The refusal of a top-level cd itself is not changed, so every
# case runs in a subshell or uses pushd.
#
# Fixture command strings are fed as JSON `tool_input.command`, never run.
#
# Run: bash .claude/hooks/tests/test-destructive-guard-cd.sh

set -uo pipefail

HOOK="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/destructive-guard.sh"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)"
TMP_DIR=$(mktemp -d)
PASS=0
FAIL=0
trap 'rm -rf "$TMP_DIR"' EXIT

# judge $1=desc $2=want $3=cwd of the call, empty: none $4=command
# want: pass, ask, block (refused by this comparison), crowded (too many folders to compare),
# cd-refusal (a top-level cd). Any other refusal, a broken check included, is `other-refusal`.
judge() {
  local desc="$1" want="$2" cwd="$3" cmd="$4" input rc got err="$TMP_DIR/err" out="$TMP_DIR/out"
  input=$(jq -n --arg c "$cmd" --arg d "$cwd" '{tool_input: {command: $c}} + (if $d == "" then {} else {cwd: $d} end)')
  printf '%s' "$input" | CLAUDE_PROJECT_DIR="$ROOT" bash "$HOOK" >"$out" 2>"$err"
  rc=$?
  case "$rc" in
    0) if grep -q '"permissionDecision": *"ask"' "$out"; then got=ask; else got=pass; fi ;;
    2) if grep -q 'верхнеуровневый cd' "$err"; then got=cd-refusal
       elif grep -q 'по относительному пути после cd' "$err"; then got=block
       elif grep -q 'слишком много cd' "$err"; then got=crowded
       else got=other-refusal; fi ;;
    *) got="exit $rc" ;;
  esac
  if [ "$got" = "$want" ]; then
    PASS=$((PASS+1))
  else
    FAIL=$((FAIL+1))
    echo "FAIL: $desc (ожидалось $want, получено $got)"
    echo "  $(cat "$err" "$out")"
  fi
}
check() { judge "$1" "$2" "$ROOT" "$3"; }

# === relative writes after a change of folder ===
check "redirect in the hooks folder" block '(cd .claude/hooks && echo x > destructive-guard.sh)'
check "append" block '(cd .claude/hooks && echo x >> y.sh)'
check "rm" block '(cd .claude/hooks; rm secret-guard.sh)'
check "cp" block '(cd .claude/hooks && cp /tmp/x destructive-guard.sh)'
check "mv" block '(cd .claude/hooks && mv /tmp/x destructive-guard.sh)'
check "tee" block '(cd .claude/hooks && tee x.sh < /tmp/x)'
check "sed -i on settings.json" block '(cd .claude && sed -i "" s/a/b/ settings.json)'
check "the hooks folder itself" block '(cd .claude && mv hooks /tmp/h)'
check "absolute folder" block "(cd $ROOT/.claude/hooks && rm x.sh)"
check "quoted folder" block '(cd "./.claude//hooks" && rm x.sh)'
check "folder with a space" block '(cd "my dir/.claude/hooks" && rm x.sh)'
check "folder pattern" block '(cd .claude/h* && rm x.sh)'
check "back up from a subfolder" block '(cd .claude/hooks/tests && rm ../x.sh)'
check "pushd" block 'pushd .claude/hooks; rm x.sh'
check "two steps" block '(cd .claude && (cd hooks && rm x.sh))'
check "folder in a variable of the call" block 'H=.claude/hooks; (cd "$H" && rm x.sh)'
check "folder built from a variable" block "R=$ROOT; (cd \${R}/.claude/hooks && echo x > y.sh)"
check "folder from a loop" block 'for d in skills hooks; do (cd .claude/$d && rm x.sh); done'
check "the last word of a long loop" block "for d in $(seq -s ' ' 40) hooks; do (cd .claude/\$d && rm x.sh); done"
check "unquoted substitution before the folder" block '(cd $(git rev-parse --show-toplevel)/.claude/hooks && rm x.sh)'
check "unquoted backquotes before the folder" block '(cd `pwd`/.claude/hooks && echo x > y.sh)'
check "PWD in the target" block '(cd .claude/hooks && echo x > "$PWD/y.sh")'
check "quoted pwd in the target" block '(cd .claude/hooks && echo x > "$(pwd)/y.sh")'
check "quoted pwd in an operand" block '(cd .claude/hooks && rm "$(pwd)/x.sh")'
check "~+ in the target" block '(cd .claude/hooks && echo x > ~+/y.sh)'
check "cd inside the target" block 'echo x > "$(cd .claude/hooks && pwd)/y.sh"'
check "cd inside an operand" block 'rm "$(cd .claude/hooks && pwd)/x.sh"'
check "chdir of zsh" block '(chdir .claude/hooks && rm x.sh)'
check "unquoted substitution in an assignment" block 'R=$(git rev-parse --show-toplevel)/.claude; (cd "$R/hooks" && rm x.sh)'
check "appended variable" block 'H=.claude; H+=/hooks; (cd $H && rm x.sh)'
check "expansion with a default" block 'H=.claude/hooks; (cd ${H:-.} && rm x.sh)'
check "folder in the default itself" block '(cd "${H:-.claude/hooks}" && rm x.sh)'
check "assignment by default" block ': ${H:=.claude/hooks}; (cd $H && rm x.sh)'
check "array" block 'A=(.claude/hooks); (cd ${A[0]} && rm x.sh)'
check "known variable after an unknown one" block 'H=.claude/hooks; (cd "$UNKNOWN/$H" && rm x.sh)'
check "variable assigned after a substitution" block 'X=$(date); H=.claude/hooks; (cd "$H" && rm x.sh)'
check "variable assigned after a pipe" block 'ls | wc -l; H=.claude/hooks; (cd "$H" && rm x.sh)'
check "variable assigned after &&" block 'true && H=.claude/hooks && (cd "$H" && rm x.sh)'
check "variable assigned after mkdir" block 'mkdir -p /tmp/x && D=.claude/hooks && (cd $D && echo x > y.sh)'
check "variable assigned after a subshell" block '(echo start); H=.claude/hooks; (cd "$H" && rm x.sh)'
check "a part of the folder after a substitution" block 'R=$(git rev-parse --show-toplevel); H=hooks; (cd "$R/.claude/$H" && rm x.sh)'
check "a variable step, then a plain one" block 'true && A=.claude && (cd $A && (cd hooks && rm x.sh))'
check "a plain step, then a variable one" block 'true && B=hooks && (cd .claude && (cd $B && rm x.sh))'
check "variable inside bash -c after a pipe" block "ls | wc -l; bash -c 'H=.claude/hooks; cd \"\$H\" && rm x.sh'"
check "PWD in a variable" block '(cd .claude/hooks && D=$PWD && rm $D/x.sh)'
check "pwd in a variable" block '(cd .claude/hooks && P=$(pwd) && echo x > "$P/y.sh")'
check "cd inside the value of a variable" block 'D="$(cd .claude/hooks && pwd)"; rm "$D/x.sh"'
check "cd inside an unquoted value" block 'D=$(cd .claude/hooks && pwd); rm $D/x.sh'
check "cd inside a substitution with an option" block 'rm "$(cd -P .claude/hooks; pwd)/x.sh"'
check "pwd with an option" block 'rm "$(cd .claude/hooks && pwd -P)/x.sh"'
check "cd inside a substitution after --" block 'rm "$(cd -- .claude/hooks && pwd)/x.sh"'
check "builtin cd inside a substitution" block 'rm "$(builtin cd .claude/hooks && pwd)/x.sh"'
check "cd inside backquotes" block 'rm "`cd .claude/hooks && pwd`/x.sh"'
check "nested substitutions before the folder" block '(cd "$(dirname "$(dirname "$(pwd)")")/.claude/hooks" && rm x.sh)'
check "file name in a variable" block 'F=x.sh; (cd .claude/hooks && echo x > $F)'
check "file name from a loop" block '(cd .claude/hooks; for f in *.sh; do : > "$f"; done)'
check "absolute file name in a variable" pass 'F=/tmp/x.txt; (cd .claude/hooks && ls > $F)'
check "temporary folder in a variable" pass 'T=$(mktemp -d); (cd .claude/hooks && cp x.sh "$T/copy.sh")'
check "bash -c" block 'bash -c "cd .claude/hooks && rm x.sh"'
check "Codex wiring" block '(cd .codex && echo x > hooks.json)'
judge "the call starts in the hooks folder" block "$ROOT/.claude/hooks" 'rm x.sh'
judge "a call without its folder" block "" '(cd .claude/hooks && rm x.sh)'

# === a row of folders broken by an absolute step ===
# pushd, because `; cd` is refused as a top-level cd before the targets are compared.
check "back after a subshell elsewhere" block 'pushd .claude; (cd /tmp && ls); pushd hooks; rm x.sh'
check "back by popd" block 'pushd .claude; pushd /tmp; popd; pushd hooks; rm x.sh'
check "from a neighbour folder" block 'pushd .claude/skills; (cd /tmp && ls); pushd ../hooks; rm x.sh'
check "one step up after the break" block 'pushd .claude/skills; (cd /tmp && ls); pushd ..; pushd hooks; rm x.sh'
check "two steps up after popd" block 'pushd .claude/skills/a; pushd /tmp; popd; pushd ..; pushd ..; pushd bin; echo x > y'
check "down after the break, then up" block 'pushd .claude/skills; (cd /tmp && ls); pushd a; pushd ../../hooks; rm x.sh'
check "down and up onto settings.json" block 'pushd .claude/skills; (cd /tmp && ls); pushd a; pushd ../..; rm settings.json'
check "the same in .codex" block 'pushd .codex/x; (cd /tmp && ls); pushd y; pushd ../../hooks; rm x.sh'
check "a folder spelled with .." block 'pushd .claude/skills/..; (cd /tmp && ls); pushd hooks; rm x.sh'
check "CDPATH" block 'CDPATH=.claude; pushd hooks && rm x.sh'
check "CDPATH in a variable" block 'A=.claude; CDPATH=/tmp:$A; pushd hooks && rm x.sh'

# Order and subshells are ignored on purpose: a relative write after the folder was left is refused too.
check "relative write after leaving the hooks folder" block '(cd .claude/hooks && ls); echo done > notes.md'
check "the same write by an absolute path" pass '(cd .claude/hooks && ls); echo done > /tmp/notes.md'

# === ordinary work ===
check "reading in the hooks folder" pass '(cd .claude/hooks && grep -n x destructive-guard.sh 2>/dev/null | head -3)'
check "cd in a commit message" pass 'git commit -m "fix: cd into .claude/hooks is checked" && echo ok > status.txt'
check "cd in a search pattern" pass 'grep -rn "cd " .claude/hooks > /tmp/f28-out.txt'
check "a substitution in single quotes" pass "echo 'use \$(cd .claude/hooks && pwd) here' > notes.md"
check "an escaped substitution" pass 'echo "use \$(cd .claude/hooks && pwd) here" > notes.md'
check "an appended variable that is only read" pass 'P=.claude; P+=/hooks; ls $P; cp /tmp/x counts.txt'
check "stderr joined to stdout" pass '(cd .claude/hooks && ls -la 2>&1 | wc -l)'
check "output to an absolute path" pass '(cd .claude/hooks && ls > /tmp/f28-list.txt)'
check "a skills file" pass '(cd .claude && cp /tmp/x skills/a.md)'
check "a loop over other folders" pass 'for d in skills rules; do (cd .claude/$d && cp /tmp/x a.md); done'
check "a broken row away from the guards" pass 'pushd .claude; (cd /tmp && ls); pushd skills; cp /tmp/x a.md'
check "another folder" pass '(cd DS-strategy && cp /tmp/x notes.md)'
check "a top-level cd is refused as before" cd-refusal 'cd DS-strategy && ls'

# === many folders in one call must not hold the guard ===
started=$SECONDS
many=$(for i in $(seq 200); do printf '(cd dir%s && echo x > f%s.txt); ' "$i" "$i"; done)
check "200 folders with a write in each" pass "$many"
check "200 folders and one guard file" block "$many (cd .claude/hooks && rm x.sh)"
near=$(for i in $(seq 400); do printf '(cd .claude/skills/dir%s && echo x > f%s.txt); ' "$i" "$i"; done)
check "too many folders inside .claude to compare" crowded "$near"
far=$(for i in $(seq 1200); do printf '(cd dir%s && echo x > f%s.txt); ' "$i" "$i"; done)
check "1200 folders away from the guards" pass "$far"
steps=$(for i in $(seq 40); do printf 'pushd s%s; ' "$i"; done)
check "40 steps down from .claude, reading only" pass "pushd .claude; $steps ls"
loops='for a in ../w1 ../w2 ../w3 ../w4 ../w5; do for b in s1 s2 s3 s4 s5; do (cd $a/$b && cp /tmp/x a.md); done; done'
judge "nested loops over neighbour copies" pass "$ROOT/.claude/worktrees/x" "$loops"
if [ $((SECONDS - started)) -le 45 ]; then
  PASS=$((PASS+1))
else
  FAIL=$((FAIL+1)); echo "FAIL: сверка многих папок заняла $((SECONDS - started)) с"
fi

echo "Пройдено: $PASS, не пройдено: $FAIL"
[ "$FAIL" -eq 0 ]
