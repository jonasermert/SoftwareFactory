# Repair suggestions and Flutter Bench

Both are under **Projects → Monitoring**. Repair suggestions work with your connected folder. Flutter Bench shows published results of AI coding agents.

## Use a repair suggestion

1. Open **Examinations & Packages**, choose a failed run and select **Checking for repairs** in the [diagnosis](diagnostics.md).
2. Read the lines around the error. **Changes since …** compares the file with the commit of the last successful check. If that run had local changes, the tested file may differ from the commit.
3. Compare the red and green line. In test files, check that the change does not just hide the error. Closing discards the suggestion.
4. **Apply and check** replaces the line and starts the full analysis or test suite, even if the error came from a single test. If the check cannot start, the change stays and you can start it yourself.
5. To undo, choose **Reset**. This is blocked if the branch, commit or file has changed. Use your editor then.

![Example of a proposed fix in demomeals](../previews/repair.png)

Suggestions are either the earlier version of the line or a small fix for a known Dart message, such as an unneeded `new`, `const`, `this.` or `!`, or a missing semicolon. They do not know what you intended. If nothing fits, you only see the source.

### Access and data

- You need administrator rights, a connected folder and [permission to run checks](../projects/project-overview.md#allow-flutter-checks). On the web, the browser shows source code from the server.
- The file is compared again right before the change. Save open files in your editor first. No commit is created.
- Files may have up to 256 KiB and 4,000 lines and must not be links. The faulty line may have 1,200 characters. The comparison stops after 12,000.
- `repairs.sqlite3` in the profile stores up to 20 undo steps per project with the original line. Protect it like source code. The board backup does not contain it.

## Flutter Bench

Open **Flutter Bench** in monitoring. Search for an agent such as `Astra`, or sort by cost or reliability.

![Comparison of agents and models with costs and token consumption](../previews/flutter-bench.png)

| Value | Meaning |
|---|---|
| Pass@5 | Share of tasks solved at least once in five attempts |
| Pass^5 | Share of tasks solved in all five attempts |
| Result | Average of 65 % function and 35 % code quality with a 95 % confidence interval |
| Tokens and cost | Average for the whole suite in US dollars |

The table is a copy of the [official ranking](https://flutter.dev/flutterbench) from 18 December 2026 with 22 configurations and 14 tasks. Buttons open the current ranking and the [method](https://flutter.dev/flutterbench/methodology). The [announcement](https://flutter.dev/blog/introducing-flutter-bench) explains why the tasks stay private.

Software Factory sends no project code there and gives your projects no official score.
