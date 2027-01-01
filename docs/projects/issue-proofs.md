# Record evidence for a specific issue

The [operations and device catalogue](../closeout/44-100.md) records the historical criteria for phases 44–100.

1. Link the checkout and record the full commit. For each criterion, an operator or administrator records the environment, observation and a redacted evidence reference. Distinguish hardware, VM and emulation in the [platform report](../platforms/platform-acceptance.md).
2. A second account reviews the observation and explains its decision. Recheck the evidence when the commit or criteria change. Account separation alone cannot prove that two different people participated.
3. Export the card history for the reviewer. Individual cards include the last five versions. Keep private paths, credentials and real customer records out of the report.

## Check the observations locally

For phases 541–1000, the Dart command selects a shared check for a block of ten phases and reports the specific issue for the requested phase. Run it at the workspace root. The first command only prints the expected input shape.

```sh
dart run packages/factory_cli/bin/factory.dart trial 665 --example
dart run packages/factory_cli/bin/factory.dart trial 665 --input observation.json
```

Exit 0 means the supplied conditions passed. Exit 1 lists failed checks. Exit 2 indicates invalid data or an unavailable phase. The command does not create a review, change GitHub or make a release decision. A synthetic example must never be filed as a real observation.

## Rehearse a conflicting edit with a screen reader

For the check with two sessions, use a disposable board and two signed-in sessions on the same commit.

1. In the first session, navigate by keyboard to the task editor and begin editing a synthetic card. In the second session save a different title on that card.
2. In the first session submit the stale edit. Check that the server refuses it with HTTP 409. Record the words actually spoken, where focus moves and whether the newer title survives reloading.
3. Have a second person independently repeat the task. Record platform, browser or desktop version, screen reader, keyboard sequence, expected and actual focus order and any blockers. Keep the two records distinct.
4. Repeat on each requested platform. A Chromium, Firefox or WebKit alert assertion alone cannot establish what TalkBack, VoiceOver or Narrator announces.

The following **negative fixture** deliberately uses one tester, an incomplete sequence, no spoken feedback and one unresolved blocker. Save it as `observation.json` only for testing the validator. Expect exit 1 with all four checks failed and no release decision.

```json
{
  "author": "tester-1",
  "tester": "tester-1",
  "expected": ["Sign in", "Open task", "Conflict alert"],
  "actual": ["Sign in", "Open task"],
  "reader": false,
  "blockers": 1
}
```

For the actual run, use different anonymized identifiers for the two people. Set `reader` only from observed spoken feedback. Attach the detailed record separately. The compact JSON cannot capture every focus or speech defect.
