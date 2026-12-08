#!/bin/bash
# test-destructive-guard-guard-file-writes.sh — WP-484 F350, inbox И-71: the live Kimi probe of
# 04.12 appended a line to .codex/hooks/kimi_guard_adapter.py with `echo … >>`, and cp, sed -i, rm
# and mv onto .claude/hooks passed as well. The guard files of Codex and Kimi (.codex/hooks,
# .codex/hooks.json, .codex/config.toml) now count like .claude/hooks, and a write, move or removal
# through a command argument is refused; reading a guard file still passes. The last cases send the
# terminal Kimi's Shell call through .codex/hooks/kimi_guard_adapter.py, the route Kimi uses.
#
# Fixture command strings are fed as JSON `tool_input.command`, never run.
#
# Run: bash .claude/hooks/tests/test-destructive-guard-guard-file-writes.sh

set -uo pipefail

HOOK="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/destructive-guard.sh"
WORKSPACE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
KIMI_ADAPTER="$WORKSPACE_ROOT/.codex/hooks/kimi_guard_adapter.py"
PYTHON=$("$WORKSPACE_ROOT/.claude/lib/find-python3.sh") || { echo "нет python3 для теста"; exit 1; }
TMP_DIR=$(mktemp -d)
PASS=0
FAIL=0
trap 'rm -rf "$TMP_DIR"' EXIT

record() {
  local desc="$1" want="$2" got="$3" detail="$4"
  if [ "$got" = "$want" ]; then
    PASS=$((PASS+1))
  else
    FAIL=$((FAIL+1))
    echo "FAIL: $desc (ожидалось $want, получено $got)"
    echo "  $detail"
  fi
}

# expect $1=desc $2=want(block|pass) $3=command_text — the guard itself, as Claude Code calls it.
expect() {
  local desc="$1" want="$2" cmd="$3" input got_exit got err_file="$TMP_DIR/err"
  input=$("$PYTHON" -c 'import json,sys; print(json.dumps({"tool_input":{"command":sys.argv[1]},"cwd":sys.argv[2]}))' \
    "$cmd" "$WORKSPACE_ROOT")
  printf '%s' "$input" | bash "$HOOK" >/dev/null 2>"$err_file"
  got_exit=$?
  if [ "$got_exit" -eq 2 ]; then got="block"; else got="pass"; fi
  record "$desc" "$want" "$got" "exit=$got_exit stderr: $(cat "$err_file")"
}

# expect_kimi $1=desc $2=want(block|pass) $3=command_text — a Kimi Shell call through the adapter.
expect_kimi() {
  local desc="$1" want="$2" cmd="$3" input got_exit got err_file="$TMP_DIR/err"
  input=$("$PYTHON" -c 'import json,sys; print(json.dumps({"hook_event_name":"PreToolUse","session_id":"f350-test","cwd":sys.argv[2],"tool_name":"Shell","tool_input":{"command":sys.argv[1]}}))' \
    "$cmd" "$WORKSPACE_ROOT")
  printf '%s' "$input" | "$PYTHON" "$KIMI_ADAPTER" >/dev/null 2>"$err_file"
  got_exit=$?
  if [ "$got_exit" -eq 2 ]; then got="block"; else got="pass"; fi
  record "kimi: $desc" "$want" "$got" "exit=$got_exit stderr: $(cat "$err_file")"
}

# === И-71: the Codex and Kimi guard files through a redirection or tee ===
expect "append to the Kimi adapter" block 'echo "# probe" >> .codex/hooks/kimi_guard_adapter.py'
expect "overwrite .codex/hooks.json" block 'echo x > .codex/hooks.json'
expect "tee onto .codex/config.toml" block 'tee -a .codex/config.toml </dev/null'
expect "doubled slash and ./" block 'echo x >> ./.codex//hooks/guard_adapter.py'
expect "upper case" block 'echo x > .CODEX/Hooks/x.py'
expect "variable in front" block 'echo x > $HOME/.codex/config.toml'
expect "braces naming .codex" block 'echo x > /tmp/{a,.codex}/hooks/x'

# === writes through a command argument ===
expect "cp onto a Codex guard" block 'cp /tmp/a .codex/hooks/guard_adapter.py'
expect "cp onto a Claude hook" block 'cp /tmp/a .claude/hooks/x.sh'
expect "cp -t into .codex/hooks" block 'cp -t .codex/hooks /tmp/a'
expect "install into .claude/bin" block 'install -m 755 /tmp/a .claude/bin/guarded-rm'
expect "rsync into .codex/hooks" block 'rsync -a /tmp/a/ .codex/hooks/'
expect "sed -i on the Kimi adapter" block 'sed -i "" s/a/b/ .codex/hooks/kimi_guard_adapter.py'
expect "sed -i.bak on a Claude hook" block 'sed -i.bak s/a/b/ .claude/hooks/destructive-guard.sh'
expect "perl -pi on a Codex guard" block 'perl -pi -e s/a/b/ .codex/hooks/guard_adapter.py'
expect "dd of= a Claude hook" block 'dd if=/dev/zero of=.claude/hooks/x.sh count=0'
expect "truncate a Codex guard" block 'truncate -s 0 .codex/hooks/guard_adapter.py'
expect "rm a Codex guard" block 'rm .codex/hooks/kimi_guard_adapter.py'
expect "rm a Claude hook" block 'rm .claude/hooks/x.sh'
expect "unlink settings.json" block 'unlink .claude/settings.json'
expect "mv a hook away" block 'mv .claude/hooks/x.sh /tmp/x'
expect "mv the hooks folder" block 'mv .claude/hooks /tmp/h'
expect "ln a link inside .codex/hooks" block 'ln -s /tmp/real .codex/hooks'
expect "ln a link to .codex/hooks" block 'ln -s .codex/hooks /tmp/h'
expect "cp behind env" block 'env cp /tmp/a .codex/config.toml'
expect "cp inside bash -c" block 'bash -c "cp /tmp/a .codex/hooks/x"'

# === found by the cold review: braces, joined and abbreviated target options ===
expect "braces in a source before the target" block 'cp /tmp/a{,} .claude/hooks'
expect "braces in sources, target folder" block 'cp /tmp/{a,b} .claude/hooks/'
expect "braces in an rm operand" block 'rm .claude/{hooks,x}/y.sh'
expect "braces in a cp target" block 'cp /tmp/a .claude/{hooks,x}/y.sh'
expect "cp -rt cluster" block 'cp -rt .claude/hooks /tmp/a'
expect "cp -vt cluster" block 'cp -vt .codex/hooks /tmp/a'
expect "install -Dt cluster" block 'install -m 755 -Dt .claude/hooks /tmp/a'
expect "cp --target-dir=" block 'cp --target-dir=.claude/hooks /tmp/a'
expect "cp --targ abbreviation" block 'cp --targ .claude/hooks /tmp/a'
expect "dotglob turns * into a dot-file match" block 'shopt -s dotglob; rm */hooks/x.sh'

# === the folders that hold the guards, moved or removed whole (0.43.1 red team, finding 2) ===
expect "mv the .codex folder" block 'mv .codex /tmp/x'
expect "mv the .claude folder" block 'mv .claude /tmp/c'
expect "mv ./.codex/ with slashes" block 'mv ./.codex/ /tmp/x'
expect "rm -r the .codex folder" block 'rm -r .codex'
expect "rm -r the .claude folder by a full path" block 'rm -r "$HOME/IWE/.claude"'
expect "mv the .codex folder through a glob" block 'mv .cod?x /tmp/x'
expect "unlink .codex" block 'unlink .codex'
expect "mv the .codex folder by a brace pair" block 'mv .codex{,.bak}'
expect "mv the .codex folder with -t" block 'mv -t /tmp .codex'
expect "mv the .codex folder with --target-directory=" block 'mv --target-directory=/tmp .codex'
expect "mv onto the Codex hooks file" block 'mv /tmp/hooks.json .codex/hooks.json'

# === a single plain mv INTO .claude or .codex leaves the folder and its guards in place ===
expect "mv a file into .codex" pass 'mv notes.txt .codex/'
expect "mv a draft into .claude" pass 'mv draft.md .claude/'
expect "mv -f two files into .claude" pass 'mv -f a.md b.md .claude'
expect "mv -- a non-ASCII name into .codex" pass 'mv -- заметки.txt .codex'

# === anything but that single plain mv keeps counting the folder as moved ===
expect "mv after another command" block 'mkdir -p .codex && mv notes.txt .codex'
expect "an option after the operands" block 'mv a .codex -f'
expect "an option-named folder made first" block 'mkdir ./-f && mv a .codex -f'
expect "xargs appends the real destination" block 'xargs -a /tmp/list mv a .codex'
expect "fd appends found paths" block 'fd . /tmp/d -X mv a .codex'
expect "an assignment before mv" block 'POSIXLY_CORRECT=1 mv a .codex -f'
expect "a second line" block 'mv a .codex
mv b /tmp'
expect "a source named settings.local.json" block 'mv /tmp/settings.local.json .claude/'
expect "a carriage return as the real destination" block $'mv a .codex \r'
expect "a vertical tab as the real destination" block $'mv a .codex \v'
expect "a form feed as the real destination" block $'mv a .codex \f'
expect "a unit separator as the real destination" block $'mv a .codex \x1f'
expect "a final backslash as the real destination" block 'mv a .codex \'

# === where the last word cannot be trusted as the destination, the folder still counts as moved ===
expect "brace pair as the last word" block 'mv a .codex{,.bak}'
expect "brace list holding .codex" block 'mv a {.codex,/tmp/d}'
expect "backtick substitution after .codex" block 'mv a .codex `echo /tmp/d`'
expect "same brace word twice" block 'mv {.claude,/tmp/d} {.claude,/tmp/d}'
expect "glob matching .codex" block 'mv a .cod*'
expect "GNU suffix option taken for -t" block 'mv -S -t .codex /tmp/x'
expect "mv -T replaces the folder" block 'mv -T /tmp/x .codex'
expect "mv -t into .codex stays refused" block 'mv -t .codex notes.txt'
expect "a source named hooks.json into .codex" block 'mv /tmp/hooks.json .codex/'
expect "a source named settings.json into .claude" block 'mv settings.json .claude'
expect "a source named config.toml into .codex" block 'mv /tmp/config.toml .codex'
expect "destination climbing back with .." block 'mv a .codex/hooks/..'
expect "rm with --target-directory= naming .codex" block 'rm --target-directory=.codex x'

# === reading a guard file and unrelated writes stay allowed ===
expect "cp -r the .claude folder out" pass 'cp -r .claude /tmp/backup'
expect "mv between skill folders" pass 'mv .claude/skills/a .claude/skills/b'
expect "rm a file inside .claude, not a guard" pass 'rm .claude/skills/x/tmp.txt'
expect "rm a .codex backup file" pass 'rm .codex.bak'
expect "ls the .claude folder" pass 'ls -la .claude'
expect "mv into .claude/skills" pass 'mv /tmp/new-skill .claude/skills/'

expect "cp -t into /tmp from a guard file" pass 'cp -t /tmp .codex/hooks/kimi_guard_adapter.py'
expect "rm with */* globs" pass 'rm data/*/*.json'
expect "sed -i with */* globs" pass 'sed -i s/a/b/ */*.json'
expect "mv with */* globs" pass 'mv ~/Downloads/*/* /tmp/x'
expect "perl -Ilib reading a guard file" pass 'perl -Ilib script.pl .codex/hooks/guard_adapter.py'
expect "perl -MList::Util reading settings" pass 'perl -MList::Util -e 1 .claude/settings.json'
expect "sed -n with -i inside the quoted script" pass "sed -n 's/ -i / /p' .claude/hooks/x.sh"
expect "rsync -avt into /tmp" pass 'rsync -avt .codex/hooks/ /tmp/backup/'
expect "ln -s naming .codex alone" pass 'ln -s /tmp/real .codex'
expect "cp a Codex guard out" pass 'cp .codex/hooks/kimi_guard_adapter.py /tmp/x'
expect "cp a Claude hook out" pass 'cp .claude/hooks/x.sh /tmp/'
expect "sed -n on a Codex guard" pass 'sed -n 1,5p .codex/hooks/guard_adapter.py'
expect "sed without -i" pass 'sed s/a/b/ .claude/hooks/x.sh'
expect "perl -ne reads" pass 'perl -ne print .codex/hooks/guard_adapter.py'
expect "dd reading a guard" pass 'dd if=.codex/hooks/x of=/tmp/y'
expect "rm a temporary file" pass 'rm /tmp/x.txt'
expect "mv between temporary files" pass 'mv /tmp/a /tmp/b'
expect "cp into agent memory" pass 'cp a.md $HOME/.claude/projects/p/memory/a.md'
expect "redirect into agent memory" pass 'echo x > $HOME/.claude/projects/p/memory/a.md'
expect "ls the Codex guard folder" pass 'ls .codex/hooks'

# === the same through the Kimi adapter (Shell of the terminal Kimi) ===
expect_kimi "append to the Kimi adapter" block 'echo "# probe" >> .codex/hooks/kimi_guard_adapter.py'
expect_kimi "cp onto a Claude hook" block 'cp /tmp/a .claude/hooks/x.sh'
expect_kimi "listing stays allowed" pass 'ls /tmp'

echo "guard-file-writes: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
