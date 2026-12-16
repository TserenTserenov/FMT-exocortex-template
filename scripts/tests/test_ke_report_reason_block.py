#!/usr/bin/env python3
import importlib.util
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("ke_report_state", ROOT / "scripts/ke-report-state.py")
STATE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(STATE)


def report_with_reason(reason_lines):
    return """---
status: pending-review
---
## Кандидат #1

Текст кандидата.

## R15 decisions

```yaml
decided_at: "2026-12-12T10:00:00+07:00"
decision_session: "session-1841"
decisions:
  - candidate_id: 1
    decision: reject
    decision_source: pilot
""" + reason_lines + "\n```\n"


with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp) / "report.md"
    path.write_text(report_with_reason("""    reason: |
      В снимке PACK-self-development нет 00-pack-manifest.md и 01-domain-contract"; проверка bounded context не выполнена
      Дополнительная строка причины.
"""), encoding="utf-8")
    report = STATE.read_report(path)
    reason = report.decisions["1"]["reason"]
    assert '01-domain-contract"; проверка' in reason
    assert "Дополнительная строка причины." in reason

    path.write_text(report_with_reason('    reason: "незакрытая кавычка; остаток вне строки\n'), encoding="utf-8")
    try:
        STATE.read_report(path)
    except STATE.InvalidReport as exc:
        assert str(exc) == "invalid_yaml"
    else:
        raise AssertionError("broken quoted reason was accepted")

    # The diagnostic names the report line of the broken value (#1841 item 3).
    broken = '    reason: "в снимке нет 01-domain-contract"; проверка не выполнена\n'
    text = report_with_reason(broken)
    path.write_text(text, encoding="utf-8")
    expected_line = text.splitlines().index(broken.rstrip("\n")) + 1
    try:
        STATE.read_report(path)
    except STATE.InvalidReport as exc:
        assert str(exc) == "invalid_yaml"
        assert exc.line == expected_line, (exc.line, expected_line)
    else:
        raise AssertionError("broken quoted reason was accepted")

    # The same line reaches the queue diagnostics, next to the unchanged code.
    stats = subprocess.run(
        [sys.executable, str(ROOT / "scripts/ke-report-state.py"), "stats", "--reports-dir", tmp],
        capture_output=True, text=True, check=False,
    )
    diagnostics = json.loads(stats.stdout)["diagnostics"]
    assert {"report": "report.md", "code": "invalid_yaml", "line": expected_line} in diagnostics, diagnostics

skill = (ROOT / ".claude/skills/apply-captures/SKILL.md").read_text(encoding="utf-8")
assert "reason: |" in skill
assert "СТОП до исправления" in skill
# No example in the skill teaches the quoted form for free text any more.
assert not re.search(r'^\s*(?:reason|pattern): "', skill, re.M), "quoted reason/pattern example left in SKILL.md"
print("PASS: free-form block reason survives YAML; malformed YAML stops the report")
