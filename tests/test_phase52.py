import unittest
import test_work_orders as orders
from scripts import ops_core as core


class Fixture(unittest.TestCase):
    setUp=orders.OrderTest.setUp
    git,commit,send,order,export,reviewer,vote,center=(getattr(orders.OrderTest,n) for n in
        ("git","commit","send","order","export","reviewer","vote","center"))
    # Reuse the board fixture, not the inherited test cases.
    def ops(self, op="", ref="", fields=None, page="queue", status=200):
        return self.send("overview",status,action="operations",project=orders.KEY,page=page,
                         op=op,ref=ref,fields=fields or {})

    def prepare(self):
        self.export()
        self.reviewer()
        self.vote(self.center()[0])
        self.vote(self.center()[0],evidence="Test document")
        a=self.ops()["cards"][1]["actions"][0]
        self.ops("enqueue",a["ref"],a["fixed"])
        return self.job()["id"]

    def job(self):
        with self.store.access.transaction() as db:
            return core.Records(db,orders.KEY).all("run")[0]
