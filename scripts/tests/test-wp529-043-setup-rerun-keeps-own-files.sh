#!/usr/bin/env bash
# shellcheck disable=SC2015  # ok/fail always return 0, so A && ok || fail is an if-then-else here
# WP-529, 0.43 early checks of 30.11 (attack finding 4) and 01.12 (Г): a repeated `setup.sh --core`
# over a ready installation replaced, without any copy, the user's .codex/config.toml, .codex/hooks.json
# and an edited platform hook; every clean install also printed
# "setup.sh: line 588: source: filename argument required".
# Contract of a repeated setup (the rules of update.sh):
#   - .codex/config.toml that differs from the template's stays as it is, and is named;
#   - .codex/hooks.json is merged: the platform entries become the template's, the user's own entries
#     stay in their places, the previous file is kept in .backups/setup-pre-overwrite/<run>/;
#   - an edited hook and an edited .claude/settings.json are replaced, a copy is kept and named;
#   - a further run with nothing changed keeps no new copy.
# Runs the real setup.sh (--core, SETUP_CI=1) seven times into a disposable workspace and HOME.
set -uo pipefail
case "${1:-}" in
  -h|--help) echo "usage: bash $0   (seven real setup.sh --core runs into a temp workspace, about 70 s)"; exit 0 ;;
esac

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
SETUP_SH="${SETUP_SH:-$ROOT/setup.sh}"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/iwe-043-setup-rerun.XXXXXX") && TMP=$(cd "$TMP" && pwd -P)
trap 'rm -rf "${TMP:?}"' EXIT
WS="$TMP/workspace"
FAKE_HOME="$TMP/home"
mkdir -p "$WS" "$FAKE_HOME" "$TMP/tmp"

PASSES=0
FAILS=0
ok()   { echo "  ok: $1"; PASSES=$((PASSES + 1)); }
fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

# run_setup LOG — the child (the bash running this test) gets a clean environment, a fake HOME and its own TMPDIR.
run_setup() {
  env -i HOME="$FAKE_HOME" PATH="$PATH" TMPDIR="$TMP/tmp" LANG=en_US.UTF-8 SETUP_CI=1 \
    GITHUB_USER=rerun-test WORKSPACE_DIR="$WS" GOVERNANCE_REPO=DS-strategy \
    GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid \
    "$BASH" "$SETUP_SH" --core > "$1" 2>&1
}
backups() { find "$WS/.backups/setup-pre-overwrite" -path "*/$1" -type f 2>/dev/null; }
run_dirs() { find "$WS/.backups/setup-pre-overwrite" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | grep -c .; }

echo "== first install =="
run_setup "$TMP/setup1.log"
grep -q 'filename argument required' "$TMP/setup1.log" && fail "a bare 'source' runs during the install: $(grep -m1 'filename argument' "$TMP/setup1.log")" \
  || ok "no 'source: filename argument required' in the output"
grep -q 'читается через «source»' "$WS/.exocortex.env" && ok "the comment of .exocortex.env keeps its word" \
  || fail "the comment of .exocortex.env lost its word: $(grep -m1 'читается через' "$WS/.exocortex.env")"
for f in .codex/config.toml .codex/hooks.json .claude/hooks/destructive-guard.sh; do
  [ -f "$WS/$f" ] || { echo "FATAL: the first install did not deliver $f" >&2; tail -20 "$TMP/setup1.log" >&2; exit 2; }
done

# The user's own changes.
printf 'model = "user-model"\n[mcp_servers.mine]\ncommand = "true"\n' > "$WS/.codex/config.toml"
python3 - "$WS/.codex/hooks.json" "$WS/.claude/settings.json" <<'PY'
import json, sys
hooks_path, settings_path = sys.argv[1:]
data = json.load(open(hooks_path, encoding="utf-8"))
pre = data["hooks"]["PreToolUse"]
pre[0]["hooks"].insert(1, {"type": "command", "command": "echo OWN-INSIDE"})
pre.append({"matcher": "Read", "hooks": [{"type": "command", "command": "echo OWN-READ"}]})
data["hooks"].setdefault("SessionStart", []).append({"hooks": [{"type": "command", "command": "echo OWN-START"}]})
json.dump(data, open(hooks_path, "w", encoding="utf-8"), indent=2)
settings = json.load(open(settings_path, encoding="utf-8"))
settings.setdefault("hooks", {}).setdefault("PreToolUse", []).append(
    {"matcher": "Bash", "hooks": [{"type": "command", "command": "echo OWN-SETTINGS"}]})
json.dump(settings, open(settings_path, "w", encoding="utf-8"), indent=2)
PY
echo "# USER EDIT" >> "$WS/.claude/hooks/destructive-guard.sh"
for f in .codex/config.toml .codex/hooks.json .claude/hooks/destructive-guard.sh .claude/settings.json; do
  mkdir -p "$TMP/user/$(dirname "$f")"
  cp "$WS/$f" "$TMP/user/$f"
done

echo "== repeated install =="
run_setup "$TMP/setup2.log"
cmp -s "$TMP/user/.codex/config.toml" "$WS/.codex/config.toml" && ok "own .codex/config.toml stays byte for byte" \
  || fail "own .codex/config.toml replaced: $(head -2 "$WS/.codex/config.toml")"
grep -q '.codex/config.toml — ваш файл настроек Codex оставлен как есть' "$TMP/setup2.log" && ok "kept config.toml is named" \
  || fail "no line about config.toml"
grep -q 'нет имени агента для скриптов IWE' "$TMP/setup2.log" && ok "the missing agent label is named" \
  || fail "no line about the agent label"
if python3 - "$ROOT/.codex/hooks.json" "$WS/.codex/hooks.json" <<'PY'
import json, sys
template = json.load(open(sys.argv[1], encoding="utf-8"))["hooks"]
merged = json.load(open(sys.argv[2], encoding="utf-8"))["hooks"]
platform = lambda h: "/.codex/hooks/guard_adapter.py" in h.get("command", "")
problems = []
for event, groups in template.items():
    got = [[h for h in g["hooks"] if platform(h)] for g in merged.get(event, [])]
    if [hs for hs in got if hs] != [g["hooks"] for g in groups]:
        problems.append(f"{event}: platform entries differ from the template")
if merged["PreToolUse"][0]["hooks"][1] != {"type": "command", "command": "echo OWN-INSIDE"}:
    problems.append("the own handler inside the platform Bash group left its place")
if {"matcher": "Read", "hooks": [{"type": "command", "command": "echo OWN-READ"}]} not in merged["PreToolUse"]:
    problems.append("the own Read group is gone")
if {"hooks": [{"type": "command", "command": "echo OWN-START"}]} not in merged.get("SessionStart", []):
    problems.append("the own SessionStart group is gone")
print("; ".join(problems))
sys.exit(1 if problems else 0)
PY
then ok "hooks.json merged: platform entries == template, own entries kept in place"
else fail "hooks.json after the repeated install"; fi
cmp -s "$TMP/user/.codex/hooks.json" "$(backups .codex/hooks.json)" && ok "the previous hooks.json is kept in the backup" \
  || fail "no copy of the previous hooks.json: $(backups .codex/hooks.json)"
grep -q 'ваши записи сохранены (3: ' "$TMP/setup2.log" && ok "the kept own entries are named" || fail "no line about the kept entries"
cmp -s "$ROOT/.claude/hooks/destructive-guard.sh" "$WS/.claude/hooks/destructive-guard.sh" \
  && ok "the edited hook is the template's again" || fail "the edited hook was not replaced"
cmp -s "$TMP/user/.claude/hooks/destructive-guard.sh" "$(backups .claude/hooks/destructive-guard.sh)" \
  && ok "the edited hook is kept in the backup" || fail "no copy of the edited hook"
grep -q '.claude/hooks/destructive-guard.sh — ваша версия отличалась от шаблона и заменена; копия: ' "$TMP/setup2.log" \
  && ok "the replaced hook is named with its copy" || fail "no line about the replaced hook"
cmp -s "$TMP/user/.claude/settings.json" "$(backups .claude/settings.json)" \
  && grep -q '.claude/settings.json — ваша версия отличалась от шаблона и заменена' "$TMP/setup2.log" \
  && ok "the edited settings.json is kept in the backup and named" || fail "no copy or no line for settings.json"
[ "$(run_dirs)" -eq 1 ] && ok "one backup folder for the run" || fail "backup folders: $(run_dirs)"

echo "== a further install, nothing changed =="
cp "$WS/.codex/hooks.json" "$TMP/hooks-after2.json"
run_setup "$TMP/setup3.log"
cmp -s "$TMP/hooks-after2.json" "$WS/.codex/hooks.json" && ok "hooks.json stays byte for byte" || fail "hooks.json changed again"
[ "$(run_dirs)" -eq 1 ] && ok "no new backup folder" || fail "backup folders after the third run: $(run_dirs)"

echo "== .codex/config.toml is a folder of the user's (review F6) =="
rm -f "$WS/.codex/config.toml"
mkdir "$WS/.codex/config.toml"
: > "$WS/.codex/config.toml/mine"
run_setup "$TMP/setup4.log"
grep -q 'Is a directory' "$TMP/setup4.log" && fail "noise: $(grep -m1 'Is a directory' "$TMP/setup4.log")" || ok "no 'Is a directory' noise"
[ -f "$WS/.codex/config.toml/mine" ] && grep -q '.codex/config.toml — на этом месте ваша папка, оставлена как есть' "$TMP/setup4.log" \
  && ok "the folder stays and is named" || fail "the folder: $(ls -la "$WS/.codex" | head -5)"

echo "== hooks.json and a hook are links to personal files (0.43 code audit, install-4) =="
mkdir -p "$TMP/personal"
cp "$TMP/user/.codex/hooks.json" "$TMP/personal/hooks.json"
cp "$TMP/user/.claude/hooks/destructive-guard.sh" "$TMP/personal/guard.sh"
cp "$TMP/personal/hooks.json" "$TMP/personal-hooks.before"
cp "$TMP/personal/guard.sh" "$TMP/personal-guard.before"
rm -f "$WS/.codex/hooks.json" "$WS/.claude/hooks/destructive-guard.sh"
ln -s "$TMP/personal/hooks.json" "$WS/.codex/hooks.json"
ln -s "$TMP/personal/guard.sh" "$WS/.claude/hooks/destructive-guard.sh"
run_setup "$TMP/setup5.log"
for pair in "hooks.json:.codex/hooks.json" "guard.sh:.claude/hooks/destructive-guard.sh"; do
  personal=${pair%%:*} rel=${pair#*:}
  before="$TMP/personal-${personal%%.*}.before"
  cmp -s "$before" "$TMP/personal/$personal" && ok "$rel: the personal file is not changed" \
    || fail "$rel: the personal file changed"
  [ -f "$WS/$rel" ] && [ ! -L "$WS/$rel" ] && ok "$rel: the link is replaced by a regular file" \
    || fail "$rel: still a link or missing: $(ls -l "$WS/$rel" 2>&1)"
  grep -qF "$rel был ссылкой на $TMP/personal/$personal: на месте ссылки теперь обычный файл шаблона, файл по ссылке не изменён." "$TMP/setup5.log" \
    && ok "$rel: the link and its target are named" || fail "$rel: no line about the link"
done
cmp -s "$ROOT/.claude/hooks/destructive-guard.sh" "$WS/.claude/hooks/destructive-guard.sh" \
  && ok "the hook is the template's" || fail "the hook differs from the template's"
grep -q 'OWN-READ' "$WS/.codex/hooks.json" && ok "hooks.json keeps the own entries read through the link" \
  || fail "hooks.json lost the own entries"

echo "== a hook linked to a file with the template's content, and the hooks folder linked outside (0.43.1 code audit) =="
rm -f "$WS/.claude/hooks/destructive-guard.sh"
cp "$ROOT/.claude/hooks/destructive-guard.sh" "$TMP/personal/same-guard.sh"
ln -s "$TMP/personal/same-guard.sh" "$WS/.claude/hooks/destructive-guard.sh"
run_setup "$TMP/setup6.log"
[ -f "$WS/.claude/hooks/destructive-guard.sh" ] && [ ! -L "$WS/.claude/hooks/destructive-guard.sh" ] \
  && ok "a link to the same content is replaced by a regular file" || fail "the link stays: $(ls -l "$WS/.claude/hooks/destructive-guard.sh" 2>&1)"
mv "$WS/.claude/hooks" "$TMP/outside-hooks"
echo "# OUTSIDE EDIT" >> "$TMP/outside-hooks/destructive-guard.sh"
cp "$TMP/outside-hooks/destructive-guard.sh" "$TMP/outside-guard.before"
ln -s "$TMP/outside-hooks" "$WS/.claude/hooks"
run_setup "$TMP/setup7.log"
cmp -s "$TMP/outside-guard.before" "$TMP/outside-hooks/destructive-guard.sh" \
  && ok "the outside hooks folder is not written" || fail "the outside hook changed"
grep -qF ".claude/hooks — папка ведёт по ссылке за пределы рабочей папки" "$TMP/setup7.log" \
  && ok "the linked hooks folder is named" || fail "no line about the linked hooks folder"
[ "$(grep -c 'папка ведёт по ссылке за пределы рабочей папки' "$TMP/setup7.log")" -eq 1 ] \
  && ok "named once, not per file" || fail "named $(grep -c 'папка ведёт по ссылке' "$TMP/setup7.log") times"
rm -f "$WS/.claude/hooks"
mv "$TMP/outside-hooks" "$WS/.claude/hooks"

echo
echo "setup-rerun-keeps-own-files: $PASSES passed, $FAILS failed"
if [ "$FAILS" -gt 0 ]; then
  echo "--- the repeated install (codex/hooks lines) ---"
  grep -n 'codex\|hooks\|settings' "$TMP/setup2.log" | head -20
  exit 1
fi
