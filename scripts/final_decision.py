"""Authenticated, project-local candidate decisions. No publishing side effects."""
from datetime import datetime, timezone
import json
from uuid import uuid4

from scripts.acceptance import field, sections
from scripts.acceptance.overview import collect
from scripts.extensions.common import card, checkout, choice, digest, members, now, report, require, tree, version
from scripts.extensions.lab.review import MAX_AGE, state as lab_status
from scripts.reference_projects import unique_fields
from scripts.release_review import audit, label

STAGES = ((44,100),(208,500),(501,540),(541,570),(571,600),(601,700),(701,800),(801,900),(901,990))


def evidence(c, root, head, data, clock):
    overview = collect(c,head,clock)
    index = {x["phase"]:x for x in overview["entries"] if x["phase"]<=990}
    records = {h[0]["phase"]:h[0] for kind in (*sections(),"phase_review") for h in c.all(kind) if h}
    # Terminal and starter reviews predate the numbered lab modules.
    for n,issue in enumerate((413,412,*range(414,425)),208):
        index[n] = dict(phase=n,issue=issue,section="Terminal and templates",
                        status=lab_status(records.get(n),head,clock))
    selected = data.get("criteria",sorted(index))
    require(isinstance(selected,list) and all(type(n) is int and n in index for n in selected)
            and len(set(selected))==len(selected))
    gaps = []
    if len(selected)<len(index) and not label(data.get("scopeReason")):
        gaps.append("scope")
    for start,end in STAGES:
        if not any(start<=n<=end for n in selected):
            gaps.append(f"stage-{start}")
    checks = []
    for n in sorted(selected):
        row = records.get(n,{})
        status = index[n]["status"]
        if status=="verified":
            if not 0<=clock-row.get("submitted",row.get("time",0))<=MAX_AGE:
                status = "expired"
            elif "submitted" in row and (not row["submitted"]<=row["review"].get("at",0)<=clock
                    or not row["review"].get("reviewer") or row["review"].get("accepted") is not True
                    or row["review"]["reviewer"].casefold()==row["author"].casefold()):
                status = "Review review"
        checks.append(dict(index[n],status=status,proof=digest(row)))
        if status!="verified":
            gaps.append(f"phase-{n}")
    trial = c.get("rehearsal","latest",{})
    review = trial.get("review",{})
    if not (trial.get("commit")==head and trial.get("sha256") and review.get("accepted") is True
            and trial.get("author") and review.get("actor")
            and review.get("actor","").casefold()!=trial.get("author","").casefold()
            and clock-MAX_AGE<=trial.get("time",0)<=review.get("time",0)<=clock):
        gaps.append("rehearsal")
    files = tree(root,head)
    guides = {}
    for key in ("installationGuide","operationsGuide"):
        path = data.get(key,"")
        item = files.get(path,{})
        if (not path.endswith(".md") or item.get("mode") not in ("100644","100755")
                or not item.get("size")):
            gaps.append(key+"-file")
        else:
            guides[path] = item["oid"]
    if len(guides)!=2:
        gaps.append("two-guides")
    accounts = members(c)
    for name,p in data["platforms"].items():
        for i,risk in enumerate(p.get("risks") or [],1):
            if risk.get("owner") not in accounts or accounts[risk["owner"]] not in ("operator","admin"):
                gaps.append(f"{name}-risk-{i}-account")
    return dict(checks=checks,excluded=sorted(index.keys()-set(selected)),guides=guides,
                trial=digest(trial),bundle=trial.get("sha256"),gaps=gaps)


def evaluate(c, root, head, row, clock):
    data = row["candidate"]
    review = row.get("review",{})
    result = audit(dict(data,owner=row["author"],reviewer=review.get("actor"),
                        reviewReference=review.get("note")),head,datetime.fromtimestamp(clock,timezone.utc))
    proof = evidence(c,root,head,data,clock)
    gaps = result["globalBlockers"]+proof["gaps"]
    if review.get("accepted") is not True:
        gaps.append("review-pending-or-rejected")
    elif (review["proof"]!=digest(proof) or not row["time"]<=review["time"]<=clock
          or members(c).get(review["actor"]) not in ("admin","operator")):
        gaps.append("review-stale")
    if data["decision"]!="release":
        gaps.append("no-release-proposal")
    return dict(proof=proof,blockers=gaps,platforms=result["platforms"],
                delta=result["differenceFrom500"],ready=not gaps and result["evidenceComplete"])


def panel(c):
    root,head = checkout(c)
    actor = c.user["name"]
    row = c.get("decision","latest",{})
    clock = now()
    current = bool(head and row and row["candidate"]["commit"]==head)
    state = evaluate(c,root,head,row,clock) if current else {}
    if c.op:
        c.access()
        require(head and c.ref==digest([head,row,state]),"Data modified. Update view.")
        if c.op=="propose":
            raw = c.fields["JSON"]
            require(len(raw)<=48000)
            try:
                data = json.loads(raw,object_pairs_hook=unique_fields)
            except RecursionError:
                require(False)
            require(type(data) is dict and data["commit"]==head)
            for key in ("owner","reviewer","reviewReference"):
                data.pop(key,None)
            row = dict(id=uuid4().hex,candidate=data,author=actor,time=clock)
        else:
            require(current and not row.get("final"))
            note = field(c,"Reason",200)
            if c.op in ("endorse","reject"):
                require(not row.get("review") and actor.casefold()!=row["author"].casefold())
                row["review"] = dict(actor=actor,time=clock,note=note,accepted=c.op=="endorse",
                                     proof=digest(state["proof"]))
            else:
                c.access(admin=True)
                require(c.op in ("release","stop","rework"))
                approved = []
                if c.op=="release":
                    require(state["ready"] and actor.casefold()!=row["review"]["actor"].casefold(),
                            "Release blocked.")
                    approved = row["candidate"]["required"]
                row["final"] = dict(actor=actor,time=clock,decision=c.op,reason=note,
                                    approved=approved,assessment=state)
                c.save("decision_archive",row["id"],row)
        state = evaluate(c,root,head,row,clock)
        current = True
        version(c,"decision_history",row)
        c.save("decision","latest",row)
    actions = []
    ref = digest([head,row,state])
    if head and c.operator:
        actions.append(choice("Proposal for a proposal","propose",ref,JSON="factory.candidate.v1"))
        if current and "final" not in row:
            def action(title,op):
                actions.append(choice(title,op,ref,Reason="Supporting documents and justification"))
            if not row.get("review") and actor.casefold()!=row["author"].casefold():
                action("Documents and both manuals confirm","endorse")
                action("Refusal","reject")
            if c.admin:
                action("Changes requested","rework")
                action("Stop","stop")
                if state["ready"] and actor.casefold()!=row["review"]["actor"].casefold():
                    action("Documenting the release","release")
    status = row.get("final",{}).get("decision","Draft") if current else "No current proposal"
    if current and row.get("final") and row["final"]["assessment"]!=state:
        status = "Historical · Supporting documents modified"
    summary = dict(commit=head,status=status,platforms=state.get("platforms",[]),delta=state.get("delta"))
    yield report("General decision · "+status,
                 dict(summary,record=row,assessment=state) if c.operator else summary,
                 head or "Linking project", "Decisions shall not trigger publication.",
                 "Obstacles · "+", ".join(state.get("blockers",[])[:12]),
                 "Minutes to phase 500 · "+str(state.get("delta") or "Not comparable"),
                 actions=actions)
    for platform in summary["platforms"]:
        yield card(platform["platform"],", ".join(platform["blockers"]) or "Platform evidence complete")
    if c.operator:
        for record in c.all("decision_archive")[:10]:
            yield report("Protocol · "+record["final"]["decision"],record,
                         record["candidate"]["commit"],record["final"]["reason"])
