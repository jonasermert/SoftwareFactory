# Profile sample without live import

Use a trusted, closed board backup and its separately stored SHA-256 digest on a test host. The optional live board opens read-only.

```sh
dart run packages/factory_cli/bin/factory.dart profile-drill backup.sqlite3 "$DIGEST" --live board.sqlite3
```

The current store only opens a temporary copy. The output lists both schema versions and the duration until the checked reopening. unchanged compares the selected columns of tasks, events, orders and decisions. missingFromBackup counts different or new data sets of the optional comparison profile per table. Without comparison, this value remains unknown. Measurement excludes the start of devices and clients.

For phase 485 the counters determined can be compared with the target stock. Phase 487 Shows how to deal with delayed deliveries. Local regression starts a second process for this.

Use `dart run packages/factory_cli/bin/factory.dart order-sizes board.sqlite3` for coarse load planning. Only the latest version of each order contributes its size in bytes. Buckets with fewer than five documents are suppressed.
