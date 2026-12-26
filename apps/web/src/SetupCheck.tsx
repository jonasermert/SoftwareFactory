import { useMemo } from "react";
import { CheckCircle2, AlertTriangle, Download, RefreshCw } from "lucide-react";
import { download } from "./api";
import { useRequest } from "./ui";

type Check = {
  id: string;
  name: string;
  state: "ok" | "blocked" | "optional";
  next: string;
};
const labels = { ok: "Ready", blocked: "Check", optional: "Restricted" };

function browserChecks(): Check[] {
  const files =
    typeof File !== "undefined" && typeof File.prototype.text === "function";
  const downloads =
    typeof URL.createObjectURL === "function" &&
    "download" in document.createElement("a");
  return [
    {
      id: "session",
      name: "Meeting",
      state: "ok",
      next: "The logged-in session reaches the local API.",
    },
    {
      id: "files",
      name: "Report import",
      state: files ? "ok" : "optional",
      next: files
        ? "JSON reports under projects → Opening the door."
        : "Use a browser with support for File.text for import.",
    },
    {
      id: "downloads",
      name: "File export",
      state: downloads ? "ok" : "optional",
      next: downloads
        ? "The browser supports file downloads."
        : "For exports, use a browser with blob downloads.",
    },
  ];
}

function Section({ title, items }: { title: string; items: Check[] }) {
  return (
    <section className="card divide-y divide-line">
      <h3 className="pb-3">{title}</h3>
      {items.map((item) => (
        <div key={item.id} className="py-3">
          <div className="row justify-between">
            <strong>{item.name}</strong>
            <span
              className={
                "row text-sm " +
                (item.state === "blocked" ? "text-red-400" : "text-brand")
              }
            >
              {item.state === "ok" ? (
                <CheckCircle2 size={16} />
              ) : (
                <AlertTriangle size={16} />
              )}
              {labels[item.state]}
            </span>
          </div>
          <small>{item.next}</small>
        </div>
      ))}
    </section>
  );
}

export default function SetupCheck() {
  const { data, busy, error, info, run } = useRequest("overview", {
    action: "setupCheck",
  });
  const browser = useMemo(browserChecks, [data]);
  const server: Check[] = data.checks || [];
  const all = [...server, ...browser];
  const valid =
    data.schema === "softwarefactory.setup.v1" &&
    data.host === "server" &&
    !error;
  const count = all.filter((x) => x.state !== "ok").length;
  function save() {
    // Explicit projection excludes account data, paths and free-form diagnostics.
    const compact = (items: Check[]) =>
      items.map(({ id, state }) => ({ id, state }));
    download("factory-setup.json", {
      schema: data.schema,
      at: data.at,
      host: "server",
      checks: compact(server),
      browser: compact(browser),
    });
  }
  return (
    <div className="stack">
      <div className="row justify-between">
        <h2>Establishment check</h2>
        <button disabled={busy} onClick={() => run({ action: "setupCheck" })}>
          <RefreshCw size={16} />
          Check again
        </button>
      </div>
      {info}
      {valid && (
        <>
          <div className="card row justify-between">
            <div>
              <h3 role="status">
                {count
                  ? count +
                    (count === 1
                      ? " Instructions for the device"
                      : " Instructions for the installation")
                  : "All audited requirements met"}
              </h3>
              <small>Revision · {new Date(data.at).toLocaleString("en")}</small>
            </div>
            <button
              className="primary"
              onClick={save}
              disabled={
                busy ||
                browser.some((x) => x.id === "downloads" && x.state !== "ok")
              }
            >
              <Download size={16} />
              Export diagnostics
            </button>
          </div>
          <div className="cards items-start">
            <Section title="Server" items={server} />
            <Section title="Browser" items={browser} />
          </div>
          <small>
            The JSON file contains test identifiers, results, environment and
            Date. The check does not change any settings.
          </small>
        </>
      )}
    </div>
  );
}
