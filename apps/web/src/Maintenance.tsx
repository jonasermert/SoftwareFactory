import { useEffect, useState } from "react";
import type { Row } from "./api";
import { useRequest, Choice, rows, Details, Facts } from "./ui";
export function PackageUpdate({ item }: { item: Row }) {
  const r = useRequest("overview"),
    j = r.data;
  const [offline, toggle] = useState(false);
  const running = ["copy", "upgrade", "analyze", "test", "sync"].includes(
    j.state,
  );
  useEffect(() => {
    if (running && !r.error) {
      const timer = setTimeout(
        () => r.run({ action: "packageStatus", id: j.id }),
        1000,
      );
      return () => clearTimeout(timer);
    }
  }, [j, r.error]);
  return (
    <div className="stack">
      <h2>
        {item.package} · {item.security ? "Security update" : "Package update"}
      </h2>
      <p>
        The preview checks the change in a copy. Only the takeover
        Writes the block file.
      </p>
      {r.info}
      <Facts value={j} />
      {!j.id && (
        <>
          <label>
            <input
              type="checkbox"
              checked={offline}
              onChange={() => toggle(!offline)}
            />
            Offline
          </label>
          <button
            disabled={r.busy}
            onClick={() =>
              r.run({
                action: "preparePackage",
                key: item.key,
                directory: item.directory,
                package: item.package,
                security: item.security,
                offline,
              })
            }
          >
            Prepare a Preview
          </button>
        </>
      )}
      {j.id && (
        <button
          disabled={r.busy}
          onClick={() => r.run({ action: "packageStatus", id: j.id })}
        >
          Check status
        </button>
      )}
      {(running || j.state === "ready") && j.state !== "sync" && (
        <button onClick={() => r.run({ action: "cancelPackage", id: j.id })}>
          Cancel
        </button>
      )}
      {j.state === "ready" && (
        <button
          className="primary"
          disabled={r.busy}
          onClick={() =>
            confirm("Apply audited changes in pubspec.lock?") &&
            r.run({ action: "applyPackage", id: j.id })
          }
        >
          Accepting changes
        </button>
      )}
    </div>
  );
}
function Artifact({ job }: { job: Row }) {
  return (
    <div className="card">
      <strong>
        {job.tag} · {job.target} · {job.state}
      </strong>
      {job.file && job.sha256 && /^[a-f0-9]{32}$/.test(job.id) && (
        <>
          <p>
            {job.file} · {job.size} Bytes
          </p>
          <code>SHA-256 · {job.sha256}</code>
          <p>
            <a download href={"/api/release-build/" + job.id}>
              Download build ↓
            </a>
          </p>
        </>
      )}
      {job.state === "publishFailed" && (
        <p role="alert">
          Before the next attempt Draft, day and publication on GitHub
          check.
        </p>
      )}
      <Details value={job} title="Test report" />
    </div>
  );
}
function ReleasePlan({ id, tools }: { id: string; tools: boolean }) {
  const r = useRequest("overview", { action: "releasePlan", key: id });
  const [plan, setPlan] = useState<Row>(),
    [job, setJob] = useState<Row>(),
    [history, setHistory] = useState<Row[]>([]);
  const [notes, edit] = useState(""),
    [target, choose] = useState(""),
    [offline, toggle] = useState(false);
  function send(action: string, args: Row = {}) {
    return r.run({ action, key: id, ...args });
  }
  useEffect(() => {
    const d = r.data;
    if (d.updated) {
      void send("releasePlan");
      return;
    }
    if (d.history) {
      setHistory(d.history);
      setPlan(d.plan);
      setJob(d.job);
      edit(d.plan?.notes || "");
      choose(d.job?.target || d.plan?.targets[0] || "");
    }
    if (d.job) setJob(d.job);
  }, [r.data]);
  const running =
    job &&
    !["ready", "published", "publishFailed", "failed", "cancelled"].includes(
      job.state,
    );
  useEffect(() => {
    if (running && !r.error) {
      const timer = setTimeout(
        () => send("releaseStatus", { id: job.id }),
        1200,
      );
      return () => clearTimeout(timer);
    }
  }, [job, r.error]);
  const phrase = plan?.repository + "@" + plan?.tag;
  return (
    <div className="stack">
      {r.info}
      <button disabled={r.busy || running} onClick={() => send("releasePlan")}>
        Release-Plan refresh
      </button>
      {r.data.issue && (
        <p role="alert">Plan not available · {r.data.issue}</p>
      )}
      {plan && (
        <article className="card stack">
          <h2>
            {plan.repository} · {plan.tag}
          </h2>
          <p>
            {plan.branch} · {plan.head}
          </p>
          <p>
            {plan.changes} changes · Version {plan.version} →{" "}
            {plan.suggested}
          </p>
          <textarea
            aria-label="Changelog"
            value={notes}
            onChange={(e) => edit(e.target.value)}
            maxLength={12000}
          />
          {!tools ? (
            <p>Local tools are deactivated.</p>
          ) : plan.version !== plan.suggested ? (
            <button
              disabled={r.busy || running}
              onClick={() =>
                confirm(
                  "Version in pubspec.yaml on " +
                    plan.suggested +
                    "? Then commit manually.",
                ) && send("releaseVersion", { fingerprint: plan.fingerprint })
              }
            >
              Take over the version
            </button>
          ) : (
            <div className="row">
              <Choice
                label="Build target"
                options={Object.fromEntries(
                  plan.targets.map((s: string) => [s, s]),
                )}
                value={target}
                onChange={choose}
              />
              <label>
                <input
                  type="checkbox"
                  checked={offline}
                  onChange={() => toggle(!offline)}
                />
                Offline
              </label>
              <button
                className="primary"
                disabled={r.busy || running || !plan.targets.includes(target)}
                onClick={() =>
                  confirm(
                    phrase +
                      " for " +
                      target +
                      " Inspect and build in an isolated copy?",
                  ) &&
                  send("releaseBuild", {
                    fingerprint: plan.fingerprint,
                    target,
                    offline,
                  })
                }
              >
                Starting the build
              </button>
            </div>
          )}
        </article>
      )}
      {job && (
        <>
          <Artifact job={job} />
          {running &&
            !["github", "draft", "upload", "tagging", "publishing"].includes(
              job.state,
            ) && (
              <button onClick={() => send("releaseCancel", { id: job.id })}>
                Cancel the build
              </button>
            )}
          {r.error && (
            <button onClick={() => send("releaseStatus", { id: job.id })}>
              Check status
            </button>
          )}
          {tools &&
            job.state === "ready" &&
            plan &&
            job.fingerprint === plan.fingerprint &&
            job.target === target && (
              <ReleaseApproval
                key={JSON.stringify([job.id, job.sha256, phrase, notes])}
                phrase={phrase}
                busy={r.busy || !notes.trim()}
                publish={(checks, confirmation) =>
                  send("releasePublish", {
                    checks,
                    id: job.id,
                    sha256: job.sha256,
                    notes,
                    confirm: confirmation,
                    fingerprint: plan.fingerprint,
                  })
                }
              />
            )}
        </>
      )}
      <h2>Build history</h2>
      {history.map((j) => (
        <Artifact key={j.id} job={j} />
      ))}
    </div>
  );
}
export function Releases({ project }: { project: string }) {
  const r = useRequest("overview", { action: "releaseList" });
  const [key, select] = useState("");
  const list = rows(r.data.projects),
    id =
      key ||
      r.data.active ||
      list.find((p) => p.key === project)?.key ||
      list[0]?.key;
  return (
    <>
      <h2>Release Manager</h2>
      {r.info}
      {id ? (
        <>
          <Choice
            label="Release project"
            value={id}
            onChange={select}
            options={Object.fromEntries(list.map((p) => [p.key, p.repository]))}
          />
          <ReleasePlan key={id} id={id} tools={r.data.tools} />
        </>
      ) : (
        <p>No linked Flutter projects.</p>
      )}
    </>
  );
}

const approvalItems = [
  ["notes", "Changelog checked"],
  ["artifact", "Build and SHA-256 verified"],
  ["approval", "Publication released"],
] as const;

function ReleaseApproval({
  phrase,
  busy,
  publish,
}: {
  phrase: string;
  busy: boolean;
  publish: (checks: string[], confirmation: string) => void;
}) {
  const [checked, mark] = useState<Set<string>>(new Set());
  const [confirmation, enter] = useState("");
  const checks = approvalItems
    .filter(([key]) => checked.has(key))
    .map(([key]) => key);
  const ready =
    !busy && checks.length === approvalItems.length && confirmation === phrase;
  return (
    <form
      className="card"
      onSubmit={(event) => {
        event.preventDefault();
        if (ready && confirm(phrase + " Release now on GitHub?"))
          publish(checks, confirmation);
      }}
    >
      <h2>Manual release</h2>
      {approvalItems.map(([key, label]) => (
        <label key={key}>
          <input
            required
            type="checkbox"
            checked={checked.has(key)}
            onChange={(event) => {
              const next = new Set(checked);
              if (event.currentTarget.checked) next.add(key);
              else next.delete(key);
              mark(next);
            }}
          />
          {label}
        </label>
      ))}
      <label>
        Enter {phrase} to confirm
        <input
          required
          autoComplete="off"
          name="confirm"
          value={confirmation}
          onChange={(e) => enter(e.currentTarget.value)}
        />
      </label>
      {confirmation && confirmation !== phrase && (
        <small role="alert">Confirmation does not match.</small>
      )}
      <button disabled={!ready}>Publishing on GitHub</button>
    </form>
  );
}
