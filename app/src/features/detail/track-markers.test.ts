import { describe, expect, it } from "vitest";

import type { TrackPoint } from "@/bindings/TrackPoint";

import {
  bearing,
  directionArrows,
  endOfStretch,
  positionsBetween,
  snapToPass,
} from "./track-markers";

const point = (distance: number, latitude: number, longitude: number): TrackPoint => ({
  distance,
  elapsed: 0,
  latitude,
  longitude,
  elevation: 0,
  heartRate: null,
  pace: null,
  gap: null,
  cadence: null,
  power: null,
});

/** 2 km due north, a point every 100 m. */
const north = Array.from({ length: 21 }, (_, i) => point(i / 10, 48 + (i * 100) / 111_195, 11));

describe("track markers", () => {
  it("measures the bearing on the map", () => {
    expect(bearing(north[0], north[1])).toBeCloseTo(0);
    expect(bearing(point(0, 48, 11), point(0.1, 48, 11.01))).toBeCloseTo(90);
    expect(bearing(north[1], north[0])).toBeCloseTo(180);
    expect(bearing(point(0, 48, 11.01), point(0.1, 48, 11))).toBeCloseTo(270);
  });

  it("points arrows the way the track was recorded", () => {
    const arrows = directionArrows(north);
    // 2 km / 40 → every 100 m, starting halfway.
    expect(arrows).toHaveLength(20);
    expect(arrows.every((a) => Math.abs(a.bearing) < 1e-6)).toBe(true);
    expect(arrows[0].position[0]).toBeCloseTo(48 + 50 / 111_195);
    const back = directionArrows([...north].reverse().map((p, i) => ({ ...p, distance: i / 10 })));
    expect(back.every((a) => Math.abs(a.bearing - 180) < 1e-6)).toBe(true);
  });

  it("limits arrows to a stretch", () => {
    const arrows = directionArrows(north, 0.5, 1);
    expect(arrows.length).toBeGreaterThan(0);
    expect(arrows.every((a) => a.position[0] > north[5].latitude)).toBe(true);
    expect(arrows.every((a) => a.position[0] < north[10].latitude)).toBe(true);
  });

  it("snaps to the first pass, or the next one after a start", () => {
    // Out and back past the same spot: near at 2–4 (out) and 14–16 (back).
    const pixels = [50, 30, 10, 3, 12, 40, 80, 120, 200, 120, 80, 40, 30, 25, 9, 1, 8, 30, 60];
    expect(snapToPass(pixels, 20)).toBe(3);
    // The end after a start at index 6 is the way back, not the closer-looking outbound point.
    expect(snapToPass(pixels, 20, 6)).toBe(15);
    expect(snapToPass(pixels, 0.5)).toBeNull();
  });

  it("ends a stretch at the next pass far enough on, or else at the nearer point", () => {
    // Every 100 m; points 1 and 11 are at the same spot.
    const track = north.map((p, i) => ({ ...p, distance: i / 10 }));
    const near = (...at: number[]) => track.map((_, i) => (at.includes(i) ? 3 : 90));
    const end = (pixels: number[], startKm: number, leastKm = 0.3) =>
      endOfStretch(track, pixels, 20, startKm, leastKm);
    expect(end(near(1, 11), 0)).toBe(11);
    // Exactly the least counts.
    expect(end(near(3), 0)).toBe(3);
    expect(end(near(1), 0)).toBe(1);
    // Neither before the start, nor on it, nor beside the track, nor after its end.
    expect(end(near(1), 0.1)).toBeNull();
    expect(end(near(1), 0.5)).toBeNull();
    expect(end(near(), 0)).toBeNull();
    expect(end(near(20), 2)).toBeNull();
    // Too close to the end of the track for a whole one.
    expect(end(near(20), 1.9)).toBe(20);
  });

  it("takes the points between two distances", () => {
    expect(positionsBetween(north, 0.1, 0.3)).toHaveLength(3);
    expect(positionsBetween(north, 5, 6)).toEqual([]);
  });
});
