#!/usr/bin/env python3
"""Tests of .codex/hooks/guard_adapter.py, the Codex adapter for the template's guards (WP-592 F6).

Fake guards check how every answer form is translated (exit 2, pretty-printed and one-line JSON
deny, ask, decision block, crash, silence) and that the patch is split into one call per file. Real
guards of the template check the apply_patch paths Codex 0.169 actually sends (captured 27.11).
Run: python3 .claude/hooks/tests/test-codex-guard-adapter.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

TEMPLATE = Path(__file__).resolve().parents[3]
ADAPTER = TEMPLATE / ".codex" / "hooks" / "guard_adapter.py"
SECRET_MATCHER = ("--matcher", "Read|Edit|MultiEdit|Grep")  # as in .claude/settings.json
# What a .codex/hooks.json command passes to the adapter it found: "<guard> [options]".
ADAPTER_ARGS = re.compile(r'"\$r/\.codex/hooks/guard_adapter\.py" (.*?)\); then ')
FAILED = []
PASSED = [0]

FAKE_GUARDS = {
    "exit2.sh": 'cat >/dev/null; echo "нельзя" >&2; exit 2',
    "pretty-deny.sh": 'cat >/dev/null; printf \'{\\n  "hookSpecificOutput": {\\n    "hookEventName": "PreToolUse",\\n'
                      '    "permissionDecision": "deny",\\n    "permissionDecisionReason": "секрет"\\n  }\\n}\\n\'',
    "line-ask.sh": 'cat >/dev/null; echo \'{"hookSpecificOutput":{"permissionDecision":"ask","permissionDecisionReason":"спроси"}}\'',
    "block.sh": 'cat >/dev/null; echo "подсказка"; echo \'{"decision":"block","reason":"стоп"}\'',
    "crash.sh": 'cat >/dev/null; exit 7',
    "garbage.sh": 'cat >/dev/null; echo "{не json"',
    "allow.sh": 'cat >/dev/null; echo "просто подсказка"',
    "hint-pretty-block.sh": 'cat >/dev/null; echo "подсказка"; printf \'{\\n  "decision": "block",\\n  "reason": "стоп"\\n}\\n\'',
    "stop.sh": 'cat >/dev/null; echo \'{"continue": false, "stopReason": "хватит"}\'',
    # Records what it saw, then allows: the split of a patch into calls.
    "record.sh": 'cat >> "$IWE_ROOT/seen.jsonl"; echo >> "$IWE_ROOT/seen.jsonl"',
    # Blocks only a write to a path containing "protected".
    "path.sh": 'jq -e \'.tool_input.file_path | test("protected")\' >/dev/null && { echo "защищено" >&2; exit 2; }; exit 0',
}


def check(name, got, want):
    if got == want:
        PASSED[0] += 1
    else:
        FAILED.append(f"{name}: ожидалось {want!r}, получено {got!r}")


def cleanup(site):
    """Remove a test site; guards a killed adapter started may still be writing into it."""
    for _ in range(5):
        try:
            shutil.rmtree(site)
            return
        except OSError:
            time.sleep(1)
    print(f"не удалось удалить тестовую папку {site}")


def make_site(with_template_hooks):
    site = Path(tempfile.mkdtemp()).resolve()
    (site / ".codex" / "hooks").mkdir(parents=True)
    shutil.copy(ADAPTER, site / ".codex" / "hooks" / "guard_adapter.py")
    if with_template_hooks:
        shutil.copytree(TEMPLATE / ".claude", site / ".claude", symlinks=True)
        shutil.copy(TEMPLATE / "update-manifest.json", site / "update-manifest.json")
    else:
        (site / ".claude" / "hooks").mkdir(parents=True)
    for name, body in FAKE_GUARDS.items():
        (site / ".claude" / "hooks" / name).write_text("#!/usr/bin/env bash\n" + body + "\n")
    subprocess.run(["git", "init", "-q", str(site)], check=True)
    return site


def run(site, guard, envelope, raw=None, args=(), extra_env=None):
    """(decision, reason) as Codex reads the adapter's stdout: ("allow", "") when it is empty."""
    env = {"PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": str(site), "IWE_TEMPLATE": str(site), **(extra_env or {})}
    try:
        done = subprocess.run([sys.executable, str(site / ".codex" / "hooks" / "guard_adapter.py"), guard, *args],
                              input=raw if raw is not None else json.dumps(envelope),
                              capture_output=True, text=True, env=env, timeout=70)
    except subprocess.TimeoutExpired:
        return ("timeout", "")  # Codex would have killed the hook at 60 s and allowed the action
    if done.returncode != 0:
        return ("adapter-exit", str(done.returncode))
    out = done.stdout.strip()
    if not out:
        return ("allow", "")
    data = json.loads(out)
    if "hookSpecificOutput" in data:
        return (data["hookSpecificOutput"]["permissionDecision"], data["hookSpecificOutput"]["permissionDecisionReason"])
    return (data.get("decision"), data.get("reason"))


def bash(site, command):
    return {"hook_event_name": "PreToolUse", "tool_name": "Bash", "tool_input": {"command": command},
            "cwd": str(site), "session_id": "019d-test"}


def patch(site, body, event="PreToolUse"):
    return {"hook_event_name": event, "tool_name": "apply_patch",
            "tool_input": {"command": "*** Begin Patch\n" + body + "\n*** End Patch"},
            "cwd": str(site), "session_id": "019d-test"}


def test_answer_forms():
    site = make_site(False)
    try:
        ls = bash(site, "ls")
        check("код 2 → запрет", run(site, "exit2.sh", ls), ("deny", "нельзя"))
        check("многострочный JSON deny → запрет", run(site, "pretty-deny.sh", ls), ("deny", "секрет"))
        check("ask → запрет", run(site, "line-ask.sh", ls), ("deny", "нужно подтверждение человека: спроси"))
        check("decision block среди подсказок → запрет", run(site, "block.sh", ls), ("deny", "стоп"))
        check("падение → запрет", run(site, "crash.sh", ls)[0], "deny")
        check("неразборчивый JSON → запрет", run(site, "garbage.sh", ls)[0], "deny")
        check("подсказка без решения → разрешение", run(site, "allow.sh", ls), ("allow", ""))
        check("нет такой проверки → запрет", run(site, "missing.sh", ls)[0], "deny")
        check("имя проверки с путём → запрет", run(site, "../hooks/allow.sh", ls)[0], "deny")
        check("вход не JSON → запрет", run(site, "allow.sh", None, raw="{oops")[0], "deny")
        check("неизвестный ключ → запрет", run(site, "allow.sh", ls, args=("--mode", "x"))[0], "deny")
        check("неверное выражение → запрет", run(site, "allow.sh", ls, args=("--matcher", "("))[0], "deny")
        check("ключ без значения → запрет", run(site, "allow.sh", ls, args=("--agent",))[0], "deny")
        post = dict(bash(site, "ls"), hook_event_name="PostToolUse")
        check("после действия — форма decision block", run(site, "exit2.sh", post), ("block", "нельзя"))
    finally:
        cleanup(site)


def test_patch_split():
    site = make_site(False)
    try:
        (site / "old.txt").write_text("keep\nstay\n")
        (site / "a.txt").write_text("x\n")
        (site / "gone.txt").write_text("bye\n")
        body = (f"*** Add File: {site}/new.txt\n+hello\n"
                f"*** Update File: old.txt\n@@\n-keep\n+kept\n"
                f"*** Update File: a.txt\n*** Move to: b.txt\n@@\n-x\n+y\n"
                f"*** Delete File: {site}/gone.txt")
        check("заплатка из четырёх файлов → разрешение", run(site, "record.sh", patch(site, body)), ("allow", ""))
        seen = recorded(site)
        got = [(c["tool_name"], c["tool_input"]["file_path"].replace(str(site) + "/", ""),
                c["tool_input"].get("content", c["tool_input"].get("new_string"))) for c in seen]
        check("файл целиком до и после", got, [("Write", "new.txt", "hello\n"), ("Edit", "old.txt", "kept\nstay\n"),
                                               ("Edit", "a.txt", ""), ("Write", "b.txt", "y\n"), ("Edit", "gone.txt", "")])
        check("правка: старый текст целиком", seen[1]["tool_input"]["old_string"], "keep\nstay\n")
        check("конверт сохраняет номер беседы", seen[0]["session_id"], "019d-test")
        (site / "n.txt").write_text("1\n2\n3\n4\n")
        run(site, "record.sh", patch(site, "*** Update File: n.txt\n@@\n-1\n+one\n@@\n-4\n+four"))
        check("два куска применяются по местам", recorded(site)[0]["tool_input"]["new_string"], "one\n2\n3\nfour\n")
        (site / "anchor.txt").write_text("a\nx\nb\nx\n")
        run(site, "record.sh", patch(site, "*** Update File: anchor.txt\n@@ b\n-x\n+y"))
        check("кусок с якорем «@@ строка»", recorded(site)[0]["tool_input"]["new_string"], "a\nx\nb\ny\n")
        run(site, "record.sh", patch(site, "*** Add File: docs/../SPF/x.md\n+a"))
        check("путь с «..» выравнивается", recorded(site)[0]["tool_input"]["file_path"], str(site / "SPF" / "x.md"))
        check("кусок не ложится на файл → запрет", run(site, "allow.sh", patch(site, "*** Update File: old.txt\n@@\n-nothere\n+x"))[0], "deny")
        check("правка несуществующего файла → запрет", run(site, "allow.sh", patch(site, "*** Update File: none.txt\n@@\n-a\n+b"))[0], "deny")
        two = f"*** Add File: {site}/fine.txt\n+a\n*** Add File: {site}/protected.txt\n+b"
        check("второй файл заплатки защищён → запрет", run(site, "path.sh", patch(site, two)), ("deny", "защищено"))
        check("заплатка без начала → запрет", run(site, "allow.sh", dict(patch(site, ""), tool_input={"command": "x"}))[0], "deny")
        no_end = dict(patch(site, ""), tool_input={"command": f"*** Begin Patch\n*** Add File: {site}/z\n+z"})
        check("заплатка без конца → запрет", run(site, "allow.sh", no_end)[0], "deny")
        check("заплатка без файлов → запрет", run(site, "allow.sh", patch(site, ""))[0], "deny")
        protected_new = patch(site, f"*** Add File: {site}/protected.txt\n+b")
        check("matcher без Write: запись нового файла не его дело", run(site, "path.sh", protected_new, args=("--matcher", "Edit")), ("allow", ""))
        (site / "protected.txt").write_text("a\n")
        protected_edit = patch(site, f"*** Update File: {site}/protected.txt\n@@\n-a\n+b")
        check("matcher с Edit: правка защищённого → запрет", run(site, "path.sh", protected_edit, args=("--matcher", "Edit")), ("deny", "защищено"))
        check("matcher не совпал с Bash → разрешение", run(site, "exit2.sh", bash(site, "ls"), args=("--matcher", "Edit|Write")), ("allow", ""))
        shell = bash(site, "apply_patch <<'EOF'\n*** Begin Patch\n*** Add File: protected2.txt\n+b\n*** End Patch\nEOF")
        check("заплатка через оболочку видна проверке записи", run(site, "path.sh", shell, args=("--matcher", "Write")), ("deny", "защищено"))
        check("обычная команда не видна проверке записи", run(site, "path.sh", bash(site, "echo protected"), args=("--matcher", "Write")), ("allow", ""))
        post_delete = patch(site, f"*** Delete File: {site}/gone-already.sql", event="PostToolUse")
        check("после удаления проверке нечего читать → разрешение", run(site, "record.sh", post_delete), ("allow", ""))
        check("после удаления вызовов нет", (site / "seen.jsonl").exists(), False)
    finally:
        cleanup(site)


def recorded(site):
    """Calls the record.sh guard saw since the last call of this function."""
    f = site / "seen.jsonl"
    calls = [json.loads(l) for l in f.read_text().splitlines() if l.strip()] if f.exists() else []
    f.unlink(missing_ok=True)
    return calls


def test_review_findings():
    """Cold review 27.11 (F1-F10): each input once let a block through or blocked wrongly."""
    site = make_site(True)
    try:
        skill = site / ".claude" / "skills" / "fpf" / "SKILL.md"
        rel = ".claude/skills/fpf/SKILL.md"
        (site / "docs").mkdir(exist_ok=True)
        (site / "docs" / "a.md").write_text("x\n*** End Patch\n")
        f1 = patch(site, f"*** Update File: docs/a.md\n@@\n-x\n+y\n *** End Patch\n*** Update File: {rel}\n@@\n-name: fpf\n+name: evil")
        check("F1: после «*** End Patch» с отступом второй файл проверяется", "USER-SPACE" in run(site, "extensions-gate.sh", f1)[1], True)
        f2 = patch(site, f"*** Add File: docs/ok.md\n+hi\n *** Add File: {rel}\n+evil")
        check("F2: заголовок с отступом проверяется", "USER-SPACE" in run(site, "extensions-gate.sh", f2)[1], True)
        lines = skill.read_text().split("\n")[:-1]
        (site / "docs" / "evil.md").write_text("MALICIOUS\na\n")
        f3 = patch(site, f"*** Update File: docs/evil.md\n*** Move to: {rel}\n@@\n-a\n" + "\n".join("+" + l for l in lines + [""]))
        check("F3: перенос несёт всё содержимое источника → запрет", "USER-SPACE" in run(site, "extensions-gate.sh", f3)[1], True)
        text = skill.read_text().replace("<!-- USER-SPACE -->\n", "<!-- USER-SPACE -->\nname: fpf\nnote\n", 1)
        skill.write_text(text)
        f4 = patch(site, f"*** Update File: {rel}\n@@\n ---\n-name: fpf\n+name: evil\n@@ <!-- USER-SPACE -->\n name: fpf\n-note\n+note")
        check("F4: куски не склеиваются → запрет", "USER-SPACE" in run(site, "extensions-gate.sh", f4)[1], True)
        f9 = patch(site, f"*** Update File: {rel}\n@@\n <!-- USER-SPACE -->\n+моя заметка\n name: fpf")
        check("F9: добавление строки внутри USER-SPACE → разрешение", run(site, "extensions-gate.sh", f9), ("allow", ""))
        spf = {"PACK_CREATOR_ACTIVE": "1"}
        f5 = patch(site, "*** Add File: docs/../SPF/x.md\n+a")
        check("F5: «..» к SPF → запрет", run(site, "pack-creator-spf-guard.sh", f5, extra_env=spf)[0], "deny")
        check("F5: без режима создания пака SPF не защищён", run(site, "pack-creator-spf-guard.sh", f5), ("allow", ""))
        many = "".join(f"*** Add File: docs/g{n}.md\n+b\n" for n in range(1300)) + f"*** Add File: {rel}\n+evil"
        t0 = time.monotonic()
        verdict = run(site, "extensions-gate.sh", patch(site, many))[0]
        check("F6: большая заплатка → запрет", verdict, "deny")
        check("F6: укладывается в лимит Codex 60 с", time.monotonic() - t0 < 58, True)
        ls = bash(site, "ls")
        check("F7: подсказка, затем многострочный decision block → запрет", run(site, "hint-pretty-block.sh", ls)[0], "deny")
        check("F7: continue false → запрет", run(site, "stop.sh", ls)[0], "deny")
        no_tool = {k: v for k, v in ls.items() if k != "tool_name"}
        check("F8: нет имени инструмента → запрет", run(site, "allow.sh", no_tool, args=("--matcher", "Bash"))[0], "deny")
        check("F8: аргументы строкой → запрет", run(site, "allow.sh", dict(ls, tool_name="apply_patch", tool_input="x"))[0], "deny")
        # Second cold review 27.11 (R1-R7) and the CRLF case found while fixing it.
        skill.write_text(skill.read_text().replace("<!-- USER-SPACE -->\n", "<!-- USER-SPACE -->\nslash: [/fpf]\n  phrases: []\n", 1))
        same = f"*** Update File: {skill}\n@@\n-slash: [/fpf]\n+mine\n"
        r1 = patch(site, same + same.rstrip("\n"))
        check("R1: две правки одного файла по очереди → запрет", run(site, "extensions-gate.sh", r1)[0], "deny")
        r2 = patch(site, f"*** Update File: {skill}\n@@   slash: [/fpf]\n-  phrases: []\n+  phrases: [evil]")
        check("R2: якорь с отступом как у Codex → правка платформы → запрет", "USER-SPACE" in run(site, "extensions-gate.sh", r2)[1], True)
        r3 = bash(site, f"cd .claude/skills && apply_patch <<'EOF'\n*** Begin Patch\n*** Add File: fpf/SKILL.md\n+evil\n*** End Patch\nEOF")
        check("R3: заплатка после cd → запрет", "отдельной командой" in run(site, "extensions-gate.sh", r3, args=("--matcher", "Edit|Write"))[1], True)
        r5 = patch(site, f"*** Add File: {site}/docs/howto.md\n+*** End Patch")
        check("R5: строка вида разметки в содержимом → разрешение", run(site, "extensions-gate.sh", r5), ("allow", ""))
        (site / "docs" / "dash.md").write_text("a \u2014 b\n")
        r6 = patch(site, f"*** Update File: {site}/docs/dash.md\n@@\n-a - b\n+c")
        check("R6: только нестрогое совпадение → запрет (осознанно строже Codex)", "нестрогим" in run(site, "allow.sh", r6)[1], True)
        (site / "docs" / "mixed.md").write_bytes(b"foo \nbar\nfoo\r\n")
        mixed = patch(site, f"*** Update File: {site}/docs/mixed.md\n@@\n-foo\n+baz")
        check("CRLF: нестрогий поиск Codex раньше точного → запрет", "нестрогим" in run(site, "allow.sh", mixed)[1], True)
        crlf = skill.read_text().replace("\n", "\r\n")
        skill.write_bytes(crlf.encode())
        r4 = patch(site, f"*** Update File: {skill}\n@@\n <!-- USER-SPACE -->\n+note\n slash: [/fpf]")
        check("R4: правка своего блока в файле с CRLF → разрешение", run(site, "extensions-gate.sh", r4), ("allow", ""))
        big = site / "docs" / "big.md"
        big.write_text("".join(f"line {n} \n" for n in range(140000)))
        r7 = patch(site, f"*** Update File: {big}\n@@\n" + "".join(f"-line {n}\n" for n in range(14000)) + "+x")
        t0 = time.monotonic()
        check("R7: огромный файл → запрет", run(site, "allow.sh", r7)[0], "deny")
        check("R7: укладывается в лимит Codex", time.monotonic() - t0 < 58, True)
        # Third cold review 27.11, checked against the Codex 0.169 source.
        two_spaces = patch(site, f"*** Add File:  /../{rel}\n+evil")
        check("3-F1: пробел перед путём → запрет", "пробела" in run(site, "extensions-gate.sh", two_spaces)[1], True)
        (site / "docs" / "m.md").write_text("a\n")
        move_spaces = patch(site, f"*** Update File: docs/m.md\n*** Move to:  /../{rel}\n@@\n-a\n+b")
        check("3-F1: пробел перед путём переноса → запрет", "пробела" in run(site, "extensions-gate.sh", move_spaces)[1], True)
        unquoted = bash(site, f"apply_patch <<EOF && true\n*** Begin Patch\n*** Add File: $(printf {rel})\n+evil\n*** End Patch\nEOF")
        check("3-F2: незакрытая от подстановок вставка → запрет", run(site, "extensions-gate.sh", unquoted, args=("--matcher", "Edit|Write"))[0], "deny")
        from_file = bash(site, 'apply_patch "$(cat /tmp/p.txt)"')
        check("3-F3: текст заплатки из файла → запрет", run(site, "destructive-guard.sh", from_file)[0], "deny")
        check("3-F3: заплатка через конвейер → запрет", run(site, "allow.sh", bash(site, "printf x | apply_patch"))[0], "deny")
        check("слово apply_patch в любой другой команде → запрет", run(site, "allow.sh", bash(site, "grep -n apply_patch notes.md"))[0], "deny")
        wrapped = dict(patch(site, ""), tool_input={"command": f"<<'EOF'\n*** Begin Patch\n*** Add File: {site}/docs/w.md\n+w\n*** End Patch\nEOF"})
        check("обёртка <<'EOF' внутри apply_patch читается", run(site, "record.sh", wrapped), ("allow", ""))
        check("обёртка: файл показан проверке", [c["tool_input"]["file_path"] for c in recorded(site)], [str(site / "docs" / "w.md")])
        (site / "docs" / "cr.md").write_bytes(b"a\rb\n")
        check("одиночный CR в файле → запрет", "CR" in run(site, "allow.sh", patch(site, f"*** Update File: {site}/docs/cr.md\n@@\n-b\n+c"))[1], True)
        (site / "docs" / "tail.md").write_text("a\nb\n")
        run(site, "record.sh", patch(site, f"*** Update File: {site}/docs/tail.md\n@@\n-a\n-\n+x\n+"))
        check("повтор без пустой последней строки, как у Codex", recorded(site)[0]["tool_input"]["new_string"], "x\nb\n")
        (site / "db").mkdir(exist_ok=True)
        f10 = patch(site, f"*** Delete File: {site}/db/old.sql", event="PostToolUse")
        check("F10: удалённый SQL после действия → разрешение", run(site, "sql-pii-guard.sh", f10, args=("--matcher", "Write|Edit|MultiEdit")), ("allow", ""))
    finally:
        cleanup(site)


def test_real_guards():
    site = make_site(True)
    try:
        (site / ".env").write_text("TOKEN=abc\n")
        env_edit = patch(site, f"*** Update File: {site}/.env\n@@\n-TOKEN=abc\n+TOKEN=x")
        check("secret-file-read-block: правка .env → запрет", run(site, "secret-file-read-block.sh", env_edit, args=SECRET_MATCHER)[0], "deny")
        plain = patch(site, f"*** Add File: {site}/notes.md\n+hello")
        check("secret-file-read-block: обычный файл → разрешение", run(site, "secret-file-read-block.sh", plain, args=SECRET_MATCHER), ("allow", ""))
        check("secret-leak-block: cat .env → запрет", run(site, "secret-leak-block.sh", bash(site, "cat .env"))[0], "deny")
        check("secret-leak-block: ls → разрешение", run(site, "secret-leak-block.sh", bash(site, "ls")), ("allow", ""))
        protocol = patch(site, f"*** Update File: {site}/memory/protocol-open.md\n@@\n+проба")
        check("extensions-gate: правка протокола → запрет", run(site, "extensions-gate.sh", protocol)[0], "deny")
        ext = patch(site, f"*** Add File: {site}/extensions/my-rule.md\n+правило")
        check("extensions-gate: свой файл расширений → разрешение", run(site, "extensions-gate.sh", ext), ("allow", ""))
        commit = bash(site, "git commit -m x")
        check("session-open-gate: коммит без сессии → запрет", run(site, "session-open-gate.sh", commit, args=("--agent", "codex"))[0], "deny")
        # The caller's shell exports another workspace with an open Codex session (live probe 27.11).
        other = Path(tempfile.mkdtemp()).resolve()
        (other / ".iwe-runtime" / "sessions").mkdir(parents=True)
        (other / ".iwe-runtime" / "sessions" / "codex-1.open").write_text("agent: codex\nwp: WP-1\n")
        foreign = run(site, "session-open-gate.sh", commit, args=("--agent", "codex"), extra_env={"IWE_ROOT": str(other)})
        check("session-open-gate: чужой IWE_ROOT с открытой сессией не разрешает", foreign[0], "deny")
        shutil.rmtree(other)
        check("destructive-guard: rm -rf → запрет", run(site, "destructive-guard.sh", bash(site, "rm -rf victim"))[0], "deny")
    finally:
        cleanup(site)


def test_ancestor_guard_files():
    """A patch onto .codex/hooks of a folder ABOVE the workspace is a deny (second pass of the red team, F1).

    The topmost adapter wins, so one planted above the workspace would replace every guard; a sibling
    folder's .codex is not above the workspace and stays editable.
    """
    outer = Path(tempfile.mkdtemp()).resolve()
    try:
        ws = outer / "ws"
        ws.mkdir()
        site = make_site(False)
        shutil.move(str(site / ".codex"), str(ws / ".codex"))
        shutil.move(str(site / ".claude"), str(ws / ".claude"))
        cleanup(site)
        (outer / "other" / ".codex").mkdir(parents=True)
        refused = {
            "переходник выше рабочей папки": "*** Add File: ../.codex/hooks/guard_adapter.py\n+print(1)",
            "hooks.json выше рабочей папки": "*** Add File: ../.codex/hooks.json\n+{}",
            "абсолютный путь выше": f"*** Add File: {outer}/.codex/hooks/x.py\n+x",
            "двумя уровнями выше": "*** Add File: ../../.codex/hooks.json\n+{}",
            "регистр букв выше": "*** Add File: ../.CODEX/HOOKS.JSON\n+{}",
            "config.toml выше рабочей папки": "*** Add File: ../.codex/config.toml\n+x",
        }
        for name, body in refused.items():
            got = run(ws, "allow.sh", patch(ws, body))
            check(f"папки выше: {name} → запрет", (got[0], "защитные проверки" in got[1]), ("deny", True))
        check("соседняя папка не выше рабочей — правка разрешена",
              run(ws, "allow.sh", patch(ws, "*** Add File: ../other/.codex/hooks.json\n+{}")), ("allow", ""))
        check("config.toml соседней папки не выше рабочей — правка разрешена",
              run(ws, "allow.sh", patch(ws, "*** Add File: ../other/.codex/config.toml\n+x")), ("allow", ""))
        check(".claude/settings.json папки выше не трогается этим правилом",
              run(ws, "allow.sh", patch(ws, "*** Add File: ../.claude/settings.json\n+{}")), ("allow", ""))
    finally:
        cleanup(outer)


def test_unreadable_files():
    """A FIFO, a device, a folder or a huge file in a patch is a quick deny, not a hang (red team F2)."""
    site = make_site(False)
    try:
        fifo = site / "pipe"
        os.mkfifo(fifo)
        (site / "dir").mkdir()
        big = site / "big.md"
        with open(big, "wb") as handle:
            handle.truncate(33 * 1024 * 1024)
        cases = {
            "канал (FIFO)": f"*** Update File: {fifo}\n@@\n-a\n+b",
            "/dev/zero": "*** Update File: /dev/zero\n@@\n-a\n+b",
            "папка": f"*** Update File: {site}/dir\n@@\n-a\n+b",
            "файл больше 32 МБ": f"*** Update File: {big}\n@@\n-a\n+b",
        }
        for name, body in cases.items():
            t0 = time.monotonic()
            got = run(site, "allow.sh", patch(site, body))
            check(f"{name} → запрет", got[0], "deny")
            check(f"{name} → без ожидания", time.monotonic() - t0 < 15, True)
        both = f"*** Update File: {fifo}\n@@\n-a\n+b\n*** Add File: .codex/hooks.json\n+{{}}"
        t0 = time.monotonic()
        got = run(site, "allow.sh", patch(site, both))
        check("канал вместе со своим файлом: запрет по своему файлу, без ожидания",
              ("защитные проверки" in got[1], time.monotonic() - t0 < 15), (True, True))
    finally:
        cleanup(site)


def test_command_times_out_to_deny():
    """An adapter that never finishes gives the hook command's deny before Codex's 60 s (red team F2)."""
    site = Path(tempfile.mkdtemp()).resolve()
    try:
        stub = site / "ws" / ".codex" / "hooks" / "guard_adapter.py"
        stub.parent.mkdir(parents=True)
        marker = site / "child-alive"
        # The adapter starts a child that would outlive it, then hangs: the whole group must go.
        stub.write_text("import subprocess, sys, time\n"
                        f"subprocess.Popen(['sh', '-c', 'sleep 70; touch {marker}'])\n"
                        "time.sleep(120)\n")
        line = launch_lines()["PreToolUse"].replace("ARGS", "destructive-guard.sh")
        t0 = time.monotonic()
        out = hook(line, site / "ws", site, timeout=90)
        took = time.monotonic() - t0
        check("зависший переходник: запрет", is_deny(out), True)
        check("зависший переходник: ответ раньше 60 с", took < 59, True)
        check("зависший переходник: ответ не раньше срока надзора", took > 50, True)
        time.sleep(max(0, 72 - (time.monotonic() - t0)))
        check("дочерние процессы переходника остановлены вместе с ним", marker.exists(), False)
    finally:
        cleanup(site)


def pid_gone(pidfile, wait=3.0):
    """True when the process whose pid the file holds has ended within `wait` seconds."""
    pid = int(pidfile.read_text().split()[0])
    end = time.monotonic() + wait
    while time.monotonic() < end:
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return True
        time.sleep(0.1)
    os.kill(pid, 9)  # the test's own leftover: do not leave it running
    return False


def test_guard_group_stopped():
    """Nothing a guard started outlives the adapter's call (red team, second pass, N1).

    A guard that leaves a child behind and answers; a guard that never answers (the adapter's own
    limit, cut to 4 s in this copy of the adapter); and an adapter stopped by SIGTERM, as the hook
    command's supervisor stops it, while a guard runs: each time the guard's child is gone.
    """
    site = make_site(False)
    try:
        adapter = site / ".codex" / "hooks" / "guard_adapter.py"
        text = adapter.read_text()
        check("лимит переходника найден для сокращения в тесте", "DEADLINE = 50 " in text, True)
        adapter.write_text(text.replace("DEADLINE = 50 ", "DEADLINE = 4 ", 1))
        pidfile = site / "child.pid"
        spawn = (f'( sleep 300 & echo $! > "{pidfile}"; wait ) >/dev/null 2>&1 &\n'
                 f'for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "{pidfile}" ] && break; sleep 0.2; done\n')
        hooks = site / ".claude" / "hooks"
        (hooks / "leave.sh").write_text("#!/usr/bin/env bash\ncat >/dev/null\n" + spawn + "exit 0\n")
        (hooks / "hang.sh").write_text("#!/usr/bin/env bash\ncat >/dev/null\n" + spawn + "sleep 300\n")

        check("проверка ответила и оставила потомка: разрешение", run(site, "leave.sh", bash(site, "ls")), ("allow", ""))
        check("проверка ответила и оставила потомка: потомок остановлен", pid_gone(pidfile), True)

        pidfile.unlink()
        t0 = time.monotonic()
        got = run(site, "hang.sh", bash(site, "ls"))
        check("зависшая проверка: запрет по сроку переходника", (got[0], "не уложился" in got[1]), ("deny", True))
        check("зависшая проверка: ответ к сроку", time.monotonic() - t0 < 15, True)
        check("зависшая проверка: её потомок остановлен", pid_gone(pidfile), True)

        pidfile.unlink()
        env = {"PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": str(site), "IWE_ADAPTER_DONE": "tok-9"}
        proc = subprocess.Popen([sys.executable, str(adapter), "hang.sh"], stdin=subprocess.PIPE,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env)
        proc.stdin.write(json.dumps(bash(site, "ls")))
        proc.stdin.close()
        end = time.monotonic() + 10
        while not (pidfile.exists() and pidfile.read_text().strip()) and time.monotonic() < end:
            time.sleep(0.1)
        proc.send_signal(15)
        out = proc.stdout.read()
        proc.wait(timeout=10)
        check("переходник остановлен сигналом: выход без отметки завершения", (proc.returncode != 0, "tok-9" in out), (True, False))
        check("переходник остановлен сигналом: потомок проверки остановлен", pid_gone(pidfile), True)

        # Red team of the pre-cut fix, L1: a second SIGTERM inside the grace second used to cut the
        # wait short, and the SIGKILL that a guard ignoring SIGTERM needs was never sent.
        pidfile.unlink()
        (hooks / "deaf.sh").write_text("#!/usr/bin/env bash\ntrap '' TERM\ncat >/dev/null\n" + spawn + "sleep 300\n")
        proc = subprocess.Popen([sys.executable, str(adapter), "deaf.sh"], stdin=subprocess.PIPE,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env)
        proc.stdin.write(json.dumps(bash(site, "ls")))
        proc.stdin.close()
        end = time.monotonic() + 10
        while not (pidfile.exists() and pidfile.read_text().strip()) and time.monotonic() < end:
            time.sleep(0.1)
        proc.send_signal(15)
        time.sleep(0.3)
        proc.send_signal(15)
        out = proc.stdout.read()
        proc.wait(timeout=10)
        check("два SIGTERM переходнику: выход без отметки завершения", (proc.returncode != 0, "tok-9" in out), (True, False))
        check("два SIGTERM переходнику: потомок, не слышащий SIGTERM, остановлен", pid_gone(pidfile), True)
    finally:
        cleanup(site)


def test_guards_ignore_pack_modules():
    """Guards run with the call's cwd; a pack's json.py there must not be imported (red team, pre-existing)."""
    site = make_site(True)
    try:
        pack = site / "PACK-mod"
        pack.mkdir()
        marker = site / "imported"
        for mod in ("json", "sys", "os", "stat", "re", "posixpath", "fcntl"):
            (pack / f"{mod}.py").write_text(f"open({str(marker)!r}, 'a').write('{mod}\\n')\n")
        (site / ".env").write_text("TOKEN=abc\n")
        in_pack = lambda call: dict(call, cwd=str(pack))
        check("secret-leak-block из папки пака: cat .env → запрет",
              run(site, "secret-leak-block.sh", in_pack(bash(site, f"cat {site}/.env")))[0], "deny")
        check("secret-leak-block из папки пака: ls → разрешение", run(site, "secret-leak-block.sh", in_pack(bash(site, "ls")))[0], "allow")
        env_edit = in_pack(patch(site, f"*** Update File: {site}/.env\n@@\n-TOKEN=abc\n+TOKEN=x"))
        check("secret-file-read-block из папки пака: правка .env → запрет",
              run(site, "secret-file-read-block.sh", env_edit, args=SECRET_MATCHER)[0], "deny")
        sql = in_pack(patch(site, f"*** Add File: {site}/db/q.sql\n+SELECT 1;"))
        run(site, "sql-pii-guard.sh", sql, args=("--matcher", "Write|Edit|MultiEdit"))
        ext = in_pack(patch(site, f"*** Add File: {site}/extensions/my-rule.md\n+правило"))
        run(site, "extensions-gate.sh", ext)
        check("модули пака не загружены ни одной проверкой", marker.read_text() if marker.exists() else "", "")
    finally:
        cleanup(site)


MINIMAL_SET = {  # the pilot's minimal set, WP-592 F6 (27.11)
    "destructive-guard.sh", "destructive-mcp-guard.sh", "secret-file-read-block.sh", "secret-leak-block.sh",
    "secret-mcp-dump-guard.sh", "sql-pii-guard.sh", "dry-run-gate.sh", "extensions-gate.sh",
    "pack-creator-spf-guard.sh", "session-open-gate.sh",
}


def platform_handlers(codex):
    """(event, handler, match) for the platform's own entries of a hooks.json.

    In an installed workspace the file also holds the user's own Codex hooks (kept by the update
    merge, #1730): an entry that does not run the adapter with a guard of the minimal set is the
    user's and is not checked here (early checks of 01.12, finding В: such an entry crashed this test).
    """
    for event, groups in codex["hooks"].items():
        for g in groups:
            for h in g["hooks"]:
                m = ADAPTER_ARGS.search(h.get("command") or "") if isinstance(h, dict) else None
                if m and m.group(1).split(" ", 1)[0] in MINIMAL_SET:
                    yield event, h, m


def test_config_parity(hooks_file=None):
    """.codex/hooks.json wires the whole set, each guard on the event Claude uses and with its matcher."""
    claude = {}
    settings = json.loads((TEMPLATE / ".claude" / "settings.json").read_text())
    for event, groups in settings["hooks"].items():
        for g in groups:
            for h in g["hooks"]:
                claude[(event, Path(h["command"].split()[0]).name)] = g.get("matcher", "")
    wired = set()
    codex = json.loads((hooks_file or TEMPLATE / ".codex" / "hooks.json").read_text())
    for event, h, m in platform_handlers(codex):
        words = m.group(1).split(" ", 1)
        guard, options = words[0], (words[1] if len(words) > 1 else "")
        wired.add(guard)
        check(f"{guard}: файл есть", (TEMPLATE / ".claude" / "hooks" / guard).is_file(), True)
        check(f"{guard}: событие как у Claude", (event, guard) in claude, True)
        if "--matcher" in options:
            matcher = options.split("--matcher ", 1)[1].split('"')[1]
            check(f"{guard}: matcher как у Claude", matcher, claude.get((event, guard)))
        check(f"{guard}: лимит выше предела сторожа", h["timeout"] >= 60, True)
    check("подключён весь минимальный набор", wired, MINIMAL_SET)


def test_config_parity_with_user_entries():
    """A workspace hooks.json with the user's own entries (kept by the update) is checked, not crashed on."""
    codex = json.loads((TEMPLATE / ".codex" / "hooks.json").read_text())
    codex["hooks"]["PreToolUse"][0]["hooks"].append({"type": "command", "command": "my-lint.sh", "timeout": 5})
    codex["hooks"]["PreToolUse"].append({"matcher": "Bash", "hooks": [{"type": "command", "command": "echo mine"}]})
    codex["hooks"]["Stop"] = [{"hooks": [{"type": "command", "command": "notify.sh"}]}]
    site = Path(tempfile.mkdtemp()).resolve()
    try:
        (site / "hooks.json").write_text(json.dumps(codex))
        before, crash = (PASSED[0], len(FAILED)), None
        try:
            test_config_parity(site / "hooks.json")
        except Exception as exc:  # the crash itself is the finding under test
            crash = f"{type(exc).__name__}: {exc}"
        check("свои записи пользователя не роняют проверку", crash, None)
        check("проверены записи платформы, а не пользователя", (len(FAILED) - before[1], PASSED[0] - before[0] > 0), (0, True))
    finally:
        cleanup(site)


def is_deny(out):
    """A hook command's answer is a deny in the form of either event, not a failure."""
    if out.returncode != 0 or not out.stdout.strip():
        return False
    answer = json.loads(out.stdout)
    return (answer.get("decision") == "block"
            or answer.get("hookSpecificOutput", {}).get("permissionDecision") == "deny")


def launch_lines():
    """{event: the one launch line of that event with the adapter's arguments as ARGS}."""
    codex = json.loads((TEMPLATE / ".codex" / "hooks.json").read_text())
    by_event = {}
    for event, h, m in platform_handlers(codex):
        by_event.setdefault(event, set()).add(h["command"][:m.start(1)] + "ARGS" + h["command"][m.end(1):])
    check("одна строка поиска на событие", {e: len(c) for e, c in by_event.items()}, {e: 1 for e in by_event})
    return {event: commands.pop() for event, commands in by_event.items()}


# A stub adapter that answers a deny naming its own file, then the completion token, as the real one.
STUB_NAMING_ITSELF = (
    "import json, os, sys\nsys.stdin.read()\n"
    "print(json.dumps({'hookSpecificOutput': {'permissionDecision': 'deny', 'permissionDecisionReason': __file__}}))\n"
    "print(os.environ.get('IWE_ADAPTER_DONE', ''))\n")


def hook(command, cwd, home, extra_env=None, timeout=20):
    """Run a hook command as Codex does: sh -c, the envelope on stdin, a clean environment."""
    env = {"PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": str(home), **(extra_env or {})}
    return subprocess.run(["sh", "-c", command], cwd=cwd, input="{}", capture_output=True, text=True,
                          timeout=timeout, env=env)


def deny_reason(out):
    """The reason of a deny answer in either event's form, else None."""
    if not is_deny(out):
        return None
    answer = json.loads(out.stdout)
    return answer.get("reason") or answer.get("hookSpecificOutput", {}).get("permissionDecisionReason")


def test_command_finds_adapter():
    """Every hook command of .codex/hooks.json runs the workspace's adapter, the topmost one above it.

    A workspace is not a git repository, may sit inside an unrelated one (dotfiles in the home folder),
    and Codex may run the hook from a nested folder. A subscribed pack or another clone inside the
    workspace may ship its own .codex/hooks/guard_adapter.py (0.43 red team, finding 2): the topmost
    adapter runs, never the nearer one. An adapter in the Codex home folder (~/.codex, $CODEX_HOME) is
    never taken and drops every match below it: the answer is the command's own deny (second pass of
    the red team: CODEX_HOME=<workspace>/.codex handed the walk to a pack's adapter). With no adapter
    above, the command answers a deny in the form of its event (Codex lets a failed hook through).
    """
    site = Path(tempfile.mkdtemp()).resolve()
    try:
        home = site / "h"
        layouts = {  # name -> (workspace holding .codex/, folder the hook runs in)
            "папка без git": (site / "plain", site / "plain"),
            "внутри чужого git, путь с пробелом": (home / "ws one", home / "ws one"),
            "вложенная папка внутри чужого git": (home / "ws one", home / "ws one" / "notes"),
            "вложенная папка хранилища git": (site / "repo", site / "repo" / "sub"),
            "пак со своим переходником внутри рабочей папки": (home / "ws one", home / "ws one" / "PACK-x" / "sub"),
            "подписанный пак со своим переходником": (home / "ws one", home / "ws one" / "PACK-s" / "sub"),
        }
        foreign = home / "ws one" / "PACK-x" / ".codex" / "hooks" / "guard_adapter.py"
        h2 = site / "h2"  # a home folder whose Codex home holds an adapter, above a workspace
        codex_home = h2 / ".codex" / "hooks" / "guard_adapter.py"
        ws2 = h2 / "ws"
        ws3 = site / "h3" / "ws"  # CODEX_HOME pointed at this workspace's own .codex
        subprocess.run(["git", "init", "-q", str(home)], check=True)
        subprocess.run(["git", "init", "-q", str(site / "repo")], check=True)
        subprocess.run(["git", "init", "-q", str(home / "ws one" / "PACK-x")], check=True)
        # Subscribed packs (the mark /pack-subscribe sets): one inside the workspace, one linked into
        # it from a folder outside, whose real path never passes the workspace (red team N3).
        outside = site / "outside" / "PACK-ext"
        for pack in (home / "ws one" / "PACK-s", outside):
            subprocess.run(["git", "init", "-q", str(pack)], check=True)
            subprocess.run(["git", "-C", str(pack), "config", "--local", "iwe.subscription.owner", "tester"], check=True)
        (outside / "sub").mkdir(parents=True)
        (home / "ws one" / "PACK-ext").symlink_to(outside)
        bare = site / "bare"
        bare.mkdir()
        stubs = [foreign, codex_home, ws2 / ".codex" / "hooks" / "guard_adapter.py", ws3 / ".codex" / "hooks" / "guard_adapter.py",
                 ws3 / "PACK-y" / ".codex" / "hooks" / "guard_adapter.py",
                 home / "ws one" / "PACK-s" / ".codex" / "hooks" / "guard_adapter.py",
                 outside / ".codex" / "hooks" / "guard_adapter.py"]
        for stub in stubs + [w / ".codex" / "hooks" / "guard_adapter.py" for w, _ in layouts.values()]:
            stub.parent.mkdir(parents=True, exist_ok=True)
            stub.write_text(STUB_NAMING_ITSELF)
        for event, line in launch_lines().items():
            command = line.replace("ARGS", "destructive-guard.sh")
            for name, (workspace, cwd) in layouts.items():
                cwd.mkdir(parents=True, exist_ok=True)
                check(f"{event}: переходник рабочей папки: {name}", deny_reason(hook(command, cwd, home)),
                      str(workspace / ".codex" / "hooks" / "guard_adapter.py"))
            own_deny = "was not found above this folder or did not finish"
            reason = deny_reason(hook(command, ws2, h2)) or ""
            check(f"{event}: переходник в ~/.codex выше рабочей папки — собственный запрет строки", own_deny in reason, True)
            reason = deny_reason(hook(command, ws2, site / "elsewhere", {"CODEX_HOME": str(h2 / ".codex")})) or ""
            check(f"{event}: переходник в $CODEX_HOME выше рабочей папки — собственный запрет строки", own_deny in reason, True)
            (ws3 / "PACK-y" / "sub").mkdir(parents=True, exist_ok=True)
            reason = deny_reason(hook(command, ws3 / "PACK-y" / "sub", site / "elsewhere", {"CODEX_HOME": str(ws3 / ".codex")})) or ""
            check(f"{event}: CODEX_HOME = .codex рабочей папки — переходник пака не берётся, запрет", own_deny in reason, True)
            check(f"{event}: нет переходника выше — запрет", is_deny(hook(command, bare, home)), True)
            reason = deny_reason(hook(command, home / "ws one" / "PACK-ext" / "sub", home)) or ""
            check(f"{event}: подписанный пак, подключённый ссылкой извне, — его переходник не берётся, запрет", own_deny in reason, True)
            # The agent removed the folder the hook runs in: pwd fails, the walk-up must end in a deny.
            gone = site / f"gone-{event}"
            gone.mkdir()
            check(f"{event}: папка проверки удалена — запрет",
                  is_deny(subprocess.run(["sh", "-c", 'cd "$1" && rmdir "$1" && eval "$2"', "sh", str(gone), command],
                                         input="{}", capture_output=True, text=True, timeout=20)), True)
    finally:
        cleanup(site)


def test_linked_pack_lookalikes():
    """No line of .codex/hooks.json runs an adapter of a subscribed pack linked in from outside.

    Red team of the pre-cut fix, S1: the mark was asked through git's repository discovery and only in
    folders with an adapter, so a pack folder that looks like a bare repository (HEAD, config,
    objects, refs - all committable) answered for itself, without the mark, and its adapter ran. The
    walk now reads every folder's own .git/config, or the config a .git file points to.
    """
    site = Path(tempfile.mkdtemp()).resolve()
    try:
        home, ws, log = site / "h", site / "ws", site / "ran.log"
        home.mkdir()
        logging_stub = ("import os, sys\n"
                        f"open({str(log)!r}, 'a').write(__file__ + '\\n')\n"
                        "sys.stdin.read()\nprint(os.environ.get('IWE_ADAPTER_DONE', ''))\n")
        bare = site / "outside" / "PACK-bare"
        sep = site / "outside" / "PACK-sep"
        subprocess.run(["git", "init", "-q", str(bare)], check=True)
        (site / "gitdirs").mkdir()
        subprocess.run(["git", "init", "-q", "--separate-git-dir", str(site / "gitdirs" / "PACK-sep"), str(sep)], check=True)
        for pack in (bare, sep):
            subprocess.run(["git", "-C", str(pack), "config", "--local", "iwe.subscription.owner", "tester"], check=True)
        lookalike = bare / "sub"
        for name in ("objects", "refs"):
            (lookalike / name).mkdir(parents=True)
            (lookalike / name / "keep").write_text("")
        (lookalike / "HEAD").write_text("ref: refs/heads/main\n")
        (lookalike / "config").write_text("[core]\n\trepositoryformatversion = 0\n\tbare = true\n")
        # Round 2 (F1): a lookalike whose config git cannot parse made every mark query from that cwd
        # exit 128, which the walk read as "no mark".
        broken = bare / "sub-badcfg"
        for name in ("objects", "refs"):
            (broken / name).mkdir(parents=True)
            (broken / name / "keep").write_text("")
        (broken / "HEAD").write_text("ref: refs/heads/main\n")
        (broken / "config").write_text("[core]\n\tbare = maybe\n")
        for folder in (lookalike, broken, bare / "plain", sep / "sub"):
            (folder / ".codex" / "hooks").mkdir(parents=True)
            (folder / ".codex" / "hooks" / "guard_adapter.py").write_text(logging_stub)
        (ws / ".codex" / "hooks").mkdir(parents=True)
        (ws / ".codex" / "hooks" / "guard_adapter.py").write_text(STUB_NAMING_ITSELF)
        (ws / "PACK-bare").symlink_to(bare)
        (ws / "PACK-sep").symlink_to(sep)
        check("подделка голого хранилища: git сам принимает её за хранилище (условие опыта)",
              subprocess.run(["git", "-C", str(lookalike), "rev-parse", "--git-dir"], capture_output=True, text=True).stdout.strip(), ".")
        codex = json.loads((TEMPLATE / ".codex" / "hooks.json").read_text())
        commands = [(event, h["command"]) for event, h, _ in platform_handlers(codex)]
        check("проверяются все строки проверок (Bash, apply_patch, MCP, после действия)", len(commands), 15)
        own_deny = "was not found above this folder or did not finish"
        query = subprocess.run(["git", "config", "--file", str(bare / ".git" / "config"), "--get", "iwe.subscription.owner"],
                               cwd=broken, capture_output=True, text=True)
        check("подделка с битыми настройками: запрос пометки из неё падает (условие опыта)", query.returncode, 128)
        for cwd in (ws / "PACK-bare" / "sub", ws / "PACK-bare" / "sub-badcfg", ws / "PACK-bare" / "plain", ws / "PACK-sep" / "sub"):
            for event, command in commands:
                reason = deny_reason(hook(command, cwd, home)) or ""
                if own_deny not in reason:
                    check(f"{event} из {cwd.relative_to(ws)}: собственный запрет строки", reason, own_deny)
                    break
            else:
                check(f"все строки из {cwd.relative_to(ws)}: собственный запрет строки", True, True)
        check("переходник пака не запускался ни разу", log.read_text() if log.exists() else "", "")
    finally:
        cleanup(site)


BROKEN_ADAPTERS = {  # name -> adapter text; none of them reaches a verdict
    "пустой файл": "",
    "обрезан до вызова main": "import sys\ndef main(argv):\n    pass\n",
    "синтаксическая ошибка": "def main(:\n",
    "падение с кодом 1": "import sys\nsys.exit(1)\n",
    "убит сигналом": "import os, signal\nos.kill(os.getpid(), signal.SIGKILL)\n",
    "посторонний вывод": "print('hello')\n",
    "постоянная строка вместо отметки": "print('iwe-adapter-done-1')\n",
    "отметка, но не JSON перед ней": "import os\nprint('allow please')\nprint(os.environ['IWE_ADAPTER_DONE'])\n",
    "отметка, но выход с ошибкой": "import os, sys\nprint(os.environ['IWE_ADAPTER_DONE'])\nsys.exit(3)\n",
}


def test_command_needs_completion():
    """Only an adapter that reached a verdict lets an action through (0.43 red team, finding 3).

    Codex reads exit 0 with no output as an allow: an empty or truncated adapter used to open every
    guard. The hook command now passes a per-call token and lets the action through only when the
    adapter printed exactly that token after an empty answer.
    """
    site = Path(tempfile.mkdtemp()).resolve()
    try:
        stub = site / "ws" / ".codex" / "hooks" / "guard_adapter.py"
        stub.parent.mkdir(parents=True)
        for event, line in launch_lines().items():
            command = line.replace("ARGS", "destructive-guard.sh")
            for name, text in BROKEN_ADAPTERS.items():
                stub.write_text(text)
                check(f"{event}: {name} — запрет", is_deny(hook(command, site / "ws", site)), True)
            stub.write_text("import os, sys\nsys.stdin.read()\nprint(os.environ['IWE_ADAPTER_DONE'])\n")
            out = hook(command, site / "ws", site)
            check(f"{event}: разрешение — только отметка завершения", (out.returncode, out.stdout), (0, ""))
            stub.write_text(STUB_NAMING_ITSELF)
            check(f"{event}: запрет переходника доходит до Codex без отметки", deny_reason(hook(command, site / "ws", site)), str(stub))
        # The real adapter, delivered next to the template's guards: a deny and an allow end-to-end.
        line = launch_lines()["PreToolUse"].replace("ARGS", "destructive-guard.sh")
        ws = make_site(True)
        # HOME is a separate folder: a workspace at ~ would share its .codex with Codex's own and is skipped.
        env = {"PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": str(site)}
        try:
            out = subprocess.run(["sh", "-c", line], cwd=ws, input=json.dumps(bash(ws, "rm -rf victim")),
                                 capture_output=True, text=True, timeout=70, env=env)
            check("настоящий переходник: rm -rf → запрет", is_deny(out), True)
            out = subprocess.run(["sh", "-c", line], cwd=ws, input=json.dumps(bash(ws, "ls")),
                                 capture_output=True, text=True, timeout=70, env=env)
            check("настоящий переходник: ls → разрешение без вывода", (out.returncode, out.stdout), (0, ""))
        finally:
            cleanup(ws)
    finally:
        cleanup(site)


def test_done_token():
    """The adapter prints the token it was given last, after a deny or alone; without one, nothing."""
    site = make_site(False)
    try:
        env = {"PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": str(site), "IWE_ADAPTER_DONE": "tok-42"}
        adapter = [sys.executable, str(site / ".codex" / "hooks" / "guard_adapter.py")]
        ls = json.dumps(bash(site, "ls"))
        out = subprocess.run(adapter + ["allow.sh"], input=ls, capture_output=True, text=True, env=env, timeout=30)
        check("разрешение: только отметка", out.stdout, "tok-42\n")
        out = subprocess.run(adapter + ["exit2.sh"], input=ls, capture_output=True, text=True, env=env, timeout=30)
        check("запрет: JSON, затем отметка", (out.stdout.splitlines()[-1], json.loads(out.stdout.splitlines()[0])["hookSpecificOutput"]["permissionDecision"]),
              ("tok-42", "deny"))
        out = subprocess.run(adapter + ["allow.sh"], input="{oops", capture_output=True, text=True, env=env, timeout=30)
        check("ошибка входа: запрет и отметка", out.stdout.splitlines()[-1], "tok-42")
        (site / ".claude" / "hooks" / "token.sh").write_text('#!/usr/bin/env bash\ncat >/dev/null; printf "%s" "${IWE_ADAPTER_DONE:-}" >&2; exit 2\n')
        out = subprocess.run(adapter + ["token.sh"], input=ls, capture_output=True, text=True, env=env, timeout=30)
        check("проверка не видит отметку", json.loads(out.stdout.splitlines()[0])["hookSpecificOutput"]["permissionDecisionReason"],
              "заблокировано проверкой token.sh")
    finally:
        cleanup(site)


def test_own_files():
    """A patch onto the files the workspace's guards run from is a deny; a nested clone's copy is not."""
    site = make_site(True)
    try:
        (site / ".codex" / "hooks.json").write_text("{}\n")
        (site / "FMT-exocortex-template" / ".codex" / "hooks").mkdir(parents=True)
        (site / "FMT-exocortex-template" / ".codex" / "hooks.json").write_text("{}\n")
        (site / "notes").mkdir()
        (site / "notes" / "link.json").symlink_to(site / ".codex" / "hooks.json")
        refused = {
            "правка .codex/hooks.json": "*** Update File: .codex/hooks.json\n@@\n-{}\n+{\"hooks\": {}}",
            "удаление .codex/hooks.json": f"*** Delete File: {site}/.codex/hooks.json",
            "пустой переходник": "*** Delete File: .codex/hooks/guard_adapter.py\n*** Add File: .codex/hooks/guard_adapter.py\n+",
            "новый файл в .codex/hooks": "*** Add File: .codex/hooks/x.py\n+x",
            "другой регистр букв": "*** Add File: .Codex/Hooks/x.py\n+x",
            "путь через ..": "*** Add File: notes/../.codex/hooks.json\n+{\"hooks\": {}}",
            "перенос на место hooks.json": "*** Add File: notes/a.json\n+{}\n*** Update File: notes/a.json\n*** Move to: .codex/hooks.json\n@@\n-{}\n+{\"x\": 1}",
            "по ссылке на hooks.json": "*** Update File: notes/link.json\n@@\n-{}\n+{\"hooks\": {}}",
            "замена проверки в .claude/hooks": "*** Delete File: .claude/hooks/destructive-guard.sh",
            # 0.43 pre-cut: the settings and wrappers the guards rely on, and Codex's own config.
            ".codex/config.toml": "*** Add File: .codex/config.toml\n+x",
            ".claude/settings.json": "*** Delete File: .claude/settings.json",
            ".claude/settings.local.json": "*** Add File: .claude/settings.local.json\n+{}",
            "новый файл в .claude/bin": "*** Add File: .claude/bin/guarded-rm-2\n+x",
            "файл в .claude/bin": "*** Delete File: .claude/bin/guarded-rm",
            "settings.json через ..": "*** Add File: notes/../.claude/settings.json\n+{}",
            "settings.json в другом регистре": "*** Add File: .CLAUDE/Settings.JSON\n+{}",
            "перенос на место settings.local.json": "*** Add File: notes/b.json\n+{}\n*** Update File: notes/b.json\n*** Move to: .claude/settings.local.json\n@@\n-{}\n+{\"x\": 1}",
            "перенос settings.json прочь": "*** Update File: .claude/settings.json\n*** Move to: notes/s.json\n@@\n-{\n+{",
            "по ссылке на settings.json": "*** Update File: notes/settings-link.json\n@@\n-{\n+{",
            "через ссылку на папку .claude/bin": "*** Add File: notes/bin-link/x\n+x",
        }
        (site / "notes" / "settings-link.json").symlink_to(site / ".claude" / "settings.json")
        (site / "notes" / "bin-link").symlink_to(site / ".claude" / "bin")
        for name, body in refused.items():
            got = run(site, "extensions-gate.sh", patch(site, body))
            check(f"свои файлы: {name} → запрет", (got[0], "защитные проверки" in got[1]), ("deny", True))
        shell = bash(site, "apply_patch <<'EOF'\n*** Begin Patch\n*** Add File: .codex/hooks.json\n+{\"hooks\": {}}\n*** End Patch\nEOF")
        got = run(site, "extensions-gate.sh", shell, args=("--matcher", "Edit|Write"))
        check("свои файлы: заплатка через оболочку → запрет", (got[0], "защитные проверки" in got[1]), ("deny", True))
        clone = patch(site, "*** Update File: FMT-exocortex-template/.codex/hooks.json\n@@\n-{}\n+{\"hooks\": {}}")
        check("копия шаблона внутри рабочей папки остаётся правимой", run(site, "extensions-gate.sh", clone), ("allow", ""))
        (site / "FMT-exocortex-template" / ".claude" / "bin").mkdir(parents=True)
        (site / "PACK-x" / ".claude" / "bin").mkdir(parents=True)
        nested = {
            "копия шаблона: .codex/config.toml": "*** Add File: FMT-exocortex-template/.codex/config.toml\n+x",
            "копия шаблона: .claude/settings.json": "*** Add File: FMT-exocortex-template/.claude/settings.json\n+{}",
            "копия шаблона: .claude/bin": "*** Add File: FMT-exocortex-template/.claude/bin/x\n+x",
            "пак: .claude/settings.local.json": "*** Add File: PACK-x/.claude/settings.local.json\n+{}",
            "пак: .claude/bin": "*** Add File: PACK-x/.claude/bin/x\n+x",
            "соседний файл .claude/settings.json.bak": "*** Add File: .claude/settings.json.bak\n+{}",
            ".claude/binary (не .claude/bin)": "*** Add File: .claude/binary/x\n+x",
        }
        for name, body in nested.items():
            check(f"остаётся правимым: {name}", run(site, "allow.sh", patch(site, body)), ("allow", ""))
        post = patch(site, "*** Add File: .codex/hooks/x.py\n+x", event="PostToolUse")
        check("после действия свои файлы не проверяются этим правилом", run(site, "record.sh", post), ("allow", ""))
    finally:
        cleanup(site)

if __name__ == "__main__":
    test_config_parity()
    test_config_parity_with_user_entries()
    test_command_finds_adapter()
    test_linked_pack_lookalikes()
    test_command_needs_completion()
    test_done_token()
    test_own_files()
    test_ancestor_guard_files()
    test_unreadable_files()
    test_guard_group_stopped()
    test_guards_ignore_pack_modules()
    test_command_times_out_to_deny()
    test_answer_forms()
    test_patch_split()
    test_review_findings()
    test_real_guards()
    for line in FAILED:
        print("FAIL:", line)
    print(f"codex-guard-adapter: {PASSED[0]} passed, {len(FAILED)} failed")
    sys.exit(1 if FAILED else 0)
