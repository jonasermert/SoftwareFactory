import tempfile
import unittest
from pathlib import Path

from scripts.access import Access, Denied


class RenameAdminTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.access = Access(Path(directory.name) / "board.sqlite3", {})
        self.password = "local-test-password"
        self.access.bootstrap("admin", self.password)
        self.token, _ = self.login("admin")

    def login(self, name):
        return self.access.login(dict(name=name, password=self.password))

    def test_move_login_and_revoke_session(self):
        self.access.rename_admin("admin", "owner")
        with self.assertRaises(Denied):
            self.login("admin")
        token, _ = self.login("owner")
        with self.access.transaction() as db:
            with self.assertRaises(Denied):
                self.access.current(db, self.token)
            user = self.access.current(db, token)
            self.assertEqual((user["name"], user["display"], user["role"]), ("owner", "owner", "admin"))
            event = db.execute("SELECT actor,target FROM audit WHERE action='rename-admin'").fetchone()
            self.assertEqual(tuple(event), ("admin", "owner"))

    def test_invalid_moves_are_atomic(self):
        with self.access.transaction() as db:
            self.access.save_user(db, dict(name="owner", role="viewer", enabled=True,
                                           projects=[], password=self.password), True)
        for old, new in [("admin", "owner"), ("owner", "other"), ("admin", "bad name")]:
            with self.assertRaises(ValueError):
                self.access.rename_admin(old, new)
        with self.access.transaction() as db:
            self.assertEqual(self.access.current(db, self.token)["name"], "admin")
