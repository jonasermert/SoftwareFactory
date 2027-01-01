# Create a work order from a task

[Issue links](issue-links.md) · [Dependencies](../automation/task-dependencies.md) · [Approvals](approvals.md) · [Agent runs](../automation/agent-runs.md)

A work order describes one change in one project and how the result is checked. It is saved in the board and as a JSON file. Exporting it does not change GitHub, start a worker or run anything from the card text.

## Write the order

1. Open **Tasks** and choose **Work order** on an active card. Administrators, operators and developers can write orders for their projects. Viewers can read saved versions.
2. Check project, repository, card and commit. The commit comes from the connected folder. A [linked card](issue-links.md) already has its issue number. For a local card, enter the number of an issue in the same repository. Software Factory does not look it up.
3. Fill in the fields. Goal and scope start with the title and description of the card, the acceptance criteria with its checklist and the limits with the project profile. Later drafts start with the last saved version, so check them after changing the card.
4. Choose **Preview check**. Fix what is reported and check again. If the card changed in the meantime, refresh the board and open the draft again.
5. Choose **Export JSON**. This saves the version in the board and then offers the file. The version stays saved even if you cancel the file dialog. Closing the draft before the export discards your entries.

### Example

| Field | Example |
| --- | --- |
| Goal | A viewer can see why a card is blocked. |
| Scope | Show the reason and the number of the blocking card on the board. |
| Acceptance criteria | An open predecessor is shown with its number. Once it is done, the block is gone on the next refresh. |
| Limits | No changes to permissions, statuses or GitHub issues. |
| Required tests | Widget test as a viewer, browser check at 390 and 1280 pixels. |

## The connected folder

- **Web**: the folders under **Projects → Checkouts**, see [Connect a project](project-overview.md#connect-a-project). If the operator sets `FACTORY_WEB_CHECKOUTS`, only the folders in that JSON file count, for example `{"softwarefactory":"/srv/checkout/softwarefactory"}`. Restart the server after changing it.
- **Windows**: the folder under **Projects → Checkouts**. Without one, the app uses a folder registered in the same profile with `factory projects add KEY CHECKOUT`.

A missing folder, a different repository or an unreadable commit blocks the export. Flutter projects also need a matching package manifest. The order names the last commit. Uncommitted changes are not part of it, and the listed tests are not run.

## Versions

The card shows the last version and the start of its checksum. Choose an older version in the dialog to see its checksum and what changed. A change to the entries, card or commit creates the next version. Exporting the same content again keeps the version. The [board backup](board-backups.md) contains all versions.

## Check a file in the terminal

```bash
factory order read ./factory-order-42-v1.json
factory order read ./factory-order-42-v1.json --board
```

The first command checks the format `softwarefactory.order.v1`, required fields, project, repository and checksum. The project must be in the [project list](../../config/projects.yaml). The second also compares the file with the saved version. Set `FACTORY_STATE` to the profile that contains it.

Both commands only read. They print the order as JSON or end with an error code. The checksum shows changes, but it is not a signature or an approval.

| Group | Fields |
| --- | --- |
| Identity | `schema`, `version`, `taskId`, `taskRevision`, `title` |
| Source | `project`, `repository`, `issue` as text, `commit` |
| Order | `goal`, `scope`, `criteria`, `limits`, `tests` |
| Integrity | `sha256` over all other fields as UTF-8 JSON with sorted keys and compact separators |

The file contains your text in plain form. Keep secrets out of it.
