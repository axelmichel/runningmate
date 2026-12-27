import { describe, expect, it } from "vitest";

import type { TrackPoint } from "@/bindings/TrackPoint";

import { axisOf, curvePath, placeOf, pointAt, rangeOf, ticksOf, widened } from "./course-math";

const track = (distances: number[], seconds = 60) =>
  distances.map((distance, i) => ({ distance, elapsed: i * seconds }) as TrackPoint);

describe("the axis", () => {
  it("runs over the distance, or over the time without one", () => {
    expect(axisOf(track([0, 1, 3]))).toMatchObject({ unit: "km", first: 0, last: 3 });
    expect(axisOf(track([0, 0, 0]))).toMatchObject({ unit: "min", first: 0, last: 2 });
  });

  it("can be drawn without points or with one", () => {
    for (const points of [track([]), track([0])]) {
      const axis = axisOf(points);
      expect(axis.last).toBeGreaterThan(axis.first);
      expect(ticksOf(axis)).toEqual([0]);
      expect(pointAt(axis, 0.5)).toBe(0);
    }
  });

  it.each([
    [0.35, [0, 0.1, 0.2, 0.3]],
    [2.4, [0, 0.5, 1, 1.5, 2]],
    [5, [0, 1, 2, 3, 4, 5]],
    [8.42, [0, 2, 4, 6, 8]],
    [42.2, [0, 10, 20, 30, 40]],
    [210, [0, 50, 100, 150, 200]],
  ])("of %f km has its marks at %j", (length, marks) => {
    expect(ticksOf(axisOf(track([0, length])))).toEqual(marks);
  });

  it("finds the nearest point to a place", () => {
    const axis = axisOf(track([0, 1, 3, 10]));
    expect([0, 0.04, 0.06, 0.19, 0.21, 0.6, 0.7, 1].map((place) => pointAt(axis, place))).toEqual([
      0, 0, 1, 1, 2, 2, 3, 3,
    ]);
    expect(placeOf(axis, 2)).toBeCloseTo(0.3);
  });
});

describe("a curve", () => {
  it("needs two values", () => {
    expect(rangeOf([])).toBeNull();
    expect(rangeOf([null, null])).toBeNull();
    expect(rangeOf([null, 150])).toBeNull();
    // One each of two lines is no curve, either.
    expect(rangeOf([5, null], [6, null])).toBeNull();
    expect(rangeOf([150, null, 130])).toEqual({ min: 130, max: 150 });
    expect(rangeOf([5, 6], [4, null])).toEqual({ min: 4, max: 6 });
  });

  it("isn't stretched by what hardly changes", () => {
    expect(widened({ min: 50, max: 50 }, 20)).toEqual({ min: 40, max: 60 });
    expect(widened({ min: 50, max: 54 }, 20)).toEqual({ min: 42, max: 62 });
    expect(widened({ min: 50, max: 70 }, 20)).toEqual({ min: 50, max: 70 });
  });

  it("has high values at the top, or low ones, and bridges gaps", () => {
    const axis = axisOf(track([0, 1, 2]));
    const range = { min: 100, max: 200 };
    expect(curvePath(axis, [100, 150, 200], range, 80)).toBe("M0.0 80.0L500.0 40.0L1000.0 0.0");
    expect(curvePath(axis, [100, null, 200], range, 80, true)).toBe("M0.0 0.0L1000.0 80.0");
    expect(curvePath(axis, [null, 200, 200], range, 80)).toBe("M500.0 0.0L1000.0 0.0");
  });
});
