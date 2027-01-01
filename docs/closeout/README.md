# Project closeout

[Software Factory](../../README.md) · [Issue register](issues.csv)

On 20 December 2026 the team stopped scheduling further work for this development cycle. The decision did not authorize production deployment or store publication.

After PRs 1280 through 1285 were merged, the reviewed revision had 796 outstanding issues. Evidence supported completing 18 objectives. The remaining 778 were taken out of the plan without claiming full implementation or acceptance. Earlier decisions and existing code remain in the repository.

| Area | Done | No further planning | Total |
|---|---:|---:|---:|
| [44–100 · Operation and platform acceptance](44-100.md) | 0 | 39 | 39 |
| [221–300 · Architecture and data](221-300.md) | 0 | 80 | 80 |
| [301–400 · Testing, Platforms and Supply Chain](301-400.md) | 0 | 100 | 100 |
| [401–500 · Contracts and operations](401-500.md) | 0 | 100 | 100 |
| [501–600 · Project uptake and daily development](501-600.md) | 18 | 59 | 77 |
| [601–700 · Architecture and user experience](601-700.md) | 0 | 100 | 100 |
| [701–800 · Automated quality and equipment](701-800.md) | 0 | 100 | 100 |
| [801–900 · Order management and supply chain](801-900.md) | 0 | 100 | 100 |
| [901–1000 · Restart and overall decision](901-1000.md) | 0 | 100 | 100 |
| **Total** | **18** | **778** | **796** |

## Technically completed sub-targets

| Reference | Result and limit | Evidence |
|---|---|---|
| 551, 552, 560 | Check origin and predecessors, issue a separate return folder. The initial project remains unchanged. | PR 1283 · Tests since removed |
| 571–575, 577–578 | Check mandatory fields and allowed endpoints, static Android flavors and shared iOS schemes, derive web base path and report icon checksums and endpoint changes. No equipment installation. | PR 1281 · Tests since removed |
| 581–587, 590 | Bundle file changes, remove generated files, select packages and tests, compare status and branch, measure time to plan output. The real Flutter version remains separate. | PR 1282 · Tests since removed |

All three groups ran again on Linux with Python 3.12.16. All 10 local tests passed. In the Git sample, two rapid changes generated a plan for the affected test. The branch change on the same commit triggered the full selection. The measured 511 and 516 ms are individual values from the Pilot acceptance.

## What remains open

| Area | Example of missing proof |
|---|---|
| Operations | Installation and recovery on real Windows hardware, Raspberry Pi and AMD64 |
| Development | Widget runs before and after a template migration, real process trees and independent view |
| Quality | Real devices, barrier-free operation and cross-platform comparison runs |
| Delivery | Candidate-bound receipts, signature verification and proven return routes per platform |
| General decision | Independent dress rehearsal, current operating data and an explicit human release |

Each of the nine reports lists the original issue and closure reason. For items 501 through 1000, the shared acceptance test precedes each group of ten. To resume an item, collect the following evidence.

1. Linking the initial status and verifiable change.
2. Check positive case and error limit when making changes to the test operation Web and Windows.
3. Commit, environment and documentary evidence. Disclosure of missing equipment or clearances.

## Independent verification of status

CSV notes expected reason for closing per issue. The check compares it with a separate GitHub query. The following example reads the stand and does not change issues.

```sh
gh issue list --repo jonasermert/softwarefactory --state all --limit 2000 --json number,title,state,stateReason > /tmp/softwarefactory-issues.json
factory verify-closeout /tmp/softwarefactory-issues.json
```

The report lists missing issues, mismatched closure reasons, unexpected numbering and work that remains open. Exit code 1 indicates a mismatch and 2 indicates invalid data. Repeat the query if the export is incomplete.

## Resuming work

Open the appropriate entry in the partial report and reuse the linked GitHub process. Before a new acceptance, record the current commit, the affected target system and the missing observation. An earlier `not_planned` is not a test result. The [evidence overview](../delivery/evidence-overview.md) and the [candidate review](../delivery/release-review.md) support this.
