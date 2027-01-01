# Plan milestones and sprints

[Task board](../../README.md) · [Dependencies](../automation/task-dependencies.md) · [Board backup](board-backups.md)

A milestone groups cards of one project under a goal and a period. It is local. GitHub milestones and issues do not change.

## In the dashboard

1. Open **Tasks → Sprint planning → New milestone**. Choose the project, a goal of up to 140 characters and the first and last day. Both days count. One day or no cards is fine.
2. Choose cards from the backlog and select **Save planning**. A card belongs to one milestone at most. Cards without one are in the backlog.
3. Switch between all cards, the backlog and a milestone at the top of the board. Editing changes goal, period and cards. Cards you remove return to the backlog. Add cards you create later the same way.
4. To finish, choose the milestone and **Check completion**. It lists all open cards, including blocked ones. Move them to the backlog or to a milestone that starts later.
5. **Confirm closeout** moves the listed cards in one step. Finished and archived cards stay in the old milestone. **Cancel** changes nothing.

Administrators, operators and developers can plan their projects. Viewers can read.

## Progress

The numbers cover the whole milestone, whatever you search for.

| Display | Meaning |
| --- | --- |
| Done | Finished cards out of all active cards |
| Overdue | Unfinished active cards whose due date is before today (UTC) |
| Blocked | Active cards that wait for another card. A card can be blocked and overdue. |
| Archived | Counted separately |

After closing, the numbers of the old milestone cover the cards that stayed. Moved cards keep their number, comments, conditions and issue link. A closed milestone can no longer be planned.

## In the terminal

Replace the card and milestone numbers. The real ones are in the JSON output.

```bash
factory tasks plan softwarefactory "Board test" 2027-01-04 2027-01-15 --card 10 --card 11
factory tasks plan softwarefactory "Prepare acceptance" 2027-01-18 2027-01-29
factory tasks milestones softwarefactory
factory tasks list --milestone 1
factory tasks list --backlog
```

To edit, use the `token` from the milestone list. **The cards are replaced completely.** Without `--card`, all active cards return to the backlog.

```bash
factory tasks plan softwarefactory "Board and CLI test" 2027-01-04 2027-01-15 --edit 1 --token CURRENT_TOKEN --card 10 --card 11
```

To close, look at the preview first and use its `confirm` value. Leave out `--target 2` in both commands to move cards to the backlog.

```bash
factory tasks preview 1 --target 2
factory tasks close 1 --target 2 --confirm VALUE_FROM_PREVIEW
```

If anything changed in between, the command is refused. Repeat the preview. Older board backups without milestones can still be loaded.
