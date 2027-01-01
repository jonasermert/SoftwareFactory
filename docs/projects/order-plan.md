# Preview the plan of a work order

Open **Tasks → Work order**, choose a [saved version](work-orders.md) and expand **Test run**. It shows which workers and checks the order would need. Viewers can read it too. Changes to a draft appear after the next export.

Nothing is started. The preview runs no checks, opens no folder and contacts no service. Text from the order is never run as a command, and `approved` is always `false`.

## In the terminal

```bash
factory order plan factory-order-42-v1.json
factory order plan factory-order-42-v1.json --board
```

`--board` also compares the file with the saved version. A successful command only means that a plan was created. Look at `plan.conflicts` and `missingSdks` as well.

## Read the plan

| Field | Meaning |
|---|---|
| `plan.order` | Card, revision, version, commit and checksum of the order |
| `plan.profile` | Key, type and checksum of the current project profile |
| `plan.requestedTests` | The tests from the order, as text |
| `plan.conflicts` | Contradictions in the order |
| `missingSdks` | Tools that are not on the search path of this computer. On the web, this is the server. Versions are not checked. |

Workers come from the [factory configuration](../../factory/factory.yaml). New rules or a changed profile can change the plan of an old order, so compare plans of the same factory version.

## Examples

| Scope | Project | Plan |
|---|---|---|
| `README.md` | demobutton | A writer checks Markdown and links. No SDK needed. |
| `Widget lib/main.dart` | demobutton | Designer and Flutter builder, then tests including `example`. |
| `lib/main.dart` | Dart package | Dart builder with formatting, analysis and tests. |
| Sign-in and permissions | Software Factory | After the tests, a security check before the review. |

Workers are chosen by keywords and file names, so name the files in **Scope**. “Only Markdown” together with `lib/main.dart` is shown as a conflict. If the plan does not fit, export a clearer version.
