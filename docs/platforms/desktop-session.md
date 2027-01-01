# Compare desktop sessions

Use a synthetic file with a Unicode name and record its SHA-256 digest. Check out the same commit on each test host. Open the file, cancel the save dialog and record your observations in `plan.json`.

Set `commit` to the 40-character lowercase revision. Record `portal`, `reopen`, `focus`, `shortcut`, `unicodeDrop` and `resume` as true, false or null. Omit an observation or use null if untested. For a successful Unicode drop include the observed filename and extension in `droppedName`. Keep that local plan private.

```sh
dart run packages/factory_cli/bin/factory.dart desktop-session observe "$FILE" "$SHA" plan.json > result.json
dart run packages/factory_cli/bin/factory.dart desktop-session compare wayland.json x11.json macos.json
```

Run the first command once per host. Use the resulting files for the comparison. Linux requires the configured session type and its corresponding display. An XWayland display in a Wayland session still counts as Wayland. The observer checks the file digest after cancellation and compares Unicode names using NFC normalization. The exported result omits the filename and path.

The comparison lists missing sessions and disagreements between Wayland and X11. It rejects duplicate profiles and mismatched builds or fixtures. The report cannot approve a release.
