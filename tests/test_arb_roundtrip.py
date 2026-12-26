import json
import unittest
from scripts.extensions.lab import evaluate


class RoundTrip(unittest.TestCase):
    def test_examples(self):
        messages = dict(locale="de_DE",entries={
            "label":"Anzahl {n, plural, =0{keine} one{eine} other{{n} Stück}}!",
            "invalid":"{n, plural, one{eins}}"})
        result=evaluate(264,json.dumps(dict(messages=messages)))["result"]
        self.assertEqual(result["invalid"],dict(locale="de_DE",error="other"))
        examples=result["label"]["examples"]
        self.assertEqual(examples["0"],"Anzahl keine!")
        self.assertEqual(examples["1"],"Anzahl eine!")
        self.assertEqual(examples["100"],"Anzahl 100 Stück!")

    def test_stale_delivery(self):
        original={"a":"old","b":"ok {user}","@b":{"description":"greeting"},"c":"same"}
        data=dict(original=original,current=dict(original,a="new"),
                  delivery=dict(baseline={"c":"same"},translations={"a":"alt","b":"Hallo {user}","c":"x"}))
        result=evaluate(269,json.dumps(data))["result"]
        self.assertEqual(result["hold"],["a","c"])
        self.assertEqual(result["accepted"],{"b":"Hallo {user}"})
        self.assertEqual(result["export"]["b"]["metadata"],original["@b"])
        data["delivery"]["translations"]["b"]="Hallo"
        self.assertFalse(evaluate(269,json.dumps(data))["result"]["accepted"])
