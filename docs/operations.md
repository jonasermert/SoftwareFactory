# Run checks for approved orders

Open **Tasks → Approval center → Operations**, choose a project and an area. **Refresh status** loads the latest state.

## First local run

1. Connect the project, export a [work order](projects/work-orders.md) and have specification and review [approved](projects/approvals.md) by a second person.
2. Check the limits under **Budgets**. The local Git checks count as five seconds each and cost nothing. The time limit is checked at the start, so a run can take longer.
3. Under **Queue**, add the order and start it. The checks read the commit, the files and whitespace errors. They do not run Flutter tests or the whole plan.
4. **Timeline** shows the steps and the report. After an error, choose the steps under **Repeat**. Every repetition needs its own start.

Administrators and operators control runs of their projects. Limits, connections, computers, files and the release matrix are for administrators. Others can read shared reports.

## Reports

- [Test stability](history/phases/phase-55.md) and [PR quality](history/phases/phase-56.md) use stored measurements. With GitHub access, administrators can read both commits. A new commit needs new results.
- [Campaign](history/phases/phase-57.md), [pilot protocol](history/phases/phase-59.md) and [2.0 Stable](history/phases/phase-60.md) are separate. The pilot log is a dated observation. The matrix uses references you enter.
- [Artifacts](history/phases/phase-58.md), [GitHub Actions](history/phases/phase-61.md), [test matrix](history/phases/phase-62.md), [test environments](history/phases/phase-64.md) and [reproducing errors](history/phases/phase-65.md) can be read locally.

## Use a second computer

One computer runs the dashboard. The second one needs its own `FACTORY_STATE` folder, which is private, and a protected tunnel to the dashboard. Replace project, node name, port and run ID.

1. On the second computer, register the source with `factory projects add PROJECT CHECKOUT`. The commit must already be there.
2. Run `factory node profile`. In the dashboard, register the computer under [Testing machines](history/phases/phase-66.md) and create a one-time code under [Compounds](history/phases/phase-67.md). Run `factory node pair PROJECT NODE PORT` and enter the code. Compare the fingerprint on both sides and confirm it.
3. Run `factory node heartbeat PROJECT NODE PORT` and confirm the reported tools. For more than one slot, add the same `--slots N` to every call. After five minutes without a message, send a new one.
4. Queue the approved run. Under [Allocations](history/phases/phase-68.md), choose system and architecture and allow one computer.
5. Run `factory node claim PROJECT NODE PORT --run ID`, then within two minutes `factory node run PROJECT NODE PORT --run ID`. The [check](history/phases/phase-69.md) works in a local clone. No source code is sent.
6. After a lost connection, start with `factory node upload PROJECT NODE PORT --run ID`. It only sends missing results. If you are not sure whether a run started, follow the [restart rules](history/phases/phase-70.md).

## Keep in mind

Use one dashboard per profile. Finish runs before switching profiles. Restoring a board removes active runs, connections and reservations, so export reports you need. Results on the second computer stay in its profile.

## Practice a rollback

Compare two versions of the engine with [upgrade and return to the previous engine](platforms/windows.md#upgrade-and-return-to-the-previous-engine). The exercise uses temporary profiles. It does not prove that any profile can be downgraded.
