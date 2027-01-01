# Watch test reliability over time

The Benchmark Center repeats a check on a schedule and warns you when it gets less reliable or slower. Open **Projects → Monitoring** and choose **Benchmark-Center** on a project. For a single measurement, use [Factory Bench](factory-bench.md).

## Set a schedule

1. As an administrator, connect a trusted project with installed SDK and packages. On the web, [allow checks](../projects/project-overview.md#allow-flutter-checks).
2. Choose **flutter test** or **flutter analyze** and 3, 5 or 10 repetitions.
3. Choose every hour, 6 or 12 hours, day or week. The first series starts after one interval.
4. Set the lowest success rate from 1 to 100 % and, if you like, the longest average time from 1 to 1,800 seconds. 0 turns the time limit off.
5. Check folder, branch and interval and confirm. This replaces an earlier benchmark of this project. The schedule in [monitoring](../delivery/monitoring.md) stays.

Web and Windows keep separate schedules. The app or server must be running, a browser is not needed. Due series start within about 30 seconds when nothing else runs. After a pause, one missed series is caught up.

## Warnings

Example with 5 repetitions, 90 % and 30 seconds:

| Series | Passed | Average | Warning |
|---|---:|---:|---|
| First | 5/5 | 28 s | None |
| Second | 4/5 | 32 s | Rate too low, too slow and rate dropped |
| Third | 5/5 | 30 s | None |

The bell shows one message per series. A drop is reported even above the lowest rate. It is compared with the last complete series of the same project, folder, branch, command and length. Existing warnings are under **Latest series**.

## Trends

Choose scenario, length and branch, and 7, 30, 90 or 365 days. Each point is the average of 24 hours, counted back from now. A gap means no complete series. The ten latest series are listed with time, commit, result and warnings.

Up to 10,000 complete series per project are kept, with numbers and folder but without console output. The last 50 single checks and the [export](factory-bench.md#export) are separate.

## Stop or fix it

- **Disable benchmark** ends the schedule and keeps the history. A running check finishes. Cancel it under **Examinations & Packages**.
- New local commits on the confirmed branch are used automatically. Software Factory does not pull.
- After a changed folder, another branch or uncommitted changes, check the connection and Git status. For SDK errors, check the search path.
- Cancelling, timeouts and process errors interrupt a series. It then does not count in the trends. A normal failed test counts toward the rate.
