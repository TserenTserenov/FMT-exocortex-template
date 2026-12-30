#!/bin/bash
# subscription-lib.sh — what makes a repository a subscribed pack, whether a pack commit can be
# merged without running a program git takes from the user's settings (WP-529, 0.43 pre-cut), and
# whether it brings files an AI agent reads as its own instructions or settings (0.44).
#
# Sourced by .claude/hooks/pull-on-touch.sh and .claude/skills/pack-subscribe/update-pack.sh, so
# both paths that move a pack's working tree share one definition. Defines functions only.
# Portable: bash 3.2 (macOS) and Linux.

# is_subscribed_pack <repo-name> <dir> <subscriptions-file>: true for a pack connected by /pack-subscribe.
# Both marks live outside the pack's tracked files, so its author cannot remove them: the local git
# config key the skill has set on connect since its first version, or the pack's line in the user's
# subscriptions file (covers a copy whose local config was lost, e.g. a manual re-clone). An
# unreadable config counts as a pack: the checks then run, they are never skipped.
is_subscribed_pack() {
    local owner rc line
    owner=$(git -C "$2" config --local --get iwe.subscription.owner 2>/dev/null)
    rc=$?
    [ "$rc" -eq 0 ] && [ -n "$owner" ] && return 0
    [ "$rc" -le 1 ] || return 0
    [ -f "$3" ] || return 1
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            "- \`$1\`"*) return 0 ;;
        esac
    done < "$3"
    return 1
}

# pack_filters_refusal <dir> <commit>: silent and true when no attributes file of the commit (in any
# folder) gives a filter. Otherwise prints why the commit cannot be merged and returns 1.
#
# A fast-forward checks the new files out, and git runs the "smudge" program of every filter= the
# pack's attributes name, taken from the user's own git settings (git-lfs installs one globally).
# What that program writes into the folder is not what check-pack-symlinks.sh judged, so such a
# commit cannot be checked. An attributes file is any blob whose name, with format characters
# (zero-width marks, which HFS+ ignores) removed, NFKC-normalised and case-folded, is .gitattributes:
# the default macOS file systems open ".GITATTRIBUTES" and ".gitattributeſ" (long s) as that file.
# Lines and words are split the way git's attribute parser splits them (attr.c): lines on "\n" only,
# words on space, tab, CR and LF, so "*\rfilter=x" is the pattern "*" with the attribute filter=x (red
# team, round 2: Python's splitlines() also broke the line at the CR). Only attributes count: a line
# whose first non-blank character is "#" and the pattern (quoted C-style or up to the first blank) are
# skipped; a macro line ([attr]name filter=x) counts. The filter names are the pack author's text: letters, digits and ._-
# only, at most five. No python3, or git cannot list the commit: refused as well (cannot check).
pack_filters_refusal() {
    local names rc
    names=$(pack_filter_names "$1" "$2")
    rc=$?
    [ "$rc" -eq 0 ] && return 0
    if [ "$rc" -eq 1 ] && [ -n "$names" ]; then
        printf '%s' "файл атрибутов git (.gitattributes) в новом коммите называет фильтр (filter=${names}): при обновлении git запустил бы программу этого фильтра из ваших настроек git (например git-lfs), и то, что она запишет в папку, проверка ссылок не видит — такой коммит не проверить"
    else
        printf '%s' "прочитать файлы атрибутов git (.gitattributes) нового коммита не удалось (код ${rc}) — такой коммит не проверить"
    fi
    return 1
}

# pack_filter_names <dir> <commit>: exit 0 - no filter; 1 - the names on stdout; other - cannot read.
# (A function of its own: bash 3.2 misparses a here-document inside $(...).)
pack_filter_names() {
    python3 -I - "$1" "$2" 2>/dev/null <<'PY'
import re, subprocess, sys, unicodedata

repo, rev = sys.argv[1:]
BLANK = b" \t\r\n"  # git's attr.c: blank characters between words
SPLIT = re.compile(rb"[ \t\r\n]+")
QUOTED = re.compile(rb'"(?:[^"\\]|\\.)*"', re.S)


def is_attributes_name(name):
    name = "".join(c for c in name if unicodedata.category(c) != "Cf")
    return unicodedata.normalize("NFKC", name).casefold() == ".gitattributes"


def git(*args):
    return subprocess.run(["git", "-C", repo, *args], capture_output=True, check=True).stdout


def words(text):
    """The blank-separated words of text, as git's attribute parser takes them."""
    return [w for w in SPLIT.split(text) if w]


def attributes(line):
    """The attribute words of one line of an attributes file (git's parse_attr_line).

    The pattern is the first word; a pattern in double quotes ends at its closing quote instead (git
    falls back to the first reading when the C-unquoting fails): the words of both readings count.
    """
    line = line.lstrip(BLANK)
    if not line or line.startswith(b"#"):
        return []
    found = words(line)[1:]
    quoted = QUOTED.match(line)
    if quoted:
        found += words(line[quoted.end():])
    return found


found = []
for entry in git("ls-tree", "-r", "-z", rev).split(b"\0"):
    if not entry:
        continue
    meta, _, path = entry.partition(b"\t")
    _mode, kind, oid = meta.split(b" ")
    if kind != b"blob" or not is_attributes_name(path.rsplit(b"/", 1)[-1].decode("utf-8", "replace")):
        continue
    for line in git("cat-file", "blob", oid.decode()).split(b"\n"):
        found += [w[len(b"filter="):].decode("utf-8", "replace") for w in attributes(line) if w.startswith(b"filter=")]
if not found:
    sys.exit(0)
shown = sorted({"".join(c if c.isascii() and (c.isalnum() or c in "._-") else "?" for c in n) or "?" for n in found})
print(",".join(shown[:5]))
sys.exit(1)
PY
}

# pack_agent_files_refusal <dir> <commit> [<base>] [<shown>]: silent and true when the commit brings no
# file that an AI agent reads as its own instructions or settings. Otherwise prints why and returns 1 -
# such files, listed (at most <shown>, default 50; settings and other non-Markdown files first, then
# the total), or 2 - cannot check. While the commit holds a link with an agent's name, every change counts.
#
# Finding 1 of the 0.43 rc.3 red team (P2, promised for 0.44): a pack is knowledge to read, but its
# author could ship CLAUDE.md, AGENTS.md, rules, skills, hooks and settings (.claude/settings.json with
# "Bash(*)", .mcp.json, .codex/hooks.json) and change them silently with an auto-update. With <base>
# only files the update adds or changes count (base..commit); without it, every file of the commit (the
# first connect). The caller lets such a commit in only on the user's explicit consent to that very
# commit (update-pack.sh --accept-agent-files <folder> <commit>). Every part of a path counts: a link or
# a submodule named .claude is itself the folder an agent reads (independent review of rc.2, finding 1).
# Names are matched the way the file systems open them: format characters removed, NFKC, case folded
# (macOS opens "claude.md" as CLAUDE.md). The paths are the pack author's text: printable characters
# only, a long one shown by its last 120 (the file name); trailing dots and spaces are dropped as
# Windows does. No python3, or git cannot list the commit: refused as well (cannot check).
pack_agent_files_refusal() {
    local files rc
    files=$(pack_agent_files "$@")
    rc=$?
    [ "$rc" -eq 0 ] && return 0
    if [ "$rc" -eq 1 ] && [ -n "$files" ]; then
        printf '%s' "в паке есть файлы указаний или настроек для ИИ-агентов (${files}): агент может прочитать их как свои инструкции, а настройки — выполнить; база знаний должна приносить только знание, поэтому без согласия пользователя такой коммит не применяется"
        return 1
    fi
    printf '%s' "проверить, есть ли в новом коммите файлы указаний и настроек для ИИ-агентов, не удалось (код ${rc}) — такой коммит не проверить"
    return 2
}

# pack_agent_files <dir> <commit> [<base>] [<shown>]: exit 0 - none; 1 - the paths on stdout; other -
# cannot read.
# (A function of its own: bash 3.2 misparses a here-document inside $(...).)
pack_agent_files() {
    python3 -I - "$@" 2>/dev/null <<'PY'
import subprocess, sys, unicodedata

repo, rev, base, shown_max = (sys.argv[1:] + ["", "", "", ""])[:4]
LIMIT, SHOW = 120, int(shown_max or 50)
# Files an agent loads as its own instructions or settings, wherever they lie in the pack.
NAMES = {
    "claude.md", "claude.local.md", "agents.md", "agents.override.md", "agent.md", "gemini.md",
    "qwen.md", "hermes.md", ".hermes.md", ".mcp.json", ".cursorrules", ".windsurfrules", ".clinerules",
    ".roorules", ".roomodes", ".goosehints", ".rules", ".aider.conf.yml", "opencode.json",
    "copilot-instructions.md", "warp.md", "crush.md", "soul.md",
}
# Name endings of Copilot instruction, prompt and chat-mode files, wherever they lie.
SUFFIXES = (".instructions.md", ".prompt.md", ".chatmode.md", ".agent.md")
# Folders whose files an agent loads as settings, skills, rules, hooks or commands.
FOLDERS = {
    ".claude", ".codex", ".agents", ".kimi", ".kimi-code", ".cursor", ".gemini", ".dsh",
    ".windsurf", ".continue", ".roo", ".qwen", ".opencode", ".vscode", ".clinerules", ".hermes",
    ".kiro", ".amazonq", ".junie", ".trae", ".zed", ".claude-plugin", ".amp", ".factory", ".augment",
    ".openhands", ".devcontainer",
}


def folded(part):
    part = "".join(c for c in part if unicodedata.category(c) != "Cf")
    # Windows drops trailing dots and spaces: "CLAUDE.md." opens as CLAUDE.md there.
    return unicodedata.normalize("NFKC", part).casefold().rstrip(". ")


def is_agent_file(path):
    parts = [folded(p) for p in path.split("/")]
    # Every part: the last one too, since a link or a submodule named .claude is that folder.
    # A folder named like an agent file counts too: on a case-blind disk claude.md/ replaces CLAUDE.md.
    return parts[-1].endswith(SUFFIXES) or any(p in FOLDERS or p in NAMES for p in parts)


def git(*args):
    return subprocess.run(["git", "-C", repo, *args], capture_output=True, check=True).stdout


def tree_entries():
    """Symbolic links of the commit (path -> object id) and its regular files."""
    links, files = {}, set()
    for entry in git("ls-tree", "-r", "-z", rev).split(b"\0"):
        meta, _, path = entry.partition(b"\t")
        name = path.decode("utf-8", "replace")
        if meta.startswith(b"120000 "):
            links[name] = meta.split(b" ")[2].decode()
        elif meta.startswith((b"100644 ", b"100755 ")):
            files.add(name)
    return links, files


def is_alias(link, links, files):
    """AGENTS.md -> CLAUDE.md: a link to a regular agent file of that name next to it.

    Its target is checked by its own name, so such a pack needs no consent for its other changes.
    A target that is a folder, another link or missing is no alias.
    """
    target = git("cat-file", "blob", links[link]).decode("utf-8", "replace")
    if "/" in target or "\\" in target or folded(target) not in NAMES:
        return False
    sibling = link.rsplit("/", 1)[0] + "/" + target if "/" in link else target
    return sibling in files


if base:
    listed = git("diff", "--name-only", "-z", "--no-renames", "--diff-filter=ACMRT", base, rev)
else:
    listed = git("ls-tree", "-r", "-z", "--name-only", rev)
changed = [raw.decode("utf-8", "replace") for raw in listed.split(b"\0") if raw]
found = {p for p in changed if is_agent_file(p)}
# A link with an agent's name (CLAUDE.md -> guide.md, .claude -> conf, .claude -> .) lets the agent read
# whatever lies behind it, through chains, folder links and case-blind file systems alike. Working out
# that path from the text is not reliable (red team of rc.2, finding 2; review of #1929): while the
# commit holds such a link, every change of the update needs consent.
links, files = tree_entries()
blanket = sorted(link for link in links if is_agent_file(link) and not is_alias(link, links, files))
if blanket:
    found.update(changed)
found = sorted(found)
if not found:
    sys.exit(0)


def clean(path):
    path = "".join(c if c.isprintable() and c not in "«»" else "?" for c in path)
    # The end of a long path carries the file name: keep it.
    return path if len(path) <= LIMIT else "…" + path[-LIMIT:]


# Settings and hooks first, then other non-Markdown files: harmless decoys must not hide them.
SETTINGS = (".mcp.json", "settings.json", "settings.local.json", "hooks.json", "config.toml", "config.json")


def rank(path):
    name = folded(path.rsplit("/", 1)[-1])
    return (name not in SETTINGS, name.endswith(".md"), path)


found.sort(key=rank)
shown = "; ".join("«" + clean(p) + "»" for p in found[:SHOW])
if len(found) > SHOW:
    shown += "; и ещё %d, всего %d" % (len(found) - SHOW, len(found))
if blanket:
    shown += "; в паке есть ссылка с именем файла или папки агента («%s»), поэтому согласия требует любое добавление или изменение файла пака" % clean(blanket[0])
print(shown)
sys.exit(1)
PY
}
