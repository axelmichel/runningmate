import type { TrackPoint } from "@/bindings/TrackPoint";

/** What the curves of an activity share: the place of every point along them. */
export type Axis = {
  unit: "km" | "min";
  /** Kilometres or minutes of each point. */
  at: number[];
  first: number;
  /** At least a little beyond the first, so places can be worked out. */
  last: number;
};

/** Over the distance, and over the time where none was recorded (such as on a treadmill). */
export function axisOf(points: TrackPoint[]): Axis {
  const distances = points.map((p) => p.distance);
  const isMoving = points.length > 0 && distances[distances.length - 1] > distances[0];
  const at = isMoving ? distances : points.map((p) => p.elapsed / 60);
  const first = at[0] ?? 0;
  const last = Math.max(first + 1e-6, at[at.length - 1] ?? 0);
  return { unit: isMoving ? "km" : "min", at, first, last };
}

/** Where on the axis a point is, 0–1. */
export const placeOf = ({ at, first, last }: Axis, index: number) =>
  (at[index] - first) / (last - first);

/** The point nearest to a place 0–1. */
export function pointAt(axis: Axis, place: number): number {
  const wanted = axis.first + place * (axis.last - axis.first);
  const { at } = axis;
  let low = 0;
  let high = at.length - 1;
  while (low < high) {
    const middle = (low + high) >> 1;
    if (at[middle] < wanted) low = middle + 1;
    else high = middle;
  }
  return low > 0 && wanted - at[low - 1] < at[low] - wanted ? low - 1 : low;
}

/** Marks of the axis at round values, five steps at most: 0, 2, 4, 6, 8 for 8.42 km. */
export function ticksOf({ first, last }: Axis): number[] {
  const length = last - first;
  let step = 0.1;
  for (let i = 0; length / step > 5; i++) step *= [2, 2.5, 2][i % 3];
  const count = Math.floor(length / step + 1e-9);
  return Array.from({ length: count + 1 }, (_, i) => Math.round((first + i * step) * 10) / 10);
}

export type Range = { min: number; max: number };

/** Lowest and highest value; `null` with fewer than two, which make no curve. */
export function rangeOf(...curves: (number | null)[][]): Range | null {
  const known = curves.map((values) => values.filter((v): v is number => v !== null));
  if (!known.some((values) => values.length > 1)) return null;
  const all = known.flat();
  // Not spread into `Math.min`: a long list would be too many arguments.
  return {
    min: all.reduce((a, b) => Math.min(a, b)),
    max: all.reduce((a, b) => Math.max(a, b)),
  };
}

/** Widens a range to `least` around its middle, so what hardly changes doesn't look like a climb. */
export function widened({ min, max }: Range, least: number): Range {
  const missing = Math.max(0, least - (max - min)) / 2;
  return { min: min - missing, max: max + missing };
}

export const CURVE_WIDTH = 1000;

/**
 * The curve as an SVG path, `CURVE_WIDTH` wide and `height` high, the highest value at the top, or
 * with `isReversed` the lowest. Points without a value are bridged.
 */
export function curvePath(
  axis: Axis,
  values: (number | null)[],
  { min, max }: Range,
  height: number,
  isReversed = false,
): string {
  const span = max - min || 1;
  return values
    .flatMap((value, i) => {
      if (value === null) return [];
      const share = (value - min) / span;
      const x = placeOf(axis, i) * CURVE_WIDTH;
      const y = (isReversed ? share : 1 - share) * height;
      return [`${x.toFixed(1)} ${y.toFixed(1)}`];
    })
    .map((place, i) => `${i === 0 ? "M" : "L"}${place}`)
    .join("");
}
