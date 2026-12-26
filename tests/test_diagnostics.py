from pathlib import Path
import tempfile
import unittest

from scripts.desktop_checkouts import editor_args
from scripts.diagnostics import arguments, diagnosis, parse, source
from scripts.github_api import Problem


class Diagnostics(unittest.TestCase):
    def setUp(self):
        self.row = dict(status="failed", mode="test", directory=r"C:\My App", id="2",
                        branch="main", commit="a"*40, changes=0, seconds=4)

    def test_multiple_failures_and_exact_name(self):
        logs = r"""00:01 +0 -1: C:\My App\test\a_test.dart: cost (+) $5 [E]
  Expected: 42
  package:demo/src/item.dart 23:4  price
  test\a_test.dart 3:8 main
00:02 +0 -2: C:\My App\test\b_test.dart: load [E]
  TimeoutException
  file:///C:/My%20App/test/b_test.dart:9:4"""
        a, b = parse(self.row, logs, 'demo')
        self.assertEqual(a['locations'][0], dict(file='lib/src/item.dart', line=23, column=4))
        self.assertEqual(arguments(a['target']), [r'--name=^cost \(\+\) \$5$', 'test/a_test.dart'])
        self.assertEqual(b['category'], 'Time-out')
        self.assertEqual(b['locations'][0]['line'], 9)
        self.assertEqual(editor_args('Cursor.exe', '.', ('a.dart', 1, 2)), ['--goto','a.dart:1:2'])
        self.assertEqual(editor_args('idea64.exe', '.', ('a.dart', 1, 2)), ['--line','1','--column','2','a.dart'])

    def test_analysis_and_unknown(self):
        item, = parse(dict(self.row,mode="analyze"),"error • missing • lib/main.dart:17:8 • uri_does_not_exist","demo")
        self.assertEqual(item['category'], 'Dependency')
        self.assertEqual(item['locations'][0]['column'], 8)
        self.assertNotIn('target', item)
        self.assertEqual(parse(self.row,"unknown","demo")[0]["category"],"Cause open")

    def test_containment(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root/'lib').mkdir()
            (root/'other.dart').touch()
            for path in ('lib/../other.dart', 'lib/no.dart', '/other.dart', 'test/../other.dart'):
                with self.assertRaises(Problem):
                    source(root,path)
            try:
                (root/'lib/link.dart').symlink_to(root/'other.dart')
            except OSError:
                self.skipTest("symlink permission")
            with self.assertRaises(Problem):
                source(root, 'lib/link.dart')

    def test_baseline_requires_older_matching_scope(self):
        ok = dict(self.row,status="passed",id="1",seconds=3)
        rows = [dict(ok,id="3"),self.row,dict(ok,id="partial",target={}),dict(ok,id="a",mode="analyze"),ok]
        self.assertEqual(diagnosis(rows,"2","failure","demo")['baseline']['id'],"1")
