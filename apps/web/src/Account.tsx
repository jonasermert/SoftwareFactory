import { useState } from "react";
import type { Snapshot, Row } from "./api";
import { useRequest, fields, rows, Details, Search } from "./ui";
export default function Account({
  data,
  refresh,
}: {
  data: Snapshot;
  refresh: () => void;
}) {
  const r = useRequest("account", { action: "list" }),
    [edit, select] = useState<Row>(),
    [q, search] = useState("");
  const user = data.user;
  async function send(body: Row) {
    const result = await r.run(body);
    if (result) select(undefined);
    // Closing the dialog discards its local result. Reconcile a profile
    // write with the server even when its outcome is unknown to the dialog.
    if (result || body.action === "profile") refresh();
  }
  return (
    <div className="stack">
      {r.info}
      <form
        onSubmit={(e) => {
          e.preventDefault();
          send({ action: "profile", ...fields(e.currentTarget) });
        }}
      >
        <input
          name="display"
          aria-label="Display name"
          defaultValue={user.display}
          required
        />
        <button>Save display name</button>
      </form>
      {user.github ? (
        <p>GitHub · @{user.github}</p>
      ) : (
        <details>
          <summary>Change the password</summary>
          <form
            onSubmit={(e) => {
              e.preventDefault();
              send({ action: "password", ...fields(e.currentTarget) });
            }}
          >
            <input
              type="password"
              name="old"
              placeholder="Current password"
              required
            />
            <input
              type="password"
              minLength={15}
              maxLength={256}
              name="password"
              placeholder="New password · at least 15 characters"
              required
            />
            <button>Change password and sign out</button>
          </form>
        </details>
      )}
      <h2>Sessions</h2>
      {rows(r.data.sessions).map((s) => (
        <div key={s.id} className="row justify-between">
          {s.name} · until {new Date(s.expires * 1000).toLocaleString("en")}{" "}
          {s.id === user.sid ? (
            "(Current)"
          ) : (
            <button onClick={() => send({ action: "revoke", sid: s.id })}>
              Revoke
            </button>
          )}
        </div>
      ))}
      {user.role === "admin" && (
        <>
          <div className="row justify-between">
            <h2>User management</h2>
            <button onClick={() => select({ projects: [], enabled: true })}>
              Create account
            </button>
          </div>
          {rows(r.data.users)
            .filter((u) => u.name !== user.name)
            .map((u) => (
              <button key={u.name} onClick={() => select(u)}>
                {u.name} · {u.role} {u.enabled ? "" : "· locked"}
              </button>
            ))}
          {edit && (
            <form
              key={edit.name || "new"}
              onSubmit={(e) => {
                e.preventDefault();
                const f = fields(e.currentTarget);
                if (!f.github) delete f.github;
                send({
                  ...f,
                  action: edit.name ? "update" : "create",
                  projects: edit.projects,
                  enabled: !!f.enabled,
                });
              }}
            >
              <input
                name="name"
                required
                readOnly={!!edit.name}
                defaultValue={edit.name}
                placeholder="Username"
                pattern="[a-z][a-z0-9._\-]{2,39}"
              />
              {data.signIn === "github" ? (
                <input
                  name="github"
                  aria-label="GitHub username"
                  required={!edit.name || !!edit.github}
                  defaultValue={edit.github}
                  placeholder="GitHub username"
                  pattern="[a-zA-Z0-9][a-zA-Z0-9_\-]{0,38}"
                />
              ) : (
                <input
                  type="password"
                  name="password"
                  required={!edit.name}
                  minLength={15}
                  placeholder="Password · at least 15 characters"
                />
              )}
              <select name="role" defaultValue={edit.role || "viewer"}>
                {["viewer", "developer", "operator", "admin"].map((s) => (
                  <option key={s}>{s}</option>
                ))}
              </select>
              <label>
                <input
                  type="checkbox"
                  name="enabled"
                  defaultChecked={edit.enabled}
                />{" "}
                Active
              </label>
              <Search value={q} onChange={search} label="Project releases" />
              <div className="max-h-48 overflow-auto">
                {data.projects
                  .filter((p) =>
                    p.repository.toLowerCase().includes(q.toLowerCase()),
                  )
                  .map((p) => (
                    <label key={p.key}>
                      <input
                        type="checkbox"
                        checked={edit.projects.includes(p.key)}
                        onChange={(e) =>
                          select({
                            ...edit,
                            projects: e.target.checked
                              ? [...edit.projects, p.key]
                              : edit.projects.filter(
                                  (k: string) => k !== p.key,
                                ),
                          })
                        }
                      />
                      {p.repository}
                    </label>
                  ))}
              </div>
              <button className="primary" disabled={r.busy}>
                Save account
              </button>
            </form>
          )}
          <Details title="Audit protocol" value={r.data.audit} />
        </>
      )}
      <button onClick={() => send({ action: "logout" })}>Sign out</button>
    </div>
  );
}
