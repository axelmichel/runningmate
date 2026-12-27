import { weekdayNames } from "@/features/training/training-math";
import { cn } from "@/lib/utils";

import { NO_ROWS, NO_SESSIONS, dayLabel, type DayContents } from "./day-label";
import { barHeight, daysOf, markOf, totalsOf, type Period } from "./period";
import { totalDistance } from "./period-texts";
import { DayBadge } from "./session-mark";

/** The distance of each day of a week as a bar; a click picks the day. */
export function WeekBars({
  week,
  today,
  picked,
  onPick,
  ...contents
}: DayContents & {
  week: Period;
  today: string;
  picked: string | null;
  onPick: (day: string) => void;
}) {
  const names = weekdayNames();
  const days = daysOf(week).map((day) => {
    const rows = contents.rows.get(day) ?? NO_ROWS;
    return { day, isActive: rows.length > 0, metres: totalsOf(rows).metres };
  });
  const longest = Math.max(...days.map(({ metres }) => metres));
  return (
    <div className="grid grid-cols-7">
      {days.map(({ day, isActive, metres }, i) => {
        const mark = markOf(contents.sessions.get(day) ?? NO_SESSIONS);
        const isMarked = day === today || day === picked;
        const hasRing = mark.isPlanned && !isActive && !isMarked;
        return (
          <button
            key={day}
            type="button"
            aria-label={dayLabel(day, contents)}
            aria-current={day === today ? "date" : undefined}
            aria-pressed={day === picked}
            disabled={!isActive && !contents.sessions.has(day)}
            className="group flex flex-col items-center outline-none"
            onClick={() => onPick(day)}
          >
            <span
              className={cn(
                "flex h-[126px] flex-col items-center justify-end gap-1.5",
                picked !== null && day !== picked && "opacity-45",
              )}
            >
              {metres > 0 && (
                <span className="text-[13px] leading-[18px] font-semibold tabular-nums">
                  {totalDistance(metres)}
                </span>
              )}
              <span
                className={cn("w-[30px] rounded-[9px]", isActive ? "bg-primary" : "bg-border")}
                style={{ height: barHeight(metres, longest) }}
              />
            </span>
            <span className="mt-1.5 text-xs text-muted-foreground">{names[i]}</span>
            <span
              className={cn(
                "relative mt-2 flex size-8 items-center justify-center rounded-full text-sm tabular-nums group-focus-visible:outline-2 group-focus-visible:outline-offset-2 group-focus-visible:outline-ring",
                isMarked && "border-2 border-primary font-semibold",
                hasRing && "border border-dashed border-primary",
              )}
            >
              {Number(day.slice(8))}
              <DayBadge mark={mark} hasRing={hasRing} />
            </span>
          </button>
        );
      })}
    </div>
  );
}
