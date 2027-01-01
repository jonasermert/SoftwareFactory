# Create your first work order

[Setup check](setup-check.md) · [Work orders](work-orders.md)

Try the board with a separate profile. It contains two example cards and leaves your normal profile untouched.

## Start the example profile

You need a checkout and the Flutter SDK. The target folder must not exist yet.

```sh
dart run packages/factory_cli/bin/factory.dart first-run ../factory-demo
export FACTORY_STATE="$PWD/../factory-demo"
export FACTORY_RUNS="$FACTORY_STATE/runs"
sh start.sh
```

In PowerShell, set the variables and start the server like this:

```powershell
$env:FACTORY_STATE = (Resolve-Path ../factory-demo).Path
$env:FACTORY_RUNS = Join-Path $env:FACTORY_STATE runs
dart run tools/start.dart
```

The profile has its own board and reports. Variables for GitHub, local tools and connected folders still apply. Remove them for an isolated trial.

## Walk through it

1. Open the dashboard and [sign in with GitHub](github-login.md).
2. Choose **Check setup** on the overview. It tells you if Git or Flutter is missing.
3. Open **Tasks** and one of the example cards. Close the browser, sign in again and check that the overview still leads to your next step.
4. Choose **Work order** on the card. Enter an issue number, goal, scope, acceptance criteria, limits and tests. Then choose **Preview check** and **Export JSON**.

After the first saved version, the hint on the overview disappears. Entries that you did not export are lost when you close the dialog.

Delete the `factory-demo` folder when you are done and unset both variables.
