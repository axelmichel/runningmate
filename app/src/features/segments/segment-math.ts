import type { QueryClient } from "@tanstack/react-query";
import type { LatLngBoundsExpression, LatLngTuple } from "leaflet";

import type { ActivitySegmentEffort } from "@/bindings/ActivitySegmentEffort";
import type { RankedEffort } from "@/bindings/RankedEffort";
import type { RouteSegment } from "@/bindings/RouteSegment";
import type { TrackPoint } from "@/bindings/TrackPoint";
import type { ViewMode } from "@/bindings/ViewMode";
import { VIEW_MODES } from "@/features/activities/view-mode";
import i18n from "@/i18n";
import { formatNumber, formatPace } from "@/lib/format";

/** Shortest segment (km); the backend refuses anything below 100 m. */
export const MIN_SEGMENT_KM = 0.1;

/** Whether a stretch (km) can be saved, in the whole metres that are shown of it. */
export const isLongEnough = (km: number) => Math.round(km * 1000) >= MIN_SEGMENT_KM * 1000;

/** Places that earn a trophy. */
export const TROPHY_RANKS = 3;

/** Gold, silver and bronze for the first three places. */
export const TROPHY_COLORS = ["#e5b31b", "#a7adb5", "#c3814a"];

export const SEGMENT_COLOR = "#f37651";
export const START_COLOR = "#f6b48f";
export const FINISH_COLOR = "#e13342";

/** Bounds of a list of positions. */
export function boundsOf(line: LatLngTuple[]): LatLngBoundsExpression {
  const lats = line.map(([lat]) => lat);
  const lons = line.map(([, lon]) => lon);
  return [
    [Math.min(...lats), Math.min(...lons)],
    [Math.max(...lats), Math.max(...lons)],
  ];
}

export type SelectionStats = {
  /** km. */
  distance: number;
  /** m. */
  elevationGain: number;
  /** %. */
  avgGrade: number;
};

/** Distance, climb and average grade between two distances (km) of the series. */
export function selectionStats(points: TrackPoint[], startKm: number, endKm: number) {
  const inside = points.filter((p) => p.distance >= startKm && p.distance <= endKm);
  const distance = endKm - startKm;
  if (inside.length < 2 || distance <= 0) return { distance, elevationGain: 0, avgGrade: 0 };
  let elevationGain = 0;
  for (let i = 1; i < inside.length; i++) {
    elevationGain += Math.max(0, inside[i].elevation - inside[i - 1].elevation);
  }
  const rise = inside[inside.length - 1].elevation - inside[0].elevation;
  return { distance, elevationGain, avgGrade: (rise / (distance * 1000)) * 100 };
}

/** Distance (m) over which the profile's grade is measured, so GPS noise doesn't make spikes. */
const GRADE_WINDOW = 50;

/** Grade (%) at each point, over [`GRADE_WINDOW`] centred on it. */
export function gradeSeries(points: { distance: number; elevation: number }[]): number[] {
  return points.map((p) => {
    let a = 0;
    let b = points.length - 1;
    while (a < points.length - 1 && points[a + 1].distance <= p.distance - GRADE_WINDOW / 2) a++;
    while (b > 0 && points[b - 1].distance >= p.distance + GRADE_WINDOW / 2) b--;
    const run = points[b].distance - points[a].distance;
    return run > 0 ? ((points[b].elevation - points[a].elevation) / run) * 100 : 0;
  });
}

/** Segments where the activity is among the fastest three. */
export function trophyCount(efforts: ActivitySegmentEffort[]): number {
  return new Set(efforts.filter((e) => e.rank <= TROPHY_RANKS).map((e) => e.segmentId)).size;
}

/** Pace (min/km) or, for rides, speed (km/h) over a segment, formatted with or without unit. */
export function formatEffortSpeed(
  view: ViewMode,
  metres: number,
  seconds: number,
  withUnit = true,
): string {
  if (seconds <= 0 || metres <= 0) return "–";
  if (view === "Cycling") {
    const speed = formatNumber(metres / 1000 / (seconds / 3600), 1);
    return withUnit ? `${speed} km/h` : speed;
  }
  const pace = formatPace(seconds / 60 / (metres / 1000));
  return withUnit ? `${pace} /km` : pace;
}

export function formatGrade(percent: number): string {
  return `${formatNumber(percent, 1)} %`;
}

/** With its sign, so up and down can be told: "+3.9 %". */
export const signedGrade = (percent: number) =>
  `${Math.round(percent * 10) > 0 ? "+" : ""}${formatGrade(percent)}`;

export type SegmentGroup = { view: ViewMode; segments: RouteSegment[] };

/** The segments by sport, in the order of the choices, without empty groups. */
export const bySport = (segments: RouteSegment[]): SegmentGroup[] =>
  VIEW_MODES.map(({ mode }) => ({
    view: mode,
    segments: segments.filter(({ view }) => view === mode),
  })).filter((group) => group.segments.length > 0);

/** The segment beside the list: the one `picked` as long as it is in there, else the first. */
export function shownSegment(groups: SegmentGroup[], picked: number | null): number | null {
  const all = groups.flatMap(({ segments }) => segments);
  return (all.find(({ id }) => id === picked) ?? all[0])?.id ?? null;
}

/** Month of a segment's first pass, with the year unless it is this one: "October". */
export function firstMonth(efforts: RankedEffort[], now = new Date()): string {
  const first = new Date(Math.min(...efforts.map(({ date }) => date)) * 1000);
  const year = first.getFullYear() === now.getFullYear() ? undefined : "numeric";
  return new Intl.DateTimeFormat(i18n.language, { month: "long", year }).format(first);
}

/** The line of a segment in a square of `size`, as on a map with north at the top. */
export function shapeOf(
  points: { latitude: number; longitude: number }[],
  size: number,
  margin: number,
): [number, number][] {
  if (points.length === 0) return [];
  const narrower = Math.cos((points[0].latitude * Math.PI) / 180);
  const line = points.map((p) => [p.longitude * narrower, -p.latitude]);
  const [xs, ys] = [line.map(([x]) => x), line.map(([, y]) => y)];
  const [left, top] = [Math.min(...xs), Math.min(...ys)];
  const [width, height] = [Math.max(...xs) - left, Math.max(...ys) - top];
  const scale = (size - 2 * margin) / (Math.max(width, height) || 1);
  return line.map(([x, y]) => [
    size / 2 + (x - left - width / 2) * scale,
    size / 2 + (y - top - height / 2) * scale,
  ]);
}

export function formatSegmentDistance(metres: number): string {
  return metres < 1000 ? `${formatNumber(metres)} m` : `${formatNumber(metres / 1000, 2)} km`;
}

/** Everything that shows segments or passes over them. */
export function invalidateSegments(queryClient: QueryClient) {
  void queryClient.invalidateQueries({ queryKey: ["routeSegments"] });
  void queryClient.invalidateQueries({ queryKey: ["routeSegment"] });
  void queryClient.invalidateQueries({ queryKey: ["segmentEfforts"] });
}
