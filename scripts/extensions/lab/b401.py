"""Orders from product goals · 401–410."""
import json

TITLE = "Orders from product goals"


def brief(project, audience, change, success):
    """Linking the target group, desired change and observable success with the project."""
    fields = dict(project=project,audience=audience,change=change,success=success)
    import hashlib
    missing = [k for k,v in fields.items() if not v.strip()]
    result = dict(draft=fields, missing=missing)
    if not missing:
        result["revision"] = hashlib.sha256(json.dumps(fields, sort_keys=True).encode()).hexdigest()
    return result


def story(steps, alternatives, cancel):
    """Create steps, alternatives and demolition paths as a workable scenario design."""
    return [dict(id=i,action=s,next=i+1 if i+1<len(steps) else None,alternative=alternatives.get(str(i)),cancel=cancel) for i,s in enumerate(steps)]


def gherkin(given, when, then):
    """Prepare test scaffolds based on structured prerequisites, actions and expectations."""
    if isinstance(given,dict):
        scenario=gherkin(given["fixture"],when,then)
        if isinstance(scenario,dict):
            return scenario
        def literal(text):
            return json.dumps(text,ensure_ascii=True).replace("$",chr(92)+"$")
        dart=("import 'package:flutter_test/flutter_test.dart';"+chr(10)*2+
              "void main() {"+chr(10)+
              "  testWidgets("+literal(scenario)+", (tester) async {"+chr(10)+
              "    // TODO Pump the approved fixture before running this step."+chr(10)+
              "    await tester.tap(find.text("+literal(when)+"));"+chr(10)+
              "    await tester.pumpAndSettle();"+chr(10)+
              "    expect(find.text("+literal(then)+"), findsOneWidget);"+chr(10)+
              "  }, skip: true);"+chr(10)+"}")
        return dict(scenario=scenario,dart=dart,ready=False,questions=["Fixture einbinden"])
    gaps = [k for k,v in (("Given",given),("When",when),("Then",then)) if not v.strip()]
    if gaps:
        return dict(questions=gaps, ready=False)
    return '\n'.join(k+' '+' '.join(v.splitlines()) for k,v in [('Given',given),('When',when),('Then',then)])


def goals(journeys):
    """Record performance, offline and accessibility goals per user journey."""
    result = {}
    for name, row in journeys.items():
        missing = {"load_ms","offline","accessibility"} - set(row)
        for key, value in row.items():
            if isinstance(value, dict):
                for field in ("unit", "method"):
                    if not value.get(field, "").strip():
                        missing.add(key+"."+field)
            elif value is None or value == "":
                missing.add(key)
        result[name] = sorted(missing)
    return result


def blocked(decisions):
    """Link open decisions to the affected work packages."""
    out = {}
    for key,resolved,tasks in decisions:
        if resolved is not True:
            for t in tasks:
                out.setdefault(t,[]).append(key)
    return out


def options(platforms, solutions):
    """Compare effort, fallback option and affected platforms for several solutions."""
    rows = []
    for option in sorted(solutions, key=lambda s:s[1]):
        name, hours, rollback, supported = option[:4]
        if hours < 0:
            raise ValueError("negative hours")
        row = dict(name=name, hours=hours, rollback=rollback, missing=sorted(set(platforms)-set(supported)))
        if len(option) == 5:
            row["risk"] = option[4]
        rows.append(row)
    return rows


def slices(sections):
    """Define a self-proposed result with test assignment per section."""
    return [dict(section=s,demo=d,tests=t,incomplete=not d.strip() or not any(name.strip() for name in t)) for s,d,t in sections]


def impact(old, new, proofs):
    """Compare new requirements against the active order and name affected evidence."""
    return {k:proofs.get(k,[]) for k in sorted(set(old)|set(new)) if old.get(k)!=new.get(k) or (k in old)!=(k in new)}


def demo(approved, steps):
    """From shared sample data, create a local demonstration sequence without real accounts."""
    if isinstance(approved,dict):
        states={}
        trace=[]
        for action,key in steps:
            row=approved.get(key)
            if not row or row.get("approved") is not True or row.get("synthetic") is not True:
                raise ValueError("unapproved fixture")
            state=states.get(key,"closed")
            if action=="reset":
                state="closed"
            else:
                transitions={("closed","open"):"visible",("visible","edit"):"editing",
                             ("editing","save"):"saved",("saved","close"):"closed",
                             ("visible","close"):"closed"}
                if (state,action) not in transitions:
                    raise ValueError("sequence")
                state=transitions[state,action]
            states[key]=state
            trace.append(dict(fixture=key,action=action,state=state))
        return dict(trace=trace,states=states)
    return [[action,fixture] for action,fixture in steps if fixture in approved and action in ('open','edit','save','reset','close')]


def acceptance(criteria, results, limits):
    """Assign results and open restrictions to the original success criteria."""
    rows = []
    for key in criteria:
        value = results.get(key)
        row = dict(criterion=key,result=value,limit=limits.get(key))
        if isinstance(value, dict):
            row["open"] = (value.get("technical") is not True or value.get("product") is not True
                           or bool(row["limit"]))
        rows.append(row)
    return rows


TOOLS = {
    401: (540, "Capture product goals as a versioned short description", brief, "{\"project\":\"app\",\"audience\":\"team\",\"change\":\"login\",\"success\":\"\"}"),
    402: (538, "Derive user journeys from a destination", story, "{\"steps\":[\"open\",\"submit\"],\"alternatives\":{\"1\":\"retry\"},\"cancel\":\"back\"}"),
    403: (543, "Translating acceptance examples into tests", gherkin, "{\"given\":\"offline\",\"when\":\"save\",\"then\":\"queued\"}"),
    404: (547, "Complement non-functional requirements", goals, "{\"journeys\":{\"login\":{\"load_ms\":500,\"offline\":false}}}"),
    405: (546, "Recognizing Dependent Product Decisions", blocked, "{\"decisions\":[[\"db\",false,[\"save\",\"load\"]],[\"ui\",true,[\"save\"]]]}"),
    406: (551, "Compare implementation variants", options, "{\"platforms\":[\"web\",\"windows\"],\"solutions\":[[\"a\",3,\"revert\",[\"web\"]],[\"b\",2,\"flag\",[\"windows\",\"web\"]]]}"),
    407: (552, "Divide orders into verifiable delivery sections", slices, "{\"sections\":[[\"login\",\"show profile\",[\"auth\"]],[\"logout\",\"\",[]]]}"),
    408: (553, "Address changes to current requirements", impact, "{\"old\":{\"save\":\"online\"},\"new\":{\"save\":\"offline\"},\"proofs\":{\"save\":[\"test1\"]}}"),
    409: (556, "Creating a customer-enabled demo from scenarios", demo, "{\"approved\":[\"note\"],\"steps\":[[\"open\",\"note\"],[\"login\",\"real\"]]}"),
    410: (558, "Evaluate achievement of goals against the order", acceptance, "{\"criteria\":[\"fast\",\"offline\"],\"results\":{\"fast\":true},\"limits\":{\"offline\":\"no sync\"}}"),
}
