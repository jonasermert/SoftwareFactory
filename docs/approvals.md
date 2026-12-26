# Approve a work order

Open **Tasks → Approval center**. In narrow windows, use the icon next to the heading. Choose a project and the stage **Specifications** or **Review**. **Open only** hides finished ones. You see the last exported version of each card.

## Decide

1. Open the [work order](work-orders.md). Compare goal, scope, limits and acceptance criteria with the previous version. Check revision, commit and checksum.
2. **Specification**: someone other than the author checks it and explains in **Reason** why the criteria can be tested or what is missing. Approval opens the review.
3. **Review**: check the required tests for exactly this commit. **Approve** needs a proof that others can follow, for example the number and result of a test run. It is stored as text. Software Factory does not run the tests or check the proof.
4. **Revise** and **Stop** end this version with a reason. Export a changed version to continue.

| Account | Can read | Can decide |
|---|---|---|
| Administrator | All orders | Orders written by others |
| Operator | Own projects | Orders written by others in own projects |
| Developer, viewer | Own projects | No |

The author is the account that exported the version first. If that entry is missing in the audit log, no decision is possible. The same independent person may decide both stages.

## When a decision is refused

Commit, session, card and order are checked again when you save. A new commit, an archived card, an open predecessor or a missing folder blocks the decision. If two people decide at the same time, only the first decision counts. **Reload** shows the current state.

**Decision-making process** lists earlier versions with commit, checksum, account, UTC time, reason and proof. The board backup contains this history.

An approval only covers the order in this board. It does not start a worker, approve anything on GitHub or merge. Decisions about pilots are under **Projects → Pilots**.
