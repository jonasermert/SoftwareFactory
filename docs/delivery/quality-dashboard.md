# Compare the quality of your projects

**Projects → Quality** shows all Flutter projects you can access. The numbers at the top cover all of them. Search and filters change the heat map and the ranking. The arrow on a project opens its values and links to tasks and runs.

## Get a score

1. Choose **Measurement open** and open a project to see which values are missing.
2. As an administrator, choose **Testing and test coverage**. The folder must be connected and [checks must be allowed](../projects/project-overview.md#allow-flutter-checks).
3. Commit your changes, then run **flutter analyze** and **Test coverage**. The second one writes `coverage/lcov.info`. Add `coverage/` to `.gitignore`.
4. Close the dialog. The values reload by themselves. Choose **Reloading quality** after changes from outside.

Without administrator rights, you see values from shared reports and the board, but no local folders or start buttons.

## Score and rank

| Value | Points | Example |
|---|---:|---:|
| Tests passed | 40 | 40 |
| Analysis passed | 30 | 30 |
| Line coverage × 30 | 0–30 | 24 for 80 % |
| **Health score** | **0–100** | **94** |

A failure gives zero points for its part. A project with 94 points can still miss a required coverage of 90 %. **Action needed** shows such cases.

The latest value counts. For a rank, all three values must come from the same commit, be at most 30 days old and have been measured without local changes. Cancelled checks, single tests, timeouts and process errors do not replace a complete result. Projects without comparable values are listed without a rank. Equal scores share one. A new commit has no score until it is checked.

## Technical debt

- Label tasks `tech-debt`, `technical-debt`, `Technische Schulden` or `Technikschulden`. Open ones are counted, up to five are listed, and **Opening up tasks** shows them on the board.
- Errors, warnings and hints come from the stored output of the analysis. Shortened output can miss some.
- After **Checking packages**, the card shows available updates of direct packages.

These numbers help you prioritize. They do not change the score.

## Heat map

Choose 7, 14 or 30 days (UTC). Today is on the right. Point at a day or hold it to see the date and number of checks.

| Day | Meaning |
|---|---|
| Red · × | At least one check failed. |
| Gold · ! | A check was blocked, timed out or could not run. |
| Green · ✓ | All checks passed. |
| Grey | No checks. |

It uses up to 50 local checks per project and the last 100 CLI reports of all projects, so it can cover less than the chosen period. The [Benchmark Center](../testing/benchmark-center.md) keeps longer histories.
