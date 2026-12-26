"""Factory-level CLI diagnostics shared by terminal, browser and desktop."""
import argparse
import json
import re

SCHEMA = "softwarefactory.cli.v1"


def version(output):
    match = re.fullmatch(r"[a-z][a-z0-9_-]{0,31} (\d{1,5}\.\d{1,5}\.\d{1,5}(?:[-+][\w.-]{1,48})?)",
                         output.strip(), re.ASCII)
    return match[1] if match else None


def describe(args):
    """Describe arguments only after the terminal's allowlist accepted them."""
    kinds = ["flag" if token.startswith("--") else "literal" for token in args]
    if args[0] == "generate":
        kinds[2] = "snake_case"
    if args[:2] == ["deps", "why"]:
        kinds[2] = "package"
    for i, token in enumerate(args[:-1]):
        if token in ("--format", "--profile"):
            kinds[i + 1] = "enum"
    if "--dry-run" in args:
        effect = "dry-run"
    elif args[0] == "generate":
        effect = "staged"
    elif ("check" in args and args[0] != "assets") or args[:2] == ["deps", "get"]:
        effect = "toolchain"
    else:
        effect = "inspect"
    return dict(arguments=[dict(value=value, kind=kind) for value, kind in zip(args, kinds)],
                effect=effect)


def diagnostic(state, code):
    if state == "failed":
        if code == 64:
            return "Check arguments and select a command from the catalogue."
        if code is None:
            return "Check program file, project access and start conditions."
        return "Check error output and fix cause before next run."
    return {
        "running": "Order running.",
        "passed": "Order completed.",
        "timeout": "Time limit reached. Check runtime and blocking processes.",
        "cancelled": "Cancelled. Check checkout for partial changes.",
        "preview": "Preview check. Only the confirmation takes over files.",
        "applied": "Checking files taken over in the git diff.",
    }[state]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project")
    parser.add_argument("command", help="Quoted CLI command, including cli")
    parser.add_argument("--exit-code", type=int)
    args = parser.parse_args()
    from scripts.project_terminal import parse
    from scripts.access import Denied
    from scripts.projects import registry
    if args.project not in registry():
        parser.error("Unknown project")
    try:
        tokens, _ = parse(args.command, args.project)
    except Denied:
        parser.error("Command not released")
    state = "passed" if args.exit_code == 0 else "failed"
    print(json.dumps(dict(schema=SCHEMA, project=args.project, **describe(tokens),
                          code=args.exit_code, hint=diagnostic(state, args.exit_code)
                          if args.exit_code is not None else None), ensure_ascii=False))


if __name__ == "__main__":
    main()
