from contextlib import closing
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from scripts.extensions.lab.sync_drill import drill, open_db, apply, enqueue, endpoint, flush


class Sync(unittest.TestCase):
    def test_interruption_and_recovery(self):
        self.assertEqual(drill(),dict(first="interrupted",integrity="ok",replay="applied",
                         second="conflict",revision=1,receipts=1,pending=1))

    def test_changed_payload(self):
        with closing(open_db(":memory:")) as db:
            change = dict(id="a",base=0,token="same",body="A")
            self.assertEqual(apply(db,change)[0],200)
            self.assertEqual(apply(db,dict(change,body="B"))[1]["code"],"key_reuse")

    def test_concurrent_writes(self):
        with TemporaryDirectory() as d:
            paths = [Path(d)/name for name in ("a","b")]
            for p in paths:
                enqueue(p,p.name,0,p.name)
            with endpoint(Path(d)/"server") as url, ThreadPoolExecutor(2) as workers:
                results = list(workers.map(lambda p:flush(p,url),paths))
            self.assertCountEqual(results,["applied","conflict"])
