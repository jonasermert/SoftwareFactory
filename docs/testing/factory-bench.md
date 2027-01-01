# Measure how reliable a check is

Factory Bench runs the same check several times and shows how often it passes. Results stay on your computer. Published results of AI agents are in [Flutter Bench](repair-bench.md#flutter-bench).

## Run a series

1. As an administrator, open **Projects → Monitoring → Factory Bench**. You need a connected folder and [permission to run checks](../projects/project-overview.md#allow-flutter-checks).
2. Choose a trusted project with installed packages. Commit your changes.
3. Choose `flutter analyze --no-pub` or `flutter test --no-pub --reporter expanded` and 3, 5 or 10 repetitions, then **Starting the series**. A failed check counts as a result and the series goes on.
4. Keep the window open. **Stop** ends your series. If the connection is lost, the running check may continue. Look under **Examinations & Packages**.
5. You can choose a second project to compare. Only the first one is run. **Reload** updates both.

Repository and files are checked before each repetition. Another branch, commit or folder, a timeout or a process error ends the series.

## Read the result

Bars show the success rate per series, newest first. 3 of 5 is 60 %. The time is the average of all runs, including failed ones. It says nothing about test coverage or the speed of your app.

A red bar means the rate dropped compared with the last complete series of the same project, folder, branch, command and length. Compare commits, SDK, cache and load. One unstable test is enough for a drop.

Up to 50 checks per project are kept, other checks included. Incomplete series are marked and not used for comparison.

## Export

**CSV** has one line per series. **JSON** adds every attempt with time, status and seconds. Folders and console output are left out. Check project names, branches and commits before sharing.
