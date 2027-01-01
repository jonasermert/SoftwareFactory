# Restart test

From `packages/factory_server`, run `dart test test/automation/runner_journal_test.dart test/board/orders_test.dart`. The sample uses only temporary data.

The first audit secures the Board with two tasks and, after a restoration, checks the validity of the decisions. The separate runner journal is preserved. Only the expired reservation will be reassigned. Late delivery must remain in quarantine.

The second check transfers an order to a separate profile. Meetings, ties and active presentations are not broadcast. The test modifies an export, then removes it and interrupts another import.

In the test operation of Web and Windows enter phase 94 profile overview, phase 486 the reconciliation of open receipts and phase 497 the comparison of cards and feedback from.
