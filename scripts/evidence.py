"""Offline Flutter test selection and LCOV line coverage policy."""
from pathlib import Path


def coverage_summary(content, minimum):
    if type(minimum) is not int or not 0 <= minimum <= 100:
        raise ValueError("Coverage threshold must be between 0 and 100")
    lines = {}
    source = None
    for raw in content.splitlines():
        if raw.startswith("SF:"):
            if source is not None or not raw[3:].strip():
                raise ValueError("Invalid LCOV file block")
            source = raw[3:].strip()
            record = {}
            totals = {}
        elif raw.startswith("DA:"):
            if source is None:
                raise ValueError("LCOV line without source")
            parts = raw[3:].split(",")
            if len(parts) not in (2, 3):
                raise ValueError("Invalid LCOV line")
            number, count = map(int, parts[:2])
            if number <= 0 or count < 0:
                raise ValueError("Invalid LCOV counters")
            record[number] = record.get(number, False) or count > 0
        elif raw.startswith(("LF:", "LH:")):
            field, value = raw.split(":", 1)
            if source is None or field in totals or not value.isascii() or not value.isdecimal():
                raise ValueError("Invalid LCOV rowsum")
            totals[field] = int(value)
        elif raw == "end_of_record":
            if source is None:
                raise ValueError("LCOV end without source")
            # Compare before merging repeated sources. A later hit could mask a missing row.
            actual = {"LF": len(record), "LH": sum(record.values())}
            if any(actual[name] != value for name, value in totals.items()):
                raise ValueError("LCOV line sums contradict the measurement data")
            for number, hit in record.items():
                key = (source, number)
                lines[key] = lines.get(key, False) or hit
            source = None
    if source is not None or not lines:
        raise ValueError("Incomplete or empty coverage")
    covered = sum(lines.values())
    total = len(lines)
    return {"covered": covered, "total": total, "percent": round(100 * covered / total, 2),
            "minimum": minimum, "passed": 100 * covered >= minimum * total}


def stamp(path):
    if not path.exists():
        return None
    stat = path.stat()
    return stat.st_ino, stat.st_mtime_ns, stat.st_size


def coverage_file(root):
    path = root / "coverage/lcov.info"
    if not path.resolve().is_relative_to(root.resolve()) or path.is_symlink():
        raise ValueError("Coverage outside of checkout or symbolic link")
    return path


def fresh_coverage(root, previous, minimum):
    return measure_coverage(root, previous, minimum)[0]


def measure_coverage(root, previous, minimum):
    """Keep the exact bytes parsed for a later comparison after example tests."""
    path = coverage_file(root)
    if not path.is_file() or stamp(path) == previous:
        raise ValueError("No new LCOV report for this run")
    data = path.read_bytes()
    return coverage_summary(data.decode("utf-8"), minimum), data


def coverage_matches(root, measured):
    try:
        path = coverage_file(root)
        return path.is_file() and path.read_bytes() == measured
    except (OSError, ValueError, RuntimeError):
        return False


def select_tests(root: Path, suites, device=None):
    """Return argument lists, never shell commands or arbitrary file names."""
    steps = []
    for suite in dict.fromkeys(suites):
        if suite not in ("golden", "accessibility", "integration"):
            raise ValueError("Unknown test suite")
        integration = suite == "integration"
        folder = root / ("integration_test" if integration else "test")
        matches = []
        for path in sorted(folder.rglob("*_test.dart")):
            relative = path.relative_to(root)
            if not (integration or suite in relative.parts or path.name.endswith(f"_{suite}_test.dart")
                    or path.name == f"{suite}_test.dart"):
                continue
            if not path.resolve().is_relative_to(root.resolve()) or not path.is_file():
                raise ValueError("Test path outside the project")
            matches.append(relative.as_posix())
        if not matches:
            raise ValueError(f"No suitable tests for {suite}")
        argv = ["flutter", "test"]
        if integration:
            if not device or device.startswith("-") or device.lower() == "all":
                raise ValueError("Select a specific isolated device with --device")
            argv.extend(["-d", device])
        steps.append((".", argv + matches))
    return steps
