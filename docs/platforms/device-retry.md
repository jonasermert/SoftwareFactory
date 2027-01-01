# Retry one device combination

Reserve an approved test device in phase 76. In phase 77 preview the matrix and request a run for the tracked test and target screen size. The request belongs to a single project, checkout commit, device and run ID. Keep the local serial number off the dashboard.

Use a trusted, clean checkout at the requested commit. The following command runs project code on the selected device. Only run it on an explicitly approved isolated test device.

```sh
dart run packages/factory_cli/bin/factory.dart device run request.json ../my_app --approved-isolated-test-device "$DEVICE"
```

Import the resulting JSON for that request with the requesting account.

## After a disconnect

1. Stop local execution. Changing dashboard state cannot stop an external process.
2. Cancel the outstanding request or release the reservation. Releasing it cancels pending requests for this device within the project, even after switching commits. The old run ID stays in the history.
3. Refresh the device status. After an offline or unauthorized report, release the reservation and have an administrator confirm cleanup on the ready device.
4. Reserve the device again. Request only the missing combination and export its new request. An old result must be refused even if the device, commit and account are identical.

Successful combinations for the same commit remain recorded. A cancelled attempt cannot complete the matrix.
