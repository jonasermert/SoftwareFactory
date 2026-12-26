import os
import unittest
from pathlib import Path
import tempfile
from scripts.extensions.lab.browser_probe import probe


@unittest.skipUnless(os.environ.get("FACTORY_PROBE_CHROMIUM"),"optional Chromium probe")
class Browser(unittest.TestCase):
    def test_change(self):
        with tempfile.TemporaryDirectory() as d:
            build = Path(d)/"build"
            build.mkdir()
            index = build/"index.html"
            def render(color):
                index.write_text(f'<style>body{{background:{color}}}</style><button>OK</button><button>Reset</button>')
            def run(folder,baseline=None):
                return probe(build,Path(d)/folder,"button",baseline,executable=os.environ["FACTORY_PROBE_CHROMIUM"])
            render("white")
            base = Path(d)/"base"
            first = run("base")
            self.assertEqual(first["mobile"]["focus"][0]["tag"],"BUTTON")
            self.assertFalse(first["desktop"]["failed"])
            self.assertEqual(run("same",base)["mobile"]["diff"]["changed"],0)
            render("orange")
            self.assertGreater(run("changed",base)["desktop"]["diff"]["changed"],0)
            (base/"mobile.png").write_bytes(b"invalid")
            self.assertRaises(ValueError,run,"tampered",base)

class Files(unittest.TestCase):
    def test_scoped(self):
        from scripts.extensions.lab.browser_probe import asset
        with tempfile.TemporaryDirectory() as d:
            build = Path(d).resolve()/"web"
            build.mkdir()
            (build/"index.html").touch()
            (build.parent/"other").touch()
            base = "http://127.0.0.1/demo/"
            self.assertEqual(asset(build,base),build/"index.html")
            self.assertIsNone(asset(build,base+"%2e%2e/other"))
            self.assertIsNone(asset(build,"https://external.invalid/demo/"))

    def test_pixels(self):
        try:
            from PIL import Image
        except ImportError:
            self.skipTest("Pillow")
        from scripts.extensions.lab.browser_probe import compare
        with tempfile.TemporaryDirectory() as d:
            a,b,out = [Path(d)/n for n in ("a.png","b.png","diff.png")]
            image = Image.new("RGB",(20,10),"white")
            image.save(a)
            self.assertEqual(compare(a,a,out)["changed"],0)
            image.putpixel((3,4),(255,100,0))
            image.save(b)
            result = compare(a,b,out)
            self.assertEqual(result["changed"],1)
            self.assertEqual(result["bounds"],(3,4,4,5))
            self.assertEqual(result["ratio"],1/200)
            image.resize((4,4)).save(b)
            self.assertTrue(compare(a,b,out)["sizeChanged"])
