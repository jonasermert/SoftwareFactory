from scripts.acceptance.reference_check import assess, CLI, SCHEMA, ROLES
from test_phase52 import Fixture


class ReferenceCheck(Fixture):
    def test_combined(self):
        def host(name):
            return dict(host=name, schema=SCHEMA, gaps=[], rows={
                role:dict(project=role, source="abc", fixture="fake", sdk={"dart":"3.12.0"}, blockers=[])
                for role in ROLES})
        hosts = [host("a"), host("b")]
        setup = [dict(host=name, schema="softwarefactory.setup.v1", checks=[
            dict(id=k, state="ok") for k in ("profile", "board", "reports")]) for name in ("server", "windows")]
        terminal = {client:dict(schema=CLI, project="test", arguments=["info"], effect="inspect",
                                code=0, hint="ok") for client in ("cli", "web", "windows")}
        builds = [dict(step="build", code=0, sdk=dict(flutter=v)) for v in ("3.41.0","3.44.0")]
        self.assertEqual(assess(hosts, setup, terminal, builds), dict(blockers=[], release=None))
        hosts[0]["rows"]["app"]["blockers"].append("SDK missing")
        setup.pop()
        terminal["web"]["code"] = 64
        builds[1]["code"] = 1
        self.assertEqual(len(assess(hosts, setup, terminal, builds)["blockers"]), 4)
        self.assertEqual(len(self.ops(page="proof_references")["cards"]), 41)
