from datetime import date
from scripts.extensions.troubleshooting import search
from test_phase52 import Fixture


class Guides(Fixture):
    def test_platform(self):
        day=date(2026,12,20)
        self.assertFalse(list(search("gradle","Web","3",day)))
        self.assertTrue(list(search("gradle","Android","4",day))[0][2])
        self.assertTrue(list(search("gradle","Android","3",date(2028,1,1)))[0][2])

    def test_transport(self):
        fields={"Diagnose":"MissingPluginException example","Platform":"Web","Flutter":"3.41"}
        cards=self.ops("guide_find","",fields,"p99")["cards"]
        match=next(row for row in cards if row["title"].startswith("plugin ·"))
        self.assertIn("handbook.md",match["url"])
        reply={"revision":"1","Result":"Solvent"}
        rows=self.ops("guide_result","plugin",reply,"p99")["cards"]
        self.assertTrue(any("Recall · plugin"==r["title"] for r in rows))
        self.assertNotIn("MissingPluginException example",str(rows))
        self.ops("guide_result","plugin",dict(reply,revision="old"),"p99",status=400)
