"""Total and reference projects · 491–500."""
from datetime import date
from statistics import median
import json
import hashlib

THEMES = ["Architecture and Features","Navigation and Deep Links","Design system and components","Accessibility in everyday life","Internationalisation","Data management and migration","Offline operation and synchronisation","API contracts and test servers","Test strategy and test data","Visual testing","Performance and resources","Android development","iOS and macOS","Web and desktop","Devices and platform channels","Package maintenance in Monorepo","Documentation and package quality","Supply chain and project protection","Orders from product goals","Worker and agent control","Isolated development environments","GitHub and cooperation","Build and distribution","Store preparation","Operation and error diagnosis","Team and project portfolio","Factory operation and restoration","Total and reference projects"]

TITLE = "Total and reference projects"


def reference(approved, projects):
    """Select an app, a package, a monorepo and a desktop project with approved test data."""
    return {k:[name for kind,name,data in projects if kind==k and data in approved] for k in ('app','package','monorepo','desktop')}


def starter(files, required):
    """Create a full starter with navigation, data source and tests in an isolated checkout."""
    return dict(missing=[k for k in required if not files.get(k,'').strip()],hashes={p:hashlib.sha256(s.encode()).hexdigest() for p,s in files.items()})


def pipeline(order, commit, approved, events):
    """Perform a shared order via generator, implementation, review and device testing."""
    stages = ['generate','implement','review','device']
    done = []
    if approved is True and order and commit:
        for key,sha,stage,ok in events:
            if key==order and sha==commit and len(done)<len(stages):
                if stage!=stages[len(done)] or ok is not True:
                    break
                done.append(stage)
    return dict(done=done,pending=stages[len(done):])


def migration(api, consumers, proofs, fallback):
    """Perform a real API migration with separate consumer checks and fallback plan."""
    if isinstance(api, dict):
        missing = {}
        for consumer in consumers:
            tests = proofs.get(consumer,{})
            gaps = [v for v in ("old","new") if not api.get(v) or tests.get(api[v]) is not True]
            if gaps:
                missing[consumer] = gaps
        return dict(unverified=missing,rollback=bool(fallback and fallback == api.get("old")
                                                     and fallback != api.get("new")))
    return dict(unverified=[p for p in consumers if p not in proofs or proofs[p][0]!=api or proofs[p][1] is not True],rollback=bool(fallback and fallback!=api))


def waves(tasks, workers):
    """Processing independent and coupled changes simultaneously over multiple runners."""
    done,waves = set(),[]
    if any(not worker.strip() for worker in workers) or not workers or len(set(workers))!=len(workers):
        raise ValueError('workers')
    while len(done)<len(tasks):
        available = sorted(k for k,deps in tasks.items() if k not in done and set(deps)<=done)
        if not available:
            raise ValueError('cycle or unknown dependency')
        wave = dict(zip(workers,available))
        waves.append(wave)
        done.update(wave.values())
    return waves


def clients(build, journeys, browsers, proofs):
    """Acceptance identical core processes on a fresh Windows installation and in supported browsers."""
    out = {}
    for k in ['windows']+browsers:
        sha,fresh,passed = proofs.get(k,[None,False,[]])
        out[k] = [j for j in journeys if not build or sha!=build or fresh is not True or j not in passed]
    return out


def drill(before, confirmed, restored, queued):
    """In an isolated dress rehearsal, combine runner failure and board recovery."""
    return dict(lost=sorted(set(before)-set(restored)),repeated=sorted(set(confirmed)&set(queued)),unassigned=sorted(set(before)-set(confirmed)-set(queued)),duplicates=len(queued)-len(set(queued)))


def measures(profile, rows):
    """Evaluate throughput time, manual interventions, detected errors and costs under comparable conditions."""
    if isinstance(profile,dict):
        groups = {}
        for size in profile["sizes"]:
            samples = [row[1:] for row in rows if row[0] == size]
            values = {}
            missing = {}
            for i, key in enumerate(("duration","manual","defects","cost")):
                measured = [r[i] for r in samples if len(r)>i and r[i] is not None]
                missing[key] = len(samples)-len(measured)
                values[key] = median(measured) if measured else None
            groups[size] = dict(count=len(samples), medians=values, missing=missing)
        return groups
    selected = [row[1:] for row in rows if row[0]==profile]
    return dict(count=len(selected),medians=dict(zip(['duration','manual','defects','cost'],map(median,zip(*selected)))))


def independent(author, reviewer, fresh, proofs):
    """A second person checks the most important user journeys, documentation and fallback options with a fresh profile."""
    if "blockers" in proofs:
        result = independent(author,reviewer,fresh,{k:v for k,v in proofs.items() if k != "blockers"})
        result["blockers"] = [dict(issue=b["issue"],owner=b.get("owner"),retest=b.get("retest"))
                              for b in proofs["blockers"] if b.get("closed") is not True]
        return result
    return dict(independent=bool(author and reviewer and author.strip() and reviewer.strip() and author.strip().casefold()!=reviewer.strip().casefold() and fresh is True),missing=[k for k in ('journeys','docs','rollback') if not proofs.get(k)])


def board(as_of, max_age, commit, evidence):
    """Bundle the implementation status, current evidence and remaining limits for all topic blocks in a decision template."""
    today = date.fromisoformat(as_of)
    if type(max_age)!=int or max_age<0 or not commit:
        raise ValueError('scope')
    blocks = []
    groups = [(208,211,"Projekt-Terminal absichern"),(211,221,"Start projects from templates")]
    groups.extend((221+i*10,231+i*10,theme) for i,theme in enumerate(THEMES))
    for start,stop,theme in groups:
        row = evidence.get(str(start),{})
        missing = sorted(set(range(start,stop))-set(row.get('phases',[])))
        issues = [k for k in ('proof','project','author','reviewer','date') if not isinstance(row.get(k),str) or not row[k].strip()]
        if row.get('commit')!=commit:
            issues.append('revision')
        if row.get('date') and not 0<=(today-date.fromisoformat(row['date'])).days<=max_age:
            issues.append('stale')
        if str(row.get('author')).strip().casefold()==str(row.get('reviewer')).strip().casefold():
            issues.append('independence')
        if row.get('limits')!=[]:
            issues.append('limitations')
        blocks.append(dict(start=start,theme=theme,issues=issues,missing=missing,evidence=row))
    result=dict(blocks=blocks,open=[b['start'] for b in blocks if b['issues'] or b['missing']],decision=None)
    if "review" in evidence:
        choice=evidence["review"]
        if (choice.get("commit")!=commit or not choice.get("actor","").strip() or
                not choice.get("reason","").strip() or not choice.get("priorities") or
                not isinstance(choice["priorities"],list) or
                not all(isinstance(item,str) and item.strip() for item in choice["priorities"]) or
                choice.get("verdict") not in ("defer","stop","approve") or
                not 0<=(today-date.fromisoformat(choice["date"])).days<=max_age):
            raise ValueError("review incomplete")
        if result["open"] and choice["verdict"]=="approve":
            raise ValueError("missing evidence")
        result["recordedReview"]={k:choice[k] for k in ("commit","actor","date","reason","priorities","verdict")}
    return result


TOOLS = {
    491: (698, "Define a reference portfolio for final purchase", reference, "{\"approved\":[\"demo\"],\"projects\":[[\"app\",\"sample\",\"demo\"],[\"package\",\"core\",\"real\"]]}"),
    492: (699, "New Flutter project from order to demo lead", starter, "{\"files\":{\"lib/main.dart\":\"runApp(App());\",\"lib/routes.dart\":\"routes\",\"test/app_test.dart\":\"testWidgets\"},\"required\":[\"lib/main.dart\",\"lib/routes.dart\",\"lib/data.dart\",\"test/app_test.dart\"]}"),
    493: (700, "Extend existing app with a feature", pipeline, "{\"order\":\"42\",\"commit\":\"abc\",\"approved\":true,\"events\":[[\"42\",\"abc\",\"generate\",true],[\"42\",\"abc\",\"implement\",true],[\"42\",\"abc\",\"device\",true]]}"),
    494: (701, "Update a shared package across multiple apps", migration, "{\"api\":\"v2\",\"consumers\":[\"web\",\"win\"],\"proofs\":{\"web\":[\"v2\",true]},\"fallback\":\"v1\"}"),
    495: (702, "Testing Monorepo under parallel load", waves, "{\"tasks\":{\"a\":[],\"b\":[],\"c\":[\"a\",\"b\"]},\"workers\":[\"one\",\"two\"]}"),
    496: (703, "Desktop and Web Releases Together", clients, "{\"build\":\"abc\",\"journeys\":[\"save\"],\"browsers\":[\"firefox\",\"chrome\"],\"proofs\":{\"windows\":[\"abc\",true,[\"save\"]],\"chrome\":[\"abc\",false,[\"save\"]]}}"),
    497: (704, "Manage failure during delivery", drill, "{\"before\":[\"a\",\"b\"],\"confirmed\":[\"a\"],\"restored\":[\"a\",\"b\"],\"queued\":[\"b\",\"a\"]}"),
    498: (705, "Benefits over phase 207 messen", measures, "{\"profile\":\"qa\",\"rows\":[[\"qa\",5,2,1,7],[\"qa\",9,4,0,9],[\"prod\",10,8,2,7]]}"),
    499: (706, "Organising independent final acceptance", independent, "{\"author\":\"a\",\"reviewer\":\"a\",\"fresh\":true,\"proofs\":{\"docs\":\"url\",\"rollback\":\"url\"}}"),
    500: (707, "Evaluate Software Factory as a complete system", board, "{\"as_of\":\"2026-12-20\",\"max_age\":30,\"commit\":\"abc\",\"evidence\":{\"221\":{\"date\":\"2026-10-01\",\"commit\":\"abc\",\"phases\":[221],\"project\":\"demo\",\"proof\":\"run-1\",\"limits\":[\"device\"],\"author\":\"a\",\"reviewer\":\"b\"}}}"),
}
