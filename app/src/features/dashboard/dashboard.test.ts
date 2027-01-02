import { describe, expect, it } from "vitest";

import type { ActivityRow } from "@/bindings/ActivityRow";

import {
  byDay,
  chartBars,
  chartStarts,
  localDay,
  parseLocalDay,
  perWeek,
  yearStart,
} from "./dashboard";

describe("dashboard", () => {
  it("reads picked days", () => {
    expect(parseLocalDay("2026-10-18")).toEqual(new Date(2026, 9, 18));
    expect(parseLocalDay("2026-02-30")).toBeNull();
    expect(parseLocalDay("")).toBeNull();
  });

  it("groups activities by local day", () => {
    const row = (id: number, date: Date) =>
      ({ id, date: Math.floor(date.getTime() / 1000) }) as ActivityRow;
    const days = byDay([
      row(1, new Date(2026, 10, 14, 7)),
      row(2, new Date(2026, 10, 14, 19)),
      row(3, new Date(2026, 10, 13, 12)),
    ]);
    expect(days.get("2026-11-14")?.map((r) => r.id)).toEqual([1, 2]);
    expect(days.get("2026-11-13")?.map((r) => r.id)).toEqual([3]);
  });

  it("averages per week and starts the year on 1 January", () => {
    expect(perWeek({ count: 10, distance: 40, movingTime: 14400, elevationGain: 400 })).toEqual({
      count: 2.5,
      distance: 10,
      movingTime: 3600,
      elevationGain: 100,
    });
    expect(new Date(yearStart(new Date(2026, 10, 14)) * 1000)).toEqual(new Date(2026, 0, 1));
  });
});

describe("bar chart", () => {
  const today = new Date(2026, 10, 14, 18);
  const row = (date: Date, viewMode: ActivityRow["viewMode"], distance: number) =>
    ({
      id: 1,
      date: Math.floor(date.getTime() / 1000),
      viewMode,
      distance,
      // With an hour of pause, which doesn't count.
      duration: 7200,
      movingTime: 3600,
      elevationGain: 50,
    }) as ActivityRow;

  it("starts the bars on Mondays or on the first of the month", () => {
    const weeks = chartStarts("week", today);
    expect(weeks).toHaveLength(12);
    expect(localDay(weeks[11])).toBe("2026-11-09");
    expect(localDay(weeks[0])).toBe("2026-08-24");
    const months = chartStarts("month", today);
    expect(localDay(months[11])).toBe("2026-11-01");
    expect(localDay(months[0])).toBe("2025-12-01");
  });

  it("stacks the sports per week and month and drops older activities", () => {
    const rows = [
      row(new Date(2026, 10, 9, 7), "Running", 10),
      row(new Date(2026, 10, 14, 9), "Cycling", 40),
      row(new Date(2026, 10, 8, 9), "Walking", 5),
      row(new Date(2026, 0, 1, 9), "Running", 99),
      row(new Date(2026, 10, 10, 9), "All", 7),
    ];
    const weeks = chartBars(rows, "week", "distance", today);
    expect([weeks[11].Running, weeks[11].Cycling, weeks[11].total]).toEqual([10, 40, 57]);
    expect(weeks[10].Walking).toBe(5);
    // The other sports count, too, so that the bars add up to the sums beside them.
    expect(weeks[11].All).toBe(7);
    expect(weeks.reduce((sum, bar) => sum + bar.total, 0)).toBe(62);

    const months = chartBars(rows, "month", "duration", today);
    expect(months[11].total).toBe(4);
    expect(months[1].Running).toBe(1);
    expect(chartBars(rows, "month", "elevation", today)[11].Walking).toBe(50);
  });
});
