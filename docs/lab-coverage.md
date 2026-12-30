# Mode test operation 221–500

In the dashboard, these areas are under **Tasks → Approval center → Operations**. Turn on **Show experiments and evidence** or search for the area by name.

The 28 Modules provide tools for phases 221–500 of the [earlier plan](closeout/README.md), which ended on 20 December 2026. The table separates the built-in part from a pending sample per block. Further acceptance criteria are included in the respective issues. The references in the PRs do not close issues.

## Entry

The remaining modules complement the joint test operation independently of each other. Web and Windows use the already existing cards in the release center. The Dart CLI and Flutter views use the shared report evaluators.

```sh
dart run packages/factory_cli/bin/factory.dart lab 500 --example > review.json
dart run packages/factory_cli/bin/factory.dart lab 500 review.json
(cd extensions/factory_reports && dart test test/lab_test.dart test/lab_edges_test.dart)
```

The first line writes a synthetic example. Replace the values with cleaned data before using the report as a project document. The interface displays the saved results for everyone with project access. Operation and data management

## Evidence 208–500

Opening **Operations → Evidence 208–500**. The project needs a linked checkout. Enter the phase number, test environment, a cleaned up document reference and actual observation. The Factory binds the submission to account, time and commit. She doesn't call the left.

A second person with their own operator or administrator account compares receipt and issue. It can substantiate the proof or return it for rework. A return allows a new version. The course contains up to ten versions per phase. The project overview only counts confirmed submissions for the current commit within 30 Days. Even with full coverage, no automatic release takes place. Different accounts alone do not prove personal independence.

### Phase 501 · Risk-weighted exposure amount

Under **Evidence 208–500** shows the card the first five open tests. The JSON file of the evidence summary contains `priorities` all open phases with topic, status, priority and reason. The order is a work aid for the review.

| Rang | Criterion |
|---|---|
| P1 | Rework in any area or open evidence of terminal, migration, offline matching, supply chain, worker, isolation, distribution, restoration and overall acceptance |
| P2 | Other evidence with incorrect commit or outside the time window |
| P3 | Other missing or yet to be confirmed evidence |

Within a rank, the order of rework applies, other commit, expired, open, pending review. If the phase number is identical, the smaller phase number comes first. Confirmed, current evidence is omitted. Without a linked checkout, no proof can be considered as current. The classification is based on the topic block and the check status. Project-specific damages and probabilities must be assessed separately by the team.

## Modules and open work

| Phases | Topic | Function | To be examined |
|---|---|---|---|
| 221–230 | Architecture and Features | Check layers, import cycles and dart sources | Compare Analyzer and Real Project Structure |
| 231–240 | Navigation and Deep Links | Compare routes, parameters and forwardings | Open links to target devices |
| 241–250 | Design system and components | Resolve design values and derive CSS | Compare Flutter and browser display |
| 251–260 | Accessibility in everyday life | Check contrast, focus order and target values | TalkBack and VoiceOver |
| 261–270 | Internationalisation | Compare placeholders and create pseudotext | Check layouts with real translations |
| 271–280 | Data management and migration | Migrating SQLite sample scheme and provoking abandonment | Checking the product data model and restart |
| 281–290 | Offline operation and synchronisation | Outbox, simulating conflicts and repetition | Synchronize two real clients |
| 291–300 | API contracts and test servers | Check API differences and launch local HTTP test servers | Flutter client against the contract test |
| 301–310 | Test strategy and test data | Assign tests and split runtimes | Calibrate test selection for real changes |
| 311–320 | Visual testing | Compare pixel values and masks | Record reference images on defined devices |
| 321–330 | Performance and resources | Evaluate frame times and resource values | Perform measurements under reproducible load |
| 331–340 | Android development | Compare manifest and check local AAB with bundletool | Perform device installation and upgrade |
| 341–350 | iOS and macOS | Read Mac inventory and archive | Check simulator and signed device builds |
| 351–360 | Web and desktop | Check subpaths and temporary file dialogs | Playing through browser and Windows installation |
| 361–370 | Devices and platform channels | Simulate channels, streams and permissions | Checking native counterparts and hardware |
| 371–380 | Package maintenance in Monorepo | Prepare package graph and temporary SDK copy | Test resolution and generator with suitable SDK |
| 381–390 | Documentation and package quality | Identify documentation gaps and version proposals | Check Examples and Publish-Dry-Run |
| 391–400 | Supply chain and project protection | Create inventory and compare Ed25519 signature | independently confirm key allocation |
| 401–410 | Orders from product goals | Test cases and effects derived from requirements | Check acceptance criteria with the client |
| 411–420 | Worker and agent control | Modeling roles, context and control points | Runner borders independently enforced |
| 421–430 | Isolated development environments | Local commit clones and apply patches in isolation | Checking container limits and second host |
| 431–440 | GitHub and cooperation | Compare drafts and derive PR order | Confirm remote status and real checks |
| 441–450 | Build and distribution | Record artifacts in ZIP by checksum | Remove build and installation |
| 451–460 | Store preparation | Compare metadata and bundle store files | Check store specifications and release |
| 461–470 | Operation and error diagnosis | Compare error groups and session numbers from exports | Validate Symbolization with Real Debug Data |
| 471–480 | Team and project portfolio | Calculate capacity, buffer and critical path | Reconcile permissions and team data |
| 481–490 | Factory operation and restoration | Backup SQLite Profile to New Folders and Check Integrity | Restart on replacement host |
| [491–500](../scripts/extensions/lab/b491.py) | Total and reference projects | Evaluate evidence for each topic block and commit | Implement reference projects and independently approve |

## Local adapters

The JSON cards process input. File system, SDK and Git helpers are separate Python calls on the respective host. Use only trusted local projects and tools. Temporary copies are not a security border. Specifically, dart tests and generators can execute project code. The following examples require the respective modules.

```python
from scripts.extensions.lab.b331 import checkout, validate_bundle
from scripts.extensions.lab.b341 import mac_inventory
from scripts.extensions.lab.b371 import local_run

# Android with Java and a locally tested bundletool version
print(checkout("demo/android"))
print(validate_bundle("tools/bundletool.jar", "demo/app.aab"))

# macOS with Xcode
print(mac_inventory())

# Pure Dart package with local SDK
print(local_run("demo_package", "/opt/dart-sdk/bin/dart", "minimum"))
```

The package helper also supports `generate`, `docs`, `snippets`, `example` and `dry`. Prepare a Dart project before running `snippets`. The `dry` command runs only `dart pub publish --dry-run`. Output may include local paths.

## Decision proposal for phase 500

The object `evidence` Use the starting number of each of the 30 Blocks of 208 until 491 as a key. The first block has three phases, all ten more. Each entry contains the verified phase numbers, project, commit, date, receipt, responsible and verifier, and known limitations. The report highlights missing phases, deviating commits, old or future evidence, same names and unexplained limitations. Even if the information is complete, the decision remains open.

The evaluation checks the entered information. It does not authenticate people, does not open any document links and does not authorize extradition. An independent person must compare the data and the actual results.
