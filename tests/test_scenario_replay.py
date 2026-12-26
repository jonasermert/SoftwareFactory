import unittest
from scripts.extensions.lab.b401 import gherkin,demo


class Replay(unittest.TestCase):
    def test_scaffold(self):
        result=gherkin(dict(fixture="demo"),"save $value","done")
        self.assertIn("skip: true",result["dart"])
        self.assertIn(chr(92)+"$value",result["dart"])
        self.assertEqual(gherkin(dict(fixture=""),"save","done")["questions"],["Given"])

    def test_reset(self):
        approved={"sample":dict(approved=True,synthetic=True)}
        steps=[[k,"sample"] for k in ("open","edit","save","close")]
        result=demo(approved,steps+[["reset","sample"]]+steps)
        self.assertEqual(result["trace"][:4],result["trace"][-4:])
        approved["sample"]["synthetic"]=False
        with self.assertRaises(ValueError):
            demo(approved,steps)
