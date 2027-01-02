import "leaflet/dist/leaflet.css";

import { keepPreviousData, useQuery } from "@tanstack/react-query";
import L, { type LatLngBoundsExpression, type LatLngTuple } from "leaflet";
import { Flame, Loader2 } from "lucide-react";
import { useEffect, useMemo, useRef, useState } from "react";
import { MapContainer, useMap, ZoomControl } from "react-leaflet";

import type { ActivityFilter } from "@/bindings/ActivityFilter";
import { Choices } from "@/components/choice";
import { Skeleton } from "@/components/ui/skeleton";
import { SportChoices } from "@/features/activities/sport-choices";
import { SPORT_COLORS, type ViewMode } from "@/features/activities/view-mode";
import { OPEN_RANGE, toDateRange, type RangeInput } from "@/features/connectors/range";
import { RangeFields } from "@/features/connectors/range-fields";
import { useToday } from "@/features/dashboard/use-today";
import { Basemap, MapCredit } from "@/features/detail/basemap";
import { t } from "@/i18n";
import { api } from "@/lib/api";

import { periodRange, type Period } from "./period";
import { decodePolyline } from "./polyline";

/** Where no track has been recorded yet: central Europe. */
const EMPTY_BOUNDS: LatLngBoundsExpression = [
  [45, 0],
  [55, 20],
];

type Track = { view: ViewMode; points: LatLngTuple[] };

function boundsOf(tracks: Track[]): LatLngBoundsExpression | null {
  let [south, west, north, east] = [Infinity, Infinity, -Infinity, -Infinity];
  for (const { points } of tracks) {
    for (const [lat, lon] of points) {
      south = Math.min(south, lat);
      north = Math.max(north, lat);
      west = Math.min(west, lon);
      east = Math.max(east, lon);
    }
  }
  return south === Infinity
    ? null
    : [
        [south, west],
        [north, east],
      ];
}

/**
 * Every track as a thin, translucent line in the colour of its sport on one shared canvas, so
 * routes run often add up to a stronger line. Drawn with Leaflet directly: thousands of react-leaflet layers would be slow.
 */
function TrackLayer({ tracks, dark }: { tracks: Track[]; dark: boolean }) {
  const map = useMap();
  useEffect(() => {
    const renderer = L.canvas({ padding: 0.5 });
    // A canvas takes no CSS variables, so the colours are looked up.
    const styles = getComputedStyle(map.getContainer());
    const color = (view: ViewMode) => styles.getPropertyValue(SPORT_COLORS[view].slice(4, -1));
    const style = { renderer, weight: 3, opacity: dark ? 0.45 : 0.4 };
    const layer = L.layerGroup(
      tracks.map(({ view, points }) => L.polyline(points, { ...style, color: color(view) })),
    ).addTo(map);
    return () => {
      layer.remove();
      renderer.remove();
    };
  }, [map, tracks, dark]);
  return null;
}

/**
 * Fits the tracks when the selection changes, and keeps the map sized to its container. Tracks
 * loaded again for the same selection leave zoom and position alone. `selection` is `null` while
 * the tracks shown are still those of the one before.
 */
function FitTracks({
  bounds,
  selection,
}: {
  bounds: LatLngBoundsExpression | null;
  selection: string | null;
}) {
  const map = useMap();
  const fitted = useRef<string | null>(null);
  useEffect(() => {
    const observer = new ResizeObserver(() => map.invalidateSize({ animate: false }));
    observer.observe(map.getContainer());
    return () => observer.disconnect();
  }, [map]);
  useEffect(() => {
    if (selection === null || selection === fitted.current) return;
    if (bounds) map.fitBounds(bounds, { padding: [24, 24], animate: false });
    // Without tracks there was nothing to fit yet: the first ones to arrive still are.
    fitted.current = bounds ? selection : null;
  }, [map, bounds, selection]);
  return null;
}

/** All GPS tracks on one map, by sport and period. */
export function RouteHeatmapPage() {
  const [view, setView] = useState<ViewMode>("All");
  const [period, setPeriod] = useState<Period>("all");
  const [custom, setCustom] = useState<RangeInput>(OPEN_RANGE);
  const today = useToday();
  const { from, to } = toDateRange(periodRange(period, custom, today));
  const filter = useMemo((): ActivityFilter => ({ minDate: from, maxDate: to }), [from, to]);
  // Tracks are stored once per activity, so a result stays valid until activities change;
  // imports, edits and deletes invalidate the "activities" key.
  const { data, isPending, isFetching, isPlaceholderData } = useQuery({
    queryKey: ["activities", "routeHeatmap", view, filter],
    queryFn: () => api.routeHeatmap(view, filter),
    staleTime: Infinity,
    placeholderData: keepPreviousData,
  });
  const tracks = useMemo(
    () => (data?.tracks ?? []).map(({ view, line }) => ({ view, points: decodePolyline(line) })),
    [data],
  );
  const bounds = useMemo(() => boundsOf(tracks), [tracks]);
  const dark = document.documentElement.classList.contains("dark");

  return (
    <div className="flex h-full flex-col gap-[18px] px-7 pt-px pb-8">
      <div className="flex flex-wrap items-center justify-between gap-4">
        <SportChoices value={view} onChange={setView} />
        <div className="flex flex-wrap items-center gap-3.5">
          <p className="flex items-center gap-2 text-sm text-muted-foreground">
            {isFetching && <Loader2 className="size-4 animate-spin" />}
            {data && t("{{count}} activities", { count: tracks.length })}
          </p>
          <Choices<Period>
            label={t("Period")}
            options={[
              { value: "all", label: t("Since the start") },
              { value: "year", label: t("This year") },
              { value: "custom", label: t("Custom period") },
            ]}
            value={period}
            onChange={setPeriod}
          />
        </div>
      </div>
      {period === "custom" && (
        <div className="flex justify-end">
          <RangeFields
            id="heatmap-range"
            value={custom}
            onChange={setCustom}
            hint={t("Optional. Without dates, every activity is shown.")}
          />
        </div>
      )}
      {isPending ? (
        <div className="relative min-h-0 flex-1">
          <Skeleton className="size-full rounded-[18px]" />
          <p className="absolute inset-0 flex items-center justify-center text-sm text-muted-foreground">
            {t("Preparing the tracks. The first time this can take a moment.")}
          </p>
        </div>
      ) : (
        <div className="map-frame relative isolate min-h-0 flex-1 overflow-hidden rounded-[18px] border">
          <MapContainer
            bounds={bounds ?? EMPTY_BOUNDS}
            className="size-full"
            attributionControl={false}
            zoomControl={false}
            preferCanvas
          >
            <Basemap dark={dark} />
            <ZoomControl zoomInTitle={t("Zoom in")} zoomOutTitle={t("Zoom out")} />
            <TrackLayer tracks={tracks} dark={dark} />
            <FitTracks
              bounds={bounds}
              selection={isPlaceholderData ? null : JSON.stringify([view, filter])}
            />
          </MapContainer>
          <MapCredit />
          {tracks.length === 0 && (
            <div className="pointer-events-none absolute inset-0 z-[1000] flex flex-col items-center justify-center gap-2 text-sm text-muted-foreground">
              <Flame className="size-8" />
              <span className="rounded-md bg-background/80 px-3 py-1">
                {t("No activities with a GPS track in this selection.")}
              </span>
            </div>
          )}
        </div>
      )}
    </div>
  );
}
