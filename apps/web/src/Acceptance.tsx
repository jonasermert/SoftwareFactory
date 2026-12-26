import type { Row } from "./api";
import { useState } from "react";
import { useRequest, Details } from "./ui";

const checks: Record<string, string> = {
  build: "Web build",
  http: "HTTP",
  chromium: "Chromium",
  firefox: "Firefox",
  webkit: "WebKit",
  amd64: "Docker · AMD64",
  arm64: "Docker · ARM64",
};
const labels: Record<string, string> = {
  passed: "Passed",
  skipped: "Skipped",
  missing: "Missing",
  failed: "Failed",
  incomplete: "Incomplete",
};

export default function Acceptance() {
  const { data, run, busy, info } = useRequest("overview", {
    action: "acceptance",
  });
  const [reading, wait] = useState(false),
    [error, fail] = useState("");
  const report = data.report;
  async function read(file: File) {
    wait(true);
    fail("");
    try {
      if (file.size > 32768) throw Error();
      const parsed: unknown = JSON.parse(await file.text());
      if (
        (parsed as Row)?.schema === "softwarefactory.platform.v1" ||
        !report ||
        confirm("Replace last acceptance report for this profile?")
      ) {
        await run({ action: "importAcceptance", report: parsed });
      }
    } catch {
      fail("Please send a valid JSON file until 32 Choose KiB.");
    } finally {
      wait(false);
    }
  }
  return (
    <div className="stack">
      <h2>Local web acceptance</h2>
      <div className="card stack">
        <p>
          Run in the factory checkout and import the JSON report. The
          The last web report and the platform reviews are for admins this
          Profile visible.
        </p>
        <code>dart run tools/web_acceptance.dart --reference</code>
        <div className="row">
          <label>
            Import report
            <input
              type="file"
              accept=".json,application/json"
              disabled={busy || reading}
              onChange={(e) => {
                const file = e.target.files?.[0];
                e.target.value = "";
                if (file) void read(file);
              }}
            />
          </label>
          <button
            disabled={busy || reading}
            onClick={() => run({ action: "acceptance" })}
          >
            Re-test
          </button>
        </div>
        {info}
        {error && <p role="alert">{error}</p>}
        <small>Installed Commit · {data.current || "Unknown"}</small>
      </div>
      {data.platforms && <Platforms data={data.platforms} />}
      {report ? (
        <>
          <article
            className={
              "card stack " +
              (data.accepted ? "border-brand" : "border-red-400")
            }
          >
            <h2>
              {data.match === "stale"
                ? "Stale"
                : data.match === "unknown"
                  ? "Commit not testable"
                  : data.accepted
                    ? "Acceptance passed"
                    : labels[data.result]}
            </h2>
            <p>
              {report.host} · {report.createdAt}
            </p>
            <code>{report.commit || "No commit"}</code>
            {!report.clean && <p>No unchanged git status detected.</p>}
            <small>
              Imported data is not a signed proof of release.
            </small>
            <Details
              title="Tool versions"
              value={Object.fromEntries(
                Object.entries(report.tools).map(([k, v]) => [k, v ?? "Missing"]),
              )}
            />
          </article>
          <div className="cards">
            {Object.entries(checks).map(([key, title]) => {
              const item = report.checks[key];
              return (
                <article className="card" key={key}>
                  <h3>{title}</h3>
                  <p
                    className={
                      item.status === "passed" ? "text-brand" : "text-zinc-300"
                    }
                  >
                    {labels[item.status]} · {item.seconds} s
                  </p>
                  <small>{item.reason}</small>
                </article>
              );
            })}
          </div>
        </>
      ) : (
        !busy && <p>No report imported yet.</p>
      )}
    </div>
  );
}

function Platforms({ data }: { data: Row }) {
  const names = data.labels;
  return (
    <section className="card stack">
      <h2>Platform acceptance</h2>
      <p>
        Pending for the installed commit ·{" "}
        {data.pending.map((key: string) => names[key]).join(" / ") || "None"}
      </p>
      <small>
        For each commit, destination and environment, the latest imported run appears below.
        Reports are unsigned. Emulation does not replace hardware testing.
      </small>
      {data.results.map((r: Row) => (
        <details
          key={[r.commit, r.target, r.mode].join("-")}
          className="border-t border-line pt-3"
        >
          <summary className="cursor-pointer">
            <strong>
              {names[r.target]} · {names[r.mode]}
            </strong>
            <span className={r.accepted ? "text-brand" : "text-zinc-300"}>
              {" "}
              ·{" "}
              {!r.passed
                ? "Failed"
                : r.accepted
                  ? "Passed"
                  : "Test run passed"}
              {!r.current
                ? " · Commit not confirmed"
                : !r.accepted
                  ? " · Open"
                  : ""}
            </span>
            <code className="block break-all">{r.commit}</code>
          </summary>
          <p className="my-2">
            {r.createdAt} · Version {r.version} ·{" "}
            {r.target === "windows-amd64" ? "Windows" : "Docker"} {r.runtime}
          </p>
          {Object.entries<Row>(r.checks).map(([key, v]) => (
            <div key={key} className="row justify-between py-1">
              <span>{names[key]}</span>
              <span>
                {labels[v.status]} · {v.ms} ms
              </span>
            </div>
          ))}
        </details>
      ))}
    </section>
  );
}
