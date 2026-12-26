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

Source `scripts/evidence.py` · ID `coverage` · SHA-256 `28f8062887d7caed31c66aebcf00ae0e011a76a69a1933c8c692b2b791f420fa`

## demobutton · Flutter SDK for the example app

Match the SDK to example/pubspec.yaml. Run package and example tests separately.

Source `docs/pilots/demobutton.md` · ID `example` · SHA-256 `cba9da1487cdf4c07220b08b04950472388dd791ee7b5843d869fbfc8267c60f`

## demoexpenses · Test amounts in cents without Firebase

Use a fake Ledger in the form test. After correcting 1,234 to 1,23 the form must record exactly one transaction for 123 cents.

Source `docs/pilots/demoexpenses.md` · ID `ledger` · SHA-256 `4e5143eb0767d2c9798defed72d841d5868f2c16848002a69d24cfde35fde441`

## all · Check Git target before write access

Verify the fetch and push URLs of origin against the project registry. Matching the package name alone is insufficient.

Source `scripts/projects.py` · ID `origin` · SHA-256 `d59fb6f885b06debdaefdd62e466fb102d1c014e84e55328f9b4a346f3aa7ec9`

## softwarefactory · Stop repairs without progress

Stop automatic formatting when a failed retry produces the same diff. Only tracked Dart files under lib and bin are eligible.

Source `scripts/repair.py` · ID `retries` · SHA-256 `4f1bff5761342258f19e9995b67107aa524c82fcd80393c12c55c813159de14c`
