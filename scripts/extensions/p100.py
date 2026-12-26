"""Phase 100 · Total phase acceptance 61–99 Documenting the next release decision."""
import argparse,json,math
from pathlib import Path
from scripts.stable_gate import CANDIDATE
from scripts.stability import sha
from .common import choice,card,report,json_field,now,digest,require,version,checkout

TITLE = "Total acceptance"
METRICS=("durationSeconds","successRate","manualSteps","cost")


def pilot(phase,evidence):
    if phase not in (97,98,99):
        return True
    proof=evidence.get("pilot") or {}
    if not isinstance(proof,dict):
        return False
    def named(key):
        return isinstance(proof.get(key),str) and bool(proof[key].strip())
    if not (named("operator") and named("reviewer") and
            proof["operator"].strip().casefold()!=proof["reviewer"].strip().casefold()):
        return False
    if phase==97:
        screens=proof.get("screens",[])
        return (named("android") and named("regression") and named("correction") and
                isinstance(screens,list) and len({s for s in screens if isinstance(s,str) and s.strip()})>=2)
    if phase==98:
        consumers=proof.get("consumers",{})
        return (named("rollback") and isinstance(consumers,dict) and len(consumers)>=2 and
                all(k.strip() and isinstance(v,str) and len(v)==40 and all(c in "0123456789abcdef" for c in v)
                    for k,v in consumers.items()))
    return named("installation") and named("recovery") and named("blockedOrder")


def review(head,data,stamp):
    sha(head)
    rows=[]
    for phase in range(61,100):
        evidence=data.get("phases",{}).get(str(phase),{})
        status="missing"
        if isinstance(evidence.get("reference"),str) and evidence["reference"].strip():
            status="stale"
            if evidence.get("commit")==head and type(evidence.get("at")) is int and 0<=stamp-evidence["at"]<=30*86400:
                status="verified" if evidence.get("passed") is True and pilot(phase,evidence) else "open"
        rows.append(dict(phase=phase,issue=phase+43,status=status,evidence=evidence))
    base=data.get("base",{})
    current=data.get("current",{})
    comparable=(base.get("commit")==CANDIDATE and current.get("commit")==head and
                base.get("profile") and base["profile"]==current.get("profile"))
    changes={}
    for key in METRICS:
        a,b=base.get(key),current.get(key)
        ok=comparable and all(type(n) in (float,int) and math.isfinite(n) and n>=0 for n in (a,b))
        if key=="cost":
            ok=ok and base.get("currency") and base["currency"]==current.get("currency")
        if key=="successRate":
            ok=ok and max(a,b)<=1
        changes[key]=b-a if ok else "Not comparable"
    return dict(commit=head,baseline=CANDIDATE,rows=rows,changes=changes,
                openIssues=[r["issue"] for r in rows if r["status"]!="verified"])


def panel(c):
    if c.key!="softwarefactory":
        yield card("Open the full acceptance review in softwarefactory")
        return
    _,head=checkout(c)
    if not head:
        yield card("Confirmed checkout missing")
        return
    if c.op:
        c.access(admin=True)
    if c.op=="load":
        raw=json_field(c)
        review(head,raw,now())
        c.save("acceptance","inputs",raw)
    data=c.get("acceptance","inputs",{})
    result=review(head,data,now())
    ref=digest([data,result])
    if c.op=="decision":
        require(c.ref==ref and c.fields["Decision"] in ("Delays","Approve"))
        require(c.fields["Decision"]=="Delays" or not result["openIssues"])
        require(all(c.fields[k].strip() for k in ("Reason","Risks","Rollback","Priorities")))
        version(c,"releaseReview",dict(result=result,source=data,actor=c.user["name"],time=now(),decision=c.fields))
    actions=[]
    if c.admin:
        actions=[choice("Accepting evidence","load",**{"Enter JSON":"phases, base, current laut docs/acceptance-100.md"}),
                 choice("Recording of decision","decision",ref,Decision=["Delays"] if result["openIssues"] else ["Delays","Approve"],
                    Reason="Reason",Risks="Open risks",Rollback="Backslide plan",Priorities="Next steps in order")]
    yield report("Acceptance · Manually reported supporting documents",result,head,str(result["changes"]),
                 *[f"Phase {r['phase']} · #{r['issue']} · {r['status']}" for r in result["rows"]],actions=actions)
    for row in c.all("releaseReview")[:5]:
        yield report(row["result"]["commit"],row,row["actor"],str(row["decision"]))


def example(t):
    proof=dict(operator="a",reviewer="b",android="Identification",regression="alt",correction="new",screens=["a","b"])
    t.assertTrue(pilot(97,dict(pilot=proof)))
    t.assertFalse(pilot(97,dict(pilot=dict(proof,reviewer="A"))))
    t.assertFalse(pilot(98,dict(pilot=proof)))
    t.assertFalse(pilot(99,dict(pilot=proof)))
    x=review(CANDIDATE,{},1)
    t.assertEqual(x["openIssues"],list(range(104,143)))
    raw={"phases":{"61":dict(reference="test",commit=CANDIDATE,at=1,passed=True)}}
    t.assertEqual(review(CANDIDATE,raw,1)["rows"][0]["status"],"verified")
    t.assertEqual(review(CANDIDATE,raw,31*86400)["rows"][0]["status"],"stale")


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("commit")
    p.add_argument("data",type=Path)
    args=p.parse_args()
    result=review(args.commit,json.loads(args.data.read_text(encoding="utf-8")),now())
    print(json.dumps(result,ensure_ascii=False,indent=2))
    raise SystemExit(int(bool(result["openIssues"])))
