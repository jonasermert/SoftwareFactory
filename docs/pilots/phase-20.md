# Acceptance protocol · Regression tests

**18. December 2026 · Two specifications open, no clearance granted.**

The [Manifest](../../campaigns/regression-pilot.yaml) bindet beide Schritte an getrennte Repositories. The order is an organizational release. The app does not import a new package. The speculative campaign layout-inspection is a separate example.

## Starting position checked

| Project | Tested basis | Order | Spec-SHA |
|---|---|---|---|
| DemoButton | master | Issue 3 · Draft 4 | `6f644c7dcfcc06fee6b022be543937e49461c564` |
| DemoExpenses | main | Issue 4 · Draft 5 | `d8db4ffe0e835083b690315fc3697d6a90d252f2` |

### Was local lief

- **Package** · The existing test extends the depth of 1 Unlimited. In a temporary copy, the reverse direction was also tested. With unchanged child disappears after the change 1 the framework for (15, 50). At depth 0 The framework also disappears (10, 50). The external frame remains. Nine existing package tests, one sample test and the additional test passed.
- **App** · Seven Tests from finance_totals_test.dart, widget_test.dart and expensee_test.dart passed. In the temporarily extended suite, the number of MemoryLedger entries remained 1,234 unchanged. After correction to 1,23 Then came a booking about 123 Cent.
- **Environment** · Linux x86_64, Flutter 3.50.3 and Dart 3.14.3, Dependencies from the local cache. The tests were run on selected original files. For the app, a reduced test manifest with Flutter was, flutter_test and material_ui were used. Firebase, equipment and full production builds were not part of the trial run. Costs unknown.
- **GitHub-Abgleich** · Issue, Draft, Branch and Spec file read over GitHub connection. The local gh-CLI was not registered. For the local run, the read data was reproduced in the format of the CLI. The complete positive removal route was tested exclusively with synthetic test data. The isolated test runs are not releases for the later PR heads.

## Operation

The [Initial equipment](../../README.md) Copies the manifest `.factory/pilot/plan.yaml`. The following steps require the same local database for CLI and server. Only one campaign is visible at the same time. A new call replaces the snapshot and receives the logged decisions. The CLI needs a GitHub application with read rights to issues, PRs and content of both goals.

1. `factory campaign refresh .factory/pilot/plan.yaml`. In the dashboard **Projects → Pilots → Loading stand** Selection. Only users with access to both projects will see the chain. Operator and administrator can decide with justification. All admitted readers see the justifications. Do not enter confidential content.
2. Issue, Base, Branch, desired test and complete Spec-SHA comparison. Only if the specification is unchanged on the current PR head, it can be released. An amended specification requires an updated manifest and re-check. Not derive sharing from a chat or test.
3. Once approved, implement the test on the existing branch. Specification file and own line `Refs #NUMMER` Keep in the PR text. Push the new commit and open the PR for review. No further call from stage for the existing branches.
4. From the factory root, run the full check on the clean PR checkout. Only perform the shared step and adjust the paths to the actual checkouts.

```bash
factory run demobutton ../demobutton > .factory/pilot/demobutton.json
# Only after acceptance of the predecessor and release of the second spec
factory run demoexpenses ../demoexpenses > .factory/pilot/demoexpenses.json
```

5. Get an independent review for the current Head-SHA. The audit controls project, repository, SHA, all mandatory orders, exit codes and Flutter cover. Refresh again and **Loading stand** Execution. Over **Decision-making** Release, return for revision or stop implementation. An outdated revision is rejected. A new head-SHA or amended report requires a new acceptance.
6. Only after local acceptance will you manually integrate the PR on GitHub and repeat refresh. The first integration unlocks the next specification. For the second merge, the timestamp must be after the first. A premature merge cannot be cured by a subsequent local consent.
7. After both integrations `factory campaign evidence .factory/pilot/plan.yaml`. Exit code 2 Means that the proof is still missing. Only with exit code 0 the value `evidence` in `checks.campaign.evidence` the package-bound acceptance file and the status on `passed` setzen.

## Errors and limits

| Display | Check |
|---|---|
| Expired status | The snapshot is valid for one hour. Repeat CLI and reload dashboard. |
| GitHub or report not available | Check gh login, access rights, accessibility and valid JSON. |
| Wrong target | Repository, Base Branch, PR Number and Source Branch Compare with Manifest. |
| Review is missing | Check new head-SHA or change request. Your own review is not enough. |
| Test report missing | Create current run with complete steps in the right checkout. |
| Order injured | Stop integration and clarify the deviation humanely. |

Local decision does not perform GitHub writing actions or a warp job. It does not replace server-side branch rules. The CLI checks the data provided by gh. The local database and system time belong to the trust boundary. Pilot proof is a comparative value, not a signature. The [Release test](../releases/2.0.0-rc.9.md) Requires additional browser, macOS, Raspberry Pi and Warp. Without complete acceptance 2.0.0 Stable open.
