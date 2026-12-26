import { useEffect, useRef, useState } from "react";
import { api, type Row } from "./api";
import { useRequest, rows, Facts, Details } from "./ui";
export function Editors({ open }: { open: (editor: string) => void }) {
  return (
    <>
      {["Cursor.exe", "idea64.exe"].map((editor) => (
        <button key={editor} onClick={() => open(editor)}>
          {editor === "Cursor.exe" ? "Cursor" : "IntelliJ IDEA"}
        </button>
      ))}
    </>
  );
}
export function Checks({ item }: { item: Row }) {
  const { key, directory } = item;
  const r = useRequest("checks", { key, action: "status" }),
    d = r.data;
  const [message, tell] = useState(""),
    [preview, show] = useState<Row>(),
    [selected, select] = useState<string>();
  const opened = useRef(false);
  async function send(action: string, args: Row = {}) {
    show(undefined);
    return r.run({ action, key, directory, ...args });
  }
  async function act(action: string, args: Row = {}) {
    try {
      const result = await api("checks", { action, key, directory, ...args });
      if (action === "repairPreview") {
        show({ args, result });
        return;
      }
      tell(
        result.task
          ? "Task #" + result.task + " created"
          : result.applied && !result.started
            ? "Applied. Start the test manually."
            : "Successfully executed",
      );
      await send("status");
    } catch (e) {
      tell(String(e));
    }
  }
  useEffect(() => {
    if (!opened.current && item.editor) {
      opened.current = true;
      void act("open", { editor: item.editor });
    }
  }, []);
  useEffect(() => {
    if (d.active && !r.error) {
      const timer = setTimeout(() => send("status", { selected }), 1000);
      return () => clearTimeout(timer);
    }
  }, [d, r.error]);
  return (
    <div className="stack">
      <small>{directory}</small>
      {r.info}
      {message}
      {d.startIssue && (
        <p role="alert">
          {d.startIssue === "sdk" ? "Flutter SDK" : "Git"} is missing. Check the setup under Projects. History is still available.
        </p>
      )}
      <div className="row">
        {["analyze", "test", "coverage", "outdated"].map((mode) => (
          <button
            key={mode}
            disabled={!!d.startIssue || !!d.busy || r.busy}
            onClick={() => {
              select(undefined);
              send("start", { mode });
            }}
          >
            {mode === "coverage"
              ? "Test + Coverage"
              : "flutter " + (mode === "outdated" ? "pub " : "") + mode}
          </button>
        ))}
        <button onClick={() => send("status")}>Reload</button>
        {d.active && (
          <button onClick={() => send("cancel", { id: d.active.id })}>
            Cancel
          </button>
        )}
      </div>
      {d.busy && (
        <p>
          Active · {d.busy} {d.active?.mode}
        </p>
      )}
      {d.error === "storage" && (
        <p role="alert">Test history not available.</p>
      )}
      {d.unsaved && <Facts value={d.unsaved} />}
      <pre>{d.active?.output || d.output || "No expenditure"}</pre>
      {d.undo && (
        <button
          onClick={() =>
            confirm("Repair in " + d.undo.file + " Reversal?") &&
            act("repairUndo", { token: d.undo.id })
          }
        >
          Replacement
        </button>
      )}
      {d.diagnosis?.baseline && (
        <>
          <Facts value={d.diagnosis.baseline} />
          <button
            onClick={() =>
              send("status", { selected: d.diagnosis.baseline.id })
            }
          >
            Opening comparison run
          </button>
        </>
      )}
      {rows(d.diagnosis?.findings).map((f, index) => {
        const args = { index, selected: d.diagnosis.id };
        return (
          <article key={index} className="card stack">
            <h3>{f.category}</h3>
            <p>{f.hint}</p>
            <button onClick={() => act("task", args)}>Create task</button>
            {f.target && (
              <button onClick={() => send("rerun", args)}>
                Rerun this test
              </button>
            )}
            {rows(f.locations).map((p, point) => (
              <div className="row" key={point}>
                {p.file}:{p.line}:{p.column}
                <Editors
                  open={(editor) => act("source", { ...args, editor, point })}
                />
                <button
                  onClick={() => act("repairPreview", { ...args, point })}
                >
                  Repair proposals
                </button>
              </div>
            ))}
          </article>
        );
      })}
      {preview && (
        <div className="card stack">
          <h2>
            {preview.result.file} · {preview.result.line}
          </h2>
          <pre>{preview.result.context}</pre>
          {rows(preview.result.proposals).map((p) => (
            <div key={p.token}>
              <pre>
                − {p.before}
                {"\n"}+ {p.after}
              </pre>
              <button
                onClick={() =>
                  confirm("Applying and re-examining the change?") &&
                  act("repairApply", { ...preview.args, token: p.token })
                }
              >
                Apply {p.label}
              </button>
            </div>
          ))}
        </div>
      )}
      <h2>Test procedure</h2>
      {rows(d.history).map((h) => (
        <div key={h.id}>
          <button
            onClick={() => {
              select(h.id);
              send("status", { selected: h.id });
            }}
          >
            {h.started} · {h.mode} · {h.status} · {h.seconds} s
          </button>
          <Details value={h} />
        </div>
      ))}
    </div>
  );
}
