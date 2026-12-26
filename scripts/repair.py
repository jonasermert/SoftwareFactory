"""Classify failures and safely retry only deterministic Dart formatting."""
from pathlib import Path
import subprocess
import time


def diagnose(argv, status):
    if status in {"blocked", "cancelled", "timeout"}:
        return status, "Clearing the environment or demolition. No automatic repetition."
    if argv[:2] == ["dart", "format"]:
        return "format", "reproduce format deviation and repeat format check."
    if "analyze" in argv:
        return "analysis", "Cut down first analyzer finding and correct it without new exceptions."
    if "pub" in argv:
        return "dependencies", "Check SDK boundaries, resolution and network. Release changes."
    if "test" in argv or "unittest" in argv:
        return "test", "Repeat single test, safeguard regression and restart the entire suite."
    if "build" in argv:
        return "build", "Reproduction of first build errors with SDK and target platform."
    return "unknown", "Manually check for cause."


def tracked_sources(root: Path):
    raw = subprocess.check_output(["git", "-C", str(root), "ls-files", "-z", "--",
                                   "lib", "bin"], text=True)
    names = []
    for name in raw.split("\0"):
        if not name.endswith(".dart") or name.endswith((".g.dart", ".freezed.dart", ".gr.dart")):
            continue
        path = root / name
        if path.resolve() != path or not path.is_file() or path.stat().st_nlink != 1:
            raise ValueError(f"Uncertain source path: {name}")
        if "GENERATED CODE" in path.read_bytes()[:512].decode(errors="ignore"):
            continue
        names.append(name)
    return names


def repair_format(root, check_args, executor, deadline, limit, history):
    """Run once per distinct source state. Keep every attempt visible to the caller."""
    if check_args != ["dart", "format", "--output=none", "--set-exit-if-changed", "."]:
        raise ValueError("Only the fixed dart format check is repairable")
    if type(limit) is not int or not 1 <= limit <= 5:
        raise ValueError("Invalid repair limit")
    files = tracked_sources(root)
    if not files:
        return 1
    seen = set()
    while len(history) < limit:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise subprocess.TimeoutExpired(check_args, 0)
        state = subprocess.check_output(["git", "-C", str(root), "diff", "--no-ext-diff",
                                         "--no-textconv", "HEAD", "--", *files])
        if state in seen:
            break
        seen.add(state)
        attempt = {"attempt": len(history) + 1, "files": files}
        history.append(attempt)
        code = executor(["dart", "format", *files], root, remaining)
        attempt["format_exit"] = code
        if code:
            return code
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise subprocess.TimeoutExpired(check_args, 0)
        code = executor(check_args, root, remaining)
        attempt["verify_exit"] = code
        if code != 1:
            return code
    return 1
