"""Package maintenance in Monorepo · 371–380."""
from collections import deque
from pathlib import Path
import shutil
import tempfile
import subprocess
import hashlib


def local_run(root, sdk, task):
    """CLI only. Run trusted project code in a disposable copy, not a security sandbox."""
    commands = {
        'minimum': [['pub','downgrade'],['test']],
        'generate': [['pub','get'],['run','build_runner','build']],
        'docs': [['pub','get'],['doc']],
        'snippets': [['format','--output=none','.'],['analyze']],
        'dry': [['pub','publish','--dry-run']],
        'example': [['pub','get'],['test']],
    }[task]
    binary = Path(sdk).resolve(strict=True)
    source = Path(root).resolve(strict=True)
    def hashes(path):
        return {str(p.relative_to(path)):hashlib.sha256(p.read_bytes()).hexdigest()
                for p in path.rglob('*') if not p.is_symlink() and p.is_file()
                and not {'.dart_tool','build'}.intersection(p.relative_to(path).parts)}
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp)/'candidate'
        if any(p.is_symlink() for p in source.rglob('*')):
            raise ValueError('Symlink')
        shutil.copytree(source,path,ignore=shutil.ignore_patterns('.git','.dart_tool','build'))
        before = hashes(path)
        cwd = path
        if task=='example':
            import yaml
            cwd = path/'example'
            name = yaml.safe_load((path/'pubspec.yaml').read_text())['name']
            overrides = cwd/'pubspec_overrides.yaml'
            if overrides.exists():
                raise ValueError('existing overrides')
            overrides.write_text(yaml.safe_dump({'dependency_overrides':{name:{'path':'..'}}}))
        logs = []
        for args in commands:
            run = subprocess.run([str(binary),*args],cwd=cwd,timeout=300,capture_output=True)
            logs.append([args,run.returncode,(run.stdout+run.stderr)[-8192:].decode(errors='replace')])
            if run.returncode:
                break
        return dict(logs=logs,changed=changes(before,hashes(path)))

TITLE = "Package maintenance in Monorepo"


def workspace(paths, cli, resolution):
    """Match workspace declarations, packet paths and shared resolution with the local CLI."""
    from pathlib import PureWindowsPath
    for name in [*paths, *cli]:
        value = PureWindowsPath(name)
        if value.anchor or ".." in value.parts or not name.strip():
            raise ValueError("outside workspace")
    return dict(unmatched=sorted(set(paths)^set(cli)),invalid=[p for p in paths if resolution.get(p)!='workspace'])


def constraints(members):
    """Bringing together direct constraints for dependency across all members."""
    out = {}
    for member,deps in members.items():
        for k,v in deps.items():
            out.setdefault(k,{}).setdefault(v,[]).append(member)
    return out


def trace(deps, root, target):
    """Navigate from importing member to transitive library."""
    if isinstance(root, list):
        return {member: trace(deps, member, target) for member in root}
    q,seen = deque([[root]]),{root}
    while q:
        path = q.popleft()
        if path[-1]==target:
            return path
        for dep in deps.get(path[-1],[]):
            if dep not in seen:
                seen.add(dep)
                q.append(path+[dep])
    return []


def overrides(day, active, records):
    """Link active overrides with purpose, duration and project."""
    from datetime import date
    today = date.fromisoformat(day)
    return [p for p in active if p not in records or len(records[p]) != 3
            or not all(s.strip() for s in records[p])
            or date.fromisoformat(records[p][1]) < today]


def upgrade(package, changes, deps, tests):
    """Bring together affected members, API changes and available tests for each upgrade."""
    if isinstance(package, list):
        rows = []
        for name in package:
            users = {m:tests.get(m, []) for m in deps if m != name and trace(deps,m,name)}
            direct = sum(name in paths for paths in deps.values())
            rows.append(dict(package=name, affected=users, direct=direct))
        return sorted(rows, key=lambda row: (-len(row["affected"]), -row["direct"], row["package"]))
    return dict(changes=changes,affected={m:tests.get(m,[]) for m in deps if trace(deps,m,package)})


def groups(packages, links):
    """Separate collaboratively resolved packages from independent updates."""
    if len(set(packages)) != len(packages) or any(
            x not in packages for edge in links for x in edge):
        raise ValueError("unknown or duplicate member")
    sets = [{p} for p in packages]
    for a,b in links:
        matches = [s for s in sets if a in s or b in s]
        if len(matches)==2:
            sets.remove(matches[1])
            matches[0].update(matches[1])
    return [sorted(s) for s in sets]


def minimum(constraints, resolved, test_exit):
    """Resolve and test minimum versions of a package group in a disposable copy."""
    return dict(missed=[p for p,v in constraints.items() if resolved.get(p)!=v],tests=test_exit==0)


def changes(before, after):
    """Start a shared code generator isolated and check its diff against the checkout."""
    return {p:('added' if p not in before else 'removed' if p not in after else 'modified') for p in sorted(set(before)|set(after)) if p not in before or p not in after or before[p]!=after[p]}


def proposals(provider, consumers, old, new):
    """Create interdependent change proposals with fallback plan for providers and consumers."""
    if isinstance(provider, dict):
        if provider.get("approved") is not True:
            return [dict(package=p, blockedBy=provider["name"]) for p in consumers]
        provider = provider["name"]
    return [dict(package=p,requires=[] if p==provider else [provider],upgrade=new,rollback=old) for p in [provider]+consumers]


def resolution(group, old, new, tests):
    """Bundle resolution proof, tests and changes to the lock file per group."""
    if "resolved" in tests and isinstance(tests["resolved"], dict):
        recorded = tests["resolved"]
        verdicts = tests["passed"]
        if recorded != new:
            return dict(diff=changes(old,new), missing=sorted(group))
        tests = verdicts
    return dict(diff=changes(old,new),missing=[p for p in group if p not in new or tests.get(p) is not True])


TOOLS = {
    371: (616, "Dissolve Pub Workspace Members", workspace, "{\"paths\":[\"a\",\"b\"],\"cli\":[\"a\"],\"resolution\":{\"a\":\"workspace\"}}"),
    372: (620, "Compare version specifications between packages", constraints, "{\"members\":{\"a\":{\"http\":\"^1\"},\"b\":{\"http\":\"^2\"}}}"),
    373: (618, "Interactively investigate dependency pathways", trace, "{\"deps\":{\"a\":[\"b\"],\"b\":[\"a\",\"c\"]},\"root\":\"a\",\"target\":\"c\"}"),
    374: (623, "Document local overrides", overrides, "{\"day\":\"2026-03-01\",\"active\":[\"a\",\"b\"],\"records\":{\"a\":[\"fix\",\"2026-03-02\",\"core\"]}}"),
    375: (625, "Sort upgrade candidates by impact", upgrade, "{\"package\":\"a\",\"changes\":[\"removed foo\"],\"deps\":{\"b\":[\"a\"],\"c\":[\"b\"]},\"tests\":{\"b\":[\"unit\"]}}"),
    376: (628, "Small upgrade groups form", groups, "{\"packages\":[\"a\",\"b\",\"c\"],\"links\":[[\"a\",\"b\"]]}"),
    377: (627, "Start downgrade test in isolation", minimum, "{\"constraints\":{\"a\":\"1\"},\"resolved\":{\"a\":\"2\"},\"test_exit\":0}"),
    378: (630, "Check generated code for timeliness", changes, "{\"before\":{\"a\":\"1\",\"b\":\"2\"},\"after\":{\"a\":\"2\",\"c\":\"3\"}}"),
    379: (632, "Prepare package migration as a PR series", proposals, "{\"provider\":\"a\",\"consumers\":[\"b\"],\"old\":\"1\",\"new\":\"2\"}"),
    380: (635, "Review the workspace upgrade together", resolution, "{\"group\":[\"a\",\"b\"],\"old\":{\"a\":\"1\"},\"new\":{\"a\":\"2\"},\"tests\":{\"a\":true}}"),
}
