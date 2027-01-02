import { describe, expect, it } from "vitest";

import type { ActivitySegmentEffort } from "@/bindings/ActivitySegmentEffort";
import type { RankedEffort } from "@/bindings/RankedEffort";
import type { RouteSegment } from "@/bindings/RouteSegment";
import type { TrackPoint } from "@/bindings/TrackPoint";

import {
  bySport,
  firstMonth,
  gradeSeries,
  isLongEnough,
  selectionStats,
  shapeOf,
  shownSegment,
  signedGrade,
  trophyCount,
} from "./segment-math";

/** A point every 100 m due north, climbing 5 m each. */
const points: TrackPoint[] = Array.from({ length: 11 }, (_, i) => ({
  distance: i / 10,
  elapsed: i * 30,
  latitude: 48 + (i * 100) / 111_195,
  longitude: 11,
  elevation: 100 + i * 5,
  heartRate: null,
  pace: null,
  gap: null,
  cadence: null,
  power: null,
}));

function effort(segmentId: number, rank: number): ActivitySegmentEffort {
  return {
    id: segmentId * 10 + rank,
    segmentId,
    title: "",
    distance: 500,
    avgGrade: 0,
    elevationGain: 0,
    startKm: 0,
    endKm: 0.5,
    elapsed: 100,
    avgHeartRate: null,
    rank,
    tries: 5,
  };
}

describe("segment math", () => {
  it("measures a selection", () => {
    const stats = selectionStats(points, 0.2, 0.6);
    expect(stats.distance).toBeCloseTo(0.4);
    expect(stats.elevationGain).toBeCloseTo(20);
    expect(stats.avgGrade).toBeCloseTo(5);
  });

  it("measures the grade along a profile", () => {
    const profile = Array.from({ length: 21 }, (_, i) => ({
      distance: i * 10,
      elevation: i < 10 ? 100 : 100 + (i - 10) * 1,
    }));
    const grades = gradeSeries(profile);
    expect(grades[2]).toBeCloseTo(0);
    expect(grades[18]).toBeCloseTo(10);
  });

  it("counts each segment in the top three once", () => {
    expect(trophyCount([effort(1, 1), effort(1, 2), effort(2, 3), effort(3, 4)])).toBe(2);
    expect(trophyCount([])).toBe(0);
  });
});

describe("the shortest segment", () => {
  it("has 100 m, as they are shown", () => {
    expect([0, 0.0994, 0.0995, 0.1, 2].map(isLongEnough)).toEqual([false, false, true, true, true]);
    // Not exactly 0.1 in the computer.
    expect(isLongEnough(5.4 - 5.3)).toBe(true);
  });
});

describe("the list of segments", () => {
  const of = (id: number, view: string) => ({ id, view }) as RouteSegment;
  const groups = bySport([of(1, "Walking"), of(2, "Running"), of(3, "Walking")]);

  it("is grouped by sport, in the order of the choices", () => {
    expect(groups.map(({ view, segments }) => [view, segments.map(({ id }) => id)])).toEqual([
      ["Running", [2]],
      ["Walking", [1, 3]],
    ]);
    expect(bySport([])).toEqual([]);
  });

  it("shows the picked one, or the first while that isn't in it", () => {
    expect([shownSegment(groups, 3), shownSegment(groups, 9)]).toEqual([3, 2]);
    expect([shownSegment(groups, null), shownSegment([], 3)]).toEqual([2, null]);
  });

  it("tells up from down", () => {
    expect([3.94, 0.04, 0, -1.1].map(signedGrade)).toEqual(["+3.9 %", "0.0 %", "0.0 %", "-1.1 %"]);
  });

  it("names the month of the first pass, with another year", () => {
    const passes = [new Date(2026, 10, 12), new Date(2026, 9, 1)].map(
      (date) => ({ date: date.getTime() / 1000 }) as RankedEffort,
    );
    expect(firstMonth(passes, new Date(2026, 11, 24))).toBe("October");
    expect(firstMonth(passes, new Date(2027, 0, 1))).toBe("October 2026");
  });

  it("draws the shape with north at the top, in the middle of its square", () => {
    const north = [
      { latitude: 48, longitude: 11 },
      { latitude: 49, longitude: 11 },
    ];
    expect(shapeOf(north, 64, 12)).toEqual([
      [32, 52],
      [32, 12],
    ]);
    expect(shapeOf([north[0], north[0]], 64, 12)).toEqual([
      [32, 32],
      [32, 32],
    ]);
    expect(shapeOf([], 64, 12)).toEqual([]);
  });
});
