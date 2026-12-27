import type { ActivityRow } from "@/bindings/ActivityRow";
import type { ActivitySummary } from "@/bindings/ActivitySummary";
import type { ViewMode } from "@/bindings/ViewMode";

/** Weeks in the recent period of the statistics, as Strava's "last 4 weeks". */
export const WEEKS = 4;
const DAY_SECONDS = 24 * 3600;

/** Local date, "YYYY-MM-DD". */
export function localDay(date: Date): string {
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

/** Unix start of the recent period: the same time of day `WEEKS` weeks ago. */
export function periodStart(now = new Date()): number {
  return Math.floor(now.getTime() / 1000) - WEEKS * 7 * DAY_SECONDS;
}

/** "YYYY-MM-DD" → that day at 00:00 local time, `null` if invalid. */
export function parseLocalDay(value: string): Date | null {
  const match = value.match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (!match) return null;
  const day = new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]));
  return localDay(day) === value ? day : null;
}

/**
 * Upper bound of the queries: the end of the day of `moment`, also when it is today, so what
 * arrives after the page was opened is included when it reloads.
 */
export function queryEnd(moment: Date): number {
  const end = new Date(moment.getFullYear(), moment.getMonth(), moment.getDate(), 23, 59, 59);
  return Math.floor(end.getTime() / 1000);
}

/** Unix start of the current calendar year, local time. */
export function yearStart(now = new Date()): number {
  return Math.floor(new Date(now.getFullYear(), 0, 1).getTime() / 1000);
}

/** Activities per local day. */
export function byDay(rows: ActivityRow[]): Map<string, ActivityRow[]> {
  const days = new Map<string, ActivityRow[]>();
  for (const row of rows) {
    if (row.date == null) continue;
    const day = localDay(new Date(row.date * 1000));
    days.set(day, [...(days.get(day) ?? []), row]);
  }
  return days;
}

/** Totals over `WEEKS` weeks as averages per week. */
export function perWeek(summary: ActivitySummary): ActivitySummary {
  return {
    count: summary.count / WEEKS,
    distance: summary.distance / WEEKS,
    movingTime: summary.movingTime / WEEKS,
    elevationGain: summary.elevationGain / WEEKS,
  };
}

/** What the bar chart adds up. */
export type ChartMetric = "distance" | "duration" | "elevation";
/** One bar per calendar week (Monday first) or month. */
export type ChartGrouping = "week" | "month";
/** Bars in the chart. */
export const CHART_BARS = 12;
/** From the bottom of a bar to its top; "All" stands for the other sports here. */
export const CHART_SPORTS = ["Running", "Cycling", "Walking", "All"] as const;

export type ChartBar = Record<ViewMode, number> & {
  /** First day of the week or month. */
  start: Date;
  total: number;
};

/** First days of the `CHART_BARS` weeks or months up to and including the current one. */
export function chartStarts(grouping: ChartGrouping, today = new Date()): Date[] {
  return Array.from({ length: CHART_BARS }, (_, i) => {
    const back = CHART_BARS - 1 - i;
    if (grouping === "month") return new Date(today.getFullYear(), today.getMonth() - back, 1);
    const day = new Date(today.getFullYear(), today.getMonth(), today.getDate());
    return new Date(
      day.getFullYear(),
      day.getMonth(),
      day.getDate() - ((day.getDay() + 6) % 7) - back * 7,
    );
  });
}

/** An activity's contribution: km, hours or metres. */
function amount(row: ActivityRow, metric: ChartMetric): number {
  if (metric === "distance") return row.distance ?? 0;
  if (metric === "duration") return (row.movingTime ?? 0) / 3600;
  return row.elevationGain ?? 0;
}

/** Totals per sport for each week or month. */
export function chartBars(
  rows: ActivityRow[],
  grouping: ChartGrouping,
  metric: ChartMetric,
  today = new Date(),
): ChartBar[] {
  const starts = chartStarts(grouping, today);
  const bars: ChartBar[] = starts.map((start) => ({
    start,
    total: 0,
    Running: 0,
    Cycling: 0,
    Walking: 0,
    All: 0,
  }));
  for (const row of rows) {
    if (row.date == null) continue;
    const time = row.date * 1000;
    // The last bar whose start is not after the activity.
    let index = -1;
    for (let i = 0; i < starts.length && starts[i].getTime() <= time; i++) index = i;
    if (index < 0) continue;
    const value = amount(row, metric);
    bars[index][row.viewMode] += value;
    bars[index].total += value;
  }
  return bars;
}
