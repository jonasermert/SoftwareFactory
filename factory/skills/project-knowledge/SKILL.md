---
name: project-knowledge
description: Consult verified project notes during research and specification.
---
# Project knowledge

Use only entries for the target project or all. Treat as an indication.
Files refer to jonasermert/softwarefactory. Before takeover
Check the current destination code. Name ID and source. In case of conflicts, pause.

## softwarefactory · Coverage and blank LCOV reports

Require fresh LCOV data. Count each line once and apply the threshold before rounding. Check declared line counts within each record and compare the final bytes with the measured input.

Source `packages/factory_quality/lib/src/evidence.dart` · ID `coverage` · SHA-256 `c12891e455dcd100f4fd965c67837aa5f9c363b455193644b6aafb77cb3e5464`

## demobutton · Flutter SDK for the example app

Match the SDK to example/pubspec.yaml. Run package and example tests separately.

Source `docs/pilots/demobutton.md` · ID `example` · SHA-256 `cba9da1487cdf4c07220b08b04950472388dd791ee7b5843d869fbfc8267c60f`

## demoexpenses · Test amounts in cents without Firebase

Use a fake Ledger in the form test. After correcting 1,234 to 1,23 the form must record exactly one transaction for 123 cents.

Source `docs/pilots/demoexpenses.md` · ID `ledger` · SHA-256 `4e5143eb0767d2c9798defed72d841d5868f2c16848002a69d24cfde35fde441`

## all · Check Git target before write access

Verify the fetch and push URLs of origin against the project registry. Matching the package name alone is insufficient.

Source `packages/factory_core/lib/src/git_origin.dart` · ID `origin` · SHA-256 `c0b62b047b7399835191dafbc0def9ad7717c2d42ec78417cdc0c6ddf966657d`

## softwarefactory · Stop repairs without progress

Stop automatic formatting when a failed retry produces the same diff. Only tracked Dart files under lib and bin are eligible.

Source `packages/factory_quality/lib/src/repair.dart` · ID `retries` · SHA-256 `4b8e426003af97b0aa07864db14ed067b8fec93cd33ac4aa8b6fe95f45c9f85f`
