import type { SegmentRow } from "@/bindings/SegmentRow";
import type { ViewMode } from "@/bindings/ViewMode";
import { clock } from "@/features/calendar/period-texts";
import { formatNumber, formatPace } from "@/lib/format";

/** Kilometres of a full split, as in `importer/segments.rs`. */
export const splitLength = (view: ViewMode) => (view === "Cycling" ? 5 : 1);

/** What a split is called: the kilometre it is, or for a ride the one it leads to. */
export const splitName = ({ index }: SegmentRow, view: ViewMode) => (index + 1) * splitLength(view);

/** How long a split is that isn't a full one, such as the last; else `null`. */
export function restOf({ distance }: SegmentRow, view: ViewMode): number | null {
  return distance !== null && distance < splitLength(view) - 0.005 ? distance : null;
}

/** Pace in min/km, or for a ride speed in km/h; `null` where neither is known. */
export function tempoOf({ pace, speed }: SegmentRow, view: ViewMode): number | null {
  const tempo = view === "Cycling" ? speed && speed * 3.6 : pace;
  return tempo && tempo > 0 ? tempo : null;
}

/** Shares of the bar for the slowest and the fastest full split. */
const SLOWEST = 0.4;
const FASTEST = 0.85;

export type Bar = { share: number; isFastest: boolean };

/**
 * How far the bar of each split goes, the faster the farther; `null` without a tempo. The full
 * splits set the scale, and only one of them is the fastest: a short rest at the end proves little.
 */
export function barsOf(rows: SegmentRow[], view: ViewMode): (Bar | null)[] {
  const fastness = rows.map((row) => {
    const tempo = tempoOf(row, view);
    return tempo === null ? null : view === "Cycling" ? tempo : -tempo;
  });
  const known = (values: (number | null)[]) => values.filter((v): v is number => v !== null);
  const full = known(fastness.map((value, i) => (restOf(rows[i], view) === null ? value : null)));
  const scale = full.length > 0 ? full : known(fastness);
  const low = Math.min(...scale);
  const high = Math.max(...scale);
  const fastest =
    low < high
      ? fastness.findIndex((value, i) => value === high && restOf(rows[i], view) === null)
      : -1;
  return fastness.map((value, i) => {
    if (value === null) return null;
    const place = low < high ? (value - low) / (high - low) : 1;
    const share = SLOWEST + place * (FASTEST - SLOWEST);
    return { share: Math.min(1, Math.max(0.05, share)), isFastest: i === fastest };
  });
}

/** "5:29", or for a ride "24.3". */
export const formatTempo = (tempo: number | null, view: ViewMode) =>
  view === "Cycling" ? formatNumber(tempo, 1) : formatPace(tempo);

export const timeOf = ({ duration }: SegmentRow) => (duration === null ? "–" : clock(duration));
