"""GitHub and cooperation · 431–440."""
from graphlib import TopologicalSorter, CycleError

TITLE = "GitHub and cooperation"


def issue(device, platform, steps, expected, clean_evidence):
    """Capture device, platform, steps, expected behavior and corrected evidence as a draft."""
    if not steps or any(not step.strip() for step in steps):
        return dict(complete=False,missing=["steps"])
    return '\n'.join([platform+' · '+device]+[f'{i}. {s}' for i,s in enumerate(steps,1)]+['Expected: '+expected]+clean_evidence)


def duplicates(title, component, signature, issues):
    """Compare title, affected component and known error signature locally."""
    words = set(title.casefold().split())
    scores = []
    for n,t,c,s in issues:
        other = set(t.casefold().split())
        score = 2*bool(signature and s==signature)+int(c==component)+len(words&other)/max(1,len(words|other))
        if score and not (signature and s and s != signature):
            scores.append([n,score])
    return sorted(scores,key=lambda x:-x[1])


def three_way(base, local, remote):
    """Compare a locally edited draft with the current remote version."""
    missing = object()
    result,conflicts = {},[]
    for key in sorted(set(base)|set(local)|set(remote)):
        b,l,r = [d.get(key,missing) for d in (base,local,remote)]
        if l!=b and r!=b and l!=r:
            conflicts.append(key)
        else:
            v = r if l==b else l
            if v is not missing:
                result[key] = v
    return dict(merged=result,conflicts=conflicts)


def branch(planned, tip, dependencies, merged):
    """Match the planned start-up with target branch and open dependencies."""
    if isinstance(planned,dict):
        return dict(stale=not planned.get("sha") or planned["sha"] != tip.get("sha"),
                    wrongBase=not planned.get("base") or planned["base"] != tip.get("base"),
                    pending=sorted(set(dependencies)-set(merged)))
    return dict(stale=not planned or planned!=tip,pending=sorted(set(dependencies)-set(merged)))


def description(scope, screens, tests, risks):
    """Bringing together scope, screenshots, tests and risks in one editable description."""
    screens = screens or ["Open"]
    tests = tests or ["Open"]
    risks = risks or ["Open"]
    return '## Scope\n'+scope+''.join('\n\n## '+k+'\n'+'\n'.join('- '+v for v in rows) for k,rows in [('Screenshots',screens),('Tests',tests),('Risks',risks)])


def order(prs):
    """Present target industries, joint commits and technical requirements as a verifiable order."""
    deps = {k:sorted(set(req)|({base} if base in prs else set())) for k,(base,commits,req) in prs.items()}
    try:
        order = list(TopologicalSorter(deps).static_order())
    except CycleError as exc:
        return dict(cycle=exc.args[1])
    seen,shared = set(),{}
    for key in order:
        if key in prs:
            commits = prs[key][1]
            shared[key] = sorted(seen.intersection(commits))
            seen.update(commits)
    return dict(order=order,shared=shared,unknown=sorted(set(order)-set(prs)))


def review(previous, current):
    """Display newly added files and invalidated findings for each person checking."""
    if "revision" in current and "files" in current and isinstance(current["files"],dict):
        return {name:dict(review({name:old["files"]},current["files"])[name],
                          recheck=not current["revision"] or old.get("revision") != current["revision"])
                for name,old in previous.items()}
    return {p:dict(added=sorted(set(current)-set(old)),stale=sorted(k for k,v in old.items() if current.get(k)!=v)) for p,old in previous.items()}


def ci(assigned, steps):
    """Capture Runner Assignment, Setup, Build, Test and Upload as Separate Sources of Error."""
    if not assigned:
        return 'runner'
    return next((k for k,v in steps if v in ('failure','cancelled','timed_out')), 'no steps' if not steps else 'no recorded failure')


def merge_plan(target, required, planned, current):
    """Keep expected head SHAs, target branch and required checks in a plan."""
    result = {}
    for n,sha in planned.items():
        head,base,checks = current.get(n,[None,None,{}])
        result[n] = dict(head=sha,changed=not sha or head!=sha or target!=base,missing=[k for k in required if checks.get(k)!='success'])
    return result


def audit(planned, merged, opened, expected, files):
    """After an approved series of matching content and open PRs against the plan."""
    if isinstance(planned,dict):
        if not isinstance(merged,dict):
            raise ValueError("actual branches required")
        merged = [k for k,target in planned.items() if target and target == merged.get(k)]
    return dict(unmerged=sorted(set(planned)-set(merged)),remaining=sorted(set(planned)&set(opened)),drift=[p for p,v in expected.items() if p not in files or files[p]!=v])


TOOLS = {
    431: (597, "Offer issue templates for Flutter errors", issue, "{\"device\":\"emulator\",\"platform\":\"android\",\"steps\":[\"tap\"],\"expected\":\"open\",\"clean_evidence\":[\"screen.png\"]}"),
    432: (603, "Show similar issues before creating", duplicates, "{\"title\":\"login fails\",\"component\":\"auth\",\"signature\":\"X\",\"issues\":[[1,\"login error\",\"auth\",\"X\"],[2,\"map\",\"gps\",\"\"]]}"),
    433: (600, "Sync GitHub Changes Conflict-consciously", three_way, "{\"base\":{\"title\":\"old\"},\"local\":{\"title\":\"new\"},\"remote\":{\"title\":\"other\"}}"),
    434: (604, "Verify branch base before work starts", branch, "{\"planned\":\"abc\",\"tip\":\"def\",\"dependencies\":[1,2],\"merged\":[1]}"),
    435: (607, "Prepare PR drafts from running data", description, "{\"scope\":\"login\",\"screens\":[\"demo.png\"],\"tests\":[\"unit\"],\"risks\":[\"offline\"]}"),
    436: (608, "Visualize PR dependencies", order, "{\"prs\":{\"a\":[\"main\",[\"1\"],[]],\"b\":[\"a\",[\"1\",\"2\"],[\"a\"]]}}"),
    437: (611, "Highlight changes since last review", review, "{\"previous\":{\"sam\":{\"a\":\"1\"}},\"current\":{\"a\":\"2\",\"b\":\"1\"}}"),
    438: (612, "Differentiate CI errors by start phase", ci, "{\"assigned\":false,\"steps\":[]}"),
    439: (617, "Pre-check confirmed merge series", merge_plan, "{\"target\":\"main\",\"required\":[\"test\"],\"planned\":{\"12\":\"abc\"},\"current\":{\"12\":[\"abc\",\"main\",{\"test\":\"pending\"}]}}"),
    440: (614, "Evidence of integration on the target branch", audit, "{\"planned\":[1,2],\"merged\":[1],\"opened\":[2],\"expected\":{\"a\":\"1\"},\"files\":{\"a\":\"2\"}}"),
}
