import { useEffect, useRef, useState } from "react";
import {
  useRequest,
  rows,
  Modal,
  Choice,
  Search,
  Tabs,
  fields,
  matches,
  Facts,
  Details,
} from "./ui";
import { api, download, type Row } from "./api";
import { Checks } from "./Checks";
import { baseline } from "./baseline";
function FlutterBench() {
  const [q, search] = useState(""),
    [metric, rank] = useState("1");
  const sorted = baseline
    .filter((a) => matches(a[0], q))
    .sort(
      (a, b) =>
        (Number(a[+metric]) - Number(b[+metric])) * (+metric > 4 ? 1 : -1),
    );
  return (
    <div className="stack">
      <p>
        Public comparison · 18.12.2026 ·{" "}
        <a
          target="_blank"
          rel="noreferrer"
          href="https://flutter.dev/flutterbench"
        >
          Flutter Bench
        </a>{" "}
        ·{" "}
        <a
          target="_blank"
          rel="noreferrer"
          href="https://flutter.dev/flutterbench/methodology"
        >
          Methodology
        </a>
      </p>
      <div className="row">
        <Search value={q} onChange={search} />
        <Choice
          label="Sorting"
          options={{
            1: "Pass@5",
            2: "Pass^5",
            3: "Result",
            5: "Tokens",
            6: "Costs",
          }}
          value={metric}
          onChange={rank}
        />
      </div>
      {sorted.map(([name, a, b, c, margin, tokens, cost]) => (
        <div key={name}>
          <h3>{name}</h3>
          <small>
            Pass@5 {a} % · Pass^5 {b} % · Result {c} ± {margin} ·{" "}
            {tokens.toLocaleString("en")} Tokens · {cost} USD
          </small>
        </div>
      ))}
    </div>
  );
}
function series(project: string, history: Row[], mode: string, count: number) {
  const groups = Object.groupBy(
    history.filter(
      (r) => r.trigger === "bench" && r.mode === mode && r.count === count,
    ),
    (r) => r.series as string,
  );
  const prior = new Map<string, number>();
  return Object.values(groups)
    .reverse()
    .map((group) => {
      const records = group!,
        last = records[0],
        id = JSON.stringify([last.branch, last.directory]);
      const passed = records.filter((r) => r.status === "passed").length;
      const score =
        records.length === count &&
        records.every((r) => ["passed", "failed"].includes(r.status))
          ? (100 * passed) / count
          : null;
      const previousScore = score == null ? null : (prior.get(id) ?? null);
      if (score != null) prior.set(id, score);
      return {
        project,
        mode,
        branch: last.branch,
        commit: last.commit,
        series: last.series,
        lastStarted: last.started,
        count,
        recorded: records.length,
        passed,
        score,
        meanSeconds:
          records.reduce((n, r) => n + r.seconds, 0) / records.length,
        previousScore,
        regression: previousScore == null ? null : score! < previousScore,
        runs: records
          .slice()
          .reverse()
          .map(({ attempt, started, status, seconds }) => ({
            attempt,
            started,
            status,
            seconds,
          })),
      };
    })
    .reverse();
}
function csv(data: Row[]) {
  const keys = Object.keys(data[0]).filter((k) => k !== "runs");
  function cell(v: unknown) {
    let s = String(v ?? "");
    if (/^\s*[=+@-]|^[\t\r\n]/.test(s)) s = "'" + s;
    return '"' + s.replaceAll('"', '""') + '"';
  }
  return [
    keys.join(","),
    ...data.map((r) => keys.map((k) => cell(r[k])).join(",")),
  ].join("\r\n");
}
function FactoryBench({ items }: { items: Row[] }) {
  const [key, select] = useState(items[0].key),
    [compare, second] = useState(""),
    [mode, change] = useState("test"),
    [count, times] = useState("3");
  const [busy, wait] = useState(false),
    [message, tell] = useState(""),
    stop = useRef(false);
  const first = useRequest("checks", { action: "status", key }),
    other = useRequest(
      "checks",
      compare ? { action: "status", key: compare } : undefined,
    );
  useEffect(
    () => () => {
      stop.current = true;
    },
    [],
  );
  const data = [
    ...series(key, rows(first.data.history), mode, +count),
    ...(compare ? series(compare, rows(other.data.history), mode, +count) : []),
  ];
  async function start() {
    if (
      !confirm(
        "Only execute trustworthy projects. " +
          count +
          " × flutter " +
          mode +
          " in " +
          key +
          " Starting?",
      )
    )
      return;
    stop.current = false;
    wait(true);
    try {
      let previous: string | undefined;
      for (let i = 1; i <= +count && !stop.current; i++) {
        tell("Throughput " + i + " / " + count);
        let d: Row = await api("checks", {
          action: "start",
          key,
          mode,
          directory: items.find((r) => r.key === key)!.directory,
          bench: { count: +count, previous },
        });
        const id = d.launched;
        while (d.active?.id === id) {
          if (stop.current) {
            await api("checks", { action: "cancel", key, id });
            tell("Request for a cancellation");
            return;
          }
          await new Promise((resolve) => setTimeout(resolve, 900));
          d = await api("checks", { action: "status", key });
        }
        const row = rows(d.history).find((r) => r.id === id);
        if (
          !row ||
          row.trigger !== "bench" ||
          !["passed", "failed"].includes(row.status)
        )
          throw Error("Series interrupted");
        previous = id;
      }
      tell("Series ended");
    } catch (e) {
      tell(String(e));
    } finally {
      wait(false);
      first.run({ action: "status", key });
    }
  }
  return (
    <div className="stack">
      <fieldset className="row" disabled={busy}>
        <Choice
          label="Project"
          options={Object.fromEntries(items.map((r) => [r.key, r.repository]))}
          value={key}
          onChange={(v) => {
            select(v);
            second("");
          }}
        />
        <Choice
          label="Comparison"
          options={{
            "": "Without comparison",
            ...Object.fromEntries(
              items
                .filter((r) => r.key !== key)
                .map((r) => [r.key, r.repository]),
            ),
          }}
          value={compare}
          onChange={second}
        />
        <Choice
          label="Mode mode"
          options={{ test: "Test", analyze: "Analysis" }}
          value={mode}
          onChange={change}
        />
        <Choice
          label="Repetitions"
          options={{ 3: "3 ×", 5: "5 ×", 10: "10 ×" }}
          value={count}
          onChange={times}
        />
        <button className="primary" onClick={start}>
          Starting the series
        </button>
      </fieldset>
      {busy && <button onClick={() => (stop.current = true)}>Cancel</button>}
      {message}
      {first.info}
      {compare && other.info}
      {!!data.length && (
        <div className="row">
          <button onClick={() => download("factory-bench.csv", csv(data))}>
            CSV
          </button>
          <button onClick={() => download("factory-bench.json", data)}>
            JSON
          </button>
        </div>
      )}
      {data.map((s) => (
        <Details
          key={s.series}
          title={
            s.project +
            " · " +
            s.branch +
            " · " +
            (s.score ?? "–") +
            " % · " +
            s.meanSeconds.toFixed(2) +
            " s " +
            (s.regression ? "Regression" : "")
          }
          value={s}
        />
      ))}
    </div>
  );
}
function Schedule({
  item,
  bench,
  enabled,
}: {
  item: Row;
  bench: boolean;
  enabled: boolean;
}) {
  const key = item.key,
    preview = useRequest(
      "monitor",
      enabled ? { action: "preview", key } : undefined,
    );
  const r = useRequest(
    "monitor",
    bench ? { action: "benchStatus", key } : undefined,
  );
  const plan = bench
    ? r.data.plan
    : r.data.rows
      ? rows(r.data.rows).find((x) => x.key === key)?.plan
      : item.plan;
  const [days, range] = useState("30"),
    [mode, choose] = useState("test"),
    [count, times] = useState("3");
  useEffect(() => {
    if (plan && bench) {
      choose(plan.mode);
      times(String(plan.count));
    }
  }, [plan]);
  const filtered = rows(r.data.history).filter(
    (h) =>
      h.mode === mode &&
      h.count === +count &&
      (!plan || h.branch === plan.branch) &&
      Date.parse(h.started) >= Date.now() - Number(days) * 86400000,
  );
  const max = Math.max(1, ...filtered.map((h) => h.seconds));
  return (
    <div className="stack">
      {preview.info}
      {r.info}
      <Facts value={plan} />
      {plan && (
        <button
          onClick={() =>
            r
              .run({ key, action: bench ? "benchDisable" : "disable" })
              .then((d) => {
                if (d && !bench) preview.run({ key, action: "preview" });
              })
          }
        >
          Disable schedule
        </button>
      )}
      {!bench && r.data.rows && (
        <p>Schedule saved. Close to refresh the overview.</p>
      )}
      {enabled && preview.data.directory === item.directory && (
        <form
          key={JSON.stringify(plan)}
          onSubmit={(e) => {
            e.preventDefault();
            const f = fields(e.currentTarget);
            if (
              confirm(
                "Enable automatic tests in " +
                  item.directory +
                  " on branch " +
                  preview.data.branch +
                  "? Only enable this for trusted projects. New commits are also executed. Existing plan will be replaced.",
              )
            )
              r.run({
                key,
                branch: preview.data.branch,
                directory: item.directory,
                mode: f.mode,
                minutes: +f.minutes,
                action: bench ? "benchEnable" : "enable",
                ...(bench
                  ? {
                      count: +f.count,
                      minimum: +f.minimum,
                      maximum: +f.maximum,
                    }
                  : { watch: !!f.watch }),
              });
          }}
        >
          <small>
            {item.directory} · {preview.data.branch}
          </small>
          <select name="mode" defaultValue={plan?.mode || "test"}>
            <option value="test">Test</option>
            <option value="analyze">Analysis</option>
            {!bench && <option value="both">Both</option>}
          </select>
          <select name="minutes" defaultValue={plan?.minutes || 60}>
            {(bench
              ? [60, 360, 720, 1440, 10080]
              : [15, 30, 60, 180, 360, 720, 1440]
            ).map((n) => (
              <option key={n} value={n}>
                {n} minutes
              </option>
            ))}
          </select>
          {bench ? (
            <>
              <select name="count" defaultValue={plan?.count || 3}>
                {[3, 5, 10].map((n) => (
                  <option key={n} value={n}>
                    {n} ×
                  </option>
                ))}
              </select>
              <label>
                Minimum quota %
                <input
                  type="number"
                  name="minimum"
                  required
                  min={1}
                  max={100}
                  defaultValue={plan?.minimum ?? 90}
                />
              </label>
              <label>
                Max. Seconds · 0 disables the limit
                <input
                  name="maximum"
                  type="number"
                  required
                  min={0}
                  max={1800}
                  defaultValue={plan?.maximum ?? 0}
                />
              </label>
            </>
          ) : (
            <label>
              <input
                type="checkbox"
                name="watch"
                defaultChecked={!!plan?.watch}
              />
              Monitor changes
            </label>
          )}
          <button disabled={r.busy}>Enable schedule</button>
        </form>
      )}
      {bench && (
        <>
          <h2>Trend · {plan?.branch || "Project"}</h2>
          <div className="row">
            <Choice
              label="Time window"
              options={{
                7: "7 Days",
                30: "30 Days",
                90: "90 Days",
                365: "1 Year",
              }}
              value={days}
              onChange={range}
            />
            <Choice
              label="Trend mode"
              options={{ test: "Test", analyze: "Analysis" }}
              value={mode}
              onChange={choose}
            />
            <Choice
              label="Series length"
              value={count}
              onChange={times}
              options={{ 3: "3 ×", 5: "5 ×", 10: "10 ×" }}
            />
          </div>
          <small>{filtered.length} series · pass rate and runtime</small>
          {filtered.length > 0 &&
            [true, false].map((rate) => (
              <div key={String(rate)} className="flex gap-px items-end h-20">
                {filtered
                  .slice()
                  .reverse()
                  .map((h, i) => (
                    <div
                      key={i}
                      className={
                        "flex-1 " + (rate ? "bg-brand" : "bg-zinc-400")
                      }
                      title={
                        h.started +
                        " · " +
                        (rate
                          ? (100 * h.passed) / h.count + " %"
                          : h.seconds + " s")
                      }
                      style={{
                        height:
                          Math.max(
                            1,
                            100 * (rate ? h.passed / h.count : h.seconds / max),
                          ) + "%",
                      }}
                    />
                  ))}
              </div>
            ))}
        </>
      )}
      {bench &&
        filtered.map((h, i) => (
          <Details
            key={i}
            title={
              h.started +
              " · " +
              h.mode +
              " · " +
              h.passed +
              "/" +
              h.count +
              " · " +
              h.seconds +
              " s " +
              (h.warning ? "Warning" : "")
            }
            value={h}
          />
        ))}
    </div>
  );
}
export default function Monitoring({ project }: { project: string }) {
  const r = useRequest("monitor", { action: "status" }),
    d = r.data;
  const [q, search] = useState(""),
    [filter, change] = useState("All"),
    [dialog, open] = useState(""),
    [item, pick] = useState<Row>({});
  useEffect(() => {
    if (!dialog) {
      const timer = setInterval(() => {
        if (!document.hidden && !r.busy) r.run({ action: "status" });
      }, 15000);
      return () => clearInterval(timer);
    }
  }, [dialog, r.busy]);
  const items = rows(d.rows),
    linked = items.filter((x) => x.directory);
  const list = items.filter(
    (x) =>
      (!project || x.key === project) &&
      matches(x.repository, q) &&
      (filter === "All" ||
        (filter === "Planned"
          ? x.plan || x.benchmark
          : filter === "Error"
            ? x.failed || x.plan?.issue || x.benchmark?.issue
            : x.dependencies?.packages.length)),
  );
  return (
    <>
      {r.info}
      {d.issue && <p role="alert">{String(d.issue)}</p>}
      <div className="row">
        <Search value={q} onChange={search} />
        <button onClick={() => r.run({ action: "status" })}>Reload</button>
        <button onClick={() => open("Flutter Bench")}>Flutter Bench</button>
        <button
          disabled={!d.tools || !linked.length}
          onClick={() => open("Factory Bench")}
        >
          Factory Bench
        </button>
      </div>
      <Tabs
        items={["All", "Planned", "Error", "Package updates"]}
        value={filter}
        onChange={change}
      />
      <small>
        {list.length} Projects · {list.reduce((n, x) => n + x.passed, 0)}{" "}
        passed · {list.reduce((n, x) => n + x.failed, 0)} failed ·{" "}
        {list.reduce((n, x) => n + Number(!!x.plan) + Number(!!x.benchmark), 0)}{" "}
        Timetables
      </small>
      {list.map((x) => (
        <section className="card stack" key={x.key}>
          <h2>{x.repository}</h2>
          <p>
            {x.passed} passed · {x.failed} failed · {x.cancelled} cancelled
            · {x.seconds} s
          </p>
          <Facts value={x.plan} />
          <Details title="Final Check and Packages" value={x} />
          <div className="row">
            {["Test tests", "Schedule", "Benchmark-Center"]
              .filter(
                (s) =>
                  (d.tools && x.directory) ||
                  (s === "Schedule" && x.plan) ||
                  (s === "Benchmark-Center" &&
                    (x.benchmark || x.benchmarkHistory)),
              )
              .map((s) => (
                <button
                  key={s}
                  onClick={() => {
                    pick(x);
                    open(s);
                  }}
                >
                  {s}
                </button>
              ))}
          </div>
        </section>
      ))}
      {dialog && (
        <Modal
          title={dialog}
          close={() => {
            open("");
            r.run({ action: "status" });
          }}
        >
          {dialog === "Flutter Bench" ? (
            <FlutterBench />
          ) : dialog === "Factory Bench" ? (
            <FactoryBench items={linked} />
          ) : dialog === "Test tests" ? (
            <Checks item={item} />
          ) : (
            <Schedule
              item={item}
              enabled={!!d.tools && !!item.directory}
              bench={dialog === "Benchmark-Center"}
            />
          )}
        </Modal>
      )}
    </>
  );
}
