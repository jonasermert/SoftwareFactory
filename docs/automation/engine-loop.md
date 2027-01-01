# Check desktop restarts

Run the following command at the factory root after resolving the workspace dependencies.

```sh
dart run tools/release/engine_loop.dart --cycles 5
```

By default each cycle launches the Dart desktop server from this checkout. Pass `--server PATH` for a compiled `factory_server` or `--engine PATH` for a standalone desktop executable such as an installed compatibility engine. Use only a trusted binary. The two options are mutually exclusive.

The probe creates a temporary profile and an administrator with a random password. On the first start it creates one card and a backup. Each new process logs in and reads the saved card through a private pipe. The final process checks the backup using its name and digest. An independent Shelf listener on an ephemeral IPv4 loopback port then authenticates and reads the same profile through the web API. The probe compares the complete card, including a Unicode description, two checklist states and the original creation, edit and comment events. The trial must return the original filename, digest, one task and one comment. The temporary profile is removed after the check.

After the first shutdown the probe inserts a synthetic in-flight run in that temporary profile. One check has finished and a second has no result. Each subsequent desktop session and the independent web session must agree on the interrupted job, the close action, the exported commit and completed step, and the open gap in the timeline. The event cursor must stay stable across reopens. This exercises startup recovery without approving work or starting a worker. It does not simulate a power loss.

Choose 2 to 100 cycles. The JSON result contains `cycles`, the per-process durations in `elapsedMs`, `tasks`, `backupVerified` and `interruptedRunVerified`. The probe does not open a window or use the operator's board. Check graphical behavior separately.
