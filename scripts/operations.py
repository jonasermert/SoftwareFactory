"""Operations shared by desktop and web. UI requests cannot supply executables."""
from scripts import acceptance
from scripts import final_decision
from scripts.acceptance import overview as evidence_overview
from scripts.access import Denied, audit
from scripts.ops_core import Context, queue, require
from scripts import extensions, timeline
from scripts.extensions import starters, lab
from scripts.extensions.lab import project
from scripts import budgets
from scripts import stability
from scripts import pr_quality
from scripts import coordination
from scripts import artifact_proof
from scripts import pilot_record
from scripts import stable_gate
from scripts import ci_health
from scripts import evidence_matrix
from scripts import retry_plan
from scripts import environment_diff
from scripts import reproduction
from scripts import machines
from scripts import pairing
from scripts import scheduling
from scripts import isolated_check
from scripts import recovery

SECTIONS = {
    "queue": ("Queue", queue),
    "timeline": ("Timeline", timeline.panel),
    "budgets": ("Budgets", budgets.panel),
    "stability": ("Test stability", stability.panel),
    "pr_quality": ("PR quality", pr_quality.panel),
    "coordination": ("Campaign", coordination.panel),
    "artifact_proof": ("Artifacts", artifact_proof.panel),
    "pilot_record": ("Pilot protocol", pilot_record.panel),
    "stable_gate": ("2.0 Stable", stable_gate.panel),
    "ci_health": ("GitHub Actions", ci_health.panel),
    "evidence_matrix": ("Test matrix", evidence_matrix.panel),
    "retry_plan": ("Repeat", retry_plan.panel),
    "environment_diff": ("Test environments", environment_diff.panel),
    "reproduction": ("Re-adjusting errors", reproduction.panel),
    "machines": ("Testing machines", machines.panel),
    "pairing": ("Compounds", pairing.panel),
    "scheduling": ("Allocations", scheduling.panel),
    "isolated_check": ("Computer results", isolated_check.panel),
    "recovery": ("Restarting", recovery.panel),
    "starters": ("Project templates", starters.panel),
    **extensions.sections(),
    "flutter_scan": ("Testing the Flutter project", project.panel),
    **lab.sections(),
    "phase_overview": ("Demonstration summary up to 1000", evidence_overview.panel),
    "final_decision": ("General decision", final_decision.panel),
    **acceptance.sections(),
}


def handle(store, data, identity, user):
    incoming = ci_health.prefetch(store,user,data)
    with store.access.transaction() as db:
        user = identity(db)
        keys = sorted(k for k,v in store.projects.items() if v.get("available", True)
                      and (user["role"]=="admin" or k in user["projects"]))
        key = data.get("project") or ("softwarefactory" if "softwarefactory" in keys else next(iter(keys),None))
        if key not in keys:
            raise Denied()
        page = data.get("page","queue")
        require(isinstance(page,str) and page in SECTIONS)
        c = Context(store,db,user,key,data)
        c.incoming = incoming
        if page in ('queue','machines','budgets','isolated_check'):
            import time
            scheduling.expire(c,int(time.time()))
        try:
            cards = list(SECTIONS[page][1](c))
            if 99 in extensions.catalogue():
                guide = extensions.catalogue()[99]
                step = {"p96":0,"p86":1,"machines":2,"pairing":2,"queue":3,"p88":4,
                        "p91":5,"p92":5,"p94":6,"p95":6,"recovery":6}.get(page)
                if step is not None:
                    help_card = guide.guide(guide.STEPS[step])
                    if page == "queue" and cards:
                        summary = cards[0]
                        summary["lines"].append(help_card["title"])
                        summary.setdefault("url", help_card["url"])
                    else:
                        cards.append(help_card)
        except (ValueError,TypeError,KeyError,IndexError,OverflowError,OSError,AttributeError) as exc:
            raise Denied(400,"Checking data or conditions.") from exc
        if c.op:
            audit(db,user["name"],"operations."+page,key)
    for thread in c.after:
        thread.start()
    sections={k:v[0] for k,v in SECTIONS.items()
              if (c.admin or k not in ("pairing","stable_gate","artifact_proof"))
              and (key=="softwarefactory" or k!="stable_gate")}
    return dict(project=key,projects=keys,sections=sections,
                cards=cards,notice=c.notice,cursor=c.next_cursor)
