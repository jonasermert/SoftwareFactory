import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from scripts.policy import ROOT


class DesktopTest(unittest.TestCase):
    def setUp(self):
        state = tempfile.TemporaryDirectory()
        self.addCleanup(state.cleanup)
        self.folder = Path(state.name)
        self.password = "Local test password 123!"
        self.start()

    def start(self):
        self.proc = subprocess.Popen([sys.executable, "-X", "utf8", "-m", "scripts.desktop"],
                                     env=dict(os.environ, FACTORY_STATE=str(self.folder)), cwd=ROOT,
                                     stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                     encoding="utf-8")
        self.addCleanup(self.stop, self.proc)

    def stop(self, proc):
        if not proc.stdin.closed:
            proc.stdin.close()
            proc.wait(timeout=10)
            proc.stdout.close()

    def call(self, path, status=200, **values):
        self.proc.stdin.write(json.dumps(dict(path=path, body=json.dumps(values))) + "\n")
        self.proc.stdin.flush()
        result = json.loads(self.proc.stdout.readline())
        self.assertEqual(status, result["status"])
        self.assertNotIn(self.password, str(result))
        return result["body"]

    def test_setup_logout_and_persistence(self):
        self.assertEqual(self.call("snapshot", 401)["error"], "setup")
        self.call("setup", 400, name="admin", password="short")
        self.call("setup", name="admin", password=self.password)
        self.call("setup", 400, name="admin", password=self.password)
        snapshot = self.call("snapshot")
        self.assertTrue({"demonested", "demomeals", "demobooks"} <= {p["key"] for p in snapshot["projects"]})
        self.call("tasks", project="demobooks", title="Checking books")
        self.assertTrue(self.call("account", action="logout")["signedOut"])
        self.call("tasks", 401, project="demonested", title="blocked")
        self.stop(self.proc)
        self.start()
        self.assertEqual(self.call("snapshot", 401)["error"], "login")
        self.call("login", name="admin", password=self.password)
        self.assertEqual(self.call("snapshot")["tasks"][0]["title"], "Checking books")

    def test_restricted_user(self):
        self.call("setup", name="admin", password=self.password)
        self.call("account", action="create", name="tester", role="viewer",
                  projects=["demonested"], password=self.password, enabled=True)
        self.call("account", action="logout")
        self.call("login", name="tester", password=self.password)
        self.assertEqual([p["key"] for p in self.call("snapshot")["projects"]], ["demonested"])
        self.call("tasks", 403, project="demonested", title="blocked")
        self.call("github", 403, project="demobooks")
        self.call("storage", 403, action="status")
        self.call("storage", 403, action="backup")
        self.call("../", 404)

    def test_backup_restore_requires_admin_and_confirmation(self):
        self.call("storage", 401, action="status")
        self.call("setup", name="admin", password=self.password)
        self.call("snapshot")
        self.call("snapshot")
        self.call("tasks", project="demobooks", title="Before")
        info = self.call("storage", action="backup")
        self.assertTrue(info["integrity"])
        self.assertEqual(len(info["backups"]), 2)
        file = next(b["file"] for b in info["backups"] if b["file"].startswith("manual-"))
        import sqlite3
        with sqlite3.connect(self.folder / "backups" / file) as saved:
            self.assertEqual(saved.execute("SELECT COUNT(*) FROM sessions").fetchone()[0], 0)
        saved.close()
        self.call("tasks", project="demobooks", title="Afterwards")
        self.call("storage", 400, action="restore", file=file)
        self.call("storage", 400, action="restore", file="../" + file, confirm=True)
        self.assertEqual(len(self.call("snapshot")["tasks"]), 2)
        result = self.call("storage", action="restore", file=file, confirm=True)
        self.assertTrue(result["signedOut"])
        self.call("snapshot", 401)
        self.call("login", name="admin", password=self.password)
        self.assertEqual(len(self.call("snapshot")["tasks"]), 1)
        self.call("storage", action="restore", file=result["safety"], confirm=True)
        self.call("login", name="admin", password=self.password)
        self.assertEqual(len(self.call("snapshot")["tasks"]), 2)

    def test_import_uses_validated_rows_only(self):
        import sqlite3
        from scripts.dashboard import Store
        self.call("setup", name="admin", password=self.password)
        self.call("tasks", project="demonested", title="Original")
        docker = Store(self.folder / "docker", self.folder / "reports")
        docker.access.bootstrap("anderer", self.password)
        docker.board.change({"project": "demomeals", "title": "Import"})
        path = str(docker.db)
        bad = self.folder / "bad.sqlite3"
        bad.write_bytes(b"not-a-database")
        self.call("storage", 400, action="import", file=str(bad), confirm=True)
        db = sqlite3.connect(path)
        db.execute("PRAGMA user_version=9")
        self.call("storage", 400, action="import", file=path, confirm=True)
        db.execute("PRAGMA user_version=1")
        db.execute("CREATE TRIGGER unwanted AFTER DELETE ON tasks BEGIN SELECT 1; END")
        self.call("storage", 400, action="import", file=path, confirm=True)
        db.execute("DROP TRIGGER unwanted")
        db.close()
        self.assertEqual(self.call("snapshot")["tasks"][0]["title"], "Original")
        self.call("storage", action="import", file=path, confirm=True)
        self.call("login", 401, name="admin", password=self.password)
        self.call("login", name="anderer", password=self.password)
        self.assertEqual(self.call("snapshot")["tasks"][0]["title"], "Import")

    def test_protect_legacy_database(self):
        import sqlite3
        self.stop(self.proc)
        with tempfile.TemporaryDirectory() as legacy:
            self.folder = Path(legacy)
            db = sqlite3.connect(self.folder / "board.sqlite3")
            db.execute("CREATE TABLE tasks(id INTEGER PRIMARY KEY, project TEXT, title TEXT, state TEXT)")
            db.execute("INSERT INTO tasks VALUES(1,'demonested','Alt','todo')")
            db.commit()
            db.close()
            self.start()
            self.call("setup", name="admin", password=self.password)
            self.assertEqual(self.call("snapshot")["tasks"][0]["revision"], 1)
            self.assertEqual(len(list((self.folder / "backups").glob("migration-*"))), 1)
            self.stop(self.proc)

    def test_import_failure_after_delete_rolls_back(self):
        import sqlite3
        from scripts.dashboard import Store
        self.call("setup", name="admin", password=self.password)
        self.call("tasks", project="demobooks", title="Stay")
        source = Store(self.folder / "docker", self.folder / "reports")
        source.access.bootstrap("import", self.password)
        db = sqlite3.connect(source.db)
        db.executescript("""
            ALTER TABLE accounts RENAME TO original;
            CREATE TABLE accounts AS SELECT * FROM original;
            INSERT INTO accounts SELECT * FROM original;
        """)
        db.close()
        self.call("storage", 400, action="import", file=str(source.db), confirm=True)
        self.assertEqual(self.call("snapshot")["tasks"][0]["title"], "Stay")

    def test_retention_only_prunes_daily_snapshots(self):
        self.call("setup", name="admin", password=self.password)
        self.call("storage", action="backup")
        backup_dir = self.folder / "backups"
        for day in range(1, 10):
            (backup_dir / f"daily-2024010{day}-000000-01234567.sqlite3").touch()
        self.call("snapshot")
        self.assertEqual(len(list(backup_dir.glob("daily-*.sqlite3"))), 7)
        self.assertEqual(len(list(backup_dir.glob("manual-*.sqlite3"))), 1)

    def test_foreign_profile_is_untouched(self):
        import sqlite3
        from scripts.desktop_storage import before_migration
        with tempfile.TemporaryDirectory() as external:
            path = Path(external) / "board.sqlite3"
            db = sqlite3.connect(path)
            db.execute("CREATE TABLE unrelated(id INTEGER PRIMARY KEY)")
            db.close()
            original = path.read_bytes()
            with self.assertRaises(ValueError):
                before_migration(path.parent)
            self.assertEqual(path.read_bytes(), original)
            self.assertFalse((path.parent / "backups").exists())
