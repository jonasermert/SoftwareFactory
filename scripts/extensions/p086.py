"""Phase 86 · Determine responsible persons and representatives per project."""
from scripts.access import audit
from .common import members,choice,require,card,now,digest

TITLE = "Responsibilities"


def active(row,people,stamp):
    if row["owner"] not in people:
        return None
    if row["until"]>stamp and row["backup"]:
        return row["backup"] if row["backup"] in people else None
    return row["owner"]


def panel(c):
    users=members(c)
    if c.admin:
        yield card("Project responsibility",actions=[choice("Assignments","set",Area="lib/",Account=sorted(users),
              Delegate=["–",*sorted(users)],Workflow="Unix seconds or 0")])
    if c.op=="set":
        c.access(admin=True)
        owner=c.fields["Account"]
        backup=c.fields["Delegate"]
        until=int(c.fields["Workflow"])
        path=c.fields["Area"].strip()
        require(owner in users and 0<len(path)<160 and ".." not in path and not path.startswith("/"))
        require(backup=="–" or backup in users and owner!=backup and now()<until<=now()+86400*365)
        c.save("ownership",path,dict(area=path,owner=owner,backup=None if backup=="–" else backup,until=until))
    current=c.all("ownership")
    if not current:
        yield card("No jurisdiction")
    for row in current:
        person=active(row,users,now())
        old=c.get("contact",row["area"],{})
        if old.get("person","")!=person:
            c.save("contact",row["area"],dict(person=person))
            audit(c.db,c.user["name"],"ownership.changed",c.key+"/"+row["area"])
        yield card(row["area"],person or "Jurisdiction unclear · Checking account or access",
            "Own jurisdiction" if person==c.user["name"] else None,
            f"Representation until {row['until']}" if row["backup"] else None)


def example(t):
    item=dict(owner="a",backup="b",until=100)
    t.assertEqual(active(item,{"a","b"},50),"b")
    t.assertEqual(active(item,{"a","b"},101),"a")
    t.assertIsNone(active(item,{"b"},101))
