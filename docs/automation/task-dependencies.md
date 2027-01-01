# Make a card wait for another card

[Task board](../../README.md) · [Issue links](../projects/issue-links.md)

## Set it up

1. Open **Tasks** and choose the project.
2. Open the card that has to wait. For a new card, choose the repository first.
3. Choose one or more cards under **Conditions** and save. Archived cards, the card itself and cards that already wait for it are not offered. Changing the project of a new card clears the selection.
4. Turn on **Blocked** to see only waiting cards. Each one lists the open cards it waits for.

A subtask can have conditions as well. Its parent card stays the same.

## Example

```mermaid
flowchart LR
  A["10 · Provide API"] --> B["11 · Test integration"]
  B --> C["12 · Check release"]
  D["13 · Complete the guide"] --> C
```

Card 11 can start once card 10 is done. Card 12 needs 11 and 13. If card 10 is reopened, 11 is blocked again, and 12 with it, even if 11 is already in **Done**. Cards keep their column. Choose **Refresh** to see changes from another device.

## Rules

| Action | Result |
| --- | --- |
| Move a blocked card | Back to **Open** works. **In work** and **Done** are refused. |
| Finish or reopen a condition | Blocks are worked out again on every refresh. |
| Archive an unfinished condition | Refused while another card waits for it. |
| Archive a finished condition | The link stays. Restore the card before reopening it. |
| Circle, card itself, duplicate, other project or missing card | The whole change is refused. |
| Two changes to the same revision | The first one is saved. Reload the card for the second. |
| Viewer | Can read blocks and history. |

## In the terminal

Use your own card numbers and look up the revision with `show`. Card numbers differ from GitHub issue numbers.

```bash
factory tasks show 11
factory tasks edit 11 --depends-on 10 --revision 1
factory tasks edit 12 --depends-on 11 --depends-on 13 --revision 1
factory tasks list --project softwarefactory --blocked
factory tasks edit 11 --clear-dependencies --revision 2
factory tasks add softwarefactory "Test integration" --depends-on 10
```

`edit --depends-on` replaces the whole list. Without it, the list stays. `--clear-dependencies` removes all entries.

The JSON output contains `dependsOn` for direct conditions, `blockers` for the ones still open, `successors` for cards that wait for this one, and the states `blocked` and `archiveLocked`.
