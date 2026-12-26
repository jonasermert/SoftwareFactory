import { useEffect, useRef, useState } from "react";
import { Play, Square, Terminal, RefreshCw } from "lucide-react";
import { api, Failure } from "./api";

type Job = {
  id: string; project: string; command: string; state: string;
  output: string; elapsed: number; code: number | null;
  truncated: boolean; confirm: boolean;
  hint?: string; revision?: number; cliVersion?: string | null; effect?: string;
};
type Readiness = {
  ready: boolean; verified: boolean; commit: string | null;
  write: boolean; checks: boolean; reason: string;
  package?: string;
};
type Receipt = Pick<Job, "id" | "state" | "project" | "code"> & { at: string };
type Catalog = { receipts?: Receipt[]; cliVersion?: string | null; observed?: string[]; readiness: Readiness; projects: string[]; commands: string[]; configured: boolean; jobs: Job[] };
const states: Record<string, string> = {
  running: "Running", passed: "Successful", failed: "Error", cancelled: "Cancelled",
  timeout: "Time limit", preview: "Preview", applied: "Taken over",
};
export default function ProjectTerminal({ initial }: { initial: string }) {
  const [project, select] = useState(initial);
  const [catalog, setCatalog] = useState<Catalog>();
  const [jobs, update] = useState<Job[]>([]);
  const [command, type] = useState("cli info");
  const [error, fail] = useState("");
  const [busy, wait] = useState(false);
  const [refresh, reload] = useState(0);
  const sequence = useRef(0);
  const screen = useRef<HTMLDivElement>(null);
  const input = useRef<HTMLInputElement>(null);
  const cursor = useRef(0);
  const last = jobs.at(-1);
  const running = last?.state === "running";
  const status = catalog?.readiness;
  const ready = !!status?.ready && !!catalog?.projects.includes(project);

  useEffect(() => {
    const seq = ++sequence.current;
    setCatalog(undefined);
    update([]);
    fail("");
    wait(true);
    api<Catalog>("overview", { action: "cli", op: "list", project }).then((result) => {
      if (sequence.current !== seq) return;
      if (!result.projects.includes(project) && result.projects.length) {
        select(result.projects[0]);
        return;
      }
      setCatalog(result);
      update(result.jobs);
      cursor.current = result.jobs.length;
    }).catch((e) => { if (sequence.current === seq) fail(e.message); })
      .finally(() => { if (sequence.current === seq) wait(false); });
    return () => { sequence.current++; };
  }, [project, refresh]);

  async function send(op: "start" | "cancel" | "confirm" | "poll") {
    const seq = ++sequence.current;
    if (op !== "poll") wait(true);
    fail("");
    try {
      const row = await api<Job>("overview", { action: "cli", project, op,
        ...(op === "start" ? { command } : { id: last?.id }) });
      if (seq !== sequence.current || row.project !== project) return;
      update((old) => [...old.filter((v) => v.id !== row.id), row].slice(-10));
      cursor.current = Math.min(10, jobs.length + Number(op === "start"));
      if (op === "start") type("");
    } catch (e) {
      if (seq !== sequence.current) return;
      if (op === "poll" || (e instanceof Failure && e.code === 403)) {
        update([]);
        setCatalog(undefined);
      }
      fail(e instanceof Error ? e.message : "Interrupted connection");
    } finally {
      if (seq === sequence.current) wait(false);
    }
  }

  useEffect(() => {
    if (!running || busy) return;
    const timer = window.setTimeout(() => void send("poll"), 500);
    return () => window.clearTimeout(timer);
  }, [last, busy, project]);
  useEffect(() => {
    const el = screen.current;
    if (el) el.scrollTop = el.scrollHeight;
  }, [jobs]);
  function suggest(value: string) {
    type(value);
    input.current?.focus();
  }
  return <section className="stack min-w-0">
    <div className="row justify-between">
      <label>Checkout
        <select aria-label="Terminal project" value={project} disabled={busy || running}
          onChange={(e) => { select(e.target.value); type("cli info"); }}>
          {catalog?.projects.map((p) => <option key={p}>{p}</option>)}
        </select>
      </label>
      <button disabled={busy || running} onClick={() => reload(refresh + 1)}>
        <RefreshCw size={16}/>Reload
      </button>
    </div>
    {status && project && <div className="card row" aria-label="Start test">
      <strong className="text-brand">{status.ready ? "Start-up ready" : "Start locked"}</strong>
      <span>CLI · {catalog?.configured ? "found" : "missing"}</span>
      {catalog?.cliVersion && <span>v{catalog.cliVersion} · {catalog.observed?.length} commands confirmed</span>}
      <span>Git · {status.verified ? status.commit?.slice(0, 10) : "Unchecked"}</span>
      {status.package && <span>Package · {status.package}</span>}
      <span>Generators · {status.write ? "enabled" : "Preview only"}</span>
      <span>Check runs · {status.checks ? "enabled" : "locked"}</span>
      {!status.verified && <span role="alert">{status.reason}</span>}
    </div>}
    {catalog && !catalog.configured && <p role="alert">The Factory Host FACTORY_CLI bet on the compiled CLI and restart.</p>}
    {catalog?.receipts?.some(r => r.project === project) && <details>
      <summary>Completed processes · only status</summary>
      {catalog.receipts.filter(r => r.project === project).map(r =>
        <p key={r.id}>{r.at} UTC · {r.id.slice(0, 10)} · {states[r.state] ?? r.state} · Exit {r.code ?? "–"}</p>)}
    </details>}
    {catalog && !catalog.projects.length && <p>Over FACTORY_WEB_CHECKOUTS First link a checkout.</p>}
    <div className="overflow-hidden rounded-xl border border-line bg-[#0c0c0e]">
      <div className="row justify-between bg-panel border-b border-line px-4 py-3">
        <span className="inline-flex items-center gap-2 font-mono text-brand"><Terminal size={18}/>project CLI</span>
        <small>Factory-Host · {project || "No project"}</small>
      </div>
      <div ref={screen} role="log" aria-label="Terminal output" tabIndex={0}
        className="p-4 h-[42dvh] min-h-56 overflow-auto font-mono text-sm space-y-5">
        {!jobs.length && <p className="text-zinc-400">Enter command or select a proposal. ↑ and then they roam the.</p>}
        {jobs.map((j) => <div key={j.id}>
          <div className="text-brand">$ {j.command}</div>
          {j.hint && <small className="block break-words">#{j.id.slice(0, 8)} · {j.effect} · {j.hint} {j.cliVersion}</small>}
          {j.truncated && <small>Older edition cut</small>}
          <pre className="whitespace-pre-wrap break-words my-2">{j.output}</pre>
          <small>{states[j.state]} · {j.elapsed} s {j.code !== null && "· Exit " + j.code}</small>
        </div>)}
      </div>
      <form className="border-t border-line p-3" onSubmit={(e) => {
        e.preventDefault();
        if (ready && !busy && !running && command.trim()) void send("start");
      }}>
        <div className="flex items-center gap-2">
          <span className="text-brand font-mono">$</span>
          <input ref={input} className="flex-1 font-mono" aria-label="CLI command"
            value={command} spellCheck={false} autoComplete="off" placeholder="cli info"
            onChange={(e) => type(e.target.value)} onKeyDown={(e) => {
              if (e.key !== "ArrowUp" && e.key !== "ArrowDown") return;
              e.preventDefault();
              cursor.current = Math.max(0, Math.min(jobs.length, cursor.current + (e.key === "ArrowUp" ? -1 : 1)));
              type(jobs[cursor.current]?.command || "");
            }}/>
          {running ? <button type="button" disabled={busy} onClick={() => void send("cancel")}>
            <Square size={15}/>Cancel</button> :
            <button type="submit" className="text-brand" disabled={busy || !ready || !command.trim()}>
              <Play size={16}/>Start</button>}
        </div>
      </form>
    </div>
    {error && <p role="alert">{error}</p>}
    {last?.confirm && <button className="text-brand" disabled={busy || !ready || !status?.write}
      onClick={() => void send("confirm")}>Preview in {project} apply</button>}
    <div className="row">{catalog?.commands.map((cmd) => <button key={cmd} className="font-mono text-xs"
      disabled={busy || running} onClick={() => suggest(cmd)}>{cmd}</button>)}</div>
    <small>Only released CLI commands. Expenditure remains available for up to ten minutes per session.</small>
  </section>;
}
