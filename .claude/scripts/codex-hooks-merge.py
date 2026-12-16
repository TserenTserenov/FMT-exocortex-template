#!/usr/bin/env python3
"""codex-hooks-merge.py - merge the template's .codex/hooks.json into the workspace copy.

WP-529, 0.43 early checks (finding A): update.sh used to replace the workspace
.codex/hooks.json as a whole, so the user's own Codex hooks were lost on every update
(a byte copy went to .backups/). This merge keeps them.

Usage:
    codex-hooks-merge.py <template_hooks> <workspace_hooks> <out>
    codex-hooks-merge.py --own-only <template_hooks> <workspace_hooks> <out>

--own-only (WP-529, 0.43 early checks, finding B): the template stops shipping .codex/hooks.json
(a confirmed rollback to a release without it). The platform adapter leaves with it, and a platform
line whose adapter is missing denies every Codex action, so the out file keeps only the user's own
handlers: every platform handler goes, and so does any handler whose text names the adapter file in
any spelling (a relative path, a path through a variable: a guard of the user's own wired through it
would deny every action too; it is reported "removed").
Groups and events left without handlers are dropped.

Which entries belong to the platform (the marker). A platform hook is a handler whose
command runs the platform adapter `.codex/hooks/guard_adapter.py` with the name of a guard
the template wires (any guard named in the template's own hooks.json, or one listed in
RETIRED_PLATFORM_GUARDS), a handler equal to one of the template's handlers, or the session-start
entry (`.claude/skills/pack-subscribe/update-pack.sh --migrate`) of an earlier version, recognised
by its exact launch line (RETIRED_MIGRATE_COMMANDS): a handler of the user's own that runs the
migration is not the platform's and stays, named as kept. The adapter
path alone is not enough: it runs any file of .claude/hooks, so a user may wire a guard of
their own through it, and that handler stays theirs. The guard name survives every format
of the launch line the template has shipped so far (git rev-parse, then the walk up to the
nearest adapter), so old platform lines are recognised and replaced.

Merge rules, per event (PreToolUse, PostToolUse, ...):
  - a group (matcher + hooks) that holds a platform hook is the platform group for its
    matcher: it becomes the template's group with that matcher, and each of the user's own
    handlers of that group keeps its place: it follows the template's twin of the platform
    handler it followed (the group start when none did);
  - a group without platform hooks is the user's: kept as it is, in its place;
  - a template group the workspace does not have yet is inserted next to its template
    neighbours; a platform group whose matcher the template no longer has keeps only the
    user's handlers (none - the group is dropped), as does an event the template dropped.
The result does not depend on how many times the merge ran: a second run gives the same bytes.

Stdout, one line per handler, "<kind><TAB><event> [<matcher>]: <command>" (update.sh names them
to the user): kind "kept" - a handler of the user's that stays; kind "removed" - a platform
handler the merge drops because the template does not wire that guard under that event and
matcher (a guard the template retired, or a platform guard the user wired under a filter of
their own). A platform handler only brought to the template's newer launch line is neither.
Exit 0 = merged file written to <out>; 2 = the workspace file is not
JSON of the hooks.json shape (nothing written, the caller keeps its old behaviour);
1 = any other failure (bad template, write error; nothing written).

Helpers shared with the settings.json merge are taken from settings-merge-preview.py.
"""

import copy
import hashlib
import importlib.util
import json
import os
import re
import sys
import tempfile

_SETTINGS_MERGE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "settings-merge-preview.py")
_spec = importlib.util.spec_from_file_location("settings_merge_preview", _SETTINGS_MERGE)
_settings_merge = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_settings_merge)
canonical = _settings_merge.canonical
matcher_identity = _settings_merge._matcher_identity

# --own-only drops a handler that names this file anywhere: after the rollback it is gone.
ADAPTER_FILE = "guard_adapter.py"
ADAPTER_CALL = re.compile(r"/\.codex/hooks/guard_adapter\.py[\"']?\s+([A-Za-z0-9._-]+)")
# Guards the template wired through the adapter and later stopped wiring: an update drops
# them from the workspace. Add a guard's file name here when it leaves .codex/hooks.json.
RETIRED_PLATFORM_GUARDS = frozenset()
# The session-start entry: its launch line changes between versions, its role does not.
MIGRATE_SCRIPT = "/.claude/skills/pack-subscribe/update-pack.sh"
MIGRATE_ROLE = "update-pack.sh --migrate"
# sha256 of the session-start launch lines earlier versions shipped: an update replaces exactly
# these. Add the old line's hash here whenever the template changes that line.
RETIRED_MIGRATE_COMMANDS = frozenset({
    "075cd72069bf077c0a54d7cae106a7ec354cd4651c07dfdb9e82a7ba69528129",  # 3b79fee1 (#1739)
})
# The prompt-time style entry (WP-592 F16): recognised like the session-start entry, so a later
# change of its launch line or timeout replaces it instead of leaving a second copy beside it.
STYLE_SCRIPT = "/.claude/hooks/inject-communication-style.sh"
STYLE_ROLE = "inject-communication-style.sh (style)"
# sha256 of the style launch lines earlier versions shipped. Add the old line's hash here
# whenever the template changes that line.
RETIRED_STYLE_COMMANDS = frozenset()
EXIT_BAD_WORKSPACE = 2


class ShapeError(Exception):
    """The file is JSON, but not of the hooks.json shape."""


def load_hooks_file(path):
    with open(path, encoding="utf-8") as handle:
        data = json.load(handle)
    if not isinstance(data, dict):
        raise ShapeError("the top level is not an object")
    hooks = data.get("hooks", {})
    if not isinstance(hooks, dict):
        raise ShapeError("hooks is not an object")
    for event, groups in hooks.items():
        if not isinstance(groups, list):
            raise ShapeError(f"hooks.{event} is not a list")
        for group in groups:
            if not isinstance(group, dict) or not isinstance(group.get("hooks"), list):
                raise ShapeError(f"hooks.{event} holds a group without a hooks list")
    return data


def adapter_guards(handler):
    command = handler.get("command") if isinstance(handler, dict) else None
    return set(ADAPTER_CALL.findall(command)) if isinstance(command, str) else set()


def command_hash(handler):
    command = handler.get("command") if isinstance(handler, dict) else None
    return hashlib.sha256(command.encode("utf-8")).hexdigest() if isinstance(command, str) else None


class PlatformMarker:
    def __init__(self, template_hooks):
        handlers = [h for groups in template_hooks.values() for g in groups for h in g["hooks"]]
        self.migrate_lines = RETIRED_MIGRATE_COMMANDS | {
            command_hash(h) for h in handlers
            if MIGRATE_SCRIPT in (h.get("command") or "") and "--migrate" in (h.get("command") or "")}
        self.style_lines = RETIRED_STYLE_COMMANDS | {
            command_hash(h) for h in handlers if STYLE_SCRIPT in (h.get("command") or "")}
        self.guards = set().union(*(self.roles(h) for h in handlers)) | RETIRED_PLATFORM_GUARDS
        self.handlers = {canonical(h) for h in handlers}

    def roles(self, handler):
        """What a handler does for the platform: the guards it runs through the adapter,
        MIGRATE_ROLE and STYLE_ROLE."""
        roles = adapter_guards(handler)
        if command_hash(handler) in self.migrate_lines:
            roles.add(MIGRATE_ROLE)
        if command_hash(handler) in self.style_lines:
            roles.add(STYLE_ROLE)
        return roles

    def __call__(self, handler):
        return canonical(handler) in self.handlers or bool(self.roles(handler) & self.guards)


def handler_identity(handler):
    """What makes two platform handlers the same check: their guard(s), else the whole handler."""
    guards = adapter_guards(handler)
    return tuple(sorted(guards)) if guards else canonical(handler)


def place_own_handlers(template_handlers, user_handlers, is_platform):
    """The template's handlers with the user's own ones at their places (0.43 early checks, row 2):
    an own handler follows the template's twin of the platform handler it followed in the user's
    group, or opens the group when no platform handler came before it. A platform handler the
    template no longer has moves the anchor nowhere."""
    out = list(template_handlers)
    unused = list(template_handlers)
    anchor = -1  # index in out after which the next own handler goes
    for handler in user_handlers:
        if is_platform(handler):
            twin = next((t for t in unused if handler_identity(t) == handler_identity(handler)), None)
            if twin is not None:
                unused.remove(twin)
                anchor = next(i for i, h in enumerate(out) if h is twin)
            continue
        anchor += 1
        out.insert(anchor, handler)
    return out


def merge_event(user_groups, template_groups, is_platform):
    out, slot = [], {}  # slot: template group index -> its group object in out
    for group in user_groups:
        own = [h for h in group["hooks"] if not is_platform(h)]
        if len(own) == len(group["hooks"]):
            out.append(group)
            continue
        matcher = matcher_identity(group)
        same = [i for i, t in enumerate(template_groups) if matcher_identity(t) == matcher]
        free = [i for i in same if i not in slot]
        if free:
            merged = copy.deepcopy(template_groups[free[0]])
            merged.update({k: v for k, v in group.items() if k not in merged})
            merged["hooks"] = place_own_handlers(merged["hooks"], group["hooks"], is_platform)
            slot[free[0]] = merged
            out.append(merged)
        elif same:  # a second platform group with this matcher: its own handlers join the first
            slot[same[0]]["hooks"].extend(own)
        elif own:  # the template no longer has this matcher: only the user's handlers stay
            out.append(dict(group, hooks=own))
    for i, template_group in enumerate(template_groups):
        if i in slot:
            continue
        later = [j for j in slot if j > i]
        earlier = [j for j in slot if j < i]
        if later:
            pos = next(k for k, g in enumerate(out) if g is slot[min(later)])
        elif earlier:
            pos = next(k for k, g in enumerate(out) if g is slot[max(earlier)]) + 1
        else:
            pos = len(out)
        slot[i] = copy.deepcopy(template_group)
        out.insert(pos, slot[i])
    return out


def merge(template, workspace):
    template_hooks = template.get("hooks", {})
    user_hooks = workspace.get("hooks", {})
    is_platform = PlatformMarker(template_hooks)
    merged_hooks = {}
    for event in list(user_hooks) + [e for e in template_hooks if e not in user_hooks]:
        groups = merge_event(user_hooks.get(event, []), template_hooks.get(event, []), is_platform)
        if groups or event in template_hooks:
            merged_hooks[event] = groups
    wired = {wiring_key(event, group, h, is_platform) for event, groups in template_hooks.items()
             for group in groups for h in group["hooks"]}
    removed = [
        f"{event} [{group.get('matcher') or '*'}]: {describe(handler)}"
        for event, groups in user_hooks.items() for group in groups
        for handler in group["hooks"]
        if is_platform(handler) and wiring_key(event, group, handler, is_platform) not in wired
    ]
    merged = dict(workspace)
    merged["hooks"] = merged_hooks
    for key, value in template.items():
        merged.setdefault(key, value)
    kept = [
        f"{event} [{group.get('matcher') or '*'}]: {describe(handler)}"
        for event, groups in merged_hooks.items() for group in groups
        for handler in group["hooks"] if not is_platform(handler)
    ]
    return merged, kept, removed


def own_only(template, workspace):
    """The workspace file without the platform's handlers and without any adapter call (--own-only)."""
    is_platform = PlatformMarker(template.get("hooks", {}))
    kept_hooks, kept, removed = {}, [], []
    for event, groups in workspace.get("hooks", {}).items():
        kept_groups = []
        for group in groups:
            handlers = []
            for handler in group["hooks"]:
                name = f"{event} [{group.get('matcher') or '*'}]: {describe(handler)}"
                if is_platform(handler):
                    continue
                if ADAPTER_FILE in canonical(handler):
                    removed.append(name)
                    continue
                handlers.append(handler)
                kept.append(name)
            if handlers:
                kept_groups.append(dict(group, hooks=handlers))
        if kept_groups:
            kept_hooks[event] = kept_groups
    result = dict(workspace)
    result["hooks"] = kept_hooks
    return result, kept, removed


def wiring_key(event, group, handler, marker):
    """What a platform handler wires: its guard(s) or role under one event and matcher."""
    guards = marker.roles(handler)
    return event, matcher_identity(group), tuple(sorted(guards)) if guards else canonical(handler)


def describe(handler):
    """A short name of a handler for the update log; an adapter call is named by its guard(s)."""
    guards = adapter_guards(handler)
    if guards:
        return "guard_adapter.py " + " ".join(sorted(guards))
    command = handler.get("command") if isinstance(handler, dict) else None
    text = command if isinstance(command, str) else canonical(handler)
    text = " ".join(text.split())
    return text if len(text) <= 80 else text[:77] + "..."


def main(argv):
    args = argv[1:]
    keep_own_only = bool(args) and args[0] == "--own-only"
    if keep_own_only:
        args = args[1:]
    if len(args) != 3:
        print("usage: codex-hooks-merge.py [--own-only] <template_hooks> <workspace_hooks> <out>", file=sys.stderr)
        return 1
    template_path, workspace_path, out_path = args
    try:
        template = load_hooks_file(template_path)
    except (OSError, ValueError, ShapeError) as exc:
        print(f"codex-hooks-merge: template {template_path}: {exc}", file=sys.stderr)
        return 1
    try:
        workspace = load_hooks_file(workspace_path)
    except (OSError, ValueError, ShapeError) as exc:
        print(f"codex-hooks-merge: workspace {workspace_path}: {exc}", file=sys.stderr)
        return EXIT_BAD_WORKSPACE
    merged, kept, removed = (own_only if keep_own_only else merge)(template, workspace)

    # Atomic write, as in settings-merge-preview.py: a torn file must never exist.
    out_dir = os.path.dirname(os.path.abspath(out_path)) or "."
    fd, tmp_path = tempfile.mkstemp(dir=out_dir, prefix=".codex-hooks-merge-")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(merged, handle, ensure_ascii=False, indent=2)
            handle.write("\n")
        os.replace(tmp_path, out_path)
    except OSError as exc:
        os.unlink(tmp_path)
        print(f"codex-hooks-merge: cannot write {out_path}: {exc}", file=sys.stderr)
        return 1
    for kind, lines in (("kept", kept), ("removed", removed)):
        for line in lines:
            print(f"{kind}\t{line}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
