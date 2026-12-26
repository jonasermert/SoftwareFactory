import json
from test_phase52 import Fixture


class Scan(Fixture):
    def write(self, name, content):
        path = self.repo / "app" / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")

    def get(self):
        rows = self.ops("scan","",{"Package":"app/pubspec.yaml"},"flutter_scan")["cards"]
        return json.loads(rows[-1]["export"])

    def test_committed_sources(self):
        self.write("pubspec.yaml","name: demo")
        self.write("pubspec.lock", "packages:\n  http:\n    version: '1.0.0'")
        self.write("lib/a.dart","import 'b.dart';")
        self.write("lib/b.dart","import 'a.dart';")
        self.write("test/a_test.dart","import 'package:demo/a.dart';")
        self.write("test/b_test.dart","void main() {}")
        self.write("lib/app_en.arb",'{"save":"Save"}')
        self.write("lib/app_de.arb",'{}')
        self.write("android/app/src/main/AndroidManifest.xml","<manifest/>")
        self.git("add",".")
        self.commit()
        self.write("lib/b.dart","import 'a.dart';\nfinal t=Text('secret');")
        self.git("add",".")
        self.commit()
        self.write("lib/b.dart","uncommitted")
        result = self.get()
        self.assertEqual(result["locked"][0]["version"],"1.0.0")
        self.assertEqual(result["suggested"],["test/a_test.dart"])
        self.assertEqual(len(result["cycles"]),1)
        self.assertEqual(result["translations"]["lib/app_de.arb"]["missing"],["save"])
        self.assertEqual(result["literals"],[["lib/b.dart",2]])
        self.assertNotIn("secret",json.dumps(result))

    def test_unknown_package(self):
        self.ops("scan","",{"Package":"../pubspec.yaml"},"flutter_scan",400)
