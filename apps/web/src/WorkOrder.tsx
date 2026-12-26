import { useEffect, useRef, useState } from "react";
import { api, download, safe, type Row } from "./api";
import { Modal, rows } from "./ui";

const labels: Record<string, string> = {
  issue: "Source issue",
  goal: "Target",
  scope: "Scope",
  criteria: "Acceptance criteria",
  limits: "Boundaries",
  tests: "Required tests",
};
type Props = {
  task: Row;
  canEdit: boolean;
  close: () => void;
  refresh: () => Promise<boolean>;
};

function Simulation({ plan, missing }: { plan: Row; missing: string[] }) {
  return (
    <details className="card">
      <summary className="cursor-pointer text-brand">
        Test run · v{plan.order.version} · {plan.workers.length} Worker
      </summary>
      <div className="stack mt-3">
        <small>Simulation without execution or release</small>
        <code className="break-all">Order · {plan.order.sha256}</code>
        <code className="break-all">
          Profile · {plan.profile.key} · {plan.profile.type} ·{" "}
          {plan.profile.sha256}
        </code>
        {plan.conflicts.map((reason: string) => (
          <strong key={reason} role="alert">
            Conflict · {reason}
          </strong>
        ))}
        {plan.requiredSdks.length > 0 && (
          <span>Required SDKs · {plan.requiredSdks.join(", ")}</span>
        )}
        {missing.length > 0 && (
          <strong role="alert">
            Missing on the host · {missing.join(", ")}
          </strong>
        )}
        {(["workers", "checks"] as const).map((group) => (
          <section className="stack" key={group}>
            <h3>{group === "workers" ? "Worker" : "Test plan"}</h3>
            <ol className="list-decimal pl-6 space-y-2">
              {rows(plan[group]).map((item) => (
                <li className="break-words" key={item.name}>
                  <code className="text-brand">{item.name}</code>
                  <small className="block">{item.reason}</small>
                </li>
              ))}
            </ol>
          </section>
        ))}
        <small className="whitespace-pre-wrap">
          Required tests · {plan.requestedTests}
        </small>
      </div>
    </details>
  );
}

export default function WorkOrder({ task, canEdit, close, refresh }: Props) {
  const editable = canEdit && !task.archived;
  const latest = task.order?.version ?? 0;
  const [version, select] = useState(editable ? 0 : latest);
  const [fields, setFields] = useState<Record<string, string>>();
  const [data, set] = useState<Row>();
  const [busy, wait] = useState(false),
    [error, fail] = useState(""),
    [checked, mark] = useState(false);
  const latestRequest = useRef(0);
  const doc = data?.document;
  async function request(v: number, exporting = false) {
    if (busy) return;
    const requestId = ++latestRequest.current;
    wait(true);
    fail("");
    mark(false);
    try {
      const result = await api("overview", {
        action: v ? "orderRead" : exporting ? "orderExport" : "orderPreview",
        task: task.id,
        project: task.project,
        revision: task.revision,
        ...(v ? { version: v } : { fields }),
        ...(exporting ? { preview: doc.sha256 } : {}),
      });
      if (requestId !== latestRequest.current) return;
      if (exporting) {
        const saved = result.document;
        download(
          "factory-order-" + task.id + "-v" + saved.version + ".json",
          saved,
        );
        await refresh();
        close();
        return;
      }
      if (!v && !fields)
        setFields(
          Object.fromEntries(
            Object.keys(labels).map((k) => [k, result.document[k]]),
          ),
        );
      set(result);
      select(v);
      mark(!v);
    } catch (e) {
      if (requestId !== latestRequest.current) return;
      fail(e instanceof Error ? e.message : "Order not available.");
    } finally {
      if (requestId === latestRequest.current) wait(false);
    }
  }
  useEffect(() => {
    void request(version);
  }, []);
  const shown = version ? doc : fields;
  return (
    <Modal title={"Work order · Card #" + task.id} close={close}>
      <div className="stack">
        {latest > 0 && (
          <label>
            Version
            <select
              className="w-full"
              disabled={busy || (!data && !error)}
              value={version}
              onChange={(e) => request(Number(e.target.value))}
            >
              {editable && <option value={0}>Design process</option>}
              {Array.from({ length: latest }, (_, i) => (
                <option value={latest - i} key={i}>
                  Version {latest - i}
                </option>
              ))}
            </select>
          </label>
        )}
        {error && <p role="alert">{error}</p>}
        {busy && <small>Is checked …</small>}
        {doc && shown && (
          <>
            <strong>{doc.title}</strong>
            <small>
              {doc.project} · {doc.repository} · Card revision{" "}
              {doc.taskRevision}
            </small>
            <code className="break-all">
              Git · {doc.commit ?? "Working copy missing"}
            </code>
            {!!version && data?.plan && (
              <Simulation
                key={version}
                plan={data.plan}
                missing={data.missingSdks}
              />
            )}
            {Object.entries(labels).map(([key, label]) => (
              <label className="stack" key={key}>
                {label}
                <textarea
                  aria-label={label}
                  rows={key === "issue" ? 1 : 3}
                  maxLength={key === "issue" ? 10 : 6000}
                  disabled={busy}
                  readOnly={!!version || (key === "issue" && data?.linked)}
                  value={shown[key]}
                  onChange={(e) => {
                    setFields({ ...fields, [key]: e.target.value });
                    mark(false);
                    fail("");
                  }}
                />
              </label>
            ))}
            {/^[1-9]\d{0,9}$/.test(shown.issue) && (
              <a
                target="_blank"
                rel="noreferrer"
                href={safe(
                  "https://github.com/" +
                    doc.repository +
                    "/issues/" +
                    shown.issue,
                )}
              >
                Source issue #{shown.issue} open ↗
              </a>
            )}
            {!version && !checked && (
              <small>Checking changes before export.</small>
            )}
            {(!!version || checked) && (
              <>
                {data?.errors?.length > 0 && (
                  <ul role="alert">
                    {data.errors.map((e: string) => (
                      <li key={e}>{e}</li>
                    ))}
                  </ul>
                )}
                {!data?.errors?.length && (
                  <code className="break-all">
                    v{doc.version} · SHA-256 {doc.sha256}
                  </code>
                )}
                {rows(data?.changes).length > 0 && (
                  <section className="stack">
                    <h3>Changes compared to v{doc.version - 1}</h3>
                    {rows(data?.changes).map((r) => (
                      <div key={r.label} className="card stack">
                        <strong>{r.label}</strong>
                        <del className="whitespace-pre-wrap">{r.before}</del>
                        <span className="text-brand whitespace-pre-wrap">
                          {r.after}
                        </span>
                      </div>
                    ))}
                  </section>
                )}
              </>
            )}
            <small>
              The export stores the version locally. GitHub and Warp remain
              unchanged.
            </small>
            {!version && (
              <div className="row">
                <button disabled={busy} onClick={() => request(0)}>
                  Preview check
                </button>
                <button
                  className="primary"
                  disabled={busy || !checked || !!data?.errors?.length}
                  onClick={() => request(0, true)}
                >
                  Export JSON
                </button>
              </div>
            )}
          </>
        )}
      </div>
    </Modal>
  );
}
