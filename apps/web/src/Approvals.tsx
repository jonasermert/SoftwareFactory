import Operations from "./Operations";
import { useState } from "react";
import { api, type Row } from "./api";
import { Choice, Modal, rows, useRequest } from "./ui";

const stages: Record<string, string> = {
  spec: "Specifications",
  review: "Review",
};
const labels: Record<string, string> = {
  pending: "Open",
  stale: "Stale",
  approve: "Approved",
  revise: "Revision",
  stop: "Stops",
};
const fields: Record<string, string> = {
  goal: "Target",
  scope: "Scope",
  criteria: "Acceptance criteria",
  limits: "Boundaries",
  tests: "Required tests",
};

export default function Approvals({
  project,
  close,
}: {
  project: string;
  close: () => void;
}) {
  const [ops, open] = useState(false);
  const [key, filter] = useState(project),
    [stage, select] = useState(""),
    [only, toggle] = useState(false);
  const query = { action: "approvals" };
  const { data, run, busy, info, error } = useRequest("overview", query);
  const [saving, wait] = useState(false),
    [message, notify] = useState("");
  const items = rows(data.items);
  const visible = items.filter(
    (r) =>
      (!key || r.document.project === key) &&
      (!stage || r.stage === stage) &&
      (!only || r.status === "pending"),
  );
  async function decide(body: Row) {
    if (busy || saving) return;
    wait(true);
    notify("");
    try {
      await api("overview", body);
      notify("Decision stored.");
    } catch (e) {
      notify(e instanceof Error ? e.message : "Failed decision.");
    } finally {
      await run(query);
      wait(false);
    }
  }
  if (ops) return <Operations initial={key} close={() => open(false)} />;
  return (
    <Modal title="Approval center" close={close}>
      <div className="stack">
        <button className="primary" onClick={() => open(true)}>
          Operations
        </button>
        <small>
          Local decisions · No automatic start or merge
        </small>
        <div className="row">
          <Choice
            label="Release project"
            value={key}
            onChange={filter}
            options={{
              "": "All projects",
              ...Object.fromEntries(
                [
                  ...items.map((r) => r.document.project),
                  ...(key ? [key] : []),
                ].map((p) => [p, p]),
              ),
            }}
          />
          <Choice
            label="Decision type"
            value={stage}
            onChange={select}
            options={{ "": "All decision types", ...stages }}
          />
          <label>
            <input
              type="checkbox"
              checked={only}
              onChange={(e) => toggle(e.target.checked)}
            />{" "}
            Open only
          </label>
          <button
            disabled={busy || saving}
            onClick={() => {
              notify("");
              void run(query);
            }}
          >
            Reload
          </button>
        </div>
        {info}
        {message && <p role="status">{message}</p>}
        {!busy && !error && (
          <>
            <strong>
              {visible.filter((r) => r.status === "pending").length} open ·{" "}
              {visible.length} orders
            </strong>
            {!visible.length && <p>No suitable orders.</p>}
            {visible.map((r) => (
              <Decision key={r.token} row={r} saving={saving} decide={decide} />
            ))}
          </>
        )}
      </div>
    </Modal>
  );
}

function Decision({
  row: r,
  saving,
  decide,
}: {
  row: Row;
  saving: boolean;
  decide: (body: Row) => Promise<void>;
}) {
  const d = r.document;
  const [reason, explain] = useState(""),
    [evidence, record] = useState("");
  const review = r.stage === "review";
  return (
    <details className="card">
      <summary className="cursor-pointer break-words">
        <span className="text-brand">
          {stages[r.stage]} · {labels[r.status]}
        </span>{" "}
        · {d.project} #{d.taskId} · {d.title} · v{d.version}
      </summary>
      <div className="stack mt-3">
        <small>
          Author · {r.author || "Unknown"} · Issue #{d.issue} · Card revision{" "}
          {d.taskRevision}
        </small>
        <code className="break-all">Commit · {d.commit}</code>
        <code className="break-all">SHA-256 · {d.sha256}</code>
        {r.blocked.map((s: string) => (
          <strong key={s} role="alert">
            {s}
          </strong>
        ))}
        {Object.entries(fields).map(([k, label]) => (
          <div key={k}>
            <strong>{label}</strong>
            <p className="whitespace-pre-wrap break-words">{d[k]}</p>
          </div>
        ))}
        {!!r.changes.length && <h3>Amendments to v{d.version - 1}</h3>}
        {rows(r.changes).map((c) => (
          <div className="stack whitespace-pre-wrap" key={c.label}>
            <strong>{c.label}</strong>
            <del>{c.before}</del>
            <span className="text-brand">{c.after}</span>
          </div>
        ))}
        {rows(r.quality).map((q) => (
          <section key={q.url} className="card stack">
            <a href={q.url} target="_blank" rel="noreferrer">
              {q.title} · Evidence ↗
            </a>
            {q.lines.map((s: string, i: number) => (
              <small key={i}>{s}</small>
            ))}
          </section>
        ))}
        {!!r.pending.length && <h3>Pending evidence</h3>}
        {r.pending.map((s: string) => (
          <p key={s}>{s}</p>
        ))}
        {!!r.history.length && <h3>Decision-making process</h3>}
        {rows(r.history).map((h) => (
          <div className="stack break-words" key={h.version + h.stage}>
            <strong>
              v{h.version} · {stages[h.stage]} · {labels[h.verdict]}
            </strong>
            <small>
              {h.actor} · {h.created} UTC
            </small>
            <code className="break-all">
              {h.head} · {h.sha}
            </code>
            <p>{h.reason}</p>
            {h.evidence && <p>Evidence · {h.evidence}</p>}
          </div>
        ))}
        {r.canDecide ? (
          <>
            <label>
              Reason
              <textarea
                className="w-full"
                maxLength={500}
                value={reason}
                onChange={(e) => explain(e.target.value)}
              />
            </label>
            {review && (
              <label>
                Test demonstration for release
                <textarea
                  className="w-full"
                  maxLength={1000}
                  value={evidence}
                  onChange={(e) => record(e.target.value)}
                />
              </label>
            )}
            <div className="row">
              {Object.entries({
                approve: "Approve",
                revise: "Revise",
                stop: "Stop",
              }).map(([verdict, label]) => (
                <button
                  key={verdict}
                  className={verdict === "approve" ? "primary" : ""}
                  disabled={
                    saving ||
                    !reason.trim() ||
                    (review && verdict === "approve" && !evidence.trim())
                  }
                  onClick={() =>
                    decide({
                      action: "decide",
                      task: d.taskId,
                      project: d.project,
                      stage: r.stage,
                      token: r.token,
                      reason,
                      evidence,
                      verdict,
                    })
                  }
                >
                  {label}
                </button>
              ))}
            </div>
          </>
        ) : (
          r.status === "pending" && (
            <small>
              Another account with admin or operator role must decide.
            </small>
          )
        )}
      </div>
    </details>
  );
}
