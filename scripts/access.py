"""Local dashboard identities. Only the trusted host can bootstrap the first admin."""
import argparse
from contextlib import closing, contextmanager
from getpass import getpass
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import sqlite3
import time

from scripts.policy import ROOT
from scripts import board_views
from scripts.projects import registry

ROLES = ("admin", "operator", "developer", "viewer")
LIFETIME = 8 * 3600


class Denied(Exception):
    def __init__(self, status=403, reason="forbidden"):
        self.status, self.reason = status, reason


def digest(token):
    return hashlib.sha256(token.encode()).hexdigest()


def derive(password, salt):
    return hashlib.scrypt(password.encode(), salt=salt, n=32768, r=8, p=3, maxmem=64*1024*1024)


def credentials(password):
    if not isinstance(password, str) or not 15 <= len(password) <= 256:
        raise ValueError("Enter a password with 15 to 256 characters")
    salt = secrets.token_bytes(16)
    return salt, derive(password, salt)


def audit(db, actor, action, target=""):
    db.execute("INSERT INTO audit(actor,action,target) VALUES (?,?,?)", (actor, action, target))


def public(row):
    return dict(name=row["name"], display=row["display"], role=row["role"],
                enabled=bool(row["enabled"]), projects=json.loads(row["projects"]))


class Access:
    def __init__(self, path, projects):
        self.path, self.projects = path, projects
        with self.transaction() as db:
            db.executescript("""
                CREATE TABLE IF NOT EXISTS accounts(
                  name TEXT PRIMARY KEY, display TEXT NOT NULL, role TEXT NOT NULL,
                  projects TEXT NOT NULL, enabled INTEGER NOT NULL, salt BLOB NOT NULL, verifier BLOB NOT NULL);
                CREATE TABLE IF NOT EXISTS sessions(
                  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, hash TEXT UNIQUE,
                  created INTEGER NOT NULL, expires INTEGER NOT NULL);
                CREATE TABLE IF NOT EXISTS audit(
                  id INTEGER PRIMARY KEY, created TEXT DEFAULT CURRENT_TIMESTAMP,
                  actor TEXT, action TEXT, target TEXT);
                CREATE TABLE IF NOT EXISTS failures(name TEXT, stamp INTEGER);
            """)
            board_views.schema(db)

    @contextmanager
    def transaction(self):
        with closing(sqlite3.connect(self.path, timeout=10)) as db, db:
            db.row_factory = sqlite3.Row
            db.execute("BEGIN IMMEDIATE")
            yield db

    def bootstrap(self, name, password):
        with self.transaction() as db:
            if db.execute("SELECT 1 FROM accounts").fetchone():
                raise ValueError("There are already accounts")
            self.save_user(db, dict(name=name, role="admin", projects=[], enabled=True,
                                    password=password), create=True)
            audit(db, name, "bootstrap", name)

    def rename_admin(self, old, new):
        if not re.fullmatch("[a-z][a-z0-9._-]{2,39}", new):
            raise ValueError("Invalid user name")
        with self.transaction() as db:
            if not db.execute("SELECT 1 FROM accounts WHERE name=? AND role='admin'", (old,)).fetchone():
                raise ValueError("Administrator account not found")
            if db.execute("SELECT 1 FROM accounts WHERE name=?", (new,)).fetchone():
                raise ValueError("Username already assigned")
            db.execute("DELETE FROM sessions WHERE name IN (?,?)", (old, new))
            db.execute("""UPDATE accounts SET name=?,
                          display=CASE WHEN display=? THEN ? ELSE display END
                          WHERE name=?""", (new, old, new, old))
            db.execute("UPDATE board_views SET owner=? WHERE owner=?", (new, old))
            audit(db, old, "rename-admin", new)

    def save_user(self, db, data, create):
        name, role = data.get("name"), data.get("role")
        keys, enabled = data.get("projects"), data.get("enabled")
        if (not isinstance(name, str) or not re.fullmatch("[a-z][a-z0-9._-]{2,39}", name)
                or role not in ROLES or type(enabled) is not bool or not isinstance(keys, list)
                or any(not isinstance(k, str) or k not in self.projects for k in keys)):
            raise ValueError("Invalid account")
        projects = json.dumps([] if role == "admin" else sorted(set(keys)))
        exists = db.execute("SELECT 1 FROM accounts WHERE name=?", (name,)).fetchone()
        if bool(exists) == create:
            raise ValueError("Account changed")
        if create:
            db.execute("INSERT INTO accounts VALUES (?,?,?,?,?,?,?)",
                       (name, name, role, projects, enabled, *credentials(data.get("password"))))
        else:
            db.execute("UPDATE accounts SET role=?,projects=?,enabled=? WHERE name=?",
                       (role, projects, enabled, name))
            if data.get("password"):
                db.execute("UPDATE accounts SET salt=?,verifier=? WHERE name=?",
                           (*credentials(data["password"]), name))
            db.execute("DELETE FROM sessions WHERE name=?", (name,))
        if not db.execute("SELECT 1 FROM accounts WHERE enabled=1 AND role='admin'").fetchone():
            raise ValueError("Last administrator")
        return name

    def login(self, data):
        name, password = data.get("name"), data.get("password")
        if (not isinstance(name, str) or not re.fullmatch("[a-z][a-z0-9._-]{2,39}", name)
                or not isinstance(password, str) or len(password) > 256):
            raise ValueError()
        with self.transaction() as db:
            now = int(time.time())
            db.execute("DELETE FROM failures WHERE stamp<=?", (now-300,))
            if not db.execute("SELECT 1 FROM accounts").fetchone():
                raise Denied(401, "setup")
            failures = db.execute("SELECT count(*),sum(name=?) FROM failures", (name,)).fetchone()
            if failures[0] >= 30 or (failures[1] or 0) >= 5:
                raise Denied(429, "limited")
            row = db.execute("SELECT * FROM accounts WHERE name=?", (name,)).fetchone()
            check = derive(password, row["salt"] if row else bytes(16))
            if row and row["enabled"] and secrets.compare_digest(check, row["verifier"]):
                token = secrets.token_urlsafe(32)
                db.execute("DELETE FROM failures WHERE name=?", (name,))
                db.execute("DELETE FROM sessions WHERE expires<=?", (now,))
                sid = db.execute("INSERT INTO sessions(name,hash,created,expires) VALUES (?,?,?,?)",
                                 (name, digest(token), now, now+LIFETIME)).lastrowid
                audit(db, name, "login", str(sid))
                return token, sid
            db.execute("INSERT INTO failures VALUES (?,?)", (name[:40], now))
            audit(db, name if row else "?", "login.failed")
        raise Denied(401, "invalid")

    def current(self, db, token, expected=None):
        row = db.execute("""SELECT accounts.*,sessions.id AS sid FROM sessions
            JOIN accounts USING(name) WHERE hash=? AND expires>? AND enabled=1""",
            (digest(token), time.time())).fetchone()
        if not row or (expected is not None and str(row["sid"]) != expected):
            setup = not db.execute("SELECT 1 FROM accounts").fetchone()
            raise Denied(401, "setup" if setup else "login")
        return {**public(row), "sid": row["sid"]}

    def account(self, db, user, data):
        name, admin = user["name"], user["role"] == "admin"
        action, target = data.get("action"), name
        if action in ("create", "update"):
            if not admin or data.get("name") == name:
                raise Denied()
            target = self.save_user(db, data, action == "create")
        elif action == "profile":
            display = data.get("display")
            if not isinstance(display, str) or not 1 <= len(display.strip()) <= 60:
                raise ValueError()
            db.execute("UPDATE accounts SET display=? WHERE name=?", (display.strip(), name))
            user["display"] = display.strip()
        elif action == "password":
            row = db.execute("SELECT * FROM accounts WHERE name=?", (name,)).fetchone()
            old = data.get("old")
            if not isinstance(old, str) or not secrets.compare_digest(derive(old, row["salt"]), row["verifier"]):
                raise Denied()
            db.execute("UPDATE accounts SET salt=?,verifier=? WHERE name=?",
                       (*credentials(data.get("password")), name))
            db.execute("DELETE FROM sessions WHERE name=?", (name,))
        elif action in ("revoke", "logout"):
            sid = user["sid"] if action == "logout" else data.get("sid")
            if type(sid) is not int:
                raise ValueError()
            row = db.execute("SELECT name FROM sessions WHERE id=?", (sid,)).fetchone()
            if not row or (not admin and row["name"] != name):
                raise Denied()
            db.execute("DELETE FROM sessions WHERE id=?", (sid,))
            target = f"{row['name']} #{sid}"
        elif action != "list":
            raise ValueError()
        if action != "list":
            audit(db, name, action, target)
        if action in ("logout", "password") or (action == "revoke" and sid == user["sid"]):
            return {"signedOut": True}
        result = {"user": user, "sessions": [dict(r) for r in db.execute(
            "SELECT id,name,created,expires FROM sessions WHERE expires>? AND (name=? OR ?) ORDER BY id DESC",
            (time.time(), name, admin))]}
        if admin:
            result["users"] = [public(r) for r in db.execute("SELECT * FROM accounts ORDER BY name")]
            result["audit"] = [dict(r) for r in db.execute("SELECT * FROM audit ORDER BY id DESC LIMIT 100")]
        return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("init-admin").add_argument("name")
    rename = commands.add_parser("rename-admin")
    rename.add_argument("name")
    rename.add_argument("new_name")
    args = parser.parse_args()
    state = Path(os.environ.get("FACTORY_STATE", ROOT / ".factory"))
    os.umask(0o077)
    if args.command == "rename-admin":
        path = state / "board.sqlite3"
        if not path.is_file():
            parser.error(f"No account database under {path}")
        try:
            Access(path, registry()).rename_admin(args.name, args.new_name)
        except ValueError as exc:
            parser.error(str(exc))
        print(f"Administrator renamed to {args.new_name}. Please sign in again.")
        return
    state.mkdir(parents=True, exist_ok=True, mode=0o700)
    password = getpass("Password (15–256 Characters): ")
    if password != getpass("Retry: "):
        parser.error("Passwords do not match")
    try:
        Access(state / "board.sqlite3", registry()).bootstrap(args.name, password)
    except ValueError as exc:
        parser.error(str(exc))
    print("Administrator created.")


if __name__ == "__main__":
    main()
