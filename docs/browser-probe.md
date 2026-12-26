# Local browser sample for Flutter Web

Use a trusted static build with the base URL `/demo/`. Keep the build directory free of secret files. HTTP requests are resolved by Playwright against local files. The check measures the time to visibility of the selected element and the sum of the local file sizes. Production latency, compression and willingness to interact cannot be derived from this.

```bash
(cd packages/factory_browser && dart run playwright install chromium)
dart run packages/factory_browser/bin/probe.dart build/web baseline --ready flutter-view
sha256sum baseline/report.json
```

Review both PNGs and retain the accepted report digest separately from the transfer, for example in the reviewed change record. On Windows, use `Get-FileHash baseline/report.json -Algorithm SHA256` and lowercase the hexadecimal digest. Transfer the report and both PNG files unchanged to a clean runner with the same browser version, fonts and platform. Supply the previously reviewed value as `APPROVED_SHA256`.

```bash
dart run packages/factory_browser/bin/probe.dart build/web candidate --ready flutter-view \
  --baseline baseline --baseline-sha256 "$APPROVED_SHA256"
```

Exit 0 means the visual checks matched. Exit 1 indicates drift or a page failure. Exit 2 indicates a setup or integrity error. Do not recalculate approval from the transferred folder. The digest binds both screenshots through the same manifest. A comparison without a pin is still supported for local inspection, but cannot detect substitution of the entire baseline. Reviewer authorization is a separate step.

Each run needs a new destination folder outside of the build. The first sample does not yet generate a release. Check if the screenshots show the desired content. Canvas rendering can see the view before the first finished view. A clear readiness token of the app is preferable.

The report includes two screen sizes, six tab steps, horizontal overflow and errors. The comparison sample checks the browser profile and the checksum, marks changed pixels white in the difference images and reports deviations by exit code. Fonts and operating system must remain the same for meaningful comparisons. Install the appropriate Playwright package for Firefox or WebKit and `--browser firefox` or `--browser webkit`. The optional integration test expects the path to the Chromium file in `FACTORY_PROBE_CHROMIUM`.
