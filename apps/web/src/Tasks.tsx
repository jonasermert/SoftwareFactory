import Approvals from "./Approvals";
import WorkOrder from "./WorkOrder";
import Milestones from "./Milestones";
import { useEffect, useState } from "react";
import Markdown from "react-markdown";
import { safe, type Snapshot, type Row } from "./api";
import { Choice, Modal, Search, fields, rows, matches } from "./ui";
const states: Record<string, string> = {
  todo: "Open",
  doing: "In work",
  done: "Done",
};
const priorities = {
  low: "Low",
  normal: "Normal",
  high: "High",
  critical: "Critical",
};
function downstream(tasks: Row[], id?: number) {
  const skip = new Set<number>();
  if (id == null) return skip;
  const byId = new Map(tasks.map((r) => [r.id, r]));
  const todo = [id];
  while (todo.length) {
    const key = todo.pop()!;
    if (skip.has(key)) continue;
    skip.add(key);
    todo.push(...(byId.get(key)?.successors ?? []));
  }
  return skip;
}

function Requirements({
  task,
  tasks,
  change,
}: {
  task: Row;
  tasks: Row[];
  change?: (ids: number[]) => void;
}) {
  const selected: number[] = task.dependsOn ?? [];
  const excluded = change ? downstream(tasks, task.id) : new Set();
  const choices = change
    ? tasks.filter(
        (r) =>
          r.project === task.project &&
          !r.archived &&
          !excluded.has(r.id) &&
          !selected.includes(r.id),
      )
    : [];
  const linked = selected
    .map((id) => tasks.find((r) => r.id === id && r.project === task.project))
    .filter((r): r is Row => !!r);
  const pending = linked.filter((r) => r.state !== "done" || r.blocked);
  if (!change && !selected.length && !task.archiveLocked) return null;
  return (
    <div className="stack text-sm">
      {pending.length > 0 && (
        <strong className="text-brand">
          Blocked · Wait for{" "}
          {pending.map((r) => "#" + r.id + " " + r.title).join(", ")}
        </strong>
      )}
      {!change && !pending.length && linked.length > 0 && (
        <small>
          Conditions met · {linked.map((r) => "#" + r.id).join(", ")}
        </small>
      )}
      {task.archiveLocked && (
        <small>
          Archiving blocked · Condition for{" "}
          {task.successors.map((id: number) => "#" + id).join(", ")}
        </small>
      )}
      {change && (
        <>
          <label>
            Conditions
            <select
              aria-label="Adding condition"
              className="w-full"
              value=""
              disabled={!choices.length}
              onChange={(e) => change([...selected, Number(e.target.value)])}
            >
              <option value="">
                {choices.length
                  ? "Adding a map …"
                  : "No other card available"}
              </option>
              {choices.map((r) => (
                <option key={r.id} value={r.id}>
                  #{r.id} {r.title}
                </option>
              ))}
            </select>
          </label>
          {linked.map((r) => (
            <div key={r.id} className="row justify-between">
              <span>
                #{r.id} {r.title} · {r.blocked ? "Blocked" : states[r.state]}
                {r.archived ? " · Archive" : ""}
              </span>
              <button
                type="button"
                aria-label={"Remove prerequisite #" + r.id}
                onClick={() => change(selected.filter((id) => id !== r.id))}
              >
                Remove
              </button>
            </div>
          ))}
        </>
      )}
    </div>
  );
}
function IssueSource({ task }: { task: Row }) {
  const issue = task.issue;
  if (!issue) return null;
  return (
    <div className="stack text-sm">
      <a
        href={safe(
          "https://github.com/" + issue.repository + "/issues/" + issue.number,
        )}
        target="_blank"
        rel="noreferrer"
      >
        Source · {issue.repository} #{issue.number} ↗
      </a>
      <small>
        Last call · {new Date(issue.fetchedAt).toLocaleString("en-US")}
        {issue.stale && " · Stale"}
      </small>
    </div>
  );
}
export default function Tasks({
  initialId,
  setProject,
  refreshViews,
  refresh,
  data,
  tasks,
  project,
  save,
}: {
  initialId?: number;
  setProject: (key: string) => void;
  refresh: () => Promise<boolean>;
  refreshViews: (action: Row) => Promise<Row[] | undefined>;
  data: Snapshot;
  tasks: Row[];
  project: string;
  save: (r: Row) => Promise<boolean>;
}) {
  const plans = rows(data.milestones).filter(
    (p) => !project || p.project === project,
  );
  const [filterPlan, selectPlan] = useState("");
  const [center, showCenter] = useState(false);
  const [orderTask, openOrder] = useState<Row>();
  const initial = tasks.find((r) => r.id === initialId);
  const [q, search] = useState(""),
    [archive, toggle] = useState(Boolean(initial?.archived)),
    [blocked, onlyBlocked] = useState(false),
    [late, overdue] = useState(false),
    [priority, filter] = useState(""),
    [agent, worker] = useState(""),
    [t, edit] = useState<Row | undefined>(initial),
    [error, fail] = useState(""),
    [busy, wait] = useState(false);
  const can = data.user.role !== "viewer",
    admin = ["admin", "operator"].includes(data.user.role);
  const [sort, order] = useState("newest"),
    [viewId, pick] = useState<number>(),
    [name, rename] = useState(""),
    [message, tell] = useState("");
  const views = data.views ?? [];
  const active = views.find((v) => v.id === viewId);
  const reason = active?.reason || (viewId && !active ? "deleted" : "");
  function apply(v?: Row) {
    const f = v?.filters ?? {};
    pick(v?.id);
    rename(v?.name ?? "");
    setProject(f.project || "");
    search(f.search || "");
    toggle(!!f.archive);
    onlyBlocked(!!f.blocked);
    overdue(!!f.overdue);
    filter(f.priority || "");
    worker(f.agent || "");
    selectPlan(f.milestone || "");
    order(f.sort || "newest");
    tell("");
    edit(undefined);
  }
  async function change(action: string, v?: Row) {
    if (busy) return;
    const filters = {
      project,
      priority,
      overdue: late,
      archive,
      blocked,
      milestone: filterPlan,
      agent,
      search: q,
      sort,
    };
    wait(true);
    tell("");
    const next = await refreshViews({
      action,
      view: v?.id ?? null,
      ...(action === "openView" ? {} : { revision: v?.revision ?? null }),
      ...(action === "saveView" ? { filters, name: name.trim() } : {}),
    });
    wait(false);
    if (!next) {
      tell(
        "View not available. Check name, release and current status.",
      );
      return;
    }
    if (action === "deleteView") apply();
    else if (action === "saveView")
      apply(next.find((item) => item.name === name.trim()));
    else if (action === "openView")
      apply(next.find((item) => item.id === v?.id));
    else tell(v ? "Start view set." : "Start view removed.");
  }
  useEffect(() => {
    const start = views.find((v) => v.startup);
    if (start && !initialId && !project) void change("openView", start);
  }, []);
  useEffect(() => {
    selectPlan((value) =>
      plans.some((p) => String(p.id) === value) || value === "backlog"
        ? value
        : "",
    );
  }, [project]);
  const filtered = tasks.filter(
    (r) =>
      (!filterPlan ||
        (filterPlan === "backlog"
          ? r.milestone == null
          : String(r.milestone) === filterPlan)) &&
      r.archived === archive &&
      (!blocked || r.blocked) &&
      matches([r.title, r.description, r.category, r.agent, r.labels], q) &&
      (!priority || priority === r.priority) &&
      (!agent || agent === r.agent) &&
      (!late ||
        (r.state !== "done" &&
          r.due &&
          r.due < new Date().toLocaleDateString("sv-SE"))),
  );
  const rank = ["critical", "high", "normal", "low"];
  filtered.sort(
    (a, b) =>
      (sort === "oldest"
        ? a.id - b.id
        : sort === "due"
          ? (a.due || "9999-99-99").localeCompare(b.due || "9999-99-99")
          : sort === "priority"
            ? rank.indexOf(a.priority) - rank.indexOf(b.priority)
            : 0) || b.id - a.id,
  );
  const agents = Object.fromEntries(data.agents.map((a) => [a.name, a.name]));
  async function write(body: Row) {
    if (busy) return;
    wait(true);
    fail("");
    if (await save(body)) edit(undefined);
    else
      fail(
        "Not saved. Check the current status and reopen the card.",
      );
    wait(false);
  }
  function patch(r: Row, patch: Row) {
    return write({ id: r.id, revision: r.revision, patch });
  }
  function start(r: Row) {
    fail("");
    edit({ ...r });
  }
  return (
    <>
      <div className="row">
        <button onClick={() => showCenter(true)}>Approval center</button>
      </div>
      {center && (
        <Approvals
          key={data.user.sid}
          project={project}
          close={() => showCenter(false)}
        />
      )}
      {orderTask &&
        !reason &&
        data.tasks.some(
          (r) => r.id === orderTask.id && r.project === orderTask.project,
        ) && (
          <WorkOrder
            task={orderTask}
            canEdit={can}
            close={() => openOrder(undefined)}
            refresh={refresh}
          />
        )}
      {data.views && (
        <section className="card stack">
          <div className="row">
            <Choice
              label="Personal view"
              value={active ? String(active.id) : ""}
              options={{
                "": "Standard view",
                ...Object.fromEntries(
                  views.map((v) => [v.id, (v.startup ? "★ " : "") + v.name]),
                ),
              }}
              onChange={(id) =>
                id
                  ? change(
                      "openView",
                      views.find((v) => String(v.id) === id),
                    )
                  : apply()
              }
            />
            <Choice
              label="Sorting"
              value={sort}
              options={{
                newest: "Latest first",
                oldest: "Oldest first",
                priority: "Priority first",
                due: "Duration date",
              }}
              onChange={order}
            />
            <button disabled={busy} onClick={() => apply()}>
              Reset
            </button>
          </div>
          <details>
            <summary className="cursor-pointer">Managing views</summary>
            <div className="row mt-3">
              <input
                aria-label="View name"
                placeholder="View name"
                maxLength={60}
                value={name}
                onChange={(e) => rename(e.target.value)}
              />
              <button
                className="primary"
                disabled={busy || !name.trim() || !!reason}
                onClick={() => change("saveView")}
              >
                Newly save
              </button>
              {active && (
                <>
                  <button
                    disabled={busy || !name.trim() || !!reason}
                    onClick={() => change("saveView", active)}
                  >
                    Save changes
                  </button>
                  <button
                    disabled={busy}
                    onClick={() =>
                      change("defaultView", active.startup ? undefined : active)
                    }
                  >
                    {active.startup
                      ? "Remove start view"
                      : "As a start view"}
                  </button>
                  <button
                    disabled={busy}
                    onClick={() => {
                      if (confirm("Delete personal view?"))
                        void change("deleteView", active);
                    }}
                  >
                    Delete view
                  </button>
                </>
              )}
            </div>
          </details>
          {message && <small role="status">{message}</small>}
          {reason && (
            <p role="status">
              {reason === "project"
                ? "Project Removed or No Longer Released."
                : reason === "closed"
                  ? "Milestone completed."
                  : reason === "missing"
                    ? "Milestone no longer available."
                    : "View has been deleted."}{" "}
              Please select or reset another view.
            </p>
          )}
        </section>
      )}
      {!reason && (
        <>
          <Milestones
            plans={plans}
            tasks={tasks}
            projects={data.projects.filter(
              (p) => !project || p.key === project,
            )}
            can={can}
            filter={filterPlan}
            select={selectPlan}
            save={save}
          />
          <div className="row">
            <Search value={q} onChange={search} />
            <Choice
              value={priority}
              onChange={filter}
              options={{ "": "All priorities", ...priorities }}
              label="Priority"
            />
            <Choice
              value={agent}
              onChange={worker}
              options={{ "": "All Workers", ...agents }}
              label="Worker"
            />
            <button
              disabled={archive}
              aria-pressed={late}
              onClick={() => overdue(!late)}
            >
              Overdue
            </button>
            <button
              aria-pressed={blocked}
              onClick={() => onlyBlocked(!blocked)}
            >
              Blocked
            </button>
            <button
              aria-pressed={archive}
              onClick={() => {
                toggle(!archive);
                overdue(false);
              }}
            >
              Archive
            </button>
            {can && (
              <button
                className="primary"
                onClick={() =>
                  start({ project: project || data.projects[0]?.key })
                }
              >
                New task
              </button>
            )}
          </div>
          {active && !filtered.length && (
            <p>
              No tasks for this view. Change or Reset Filters.
            </p>
          )}
          {!t && error && <p role="alert">{error}</p>}
          <div className="grid md:grid-cols-3 gap-3">
            {Object.entries(states).map(([s, name]) => (
              <section
                key={s}
                className="stack bg-zinc-950/40 rounded-xl p-3"
                onDragOver={(e) => e.preventDefault()}
                onDrop={(e) => {
                  const item = filtered.find(
                    (r) =>
                      String(r.id) === e.dataTransfer.getData("factory-task"),
                  );
                  if (
                    item &&
                    item.state !== s &&
                    can &&
                    !archive &&
                    (!item.blocked || s === "todo")
                  )
                    patch(item, { state: s });
                }}
              >
                <h2>
                  {name} · {filtered.filter((r) => r.state === s).length}
                </h2>
                {filtered
                  .filter((r) => r.state === s)
                  .map((r) => (
                    <article
                      key={r.id}
                      draggable={can && !archive}
                      onDragStart={(e) =>
                        e.dataTransfer.setData("factory-task", r.id)
                      }
                      className="card stack"
                    >
                      <small>
                        #{r.id} · {r.project}{" "}
                        {r.parent && " · Part of #" + r.parent}
                      </small>
                      <button
                        className="bg-transparent border-0 p-0 text-left justify-start text-base"
                        onClick={() => start(r)}
                      >
                        {r.title}
                      </button>
                      <small>
                        {[r.priority, r.category, ...r.labels, r.agent, r.due]
                          .filter(Boolean)
                          .join(" · ")}
                      </small>
                      {r.milestone != null && (
                        <small>
                          Milestone ·{" "}
                          {plans.find((p) => p.id === r.milestone)?.goal}
                        </small>
                      )}
                      <IssueSource task={r} />
                      {((can && !r.archived) || r.order) && (
                        <button onClick={() => openOrder(r)}>
                          Work order
                          {r.order
                            ? " · v" +
                              r.order.version +
                              " · " +
                              r.order.sha256.slice(0, 8)
                            : ""}
                        </button>
                      )}
                      {r.order && r.order.taskRevision !== r.revision && (
                        <small>Card since v{r.order.version} changed</small>
                      )}
                      <Requirements task={r} tasks={tasks} />
                      {rows(r.checklist).map((c, i) => (
                        <label key={i}>
                          <input
                            type="checkbox"
                            disabled={!can || archive || busy}
                            checked={c.done}
                            onChange={() =>
                              patch(r, {
                                checklist: r.checklist.map(
                                  (v: Row, j: number) =>
                                    i === j ? { ...v, done: !v.done } : v,
                                ),
                              })
                            }
                          />
                          {c.title}
                        </label>
                      ))}
                      <div className="row">
                        {can && !archive && (
                          <Choice
                            label="Status"
                            value={s}
                            options={
                              r.blocked
                                ? { todo: states.todo, [s]: name }
                                : states
                            }
                            onChange={(state) => patch(r, { state })}
                          />
                        )}
                        <button onClick={() => start(r)}>
                          History ·{" "}
                          {
                            rows(r.events).filter((e) => e.kind === "comment")
                              .length
                          }
                        </button>
                        {can && !archive && !r.parent && (
                          <button
                            onClick={() =>
                              start({ parent: r.id, project: r.project })
                            }
                          >
                            Sub-task
                          </button>
                        )}
                        {admin && (
                          <button
                            disabled={!archive && r.archiveLocked}
                            onClick={() => patch(r, { archived: !archive })}
                          >
                            {archive ? "Recovery" : "Archiving"}
                          </button>
                        )}
                      </div>
                    </article>
                  ))}
              </section>
            ))}
          </div>
        </>
      )}
      {t && !reason && (
        <Modal
          title={
            t.id
              ? "Task #" + t.id
              : t.parent
                ? "Sub-task for #" + t.parent
                : "New task"
          }
          close={() => edit(undefined)}
        >
          <IssueSource task={t} />
          {error && <p role="alert">{error}</p>}
          <form
            onSubmit={(e) => {
              e.preventDefault();
              const f = fields(e.currentTarget);
              const body = {
                ...f,
                dependsOn: t.dependsOn ?? [],
                labels: f.labels
                  .split(",")
                  .map((s) => s.trim())
                  .filter(Boolean),
                checklist: rows(t.checklist).filter((c) => c.title.trim()),
              };
              if (t.id) patch(t, body);
              else write({ ...body, project: t.project, parent: t.parent });
            }}
          >
            <fieldset className="stack" disabled={!can || t.archived || busy}>
              <Choice
                label="Repository"
                options={Object.fromEntries(
                  data.projects
                    .filter((p) => !(t.id || t.parent) || p.key === t.project)
                    .map((p) => [p.key, p.repository]),
                )}
                value={t.project}
                onChange={(project) => edit({ ...t, project, dependsOn: [] })}
              />
              <input
                name="title"
                defaultValue={t.title}
                placeholder="Title"
                required
                maxLength={140}
              />
              <Requirements
                task={t}
                tasks={data.tasks}
                change={
                  can && !t.archived
                    ? (dependsOn) => edit({ ...t, dependsOn })
                    : undefined
                }
              />
              <textarea
                name="description"
                placeholder="Description (Markdown))"
                value={t.description || ""}
                onChange={(e) => edit({ ...t, description: e.target.value })}
                maxLength={6000}
              />
              <div className="markdown">
                <Markdown
                  skipHtml
                  components={{
                    img: () => null,
                    a: ({ children }) => <span>{children}</span>,
                  }}
                >
                  {t.description}
                </Markdown>
              </div>
              <div className="row">
                <select name="priority" defaultValue={t.priority || "normal"}>
                  {Object.entries(priorities).map(([v, l]) => (
                    <option value={v} key={v}>
                      {l}
                    </option>
                  ))}
                </select>
                <select name="agent" defaultValue={t.agent}>
                  <option value="">Not a worker</option>
                  {Object.keys(agents).map((a) => (
                    <option key={a}>{a}</option>
                  ))}
                </select>
                <input type="date" name="due" defaultValue={t.due} />
              </div>
              <input
                name="category"
                placeholder="Category"
                defaultValue={t.category}
              />
              <input
                name="labels"
                placeholder="Labels, separated by comma"
                defaultValue={t.labels?.join(", ")}
              />
              {rows(t.checklist).map((c, i) => (
                <div className="row" key={i}>
                  <input
                    type="checkbox"
                    checked={c.done}
                    onChange={() =>
                      edit({
                        ...t,
                        checklist: t.checklist.with(i, { ...c, done: !c.done }),
                      })
                    }
                  />
                  <input
                    value={c.title}
                    placeholder="Checklist item"
                    onChange={(e) =>
                      edit({
                        ...t,
                        checklist: t.checklist.with(i, {
                          ...c,
                          title: e.target.value,
                        }),
                      })
                    }
                  />
                  <button
                    type="button"
                    onClick={() =>
                      edit({ ...t, checklist: t.checklist.toSpliced(i, 1) })
                    }
                  >
                    Remove
                  </button>
                </div>
              ))}
              <button
                type="button"
                onClick={() =>
                  edit({
                    ...t,
                    checklist: [
                      ...rows(t.checklist),
                      { title: "", done: false },
                    ],
                  })
                }
              >
                Add checklist item
              </button>
              {can && !t.archived && (
                <button className="primary">Save</button>
              )}
            </fieldset>
          </form>
          {t.id && (
            <div className="stack mt-4">
              <h2>Comments and progress</h2>
              {can && !t.archived && (
                <form
                  onSubmit={(e) => {
                    e.preventDefault();
                    write({
                      id: t.id,
                      revision: t.revision,
                      ...fields(e.currentTarget),
                    });
                  }}
                >
                  <textarea required name="comment" placeholder="Comments" />
                  <button disabled={busy}>Commentary</button>
                </form>
              )}
              {rows(t.events).map((e, i) => (
                <p key={i}>
                  <small>
                    {e.created} · {e.kind}
                  </small>
                  <br />
                  {e.message}
                </p>
              ))}
            </div>
          )}
        </Modal>
      )}
    </>
  );
}
