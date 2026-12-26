"""Build and distribution · 441–450."""
from pathlib import Path
import hashlib
import zipfile
import json
import re


def bundle(root, destination, approved, instructions, expires):
    """Only copy explicitly selected files whose SHA-256 matches the approval."""
    root = Path(root).resolve(strict=True)
    data = {}
    for name,digest in approved.items():
        path = (root/name).resolve(strict=True)
        if not path.is_relative_to(root) or name!=path.relative_to(root).as_posix() or '\\' in name or ':' in name:
            raise ValueError('path')
        content = path.read_bytes()
        if hashlib.sha256(content).hexdigest()!=digest:
            raise ValueError('checksum')
        data[name] = content
    with zipfile.ZipFile(destination,'x') as out:
        for name,content in data.items():
            out.writestr('files/'+name,content)
        out.writestr('manifest.json',json.dumps(dict(files=approved,instructions=instructions,expires=expires),sort_keys=True))

TITLE = "Build and distribution"


def profiles(project, variants):
    """Save Flavors, Entry Points, Target Architecture and Options per Project."""
    seen = set()
    for flavor, entry, arch, flags in variants:
        key = flavor, entry, arch
        modes = {"--debug","--profile","--release"}.intersection(flags)
        if (key in seen or len(modes) > 1 or not flavor or not arch or not entry.endswith(".dart")
                or entry.startswith("/") or ".." in entry.split("/") or chr(92) in entry):
            raise ValueError("invalid or duplicate build variant")
        seen.add(key)
    return dict(project=project,profiles=[dict(flavor=f,entry=e,arch=a,flags=o) for f,e,a,o in variants])


def versions(semver, android, apple):
    """Bring together semantic version, Android version code and Apple build number in one preview."""
    if not re.fullmatch('[0-9]+[.][0-9]+[.][0-9]+',semver):
        raise ValueError('version')
    def next_number(value):
        if isinstance(value, dict):
            candidate = value["next"]
            if candidate <= max(value["used"], default=0):
                raise ValueError("build number already used or outdated")
        else:
            candidate = value + 1
        if type(candidate) is not int or candidate < 1:
            raise ValueError("invalid build number")
        return candidate
    return dict(name=semver,versionCode=next_number(android),CFBundleVersion=str(next_number(apple)))


def release(base, patches, allowed, fallback):
    """Candidate base, allowable addenda and document return before branching."""
    return dict(base=base,rollback=fallback,unapproved=sorted(set(patches)-set(allowed)))


def hosts(needs, hosts):
    """Assign targets by operating system, SDK and signing-free mode."""
    return {k:[h for h,(os,sdk,unsigned) in hosts.items() if unsigned is True and [os,sdk]==spec] for k,spec in needs.items()}


def path(project, version, target, commit):
    """Connecting Project, Version, Target and Commit in a Collision-Free File."""
    fields = [project,version,target,commit]
    if not all(re.fullmatch('[a-zA-Z0-9][a-zA-Z0-9._-]*',v) for v in fields):
        raise ValueError('identifier')
    return '/'.join(fields)


def size(old, new):
    """Compare code, assets and native libraries with the previous candidate."""
    return {k:new.get(k,0)-old.get(k,0) for k in sorted(set(old)|set(new))}


def pack(approved, actual, expires, instructions):
    """Collecting shared artifacts with installation instructions and drain instructions locally."""
    return dict(expires=expires,instructions=instructions,files={p:h for p,h in approved.items() if h and actual.get(p)==h},blocked=[p for p,h in approved.items() if not h or actual.get(p)!=h])


def reports(build, rows):
    """Link manually imported test reports with build identifier and user journey."""
    out = {}
    for b,j,r in rows:
        if b==build:
            out.setdefault(j,[]).append(r)
    return out


def rollout(groups, hours, threshold):
    """Play test groups, observation time and breakdown limits without store access."""
    if hours < 0 or not 0 <= threshold <= 1:
        raise ValueError("invalid rollout policy")
    out = []
    for g,h,errors,total in groups:
        if type(total) is not int or type(errors) is not int or not 0 <= errors <= total or h < 0:
            raise ValueError("invalid sample")
        status = 'stop' if total and errors/total>=threshold else 'wait' if not total or h<hours else 'next'
        out.append([g,status])
        if status!='next':
            break
    return out


def decision(platforms):
    """Record the person responsible, current evidence, residual uncertainty and return per platform."""
    if any("artifacts" in row for row in platforms.values()):
        rows = {}
        for key,row in platforms.items():
            missing = [k for k in ("owner","proof","risk","rollback") if not row.get(k)]
            approved = set(row.get("approved", []))
            if not approved.issubset(row.get("artifacts", [])):
                raise ValueError("unknown artifact")
            rows[key] = dict(missing=missing, decision=None,
                             eligible=sorted(approved) if not missing else [])
        return rows
    return {k:dict(missing=[f for f in ('owner','proof','risk','rollback') if not row.get(f)],decision=None) for k,row in platforms.items()}


TOOLS = {
    441: (619, "Describe build variants centrally", profiles, "{\"project\":\"app\",\"variants\":[[\"qa\",\"qa.dart\",\"arm64\",[\"--release\"]]]}"),
    442: (622, "Prepare version numbers consistently", versions, "{\"semver\":\"1.2.3\",\"android\":14,\"apple\":16}"),
    443: (621, "Planning a release branch from a tested state", release, "{\"base\":\"abc\",\"patches\":[\"fix\",\"new\"],\"allowed\":[\"fix\"],\"fallback\":\"v1\"}"),
    444: (624, "Buildmatrix to distribute suitable hosts", hosts, "{\"needs\":{\"ios\":[\"mac\",\"3\"]},\"hosts\":{\"m\":[\"mac\",\"3\",true],\"x\":[\"linux\",\"3\",true]}}"),
    445: (626, "Name artifacts invariable", path, "{\"project\":\"app\",\"version\":\"1.2\",\"target\":\"win\",\"commit\":\"abc\"}"),
    446: (631, "Explain changes to app size", size, "{\"old\":{\"code\":100,\"assets\":20},\"new\":{\"code\":90,\"native\":10}}"),
    447: (629, "Combining internal test packages", pack, "{\"approved\":{\"a\":\"abc\"},\"actual\":{\"a\":\"def\"},\"expires\":\"2027-01-01\",\"instructions\":\"Install\"}"),
    448: (633, "Assign feedback on test versions", reports, "{\"build\":\"1\",\"rows\":[[\"1\",\"login\",\"fail\"],[\"2\",\"login\",\"ok\"]]}"),
    449: (637, "Simulate stepwise distribution", rollout, "{\"groups\":[[\"pilot\",24,2,100],[\"next\",1,0,10]],\"hours\":12,\"threshold\":0.01}"),
    450: (636, "Documenting Go or No-Go Decision", decision, "{\"platforms\":{\"ios\":{\"owner\":\"a\",\"risk\":\"beta\"}}}"),
}
