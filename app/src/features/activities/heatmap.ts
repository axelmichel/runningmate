import type { ActivityRow } from "@/bindings/ActivityRow";
import { isIn, totalsOf, weeksOf, type Days } from "@/features/calendar/period";
import { byDay } from "@/features/dashboard/dashboard";
import { addDays } from "@/features/training/training-math";

export type HeatmapCell = {
  /** Local date, "YYYY-MM-DD". */
  day: string;
  /** Seconds of training that day, without pauses. */
  seconds: number;
  /** 0 (none) to 4 (most), relative to the busiest day shown. */
  level: 0 | 1 | 2 | 3 | 4;
  /** Outside the days asked for (padding to full weeks). */
  outside: boolean;
};

/** The days shown for a year: the last 365 up to today, or all of a year that is over. */
export const heatmapDays = (year: Days, today: string): Days =>
  isIn(year, today) ? { first: addDays(today, -364), last: today } : year;

/** Weeks (Monday first) of cells covering the days. */
export function heatmapWeeks(rows: ActivityRow[], days: Days): HeatmapCell[][] {
  const seconds = new Map(
    [...byDay(rows)]
      .filter(([day]) => isIn(days, day))
      .map(([day, own]) => [day, totalsOf(own).seconds]),
  );
  const most = Math.max(0, ...seconds.values());
  return weeksOf(days).map((week) =>
    week.map((day) => {
      const own = seconds.get(day) ?? 0;
      const level = own === 0 ? 0 : Math.min(4, Math.ceil((own / most) * 4));
      return { day, seconds: own, level: level as HeatmapCell["level"], outside: !isIn(days, day) };
    }),
  );
}
