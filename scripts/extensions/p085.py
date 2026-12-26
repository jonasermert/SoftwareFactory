"""Phase 85 · Create migration plans for incompatible package changes."""
from graphlib import TopologicalSorter,CycleError
from scripts.stability import create,name
from .common import choice,card,require,digest,report,json_field
from .p081 import catalog,links

TITLE = "Migration plan"


def blockers(sequence,after,checked):
    require(len(sequence)==len(set(sequence)) and set(after)==set(sequence))
    try:
        tuple(TopologicalSorter(after).static_order())
    except CycleError:
        return ["Cycle"]
    seen=set()
    errors=[]
    for key in sequence:
        if not set(after[key])<=seen:
            errors.append(key+" · Previously Missing")
        if key not in checked:
            errors.append(key+" · Consumer test missing")
        seen.add(key)
    return errors


def panel(c):
    projects=catalog(c)
    targets={x["consumer"] for x in links(projects) if x["provider"]==c.key and x["direct"]}
    if not targets:
        yield card("No clear consumers")
        return
    head=projects[c.key]["commit"]
    changes=c.get("api",head,{}).get("changes",[])
    if c.operator:
        yield card("Plan migration",*sorted(targets),actions=[choice("Check the order","preview",
          **{"Enter JSON":"sequence, after, transition and rollback per consumer"})])
    if not c.op:
        return
    raw=json_field(c)
    order=raw["sequence"]
    require(set(order)==targets)
    checked=set()
    for key in targets:
        ref=digest(dict(consumer=key,provider=c.key,consumerHead=projects[key]["commit"],providerHead=head))
        if c.get("consumer",ref,{}).get("candidate")=="passed":
            checked.add(key)
    errors=blockers(order,raw["after"],checked)
    plan=dict(package=head,sequence=order,after=raw["after"],symbols=[r["symbol"] for r in changes],
              targets={k:dict(head=projects[k]["commit"],version=name(raw["transition"][k]),rollback=name(raw["rollback"][k])) for k in order})
    require(all(set(v)<=targets for v in raw["after"].values()))
    if not changes:
        errors.append("API comparison is missing or contains no changes")
    key=digest(plan)
    if c.op=="confirm":
        require(not errors and c.ref==key)
        ids=[create(c,digest([key,k]),"Migration · "+k,str(plan["targets"][k])) for k in order]
        c.save("migration",key,dict(plan=plan,tasks=ids))
        yield card("Campaign draft",str(ids))
    yield report("Preview",plan," → ".join(order),*errors,str(plan["targets"]),str(plan["symbols"]),
                 actions=[choice("Create maps and draft","confirm",key,c.fields)] if not errors and c.op=="preview" else [])


def example(t):
    x={"a":[],"b":["a"]}
    t.assertEqual(blockers(["a","b"],x,{"a","b"}),[])
    t.assertTrue(blockers(["b","a"],x,{"a"}))
    t.assertEqual(blockers(["a","b"],dict(x,a=["b"]),set()),["Cycle"])
