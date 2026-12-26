import unittest
from scripts.extensions import catalogue


class ExtensionTests(unittest.TestCase):
    def test_examples(self):
        for number, module in catalogue().items():
            with self.subTest(phase=number):
                module.example(self)
                if number>100:
                    from scripts.extensions.reports import empty
                    self.assertIsInstance(module.evaluate(empty()),list)
