import { useMutation, useQueryClient } from "@tanstack/react-query";
import { divIcon, type LatLngTuple } from "leaflet";
import { useMemo, useState } from "react";
import { Marker, Polyline, useMapEvents } from "react-leaflet";
import { toast } from "sonner";

import type { ActivitySegmentEffort } from "@/bindings/ActivitySegmentEffort";
import type { TrackPoint } from "@/bindings/TrackPoint";
import type { ViewMode } from "@/bindings/ViewMode";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { clock } from "@/features/calendar/period-texts";
import { useOpenCompare } from "@/features/compare/compare-context";
import { pickPasses, segmentSelection } from "@/features/compare/compare-math";
import { SegmentDetailDialog } from "@/features/segments/segment-detail-dialog";
import {
  boundsOf,
  formatEffortSpeed,
  formatGrade,
  formatSegmentDistance,
  MIN_SEGMENT_KM,
} from "@/features/segments/segment-math";
import { RankTrophy } from "@/features/segments/trophy";
import { useSegmentEfforts } from "@/features/segments/use-segment-efforts";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import { EndMarks, KilometreMarks, MapFrame, Mark, TrackLine } from "./map-frame";
import { NewSegmentCard, type Selection } from "./new-segment-card";
import { directionArrows, endOfStretch, positionsBetween, snapToPass } from "./track-markers";
import { useSeries } from "./use-series";

const NONE: Selection = { start: null, end: null };

/** How far (screen pixels) from the track a click may be. */
const SNAP_PIXELS = 24;

/** Chevron pointing north, turned to the direction of travel. */
function arrowIcon(degrees: number) {
  return divIcon({
    className: "map-still direction-arrow",
    html: `<svg viewBox="0 0 10 10" width="10" height="10" style="transform: rotate(${degrees}deg)"><path d="M2 7 L5 3 L8 7" fill="none" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
    iconSize: [10, 10],
  });
}

/** Arrows the way the activity was recorded, so up and down can be told. */
function Direction({ points }: { points: TrackPoint[] }) {
  const arrows = useMemo(
    () =>
      directionArrows(points).map(({ position, bearing }) => ({
        position,
        icon: arrowIcon(bearing),
      })),
    [points],
  );
  return arrows.map(({ position, icon }, i) => (
    <Marker key={i} position={position} icon={icon} interactive={false} keyboard={false} />
  ));
}

/**
 * Map clicks while marking: the first sets the start, the second the end, a third starts over.
 * A click only counts near the track. Where the track passes the spot more than once, the start
 * is its first pass and the end the next pass after the start.
 */
function MarkOnClick({
  points,
  selection: { start, end },
  onChange,
}: {
  points: TrackPoint[];
  selection: Selection;
  onChange: (selection: Selection) => void;
}) {
  const map = useMapEvents({
    click: ({ containerPoint }) => {
      const pixels = points.map((p) =>
        map.latLngToContainerPoint([p.latitude, p.longitude]).distanceTo(containerPoint),
      );
      const isEnd = start !== null && end === null;
      const i = isEnd
        ? endOfStretch(points, pixels, SNAP_PIXELS, start, MIN_SEGMENT_KM)
        : snapToPass(pixels, SNAP_PIXELS);
      if (i === null) {
        toast.info(t("Click closer to the track."));
        return;
      }
      const { distance } = points[i];
      onChange(isEnd ? { start, end: distance } : { start: distance, end: null });
    },
  });
  return null;
}

function positionAt(points: TrackPoint[], km: number): LatLngTuple {
  const p = points.find((q) => q.distance >= km) ?? points[points.length - 1];
  return [p.latitude, p.longitude];
}

/** What is being marked, on the map. */
function Marking({ points, selection }: { points: TrackPoint[]; selection: Selection }) {
  const { start, end } = selection;
  return (
    <>
      {start !== null && end !== null && (
        <Polyline
          positions={positionsBetween(points, start, end)}
          interactive={false}
          pathOptions={{ color: "var(--selection)", weight: 7 }}
        />
      )}
      {start !== null && (
        <Mark position={positionAt(points, start)} size={18} isOnTop className="map-handle" />
      )}
      {end !== null && (
        <Mark
          position={positionAt(points, end)}
          size={18}
          isOnTop
          className="map-handle map-filled"
        />
      )}
    </>
  );
}

/** A pass over a segment, with its number on the map. */
function PassCard({
  effort,
  number,
  view,
  isSelected,
  onSelect,
}: {
  effort: ActivitySegmentEffort;
  number: number;
  view: ViewMode;
  isSelected: boolean;
  onSelect: () => void;
}) {
  const { title, distance, avgGrade, elevationGain, elapsed, rank, tries } = effort;
  return (
    <button
      type="button"
      aria-pressed={isSelected}
      className={cn(
        "flex w-full gap-3 rounded-[18px] border bg-card px-3.5 py-3 text-left text-[13px] leading-5 text-muted-foreground tabular-nums outline-none hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50",
        isSelected && "border-primary",
      )}
      onClick={onSelect}
    >
      <span className="map-mark map-pass size-[26px] shrink-0">{number}</span>
      <span className="min-w-0 flex-1">
        <span
          data-private
          className="block truncate text-base leading-[22px] font-semibold text-foreground"
        >
          {title}
        </span>
        {formatSegmentDistance(distance)} · {avgGrade > 0 && "+"}
        {formatGrade(avgGrade)} · {formatNumber(elevationGain)} m
        <span className="flex items-center gap-1.5">
          <RankTrophy rank={rank} />
          {t("{{rank}} of {{tries}}", { rank, tries })}
        </span>
      </span>
      <span className="shrink-0 text-right">
        <span className="block text-base leading-[22px] font-semibold text-foreground">
          {clock(elapsed)}
        </span>
        {formatEffortSpeed(view, distance, elapsed)}
      </span>
    </button>
  );
}

/** Opens the segment of the selected pass, or compares its fastest passes with this one. */
function PassActions({
  activityId,
  effort,
  onOpen,
}: {
  activityId: number;
  effort: ActivitySegmentEffort;
  onOpen: () => void;
}) {
  const queryClient = useQueryClient();
  // A window of its own has no Compare page.
  const openCompare = useOpenCompare();
  const compare = useMutation({
    mutationFn: () =>
      queryClient.fetchQuery({
        queryKey: ["routeSegment", effort.segmentId],
        queryFn: () => api.getSegment(effort.segmentId),
      }),
    onSuccess: ({ segment, leaderboard }) =>
      openCompare?.(segmentSelection(segment, pickPasses(leaderboard, "fastest", activityId))),
    onError: (error) =>
      toast.error(t("Could not load the segment: {{error}}", { error: String(error) })),
  });
  return (
    <div className="flex gap-2">
      <Button variant="outline" size="xl" className="flex-1" onClick={onOpen}>
        {t("Open")}
      </Button>
      {openCompare && (
        <Button
          variant="outline"
          size="xl"
          className="flex-1"
          title={t("Compare the fastest passes on the Compare page")}
          // With one pass there is nothing to compare it with.
          disabled={effort.tries < 2 || compare.isPending}
          onClick={() => compare.mutate()}
        >
          {t("Compare")}
        </Button>
      )}
    </div>
  );
}

/** The segments an activity passes, with its place on each, and marking new ones on the map. */
export function RouteSegmentsTab({ activityId, view }: { activityId: number; view: ViewMode }) {
  const { data: points, isPending } = useSeries(activityId);
  const { data: efforts = [], isPending: isLoadingEfforts } = useSegmentEfforts(activityId);
  /** `null` while nothing is marked. */
  const [selection, setSelection] = useState<Selection | null>(null);
  const [picked, setPicked] = useState<number | null>(null);
  const [openSegment, setOpenSegment] = useState<number | null>(null);

  const track = useMemo(() => {
    if (!points || points.length < 2) return null;
    const line = points.map((p): LatLngTuple => [p.latitude, p.longitude]);
    return { line, bounds: boundsOf(line) };
  }, [points]);

  if (isPending) return <Skeleton className="size-full" />;
  if (!points || !track) {
    return (
      <p className="text-sm text-muted-foreground">
        {t("No archived TCX file for this activity.")}
      </p>
    );
  }
  // The first until one is picked, and again when the picked one is deleted.
  const selected = efforts.find(({ id }) => id === picked) ?? efforts.at(0);
  const isMarking = selection !== null;
  const passes = efforts.map((effort, i) => ({
    id: effort.id,
    number: i + 1,
    line: positionsBetween(points, effort.startKm, effort.endKm),
    isSelected: !isMarking && effort === selected,
  }));

  return (
    <div className="grid grid-cols-[358px_minmax(0,1fr)] items-start gap-x-6">
      <div className="grid gap-3.5">
        {selection ? (
          <NewSegmentCard
            activityId={activityId}
            points={points}
            selection={selection}
            onChange={setSelection}
            onDone={() => setSelection(null)}
          />
        ) : (
          <>
            {efforts.map((effort, i) => (
              <PassCard
                key={effort.id}
                effort={effort}
                number={i + 1}
                view={view}
                isSelected={effort === selected}
                onSelect={() => setPicked(effort.id)}
              />
            ))}
            {selected ? (
              <PassActions
                activityId={activityId}
                effort={selected}
                onOpen={() => setOpenSegment(selected.segmentId)}
              />
            ) : (
              !isLoadingEfforts && (
                <p className="text-sm text-muted-foreground">
                  {t("This activity passes no segment yet.")}
                </p>
              )
            )}
            <Button size="xl" onClick={() => setSelection(NONE)}>
              {t("Mark new segment")}
            </Button>
            <p className="text-[13px] leading-[19px] text-muted-foreground">
              {t(
                "Then click on the track where it starts and where it ends. RunningMate looks for it in your other activities.",
              )}
            </p>
          </>
        )}
      </div>
      <MapFrame
        view={{ bounds: track.bounds }}
        className="sticky top-0 h-[min(602px,calc(100vh-13rem))]"
        isMarking={isMarking}
        isHidden={openSegment !== null}
      >
        <TrackLine positions={track.line} />
        {passes.map(({ id, line, isSelected }) => (
          <Polyline
            key={id}
            positions={line}
            pathOptions={{ color: "var(--pass)", weight: isSelected ? 9 : 6 }}
            eventHandlers={{ click: () => !isMarking && setPicked(id) }}
          />
        ))}
        <Direction points={points} />
        <EndMarks positions={track.line} />
        <KilometreMarks points={points} view={view} />
        {passes.map(
          ({ id, number, line }) =>
            line.length > 0 && (
              <Mark
                key={id}
                position={line[0]}
                text={String(number)}
                size={26}
                className="map-pass"
              />
            ),
        )}
        {selection && (
          <>
            <Marking points={points} selection={selection} />
            <MarkOnClick points={points} selection={selection} onChange={setSelection} />
          </>
        )}
      </MapFrame>
      <SegmentDetailDialog
        segmentId={openSegment}
        onClose={() => setOpenSegment(null)}
        highlight={activityId}
      />
    </div>
  );
}
