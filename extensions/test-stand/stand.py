"""Local file-based test stand. Python 3.8+, standard library only."""

import argparse
import hashlib
import json
import os
import shutil
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path


def now():
    return datetime.now(timezone.utc).isoformat()


def read(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise TypeError(f"{path}: нужен объект JSON")
    return data


def write(path, data):
    # Publish a complete new file. Parallel or repeated commands cannot replace it.
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as pending:
        source = Path(pending.name)
    try:
        source.write_text(
            json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )
        os.link(source, path)
    finally:
        source.unlink()


def require(data, fields):
    if not isinstance(data, dict):
        raise TypeError("Нужна запись с именованными полями")
    for field in fields.split():
        if not isinstance(data.get(field), str) or not data[field].strip():
            raise ValueError(f"Заполните поле {field}")


def rows(data, key, fields, allow_empty=False):
    items = data.get(key)
    if not isinstance(items, list) or (not items and not allow_empty):
        raise ValueError(f"Нужен список {key}")
    indexed = {}
    for item in items:
        require(item, "id " + fields)
        if item["id"] in indexed:
            raise ValueError(f"Повтор номера в {key}: {item['id']}")
        indexed[item["id"]] = item
    return indexed


def same_ids(actual, expected):
    if set(actual) != set(expected):
        raise ValueError("Укажите по одной записи на каждый исходный номер")


def start(args):
    profile = read(args.profile)
    require(profile, "object version method decision criterion stop budget")
    cases = rows(profile, "cases", "input basis")
    target = args.run.resolve()
    kit = Path(__file__).resolve().parent
    if kit == target or kit in target.parents:
        raise ValueError("Укажите личную папку прогона вне комплекта поставки")
    plan = {key: value for key, value in profile.items() if key != "cases"}
    plan.update(
        started=now(),
        stand_version=1,
        program_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
    )
    card = args.map.read_bytes() if args.map else None
    if card is not None:
        if not card.strip():
            raise ValueError("Документ карты пуст")
        plan["map"] = {
            "name": args.map.name,
            "sha256": hashlib.sha256(card).hexdigest(),
        }
    target.mkdir(mode=0o700, parents=True, exist_ok=False)
    try:
        if card is not None:
            (target / "map.snapshot").write_bytes(card)
        write(
            target / "cases.json",
            {"cases": [{"id": k, "input": v["input"]} for k, v in cases.items()]},
        )
        write(
            target / "basis.json",
            {"cases": [{"id": k, "basis": v["basis"]} for k, v in cases.items()]},
        )
        write(
            target / "journal.form.json",
            {
                "tester": "",
                "configuration": "",
                "effort": "",
                "machine_cost": "",
                "cases": [
                    {"id": k, "action": "", "response": "", "source": ""} for k in cases
                ],
            },
        )
        write(
            target / "assessment.form.json",
            {
                "evaluator": "",
                "conclusion": "",
                "limits": "",
                "next": "",
                "cases": [{"id": k, "grade": "", "reason": ""} for k in cases],
                "predictions": [],
            },
        )
        write(target / "plan.json", plan)
    except BaseException:
        shutil.rmtree(target)
        raise


def record(args):
    plan = read(args.run / "plan.json")
    journal = read(args.input)
    require(journal, "tester configuration effort machine_cost")
    observed = rows(journal, "cases", "action response source")
    same_ids(observed, rows(read(args.run / "cases.json"), "cases", "input"))
    write(
        args.run / "protocol.json",
        {"recorded": now(), "plan": plan, "journal": journal},
    )


def conclude(args):
    protocol = read(args.run / "protocol.json")
    basis = rows(read(args.run / "basis.json"), "cases", "basis")
    assessment = read(args.input)
    require(assessment, "evaluator conclusion limits next")
    grades = rows(assessment, "cases", "grade reason")
    same_ids(grades, basis)
    same_ids(grades, rows(protocol["journal"], "cases", "action response source"))
    for entry in grades.values():
        if entry["grade"] not in ("met", "missed", "unknown"):
            raise ValueError("Оценка случая: met, missed или unknown")
    rows(assessment, "predictions", "signal window confidence", allow_empty=True)
    write(
        args.run / "conclusion.json",
        {
            "issued": now(),
            "protocol": protocol,
            "basis": list(basis.values()),
            "assessment": assessment,
        },
    )


def compare(args):
    conclusion = read(args.run / "conclusion.json")
    followup = read(args.input)
    require(followup, "version window observer")
    outcomes = rows(followup, "outcomes", "status evidence coverage", allow_empty=True)
    predictions = rows(
        conclusion["assessment"],
        "predictions",
        "signal window confidence",
        allow_empty=True,
    )
    same_ids(outcomes, predictions)
    rows(followup, "unexpected", "signal evidence", allow_empty=True)
    for result in outcomes.values():
        if result["status"] not in ("observed", "absent", "unknown"):
            raise ValueError("Исход прогноза: observed, absent или unknown")
        if result["coverage"] not in ("complete", "partial"):
            raise ValueError("Полнота наблюдения: complete или partial")
    version = conclusion["protocol"]["plan"]["version"]
    verdicts = {
        "observed": "подтверждено",
        "absent": "ложная тревога",
        "unknown": "данных недостаточно",
    }
    comparable = version == followup["version"]
    findings = []
    for key, value in outcomes.items():
        result = verdicts[value["status"]]
        if value["status"] == "absent" and value["coverage"] == "partial":
            result = "данных недостаточно"
        if not comparable:
            result = "другая версия"
        findings.append(
            {
                "id": key,
                "prediction": predictions[key],
                "observation": value,
                "result": result,
            }
        )
    snapshot = json.dumps(followup, ensure_ascii=False, sort_keys=True).encode("utf-8")
    digest = hashlib.sha256(snapshot).hexdigest()[:16]
    write(
        args.run / f"comparison-{digest}.json",
        {
            "compared": now(),
            "issued": conclusion["issued"],
            "tested_version": version,
            "same_version": comparable,
            "followup": followup,
            "results": findings,
        },
    )


def main():
    parser = argparse.ArgumentParser(
        description="Стенд испытаний. Результаты остаются в личной папке прогона."
    )
    commands = parser.add_subparsers(dest="command", required=True)
    first = commands.add_parser("start", help="подготовить план, случаи и формы")
    first.add_argument("profile", type=Path)
    first.add_argument("run", type=Path)
    first.add_argument("--map", type=Path, help="готовая версия карты, если применима")
    first.set_defaults(action=start)
    for name, action in [
        ("record", record),
        ("conclude", conclude),
        ("compare", compare),
    ]:
        cmd = commands.add_parser(name)
        cmd.add_argument("run", type=Path)
        cmd.add_argument("input", type=Path)
        cmd.set_defaults(action=action)
    args = parser.parse_args()
    if Path("/tmp/iwe-dry-run.flag").is_file():
        print("Пробный режим IWE: запись пропущена.")
        return
    args.action(args)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, TypeError, KeyError) as error:
        sys.exit(f"Стенд: {error}")
