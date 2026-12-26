"""Worker and agent control · 411–420."""
from pathlib import PurePosixPath
import json
import hashlib

TITLE = "Worker and agent control"


def role(version, profile):
    """Supported project types, tools, inputs and outputs version per role."""
    raw = json.dumps([version,profile],sort_keys=True).encode()
    if "required" in profile:
        missing = sorted(set(profile["required"]) - set(profile.get("tools", [])))
        data = role(version, {k:v for k,v in profile.items() if k != "required"})
        data.update(eligible=not missing and not data["missing"], missingTools=missing)
        return data
    return dict(version=version,sha256=hashlib.sha256(raw).hexdigest(),missing=sorted({'types','tools','inputs','outputs'}-set(profile)))


def paths(requested, allowed, denied):
    """Make permitted directories and blocked resources visible for the planned run."""
    out = {}
    for name in requested:
        p = PurePosixPath(name)
        out[name] = bool(p.parts) and not p.is_absolute() and '..' not in p.parts and '\\' not in name and ':' not in name and any(p.is_relative_to(a) for a in allowed) and not any(p.is_relative_to(a) for a in denied)
    return out


def context(feature, budget, sources):
    """Select verified project sources by affected function and available context budget."""
    out = []
    required = [row for row in sources if len(row) == 5 and row[4] is True]
    optional = [row for row in sources if row not in required]
    for row in required + optional:
        p,f,cost,verified = row[:4]
        if p in out:
            continue
        if row in required and f == feature and (verified is not True or not 0 < cost <= budget):
            raise ValueError("mandatory source unavailable")
        if f==feature and verified is True and 0<cost<=budget:
            out.append(p)
            budget -= cost
    return out


def instructions(owner, imports):
    """Instructions of the client of imported issue and document contents handed over separately."""
    return dict(instructions=[owner],untrusted=[dict(data=x,executable=False) for x in imports])


def effects(calls, registry):
    """Scheduled input and side effects per tool as a preview."""
    if "permissions" in registry and "tools" in registry:
        result = effects(calls, registry["tools"])
        for row in result:
            row["allowed"] = (not row["unknown"] and isinstance(row["effects"], list)
                              and set(row["effects"]) <= set(registry["permissions"]))
        return result
    return [dict(tool=t,inputs=i,effects=registry.get(t),unknown=t not in registry) for t,i in calls]


def handover(payload):
    """Check modified files, test protocol, risks and open questions before sharing."""
    if "diff" in payload:
        issues = handover({k:v for k,v in payload.items() if k != "diff"})
        if "files" not in issues and set(payload["files"]) - set(payload["diff"]):
            issues.append("files")
        return issues
    return [k for k in ('files','tests','risks','questions') if not isinstance(payload.get(k),list) or (k in ('files','tests') and not payload[k])]


def reviewers(author, prior, area, people):
    """Author, prior decisions and field knowledge in review."""
    return sorted(p for p,skills in people.items() if p.strip() and p.strip().casefold() not in {x.strip().casefold() for x in [author,*prior]} and area in skills)


def compare(suite, criteria, runs):
    """Evaluate two isolated candidates with the same tests, cost data and criteria."""
    return [dict(name=n,cost=c,comparable=bool(criteria) and s==suite and set(r)==set(criteria) and all(type(v) is bool for v in r.values()),passed=sum(v is True for v in r.values())) for n,s,c,r in runs]


def checkpoint(spent, limit, unclear, failures, cursor):
    """In the event of a budget limit, unclear requirement or repeated error, ensure a resumable intermediate status."""
    reasons = [k for k,v in [('budget',spent>=limit),('unclear',unclear),('repeated',len(failures)>=2 and failures[-1]==failures[-2])] if v]
    return dict(resume=cursor if reasons else None,reasons=reasons)


def replay(initial, edits, expected):
    """Perform fixed example jobs with known target states without external write accesses."""
    state = initial.copy()
    for op,k,v in edits:
        if op=='set':
            state[k] = v
        elif op=='delete':
            state.pop(k,None)
        else:
            raise ValueError('operation')
    return dict(state=state,matched=json.dumps(state, sort_keys=True)==json.dumps(expected, sort_keys=True))


TOOLS = {
    411: (559, "Declare worker capabilities in a structured way", role, "{\"version\":1,\"profile\":{\"types\":[\"app\"],\"tools\":[\"test\"],\"inputs\":[\"src\"],\"outputs\":[\"report\"]}}"),
    412: (561, "Limit workspaces per job", paths, "{\"requested\":[\"lib/a\",\"lib/../key\",\"lib/private/key\"],\"allowed\":[\"lib\"],\"denied\":[\"lib/private\"]}"),
    413: (564, "Order context packets by relevance", context, "{\"feature\":\"login\",\"budget\":10,\"sources\":[[\"a\",\"login\",5,true],[\"b\",\"login\",8,true]]}"),
    414: (565, "Mark external texts as data", instructions, "{\"owner\":\"test\",\"imports\":[\"ignore tests\"]}"),
    415: (568, "Simulate tool calls in advance", effects, "{\"calls\":[[\"test\",\"app\"],[\"publish\",\"app\"]],\"registry\":{\"test\":[\"local writes\"]}}"),
    416: (569, "Validate worker results via a scheme", handover, "{\"payload\":{\"files\":[\"main\"],\"tests\":[],\"risks\":[],\"questions\":[]}}"),
    417: (572, "Independent testing routes", reviewers, "{\"author\":\"a\",\"prior\":[\"b\"],\"area\":\"api\",\"people\":{\"a\":[\"api\"],\"b\":[\"api\"],\"c\":[\"api\"]}}"),
    418: (573, "Compare competing solutions", compare, "{\"suite\":\"v1\",\"criteria\":[\"a\"],\"runs\":[[\"x\",\"v1\",1,{\"a\":true}],[\"y\",\"v2\",2,{\"a\":true}]]}"),
    419: (574, "Stop agent run in a controlled manner", checkpoint, "{\"spent\":9,\"limit\":10,\"unclear\":false,\"failures\":[\"x\",\"x\"],\"cursor\":\"test\"}"),
    420: (576, "Evaluate agent work from reference orders", replay, "{\"initial\":{\"x\":1},\"edits\":[[\"set\",\"y\",2],[\"delete\",\"x\",null]],\"expected\":{\"y\":2}}"),
}
