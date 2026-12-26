"""Data management and migration · 271–280."""
import sqlite3
from contextlib import closing
from random import Random

def migrate(db,v,stop=False):
    if v not in (1, 2, 3) or db.execute("SELECT n FROM version").fetchall() != [(v,)]:
        raise ValueError("unexpected source version")
    for n in range(v,3):
        with db:
            db.execute('BEGIN IMMEDIATE')
            if n==1:
                db.execute("ALTER TABLE notes ADD COLUMN synced INTEGER DEFAULT 0")
            if n==2:
                db.execute("CREATE INDEX notes_title ON notes(title)")
            db.execute("UPDATE version SET n=?",(n+1,))
            if stop:
                raise InterruptedError()
    return [r[0] for r in db.execute("SELECT sql FROM sqlite_master ORDER BY name")]

def fixture(db,count):
    if not 0<=count<=500:
        raise ValueError()
    db.executescript("CREATE TABLE version(n INTEGER); INSERT INTO version VALUES(1); CREATE TABLE notes(id INTEGER PRIMARY KEY,title TEXT);")
    with db:
        db.executemany("INSERT INTO notes(title) VALUES(?)",[(str(i),) for i in range(count)])

TITLE = "Data management and migration"


def stores(adapters):
    """Capture database and settings adapters used and schema sources in the project."""
    return {k:dict(type=t,persistent=t!="memory",location=p) for k,t,p in adapters}


def schema(before, after):
    """Export tables, indices and constraints without payload data for supported SQLite and drift projects."""
    if isinstance(before,dict) and isinstance(after,dict):
        from scripts.schema_snapshot import compare
        return compare(before,after)
    return dict(added=sorted(set(after)-set(before)),removed=sorted(set(before)-set(after)))


def chain(versions, steps):
    """Presenting initial and target versions as directed transitions."""
    return [[a,b,steps.count([a,b])] for a,b in zip(versions,versions[1:]) if steps.count([a,b])!=1]


def fixtures(seed, parents, children):
    """Create small relational sample data from shared schemas with reproducible seed."""
    if not 1<=parents<=500 or not 1<=children<=500:
        raise ValueError()
    if isinstance(seed,dict):
        if seed["schema"]!="notes-v1" or type(seed["value"]) is not int:
            raise ValueError("fixture")
        rng=Random(seed["value"])
        with closing(sqlite3.connect(":memory:")) as db:
            db.executescript("PRAGMA foreign_keys=ON; CREATE TABLE owners(id INTEGER PRIMARY KEY);"
                             "CREATE TABLE notes(id INTEGER PRIMARY KEY,owner INTEGER REFERENCES owners(id),"
                             "title TEXT CHECK(length(title)<=64));")
            db.executemany("INSERT INTO owners VALUES(?)",[(i,) for i in range(parents)])
            rows=[(i,rng.randrange(parents),("", "x"*64, None, "Exercise")[i%4]) for i in range(children)]
            db.executemany("INSERT INTO notes VALUES(?,?,?)",rows)
            return dict(ids=list(range(parents)), rows=rows, foreignKeyErrors=db.execute("PRAGMA foreign_key_check").fetchall())
    rng=Random(seed)
    return dict(ids=list(range(parents)),rows=[[i,rng.randrange(parents)] for i in range(children)])


def upgrade(count):
    """Update isolated copies of fixtures along intended migrations."""
    with closing(sqlite3.connect(":memory:")) as first,closing(sqlite3.connect(":memory:")) as second:
        fixture(first,count)
        first.backup(second)
        with second:
            second.execute("ALTER TABLE notes ADD COLUMN synced INTEGER DEFAULT 0")
            second.execute("CREATE INDEX notes_title ON notes(title)")
            second.execute("UPDATE version SET n=3")
        same = migrate(first, 1) == migrate(second, 3)
        rows = "SELECT id, title, synced FROM notes ORDER BY id"
        expected = first.execute(rows).fetchall()
        return dict(same=same and expected == second.execute(rows).fetchall(), rows=len(expected))


def interrupt(count):
    """Testing Defined Interruptions at Transaction Limits with Restart."""
    with closing(sqlite3.connect(":memory:")) as db:
        fixture(db,count)
        try:
            migrate(db,1,True)
        except InterruptedError:
            version=db.execute("SELECT n FROM version").fetchone()[0]
        migrate(db,version)
        return [version,db.execute("SELECT COUNT(DISTINCT id) FROM notes").fetchone()[0],db.execute("PRAGMA integrity_check").fetchone()[0]]


def loss(before, after, approved):
    """List removed columns, shortened values and changed nullability with affected test cases."""
    return [k for k,v in before.items() if k not in approved and (k not in after or (v is not None and (after[k] is None or len(str(after[k]))<len(str(v)))))]


def verify_backup(db, expected):
    if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
        raise ValueError("invalid backup")
    if db.execute("SELECT n FROM version").fetchall() != [(1,)]:
        raise ValueError("incompatible version")
    if [row[1] for row in db.execute("PRAGMA table_info(notes)")] != ["id", "title"]:
        raise ValueError("incompatible columns")
    if db.execute("SELECT id, title FROM notes ORDER BY id").fetchall() != expected:
        raise ValueError("different data")


def rollback(count):
    """Open previous app version with an isolated compatible backup."""
    with closing(sqlite3.connect(":memory:")) as source,closing(sqlite3.connect(":memory:")) as backup:
        fixture(source,count)
        expected = source.execute("SELECT id, title FROM notes ORDER BY id").fetchall()
        source.backup(backup)
        verify_backup(backup, expected)
        migrate(source,1)
        verify_backup(backup, expected)
        return [db.execute("SELECT n FROM version").fetchone()[0] for db in (source,backup)]


def settings(old, renames, defaults):
    """Test renamed keys and type change with a controlled migration adapter."""
    data=defaults.copy()
    for k,v in old.items():
        key=renames.get(k,k)
        if key in data and type(v)==type(data[key]):
            data[key]=v
    return data


def proof(schema, fixture, platforms, checks):
    """Export source version, fixture hash, runtime, data checks and fallback sample per platform."""
    if isinstance(schema,dict):
        from scripts.schema_snapshot import evidence
        return evidence(schema,fixture,platforms,checks)
    return [p for p in platforms if not any(
        platform == p and version == schema and sample == fixture and passed is True
        for platform, version, sample, passed in checks)]


TOOLS = {
    271: (475, "Inventory local storage locations", stores, "{\"adapters\":[[\"cart\",\"sqlite\",\"cart.db\"],[\"prefs\",\"memory\",\"\"]]}"),
    272: (476, "Versioning database schemas", schema, "{\"before\":[\"table notes\"],\"after\":[\"table notes\",\"index title\"]}"),
    273: (477, "Checking migration chains for gaps", chain, "{\"versions\":[1,2,3],\"steps\":[[1,2],[1,2]]}"),
    274: (478, "Creating Synthetic Database Fixtures", fixtures, "{\"seed\":2,\"parents\":2,\"children\":5}"),
    275: (479, "Upgrade from multiple old versions", upgrade, "{\"count\":3}"),
    276: (480, "Simulate abort in the middle of a migration", interrupt, "{\"count\":4}"),
    277: (481, "Make Lossful Changes Visible", loss, "{\"before\":{\"name\":\"Hello\",\"old\":\"1\"},\"after\":{\"name\":\"Hel\"},\"approved\":[\"old\"]}"),
    278: (482, "Relapse by database upgrade sample", rollback, "{\"count\":2}"),
    279: (483, "Migrating setting data", settings, "{\"old\":{\"night\":\"bad\"},\"renames\":{\"night\":\"dark\"},\"defaults\":{\"dark\":false}}"),
    280: (484, "Bundle data migration as release proof", proof, "{\"schema\":\"b\",\"fixture\":\"x\",\"platforms\":[\"ios\"],\"checks\":[[\"ios\",\"a\",\"x\",true]]}"),
}
