import { useState } from "react";
import type { Row, Project } from "./api";
import { Choice, Modal } from "./ui";

export function Progress({ plan: p }: { plan: Row }) {
  return (
    <div className="stack">
      <strong>
        {p.goal} · {p.project}
        {p.closed ? " · Completed" : ""}
      </strong>
      <small>
        {p.start} – {p.end}
      </small>
      <progress
        aria-label={"Progress " + p.goal}
        className="w-full accent-brand"
        value={p.done}
        max={p.total || 1}
      />
      <div className="row text-sm">
        <span>
          {p.total
            ? p.done + " of " + p.total + " done"
            : "No active cards"}
        </span>
        <span>{p.overdue} overdue</span>
        <span>{p.blocked} blocked</span>
        <span>{p.archived} archived</span>
      </div>
    </div>
  );
}

type Props = {
  plans: Row[];
  tasks: Row[];
  projects: Project[];
  can: boolean;
  filter: string;
  select: (value: string) => void;
  save: (r: Row) => Promise<boolean>;
};
export default function Milestones({
  plans,
  tasks,
  projects,
  can,
  filter,
  select,
  save,
}: Props) {
  const [form, set] = useState<Row>(),
    [busy, wait] = useState(false),
    [error, fail] = useState("");
  const selected = plans.find((p) => String(p.id) === filter);
  function open(plan?: Row, closing = false) {
    const project = plan?.project ?? projects[0]?.key;
    const options = tasks.filter(
      (t) => !t.archived && (t.milestone == null || t.milestone === plan?.id),
    );
    set({
      project,
      goal: plan?.goal ?? "",
      start: plan?.start ?? "",
      end: plan?.end ?? "",
      plan,
      closing,
      options,
      ids: plan
        ? options.filter((t) => t.milestone === plan.id).map((t) => t.id)
        : [],
      pending: plan ? tasks.filter((t) => plan.pending.includes(t.id)) : [],
      targets: closing
        ? plans.filter(
            (p) => !p.closed && p.project === project && p.start > plan!.end,
          )
        : [],
      target: "",
    });
    fail("");
  }
  async function submit() {
    if (!form || busy) return;
    const { plan, project, goal, start, end, options, ids, closing } = form;
    const target = form.targets.find((p: Row) => String(p.id) === form.target);
    const base = {
      project,
      milestone: plan?.id ?? null,
      token: plan?.token ?? null,
    };
    wait(true);
    const ok = await save(
      closing
        ? {
            ...base,
            action: "closeMilestone",
            confirm: true,
            target: target?.id ?? null,
            targetToken: target?.token ?? null,
          }
        : {
            ...base,
            action: "saveMilestone",
            goal,
            start,
            end,
            cards: options
              .filter((t: Row) => ids.includes(t.id))
              .map(({ id, revision }: Row) => ({ id, revision })),
          },
    );
    wait(false);
    if (ok) {
      set(undefined);
      if (closing) select(target ? String(target.id) : "backlog");
    } else
      fail(
        "Planning not stored. Please close and check the current status.",
      );
  }
  return (
    <section className="card stack">
      <div className="row justify-between">
        <h2>Sprint planning</h2>
        <Choice
          label="Milestone"
          value={filter}
          onChange={select}
          options={{
            "": "All cards",
            backlog: "Backlog",
            ...Object.fromEntries(
              plans.map((p) => [
                p.id,
                p.goal +
                  " · " +
                  p.project +
                  " #" +
                  p.id +
                  (p.closed ? " · Completed" : ""),
              ]),
            ),
          }}
        />
        {can && projects.length > 0 && (
          <button onClick={() => open()}>New milestone</button>
        )}
      </div>
      {selected && (
        <>
          <Progress plan={selected} />
          {can && !selected.closed && (
            <div className="row">
              <button onClick={() => open(selected)}>Edit</button>
              <button onClick={() => open(selected, true)}>
                Check completion
              </button>
            </div>
          )}
        </>
      )}
      {!filter &&
        plans
          .filter((p) => !p.closed)
          .map((p) => (
            <button
              key={p.id}
              className="text-left justify-start"
              onClick={() => select(String(p.id))}
            >
              <Progress plan={p} />
            </button>
          ))}
      {form && (
        <Modal
          title={
            form.closing
              ? "Check completion"
              : form.plan
                ? "Processing of milestones"
                : "New milestone"
          }
          close={() => {
            if (!busy) set(undefined);
          }}
        >
          <form
            className="stack"
            onSubmit={(e) => {
              e.preventDefault();
              void submit();
            }}
          >
            {error && <p role="alert">{error}</p>}
            {form.closing ? (
              <>
                <Progress plan={form.plan} />
                <strong>{form.pending.length} move open cards</strong>
                {form.pending.map((t: Row) => (
                  <div key={t.id}>
                    #{t.id} {t.title}
                    {t.blocked ? " · Blocked" : ""}
                  </div>
                ))}
                <small>
                  Filed and archived cards remain assigned.
                </small>
                {form.pending.length > 0 && (
                  <Choice
                    label="Objective of carry-over"
                    value={form.target}
                    onChange={(target) => set({ ...form, target })}
                    options={{
                      "": "Back to the backlog",
                      ...Object.fromEntries(
                        form.targets.map((p: Row) => [
                          p.id,
                          p.goal + " · " + p.start + " #" + p.id,
                        ]),
                      ),
                    }}
                  />
                )}
              </>
            ) : (
              <>
                {!form.plan && (
                  <Choice
                    label="Project for milestone"
                    value={form.project}
                    options={Object.fromEntries(
                      projects.map((p) => [p.key, p.repository]),
                    )}
                    onChange={(project) => set({ ...form, project, ids: [] })}
                  />
                )}
                <label>
                  Delivery target
                  <input
                    className="w-full"
                    required
                    maxLength={140}
                    value={form.goal}
                    onChange={(e) => set({ ...form, goal: e.target.value })}
                  />
                </label>
                <div className="row">
                  <label>
                    Starting date
                    <input
                      type="date"
                      required
                      value={form.start}
                      onChange={(e) => set({ ...form, start: e.target.value })}
                    />
                  </label>
                  <label>
                    End date
                    <input
                      type="date"
                      required
                      min={form.start}
                      value={form.end}
                      onChange={(e) => set({ ...form, end: e.target.value })}
                    />
                  </label>
                </div>
                <small>
                  Active cards from this milestone and the backlog.
                  De-selected cards go back to the backlog.
                </small>
                <div className="stack max-h-60 overflow-y-auto">
                  {form.options
                    .filter((t: Row) => t.project === form.project)
                    .map((t: Row) => (
                      <label key={t.id}>
                        <input
                          type="checkbox"
                          checked={form.ids.includes(t.id)}
                          onChange={(e) =>
                            set({
                              ...form,
                              ids: e.target.checked
                                ? [...form.ids, t.id]
                                : form.ids.filter((id: number) => id !== t.id),
                            })
                          }
                        />{" "}
                        #{t.id} {t.title}
                      </label>
                    ))}
                </div>
              </>
            )}
            <div className="row">
              <button
                disabled={busy}
                type="button"
                onClick={() => set(undefined)}
              >
                Cancel
              </button>
              <button className="primary" disabled={busy || !form.goal.trim()}>
                {form.closing ? "Confirm closeout" : "Save planning"}
              </button>
            </div>
          </form>
        </Modal>
      )}
    </section>
  );
}
