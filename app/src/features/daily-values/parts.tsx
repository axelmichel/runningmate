import type { DailyKind } from "@/bindings/DailyKind";
import { cn } from "@/lib/utils";

import { measure, unitOf } from "./value-texts";

/** A value with its smaller unit; a dash without one. */
export function Measure({
  kind,
  value,
  className,
  unitClassName = "text-[13px]",
}: {
  kind: DailyKind;
  value: number | null | undefined;
  className?: string;
  unitClassName?: string;
}) {
  const unit = value == null ? "" : unitOf(kind);
  return (
    <span className={cn("font-semibold whitespace-nowrap tabular-nums", className)}>
      {value == null ? "–" : measure(kind, value)}
      {unit && (
        <>
          {" "}
          <span className={cn("font-medium tracking-normal", unitClassName)}>{unit}</span>
        </>
      )}
    </span>
  );
}

/** Why something can't be shown. */
export const LoadError = ({ error }: { error: unknown }) =>
  error ? <p className="text-sm break-words text-destructive">{String(error)}</p> : null;

export type LegendEntry = { label: string; color: string; dashed?: boolean };

export function Legend({ entries }: { entries: LegendEntry[] }) {
  return (
    <div className="flex flex-wrap gap-x-3.5 gap-y-1.5 text-xs text-muted-foreground">
      {entries.map(({ label, color, dashed }) => (
        <span key={label} className="flex items-center gap-1.5">
          {dashed ? (
            <span className="w-3.5 border-t-[1.5px] border-dashed" style={{ borderColor: color }} />
          ) : (
            <span className="size-2.5 rounded-[3px]" style={{ background: color }} />
          )}
          {label}
        </span>
      ))}
    </div>
  );
}

/** The box of a day in the month, filled from below; also the examples that explain it. */
export function DayFill({
  fill,
  isEmpty,
  isFaded,
  isPicked,
}: {
  /** From 0 to 1; `null` without a value. */
  fill: number | null;
  /** Without a box, for a day nothing is known of. */
  isEmpty?: boolean;
  isFaded?: boolean;
  isPicked?: boolean;
}) {
  return (
    <span
      aria-hidden
      className={cn(
        "relative block h-[38px] w-[34px] overflow-hidden rounded-[9px]",
        !isEmpty && "bg-muted",
      )}
      style={{
        boxShadow: isPicked ? "0 0 0 2px var(--card), 0 0 0 4px var(--primary)" : undefined,
      }}
    >
      {fill !== null && (
        <span
          className={cn("absolute inset-x-0 bottom-0 bg-primary", isFaded && "opacity-40")}
          // A very small value is still seen.
          style={{ height: Math.max(1, fill * 38) }}
        />
      )}
    </span>
  );
}
