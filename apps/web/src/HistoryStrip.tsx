import { useState } from "react";

type Samples = [number, number];
type HistoryProps = {
  title: string;
  state: boolean | null;
  dates: string[];
  days: Record<string, Samples>;
};

function color(c?: Samples) {
  if (!c) return "bg-zinc-700";
  if (c[0] === c[1]) return "bg-brand";
  return c[0] ? "bg-yellow-400" : "bg-red-500";
}

export default function HistoryStrip({
  title,
  state,
  dates,
  days,
}: HistoryProps) {
  // Keep the UTC date stable across a midnight refresh. No selection follows today.
  const [picked, select] = useState("");
  const focus = dates.includes(picked) ? picked : dates[dates.length - 1];
  const [passed, total] = dates.reduce<Samples>(
    ([p, n], day) => {
      const sample = days[day];
      return sample ? [p + sample[0], n + sample[1]] : [p, n];
    },
    [0, 0],
  );
  const percent = total
    ? ((100 * passed) / total).toLocaleString("en", {
        minimumFractionDigits: 2,
        maximumFractionDigits: 2,
      }) + " % successful"
    : "No measured values";
  function describe(day: string) {
    const c = days[day];
    return (
      day + " · " + (c ? c[0] + "/" + c[1] + " successful" : "No measurement")
    );
  }
  return (
    <section className="py-4">
      <div className="row justify-between">
        <h3>{title}</h3>
        <span
          className={
            state == null
              ? "text-zinc-400"
              : state
                ? "text-brand"
                : "text-red-400"
          }
        >
          {state == null ? "Inactive" : state ? "Operational" : "Disturbance"}
        </span>
      </div>
      <div
        className="flex gap-px sm:gap-1 mt-2"
        role="group"
        aria-label={title + " · Daily Values"}
      >
        {dates.map((day, index) => (
          <button
            key={day}
            type="button"
            title={describe(day)}
            aria-label={describe(day)}
            tabIndex={day === focus ? 0 : -1}
            aria-current={day === focus ? "date" : undefined}
            onClick={() => select(day)}
            onKeyDown={(event) => {
              const next: Record<string, number> = {
                ArrowLeft: index - 1,
                ArrowRight: index + 1,
                Home: 0,
                End: dates.length - 1,
              };
              if (!Object.hasOwn(next, event.key)) return;
              event.preventDefault();
              const target = Math.min(
                dates.length - 1,
                Math.max(0, next[event.key]),
              );
              select(dates[target]);
              event.currentTarget.parentElement
                ?.querySelectorAll("button")
                [target].focus();
            }}
            className={
              "flex-1 border-0 rounded-none bg-transparent p-0 h-12 items-stretch py-2 " +
              (picked && day === focus ? "border-b-2 border-brand" : "")
            }
          >
            <span className={"w-full rounded-xs " + color(days[day])} />
          </button>
        ))}
      </div>
      <div className="row justify-between text-zinc-400 text-xs">
        <span>{dates[0]}</span>
        <span>{percent}</span>
        <span>Today</span>
      </div>
      <div className="row justify-between mt-2">
        <select
          aria-label={title + " · Date"}
          className="text-xs py-1 px-2"
          value={focus}
          onChange={(e) => select(e.target.value)}
        >
          {dates
            .slice()
            .reverse()
            .map((day) => (
              <option key={day} value={day}>
                {day}
              </option>
            ))}
        </select>
        <small aria-live="polite" aria-atomic="true">
          {describe(focus).split(" · ")[1]}
        </small>
      </div>
    </section>
  );
}
