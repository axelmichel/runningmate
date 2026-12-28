import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { ChartNoAxesCombined, Pencil, Trash2 } from "lucide-react";
import type { LatLngTuple } from "leaflet";
import { useMemo, useState } from "react";
import { toast } from "sonner";

import type { RankedEffort } from "@/bindings/RankedEffort";
import type { RouteSegment } from "@/bindings/RouteSegment";
import type { SegmentDetail } from "@/bindings/SegmentDetail";
import { RenameDialog } from "@/components/rename-dialog";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Skeleton } from "@/components/ui/skeleton";
import { sportName } from "@/features/activities/view-mode";
import { clock, dayTitle } from "@/features/calendar/period-texts";
import { useOpenCompare } from "@/features/compare/compare-context";
import { pickPasses, segmentSelection } from "@/features/compare/compare-math";
import { localDay } from "@/features/dashboard/dashboard";
import { EndMarks, MapFrame, TrackLine } from "@/features/detail/map-frame";
import { SectionCard } from "@/features/detail/section-card";
import { useColumns } from "@/hooks/use-frame";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatDate, formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import { DeleteSegmentDialog } from "./delete-segment-dialog";
import { Pager } from "./passes";
import {
  boundsOf,
  firstMonth,
  formatEffortSpeed,
  formatGrade,
  formatSegmentDistance,
  invalidateSegments,
} from "./segment-math";
import { SegmentProfile } from "./segment-profile";
import { SegmentProgressChart } from "./segment-progress-chart";
import { RankTrophy } from "./trophy";
import { usePasses } from "./use-passes";

function SegmentMap({ segment, isHidden }: { segment: RouteSegment; isHidden: boolean }) {
  const line = useMemo(
    () => segment.points.map((p): LatLngTuple => [p.latitude, p.longitude]),
    [segment.points],
  );
  if (line.length < 2) return null;
  return (
    <MapFrame view={{ bounds: boundsOf(line) }} isHidden={isHidden} className="h-80">
      <TrackLine positions={line} />
      <EndMarks positions={line} />
    </MapFrame>
  );
}

function Tile({ label, value }: { label: string; value: string }) {
  const [number, unit] = value.split(" ");
  return (
    <Card className="gap-0 rounded-[16px] px-3 py-[11px]">
      <div className="text-[13px] leading-[18px] text-muted-foreground">{label}</div>
      <div className="text-lg leading-[23px] font-semibold whitespace-nowrap tabular-nums">
        {number} <span className="text-[13px] font-medium">{unit}</span>
      </div>
    </Card>
  );
}

/** Every pass, fastest first, a page at a time; each opens its activity. */
function Ranking({
  detail: { segment, leaderboard },
  today,
  onOpen,
}: {
  detail: SegmentDetail;
  today: string;
  onOpen: (activityId: number) => void;
}) {
  const { shown, pager } = usePasses(leaderboard);
  const best = segment.bestThisYear;
  const row = (effort: RankedEffort) => {
    const isLatest = effort.id === segment.latest?.id;
    const day = dayTitle(localDay(new Date(effort.date * 1000)), today);
    return (
      <button
        key={effort.id}
        type="button"
        title={t("Open details")}
        className="grid min-h-[52px] w-full grid-cols-[24px_minmax(0,1fr)_62px_76px] items-center gap-2 py-1.5 text-left text-[15px] outline-none hover:bg-muted/50 focus-visible:ring-3 focus-visible:ring-ring/50"
        onClick={() => onOpen(effort.activityId)}
      >
        <span className="text-center text-muted-foreground tabular-nums">
          {effort.rank <= 3 ? <RankTrophy rank={effort.rank} className="size-5" /> : effort.rank}
        </span>
        <span className="min-w-0">
          <span
            className={cn("block truncate text-sm leading-[19px]", isLatest && "font-semibold")}
          >
            {isLatest ? `${day} · ${t("latest")}` : day}
          </span>
          <span className="flex text-xs text-muted-foreground">
            <span data-private className="truncate">
              {effort.activityTitle || t("Activity")}
            </span>
            {effort.avgHeartRate !== null && (
              <span className="shrink-0 whitespace-pre">
                {` · ${formatNumber(effort.avgHeartRate)} ${t("bpm")}`}
              </span>
            )}
          </span>
        </span>
        <span className="text-right font-semibold tabular-nums">{clock(effort.elapsed)}</span>
        <span className="text-right text-[13px] whitespace-nowrap text-muted-foreground tabular-nums">
          {formatEffortSpeed(segment.view, segment.distance, effort.elapsed)}
        </span>
      </button>
    );
  };
  const ofYear = best ? `${t("Best this year")} ${clock(best.elapsed)}` : t("No try this year");
  return (
    <SectionCard title={t("Ranking")} aside={leaderboard.length > 0 && ofYear} className="pb-1">
      {leaderboard.length === 0 ? (
        <p className="pb-3 text-sm text-muted-foreground">
          {t("No passes over this segment yet.")}
        </p>
      ) : (
        <div className="-mt-2 divide-y">{shown.map(row)}</div>
      )}
      <Pager {...pager} />
    </SectionCard>
  );
}

/** What a segment is of: its sport and how often it was tried, "Running · 7 tries since October". */
function standOf({ segment, leaderboard }: SegmentDetail): string {
  const { tries, activities, view } = segment;
  return [
    sportName(view),
    ...(leaderboard.length === 0
      ? []
      : [t("{{count}} try since {{month}}", { count: tries, month: firstMonth(leaderboard) })]),
    // An activity may pass it several times.
    ...(activities === tries ? [] : [t("{{count}} activities", { count: activities })]),
  ].join(" · ");
}

function Content({
  detail,
  isHidden,
  onOpenActivity,
}: {
  detail: SegmentDetail;
  isHidden: boolean;
  onOpenActivity: (activityId: number) => void;
}) {
  const queryClient = useQueryClient();
  const openCompare = useOpenCompare();
  const three = useColumns() === 3;
  const [today] = useState(() => localDay(new Date()));
  const [isRenaming, setRenaming] = useState(false);
  const [isDeleting, setDeleting] = useState(false);
  const { segment, leaderboard } = detail;
  const rename = useMutation({
    mutationFn: (title: string) => api.renameSegment(segment.id, title),
    onSuccess: () => {
      setRenaming(false);
      invalidateSegments(queryClient);
    },
    onError: (error) =>
      toast.error(t("Could not rename the segment: {{error}}", { error: String(error) })),
  });
  const button = "h-11 rounded-[13px] px-4 text-[15px] font-semibold";
  const heights = `${formatNumber(segment.minElevation)}–${formatNumber(segment.maxElevation)} m`;

  return (
    <div className="grid min-w-0 grid-cols-[minmax(0,1fr)] content-start gap-3.5">
      <div className="flex flex-wrap items-center gap-2.5">
        <div className="min-w-0 flex-1 basis-60">
          <h2 data-private className="truncate text-2xl leading-[30px] font-semibold">
            {segment.title}
          </h2>
          <p
            className="truncate text-[13px] leading-[18px] text-muted-foreground"
            title={t("created {{date}}", { date: formatDate(segment.created) })}
          >
            {standOf(detail)}
          </p>
        </div>
        <div className="flex gap-2.5">
          <Button variant="outline" className={button} onClick={() => setRenaming(true)}>
            <Pencil />
            {t("Rename")}
          </Button>
          {openCompare && leaderboard.length > 1 && (
            <Button
              variant="outline"
              className={button}
              title={t("Compare the fastest passes on the Compare page")}
              onClick={() =>
                openCompare(segmentSelection(segment, pickPasses(leaderboard, "fastest")))
              }
            >
              <ChartNoAxesCombined />
              {t("Compare")}
            </Button>
          )}
          <Button
            variant="outline"
            className="size-11 rounded-[13px] text-(--new-label)"
            aria-label={t("Delete segment")}
            title={t("Delete segment")}
            onClick={() => setDeleting(true)}
          >
            <Trash2 className="size-5" />
          </Button>
        </div>
      </div>
      <SegmentMap segment={segment} isHidden={isHidden || isRenaming || isDeleting} />
      <div
        className={cn(
          "grid items-start gap-x-6 gap-y-3.5",
          three ? "grid-cols-[minmax(0,1fr)_358px]" : "grid-cols-[minmax(0,1fr)]",
        )}
      >
        <div className="grid min-w-0 gap-3.5">
          <div className="grid grid-cols-3 gap-2">
            <Tile label={t("Length")} value={formatSegmentDistance(segment.distance)} />
            <Tile label={t("Grade")} value={formatGrade(segment.avgGrade)} />
            <Tile label={t("Climb")} value={`${formatNumber(segment.elevationGain)} m`} />
          </div>
          <Ranking detail={detail} today={today} onOpen={onOpenActivity} />
        </div>
        <div className="grid min-w-0 gap-3.5">
          <SectionCard
            title={t("Elevation profile")}
            aside={t("{{heights}}, steepest {{grade}}", {
              heights,
              grade: formatGrade(segment.maxGrade),
            })}
          >
            <SegmentProfile points={segment.points} className="h-32" />
          </SectionCard>
          {leaderboard.length > 1 && (
            <SectionCard
              title={t("Progress")}
              aside={`${t("Best")} ${clock(Math.min(...leaderboard.map(({ elapsed }) => elapsed)))}`}
            >
              <SegmentProgressChart
                efforts={leaderboard}
                view={segment.view}
                distance={segment.distance}
                isSmall
                onOpen={onOpenActivity}
              />
            </SectionCard>
          )}
        </div>
      </div>
      {isRenaming && (
        <RenameDialog
          title={t("Rename segment")}
          name={segment.title}
          isPending={rename.isPending}
          onClose={() => setRenaming(false)}
          onSave={(title) => rename.mutate(title)}
        />
      )}
      <DeleteSegmentDialog segmentId={segment.id} open={isDeleting} onOpenChange={setDeleting} />
    </div>
  );
}

/** A segment beside the list: its map, figures, every pass, profile and progress. */
export function SegmentView({
  segmentId,
  isHidden,
  onOpenActivity,
}: {
  segmentId: number;
  /** While an activity lies over the page, whose maps WebKit would paint above it. */
  isHidden: boolean;
  onOpenActivity: (activityId: number) => void;
}) {
  const { data: detail, error } = useQuery({
    queryKey: ["routeSegment", segmentId],
    queryFn: () => api.getSegment(segmentId),
  });
  if (error) return <p className="text-sm break-words text-destructive">{String(error)}</p>;
  if (!detail) return <Skeleton className="h-96 w-full" />;
  return <Content detail={detail} isHidden={isHidden} onOpenActivity={onOpenActivity} />;
}
