"""Start the dashboard in Docker with an optional interactive first login."""
from pathlib import Path
import os
import sys
from scripts import access, dashboard
from scripts.projects import registry


def main():
    state = Path(os.environ["FACTORY_STATE"])
    accounts = access.Access(state / "board.sqlite3", registry())
    with accounts.transaction() as db:
        empty = db.execute("SELECT 1 FROM accounts LIMIT 1").fetchone() is None
    if empty and sys.stdin.isatty():
        sys.argv = ["access", "init-admin", "admin"]
        access.main()
    elif empty:
        print("Set up the first account inside the reference dashboard container with python -m scripts.access init-admin admin")
    sys.argv = ["dashboard", "--container"]
    dashboard.main()


if __name__ == "__main__":
    main()
