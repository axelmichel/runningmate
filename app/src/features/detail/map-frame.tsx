import "leaflet/dist/leaflet.css";

import type { LatLngBoundsExpression, LatLngTuple } from "leaflet";
import { useEffect, useMemo, type ReactNode } from "react";
import {
  CircleMarker,
  MapContainer,
  Marker,
  Polyline,
  Tooltip,
  useMap,
  ZoomControl,
} from "react-leaflet";

import type { TrackPoint } from "@/bindings/TrackPoint";
import type { ViewMode } from "@/bindings/ViewMode";
import { t } from "@/i18n";
import { cn } from "@/lib/utils";

import { Basemap, MapCredit } from "./basemap";
import { markIcon } from "./map-icons";
import { splitLength } from "./splits";
import { kilometreMarkers } from "./track-markers";

/** Keeps Leaflet's size in sync when the surrounding layout changes, such as by the sidebar. */
function FitToContainer() {
  const map = useMap();
  useEffect(() => {
    const observer = new ResizeObserver(() => map.invalidateSize());
    observer.observe(map.getContainer());
    return () => observer.disconnect();
  }, [map]);
  return null;
}

/** The map of an activity, as tall as `className` makes it, with what lies on it as children. */
export function MapFrame({
  view,
  className,
  isMarking = false,
  isHidden = false,
  children,
}: {
  /** What it shows at first. */
  view: { bounds: LatLngBoundsExpression } | { center: LatLngTuple; zoom: number };
  className?: string;
  /** Clicks set points: with a crosshair, and a double click doesn't zoom. */
  isMarking?: boolean;
  /** While a dialog is open: WebKit paints Leaflet's tiles above it, whatever the z-index. */
  isHidden?: boolean;
  children: ReactNode;
}) {
  const isDark = document.documentElement.classList.contains("dark");
  return (
    <div
      className={cn(
        "map-frame relative isolate overflow-hidden rounded-[18px] border",
        isMarking && "[&_.leaflet-container]:cursor-crosshair",
        isHidden && "[&_.leaflet-container]:invisible",
        className,
      )}
    >
      <MapContainer
        {...("bounds" in view
          ? { bounds: view.bounds, boundsOptions: { padding: [32, 32] } }
          : { center: view.center, zoom: view.zoom })}
        className="absolute inset-0"
        attributionControl={false}
        zoomControl={false}
        doubleClickZoom={!isMarking}
      >
        <Basemap dark={isDark} />
        <ZoomControl zoomInTitle={t("Zoom in")} zoomOutTitle={t("Zoom out")} />
        <FitToContainer />
        {children}
      </MapContainer>
      <MapCredit />
    </div>
  );
}

/** Light or dark around a line, so it stands out from the streets below. */
export function Casing({ positions, weight = 9 }: { positions: LatLngTuple[]; weight?: number }) {
  return (
    <Polyline
      positions={positions}
      interactive={false}
      pathOptions={{ color: "var(--map-casing)", weight }}
    />
  );
}

/** The way that was recorded, in one colour. */
export function TrackLine({ positions }: { positions: LatLngTuple[] }) {
  return (
    <>
      <Casing positions={positions} />
      <Polyline
        positions={positions}
        interactive={false}
        pathOptions={{ color: "var(--track)", weight: 5 }}
      />
    </>
  );
}

/** A small disc on the map, with a number in it if there is one; nothing to click. */
export function Mark({
  position,
  text = "",
  size = 22,
  isOnTop = false,
  className,
}: {
  position: LatLngTuple;
  text?: string;
  size?: number;
  /** Over the kilometers and passes. */
  isOnTop?: boolean;
  className?: string;
}) {
  // A new icon would replace the element on the map.
  const icon = useMemo(
    () => markIcon(text, size, cn("map-still", className)),
    [text, size, className],
  );
  return (
    <Marker
      position={position}
      icon={icon}
      interactive={false}
      keyboard={false}
      zIndexOffset={isOnTop ? 1000 : 0}
    />
  );
}

/** Each full kilometre, or every fifth of a ride. */
export function KilometreMarks({ points, view }: { points: TrackPoint[]; view: ViewMode }) {
  const marks = useMemo(() => kilometreMarkers(points, splitLength(view)), [points, view]);
  return marks.map(({ km, position }) => <Mark key={km} position={position} text={String(km)} />);
}

/** Where it began, a ring, and where it ended, a disc; the ring lies on top in a round trip. */
export function EndMarks({ positions }: { positions: LatLngTuple[] }) {
  const ring = { color: "var(--track)", weight: 4, fillColor: "var(--card)", fillOpacity: 1 };
  return (
    <>
      <CircleMarker
        center={positions[positions.length - 1]}
        radius={7}
        pathOptions={{ ...ring, color: "var(--map-casing)", weight: 2, fillColor: "var(--track)" }}
      >
        <Tooltip>{t("Finish")}</Tooltip>
      </CircleMarker>
      <CircleMarker center={positions[0]} radius={7} pathOptions={ring}>
        <Tooltip>{t("Start")}</Tooltip>
      </CircleMarker>
    </>
  );
}
