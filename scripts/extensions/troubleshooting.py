"""Curated troubleshooting steps, shared by the desktop and web transports."""
from .common import card, choice, now, require, version
from datetime import date

GUIDES = {
    "dependency": dict(keys=["version solving failed","pub failed","pubspec.yaml"], platforms=["all"],
        sdk="3", revision=1, checked="2026-12-20", manual="Initial installation",
        steps=["SDK requirements in pubspec.yaml Compare .fvmrc and.",
               "Check the active version and package cache in the setup check.",
               "Repeat the resolution in the affected package and document the first deviation."]),
    "plugin": dict(keys=["missingpluginexception","platform_channel.dart"],platforms=["all"],
        sdk="3", revision=1, checked="2026-12-20", manual="Blocked order",
        steps=["Compare target platform and supported implementations of the plugin.",
               "Completely quit the app and rebuild it after the plugin change.",
               "Re-check the original call with the same test case."]),
    "gradle": dict(keys=["gradle","unsupported class file","kotlin"],platforms=["Android"],
        sdk="3", revision=1, checked="2026-12-20", manual="Testing machines",
        steps=["Compare Java version of the build host with the selected gradle wrapper.",
               "Finding the First Failed Task in Local Build Output.",
               "With an unchanged variant, re-check the build."]),
}


def search(query, platform, sdk, day):
    query=query.strip().casefold()
    require(2 <= len(query) <= 500)
    for key, row in GUIDES.items():
        if "all" not in row["platforms"] and platform not in row["platforms"]:
            continue
        if not any(term in query or query in term for term in row["keys"]):
            continue
        age = (day-date.fromisoformat(row["checked"])).days
        yield key, row, not 0 <= age <= 180 or sdk.split(".")[0] != row["sdk"]


def templates(rows):
    from collections import Counter
    counts=Counter(r["key"] for r in rows if r.get("key") in GUIDES and
                   r.get("revision")==GUIDES[r["key"]]["revision"] and
                   r.get("result") in ("Continue to be open","cancelled"))
    for key,count in sorted(counts.items()):
        if count>=2:
            yield key,dict(topic=key,revision=GUIDES[key]["revision"],reports=count,
                questions=["Which Flutter version and platform are affected?",
                           "At which step does the error occur again?",
                           "What was the expected result?"],
                checks=GUIDES[key]["steps"])


def help_cards(c):
    from .p099 import guide
    actions = [choice("Look up errors","guide_find", **{
        "Diagnose":"Diagnostic code or cleaned stack line",
        "Platform":["Android","iOS","Web","Windows","macOS","Linux"], "Flutter":"3.x"})]
    yield card("Flutter error aid", "Use only adjusted reporting.",actions=actions if c.operator else [])
    if c.op=="guide_find":
        found=list(search(c.fields["Diagnose"],c.fields["Platform"],c.fields["Flutter"],date.today()))
        if not found:
            yield card("No suitable guidance","Check diagnostic code and platform.")
        for key,row,stale in found:
            yield card(key+" · Version "+str(row["revision"]),
                       "Check SDK or timeliness" if stale else "Steps to contain",
                       *[f"{i}. {item}" for i,item in enumerate(row["steps"],1)],
                       url=guide(row["manual"])["url"],
                       actions=[choice("Recall","guide_result",key,{"revision":str(row["revision"])},
                                       Result=["Solvent","cancelled","Continue to be open"])])
    if c.op=="guide_result":
        row=GUIDES.get(c.ref)
        require(row and c.fields["revision"]==str(row["revision"]))
        result=c.fields["Result"]
        require(result in ("Solvent","cancelled","Continue to be open"))
        version(c,"guide_result",dict(key=c.ref,revision=row["revision"],result=result,time=now()))
    if c.operator:
        from .common import report
        for key,template in templates(c.all("guide_result")):
            yield report("Template for queries · "+key,template,
                         "Carry over only adjusted information.",*template["questions"])
    for item in c.all("guide_result")[:5]:
        yield card("Recall · "+item["key"],item["result"],"Version "+str(item["revision"]))
