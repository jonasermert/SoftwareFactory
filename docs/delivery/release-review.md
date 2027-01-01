# Examining a decision for a candidate

The local audit compares an existing decision report with the explicit commit SHA. It does not run tests and does not change GitHub or stores. The closed project board can still contain technical gaps.

```sh
dart run packages/factory_cli/bin/factory.dart release-review candidate.json --commit "$(git rev-parse HEAD)"
```

The following template shows a deferred decision with a missing Windows sample. Replace both commit values with the tested commit. Replace all other information with real observations.

```json
{
  "schema": "factory.candidate.v1",
  "commit": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
  "decision": "rework",
  "owner": "operator",
  "reviewer": "review",
  "reviewReference": "review-1",
  "rationale": "Windows-Probe missing",
  "installationGuide": "install@1",
  "operationsGuide": "ops@1",
  "required": ["web", "windows"],
  "phase500": {"sample": "notes", "workMinutes": 20, "waitMinutes": 5, "reworkMinutes": 4},
  "current": {"sample": "notes", "workMinutes": 16, "waitMinutes": 4, "reworkMinutes": 8},
  "platforms": {
    "web": {
      "commit": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      "mode": "simulation",
      "passed": true,
      "reference": "example",
      "limits": "Synthetic data",
      "rollback": "previous",
      "rollbackTested": false,
      "checkedAt": "2026-12-20T08:00:00Z",
      "validUntil": "2026-12-21T08:00:00Z",
      "risks": [{"reference": "risk-1", "owner": "ops", "state": "open"}]
    }
  }
}
```

The differences relate to the same sample. Positive minutes mean more effort. If a value is missing, the comparison remains empty. A risk is only considered to be solved with documented jurisdiction, reference and the resolved state. The validity period is taken from the test report.

Code 2 Shows an incorrect input structure or another candidate. Code 1 means missing evidence or a decision for rework or stop. Code 0 means exclusively that the data provided are compatible with the registered decision release. The application does not authenticate any persons and does not check external evidence. Actual release requires a human decision.

## Overall test operation decision

In web and desktop, link the project and **General decision** Open. Insert the proposal in the above format. The application reads the commit from the linked checkout. It takes over author and cross-check from the registered accounts and ignores the provided names.

- For installationGuide and operationsGuide specify two different markdown files contained in the commit, such as README.md and docs/projects/setup-check.md. The application checks path, file type and content hash. The reviewer reads both versions and records the result in the review.
- The required list includes all intended objectives. For each destination, the limits, a dated test document, the tested return route and all risks. As the owner of a risk, an active project account with operator or admin rights is necessary. Open risks and missing target platforms block the release.
- phase500 and current must indicate the same sample. The view shows the change of working, waiting and reworking time in minutes. The values come from the report. In the absence of a comparison basis, no savings are assumed.
- Without criteria, the Board checks all 822 Criteria covered by phase 990, including terminal and templates. For a narrower scope, a list of phase numbers as criteria and a justification as scopeReason angeben. The excluded phases remain visible in the export. A release requires at least one test point per area of 44–100 and 208–500 About the three packages 501–600 up to the remaining four areas 601–700, 701–800, 801–900 and 901–990.
- The dress rehearsal from PR 1293 Requires independent confirmation for the same commit. If the entry is missing, the release remains blocked. Phaseal evidence and dressings shall be valid at the most 30 Days. Submit a new proposal for new test data.

```mermaid
flowchart TD
    A[Proposal] --> B[Verify evidence for the commit]
    B --> C[Second account reviews recommendation]
    C --> D{Complete and confirmed?}
    D -->|Yes| E[Admin decides]
    D -->|No| F[Rework or stop]
    B --> F
    E --> F
    E --> G[Record approval]
    F --> H[Archive log]
    G --> H
```

The admin can also document rework or stop before the cross-check. A positive decision requires a confirmed recommendation and a different account than the cross-checking. In the case of a new commit or amended document, the earlier decision remains in the archive. The interface shows the ten most recently completed protocols. The application does not publish anything.
