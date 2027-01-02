import { describe, expect, it } from "vitest";

import type { SegmentRow } from "@/bindings/SegmentRow";

import { barsOf, formatTempo, restOf, splitName, tempoOf, timeOf } from "./splits";

const row = (index: number, more: Partial<SegmentRow> = {}) =>
  ({ index, distance: 1, duration: 300, pace: 5, speed: 20 / 6, ...more }) as SegmentRow;

const bars = (paces: (number | null)[], last = 1) =>
  barsOf(
    paces.map((pace, i) => row(i, { pace, distance: i === paces.length - 1 ? last : 1 })),
    "Running",
  ).map((bar) => bar && [Math.round(bar.share * 100), bar.isFastest]);

describe("the kilometers", () => {
  it("are named by the one they lead to, every fifth of a ride", () => {
    expect([0, 8].map((i) => splitName(row(i), "Running"))).toEqual([1, 9]);
    expect([0, 8].map((i) => splitName(row(i), "Cycling"))).toEqual([5, 45]);
  });

  it("tell how long one is that isn't full", () => {
    expect(restOf(row(0), "Running")).toBeNull();
    expect(restOf(row(0, { distance: 0.998 }), "Running")).toBeNull();
    expect(restOf(row(8, { distance: 0.42 }), "Running")).toBe(0.42);
    expect(restOf(row(8, { distance: 2.3 }), "Cycling")).toBe(2.3);
    expect(restOf(row(8, { distance: null }), "Running")).toBeNull();
  });

  it("have a pace, or on a ride a speed", () => {
    const { pace, speed } = { pace: 5.5, speed: 7 };
    expect(formatTempo(tempoOf(row(0, { pace, speed }), "Running"), "Running")).toBe("5:30");
    expect(formatTempo(tempoOf(row(0, { pace, speed }), "Cycling"), "Cycling")).toBe("25.2");
    expect(tempoOf(row(0, { pace: 0, speed: null }), "Running")).toBeNull();
    expect(formatTempo(tempoOf(row(0, { speed: null }), "Cycling"), "Cycling")).toBe("–");
    expect([row(0), row(0, { duration: null })].map(timeOf)).toEqual(["5:00", "–"]);
  });
});

describe("the bars", () => {
  it("are longer the faster it was, and mark the fastest", () => {
    expect(bars([6, 5, 5.5])).toEqual([
      [40, false],
      [85, true],
      [63, false],
    ]);
  });

  it("go by the full kilometers, not by a short rest", () => {
    // Faster than all, and slower than all.
    expect(bars([6, 5, 4.5], 0.2)).toEqual([
      [40, false],
      [85, true],
      [100, false],
    ]);
    expect(bars([6, 5, 12], 0.2)[2]).toEqual([5, false]);
  });

  it("have no fastest where there is only one, or all are the same", () => {
    expect(bars([5])).toEqual([[85, false]]);
    expect(bars([5, 5])).toEqual([
      [85, false],
      [85, false],
    ]);
    expect(bars([5], 0.4)).toEqual([[85, false]]);
  });

  it("leave out a kilometer without a pace", () => {
    expect(bars([6, null, 5])[1]).toBeNull();
    expect(bars([null])).toEqual([null]);
    expect(bars([])).toEqual([]);
  });

  it("go by the speed of a ride", () => {
    const rows = [6, 8].map((speed, i) => row(i, { speed, pace: null, distance: 5 }));
    expect(barsOf(rows, "Cycling").map((bar) => bar?.isFastest)).toEqual([false, true]);
  });
});
