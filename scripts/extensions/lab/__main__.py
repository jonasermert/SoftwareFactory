"""python -m scripts.extensions.lab 221 [input.json]"""
import argparse
import json
from pathlib import Path
from scripts.access import Denied
from . import blocks,evaluate

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("phase",type=int)
    p.add_argument("input",type=Path,nargs="?")
    p.add_argument("--example",action="store_true",help="Show only example inputs")
    a=p.parse_args()
    tools={n:t for m in blocks().values() for n,t in m.TOOLS.items()}
    if a.phase not in tools:
        p.error("Phase not installed.")
    raw=tools[a.phase][3]
    if a.example:
        print(raw)
        return
    try:
        if a.input:
            raw=a.input.read_text(encoding="utf-8")
        print(json.dumps(dict(evaluate(a.phase,raw),example=not a.input),indent=2,ensure_ascii=False))
    except Denied as exc:
        p.error(exc.reason)

if __name__=="__main__":
    main()
