# Practice manual

Seven exercises for a new installation. Use a fresh test profile, separate accounts and made-up data. A second person notes time, help needed and result under **Tasks → Approval center → Operations → 99**. Write down who solves a problem and when you try again. The notes do not approve a release.

## 1 · Install

Follow the [local setup](../infrastructure/portable/README.md) or the [Windows guide](platforms/windows.md). Open the system status and check API and board. Note version and operating system. Create a card, restart and open it again. If it is gone, stop and check the profile folder.

## 2 · Permissions

Create accounts for administration, implementation and review. Give the implementation account only the test project. Sign in with each one. Other projects must be invisible and administrator actions refused. If not, disable the account and check its rights.

## 3 · Second computer

Follow [Operations](operations.md#use-a-second-computer) with the test project and check the last contact. Stop the computer before planning. It must be shown as missing. Keep connection codes out of your notes.

## 4 · Blocked order

Create a [work order](projects/work-orders.md) with a criterion you can test and look at its [plan](projects/order-plan.md). Try to queue it without approval. No run may start. Then have the specification approved by someone else, start the computer and queue exactly one run.

## 5 · Review

Compare commit, order and result in the [Approval center](projects/approvals.md). Let the second person ask for a change. Export a new version. The old decision must not count for it.

## 6 · Failure

Run `factory recovery-drill`. All four examples must return exactly one card without approval. A stopped computer leaves an interrupted run that a person has to check. Compare the times with area 95 and record a deviation as an internal incident in area 92. Leave the public report empty.

## 7 · Backup and restart

Create a board backup and copy the stopped test profile to a protected folder. Test in area 94 which tables can be copied. The export contains a new profile in the folder `profile`. Create a new administrator there and connect computers and folders after checking it. Protect the other JSON files.

Start another test profile without a second computer and [restore the backup](projects/board-backups.md#restore-a-board-offline). Compare number, title, checksum and status of the card and check the queue. Then stop it and open the unchanged original. Never let both process the same order. Note the restored version and the time.
