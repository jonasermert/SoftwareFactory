"""Phase 79 · Systematic testing of accessibility and responsive layouts."""
from itertools import product
from scripts.stability import create,name
from .common import require,choice,report,card,checkout,json_field,digest

TITLE = "Layout and access"
CASES=list(product((320,1200),(1,2),("light","dark"),("portrait","landscape")))


def scan(nodes):
    issues=[]
    last=-1
    for v in nodes:
        key=name(v["location"])
        if v["overflow"]:
            issues.append(key+" · Overflow")
        if v["interactive"]:
            if not v["label"].strip():
                issues.append(key+" · Label missing")
            if min(v["width"],v["height"])<48:
                issues.append(key+" · Operating surface under 48 dp")
            if v["focus"]<=last:
                issues.append(key+" · Checking focus order")
            last=v["focus"]
    return issues


def panel(c):
    _,head=checkout(c)
    if not head:
        yield card("No confirmed commit")
        return
    opts=[" · ".join(map(str,v)) for v in CASES]
    if c.operator:
        yield card("Layout profiles", "Width · Text factor · Colour scheme · Alignment",
            actions=[choice("Testing for measurement","scan",Profile=opts,**{"Enter JSON":'{"nodes":[{"location":"Login","interactive":true,"width":44,"height":48,"label":"","focus":1,"overflow":true}]}'}),
                     choice("Documentation of keyboard","keyboard",Profile=opts,Result="Tab Order and Focus"),
                     choice("Documentation of screen readers","manual",Profile=opts,Result="Manual observation")])
    if c.op in ("scan","manual","keyboard"):
        label=c.fields["Profile"]
        require(label in opts)
        if c.op=="scan":
            nodes=json_field(c)["nodes"]
            require(isinstance(nodes,list) and nodes)
            c.save("layout",head+label,scan(nodes))
        else:
            require(c.fields["Result"].strip())
            c.save("keyboard" if c.op=="keyboard" else "reader",head+label,c.fields["Result"][:500])
    for label in opts:
        findings=c.get("layout",head+label)
        keyboard=c.get("keyboard",head+label,"Open")
        manual=c.get("reader",head+label,"Open")
        actions=[]
        for issue in findings or []:
            key=digest([label,head,issue])
            if c.ref==key and c.op=="add":
                create(c,key,issue,label+" · "+head)
            if c.operator and not c.get("linked",key):
                actions.append(choice("Creating a task · "+issue,"add",key))
        yield report(label,dict(commit=head,profile=label,findings=findings,screenreader=manual,keyboard=keyboard),
                     "Automatic · "+("Open" if findings is None else str(len(findings))),*(findings or []),
                     "Keyboard · "+keyboard,"Screen readers · "+manual,actions=actions)


def example(t):
    x=dict(location="OK",interactive=True,width=30,height=50,overflow=True,label="",focus=1)
    t.assertEqual(len(scan([x])),3)
    t.assertEqual(scan([dict(x,width=50,label="OK",overflow=False)]),[])
    t.assertIn("OK · Checking focus order",scan([x,x]))
    t.assertEqual(len(CASES),16)
