"""Phase 196 · Repetition chain circles."""

from .reports import empty

TITLE = "Repetition chain circles"
GOAL = "Localize cyclic references for follow-up orders without endless loop."


def evaluate(d):
    parents={v["id"]:v.get("parent") for v in d.runs}
    done=set()
    out=[]
    for start in parents:
        chain={}
        current=start
        while current in parents and current not in done:
            if current in chain:
                out.append(sorted(list(chain)[chain[current]:]))
                break
            chain[current]=len(chain)
            current=parents[current]
        done.update(chain)
    return out


def example(t):
    """Two-wheel circuit with additional uninvolved run."""
    j=dict(id="a",task=7,version=1,sha="old",head="abc",state="passed",checks=["tree"],results={},parent="")
    d=empty(runs=[dict(j,parent="b"),dict(j,id="b",parent="a"),dict(j,id="c")])
    t.assertEqual(evaluate(d),[["a","b"]])
