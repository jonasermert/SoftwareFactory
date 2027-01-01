# Board backup and retrieval

[Windows profiles](../platforms/windows.md#data-and-backups) · [Setup](setup-check.md)

## Before an upgrade

1. Sign in as an administrator. Choose **Projects → Backups → Creating a secure**. The web and Windows clients each show backups for their own profile. The server stores snapshots in the `backups/` directory under `FACTORY_STATE` (default `.factory` in the repository). When using Docker, keep the data volume mounted.
2. Record the filename, size, schema and SHA-256 digest. The displayed time is the file's modification time and can change when copying. Save the `.sqlite3` file and its matching `.sha256` file together on separate, access-controlled storage. Keep an independent record of the digest.
3. Choose **Prepare trial**. **Cancel** returns to the list without starting a rehearsal. **Starting the sample** copies the snapshot into a temporary directory, verifies its digest and imports it into a fresh database. Allow space for both files and for a safety copy if you later restore the board.
4. Check the task and comment counts against the board as it was when the snapshot was taken. The trial checks SQLite integrity, schema version 1, an enabled administrator, references, data formats and [task dependencies](../automation/task-dependencies.md). It compares imported rows and removes its temporary directory. Edits made after the snapshot remain on the live board.

### Backups from Windows

Copy a completed snapshot and its checksum from a trusted source into the destination profile's `backups/` folder. Preserve the original name and avoid overwriting existing files. Choose **Update list**. The supported prefixes are `daily-`, `manual-` and `before-restore-`.

A named snapshot must be usable by itself. A nonempty `-wal` or `-journal` can contain data outside the recorded checksum. Linked SQLite side files also block the trial. Preserve the entire set, stop writers and create a fresh backup using the original application. Deleting a journal to force the check to pass can lose changes.

A directory or link at the expected `.sha256` path blocks recovery. Preserve the affected files and retrieve the original pair from trusted storage. For older snapshots without checksum files the dashboard shows a calculated digest. Compare it with an independent record before using the file. Anyone able to change both the snapshot and its checksum could replace both. If the origin is unknown, the digest differs or a trial fails, use another verified copy.

### Daily retention

Windows keeps seven daily copies by default. A configured `FACTORY_DAILY_BUDGET_BYTES` selects byte-based retention instead. Manual and pre-restore snapshots are excluded from automatic deletion. A snapshot with a pending journal cannot count as the last verified daily copy or be removed during rotation. A warning can therefore mean that additional disk space or a fresh backup is needed.

Before deleting older daily copies, the desktop engine rehearses a retained snapshot in a temporary profile. Under a byte budget the selected copy must pass. Under the seven-copy policy at least one of the newest seven must pass. If the trial fails for every eligible survivor, check available space and create a fresh, verified daily copy. The engine can retry on the next board read.

## Scope

| Data | Restored state |
| --- | --- |
| [Factory orders](work-orders.md) | Stored versions, task references, checksums and decisions when present |
| [Personal views](board-views.md) | Per-account filters, sorting and startup view, including any saved search terms |
| [Milestones](milestones.md) | Milestones and task assignments together |
| Tasks, [issue links](issue-links.md), comments, history, accounts, roles and audit records | Values at backup time, including the passwords that worked then |
| Pilot state and decisions | Data from the corresponding tables, or empty state if absent |
| Sessions and failed sign-ins | Excluded from restore. New snapshots also strip sessions when created. |
| Git checkouts, external keys, platform evidence, run reports and other files | Outside the board database. Back up these files separately. |

Protect backups as confidential data. They include user content and password verifiers. Never attach them to issues. Web administrators can inspect metadata and run trials. Use the offline command or the Windows desktop app to replace the live board.

## Restore a board offline

Stop services, desktop clients and CLI writers first. Check that you can sign in to an active administrator account from the backup. The destination must be an existing healthy profile using board schema 1. Place the selected snapshot in its `backups` folder. Use the filename alone and the full SHA-256 digest you retained independently.

```sh
factory restore-board --profile "/path/to/profile" --file "manual-20261219-120000-01234567.sqlite3" --sha256 "VERIFIED_SHA256"
```

This first command rehearses the restore in a disposable profile. Check the destination and the reported task and comment counts. Confirm only when you are ready to replace the active board. Edits made since the snapshot will no longer appear on the restored board.

```sh
factory restore-board --profile "/path/to/profile" --file "manual-20261219-120000-01234567.sqlite3" --sha256 "VERIFIED_SHA256" --confirm-restore
```

The confirmed command repeats the rehearsal, checks the digest again under the database write lock, creates a safety copy in `backups/before-restore-…sqlite3` and restores the verified rows. Failure to create the safety copy blocks replacement. SQLite rolls back the transaction on an import error.

Keep the safety filename. Restart services, sign in again and check tasks, comments, roles and project access. Previous sessions are invalid. To reverse a restore, verify the safety copy and repeat both commands using its name and digest. On Windows the desktop app also offers a confirmed restore under **Data & backups**.
