# Reference projects for the phases 502 until 506

`demoexpenses` and `demologs` are placeholders. Replace their repository and commit in [config/reference-projects.json](../../config/reference-projects.json) with your own Flutter projects before running these checks.

[Earlier plan, phases 501–600](../closeout/501-600.md) · [Assignment](../../config/reference-projects.json) · [Project register](../../config/projects.yaml)

Serving as first app [demoexpenses on the Detained Commit](https://github.com/sample_apps/demoexpenses/tree/af1019d2ed103e34d8afdb0c556ec624f35b2a57). Synthetic ledger data is provided for the test. Firebase registration, production data and signing remain outside.

## Local check

```sh
dart packages/factory_cli/bin/factory.dart reference plan
dart packages/factory_cli/bin/factory.dart reference plan --plan config/reference-projects.json --app ../demoexpenses
```

The first call reports open information and leaves the checkout unchecked. The second compares the registered origin, Flutter Manifesto, HEAD and local changes with the specifications. The test uses the existing checkout inspector. It does not download anything, does not change a branch and does not start an app code. Ignored files and submodules are excluded from the change comparison.

## Complete assignment

For `app`, `package`, `monorepo` and `windows` Each of its own project keys under `project` and a responsible abbreviation under `owner` angeben. In `fixture` includes a short name of the test data set. `dataset` either `synthetic` or `approved`. In the second case, it is necessary `approval` a reference to the release granted. Do not enter test data, secrets or contact details. Private allocations outside the repository with `--plan` handed over.

Exit code 0 means complete formal details and a suitable app checkout. 1 Reports gaps or missing or. Different checkout. 2 stands for an unreadable or invalid plan, an invalid app configuration, or an unidentifiable checkout.

The responsibilities, the release of candidates and the second host are open. The verification does not confirm identities, releases, SDKs or test results. `release` remains leer.

## Package mirrors and other candidates

```sh
dart packages/factory_cli/bin/factory.dart reference sources ../mirror
dart packages/factory_cli/bin/factory.dart reference sources ../mirror --offline
```

The first call loads the unchanged archive for path 1.9.1 by pub.dev if required. The second only checks the local copy. Both use the SHA-256-Value from the [Lock file](https://github.com/sample_apps/demologs/blob/ca369984a6f9f2201d9e287a99c4cdc6eb98b734/pubspec.lock). A different archive remains for investigation. The archive is not unpacked or checked into the repository. The destination must support hard links.

The approved SHA-256 for `path-1.9.1.tar.gz` is `75cca69d1490965be98c73ceaea117e8a04dd21217b37b292c9ddbec0d955bc5`. For an isolated regression, set `FACTORY_REFERENCE_MIRROR` to the absolute archive directory and run `dart run test:test test/release/reference_archive_test.dart` in `packages/factory_server`. The test corrupts a temporary copy and checks that the original remains usable.

In [Flutter package repository](https://github.com/flutter/packages/tree/5fa8b138eada4b567a562e75262a6a6b2cdcbc46/packages/url_launcher) use url_launcher_web and url_launcher_windows beide url_launcher_platform_interface. The structural check reads the defined Git objects. A local dependency resolution shall be checked separately.

For the [demologs sample](https://github.com/sample_apps/demologs/tree/ca369984a6f9f2201d9e287a99c4cdc6eb98b734) disconnect the network under Windows, a UTF-8-File with the lines `INFO start` and `ERROR demo` import and after `demo` Search. Exactly one hit must appear. The Windows entry alone does not yet occupy this process.

## Measurements on two hosts (507–510)

Use the same factory version and the same sources on both computers. The folders point to the roots of the three Git repositories, the packet mirror and the Flutter SDK. For responsibilities, a local copy of the plan with four abbreviations on `--plan` angeben. Without this information, the report contains open points.

```sh
dart packages/factory_cli/bin/factory.dart reference capture --host a --sdk ../flutter --app ../demoexpenses --package ../mirror --monorepo ../packages --windows ../demologs --out ../a.json
```

The file a.json transfer to the second computer and adjust the local paths there.

```sh
dart packages/factory_cli/bin/factory.dart reference capture --host b --sdk ../flutter --app ../demoexpenses --package ../mirror --monorepo ../packages --windows ../demologs --baseline ../a.json --out ../b.json
```

The measurement time in microseconds applies only to the source test. The SDK check reads Flutter metadata and checks the presence of the start files. It does not start programs from the SDK. The app check takes local changes into account, the two other git checks read the commit. Windows Pilot keeps any other host locked.

Exit code 1 identifies open data, blockers on one of the hosts or different sources, test records or SDKs. Differences in operating system, architecture, Python and runtime serve as a classification. Exit code 2 Reports input or file error. Existing reports are not overwritten. Comparison reports contain the registered abbreviations and belong to the private work area. Host abbreviations are self-reporting. The measurement does not prove two physical devices nor a successful Flutter test.
