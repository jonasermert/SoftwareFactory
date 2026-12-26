import { useEffect, useState } from "react";
import { api, type Row } from "./api";
import { Choice, Modal, Search, rows, matches } from "./ui";

function Controls({
  action: a,
  send,
  busy,
}: {
  action: Row;
  send: (v: Row) => void;
  busy: boolean;
}) {
  const [values, set] = useState<Record<string, string>>({});
  return (
    <form
      className="stack"
      onSubmit={(e) => {
        e.preventDefault();
        send({ op: a.op, ref: a.ref, fields: { ...a.fixed, ...values } });
      }}
    >
      {Object.entries(a.fields as Record<string, string | string[]>).map(
        ([label, v]) => (
          <label key={label} className="stack">
            {label}
            {Array.isArray(v) ? (
              <select
                aria-label={label}
                required
                value={values[label] ?? ""}
                onChange={(e) => set({ ...values, [label]: e.target.value })}
              >
                <option value="">Select …</option>
                {v.map((k) => (
                  <option key={k}>{k}</option>
                ))}
              </select>
            ) : (
              <textarea
                aria-label={label}
                required
                rows={label.includes("JSON") ? 5 : 1}
                maxLength={48000}
                placeholder={v}
                value={values[label] ?? ""}
                onChange={(e) => set({ ...values, [label]: e.target.value })}
              />
            )}
          </label>
        ),
      )}
      <button disabled={busy}>{a.label}</button>
    </form>
  );
}
function save(value: string, format: string) {
  const url = URL.createObjectURL(
    new Blob([value], { type: "text/plain;charset=utf-8" }),
  );
  const a = document.createElement("a");
  a.href = url;
  a.download = "factory-report." + (format === "md" ? "md" : "json");
  a.click();
  setTimeout(() => URL.revokeObjectURL(url), 2000);
}
function Comparison({ images }: { images: string[] }) {
  const [zoom, setZoom] = useState(2);
  const labels = images.length === 1 ? ["Current"] : ["Reference", "Current", "Difference"];
  return <div className="stack">
    <label>Zoom · {zoom}× <input type="range" min="1" max="12" value={zoom}
      onChange={event => setZoom(Number(event.target.value))} /></label>
    <div className="flex overflow-auto gap-3">
      {images.map((image,index) => <figure key={index} className="shrink-0">
        <figcaption>{labels[index]}</figcaption>
        <img alt={labels[index]} style={{ zoom, imageRendering: "pixelated" }}
          src={"data:image/png;base64,"+image} />
      </figure>)}
    </div>
  </div>;
}

export default function Operations({
  initial,
  close,
}: {
  initial: string;
  close: () => void;
}) {
  const [data, set] = useState<Row>({ project: initial }),
    [page, select] = useState("queue"),
    [busy, wait] = useState(false),
    [error, fail] = useState(""),
    [query, filter] = useState(""),
    [generation, bump] = useState(0);
  async function load(extra: Row = {}) {
    if (busy) return;
    wait(true);
    fail("");
    try {
      const resume = page === "timeline" && !extra.project && !extra.page;
      const result = await api("overview", {
        action: "operations",
        project: data.project,
        page,
        cursor: resume ? data.cursor : 0,
        ...extra,
      });
      if (resume) {
        const events = new Map<string, Row>();
        for (const e of [...rows(data.cards), ...rows(result.cards)]) {
          if (e.eventKey && (!events.get(e.eventKey)?.finished || e.finished))
            events.set(e.eventKey, e);
        }
        result.cards = [
          ...rows(result.cards).filter((e) => !e.eventKey),
          ...[...events.values()].sort((a, b) => b.at - a.at),
        ];
      }
      set(result);
      select(extra.page ?? page);
      bump((v) => v + 1);
      if (extra.page || extra.project || extra.op) filter("");
    } catch (e) {
      set({ project: initial });
      filter("");
      fail(e instanceof Error ? e.message : "Please reload.");
    } finally {
      wait(false);
    }
  }
  useEffect(() => {
    void load();
  }, []);
  useEffect(() => {
    if (page !== "p90" || busy || !data.cards) return;
    const refresh = () => { void load(); };
    const timer = window.setTimeout(refresh, 15000);
    window.addEventListener("focus", refresh);
    return () => {
      window.clearTimeout(timer);
      window.removeEventListener("focus", refresh);
    };
  }, [page, busy, data]);
  const visible = rows(data.cards).filter((c) =>
    matches([c.title, c.lines], query),
  );
  return (
    <Modal title="Operations" close={close}>
      <div className="stack">
        <fieldset disabled={busy} className="row min-w-0">
          {data.projects && (
            <Choice
              label="Test project"
              options={Object.fromEntries(
                data.projects.map((p: string) => [p, p]),
              )}
              value={data.project}
              onChange={(project) => load({ project, page: "queue" })}
            />
          )}
          {data.sections && (
            <Choice
              label="Area"
              options={data.sections}
              value={page}
              onChange={(page) => load({ page })}
            />
          )}
          <button onClick={() => load()}>Update status</button>
        </fieldset>
        <Search label="Filtering entries" value={query} onChange={filter} />
        {busy && <small>Loading …</small>}
        {error && <p role="alert">{error}</p>}
        {data.notice && <p role="status">{data.notice}</p>}
        {!busy && !visible.length && <p>No suitable entries.</p>}
        {visible.map((r, i) => (
          <section
            key={generation + ":" + i + ":" + r.title}
            className="card stack min-w-0"
          >
            <h3 className="text-brand break-all">{r.title}</h3>
            {r.lines.map((s: string, j: number) => (
              <div
                className="whitespace-pre-wrap [overflow-wrap:anywhere]"
                key={j}
              >
                {s}
              </div>
            ))}
            {r.images && <Comparison images={r.images} />}
            {r.url && /^https:\/\/github\.com\//.test(r.url) && (
              <a target="_blank" rel="noreferrer" href={r.url}>
                Opening the source ↗
              </a>
            )}
            {r.export && (
              <button onClick={() => save(r.export, r.format)}>
                Export report
              </button>
            )}
            {rows(r.actions).map((a) => (
              <Controls
                key={a.op + a.ref}
                action={a}
                send={load}
                busy={busy || !!error}
              />
            ))}
          </section>
        ))}
      </div>
    </Modal>
  );
}
