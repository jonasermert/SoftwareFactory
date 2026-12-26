"""Phase 102 · Dissolve blocking chains."""

from .reports import empty

TITLE = "Dissolve blocking chains"
GOAL = "For each blocked card, identify all unfinished direct and indirect predecessors."


def evaluate(d):
    graph={x["id"]:x["dependsOn"] for x in d.tasks if x["state"]!="done" and not x["archived"]}
    result=[]
    for task,direct in graph.items():
        stack=list(direct)
        found=set()
        while stack:
            key=stack.pop()
            if key in graph and key not in found:
                found.add(key)
                stack.extend(graph[key])
        if found:
            result.append(dict(task=task,waiting=sorted(found)))
    return result


def example(t):
    """Branching with common predecessor count only once."""
    d=empty(tasks=[dict(id=k,dependsOn=deps,state="todo",archived=False) for k,deps in enumerate([[],[0],[0],[1,2]])])
    t.assertEqual(evaluate(d)[-1]["waiting"],[0,1,2])
