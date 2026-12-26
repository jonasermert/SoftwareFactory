# Degradation of phases 61–99

Opening **Operations → 100** in the factory checkout or start `python -m scripts.extensions.p100 COMMIT FILE.json`. Exit code 1 Means open points. All supporting documents shall be entered manually and checked before the decision is taken. The advertisement does not verify external content. A logged decision does not generate a release.

```json
{
  "phases": {
    "61": {
      "reference": "Report and auditors",
      "commit": "SHA of the candidate",
      "at": 0,
      "passed": false,
      "limitations": "Instrument sample open"
    }
  },
  "base": {
    "commit": "c651833cbee97e72416f2fb2eb86e1860306fc33",
    "profile": "Windows",
    "durationSeconds": 90,
    "successRate": 0.9,
    "manualSteps": 5
  },
  "current": {
    "commit": "SHA of the candidate",
    "profile": "Windows",
    "durationSeconds": 85,
    "successRate": 0.95,
    "manualSteps": 4
  }
}
```

The figures serve as an example. Replace the placeholders with full commit IDs. Carry under `phases` Each phase as its own key. `at` UTC in Unix seconds. A document shall be valid for a maximum of 30 Days and only for the chosen candidate. Missing entries remain open. When importing, the complete current input set is replaced. Decision protocols keep the respective status used.

The difference is candidate minus base for the same profile. Costs need to be incurred `cost` and the same `currency` on both sides. The raw data of the phases 97–99 separately check. If the equipment or handover proof is missing, reset the candidate.

## Pilot documents

For 97, 98 and 99 the respective entry additionally contains an object `pilot`. Name two different persons in it `operator` and `reviewer`. The following mandatory fields contain references to controllable evidence.

| Phase | Additional information |
|---|---|
| 97 | `android` For the real device, `screens` as a list of different screen classes, `regression` and `correction` For the before-and-after comparison |
| 98 | `consumers` as an object with one complete commit per consumer and `rollback` For the relapse sample |
| 99 | `installation`, `blockedOrder` and `recovery` For the handover record |

Missing information keeps the phase open. The shape check can neither confirm the identity of the persons nor real hardware. The verifier compares the data with the exported reports of the phases 97 until 99 from.
