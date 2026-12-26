"""API contracts and test servers · 291–300."""
from collections import Counter
import json
from hashlib import sha256

TITLE = "API contracts and test servers"


def openapi(spec):
    """Decompose operations, schemes and local references from provided specifications."""
    refs=set()
    def walk(obj):
        if type(obj) is dict:
            if "$ref" in obj:
                refs.add(obj["$ref"])
            for v in obj.values():
                walk(v)
        elif type(obj) is list:
            for v in obj:
                walk(v)
    walk(spec)
    if len(refs) > 512:
        raise ValueError("too many references")
    local = sorted(x for x in refs if x.startswith("#/"))
    resolution = {}
    for pointer in local:
        seen = set()
        current = pointer
        while current.startswith("#/"):
            if current in seen or len(seen) >= 32:
                resolution[pointer] = "cycle" if current in seen else "depth"
                break
            seen.add(current)
            node = spec
            for part in current[2:].split("/"):
                key = part.replace("~1", "/").replace("~0", "~")
                if isinstance(node, dict) and key in node:
                    node = node[key]
                elif isinstance(node, list) and key.isdecimal() and int(key) < len(node):
                    node = node[int(key)]
                else:
                    resolution[pointer] = "missing"
                    break
            if pointer in resolution:
                break
            if isinstance(node, dict) and "$ref" in node:
                current = node["$ref"]
            else:
                resolution[pointer] = node.get("type", "object") if isinstance(node, dict) else "value"
                break
        else:
            resolution[pointer] = "external"
    verbs = {"get","post","put","delete","patch","options","head","trace"}
    return dict(routes=[[k,m] for k,ops in spec["paths"].items() for m in ops if m in verbs],
                local=local, external=sorted(refs-set(local)), resolution=resolution)


def breaking(old, new):
    """Report new mandatory fields, changed response types and remote operations to the base."""
    result = dict(required=sorted(set(new["required"])-set(old["required"])),
                  removed=sorted(set(old["codes"])-set(new["codes"])))
    if "operations" in old or "operations" in new:
        before, after = old.get("operations", {}), new.get("operations", {})
        result["removedOperations"] = sorted(set(before)-set(after))
        result["changedResponses"] = sorted(k for k in before.keys() & after.keys()
                                            if before[k] != after[k])
    return result


def models(required, enums, record):
    """Test deserialization and reserialization against versioned JSON examples."""
    return dict(missing=sorted(set(required)-set(record)),unknown=[k for k,v in enums.items() if k in record and record[k] not in v])


def local_server(routes, requests):
    """Provide explicitly selected routes with synthetic responses on a free loopback port."""
    return [routes.get(path,[404,None]) for path in requests]


def faults(requests, faults):
    """Target timeouts, invalid responses and regular error codes."""
    counts=Counter()
    out=[]
    for route in requests:
        counts[route]+=1
        out.append(faults.get(route,{}).get(str(counts[route]),200))
    return out


def pages(pages):
    """Compare cursor and offset among new, deleted and duplicate elements."""
    return list(dict.fromkeys(i for page in pages for i in page))


def late(latest, responses, cancelled):
    """Log broken and outdated responses separately when navigation or search changes."""
    if isinstance(latest,dict):
        result=dict(accepted=[],cancelled=[],stale=[])
        for ident,value in responses:
            if ident in cancelled:
                result["cancelled"].append(ident)
            elif ident!=latest["id"]:
                result["stale"].append(ident)
            else:
                result["accepted"].append(value)
        return result
    return [v for request,v in responses if request==latest and request not in cancelled]


def generator(schema, version, previous, output):
    """Compare Generator Version, Contract and Output in a Temporary Copy."""
    return dict(input=sha256(json.dumps([schema,version],sort_keys=True).encode()).hexdigest(),
                changed=sorted(k for k in set(previous)|set(output) if k not in previous or k not in output or previous[k]!=output[k]))


def compatibility(required, backend):
    """Document compatibility of an app commit to multiple deployed API versions."""
    if isinstance(required,dict):
        import re
        if not re.fullmatch("[0-9a-f]{40}",required["commit"]) or not backend:
            raise ValueError("commit or backend")
        missing=compatibility(required["operations"],backend)
        return dict(commit=required["commit"],missing=missing,
                    blocked=sorted(k for k,v in missing.items() if v))
    return {k:sorted(set(required)-set(v)) for k,v in backend.items()}


def flow(responses, retries):
    """Check core flow from widget to repository and HTTP client to local response."""
    out=[]
    attempt=0
    for status in responses:
        if status>=500 and attempt<retries:
            out.append("retry")
            attempt+=1
        else:
            out.append("success" if 200<=status<300 else "error")
            attempt=0
    return out


TOOLS = {
    291: (498, "Read OpenAPI contracts locally", openapi, "{\"spec\":{\"paths\":{\"/notes\":{\"get\":{}}},\"components\":{\"schemas\":{\"Node\":{\"$ref\":\"#/components/schemas/Node\"}}}}}"),
    292: (500, "Classify API changes for clients", breaking, "{\"old\":{\"required\":[\"id\"],\"codes\":[200,404]},\"new\":{\"required\":[\"id\",\"title\"],\"codes\":[404]}}"),
    293: (499, "Compare Dart Models with Examples", models, "{\"required\":[\"id\"],\"enums\":{\"kind\":[\"a\",\"b\"]},\"record\":{\"id\":1,\"kind\":\"c\"}}"),
    294: (501, "Start local test server from contracts", local_server, "{\"routes\":{\"/notes\":[200,[]]},\"requests\":[\"/notes\",\"/missing\"]}"),
    295: (503, "Define error scenarios per API call", faults, "{\"requests\":[\"a\",\"b\",\"a\"],\"faults\":{\"a\":{\"2\":503}}}"),
    296: (505, "Testing side navigation for data changes", pages, "{\"pages\":[[1,2],[2,3]]}"),
    297: (507, "Track cancelled requests", late, "{\"latest\":2,\"responses\":[[2,\"B\"],[1,\"A\"]],\"cancelled\":[]}"),
    298: (509, "Testing client generation reproducibly", generator, "{\"schema\":{\"type\":\"string\"},\"version\":\"1\",\"previous\":{\"a\":\"1\"},\"output\":{\"a\":\"2\"}}"),
    299: (511, "Linking Contract Examinations to Backend Stands", compatibility, "{\"required\":[\"get\",\"save\"],\"backend\":{\"v1\":[\"get\",\"save\"],\"v2\":[\"get\"]}}"),
    300: (513, "Deliver end-to-end sample with test server", flow, "{\"responses\":[503,200,422],\"retries\":1}"),
}
