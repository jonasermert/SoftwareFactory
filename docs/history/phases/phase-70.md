# Phase 70 · Distributed tests in case of failures safely continue

Under **Tasks → Approval center → Operations → Restarting** Check the last confirmed action and open decisions. The [guide](../../operations.md) describes the device with two profiles.

## After an interruption

- Run `factory node upload PROJECT NODE PORT --run ID` with the original private `FACTORY_STATE` directory and the same loopback tunnel. The Dart client reads the existing credentials, lease and SQLite outbox, including rows created by the Python client. It skips confirmed IDs and retries missing confirmations without starting another check. Keep these files private and together.
- The termination request is transmitted at the next step. A later incoming result or an expired start remains locked. Before a takeover, the existing release and commit must still vote.
- If there is no final result, check the process on the test computer. Only after the established standstill with `factory node stopped PROJECT NODE PORT --run ID` Send a reasoned confirmation. This information is a human confirmation, not an automatic process check.
- An admin or operator can then reasonably complete or precisely line up a new order. The new order needs its own start. Without confirmed standstill or result, the lock remains.

## Testing and integration

Tested with separate local profiles via Loopback, own Git checkout, interrupted confirmation, re-upload, late result, one-time budget booking and revocation. No physical multi-computer inspection. Web tests check all 19 Areas on a narrow screen. The documentation summarizes the phases 52–70 zusammen.

Local runs · 324 Python-Tests, 122 Flutter tests and each 28 Browser checks in Chromium, Firefox and WebKit passed. After the last adjustment to the computer confirmation, all 28 Phase tests 52–70 again successfully executed.
