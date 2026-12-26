"""Phase 103 · Finding a critical path in the backlog."""

from .reports import empty

TITLE = "Finding a critical path in the backlog"
GOAL = "Determine the longest chain of still open tasks without time estimation."


def evaluate(d):
    from graphlib import TopologicalSorter, CycleError
    graph={x["id"]:x["dependsOn"] for x in d.tasks if x["state"]!="done" and not x["archived"]}
    paths={}
    try:
        for task in TopologicalSorter({k:set(v)&graph.keys() for k,v in graph.items()}).static_order():
            paths[task]=max((paths[k] for k in graph[task] if k in paths),key=len,default=[])+[task]
    except CycleError:
        return ["Cycle · No robust order"]
    return [max(paths.values(),key=len)] if paths else []


def example(t):
    """Compare three dependent tasks alongside two independent ones."""
    d=empty(tasks=[dict(id=k,dependsOn=v,state="todo",archived=False) for k,v in enumerate([[],[0],[1],[],[]])])
    t.assertEqual(evaluate(d),[[0,1,2]])
