"""Phase 73 · Clarify conflicting requirements before handover."""
import json
from .common import Records,card,choice,digest,orders,require,version

TITLE = "Mandatory questions"


def conflicts(data):
    questions=[]
    for path in sorted(set(data["include"])&set(data["exclude"])):
        questions.append(f"Scope and exclusion · {path}")
    for test,target in sorted(data["tests"].items()):
        if not target or target not in data["platforms"]:
            questions.append(f"Test {test} · Platform {target or 'missing'} Not agreed")
    return questions


def binding(r,doc):
    return digest([doc["sha256"],next((digest(v) for v in r.all("sources") if v["order"]==doc["sha256"]),None)])


def gate(db,doc):
    r=Records(db,doc["project"])
    spec=r.get("constraints",doc["sha256"])
    if not spec:
        return []
    key=binding(r,doc)
    return ["Obligation open · "+q for q in conflicts(spec)
            if r.get("answer",digest([key,spec,q]),{}).get("state")!="Resolved"]


def panel(c):
    for d in orders(c):
        ref=d["sha256"]
        if c.op=="check" and c.ref==ref:
            spec=json.loads(c.fields["Specifications JSON"])
            require(type(spec) is dict and set(spec)=={"include","exclude","tests","platforms"})
            require(all(type(spec[k]) is list and all(isinstance(s,str) for s in spec[k]) for k in ("include","exclude","platforms")))
            require(isinstance(spec["tests"],dict))
            conflicts(spec)
            c.save("constraints",ref,spec)
        yield card(f"Order #{d['taskId']} · v{d['version']}",d["scope"],d["limits"],d["tests"],
            actions=[choice("Testing specifications","check",ref,**{"Specifications JSON":'{"include":["lib/a.dart"],"exclude":[],"platforms":["ios"],"tests":{"smoke":"ios"}}'})] if c.operator else [])
        spec=c.get("constraints",ref)
        if not spec:
            continue
        for q in conflicts(spec):
            key=digest([binding(c,d),spec,q])
            if c.op=="answer" and c.ref==key:
                state=c.fields["Status"]
                reason=c.fields["Answer"].strip()
                require(state in ("Answered","Deferred","Resolved") and 0<len(reason)<=1000)
                c.save("answer",key,dict(state=state,reason=reason,actor=c.user["name"]))
            old=c.get("answer",key,{})
            yield card(q,"Specifications · "+digest(spec),old.get("state","Open"),old.get("reason"),
                actions=[choice("Save your answer","answer",key,Status=["Answered","Deferred","Resolved"],Answer="Reason")] if c.operator else [])


def example(t):
    data=dict(include=["a"],exclude=["a"],platforms=[],tests={"test":"linux"})
    t.assertEqual(len(conflicts(data)),2)
    t.assertFalse(conflicts(dict(data,exclude=[],platforms=["linux"])))
