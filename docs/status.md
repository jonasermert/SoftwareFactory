# System status

Open [the local status page](http://127.0.0.1:8765/status) or choose **System status** on the sign-in screen or dashboard. If you use another port, append `/status` to your instance address. The Flutter web client also accepts the earlier `/#/status` link. Both routes work without signing in. The Windows application opens the page in its own window or navigation stack.

![Example status view with simulated measurements and a resolved incident](previews/status-demo.png)

*The preview uses sample data. A new profile starts with an empty history.*

## Read the daily history

Choose 7, 30 or 90 days. The default is 90. The rightmost day is the UTC date of the last status response. The engine normally samples once per minute. A missing sample contributes nothing to the percentage. For example, one successful check today and two successes in three attempts yesterday give three out of four, or **75%**.

| Day colour in Flutter | Meaning |
| --- | --- |
| Green | All recorded checks passed |
| Yellow | Some checks passed |
| Red | All recorded checks failed |
| Grey | No measurement for this day |

The label beside a component shows its latest check: **Operational** in green, **Outage** in red or **Not measured** in grey. A component can work again while today's bar is yellow because an earlier check failed. The banner is green when every measured component works, yellow when some have failed, and red when all have failed or the status cannot be reached. It is grey while there is nothing to show.

Select a day to read the date and counts. Use **Tab** to focus a component's history, then **←** and **→** to move one day at a time. **Home** and **End** jump to the first and last day in the period. Press **Tab** again and **Enter** to open the date selector. Each component keeps its own selected day. On touch screens, tap the selector below the history.

## Investigate an incident

The first failed sample opens an incident. The next successful sample for the same component closes it. The API returns at most 100 incidents, open ones first. A fault that began before the selected period remains visible if it overlaps that period. Combine the component selector with **Open only**. If the result is empty, clear **Open only** to include resolved incidents for that component.

The status page also shows public bulletins. They remain visible when incident filters change. Switching language translates the four workflow stages. The operator's message stays in its original language.

| Component | Check |
| --- | --- |
| Factory API | The local health endpoint responds or the desktop engine handles the probe |
| Task database | A read query on the task table succeeds |
| Project catalogue | The registry contains projects |
| Reporting folders | An existing report folder can be listed |
| Flutter SDK | With local checks enabled, Flutter is on the runner's search path |
| Time control | The configured monitor is active and reports no error |

## Privacy and outages

`GET /api/status` is public. It includes component states, timestamps, aggregate counts, incident intervals and up to 50 public bulletins. A bulletin exposes the component, stage, severity, publication time and published text. Keep confidential information out of that text. Private notes and account details belong in the authenticated dashboard.

Measurements are stored in the local profile. During a complete service outage, an already open page can show its last known state. The same instance cannot sample its own downtime. Use an external observer for independent availability measurements.
