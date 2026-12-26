import { useState } from "react";
import { Modal, useRequest } from "./ui";

type Backup = {
  file: string;
  at?: string;
  schema?: number;
  sha256?: string;
  size?: number;
  eligible: boolean;
  legacy: boolean;
};

export default function Backups() {
  const { data, busy, error, run } = useRequest("overview", {
    action: "backups",
  });
  const [selected, select] = useState<Backup>();
  const backups: Backup[] = data.backups ?? [];
  const report = data.report;
  return (
    <section className="stack">
      <div className="row justify-between">
        <h2>Board backups</h2>
        <div className="row">
          <button disabled={busy} onClick={() => run({ action: "backups" })}>
            Update list
          </button>
          <button
            className="primary"
            disabled={busy}
            onClick={() => run({ action: "createBackup" })}
          >
            Creating a secure
          </button>
        </div>
      </div>
      <p>
        The sample imports the fuse into a temporary profile. The active
        Board remains unchanged.
      </p>
      {busy && <p role="status">Please wait …</p>}
      {error && (
        <p role="alert">
          {error === "backup-invalid"
            ? "Trial rejected. Invalid checksum, schema or content."
            : "Backups not available. Check storage space and access rights."}
        </p>
      )}
      {!busy && !error && (
        <>
          {data.created && (
            <p role="status" className="break-all">
              Backup created · {data.created}
            </p>
          )}
          {report && (
            <article role="status" className="card stack break-words">
              <h3>Trial passed</h3>
              <code className="break-all">
                {report.file} · SHA-256 {report.sha256}
              </code>
              <p>
                {report.tasks} Tasks · {report.comments} Comments ·
                History, accounts, roles and audit log
              </p>
              <p>
                Pilot data ·{" "}
                {report.pilot.join(", ") || "No tables are included"}
              </p>
              <p>
                Omitted on import · Sessions, login error,
                Working copies, external keys and run reports
              </p>
            </article>
          )}
          {data.backups && !backups.length && (
            <p>There are no backups yet.</p>
          )}
        </>
      )}
      {backups.map((b) => (
        <article key={b.file} className="card stack">
          <div className="row justify-between">
            <strong className="break-all">{b.file}</strong>
            <button disabled={busy || !b.eligible} onClick={() => select(b)}>
              Prepare trial
            </button>
          </div>
          {b.at && (
            <small>
              File status · {new Date(b.at).toLocaleString("en-US")} · Schema{" "}
              {b.schema ?? "unknown"} · {b.size} Bytes
            </small>
          )}
          {b.sha256 && <code className="break-all">SHA-256 {b.sha256}</code>}
          {!b.eligible ? (
            <p>Locked · File, scheme or checksum incorrect</p>
          ) : (
            b.legacy && (
              <small>
                No stored checksum. Value with a Trusted
                Compare copy.
              </small>
            )
          )}
        </article>
      ))}
      {selected && (
        <Modal title="Sample isolated" close={() => select(undefined)}>
          <p className="break-all">{selected.file}</p>
          <p className="my-4">
            Only the temporary copy is checked and subsequently deleted.
          </p>
          <div className="row">
            <button onClick={() => select(undefined)}>Cancel</button>
            <button
              className="primary"
              onClick={() => {
                select(undefined);
                void run({
                  action: "probeBackup",
                  file: selected.file,
                  sha256: selected.sha256,
                });
              }}
            >
              Starting the sample
            </button>
          </div>
        </Modal>
      )}
    </section>
  );
}
