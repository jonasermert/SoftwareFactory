import { useState, useEffect } from "react";
import { useRequest, Brand, rows, Tabs, Choice } from "./ui";
import { Activity, RefreshCw } from "lucide-react";
import HistoryStrip from "./HistoryStrip";
const titles: Record<string, string> = {
  api: "Dashboard API",
  board: "Tasks and Accounts",
  catalog: "Project catalogue",
  reports: "Run reports",
  flutter: "Flutter SDK",
  scheduler: "Timetables",
};
export default function Status() {
  const { data, run, error, busy } = useRequest("status");
  const [period, choose] = useState("90 Days");
  const [component, filter] = useState("");
  const [onlyOpen, toggle] = useState(false);
  const length = parseInt(period, 10);
  useEffect(() => {
    document.title = "System status · Software Factory";
    void run();
    const timer = setInterval(() => run(), 60000);
    return () => clearInterval(timer);
  }, []);
  const parts: Record<string, boolean | null> = data.components || {};
  const dates = Array.from({ length }, (_, i) =>
    new Date((Date.parse(data.at) || Date.now()) - (length - 1 - i) * 86400000)
      .toISOString()
      .slice(0, 10),
  );
  const bad = Object.values(parts).includes(false);
  const start = Date.parse(dates[0] + "T00:00:00Z") / 1000;
  const incidents = rows(data.incidents).filter(
    (i) =>
      (!component || i.component === component) &&
      (!i.end || (!onlyOpen && i.end >= start)),
  );
  return (
    <main className="stack mx-auto max-w-4xl p-5 md:py-12">
      <header className="row justify-between">
        <Brand />
        <a href="/">Open dashboard →</a>
      </header>
      <h1 className="mt-8">System status</h1>
      <section
        className={
          "card row " + (bad || error ? "border-red-500" : "border-brand")
        }
      >
        <Activity className="text-brand" />
        <h2 className="flex-1" role="status">
          {error
            ? "Status not achievable"
            : bad
              ? "Detection of the disturbance"
              : data.at && !Object.values(parts).includes(true)
                ? "No active measurements"
                : data.at
                  ? "All active systems operational"
                  : "Measured values are loaded …"}
        </h2>
        <button
          aria-label="Refresh"
          disabled={busy}
          onClick={() => run()}
        >
          <RefreshCw size={17} />
        </button>
      </section>
      {data.at && (
        <small>
          {error ? "Last known state" : "Revision"} ·{" "}
          {new Date(data.at).toLocaleString("en", { timeZone: "UTC" }) + " UTC"}{" "}
          · Updated every minute
        </small>
      )}
      {data.stored === false && (
        <p role="alert">History cannot be stored.</p>
      )}
      <div className="row justify-between">
        <h2>Availability</h2>
        <Tabs
          items={["7 Days", "30 Days", "90 Days"]}
          value={period}
          onChange={choose}
        />
      </div>
      <small>
        Orange · Operational　 Gray · No measurement　 Yellow · Partial outage　 Red · Outage
      </small>
      <div className="card divide-y divide-line">
        {Object.entries(parts).map(([key, state]) => (
          <HistoryStrip
            key={key}
            title={titles[key] || key}
            state={state}
            days={data.history?.[key] || {}}
            dates={dates}
          />
        ))}
      </div>
      <small>
        Daily Limits in UTC. Switching the arrow keys through the measurements
        Or choose the date.
      </small>
      <h2>Events</h2>
      <div className="row">
        <Choice
          label="Component"
          value={component}
          onChange={filter}
          options={{
            "": "All components",
            ...Object.fromEntries(
              Object.keys(parts).map((k) => [k, titles[k] || k]),
            ),
          }}
        />
        <button aria-pressed={onlyOpen} onClick={() => toggle(!onlyOpen)}>
          Open only
        </button>
      </div>
      {incidents.map((i) => (
        <article key={i.component + i.start} className="card">
          {titles[i.component] || i.component} ·{" "}
          {new Date(i.start * 1000).toLocaleString("en", { timeZone: "UTC" }) +
            " UTC"}{" "}
          –{" "}
          {i.end
            ? new Date(i.end * 1000).toLocaleString("en", { timeZone: "UTC" }) +
              " UTC"
            : "Open"}
        </article>
      ))}
      {rows(data.bulletins).map((b, i) => (
        <article className="card stack" key={i}>
          <h3>{titles[b.component]} · {b.stage}</h3>
          <p>{b.published}</p>
        </article>
      ))}
      {data.stored && !incidents.length && (
        <p>No suitable incidents in the recorded period.</p>
      )}
    </main>
  );
}
