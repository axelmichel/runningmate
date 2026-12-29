import type { QueryClient } from "@tanstack/react-query";

/** `[lowest, highest]` bpm of zones 1–5 for upper bounds, with zone 1 starting at `floor`. */
export function zoneRanges(floor: number, upper: number[]): [number, number][] {
  return upper.map((bound, i) => [i === 0 ? floor : upper[i - 1] + 1, bound]);
}

/**
 * Refetches everything drawn from the zones or the heart rates. Saving the zones or the profile can
 * change them: without entered heart rates they follow age and sex.
 */
export function invalidateZones(queryClient: QueryClient) {
  for (const key of ["zones", "zonePreview", "heartRateTrend", "health", "training"]) {
    void queryClient.invalidateQueries({ queryKey: [key] });
  }
}
