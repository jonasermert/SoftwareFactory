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

## Prepare a Product Requirements Prompt

This optional CLI workflow combines [Cole Medin’s context engineering](https://www.youtube.com/watch?v=amEUIuBKwvg&t=1116s)
with [Matt Pocock’s approach to small, testable changes](https://www.youtube.com/watch?v=nQwJVHCtDDY).
Resolve open questions with the owner before exporting. Work with a fresh
private directory and the original JSON export. The commands below assume
the factory and dai executables are on PATH.

```sh
factory order prp order.json > template.json
cp template.json context.json
```

Edit context.json. Keep orderHash unchanged. Supply an example of a similar
implementation and a short documentation excerpt. For each observable
behavior, give a unique lowercase ID, a title, a priority from 1 to 5
(1 first) and distinct dependencies on earlier IDs in needs. For example:

| Field | Example |
| --- | --- |
| example | The card footer uses the existing issue link widget. |
| documentation | Viewers can inspect dependencies but cannot change a card. |
| behavior | A viewer sees the number of the blocking card. |
| red | A widget test fails because the number is absent. |
| green | Render the number with the existing link widget. |
| refactor | Reuse the footer helper and rerun viewer and editor tests. |

Alternatively, give the template, approved requirements and relevant excerpts
to dai's generate-prp workflow. Review the result against the complete order.

```sh
factory order prp order.json context.json > plan.json
# Inspect the plan before creating a fresh queue.
dai delivery prp plan.json > draft.json &&
  dai delivery init draft.json > state.json &&
  dai delivery next state.json
```

Factory checks the order digest, context binding and dependency order.
The delivery.prp.v1 file contains the original issue, repository, revision,
scope, limits, tests and up to 32 slices. Keep inputs below 64 KiB and each
title and behavior within 2000 characters. Shared context is repeated in
the dai queue, so split the order if it grows too large. Regenerate after
a revision change. The digest identifies the source order. It cannot certify
who supplied the context.

Exporting does not start workers, update the board or grant approval.
For built-in agent runs the worker prompt also asks for a project example,
one failing test per behavior, a minimal fix and a rerun after refactoring.
These are model instructions. The separate clean-copy checks and human
review still determine whether the change is acceptable.
