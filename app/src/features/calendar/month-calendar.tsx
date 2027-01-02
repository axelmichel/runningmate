import { weekdayNames } from "@/features/training/training-math";
import { cn } from "@/lib/utils";

import { NO_ROWS, NO_SESSIONS, dayLabel, type DayContents } from "./day-label";
import { circleDiameter, isIn, markOf, totalsOf, weeksOf, type Period } from "./period";
import { DayBadge } from "./session-mark";

/** Of a day without activities, for its ring. */
const EMPTY_CIRCLE = 32;

/** The gap and the ring around today and the picked day. */
const RING = "0 0 0 2px var(--card), 0 0 0 4px var(--primary)";

/**
 * The weeks of a month, Monday first. The circle of a day grows with its distance; a click picks
 * it. The days of the months before and after only fill the weeks.
 */
export function MonthCalendar({
  month,
  today,
  picked,
  onPick,
  ...contents
}: DayContents & {
  month: Period;
  today: string;
  picked: string | null;
  onPick: (day: string) => void;
}) {
  const cell = "flex h-11 items-center justify-center";
  return (
    <div className="grid grid-cols-7">
      {weekdayNames().map((name) => (
        <div key={name} aria-hidden className="pb-2.5 text-center text-xs text-muted-foreground">
          {name}
        </div>
      ))}
      {weeksOf(month)
        .flat()
        .map((day) => {
          const date = Number(day.slice(8));
          if (!isIn(month, day)) {
            return (
              <div key={day} aria-hidden className={cn(cell, "text-sm text-muted-foreground/50")}>
                {date}
              </div>
            );
          }
          const rows = contents.rows.get(day) ?? NO_ROWS;
          const mark = markOf(contents.sessions.get(day) ?? NO_SESSIONS);
          const isActive = rows.length > 0;
          const hasRing = !isActive && mark.isPlanned;
          const size = isActive ? circleDiameter(totalsOf(rows).metres) : EMPTY_CIRCLE;
          return (
            <button
              key={day}
              type="button"
              aria-label={dayLabel(day, contents)}
              aria-current={day === today ? "date" : undefined}
              aria-pressed={day === picked}
              disabled={!isActive && !contents.sessions.has(day)}
              className={cn(cell, "group outline-none")}
              onClick={() => onPick(day)}
            >
              <span
                className={cn(
                  "relative flex items-center justify-center rounded-full text-sm tabular-nums group-focus-visible:outline-2 group-focus-visible:outline-offset-4 group-focus-visible:outline-ring",
                  isActive && "bg-primary font-semibold text-primary-foreground",
                  hasRing && "border border-dashed border-primary",
                  !isActive && day > today && "text-muted-foreground",
                )}
                style={{
                  width: size,
                  height: size,
                  boxShadow: day === today || day === picked ? RING : undefined,
                  opacity: isActive && picked !== null && day !== picked ? 0.45 : undefined,
                }}
              >
                {date}
                {rows.some(({ id }) => contents.newIds.has(id)) && (
                  <span className="absolute top-0 right-0 box-content size-[9px] translate-x-1/4 -translate-y-1/4 rounded-full border-2 border-card bg-(--new-dot)" />
                )}
                <DayBadge mark={mark} hasRing={hasRing} />
              </span>
            </button>
          );
        })}
    </div>
  );
}
