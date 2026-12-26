import json
from scripts.ops_core import Records, card, button, require
from scripts.stability import name, sha, series
from scripts.work_orders import checkout


def measurement(item):
    coverage=item.get("coverage")
    require(coverage is None or type(coverage) in (float,int) and 0<=coverage<=100)
    issues=item.get("findings")
    require(issues is None or isinstance(issues,list))
    return dict(commit=sha(item["commit"]),environment=name(item["environment"]),coverage=coverage,
                findings=None if issues is None else sorted(set(name(i) for i in issues)),
                run=name(item["run"]))


def compare(base,head,current,tests):
    lines=["Rules · No new findings, no declining coverage, unstable tests check.",
           f"Basis {base['commit']} · {base['run']}",f"Head {head['commit']} · {head['run']}"]
    if current!=head["commit"]:
        return lines+["Open · Head changed or unknown"]
    if base["environment"]!=head["environment"]:
        return lines+["Open · Environments not comparable"]
    if None in (base["findings"],head["findings"]):
        lines.append("Open · Lack of findings")
    else:
        a,b=set(base["findings"]),set(head["findings"])
        for label,values in [("New",b-a),("Fixed",a-b),("Unchanged",a&b)]:
            lines.append(label+" · "+(", ".join(sorted(values)) or "–"))
    if None in (base["coverage"],head["coverage"]):
        lines.append("Open · Coverage missing")
    else:
        lines.append(f"Coverage · {head['coverage']-base['coverage']:+.2f} percentage points")
    lines.extend("Unstable · "+i["test"] for i in series(tests).values()
                 if i["commit"]==current and i["unstable"])
    return lines


def reports(records,repo,current):
    for pair in records.all("pr"):
        remote=records.get("prRemote",str(pair["number"]))
        valid=remote is None or all(remote.get(k)==pair[k]["commit"] for k in ("head","base"))
        lines=compare(pair["base"],pair["head"],current if valid else None,records.all("test"))
        lines.append("Only local comparison" if remote is None else
                     ("Last GitHub Matches" if valid else "GitHub stand deviated or unconfirmed"))
        url=f"https://github.com/{repo}/pull/{pair['number']}"
        for side in ("base","head"):
            item=pair[side]
            lines.append(f"[{side} · {item['run']}](https://github.com/{repo}/commit/{item['commit']})")
        yield card(f"PR #{pair['number']}",*lines,url=url,format="md",
                   export="# "+url+"\n\n"+"\n\n".join(lines)+"\n",head=pair["head"]["commit"])


def panel(c):
    if c.op=="read":
        c.access(admin=True)
        require(c.get("pr",c.ref) and c.incoming)
        c.save("prRemote",c.ref,c.incoming)
    elif c.op:
        c.access()
        require(c.op=="compare")
        data=json.loads(c.fields["Measurements JSON"])
        number=data["number"]
        require(type(number) is int and 0<number<10**10)
        pair=dict(number=number,base=measurement(data["base"]),head=measurement(data["head"]))
        c.save("pr",str(number),pair)
    if c.operator:
        yield card("Measurements for a Pull Request","Current head is the commit of the associated checkout.",
                   actions=[button("Comparisons","compare",fields={"Measurements JSON":"number, base, head"})])
    profile=c.store.projects[c.key]
    for row in reports(c,profile["repository"],checkout(c.store.overview,c.key,profile)):
        if c.admin:
            row["actions"]=[button("Compare Base and Head with GitHub","read",row["url"].split("/")[-1])]
        yield row
