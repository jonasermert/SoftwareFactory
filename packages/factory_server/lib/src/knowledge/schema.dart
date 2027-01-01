part of '../../factory_server.dart';

// Fixed DDL mirrors the version-one board. Never execute SQL from a backup.
const _schema = [
  '''CREATE TABLE IF NOT EXISTS accounts(
    name TEXT PRIMARY KEY, display TEXT NOT NULL, role TEXT NOT NULL,
    projects TEXT NOT NULL, enabled INTEGER NOT NULL, salt BLOB NOT NULL, verifier BLOB NOT NULL)''',
  '''CREATE TABLE IF NOT EXISTS sessions(
    id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, hash TEXT UNIQUE,
    created INTEGER NOT NULL, expires INTEGER NOT NULL)''',
  '''CREATE TABLE IF NOT EXISTS audit(
    id INTEGER PRIMARY KEY, created TEXT DEFAULT CURRENT_TIMESTAMP,
    actor TEXT, action TEXT, target TEXT)''',
  '''CREATE TABLE IF NOT EXISTS failures(name TEXT, stamp INTEGER)''',
  '''CREATE TABLE IF NOT EXISTS board_views(
    id INTEGER PRIMARY KEY AUTOINCREMENT, owner TEXT NOT NULL REFERENCES accounts(name),
    name TEXT NOT NULL COLLATE NOCASE, filters TEXT NOT NULL, revision INTEGER NOT NULL,
    startup INTEGER NOT NULL CHECK(startup IN (0,1)), UNIQUE(owner,name))''',
  '''CREATE UNIQUE INDEX IF NOT EXISTS one_startup ON board_views(owner) WHERE startup=1''',
  '''CREATE TABLE IF NOT EXISTS tasks(
    id INTEGER PRIMARY KEY, project TEXT NOT NULL, title TEXT NOT NULL,
    state TEXT DEFAULT 'todo' CHECK(state IN ('todo','doing','done')), revision INTEGER NOT NULL DEFAULT 1, details TEXT NOT NULL DEFAULT '{}')''',
  '''CREATE TABLE IF NOT EXISTS task_events(
    id INTEGER PRIMARY KEY, task INTEGER NOT NULL REFERENCES tasks(id),
    kind TEXT NOT NULL, message TEXT NOT NULL,
    created TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')))''',
  '''CREATE INDEX IF NOT EXISTS events_by_task ON task_events(task,id)''',
  '''CREATE TABLE IF NOT EXISTS issue_links(
    task INTEGER PRIMARY KEY REFERENCES tasks(id),
    repository_id INTEGER NOT NULL, number INTEGER NOT NULL,
    repository TEXT NOT NULL, fetched TEXT NOT NULL,
    UNIQUE(repository_id, number))''',
  '''CREATE TABLE IF NOT EXISTS milestones(
    id INTEGER PRIMARY KEY, project TEXT NOT NULL, goal TEXT NOT NULL,
    start TEXT NOT NULL, end TEXT NOT NULL, revision INTEGER NOT NULL,
    closed INTEGER NOT NULL CHECK(closed IN (0,1)))''',
  '''CREATE TABLE IF NOT EXISTS milestone_tasks(
    task INTEGER PRIMARY KEY REFERENCES tasks(id),
    milestone INTEGER NOT NULL REFERENCES milestones(id))''',
  '''CREATE TABLE IF NOT EXISTS work_orders(
    task INTEGER NOT NULL REFERENCES tasks(id), version INTEGER NOT NULL,
    document TEXT NOT NULL, PRIMARY KEY(task,version))''',
  '''CREATE TABLE IF NOT EXISTS order_decisions(
    task INTEGER NOT NULL, version INTEGER NOT NULL, stage TEXT NOT NULL,
    sha TEXT NOT NULL, head TEXT NOT NULL, actor TEXT NOT NULL,
    verdict TEXT NOT NULL, reason TEXT NOT NULL, evidence TEXT NOT NULL,
    created TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY(task,version,stage),
    FOREIGN KEY(task,version) REFERENCES work_orders(task,version))''',
  '''CREATE TABLE IF NOT EXISTS operations(
    project TEXT, kind TEXT, id TEXT, body TEXT NOT NULL, PRIMARY KEY(project,kind,id))''',
];
