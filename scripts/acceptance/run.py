"""Evaluate a local JSON observation against its phase block. No network or release actions."""
import argparse
from importlib import import_module
from importlib.util import find_spec
import json
import math
from pathlib import Path
from scripts.acceptance import PACKS


def unique(pairs):
    data = dict(pairs)
    if len(data) != len(pairs):
        raise ValueError("Double key")
    return data


def matches(actual, example):
    if type(example) is dict:
        return (type(actual) is dict and actual.keys() == example.keys()
                and all(matches(actual[k], v) for k,v in example.items()))
    if type(example) is list:
        return (type(actual) is list and bool(example)
                and all(matches(item, example[0]) for item in actual))
    if type(example) is str:
        return type(actual) is str and bool(actual.strip()) and len(actual) <= 512
    if type(example) in (float, int):
        return type(actual) is type(example) and math.isfinite(actual) and actual >= 0
    return type(actual) is bool and type(example) is bool


def evaluate(phase, raw=None):
    start = phase - (phase-1) % 10
    for name in PACKS:
        path = "scripts.acceptance." + name
        if not find_spec(path):
            continue
        module = import_module(path)
        if start not in getattr(module, "TRIALS", {}):
            continue
        case = next(row for row in module.CASES if row["phase"] == phase)
        check, sample = module.TRIALS[start]
        if raw is None:
            return sample
        data = json.loads(raw, object_pairs_hook=unique)
        if not matches(data, sample):
            raise ValueError("Compare fields and types with --example")
        observed = check(**data)
        return dict(phase=phase, issue=case["issue"], block=start, goal=module.BLOCKS[start][0],
                    checks=observed, failed=[k for k,v in observed.items() if v is not True], release=None)
    raise ValueError("No block test is installed for this phase")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("phase", type=int)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--example", action="store_true")
    mode.add_argument("--input", type=Path)
    args = parser.parse_args()
    try:
        if args.input and args.input.stat().st_size > 262144:
            raise ValueError("Enter too large")
        result = evaluate(args.phase, args.input.read_text(encoding="utf-8") if args.input else None)
    except (ValueError, KeyError, TypeError, RecursionError, ArithmeticError, OSError) as exc:
        parser.error(str(exc))
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return int(bool(result.get("failed")))


if __name__ == "__main__":
    raise SystemExit(main())
