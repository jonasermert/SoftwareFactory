"""Phase 74 · Check transfers between worker roles with evidence."""
import argparse
from pathlib import Path
import json
from .common import card,choice,report,require,orders,digest
from .p073 import binding,gate
from scripts.approvals import author
from scripts.access import Denied

TITLE = "Transfer chain"
STEPS=["Specifications","Implementation","QA","Review"]


def validate(data):
    require(data["schema"]=="factory.handoff.v1" and not data["questions"])
    index=0
    for event in data["events"]:
        require(index<len(STEPS) and event["step"]==STEPS[index])
        require(event["commit"]==data["commit"] and event["source"]==data["source"] and event["order"]==data["order"])
        require(event["result"] in ("Accept","Return") and event["reason"].strip() and event["proof"].strip())
        require(event["actor"]!=event["sender"] and event["actor"]!=data["author"])
        index=index+1 if event["result"]=="Accept" else max(0,index-1)
    return index


def panel(c):
    for d in orders(c):
        ref=binding(c,d)
        questions=gate(c.db,d)
        if questions or not any(v["order"]==d["sha256"] for v in c.all("sources")):
            yield card(f"#{d['taskId']} · Transfer blocked",*(questions or ["Source selection missing"]))
            continue
        owner=author(c.db,d["taskId"],d["version"])
        data=dict(schema="factory.handoff.v1",source=ref,commit=d["commit"],order=d["sha256"],
                  author=owner,questions=questions,events=c.get("handoff",ref,[]))
        index=validate(data)
        if c.op=="submit" and c.ref==ref:
            require(owner and c.fields["token"]==digest(data) and index<4)
            events=data["events"]
            sender=events[-1]["actor"] if events else owner
            events.append(dict(step=STEPS[index],order=d["sha256"],source=ref,commit=d["commit"],
                actor=c.user["name"],sender=sender,reason=c.fields["Reason"],proof=c.fields["Evidence"],
                result=c.fields["Decision"]))
            index=validate(data)
            c.save("handoff",ref,events)
        yield report(f"#{d['taskId']} · "+(STEPS[index] if index<4 else "Complete"),data,d["commit"],ref,
            *[f"{i['step']} · {i['actor']} · {i['result']} · {i['reason']} · {i['proof']}" for i in data["events"]],
            actions=[choice("Keeping the hand over","submit",ref,dict(token=digest(data)),Decision=["Accept","Return"],
                Reason="Result",Evidence="Test report or artifact ID")] if index<4 and c.operator and c.user["name"]!=owner else [])


def example(t):
    x=dict(schema="factory.handoff.v1",author="a",questions=[],source="x",commit="sha",order="d",events=[])
    for step in STEPS:
        x["events"].append(dict(step=step,result="Accept",proof="test",reason="ok",actor="b",sender="a",commit="sha",order="d",source="x"))
    t.assertEqual(validate(x),4)
    x["events"][-1]["commit"]="old"
    with t.assertRaises(Denied):
        validate(x)


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("file",type=Path)
    raise SystemExit(0 if validate(json.loads(p.parse_args().file.read_text()))==4 else 2)
