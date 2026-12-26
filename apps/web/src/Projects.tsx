import Backups from "./Backups";
import SetupCheck from "./SetupCheck";
import Acceptance from "./Acceptance";
import { useEffect, useState } from "react";
import { safe, type Snapshot, type Row } from "./api";
import {
  useRequest,
  Search,
  Choice,
  Tabs,
  fields,
  rows,
  matches,
  Details,
  Facts,
  Modal,
} from "./ui";
import { Checks, Editors } from "./Checks";
import { PackageUpdate, Releases } from "./Maintenance";
import Monitoring from "./Monitoring";
type Props = {
  data: Snapshot;
  project: string;
  navigate: (key: string, page: number) => void;
};
function flags(r: Row) {
  const c = r.checks || {},
    local = r.local,
    g = r.github;
  const failed = (s: string) =>
    ["failed", "error", "timeout", "blocked"].includes(s);
  const values = Object.values<Row>(c);
  const stale = values.some(
    (x) =>
      x.changes > 0 ||
      local?.changes > 0 ||
      (local?.commit &&
        x.commit &&
        !x.commit.startsWith(local.commit) &&
        !local.commit.startsWith(x.commit)),
  );
  const error =
    values.some((x) => failed(x.status)) || failed(r.report?.status);
  const access =
    r.available === false ||
    local?.error ||
    ["unavailable", "stale"].includes(g?.status);
  return {
    "Action needed":
      access || error || g?.pulls || g?.issues || local?.changes || stale,
    Error: error,
    "Analysis failed": failed(c.analyze?.status),
    "Tests failed": failed(c.test?.status),
    Unchecked: !values.length && !r.report,
    "Check revision": stale,
    "Check access": access,
    "Pull Requests": g?.pulls,
    Issues: g?.issues,
    Checkouts: local?.directory,
    Changes: local?.changes,
    Runs: r.active,
    Passed:
      !error &&
      !stale &&
      ["test", "analyze"].every((k) =>
        ["passed", "repaired"].includes(c[k]?.status),
      ),
  };
}
function qualityFlags(r: Row) {
  const f = r.findings;
  return {
    Scored: r.score != null,
    "Measurement open": r.score == null,
    "Debt tickets": r.debt?.length,
    "Action needed":
      r.debt?.length ||
      r.packages?.count ||
      (f && f.error + f.warning + f.info > 0) ||
      Object.values<Row>(r.checks || {}).some(
        (c) => !["passed", "repaired"].includes(c.status),
      ) ||
      (r.coverage &&
        r.coverage.covered * 100 < r.coverage.minimum * r.coverage.total),
  };
}
function Portfolio({ tab, project, navigate, data }: Props & { tab: string }) {
  const quality = tab === "Quality",
    security = tab === "Security",
    packages = tab === "Packages",
    overview = tab === "Project overview",
    pilots = tab === "Pilots";
  const action = quality
    ? "quality"
    : security
      ? "security"
      : packages
        ? "packages"
        : pilots
          ? "list"
          : "refresh";
  const req = useRequest(pilots ? "pilots" : "overview", { action }),
    d = req.data;
  const [q, search] = useState(""),
    [filter, change] = useState(""),
    [selected, select] = useState<Row>(),
    [days, period] = useState("30");
  useEffect(() => {
    if (d.running && !req.error) {
      const timer = setTimeout(
        () => req.run({ action: security ? "securityStatus" : "status" }),
        1200,
      );
      return () => clearTimeout(timer);
    }
  }, [d, req.error]);
  const tests = quality ? qualityFlags : flags;
  const dependencies = rows(d.projects).flatMap((r) => rows(r.packages));
  const versions = new Map<string, Set<string>>();
  for (const p of dependencies)
    if (p.current) {
      if (!versions.has(p.name)) versions.set(p.name, new Set());
      versions.get(p.name)!.add(p.current);
    }
  function visible(p: Row) {
    switch (filter) {
      case "Updates":
        return !!p.latest;
      case "Version differences":
        return (versions.get(p.name)?.size || 0) > 1;
      case "Dev":
        return p.dev;
      case "High / Critical":
        return ["CRITICAL", "HIGH"].includes(p.severity);
      case "With CVE":
        return p.cves?.length;
      case "Indirect":
        return !p.direct;
      default:
        return !filter || p.severity === filter;
    }
  }
  const list = rows(d.rows || d.projects).filter(
    (r) =>
      (pilots || !project || r.key === project) &&
      matches(r, q) &&
      (!filter ||
        (quality || overview
          ? (tests(r) as Row)[filter]
          : rows(security ? r.findings : r.packages).some(visible))),
  );
  if (quality)
    list.sort(
      (a, b) =>
        (b.score ?? -1) - (a.score ?? -1) ||
        a.repository.localeCompare(b.repository),
    );
  const findings = rows(d.rows).flatMap((r) => rows(r.findings));

  const scored = list.filter((r) => r.score != null);
  const options =
    quality || overview
      ? Object.keys(tests({}))
      : security
        ? [
            "High / Critical",
            "With CVE",
            "Indirect",
            ...new Set(
              rows(d.rows).flatMap((r) =>
                rows(r.findings).map((f) => String(f.severity)),
              ),
            ),
          ]
        : packages
          ? ["Updates", "Version differences", "Dev"]
          : [];
  return (
    <>
      <div className="row">
        <Search value={q} onChange={search} />
        {!!options.length && (
          <Choice
            label="Filter"
            value={filter}
            onChange={change}
            options={{
              "": "All",
              ...Object.fromEntries(options.map((s) => [s, s])),
            }}
          />
        )}
        <button
          disabled={req.busy || d.running}
          onClick={() =>
            req.run({ action: security ? "securityRefresh" : action })
          }
        >
          {security ? "Update safety data" : "Reload"}
        </button>
        <small>
          {list.length} Projects {d.running ? "· running …" : ""}
        </small>
      </div>
      {req.info}
      {(d.failed || d.historyError) && (
        <p role="alert">Data partially unavailable.</p>
      )}
      {packages && (
        <p>
          {versions.size} packages with locked versions ·{" "}
          {dependencies.filter((p) => p.latest).length} Updates ·
          Update version details with flutter pub outdated.
        </p>
      )}
      {security && (
        <div className="card">
          <h2>Security Center · {d.status}</h2>
          <small>
            {d.fetched} {d.stale ? " · Obsolete data" : ""}
          </small>
          <p>
            {findings.length} findings ·{" "}
            {
              findings.filter((f) => ["CRITICAL", "HIGH"].includes(f.severity))
                .length
            }{" "}
            High or critical · {new Set(findings.flatMap((f) => f.cves)).size}{" "}
            CVEs
          </p>
          <Facts value={d.summary} />
        </div>
      )}
      {quality && (
        <div className="row">
          <h2>
            Quality Dashboard · {scored.length} scored · Ø{" "}
            {scored.length
              ? (
                  scored.reduce((n, r) => n + r.score, 0) / scored.length
                ).toFixed(1)
              : "–"}
          </h2>
          <Choice
            label="History"
            value={days}
            onChange={period}
            options={{ 7: "7 Days", 14: "14 Days", 30: "30 Days" }}
          />
        </div>
      )}
      {pilots && (
        <>
          <h2>Pilot acceptance · {d.complete ? "Completed" : "Open"}</h2>
          <Facts value={d.evidence} />
        </>
      )}
      {!list.length && !req.busy && (
        <p>
          No suitable projects.{" "}
          {packages || security
            ? "View needs linked working copies."
            : ""}
        </p>
      )}
      {selected && (
        <Modal
          title={selected.repository}
          close={() => {
            select(undefined);
            req.run({ action: security ? "securityStatus" : action });
          }}
        >
          {selected.package ? (
            <PackageUpdate item={selected} />
          ) : (
            <Checks item={selected} />
          )}
        </Modal>
      )}
      {list.map((r) => {
        const directory = r.local?.directory || r.directory,
          key = r.key || r.project;
        return (
          <article className="card stack" key={key}>
            <div className="row justify-between">
              <h2>{r.repository || r.project}</h2>
              <small>{r.active || r.status || r.checked || r.error}</small>
            </div>
            {overview && (
              <>
                <div className="row">
                  {Object.entries(flags(r))
                    .filter(([, v]) => v)
                    .map(([k]) => (
                      <small className="text-brand" key={k}>
                        {k}
                      </small>
                    ))}
                </div>
                <p>
                  {r.local?.branch || "No checkout"} · Analysis{" "}
                  {r.checks.analyze?.status || "–"} · Tests{" "}
                  {r.checks.test?.status || "–"} · PRs {r.github.pulls ?? "–"} ·
                  Issues {r.github.issues ?? "–"}
                </p>
              </>
            )}
            {quality && (
              <>
                <div className="row">
                  <strong className="text-brand">{r.score ?? "–"} / 100</strong>
                  <span>
                    Coverage{" "}
                    {r.coverage
                      ? ((100 * r.coverage.covered) / r.coverage.total).toFixed(
                          1,
                        ) + " %"
                      : "–"}{" "}
                    · {r.debt.length} Schulden-Tickets
                  </span>
                </div>
                <small>{r.reasons.join(" · ")}</small>
                <div className="flex gap-1">
                  {Array.from({ length: +days }, (_, i) => {
                    const date = new Date(
                        Date.parse(d.today) - (+days - i - 1) * 86400000,
                      )
                        .toISOString()
                        .slice(0, 10),
                      day = r.days[date];
                    return (
                      <div
                        key={date}
                        title={
                          date +
                          " · " +
                          (day
                            ? day.passed +
                              " passed, " +
                              day.failed +
                              " Error"
                            : "No data")
                        }
                        className={
                          "flex-1 rounded-xs h-6 " +
                          (!day
                            ? "bg-zinc-700"
                            : day.failed
                              ? "bg-red-400"
                              : day.other
                                ? "bg-yellow-500"
                                : "bg-brand")
                        }
                      />
                    );
                  })}
                </div>
              </>
            )}
            {(overview || quality) && (
              <div className="row">
                {[
                  [2, "Tasks"],
                  [4, "Runs"],
                  [5, "GitHub"],
                  [6, "Analysis"],
                  [7, "Knowledge"],
                ].map(([n, label]) => (
                  <button key={n} onClick={() => navigate(key, +n)}>
                    {label}
                  </button>
                ))}
              </div>
            )}
            {(security || packages) &&
              rows(security ? r.findings : r.packages)
                .filter(
                  (p) =>
                    visible(p) &&
                    (!q || matches(p, q) || matches(r.repository, q)),
                )
                .map((p, i) => (
                  <div className="border-t border-line pt-2" key={i}>
                    <div className="row justify-between">
                      <strong>
                        {p.name} · {p.current || p.version || "–"}{" "}
                        {security ? p.severity : " → " + (p.latest || "–")}
                      </strong>
                      {d.tools &&
                        directory &&
                        (security ? p.upgradable : p.current) && (
                          <button
                            disabled={
                              security &&
                              (d.stale !== false ||
                                d.status !== "current" ||
                                !!d.running)
                            }
                            onClick={() =>
                              select({
                                ...r,
                                directory,
                                package: p.name,
                                security,
                              })
                            }
                          >
                            {security
                              ? "Checking security update"
                              : "Checking for updates"}
                          </button>
                        )}
                    </div>
                    <Facts value={p} />
                  </div>
                ))}
            {directory && (d.tools || quality) && (
              <div className="row">
                <button onClick={() => select({ ...r, directory })}>
                  Flutter tests
                </button>
                {overview && (
                  <Editors
                    open={(editor) => select({ ...r, directory, editor })}
                  />
                )}
              </div>
            )}
            {pilots ? (
              <>
                <div className="row">
                  {[
                    ["issues", r.issue],
                    ["pull", r.pr],
                    ["commit", r.spec],
                  ].map(
                    ([path, id]) =>
                      id && (
                        <a
                          key={path}
                          href={safe(
                            "https://github.com/" +
                              r.repository +
                              "/" +
                              path +
                              "/" +
                              id,
                          )}
                          target="_blank"
                          rel="noreferrer"
                        >
                          {path} · {id} ↗
                        </a>
                      ),
                  )}
                </div>
                <Facts value={r} />
                {r.action && ["admin", "operator"].includes(data.user.role) && (
                  <form
                    onSubmit={(e) => {
                      e.preventDefault();
                      const f = fields(e.currentTarget);
                      if (
                        confirm(
                          "Decision for " +
                            r.project +
                            " · " +
                            f.verdict +
                            " Storage?",
                        )
                      )
                        req.run({
                          action: r.action,
                          project: r.project,
                          revision: d.revision,
                          ...f,
                        });
                    }}
                  >
                    <select name="verdict">
                      <option value="revise">Revise</option>
                      <option value="approve">Approve</option>
                      <option value="stop">Cancel</option>
                    </select>
                    <textarea
                      name="reason"
                      required
                      maxLength={500}
                      placeholder="Reason"
                    />
                    <button disabled={req.busy}>Save decision</button>
                  </form>
                )}
              </>
            ) : (
              <Details value={r} />
            )}
          </article>
        );
      })}
    </>
  );
}
export default function Projects(
  props: Props & { tab: string; change: (s: string) => void },
) {
  const { tab: requested, change } = props,
    [q, search] = useState("");
  const tabs = [
    "Repositories",
    "Pilots",
    "Project overview",
    "Quality",
    ...(props.data.user.role === "admin"
      ? [
          "Monitoring",
          "Packages",
          "Security",
          "Releases",
          "Setup",
          "Backups",
          "Acceptance",
        ]
      : []),
  ];
  const tab = tabs.includes(requested) ? requested : "Repositories";
  const list = props.data.projects.filter(
    (p) => (!props.project || p.key === props.project) && matches(p, q),
  );
  return (
    <>
      <Tabs items={tabs} value={tab} onChange={change} />
      {tab === "Repositories" ? (
        <>
          <div className="row">
            <Search value={q} onChange={search} label="Search for a repository" />
            <small>{list.length} Repositories</small>
          </div>
          <div className="cards">
            {list.map((p) => (
              <article key={p.key} className="card stack">
                <h2>{p.name}</h2>
                <p>{p.repository}</p>
                <small>
                  {p.type} · {p.directory} {p.private ? "· Private" : ""}{" "}
                  {p.available === false ? "· Not available" : ""}
                </small>
                <div className="row">
                  <button onClick={() => props.navigate(p.key, 2)}>
                    Tasks
                  </button>
                  <button onClick={() => props.navigate(p.key, 5)}>
                    GitHub
                  </button>
                </div>
              </article>
            ))}
          </div>
        </>
      ) : tab === "Monitoring" ? (
        <Monitoring project={props.project} />
      ) : tab === "Setup" ? (
        <SetupCheck />
      ) : tab === "Backups" ? (
        <Backups />
      ) : tab === "Acceptance" ? (
        <Acceptance />
      ) : tab === "Releases" ? (
        <Releases key={props.project} project={props.project} />
      ) : (
        <Portfolio {...props} key={tab + props.project} tab={tab} />
      )}
    </>
  );
}
