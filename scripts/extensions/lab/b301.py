"""Test strategy and test data · 301–310."""
from random import Random
from fnmatch import fnmatchcase

TITLE = "Test strategy and test data"


def catalog(tests):
    """Catalogue dart and Flutter tests based on package, group and test type."""
    result = []
    for entry in tests:
        if isinstance(entry, dict):
            entry = [entry[k] for k in ("package", "file", "type", "group", "name")]
        if not isinstance(entry, list) or len(entry) < 3 or not all(
                isinstance(s, str) and s.strip() and "::" not in s for s in entry):
            raise ValueError("invalid test identity")
        result.append("::".join(entry))
    if len(set(result)) != len(result):
        raise ValueError("duplicate test")
    return result


def affected(files, imports, tests):
    """Connect Visible Imports and Recorded Coverage to a Git Diff."""
    if isinstance(tests, dict):
        # Recorded coverage supplements imports, including dynamically loaded files.
        imports = {key: set(paths) for key, paths in imports.items()}
        for name, covered in tests.items():
            imports.setdefault(name, set()).update(covered)
    affected=set(files)
    while True:
        delta={k for k,v in imports.items() if affected.intersection(v)}-affected
        if not delta:
            return sorted(affected.intersection(tests))
        affected.update(delta)


def fallback(changes, patterns, allTests, selected):
    """For dynamic dependencies or configuration changes, recommend a wider suite."""
    if not set(selected).issubset(allTests):
        raise ValueError("unknown test")
    return allTests if any(fnmatchcase(x.replace(chr(92), "/"), p)
                           for x in changes for p in patterns) else selected


def data(seed, rows):
    """Provide project-related data factories for date, IDs and dependent objects."""
    if isinstance(seed,dict):
        from datetime import date,timedelta
        start=date.fromisoformat(seed["start"])
        ids=data(seed["value"],rows)
        rng=Random(seed["value"])
        return [dict(id=key,date=(start+timedelta(days=i)).isoformat(),
                     parent=rng.choice(ids[:i]) if i else None) for i,key in enumerate(ids)]
    if type(seed) is not int or type(rows) is not int or not 1<=rows<=512:
        raise ValueError()
    return Random(seed).sample(range(10000),rows)


def clock(start, days):
    """Introduce an interchangeable clock and defined time zones for testing."""
    from datetime import date, datetime, timedelta
    from zoneinfo import ZoneInfo
    if isinstance(start, dict):
        stamp = datetime.fromisoformat(start["instant"])
        if stamp.tzinfo is None or start["zone"] not in ("UTC", "Europe/Berlin", "America/New_York"):
            raise ValueError("explicit timezone required")
        return (stamp + timedelta(days=days)).astimezone(ZoneInfo(start["zone"])).isoformat()
    return (date.fromisoformat(start)+timedelta(days=days)).isoformat()


def shuffle(seed, tests):
    """Save the starting value and effective sequence of a test run."""
    order=tests.copy()
    Random(seed).shuffle(order)
    return dict(seed=seed,order=order,reverse=order[::-1])


def locks(requests):
    """Declare files, ports and devices as exclusive resources."""
    if any(not isinstance(items, list) or any(not isinstance(k, str) or not k.strip()
           for k in items) for items in requests.values()):
        raise ValueError("invalid resource list")
    slots=[]
    for job,needs in requests.items():
        for batch in slots:
            if all(not set(needs).intersection(requests[k]) for k in batch):
                batch.append(job)
                break
        else:
            slots.append([job])
    return slots


def shard(times, count):
    """Use historical runtimes for balanced distribution on test computers."""
    if type(count) is not int or not 1 <= count <= 64 or any(
            type(t) not in (int, float) or t < 0 for t in times.values()):
        raise ValueError()
    bins=[dict(seconds=0,tests=[]) for _ in range(count)]
    for test in sorted(times,key=lambda name: (-times[name], name)):
        item=min(bins,key=lambda v:(v["seconds"],len(v["tests"])))
        item["seconds"]+=times[test]
        item["tests"].append(test)
    return bins


def mutations(lines, killed):
    """Change conditions selected in temporary copies and evaluate the test response."""
    out=[]
    for i,line in enumerate(lines,1):
        for a,b in ((" == "," != "),(" > "," <= "),(" < "," >= ")):
            if a in line:
                out.append(dict(line=i,mutant=line.replace(a,b,1),survived=i not in killed))
                break
    return out


def calibrate(runs):
    """Compare selected and complete runs across multiple commits."""
    if isinstance(runs,dict):
        history=runs["history"]
        if not history or not runs["project"] or len({r["commit"] for r in history})!=len(history):
            raise ValueError("history")
        forced=set()
        misses={}
        for row in history:
            if row["project"]!=runs["project"] or not row["commit"] or row["complete"] is not True:
                raise ValueError("full comparison required")
            missing=set(row["failed"])-set(row["selected"])
            if missing:
                misses[row["commit"]]=sorted(missing)
                forced.update(row["changed"] or ["*"])
        full="*" in forced or bool(forced.intersection(runs["changed"]))
        return dict(misses=misses,forceFullFor=sorted(forced),full=full,
                    selected=sorted(set(runs["allTests"] if full else runs["selected"])))
    return sorted({x for row in runs for x in set(row["failed"])-set(row["selected"])})


TOOLS = {
    301: (493, "Grouping tests by area of responsibility", catalog, "{\"tests\":[[\"a\",\"one.dart\",\"login\"],[\"b\",\"one.dart\",\"login\"]]}"),
    302: (496, "Assigning modified code to test cases", affected, "{\"files\":[\"a\"],\"imports\":{\"b\":[\"a\"],\"test\":[\"b\"]},\"tests\":[\"test\",\"other\"]}"),
    303: (497, "Expanding Uncertain Test Selection", fallback, "{\"changes\":[\"build.gradle\"],\"patterns\":[\"*.gradle\"],\"allTests\":[\"x\",\"y\"],\"selected\":[\"x\"]}"),
    304: (502, "Generate test data with fixed seeds", data, "{\"seed\":2,\"rows\":4}"),
    305: (504, "Check time-dependent tests", clock, "{\"start\":\"2024-02-28\",\"days\":2}"),
    306: (506, "Repeat random test sequence", shuffle, "{\"seed\":1,\"tests\":[\"a\",\"b\",\"c\"]}"),
    307: (508, "Coordinate common test resources", locks, "{\"requests\":{\"a\":[\"device\"],\"b\":[\"device\"],\"c\":[\"port\"]}}"),
    308: (510, "Divide test execution by runtime", shard, "{\"times\":{\"a\":8,\"b\":5,\"c\":3},\"count\":2}"),
    309: (512, "Offer mutation samples for specialist logic", mutations, "{\"lines\":[\"if (x > 0)\",\"if (a == b)\"],\"killed\":[1]}"),
    310: (514, "Calibrate test selection against the full suite", calibrate, "{\"runs\":[{\"selected\":[\"a\"],\"failed\":[\"b\"]}]}"),
}
