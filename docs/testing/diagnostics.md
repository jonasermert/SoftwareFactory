# Find the cause of a failed check

As an administrator, open **Projects → Monitoring → Examinations & Packages** and choose a failed run. The picture uses example data.

![Diagnosis shows a failed test, line 42 and the previous success](../previews/diagnostics.png)

## From the error to a new test

1. **Look at the finding.** Use the arrows to move between errors. For a failed test, compare the expected and actual values in the output.
2. **Compare with the last success.** Software Factory looks for an older successful run of the same command in the same folder. The commit opens its output. Check branch and local changes too. The commit alone does not prove the cause.
3. **Open the source.** IntelliJ IDEA or Cursor opens the file at the reported line. In an old run, lines may have moved. Nothing in the file is changed.
4. **Create task.** After you confirm, a card with category, hint, commit and file is created. Project members can read it. Console output and the full path are left out.
5. **Run only this test.** After your fix, **Just start this test** runs the one test by its file and name. Tests with a similar name can run along. Then run **flutter test** for the whole project, because only that updates the overview and success rate.

## Requirements and limits

- Connect the folder on [Windows](../platforms/windows.md#local-checkouts) or [the web](../projects/project-overview.md#connect-a-project) and [allow checks](../projects/project-overview.md#allow-flutter-checks).
- The editor and Flutter run on the computer with the dashboard. A remote dashboard or a container cannot open an editor on your computer.
- Tests run project code, so use trusted projects with installed packages. Single tests on Windows need an SDK that has been started once.
- The last 24,000 characters of the output are searched for layout errors, null values, timeouts, package and compiler errors and failed expectations. Up to 30 findings with five places each are shown.
- If the test name or a file under `test/` is not recognized, run the full test.
- Editor and test only accept existing Dart files in the connected folder. The comparison goes back 50 runs.
