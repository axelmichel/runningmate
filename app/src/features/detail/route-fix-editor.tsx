import { useQuery } from "@tanstack/react-query";
import type { LatLngTuple } from "leaflet";
import { useMemo, useRef, useState } from "react";
import { Marker, Polyline, useMapEvents } from "react-leaflet";
import { toast } from "sonner";

import type { FixEdit } from "@/bindings/FixEdit";
import type { FixIssue } from "@/bindings/FixIssue";
import type { FixIssueKind } from "@/bindings/FixIssueKind";
import type { FixSource } from "@/bindings/FixSource";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import { Label } from "@/components/ui/label";
import { boundsOf, formatSegmentDistance } from "@/features/segments/segment-math";
import { clock } from "@/features/calendar/period-texts";
import { t, tk } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber } from "@/lib/format";

import { FixesCard, ProblemsCard } from "./fix-cards";
import {
  cumulativeMetres,
  editedDistance,
  editPath,
  insertVertex,
  joinRouted,
  nearestSample,
  pathLength,
  positionOf,
  positionsBetween,
  stretchAround,
  stretchText,
  toEdit,
} from "./fix-math";
import { EndMarks, MapFrame, Mark, TrackLine } from "./map-frame";
import { GRAB_ICON, HANDLE_ICON } from "./map-icons";
import { SectionCard } from "./section-card";
import { useGuardAsking, useUnsavedChanges } from "./use-unsaved-guard";

/** How far (screen pixels) from the track a click may be when picking a stretch. */
const SNAP_PIXELS = 24;
/** How close (screen pixels) the pointer must come to the track to grab it. */
const GRAB_PIXELS = 14;
/** Dragging the track redraws this far (m) either side of the grabbed point. */
const DRAG_REACH = 250;
const SNAP_STORAGE_KEY = "runningmate-fix-snap";
/** Shown for an activity without any GPS until the first point is drawn. */
const FALLBACK_CENTER: LatLngTuple = [50, 10];

const ISSUE_LABELS: Record<FixIssueKind, string> = {
  spike: tk("GPS spike"),
  gap: tk("GPS dropout"),
  noGps: tk("No GPS"),
};

type Draft = {
  start: number;
  end: number | null;
  vertices: LatLngTuple[];
  /** Earlier vertices, for undo. */
  history: LatLngTuple[][];
};

/**
 * Map clicks: while picking, the first click near the track sets the start of the stretch and
 * the second its end; while drawing, every click adds a point to the route.
 */
function ClickHandler({
  source,
  draft,
  picking,
  onPick,
  onDraw,
}: {
  source: FixSource;
  draft: Draft | null;
  picking: boolean;
  onPick: (index: number) => void;
  onDraw: (position: LatLngTuple) => void;
}) {
  const map = useMapEvents({
    click: ({ latlng, containerPoint }) => {
      if (picking) {
        const i = nearestSample(
          source.samples,
          (p) => map.latLngToContainerPoint(p).distanceTo(containerPoint),
          SNAP_PIXELS,
        );
        if (i === null) toast.info(t("Click closer to the track."));
        else onPick(i);
      } else if (draft?.end != null) {
        onDraw([latlng.lat, latlng.lng]);
      }
    },
  });
  return null;
}

/**
 * A handle that follows the pointer along the track; dragging it moves the track there.
 * `onDrag` gets the grabbed sample and where it was dropped.
 */
function TrackHandle({
  source,
  onDrag,
}: {
  source: FixSource;
  onDrag: (index: number, position: LatLngTuple) => void;
}) {
  const [hover, setHover] = useState<number | null>(null);
  const dragging = useRef(false);
  const map = useMapEvents({
    mousemove: ({ containerPoint }) => {
      if (dragging.current) return;
      setHover(
        nearestSample(
          source.samples,
          (p) => map.latLngToContainerPoint(p).distanceTo(containerPoint),
          GRAB_PIXELS,
        ),
      );
    },
    mouseout: () => !dragging.current && setHover(null),
  });
  const position = hover === null ? null : positionOf(source.samples[hover]);
  if (hover === null || !position) return null;
  return (
    <Marker
      position={position}
      icon={GRAB_ICON}
      draggable
      eventHandlers={{
        dragstart: () => {
          dragging.current = true;
        },
        dragend: (event) => {
          dragging.current = false;
          const { lat, lng } = event.target.getLatLng();
          setHover(null);
          onDrag(hover, [lat, lng]);
        },
      }}
    />
  );
}

/**
 * The route through `waypoints` along OpenStreetMap paths when `enabled`, else (and while it
 * loads or when it fails) the straight lines between them.
 */
function useSnappedRoute(source: FixSource, waypoints: LatLngTuple[], enabled: boolean) {
  const routed = useQuery({
    queryKey: ["routeAlongPaths", source.view, waypoints],
    queryFn: () =>
      api.routeAlongPaths(
        source.view,
        waypoints.map(([lat, lon]) => [lat, lon]),
      ),
    enabled: enabled && waypoints.length >= 2,
    staleTime: Infinity,
    retry: false,
  });
  const snapped = enabled && routed.data ? joinRouted(waypoints, routed.data) : waypoints;
  return {
    path: snapped,
    loading: enabled && routed.isFetching,
    failed: enabled && routed.isError,
  };
}

/**
 * Redraws stretches of a track by hand: drag the track, or pick a detected problem or any
 * stretch, then click the route on the map (points can be dragged), following OpenStreetMap
 * paths when snapping is on, and add it as a fix. `onSave`
 * gets all fixes; the backend moves the samples onto the drawn routes and recomputes.
 */
export function RouteFixEditor({
  source,
  saving,
  onSave,
  extraActions,
  hideMap = false,
}: {
  source: FixSource;
  saving: boolean;
  /** Saves the fixes; a promise that fails when they couldn't be saved. */
  onSave: (edits: FixEdit[]) => Promise<unknown> | void;
  /** Below Save, such as resetting to the original. */
  extraActions?: React.ReactNode;
  /** Hides the map while a dialog is open above it (WebKit paints tiles above dialogs). */
  hideMap?: boolean;
}) {
  const { samples, issues } = source;
  // Without any GPS there is only one thing to do: draw the whole route.
  const [draft, setDraft] = useState<Draft | null>(() => {
    const whole = issues.find((issue) => issue.kind === "noGps");
    return whole ? { start: whole.start, end: whole.end, vertices: [], history: [] } : null;
  });
  const [picking, setPicking] = useState(false);
  const [edits, setEdits] = useState<FixEdit[]>([]);
  const [snap, setSnap] = useState(() => localStorage.getItem(SNAP_STORAGE_KEY) !== "off");

  const track = useMemo(() => positionsBetween(samples), [samples]);
  const bounds = useMemo(() => (track.length >= 2 ? boundsOf(track) : null), [track]);
  const recorded = useMemo(() => pathLength(track), [track]);
  const cumulative = useMemo(() => cumulativeMetres(samples), [samples]);
  const waypoints =
    draft?.end != null ? editPath(samples, draft.start, draft.end, draft.vertices) : [];
  const snapped = useSnappedRoute(source, waypoints, snap);
  const draftPath = snapped.path;
  const after = editedDistance(samples, edits);

  const startPicking = () => {
    setDraft(null);
    setPicking(true);
  };
  const pick = (index: number) => {
    if (draft === null || draft.end !== null) {
      setDraft({ start: index, end: null, vertices: [], history: [] });
      return;
    }
    if (index === draft.start) return;
    const [start, end] = [draft.start, index].sort((a, b) => a - b);
    setDraft({ start, end, vertices: [], history: [] });
    setPicking(false);
  };
  const selectIssue = (issue: FixIssue) => {
    setPicking(false);
    setDraft({ start: issue.start, end: issue.end, vertices: [], history: [] });
  };
  const setVertices = (update: (vertices: LatLngTuple[]) => LatLngTuple[]) =>
    setDraft((d) =>
      d ? { ...d, vertices: update(d.vertices), history: [...d.history, d.vertices] } : d,
    );
  const addVertex = (point: LatLngTuple) =>
    setDraft((d) =>
      d?.end != null
        ? {
            ...d,
            history: [...d.history, d.vertices],
            vertices: insertVertex(
              positionOf(samples[d.start]),
              d.vertices,
              positionOf(samples[d.end]),
              point,
            ),
          }
        : d,
    );
  const dragTrack = (index: number, position: LatLngTuple) => {
    const [start, end] = stretchAround(samples, cumulative, index, DRAG_REACH);
    setDraft({ start, end, vertices: [position], history: [[]] });
  };
  const toggleSnap = (on: boolean) => {
    localStorage.setItem(SNAP_STORAGE_KEY, on ? "on" : "off");
    setSnap(on);
  };
  const addDraft = () => {
    if (draft?.end == null || draftPath.length < 2 || snapped.loading) return;
    setEdits([...edits, toEdit(samples, draft.start, draft.end, draftPath)]);
    setDraft(null);
  };
  const cancel = () => {
    setDraft(null);
    setPicking(false);
  };
  // A route drawn but not added yet counts as a change too, and is saved along with the rest.
  const ready = draft?.end != null && draft.vertices.length > 0 && draftPath.length >= 2;
  const save = (withDraft: boolean) =>
    Promise.resolve(
      onSave(
        withDraft && ready
          ? [...edits, toEdit(samples, draft.start, draft.end!, draftPath)]
          : edits,
      ),
    );
  useUnsavedChanges(edits.length > 0 || ready, () => save(true));
  const asking = useGuardAsking();

  const hasTrack = track.length >= 2;
  const isDrawing = draft?.end != null;

  /** Where on the track, unless it has no positions there, and when. */
  const detailOf = (start: number, end: number) => {
    const at = (index: number) => (samples[index].time - samples[0].time) / 1000;
    return [
      ...(positionsBetween(samples, start, end).length > 0
        ? [stretchText(cumulative[start] / 1000, cumulative[end] / 1000, 1)]
        : []),
      t("{{length}} long, after {{time}}", {
        length: clock(at(end) - at(start)),
        time: clock(at(start)),
      }),
    ].join(" · ");
  };
  const indexAt = (time: number) => {
    const index = samples.findIndex((sample) => sample.time >= time);
    return index < 0 ? samples.length - 1 : index;
  };
  const kilometers = (length: number) => `${formatNumber(length / 1000, 2)} km`;
  const hint = picking
    ? draft
      ? t("Click where the stretch ends.")
      : t("Click where the stretch starts.")
    : isDrawing
      ? t("Click the route on the map; drag points to move them.")
      : hasTrack
        ? t("Drag the track to move it, or pick a stretch to redraw.")
        : t("Choose the problem above to draw the route.");
  /** Ends of the stretch that have a position. */
  const ends = (draft ? [draft.start, draft.end] : []).flatMap((index) => {
    const position = index === null ? null : positionOf(samples[index]);
    return position ? [position] : [];
  });

  return (
    <div className="grid grid-cols-[minmax(0,1fr)_358px] items-start gap-x-6">
      <MapFrame
        view={
          bounds
            ? { bounds }
            : source.center
              ? { center: source.center, zoom: 14 }
              : { center: FALLBACK_CENTER, zoom: 5 }
        }
        className="sticky top-0 h-[min(622px,calc(85vh-9rem))]"
        isMarking={picking || isDrawing}
        isHidden={hideMap || asking}
      >
        {hasTrack && (
          <>
            <TrackLine positions={track} />
            <EndMarks positions={track} />
          </>
        )}
        {issues.map((issue, i) => (
          <Polyline
            key={i}
            positions={positionsBetween(samples, issue.start, issue.end)}
            pathOptions={{ color: "var(--problem)", weight: 5 }}
            eventHandlers={{ click: () => !picking && selectIssue(issue) }}
          />
        ))}
        {edits.map((edit, i) => (
          <Polyline
            key={i}
            positions={edit.path}
            pathOptions={{ color: "var(--selection)", weight: 5 }}
          />
        ))}
        {isDrawing && (
          <Polyline
            positions={positionsBetween(samples, draft.start, draft.end!)}
            pathOptions={{ color: "var(--selection)", weight: 3, dashArray: "4 6" }}
          />
        )}
        {draftPath.length >= 2 && (
          <Polyline positions={draftPath} pathOptions={{ color: "var(--selection)", weight: 5 }} />
        )}
        {ends.map((position, i) => (
          <Mark key={i} position={position} size={18} isOnTop className="map-handle" />
        ))}
        {draft?.vertices.map((vertex, i) => (
          <Marker
            key={i}
            position={vertex}
            icon={HANDLE_ICON}
            draggable
            eventHandlers={{
              dragend: (event) => {
                const { lat, lng } = event.target.getLatLng();
                setVertices((vertices) => vertices.map((v, j) => (j === i ? [lat, lng] : v)));
              },
            }}
          />
        ))}
        <ClickHandler
          source={source}
          draft={draft}
          picking={picking}
          onPick={pick}
          onDraw={addVertex}
        />
        {!picking && !draft && <TrackHandle source={source} onDrag={dragTrack} />}
      </MapFrame>

      <div className="grid gap-3.5">
        <ProblemsCard
          none={t("No GPS problems found.")}
          problems={issues.map((issue) => ({
            label: t(ISSUE_LABELS[issue.kind]),
            detail: detailOf(issue.start, issue.end),
            isSelected: draft?.start === issue.start && draft.end === issue.end,
            onSelect: () => selectIssue(issue),
          }))}
        />
        <SectionCard title={t("Redraw")}>
          <p className="text-[13px] leading-[19px] text-muted-foreground">{hint}</p>
          <div className="flex items-start gap-2.5">
            <Checkbox
              id="fix-snap"
              className="mt-0.5"
              checked={snap}
              onCheckedChange={(checked) => toggleSnap(checked === true)}
            />
            <div className="grid gap-0.5">
              <Label htmlFor="fix-snap">{t("Follow paths")}</Label>
              <p className="text-[13px] leading-[18px] text-muted-foreground">
                {t(
                  "Routes along OpenStreetMap paths; sends the points you place to routing.openstreetmap.de.",
                )}
              </p>
            </div>
          </div>
          {snapped.loading && (
            <p className="text-[13px] text-muted-foreground">{t("Following paths…")}</p>
          )}
          {snapped.failed && (
            <p className="text-[13px] text-destructive">
              {t("Could not follow paths here; straight lines are used.")}
            </p>
          )}
          {isDrawing && (
            <>
              <DrawnLength
                drawn={pathLength(draftPath)}
                recorded={pathLength(positionsBetween(samples, draft.start, draft.end!))}
                detail={detailOf(draft.start, draft.end!)}
              />
              <div className="flex flex-wrap gap-2">
                <Button
                  size="xl"
                  variant="outline"
                  className="flex-1"
                  onClick={() =>
                    setDraft((d) =>
                      d && d.history.length > 0
                        ? { ...d, vertices: d.history.at(-1)!, history: d.history.slice(0, -1) }
                        : d,
                    )
                  }
                  disabled={draft.history.length === 0}
                >
                  {t("Undo point")}
                </Button>
                <Button
                  size="xl"
                  className="flex-1"
                  onClick={addDraft}
                  disabled={draftPath.length < 2 || snapped.loading}
                >
                  {t("Use route")}
                </Button>
              </div>
            </>
          )}
          {hasTrack && !picking && (
            <Button size="xl" variant="outline" onClick={startPicking}>
              {isDrawing ? t("Pick another stretch") : t("Pick a stretch on the map")}
            </Button>
          )}
          {(picking || draft) && (
            <Button size="xl" variant="ghost" onClick={cancel}>
              {t("Cancel")}
            </Button>
          )}
        </SectionCard>
        <FixesCard
          fixes={edits.map((edit) => ({
            label: t("Route redrawn"),
            detail: detailOf(indexAt(edit.from), indexAt(edit.to)),
          }))}
          onRemove={(index) => setEdits(edits.filter((_, i) => i !== index))}
          recorded={kilometers(recorded)}
          after={kilometers(after)}
          isSaving={saving}
          onSave={() => void save(false).catch(() => {})}
        >
          {extraActions}
        </FixesCard>
      </div>
    </div>
  );
}

/** "300 m instead of 520 m", or only what is drawn where nothing was recorded. */
function DrawnLength({
  drawn,
  recorded,
  detail,
}: {
  drawn: number;
  recorded: number;
  detail: string;
}) {
  return (
    <p className="text-sm tabular-nums">
      <span className="font-semibold">{formatSegmentDistance(drawn)}</span>{" "}
      {recorded > 0 && t("instead of {{length}}", { length: formatSegmentDistance(recorded) })}
      <span className="block text-[13px] leading-[19px] text-muted-foreground">{detail}</span>
    </p>
  );
}
