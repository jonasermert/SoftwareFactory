"""Phase 148 · Decisions taken after the change of commit."""

from .reports import empty

TITLE = "Decisions taken after the change of commit"
GOAL = "List approved older stands with different current Git-SHA."


def evaluate(d):
    latest={x["taskId"]:x for x in d.orders}
    return [dict(task=v["task"],reviewed=v["head"],current=latest[v["task"]]["commit"])
            for v in d.votes if v["verdict"]=="approve" and v["task"] in latest and latest[v["task"]]["commit"]!=v["head"]]


def example(t):
    """Only omit text change for the same SHA."""
    x=dict(taskId=1,version=2,sha256="new",issue="123",commit="sha",taskRevision=2)
    v=dict(task=1,version=2,stage="spec",sha="new",verdict="approve")
    d=empty(orders=[x],votes=[dict(v,head="sha")])
    t.assertEqual(evaluate(d),[])
    d.votes[0]["head"]="old"
    t.assertEqual(len(evaluate(d)),1)
