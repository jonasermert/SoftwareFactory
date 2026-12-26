import { useEffect, useRef, useState, type ReactNode } from "react";
import { api, type Row } from "./api";
export function useRequest(path: Parameters<typeof api>[0], initial?: Row) {
  const [data, set] = useState<Row>({}),
    [error, fail] = useState(""),
    [busy, wait] = useState(false);
  const seq = useRef(0);
  async function run(body?: Row) {
    const id = ++seq.current;
    wait(true);
    fail("");
    try {
      const result = await api(path, body);
      if (seq.current === id) {
        set(result);
        return result;
      }
    } catch (e) {
      if (id === seq.current)
        fail(e instanceof Error ? e.message : "Connection failed");
    } finally {
      if (seq.current === id) wait(false);
    }
  }
  useEffect(() => {
    if (initial) void run(initial);
    return () => {
      seq.current++;
    };
  }, [JSON.stringify(initial)]);
  return {
    data,
    run,
    busy,
    error,
    info: (
      <>
        {busy && <small>Loading …</small>}
        {error && <p role="alert">{error}</p>}
      </>
    ),
  };
}
export const rows = (v: unknown): Row[] => (Array.isArray(v) ? v : []);
export const matches = (v: unknown, q: string) =>
  JSON.stringify(v).toLowerCase().includes(q.trim().toLowerCase());
export function Search({
  value,
  onChange,
  label = "Search",
}: {
  value: string;
  onChange: (s: string) => void;
  label?: string;
}) {
  return (
    <input
      type="search"
      value={value}
      aria-label={label}
      placeholder={label + " …"}
      onChange={(e) => onChange(e.target.value)}
    />
  );
}
export function Choice({
  options,
  value,
  onChange,
  label,
}: {
  options: Record<string, string>;
  value: string;
  onChange: (s: string) => void;
  label: string;
}) {
  return (
    <select
      aria-label={label}
      value={value}
      onChange={(e) => onChange(e.target.value)}
    >
      {Object.entries(options).map(([v, l]) => (
        <option key={v} value={v}>
          {l}
        </option>
      ))}
    </select>
  );
}
export function Tabs({
  items,
  value,
  onChange,
}: {
  items: string[];
  value: string;
  onChange: (s: string) => void;
}) {
  return (
    <div className="row">
      {items.map((s) => (
        <button key={s} aria-pressed={s === value} onClick={() => onChange(s)}>
          {s}
        </button>
      ))}
    </div>
  );
}
export function Modal({
  title,
  close,
  children,
}: {
  title: string;
  close: () => void;
  children: ReactNode;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    ref.current?.showModal();
  }, []);
  return (
    <dialog aria-label={title} ref={ref} onCancel={close}>
      <div className="row justify-between mb-4">
        <h2>{title}</h2>
        <button onClick={close}>Close</button>
      </div>
      {children}
    </dialog>
  );
}
export function Facts({ value }: { value: unknown }) {
  if (value == null) return <small>—</small>;
  if (typeof value !== "object")
    return (
      <span className="whitespace-pre-wrap">
        {typeof value === "boolean" ? (value ? "Yes" : "No") : String(value)}
      </span>
    );
  return (
    <dl className="facts">
      {Object.entries(value).map(
        ([k, v]) =>
          v != null &&
          v !== "" && (
            <div key={k}>
              <dt>{Array.isArray(value) ? Number(k) + 1 : k}</dt>
              <dd>
                <Facts value={v} />
              </dd>
            </div>
          ),
      )}
    </dl>
  );
}
export function Details({
  value,
  title = "Details",
}: {
  value: unknown;
  title?: string;
}) {
  const [open, set] = useState(false);
  return (
    <details onToggle={(e) => set(e.currentTarget.open)}>
      <summary>{title}</summary>
      {open && <Facts value={value} />}
    </details>
  );
}
export const fields = (form: HTMLFormElement) =>
  Object.fromEntries(new FormData(form)) as Record<string, string>;
export function Brand() {
  return (
    <a className="inline-flex items-center gap-2 font-bold text-white" href="/">
      <img width="32" height="32" src="/factory.svg" alt="" />
      Software Factory
    </a>
  );
}
export function Footer() {
  return (
    <footer className="row justify-between mt-auto pt-8">
      <small>Software Factory</small>
      <a href="/status">System status ↗</a>
    </footer>
  );
}
