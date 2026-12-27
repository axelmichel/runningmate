import { useSyncExternalStore } from "react";

import type { SegmentRow } from "@/bindings/SegmentRow";
import type { TrackPoint } from "@/bindings/TrackPoint";

/**
 * The place (0–1) of the line over the charts, shared with the dot on the map without rendering
 * the whole map again on every move.
 */
export type PlaceStore = {
  get: () => number;
  set: (place: number) => void;
  subscribe: (listener: () => void) => () => void;
};

export function createPlaceStore(): PlaceStore {
  let place = 0.5;
  const listeners = new Set<() => void>();
  return {
    get: () => place,
    set: (next) => {
      if (next === place) return;
      place = next;
      listeners.forEach((listener) => listener());
    },
    subscribe: (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
  };
}

export function usePlace(store: PlaceStore): number {
  return useSyncExternalStore(store.subscribe, store.get);
}

/** Cumulative distance (km) at the end of each split. */
export function splitEnds(rows: SegmentRow[]): number[] {
  let total = 0;
  return rows.map((row) => (total += row.distance ?? 0));
}

/** Index of the first point at or beyond `km` (the last point past the end). */
export function indexAtKm(points: TrackPoint[], km: number): number {
  const i = points.findIndex((p) => p.distance >= km - 1e-9);
  return i < 0 ? points.length - 1 : i;
}

/** Speed (km/h) from a pace (min/km). */
export function speedFromPace(pace: number | null): number | null {
  return pace && pace > 0 ? 60 / pace : null;
}
