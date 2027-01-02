/** How the route on the map is coloured by a value along it, as in the iPhone app. */

import { ZONE_COLORS } from "./zone-gradient";

/** Into how many colours a scale is divided, on the route and beside it. */
export const COLOR_STEPS = 12;

/** The values at the first and the last colour; for a pace the first is the slower one. */
export type Scale = { low: number; high: number };

/** The value in the middle of the lowest and highest 5 %, so single outliers don't count. */
function percentiles(values: number[]): [number, number] | null {
  const sorted = values.filter(Number.isFinite).sort((x, y) => x - y);
  if (sorted.length === 0) return null;
  const at = (q: number) => sorted[Math.round(q * (sorted.length - 1))];
  return [at(0.05), at(0.95)];
}

/** 5th–95th percentile range, so single outliers don't flatten the colours. */
export function robustRange(values: number[]): [number, number] {
  const [low, high] = percentiles(values) ?? [0, 1];
  return low === high ? [low - 1, high + 1] : [low, high];
}

/** The scale of what was recorded, with `isReversed` from high to low; `null` without values. */
export function scaleOf(values: (number | null)[], isReversed = false): Scale | null {
  const range = percentiles(values.filter((value) => value !== null));
  if (!range) return null;
  const [low, high] = isReversed ? [range[1], range[0]] : range;
  return { low, high };
}

/** Which colour a value has; beyond the scale that of its end, and `null` without a value. */
export function stepOf({ low, high }: Scale, value: number | null): number | null {
  if (value === null) return null;
  // All the same: neither low nor high.
  const share = low === high ? 0.5 : (value - low) / (high - low);
  return Math.round(Math.min(1, Math.max(0, share)) * (COLOR_STEPS - 1));
}

/** The colour of a step, between those of the heart-rate zones; without a value a plain grey. */
export function stepColor(step: number | null): string {
  if (step === null) return "var(--curve-behind)";
  const place = (step / (COLOR_STEPS - 1)) * (ZONE_COLORS.length - 1);
  const before = Math.min(Math.floor(place), ZONE_COLORS.length - 2);
  const share = Math.round((1 - (place - before)) * 100);
  return `color-mix(in srgb, ${ZONE_COLORS[before]} ${share}%, ${ZONE_COLORS[before + 1]})`;
}

/** Points of the same colour in a row: the way from the first to the last. */
export type Run = { from: number; to: number; step: number | null };

/** Cuts a way where its colour changes; each run begins where the one before ended. */
export function runsOf(steps: (number | null)[]): Run[] {
  const runs: Run[] = [];
  for (let i = 1; i < steps.length; i++) {
    const last = runs.at(-1);
    if (last && last.step === steps[i]) last.to = i;
    else runs.push({ from: i - 1, to: i, step: steps[i] });
  }
  return runs;
}
