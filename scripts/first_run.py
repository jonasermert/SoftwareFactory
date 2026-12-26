"""Initialise an isolated training board without credentials or network access."""
import argparse
from pathlib import Path

from scripts.projects import registry
from scripts.tasks import TaskBoard


def guide(tasks):
    if any(task.get("order") for task in tasks):
        return None
    if any(not task.get("archived") and task.get("state") == "todo" for task in tasks):
        return "order"
    return "task"


def seed(folder, project="softwarefactory"):
    profiles = registry()
    if project not in profiles or not profiles[project].get("available", True):
        raise ValueError("Unknown or unavailable project")
    folder.mkdir(mode=0o700, exist_ok=False)
    (folder / "runs").mkdir(mode=0o700)
    board = TaskBoard(folder / "board.sqlite3", profiles, set())
    board.change(dict(project=project, title="Probe · Reading the setup check",
                      description="Opening projects → Set up and check the instructions.",
                      labels=["demo"], checklist=[
                          dict(title="Notes checked", done=False),
                          dict(title="Expected result described", done=False)]))
    board.change(dict(project=project, title="Probe · Flutter-Tests planen",
                      description="Choose a widget and describe the expected state of empty data.",
                      labels=["demo"]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--project", default="softwarefactory", help="Registered goal for both exercise cards")
    args = parser.parse_args()
    try:
        seed(args.folder, args.project)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    print("Test profile created. FACTORY_STATE Put on this new folder.")


if __name__ == "__main__":
    main()
