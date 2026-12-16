#!/usr/bin/env python3
import importlib.util
from pathlib import Path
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

skill = (ROOT / ".claude/skills/apply-captures/SKILL.md").read_text(encoding="utf-8")
assert "reason: |" in skill
assert "СТОП до исправления" in skill
print("PASS: free-form block reason survives YAML; malformed YAML stops the report")
