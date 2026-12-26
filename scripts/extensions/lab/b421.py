"""Isolated development environments · 421–430."""
import hashlib
import json
import re
import tempfile
import subprocess
from pathlib import Path
from contextlib import contextmanager


@contextmanager
def local_copy(repo, commit, approved, patches=()):
    """Local only. Trusted local repository and explicitly selected patch files."""
    if not checkout(commit,approved):
        raise ValueError('commit')
    with tempfile.TemporaryDirectory(prefix='factory-') as d:
        path = Path(d)/'repo'
        def git(*args):
            return subprocess.check_output(['git',*args],timeout=120,text=True)
        git('clone','--no-local','--no-checkout','--',str(Path(repo).resolve(strict=True)),str(path))
        git('-C',str(path),'checkout','--detach',commit)
        if git('-C',str(path),'rev-parse','HEAD').strip()!=commit:
            raise ValueError('head')
        for patch in patches:
            git('-C',str(path),'apply','--index','--',str(Path(patch).resolve(strict=True)))
        yield path

TITLE = "Isolated development environments"


def checkout(commit, approved):
    """Provide a shared commit in an isolated checkout with its own identifier."""
    return bool(re.fullmatch('[a-f0-9]{40}',commit) and commit in approved)


def preflight(required, available):
    """Checking required SDKs, services and local test data before launch."""
    return [k for k,v in required.items() if k not in available
            or type(available[k]) is not type(v) or available[k]!=v]


def container(image, project):
    """Prepare configurable build containers with fixed image digest and project-related mounts."""
    if isinstance(project, dict):
        if project["mounts"] != ["/work"]:
            raise ValueError("unapproved mount")
        project = project["name"]
    if not re.fullmatch('[a-z0-9][a-z0-9./_-]*@sha256:[a-f0-9]{64}',image) or not re.fullmatch('[a-z][a-z0-9_-]*',project):
        raise ValueError('image/project')
    return ['--network=none','--read-only','--mount',f'type=volume,src={project},dst=/work',image]


def limits(cpu, memory_mb, seconds):
    """Enforce CPU, memory and runtime limits in the supported runner."""
    if type(cpu) not in (float,int) or type(memory_mb) is not int or type(seconds) is not int:
        raise ValueError("limits")
    if not (0<cpu<=64 and 128<=memory_mb<=65536 and 1<=seconds<=86400):
        raise ValueError('limits')
    return dict(timeout=seconds,args=[f'--cpus={cpu}',f'--memory={memory_mb}m',f'--memory-swap={memory_mb}m'])


def network(steps, allowed):
    """Differentiate offline steps and approved external dependencies in the execution plan."""
    if any(not isinstance(hosts,list) or any(not h.strip() for h in hosts) for hosts in steps.values()):
        raise ValueError("hosts")
    return {s:('offline' if not hosts else 'declared' if set(hosts)<=set(allowed) else 'blocked') for s,hosts in steps.items()}


def cache(sdk, lock, platform, flags):
    """Use SDK, Lockfile, Platform and relevant flags for separate caches."""
    if not all((sdk,lock,platform)):
        raise ValueError("incomplete cache identity")
    return hashlib.sha256(json.dumps([sdk,lock,platform,flags],sort_keys=True).encode()).hexdigest()


def integrity(expected, actual):
    """Reconcile saved checksums and expected file list before reuse."""
    return sorted(p for p in set(expected)|set(actual) if p not in actual or p not in expected or not expected[p] or expected[p]!=actual[p])


def overlap(changes):
    """Check changes to multiple orders in a temporary integration copy."""
    if changes and all(isinstance(paths, dict) for paths in changes.values()):
        lines = {}
        for task, paths in changes.items():
            for path, numbers in paths.items():
                for number in sorted(set(numbers)):
                    if type(number) is not int or number < 1:
                        raise ValueError("line number")
                    lines.setdefault((path,number), []).append(task)
        return [dict(path=p,line=n,tasks=sorted(tasks)) for (p,n),tasks in sorted(lines.items())
                if len(tasks) > 1]
    index = {}
    for task,paths in changes.items():
        for path in set(paths):
            index.setdefault(path,[]).append(task)
    return {k:v for k,v in index.items() if len(v)>1}


def orphans(folders, assigned):
    """Show unassigned directories with change status and owners for inspection."""
    return [dict(path=p,owner=o,dirty=d) for p,o,d in folders if p not in assigned]


def rebuild(source, runner, spec, actual):
    """Reconstructing a documented run on an independent machine."""
    independent = bool(source and runner and source != runner)
    if "tools" in spec and "tests" in spec:
        return dict(independent=independent,
                    tools=integrity(spec["tools"],actual.get("tools",{})),
                    tests=integrity(spec["tests"],actual.get("tests",{})))
    return dict(independent=independent,differences=integrity(spec,actual))


TOOLS = {
    421: (578, "Create working copies by order", checkout, "{\"commit\":\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\",\"approved\":[\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\"]}"),
    422: (579, "Creating an environment from a manifest", preflight, "{\"required\":{\"sdk\":\"3\",\"db\":\"ready\",\"fixture\":\"abc\"},\"available\":{\"sdk\":\"3\"}}"),
    423: (582, "Offer container profiles for Flutter orders", container, "{\"image\":\"flutter@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\",\"project\":\"demo\"}"),
    424: (583, "Limit resources per order", limits, "{\"cpu\":2,\"memory_mb\":1024,\"seconds\":300}"),
    425: (587, "Declare network access per test step", network, "{\"steps\":{\"test\":[],\"fetch\":[\"pub.dev\"],\"other\":[\"x\"]},\"allowed\":[\"pub.dev\"]}"),
    426: (589, "Forming cache keys from inputs", cache, "{\"sdk\":\"3\",\"lock\":\"1\",\"platform\":\"linux\",\"flags\":[\"--release\"]}"),
    427: (593, "Checking Cache Hits for Integrity", integrity, "{\"expected\":{\"a\":\"1\",\"b\":\"2\"},\"actual\":{\"a\":\"1\",\"c\":\"3\"}}"),
    428: (591, "Bringing together common changes with low conflict", overlap, "{\"changes\":{\"a\":[\"lib/a\"],\"b\":[\"lib/a\",\"test/b\"]}}"),
    429: (594, "Clean up orphaned working copies in a controlled manner", orphans, "{\"folders\":[[\"a\",\"owner\",true],[\"b\",\"other\",false]],\"assigned\":[\"b\"]}"),
    430: (598, "Testing environmental reproduction on a second computer", rebuild, "{\"source\":\"host1\",\"runner\":\"host2\",\"spec\":{\"sdk\":\"1\",\"commit\":\"abc\"},\"actual\":{\"sdk\":\"2\",\"commit\":\"abc\"}}"),
}
