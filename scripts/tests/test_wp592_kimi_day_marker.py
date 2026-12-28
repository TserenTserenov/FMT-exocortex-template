#!/usr/bin/env python3
"""Day markers of Kimi and the order of Day Close (WP-592 F6).

Kimi exposes its conversation id only to the PreToolUse hook, so the marker command goes through the
installed adapter first and through scripts/session-guard.sh second. No model is called.
Run: python3 scripts/tests/test_wp592_kimi_day_marker.py
"""
import importlib.util
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import uuid
from pathlib import Path

TEMPLATE = Path(__file__).resolve().parents[2]

spec = importlib.util.spec_from_file_location(
    "kimi_adapter_cases", TEMPLATE / ".claude/hooks/tests/test-kimi-guard-adapter.py")
adapter_cases = importlib.util.module_from_spec(spec)
spec.loader.exec_module(adapter_cases)
check = adapter_cases.check

COMMIT = "git commit -m 'test day ownership'"
STEP = r"^### (\d+[а-яa-z]*(?:-\d+)?)\. "


def hook_decision(site, session, command):
    """Decision of the installed hook for a Shell command in the given Kimi conversation."""
    raw = json.dumps({"hook_event_name": "PreToolUse", "session_id": session, "cwd": str(site),
                      "tool_name": "Shell", "tool_input": {"command": command}, "tool_call_id": "t-1"})
    return adapter_cases.call(site, "Shell", {}, raw=raw)[0]


class Day:
    """A disposable workspace with the real guards and one day protocol."""

    def __init__(self, reason):
        self.reason = reason
        # A space in the folder name: the printed and the documented commands must survive it.
        made = adapter_cases.make_site(real_guards=True)
        self.site = made.with_name(made.name + " iwe")
        made.rename(self.site)
        scripts = self.site / "scripts"
        scripts.mkdir()
        self.guard = scripts / "session-guard.sh"
        shutil.copy2(TEMPLATE / "scripts" / "session-guard.sh", self.guard)
        (scripts / "lib").symlink_to(TEMPLATE / "scripts" / "lib", target_is_directory=True)
        self.marker = self.site / ".iwe-runtime" / "sessions" / f"kimi-housekeeping-{reason}.open"

    def args(self, action, request=None):
        args = ["bash", str(self.guard), action, "--housekeeping", self.reason, "--agent", "kimi"]
        if request:
            args += ["--kimi-call", request]
            if action == "close":
                args.append("--only-own-harness")
        return args

    def run(self, args):
        env = {"HOME": str(self.site), "IWE_ROOT": str(self.site), "PATH": os.environ["PATH"]}
        return subprocess.run(args, cwd=self.site, env=env, capture_output=True, text=True, timeout=50)

    def through_hook(self, action, session):
        """(hook decision, guard result or None, the command)."""
        args = self.args(action, uuid.uuid4().hex)
        command = shlex.join(args)
        decision = hook_decision(self.site, session, command)
        return decision, self.run(args) if decision == "allow" else None, command


def outcome(step):
    decision, result, _ = step
    return decision, result.returncode if result else None


def test_marker_belongs_to_its_conversation(day):
    name = day.reason
    check(f"{name}: commit without a marker", hook_decision(day.site, "k-1", COMMIT), "deny")
    opened = day.through_hook("open", "k-1")
    check(f"{name}: opened", outcome(opened), ("allow", 0))
    check(f"{name}: marker names the conversation",
          "harness_session_id: k-1\n" in day.marker.read_text(), True)
    check(f"{name}: request cannot be used twice", hook_decision(day.site, "k-1", opened[2]), "deny")
    check(f"{name}: commit in the owner conversation", hook_decision(day.site, "k-1", COMMIT), "allow")
    check(f"{name}: commit in another conversation", hook_decision(day.site, "k-2", COMMIT), "deny")
    check(f"{name}: another conversation cannot remove it", outcome(day.through_hook("close", "k-2")), ("allow", 3))
    check(f"{name}: marker kept after the foreign close", day.marker.exists(), True)
    check(f"{name}: owner removes it", outcome(day.through_hook("close", "k-1")), ("allow", 0))
    check(f"{name}: marker is gone", day.marker.exists(), False)
    check(f"{name}: commit after the protocol", hook_decision(day.site, "k-1", COMMIT), "deny")


def test_marker_of_an_older_version(day):
    """A marker left by 0.44.0 or older names no conversation."""
    day.run(day.args("open"))
    check("old marker names no conversation", "harness_session_id: k" in day.marker.read_text(), False)
    check("old marker does not authorize a commit", hook_decision(day.site, "k-1", COMMIT), "deny")
    refused = day.through_hook("open", "k-1")
    check("old marker blocks a new day", outcome(refused), ("allow", 3))
    recovery = re.search(r'bash ".+" close --housekeeping \S+ --agent kimi', refused[1].stderr)
    check("refusal names the command for the human", bool(recovery), True)
    check("Kimi cannot run that command itself",
          hook_decision(day.site, "k-1", shlex.join(day.args("close"))), "deny")
    if recovery:
        check("the human removes the old marker",
              day.run(shlex.split(recovery.group(0))).returncode, 0)
    check("the day starts after that", outcome(day.through_hook("open", "k-1")), ("allow", 0))


def test_without_the_installed_guard(day):
    result = day.run(day.args("open", uuid.uuid4().hex))
    check("no receipt: open refused", result.returncode, 3)
    check("no receipt: the reason is named",
          "не подтверждён номер текущего разговора Кими" in result.stderr, True)
    check("no receipt: no marker", day.marker.exists(), False)


def test_ordinary_commands_pass(day):
    """Text that only mentions the marker is data; another agent's marker is not Kimi's."""
    guard = f'"{day.guard}"'
    for name, command in {
        "search for the option": "grep -rn -- '--kimi-call' docs",
        "search for the command": "grep -rn 'session-guard.sh open --housekeeping day-open' .claude/skills",
        "commit message": "git log --grep='session-guard.sh close --housekeeping day-close'",
        "text in echo": "echo 'session-guard.sh --housekeeping day-close --agent kimi close'",
        "marker of another agent": f"bash {guard} close --housekeeping day-open --agent claude-code",
    }.items():
        check(f"allowed: {name}", hook_decision(day.site, "k-1", command), "allow")


def test_marker_commands_need_a_request(day):
    guard, tail = f'"{day.guard}"', "close --housekeeping day-close --agent kimi"
    for name, command in {
        "plain": f"bash {guard} {tail}",
        "pattern in the script name": f"bash '{day.site}'/scripts/session-*.sh {tail}",
        "script in a variable": f"G={guard}; bash $G {tail}",
        "agent in a variable": f"bash {guard} close --housekeeping day-close --agent $A",
        "action in a variable": f"A=close; bash {guard} $A --housekeeping day-close --agent kimi",
        "action computed": f"bash {guard} $(echo close) --housekeeping day-close --agent kimi",
        "reason in backquotes": f"bash {guard} close --housekeeping `echo day-close` --agent kimi",
        "agent repeated": f"bash {guard} close --housekeeping day-close --agent claude-code --agent kimi",
        "reason repeated": f"bash {guard} close --housekeeping week-close --housekeeping day-close --agent kimi",
        "text piped to a shell": f"echo 'bash {guard} {tail}' | bash",
        "option in a variable": f"H=--housekeeping; bash {guard} close $H day-close --agent kimi",
        "all options in a variable": f"ARGS='{tail}'; bash {guard} $ARGS",
        "braces": f"bash {guard} close {{--housekeeping,day-close}} --agent kimi",
        "redirect before the option": f"bash {guard} close >/dev/null --housekeeping day-close --agent kimi",
        "errors joined to output": f"bash {guard} close 2>&1 --housekeeping day-close --agent kimi",
        "redirect after the agent": f"bash {guard} close --agent kimi 2>/dev/null --housekeeping day-close",
        "shell in a variable": f"$SHELL -c 'bash {guard} {tail}'",
        "process substitution": f". <(echo 'bash {guard} {tail}')",
        "option cut by quotes": f"bash {guard} close --house''keeping day-close --agent kimi",
        "reason built from a variable": f"R=close; bash {guard} close --housekeeping day-$R --agent kimi",
        "nested shell": f"bash -c 'bash {guard} {tail}'",
        "second line": f"bash {guard} close --housekeeping day-close --agent codex\nbash {guard} {tail}",
        "continued line": f"bash {guard} close --housekeeping day-close --agent \\\n kimi",
        "after a comment sign": f"echo a#b; bash {guard} {tail}",
        "request inside a chain": f"cd /tmp && bash {guard} {tail} --kimi-call {uuid.uuid4().hex} --only-own-harness",
    }.items():
        check(f"refused: {name}", hook_decision(day.site, "k-1", command), "deny")


def test_receipts(day):
    folder = day.site / ".iwe-runtime" / "kimi-housekeeping"

    def reserved():
        request = uuid.uuid4().hex
        args = day.args("open", request)
        quoted = shlex.join(args).replace(shlex.quote(str(day.guard)), f'"{day.guard}"')
        check("quoted path accepted", hook_decision(day.site, "k-1", quoted), "allow")
        return folder / request, args

    receipt, args = reserved()
    for command in (f"ls '{folder}'", "cd .iwe-runtime && ls kimi-housekeeping"):
        check(f"receipts closed to Kimi: {command[:12]}", hook_decision(day.site, "k-1", command), "deny")
    receipt.write_text(json.dumps({**json.loads(receipt.read_text()), "expires": 0}))
    check("expired receipt refused", day.run(args).returncode, 3)

    receipt, args = reserved()
    env = {"HOME": str(day.site), "IWE_ROOT": str(day.site), "PATH": os.environ["PATH"]}
    elsewhere = subprocess.run(args, cwd=day.site / "scripts", env=env, capture_output=True, timeout=50)
    check("receipt refused in another folder", elsewhere.returncode, 3)
    other = [word.replace("day-close", "day-open") for word in args]
    check("receipt refused for another protocol", day.run(other).returncode, 3)
    os.utime(receipt, (0, 0))
    reserved()
    check("old receipt removed", receipt.exists(), False)
    check("no marker after refusals", day.marker.exists(), False)


def test_day_close_order():
    text = (TEMPLATE / ".claude/skills/day-close/SKILL.md").read_text().split("## Чеклист Day Close")[0]
    steps = re.findall(STEP, text, re.M)
    check("Day Close: verification, sending, delivery check, marker removal, summary",
          steps[steps.index("10a"):], ["10a", "10a-1", "10b", "10b-1", "10c", "10d", "10e", "11"])
    bodies = dict(zip(steps, re.split(STEP, text, flags=re.M)[2::2]))
    checker = "close_verify_fallback.py"
    check("the checker works before sending only",
          [step for step in steps if checker in bodies[step]], ["10a-1"])
    check("user checks run before sending", "day-close checks" in bodies["10a-1"], True)


def run_case(case, reason):
    day = Day(reason)
    try:
        case(day)
    finally:
        shutil.rmtree(day.site, ignore_errors=True)


def main():
    for reason in ("day-open", "day-close"):
        run_case(test_marker_belongs_to_its_conversation, reason)
    run_case(test_marker_of_an_older_version, "day-close")
    for case in (test_without_the_installed_guard, test_ordinary_commands_pass,
                 test_marker_commands_need_a_request, test_receipts):
        run_case(case, "day-close")
    test_day_close_order()
    for line in adapter_cases.FAILED:
        print("FAIL:", line)
    print(f"passed {adapter_cases.PASSED[0]}, failed {len(adapter_cases.FAILED)}")
    return 1 if adapter_cases.FAILED else 0


if __name__ == "__main__":
    sys.exit(main())
