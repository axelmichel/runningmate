import type { LatLngBoundsExpression, LatLngTuple } from "leaflet";
import { useQuery } from "@tanstack/react-query";
import { ChartLine, List, MapPin } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { Polyline, useMap } from "react-leaflet";

import type { TrackPoint } from "@/bindings/TrackPoint";
import type { ViewMode } from "@/bindings/ViewMode";
import { Choices, Toggle } from "@/components/choice";
import { Skeleton } from "@/components/ui/skeleton";
import { useStored } from "@/hooks/use-stored";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber } from "@/lib/format";

import { COLOR_STEPS, runsOf, scaleOf, stepColor, stepOf, type Scale } from "./color-scale";
import { Curves } from "./course-card";
import { axisOf, placeOf, pointAt, type Axis } from "./course-math";
import { Casing, EndMarks, KilometreMarks, MapFrame, Mark, TrackLine } from "./map-frame";
import { formatTempo } from "./splits";
import { SplitsPanel } from "./splits-panel";
import {
  createPlaceStore,
  indexAtKm,
  speedFromPace,
  usePlace,
  type PlaceStore,
} from "./track-position";
import { useSeries } from "./use-series";

const COLORINGS = ["track", "pace", "heartRate", "elevation"] as const;
type Coloring = (typeof COLORINGS)[number];

const COLORING_KEY = "runningmate-map-coloring";
const MARKS_KEY = "runningmate-map-distance-markers";
const SPLITS_KEY = "runningmate-map-splits";
const CHARTS_KEY = "runningmate-map-charts";

/** Shown until it is hidden. */
function useShown(key: string): [boolean, (isShown: boolean) => void] {
  const [shown, setShown] = useStored(key, ["shown", "hidden"], "shown");
  return [shown === "shown", (isShown) => setShown(isShown ? "shown" : "hidden")];
}

/** What the route is coloured by, along it, with the scale; `null` where nothing was recorded. */
function coloringOf(points: TrackPoint[], coloring: Exclude<Coloring, "track">, view: ViewMode) {
  const isRide = view === "Cycling";
  const values = points.map((point) => {
    switch (coloring) {
      case "pace":
        // Standing has no pace.
        return isRide ? speedFromPace(point.pace) : point.pace || null;
      case "heartRate":
        return point.heartRate || null;
      case "elevation":
        return point.elevation;
    }
  });
  const scale = scaleOf(values, coloring === "pace" && !isRide);
  // A file without elevations has 0 m everywhere.
  if (!scale || (coloring === "elevation" && values.every((value) => value === values[0]))) {
    return null;
  }
  return { scale, values };
}

function Legend({
  coloring,
  scale,
  view,
}: {
  coloring: Exclude<Coloring, "track">;
  scale: Scale;
  view: ViewMode;
}) {
  const label = (value: number) => {
    switch (coloring) {
      case "pace":
        return `${formatTempo(value, view)} ${view === "Cycling" ? t("km/h") : "/km"}`;
      case "heartRate":
        return `${formatNumber(value)} ${t("bpm")}`;
      case "elevation":
        return `${formatNumber(value)} m`;
    }
  };
  const colors = Array.from({ length: COLOR_STEPS }, (_, step) => stepColor(step));
  return (
    <div className="flex items-center gap-2 text-[13px] text-muted-foreground tabular-nums">
      <span>{label(scale.low)}</span>
      <span
        aria-hidden
        className="h-2 w-[150px] rounded-full"
        style={{ background: `linear-gradient(to right, ${colors.join(", ")})` }}
      />
      <span>{label(scale.high)}</span>
    </div>
  );
}

/** Where the line over the charts is, on the map, which follows when a kilometer is picked. */
function PositionMark({
  line,
  axis,
  store,
  picked,
}: {
  line: LatLngTuple[];
  axis: Axis;
  store: PlaceStore;
  /** The point the picked kilometer ends at. */
  picked: number | null;
}) {
  const map = useMap();
  useEffect(() => {
    if (picked !== null && !map.getBounds().contains(line[picked])) map.panTo(line[picked]);
  }, [map, line, picked]);
  const position = line[pointAt(axis, usePlace(store))];
  return <Mark position={position} size={16} isOnTop className="map-position" />;
}

function Charts({
  points,
  view,
  store,
  onMove,
}: {
  points: TrackPoint[];
  view: ViewMode;
  store: PlaceStore;
  onMove: (place: number) => void;
}) {
  return (
    <Curves
      title={t("Charts")}
      points={points}
      view={view}
      place={usePlace(store)}
      onMove={onMove}
      followsPointer
    />
  );
}

/** The route in one colour, or by pace or speed, heart rate or elevation. */
export function MapTab({ activityId, view }: { activityId: number; view: ViewMode }) {
  const { data: points, isPending } = useSeries(activityId);
  const { data: splits = [] } = useQuery({
    queryKey: ["segments", activityId],
    queryFn: () => api.activitySegments(activityId),
  });
  const [chosen, setChosen] = useStored(COLORING_KEY, COLORINGS, "track");
  const [showMarks, setShowMarks] = useShown(MARKS_KEY);
  const [showSplits, setShowSplits] = useShown(SPLITS_KEY);
  const [showCharts, setShowCharts] = useShown(CHARTS_KEY);
  const [picked, setPicked] = useState<{ row: number; point: number } | null>(null);
  const [store] = useState(createPlaceStore);

  const track = useMemo(() => {
    if (!points || points.length < 2) return null;
    const lats = points.map((p) => p.latitude);
    const lons = points.map((p) => p.longitude);
    const bounds: LatLngBoundsExpression = [
      [Math.min(...lats), Math.min(...lons)],
      [Math.max(...lats), Math.max(...lons)],
    ];
    return {
      bounds,
      axis: axisOf(points),
      line: points.map((p): LatLngTuple => [p.latitude, p.longitude]),
      colorings: {
        pace: coloringOf(points, "pace", view),
        heartRate: coloringOf(points, "heartRate", view),
        elevation: coloringOf(points, "elevation", view),
      },
    };
  }, [points, view]);
  // The choice stays for the next activity that has the values.
  const coloring = track && chosen !== "track" && track.colorings[chosen] ? chosen : "track";
  const colored = track && coloring !== "track" ? track.colorings[coloring] : null;
  const runs = useMemo(
    () => colored && runsOf(colored.values.map((value) => stepOf(colored.scale, value))),
    [colored],
  );

  if (isPending) return <Skeleton className="size-full" />;
  if (!points || !track) {
    return (
      <p className="text-sm text-muted-foreground">
        {t("No archived TCX file for this activity.")}
      </p>
    );
  }
  const { axis, bounds, line, colorings } = track;
  const labels: Record<Coloring, string> = {
    track: t("Track"),
    pace: view === "Cycling" ? t("Speed", { context: "metric" }) : t("Pace"),
    heartRate: t("Heart rate"),
    elevation: t("Elevation", { context: "altitude" }),
  };

  return (
    <div className="flex min-h-full flex-col gap-[18px]">
      <div className="flex flex-wrap items-center gap-2">
        <Choices
          label={t("Colour by")}
          options={COLORINGS.map((value) => ({
            value,
            label: labels[value],
            isDisabled: value !== "track" && !colorings[value],
          }))}
          value={coloring}
          onChange={setChosen}
        />
        {colored && coloring !== "track" && (
          <Legend coloring={coloring} scale={colored.scale} view={view} />
        )}
        <div className="ml-auto flex gap-2">
          <Toggle label={t("Marks")} icon={<MapPin />} isOn={showMarks} onChange={setShowMarks} />
          <Toggle
            label={t("Kilometers")}
            icon={<List />}
            isOn={showSplits}
            onChange={(isShown) => {
              setShowSplits(isShown);
              setPicked(null);
            }}
          />
          <Toggle
            label={t("Charts")}
            icon={<ChartLine />}
            isOn={showCharts}
            onChange={setShowCharts}
          />
        </div>
      </div>
      <div className="flex min-h-[438px] flex-1 gap-6">
        <MapFrame view={{ bounds }} className="min-w-0 flex-1">
          {runs ? (
            <>
              <Casing positions={line} />
              {runs.map(({ from, to, step }) => (
                <Polyline
                  key={`${coloring}-${from}`}
                  positions={line.slice(from, to + 1)}
                  interactive={false}
                  pathOptions={{ color: stepColor(step), weight: 5 }}
                />
              ))}
            </>
          ) : (
            <TrackLine positions={line} />
          )}
          <EndMarks positions={line} />
          {showMarks && <KilometreMarks points={points} view={view} />}
          {(showCharts || picked) && (
            <PositionMark line={line} axis={axis} store={store} picked={picked?.point ?? null} />
          )}
        </MapFrame>
        {showSplits && (
          <SplitsPanel
            rows={splits}
            view={view}
            selected={picked?.row ?? null}
            onSelect={(row, endKm) => {
              if (row === null) return setPicked(null);
              const point = indexAtKm(points, endKm);
              store.set(placeOf(axis, point));
              setPicked({ row, point });
            }}
          />
        )}
      </div>
      {showCharts && (
        <Charts
          points={points}
          view={view}
          store={store}
          onMove={(place) => {
            store.set(place);
            setPicked(null);
          }}
        />
      )}
    </div>
  );
}
