"""Phase 75 · Testing changes to routing and worker rules against reference cases."""
import json
import argparse
from pathlib import Path
from .common import card,choice,report,digest,require

TITLE = "Routing samples"
BASE={
    "Markdown":dict(roles=["writer","reviewer"],checks=["links"],questions=[],context=["md"]),
    "Flutter":dict(roles=["flutter-builder","qa","reviewer"],checks=["analyze","flutter test"],questions=[],context=["md","dart"]),
    "Dart":dict(roles=["dart-builder","qa","reviewer"],checks=["analyze","dart test"],questions=[],context=["md","dart"]),
    "Multi-project":dict(roles=["foreman"],checks=["campaign"],questions=["Separate objectives"],context=["md"]),
    "Rejected":dict(roles=[],checks=[],questions=["Access is missing"],context=[])}


def diff(a,b):
    require(type(b) is dict and set(a)==set(b))
    result=[]
    for case in a:
        require(set(a[case])==set(b[case]))
        for field,x in a[case].items():
            y=b[case][field]
            require(type(y) is list and all(isinstance(s,str) for s in y))
            if x!=y:
                result.append(dict(case=case,field=field,before=x,after=y,
                   lostReview=field=="roles" and "reviewer" in x and "reviewer" not in y))
    return result


def panel(c):
    base=c.get("routing","expected",BASE)
    yield report("Reference cases",base,*base,actions=[choice("Comparisons","compare",**{"Rules JSON":"Amended reference export"})] if c.operator else [])
    if c.op:
        candidate=json.loads(c.fields["Rules JSON"])
        changes=diff(base,candidate)
        if c.op=="accept":
            require(c.admin and c.ref==digest([base,candidate]) and c.fields["Reason"].strip())
            c.save("routingHistory",digest([base,candidate]),dict(reason=c.fields["Reason"],actor=c.user["name"],changes=changes))
            c.save("routing","expected",candidate)
            yield card("Reference updated")
        else:
            yield report("Deviations",changes,*[json.dumps(x,ensure_ascii=False) for x in changes],
                actions=[choice("Take over the reference","accept",digest([base,candidate]),c.fields,Reason="Reason for change")] if changes and c.admin else [])


def example(t):
    t.assertEqual(diff(BASE,BASE),[])
    change=dict(BASE,Dart=dict(BASE["Dart"],roles=["qa"],checks=["tests"]))
    t.assertTrue(diff(BASE,change)[0]["lostReview"])
    t.assertEqual(len(diff(BASE,change)),2)


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("files",type=Path,nargs=2)
    print(json.dumps(diff(*(json.loads(f.read_text()) for f in p.parse_args().files)),indent=2))
