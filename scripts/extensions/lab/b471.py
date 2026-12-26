"""Team and project portfolio · 471–480."""
from graphlib import TopologicalSorter

TITLE = "Team and project portfolio"


def portfolio(products, types):
    """Assign apps, shared packages and backend components to a product view."""
    index = {}
    for p,items in products.items():
        for k in dict.fromkeys(items):
            index.setdefault(k,dict(kind=types.get(k),products=[]))['products'].append(p)
    return index


def owners(roles):
    """Technical responsibility and representation for Android, Apple, Web and Desktop."""
    if "as_of" in roles:
        from datetime import date
        day = date.fromisoformat(roles["as_of"])
        roles = {platform:[r["name"] for r in entries if r.get("enabled") is True
                           and (not r.get("until") or date.fromisoformat(r["until"]) >= day)]
                 for platform, entries in roles["members"].items()}
    return [p for p in ('android','apple','web','desktop') if len(set(filter(None,roles.get(p,[]))))<2]


def capacity(windows, load):
    """Compare manually maintained time windows and known task load."""
    out = {}
    for k,spans in windows.items():
        if isinstance(spans,dict):
            periods = spans["available"]
            for left, right in spans["absent"]:
                if left > right:
                    raise ValueError("invalid absence")
                periods = [(x,y) for a,b in periods for x,y in
                           ((a,min(b,left)),(max(a,right),b)) if y>x]
            spans = periods
        total,end = 0,0
        for start,stop in sorted(spans):
            total += max(0,stop-max(start,end))
            end = max(end,stop)
        out[k] = total-load.get(k,0)
    return out


def milestones(criteria, dates, dependencies):
    """Connecting common acceptance criteria and individual delivery dates with dependencies."""
    return {k:dict(due=v,criteria=criteria,late=[p for p in dependencies.get(k,[]) if p not in dates or dates[p]>v]) for k,v in dates.items()}


def critical(tasks, deadline):
    """Calculate predecessors, duration assumptions and buffers for a planned delivery."""
    graph = {k:deps for k,(hours,deps) in tasks.items()}
    end,previous = {},{}
    for k in TopologicalSorter(graph).static_order():
        parent = max(graph[k],key=end.get,default=None)
        previous[k] = parent
        end[k] = end.get(parent,0)+tasks[k][0]
    node = max(end,key=end.get)
    finish = end[node]
    path = []
    while node is not None:
        path.append(node)
        node = previous[node]
    return dict(path=path[::-1],finish=finish,buffer=deadline-finish)


def scenario(jobs, runners, deadline):
    """Additional test computer, changed scope and simulating later target dates."""
    if type(runners)!=int or not 1<=runners<=512:
        raise ValueError('runner count')
    loads = [0]*runners
    for duration in sorted(jobs,reverse=True):
        loads[loads.index(min(loads))] += duration
    return dict(loads=loads,buffer=deadline-max(loads))


def allocation(minutes, weights):
    """Assign shared build times using documented keys."""
    if isinstance(minutes,dict):
        distribution = allocation(minutes["total"],weights)
        rates = minutes["rates"]
        return {key:dict(minutes=v, cost=None if rates.get(key) is None else v*rates[key])
                for key,v in distribution.items()}
    if not weights or sum(weights.values())<=0 or minutes<0 or any(v<0 for v in weights.values()):
        raise ValueError('weight')
    total = sum(weights.values())
    return {p:minutes*v/total for p,v in weights.items()}


def handoff(person, items):
    """Compile open reviews, accesses and affected projects as a handover list."""
    if isinstance(person,dict):
        if person.get("enabled") is not True:
            return []
        person = person["name"]
    return [dict(kind=k,project=p) for user,k,p in items if user==person]


def visible(projects, allowed):
    """Restrict project key figures and drilldowns to the actually visible projects."""
    rows = {k:v for k,v in projects.items() if k in allowed}
    return dict(projects=rows,runs=sum(v['runs'] for v in rows.values()))


def summary(rows):
    """Summarize goals, verified results, risks and next decisions without internal protocols."""
    if any("metrics" in row for row in rows):
        result = []
        for row in rows:
            public = {k:v for k,v in row.items() if k in ("goal","result","risk","decision") and isinstance(v,str)}
            public["metrics"] = [dict(value=item["value"], proof=item["proof"]) for item in row.get("metrics",[])
                                 if item.get("approved") is True and item.get("proof")]
            result.append(public)
        return result
    return [{k:v for k,v in row.items() if k in ('goal','result','risk','decision') and isinstance(v,str)} for row in rows]


TOOLS = {
    471: (678, "Grouping projects into products", portfolio, "{\"products\":{\"app\":[\"ui\",\"api\"],\"web\":[\"ui\"]},\"types\":{\"ui\":\"package\",\"api\":\"backend\"}}"),
    472: (679, "Performing responsibility per platform", owners, "{\"roles\":{\"android\":[\"a\",\"b\"],\"apple\":[\"a\",\"a\"]}}"),
    473: (680, "Planning capacities from promised availability", capacity, "{\"windows\":{\"a\":[[0,4],[2,5]]},\"load\":{\"a\":6}}"),
    474: (682, "Planning cross-platform milestones", milestones, "{\"criteria\":[\"login\"],\"dates\":{\"a\":10,\"b\":8},\"dependencies\":{\"b\":[\"a\"]}}"),
    475: (681, "Showing a critical path for releases", critical, "{\"tasks\":{\"a\":[3,[]],\"b\":[2,[\"a\"]],\"c\":[1,[]]},\"deadline\":7}"),
    476: (683, "Compare planning options", scenario, "{\"jobs\":[2,4,3],\"runners\":2,\"deadline\":6}"),
    477: (684, "Distributing project costs in a comprehensible way", allocation, "{\"minutes\":120,\"weights\":{\"app\":1,\"api\":3}}"),
    478: (685, "Support team transfer in case of change of responsibility", handoff, "{\"person\":\"a\",\"items\":[[\"a\",\"review\",\"app\"],[\"b\",\"access\",\"api\"]]}"),
    479: (686, "Filtering Portfolio View by Role", visible, "{\"projects\":{\"a\":{\"runs\":2},\"b\":{\"runs\":9}},\"allowed\":[\"a\"]}"),
    480: (687, "Creating product report for stakeholders", summary, "{\"rows\":[{\"goal\":\"fast\",\"risk\":\"network\",\"log\":\"private\"}]}"),
}
