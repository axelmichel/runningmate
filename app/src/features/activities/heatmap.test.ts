import { describe, expect, it } from "vitest";

import type { ActivityRow } from "@/bindings/ActivityRow";
import { periodOf } from "@/features/calendar/period";

import { heatmapDays, heatmapWeeks } from "./heatmap";

describe("heatmap", () => {
  const today = "2026-11-14"; // Saturday
  const days = heatmapDays(periodOf("year", today), today);
  const row = (day: number, movingTime: number) =>
    ({
      date: new Date(2026, 10, day, 23, 59).getTime() / 1000,
      movingTime,
      duration: 9999,
    }) as ActivityRow;

  it("covers 365 days in Monday-first weeks", () => {
    const weeks = heatmapWeeks([], days);
    expect(weeks.every((w) => w.length === 7)).toBe(true);
    expect(weeks[0][0].day).toBe("2025-11-10"); // Monday before 15 Nov 2025
    const inside = weeks.flat().filter((c) => !c.outside);
    expect(inside).toHaveLength(365);
    expect(inside.at(-1)?.day).toBe(today);
  });

  it("covers all of a year that is over", () => {
    const inside = (year: string) =>
      heatmapWeeks([], heatmapDays(periodOf("year", `${year}-05-01`), today))
        .flat()
        .filter((c) => !c.outside)
        .map((c) => c.day);
    expect([inside("2025").at(0), inside("2025").at(-1)]).toEqual(["2025-01-01", "2025-12-31"]);
    expect(inside("2025")).toHaveLength(365);
    expect(inside("2024")).toHaveLength(366);
  });

  it("scales levels to the busiest day, without pauses", () => {
    const weeks = heatmapWeeks([row(10, 1800), row(10, 1800), row(11, 900)], days);
    const cells = new Map(weeks.flat().map((c) => [c.day, c]));
    expect(cells.get("2026-11-10")).toMatchObject({ level: 4, seconds: 3600 });
    expect(cells.get("2026-11-11")?.level).toBe(1);
    expect(cells.get("2026-11-12")?.level).toBe(0);
  });

  it("isn't scaled to a day it doesn't show", () => {
    const [earlier, own] = [new Date(2025, 0, 5), new Date(2026, 10, 10)].map((date, i) => ({
      ...row(1, i === 0 ? 9000 : 900),
      date: date.getTime() / 1000,
    }));
    const cells = heatmapWeeks([earlier, own], days).flat();
    expect(cells.find((c) => c.day === "2026-11-10")?.level).toBe(4);
  });
});
