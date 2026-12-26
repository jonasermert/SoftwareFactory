import GithubLogin from "./GithubLogin";
import { Progress } from "./Milestones";
import { useEffect, useRef, useState } from "react";
import {
  LayoutDashboard,
  FolderGit2,
  Kanban,
  Network,
  History,
  GitBranch,
  ChartColumn,
  BookOpen,
  Bell,
  RefreshCw,
  UserRound,
  SquareTerminal,
} from "lucide-react";
import { api, Failure, type Row, type Snapshot } from "./api";
import {
  Brand,
  Choice,
  Search,
  Footer,
  Modal,
  fields,
  rows,
  Details,
} from "./ui";
import Tasks from "./Tasks";
import Account from "./Account";
import Reports from "./Reports";
import ProjectTerminal from "./ProjectTerminal";
import Projects from "./Projects";
const pages = [
  "Overview",
  "Projects",
  "Tasks",
  "Agents",
  "Runs",
  "GitHub",
  "Analysis",
  "Knowledge",
  "Terminal",
];
const icons = [
  LayoutDashboard,
  FolderGit2,
  Kanban,
  Network,
  History,
  GitBranch,
  ChartColumn,
  BookOpen,
  SquareTerminal,
];
type Notice = {
  project: string;
  text: string;
  problem: boolean;
  read: boolean;
  page: number;
  tab: string;
};
function changes(old: Snapshot | undefined, next: Snapshot) {
  const news: Notice[] = [];
  for (const key of ["tasks", "runs", "monitorAlerts", "securityAlerts"]) {
    const seen = new Set(rows(old?.[key]).map((r) => JSON.stringify(r)));
    if (!old && key !== "securityAlerts") continue;
    for (const r of rows(next[key]))
      if (!seen.has(JSON.stringify(r)))
        news.push({
          project: r.project || r.key,
          read: false,
          page: key === "tasks" ? 2 : key === "runs" ? 4 : 1,
          tab: key === "securityAlerts" ? "Security" : "Monitoring",
          problem: key !== "tasks" && r.status !== "passed",
          text: [
            r.project || r.key,
            r.title || r.package || r.mode || r.runId,
            r.state || r.status || r.severity || r.warning || "Error",
            r.advisory,
            r.recordedAt,
          ]
            .filter(Boolean)
            .join(" · "),
        });
  }
  return news;
}
export default function Dashboard() {
  const [linkedTask, openLinkedTask] = useState<number>();
  const [query, search] = useState("");
  const [data, set] = useState<Snapshot>(),
    last = useRef<Snapshot | undefined>(undefined);
  const [tools, setTools] = useState<boolean>();
  const [github, setGithub] = useState(false);
  const [login, auth] = useState(""),
    [error, fail] = useState(""),
    [busy, wait] = useState(false);
  const [page, go] = useState(0),
    [project, scope] = useState(""),
    [dialog, open] = useState(""),
    [interval, rate] = useState("15"),
    [feed, notify] = useState<Notice[]>([]),
    [problems, limit] = useState(false),
    [tab, showTab] = useState("Repositories");
  useEffect(() => {
    if (page === 2) openLinkedTask(undefined);
  }, [page]);
  const queue = useRef(Promise.resolve()),
    failures = useRef(0);
  function load(action?: Row) {
    const result = queue.current.then(async () => {
      wait(true);
      try {
        const next = await api<Snapshot>(action ? "tasks" : "snapshot", action);
        const news = changes(last.current, next);
        notify((prev) =>
          [...news, ...prev]
            .filter(
              (n) =>
                next.projects.some((p) => p.key === n.project) &&
                (n.page !== 1 || next.user.role === "admin"),
            )
            .slice(0, 50),
        );
        last.current = next;
        set(next);
        scope((p) => (next.projects.some((r) => r.key === p) ? p : ""));
        auth("");
        fail("");
        failures.current = 0;
        return true;
      } catch (e) {
        if (e instanceof Failure && e.code === 304) {
          failures.current = 0;
          fail("");
          return true;
        }
        if (e instanceof Failure && e.code === 401) {
          auth(e.message);
          setTools(e.localTools);
          setGithub(e.github);
          set(undefined);
          return false;
        }
        if (e instanceof Failure && e.code === 409) {
          void load();
          return false;
        }
        failures.current++;
        fail(
          action
            ? "Amendment not confirmed. Please check."
            : "Interrupted connection. The last stand remains visible.",
        );
        return false;
      } finally {
        wait(false);
      }
    });
    queue.current = result.then(() => {});
    return result;
  }
  useEffect(() => {
    let stopped = false,
      timer: number;
    async function poll() {
      clearTimeout(timer);
      if (stopped || document.hidden || login) return;
      await load();
      if (!stopped && +interval)
        timer = window.setTimeout(
          poll,
          Math.min(120, +interval * 2 ** failures.current) * 1000,
        );
    }
    if (!+interval && last.current) return;
    void poll();
    document.addEventListener("visibilitychange", poll);
    return () => {
      stopped = true;
      clearTimeout(timer);
      document.removeEventListener("visibilitychange", poll);
    };
  }, [interval, login]);
  if (!data && github && login)
    return (
      <main className="mx-auto max-w-md min-h-dvh p-5 stack">
        <Brand />
        <GithubLogin onLogin={() => load()} />
        <Footer />
      </main>
    );
  if (!data)
    return (
      <main className="mx-auto max-w-md min-h-dvh p-5 stack">
        <Brand />
        <form
          className="card my-auto p-7"
          onSubmit={async (e) => {
            e.preventDefault();
            fail("");
            wait(true);
            try {
              if (login === "login")
                await api("login", fields(e.currentTarget));
              await load();
            } catch {
              fail(
                "Failed notification. Check access data or try again later.",
              );
            } finally {
              wait(false);
            }
          }}
        >
          <h1>
            {login === "setup"
              ? "Setting up first account"
              : login
                ? "Sign in"
                : "Loading dashboard"}
          </h1>
          {login && tools !== undefined && (
            <small>
              {tools
                ? "Web · Board and local exams are activated. Check SDK and access after logging in."
                : "Web · Board and reports. Local tests are deactivated."}
            </small>
          )}
          {login === "setup" ? (
            <>
              <p>
                Create the first administrator in the terminal on the server.
              </p>
              <code>python -m scripts.access init-admin admin</code>
              <p>Select “Check again”, sign in and open the setup check in the overview.</p>
            </>
          ) : (
            login && (
              <>
                <input
                  aria-label="Username"
                  name="name"
                  autoComplete="username"
                  required
                  placeholder="Username"
                />
                <input
                  aria-label="Password"
                  name="password"
                  autoComplete="current-password"
                  type="password"
                  required
                  placeholder="Password"
                />
              </>
            )
          )}
          {error && <p role="alert">{error}</p>}
          <button disabled={busy} className="primary">
            {login === "login" ? "Open dashboard" : "Check again"}
          </button>
        </form>
        <Footer />
      </main>
    );
  const scoped = (items: Row[]) =>
    items.filter((r) => !project || r.project === project);
  const tasks = scoped(data.tasks),
    runs = scoped(data.runs),
    active = tasks.filter((t) => !t.archived);
  const navigate = (key: string, n: number) => {
    scope(key);
    go(n);
  };
  return (
    <div className="lg:grid lg:grid-cols-[235px_1fr] min-h-dvh">
      <aside className="p-5 bg-[#141415] border-line border-b lg:border-r lg:sticky lg:top-0 lg:h-dvh lg:overflow-auto">
        <Brand />
        <nav className="mt-5 flex lg:flex-col gap-1 overflow-x-auto">
          {pages.map((p, i) => {
            if (i === 8 && data.user.role !== "admin") return null;
            const Icon = icons[i];
            return (
              <button
                key={p}
                aria-pressed={i === page}
                className="justify-start shrink-0 border-transparent bg-transparent py-3"
                onClick={() => go(i)}
              >
                <Icon size={18} />
                {p}
              </button>
            );
          })}
        </nav>
      </aside>
      <main className="stack p-4 md:p-8 max-w-[1500px] w-full mx-auto">
        <header className="row justify-between mb-3">
          <h1>{pages[page]}</h1>
          <div className="row">
            <button
              aria-label="Refresh"
              disabled={busy}
              onClick={() => load()}
            >
              <RefreshCw size={16} />
            </button>
            <button aria-label="Activity" onClick={() => open("Activity")}>
              <Bell size={16} />
              {feed.filter((n) => !n.read).length}
            </button>
            <button onClick={() => open("Account")}>
              <UserRound size={16} />
              {data.user.display}
            </button>
          </div>
        </header>
        {page !== 3 && (
          <div className="row justify-between">
            <div className="row min-w-0 max-w-full">
              <button
                onClick={() => {
                  search("");
                  open("Find project");
                }}
              >
                Find project
              </button>
              <Choice
                label="Project"
                value={
                  project ||
                  ([5, 7].includes(page) ? data.projects[0]?.key || "" : "")
                }
                options={{
                  ...([5, 7].includes(page) ? {} : { "": "All projects" }),
                  ...Object.fromEntries(
                    data.projects.map((p) => [p.key, p.repository]),
                  ),
                }}
                onChange={scope}
              />
            </div>
            <small>
              {interval === "0"
                ? "Pausage"
                : "Active · all " + interval + " s"}{" "}
              · {data.user.role}
            </small>
          </div>
        )}
        {error && <p role="alert">{error}</p>}
        {dialog && (
          <Modal title={dialog} close={() => open("")}>
            {dialog === "Find project" ? (
              <div className="stack">
                <Search
                  label="Project name or repository"
                  value={query}
                  onChange={search}
                />
                {![5, 7].includes(page) && (
                  <button
                    onClick={() => {
                      scope("");
                      open("");
                    }}
                  >
                    All projects
                  </button>
                )}
                {data.projects
                  .filter((p) =>
                    [p.key, p.name, p.repository]
                      .join(" ")
                      .toLowerCase()
                      .includes(query.trim().toLowerCase()),
                  )
                  .map((p) => (
                    <button
                      key={p.key}
                      onClick={() => {
                        scope(p.key);
                        open("");
                      }}
                    >
                      {p.key} · {p.repository}
                    </button>
                  ))}
              </div>
            ) : dialog === "Account" ? (
              <Account data={data} refresh={() => load()} />
            ) : (
              <div className="stack">
                <Choice
                  label="Refresh interval"
                  value={interval}
                  options={{
                    0: "Pausage",
                    5: "5 Seconds",
                    15: "15 Seconds",
                    30: "30 Seconds",
                    60: "1 Minute",
                  }}
                  onChange={rate}
                />
                <button
                  aria-pressed={problems}
                  onClick={() => limit(!problems)}
                >
                  Only problems
                </button>
                <button
                  onClick={() =>
                    notify(feed.map((n) => ({ ...n, read: true })))
                  }
                >
                  Mark all as read
                </button>
                {feed
                  .filter((n) => !problems || n.problem)
                  .map((n, i) => (
                    <button
                      key={i}
                      className={n.read ? "text-zinc-400" : "text-brand"}
                      onClick={() => {
                        notify(
                          feed.map((a) => (a === n ? { ...a, read: true } : a)),
                        );
                        if (n.page === 1) showTab(n.tab);
                        navigate(n.project, n.page);
                        open("");
                      }}
                    >
                      {n.text}
                    </button>
                  ))}
              </div>
            )}
          </Modal>
        )}
        {page === 0 ? (
          <>
            {data.user.role === "admin" && data.firstRun && (
              <section className="card stack">
                <h2>Your first factory order</h2>
                <p>
                  {data.firstRun === "task"
                    ? "Check the setup first. Then create a new card under Tasks with project, goal and expected result."
                    : "Select “Work order” on an open card. Enter the issue number, goal, scope, acceptance criteria, limits and tests. Check the draft before release."}
                </p>
                <div className="row">
                  <button onClick={() => { showTab("Setup"); navigate("", 1); }}>
                    Check setup
                  </button>
                  <button className="primary" onClick={() => navigate("", 2)}>
                    {data.firstRun === "task" ? "Create task" : "Responsibilities"}
                  </button>
                </div>
              </section>
            )}
            <div className="grid gap-3 grid-cols-2 lg:grid-cols-4">
              {[
                ["Projects", project ? 1 : data.projects.length, 1],
                [
                  "Open tasks",
                  active.filter((t) => t.state !== "done").length,
                  2,
                ],
                [
                  "Passed",
                  runs.filter((r) => r.status === "passed").length,
                  4,
                ],
                ["Runs", runs.length, 4],
              ].map(([label, n, i]) => (
                <button
                  key={label}
                  className="card flex-col items-start"
                  onClick={() => go(+i)}
                >
                  <small>{label}</small>
                  <strong className="text-4xl text-brand">{n}</strong>
                </button>
              ))}
            </div>
            {scoped(data.milestones ?? [])
              .filter((p) => !p.closed)
              .map((p) => (
                <article key={p.id} className="card">
                  <Progress plan={p} />
                </article>
              ))}
            {!!runs.length && (
              <div className="card stack">
                <h2>Recent checks</h2>
                <div className="flex gap-1">
                  {runs
                    .slice(0, 20)
                    .reverse()
                    .map((r, i) => (
                      <button
                        key={i}
                        title={
                          r.project + " · " + r.status + " · " + r.recordedAt
                        }
                        aria-label={r.project + " · " + r.status}
                        onClick={() => navigate(r.project, 4)}
                        className={
                          "p-0 h-8 flex-1 " +
                          (r.status === "passed" ? "bg-brand" : "bg-red-400")
                        }
                      />
                    ))}
                </div>
                <small>
                  Oldest on the left · Orange passed · Red not passed
                </small>
              </div>
            )}
            {[...rows(data.monitorAlerts), ...rows(data.securityAlerts)].map(
              (a, i) => (
                <div className="card border-brand" key={i}>
                  <Details
                    value={a}
                    title={
                      "Warning · " +
                      (a.key || a.project) +
                      " · " +
                      (a.package || a.mode)
                    }
                  />
                </div>
              ),
            )}
            <div className="cards">
              {["Tasks", "Last runs"].map((title, i) => (
                <section className="card stack" key={title}>
                  <div className="row justify-between">
                    <h2>{title}</h2>
                    <button onClick={() => go(i ? 4 : 2)}>
                      {i ? "All runs" : "Open board"} →
                    </button>
                  </div>
                  {(i ? runs : active).slice(0, 6).map((r, j) => (
                    <div className="border-t border-line pt-3" key={j}>
                      <h3>{r.title || r.project}</h3>
                      <small>
                        {i ? r.recordedAt : r.project} · {r.state || r.status}
                      </small>
                    </div>
                  ))}
                  {!(i ? runs : active).length && <small>No entries</small>}
                </section>
              ))}
            </div>
          </>
        ) : page === 1 ? (
          <Projects
            tab={tab}
            change={showTab}
            data={data}
            project={project}
            navigate={navigate}
          />
        ) : page === 2 ? (
          <Tasks
            key={data.user.sid}
            setProject={scope}
            refresh={() => load()}
            refreshViews={async (action) =>
              (await load(action)) ? last.current?.views : undefined
            }
            initialId={linkedTask}
            data={data}
            tasks={tasks}
            project={project}
            save={load}
          />
        ) : page === 3 ? (
          <div className="cards">
            {data.agents.map((a) => (
              <article className="card" key={a.name}>
                <h2>{a.name}</h2>
                <small>
                  {a.role} · {a.runner}
                </small>
                <p className="mt-3">{a.description}</p>
              </article>
            ))}
          </div>
        ) : page === 8 ? (
          data.user.role === "admin" && <ProjectTerminal key={data.user.sid + ":" + project} initial={project} />
        ) : (
          <Reports
            key={page + ":" + project}
            page={page}
            runs={runs}
            project={project}
            projects={data.projects}
            canImport={data.user.role !== "viewer"}
            openTask={async (key, id) => {
              if (
                !(await load()) ||
                !last.current?.tasks.some(
                  (t) => t.id === id && t.project === key,
                )
              )
                throw Error("Card not available. Please update.");
              openLinkedTask(id);
              navigate(key, 2);
            }}
          />
        )}
        <Footer />
      </main>
    </div>
  );
}
