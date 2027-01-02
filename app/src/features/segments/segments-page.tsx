import { Route, Search } from "lucide-react";
import { useState } from "react";

import type { RouteSegment } from "@/bindings/RouteSegment";
import { PageBody } from "@/components/page";
import { HeadActions } from "@/components/page-head";
import { Input } from "@/components/ui/input";
import { Skeleton } from "@/components/ui/skeleton";
import { SportChoices } from "@/features/activities/sport-choices";
import { SPORT_COLORS, sportName, type ViewMode } from "@/features/activities/view-mode";
import { clock } from "@/features/calendar/period-texts";
import { ActivityPage } from "@/features/detail/activity-page";
import { clickActivity } from "@/features/detail/open-activity";
import { useColumns } from "@/hooks/use-frame";
import { t } from "@/i18n";
import { cn } from "@/lib/utils";

import { bySport, formatSegmentDistance, shapeOf, shownSegment, signedGrade } from "./segment-math";
import { SegmentView } from "./segment-view";
import { RankTrophy } from "./trophy";
import { useSegments } from "./use-segments";

/** The shape of a segment, with a ring at its start. */
function Shape({ segment: { points, view } }: { segment: RouteSegment }) {
  const line = shapeOf(points, 64, 11);
  const color = view === "Running" ? "var(--primary)" : SPORT_COLORS[view];
  return (
    <svg aria-hidden viewBox="0 0 64 64" className="size-16 shrink-0 rounded-[14px] bg-muted">
      {line.length > 1 && (
        <>
          <polyline
            points={line.map((point) => point.join()).join(" ")}
            fill="none"
            stroke={color}
            strokeWidth={3.5}
            strokeLinejoin="round"
            strokeLinecap="round"
          />
          <circle
            cx={line[0][0]}
            cy={line[0][1]}
            r={4}
            fill="var(--card)"
            stroke={color}
            strokeWidth={2.5}
          />
        </>
      )}
    </svg>
  );
}

function SegmentButton({
  segment,
  isShown,
  onClick,
}: {
  segment: RouteSegment;
  isShown: boolean;
  onClick: () => void;
}) {
  const { best, latest } = segment;
  return (
    <button
      type="button"
      aria-pressed={isShown}
      className={cn(
        "flex gap-3 rounded-[18px] border bg-card py-3 pr-3.5 pl-3 text-left outline-none hover:bg-muted/50 focus-visible:ring-3 focus-visible:ring-ring/50",
        isShown && "border-primary",
      )}
      onClick={onClick}
    >
      <Shape segment={segment} />
      <span className="grid min-w-0 flex-1 content-start gap-2">
        <span className="grid">
          <span data-private className="truncate text-base leading-[21px] font-semibold">
            {segment.title}
          </span>
          <span className="truncate text-[13px] leading-[18px] text-muted-foreground">
            {[
              formatSegmentDistance(segment.distance),
              signedGrade(segment.avgGrade),
              t("{{count}} try", { count: segment.tries }),
            ].join(" · ")}
          </span>
        </span>
        <span className="flex gap-2.5 text-[13px] leading-[18px] text-muted-foreground">
          {best.length === 0 || !latest ? (
            t("No passes over this segment yet.")
          ) : (
            <>
              <span className="flex-1 whitespace-nowrap">
                {t("Best")}{" "}
                <span className="font-semibold text-foreground tabular-nums">
                  {clock(best[0].elapsed)}
                </span>
              </span>
              <span className="flex flex-[1.5] items-center gap-[5px] whitespace-nowrap">
                {t("latest")}{" "}
                <span className="font-semibold text-foreground tabular-nums">
                  {clock(latest.elapsed)}
                </span>
                <RankTrophy rank={latest.rank} />
              </span>
            </>
          )}
        </span>
      </span>
    </button>
  );
}

/** All route segments by sport, searchable by title, with the one picked beside them. */
export function SegmentsPage({ dataDir }: { dataDir?: string }) {
  const [view, setView] = useState<ViewMode>("All");
  const [search, setSearch] = useState("");
  const [picked, setPicked] = useState<number | null>(null);
  const [activityId, setActivityId] = useState<number | null>(null);
  const columns = useColumns();
  const { data: segments, isPending } = useSegments(view, search.trim());
  const groups = bySport(segments ?? []);
  const shown = shownSegment(groups, picked);
  const isNarrowed = search.trim() !== "" || view !== "All";

  return (
    <>
      <HeadActions>
        <label className="flex h-11 w-[280px] shrink-0 items-center gap-2.5 rounded-[14px] border bg-card px-3.5 focus-within:ring-3 focus-within:ring-ring/50">
          <Search className="size-[18px] shrink-0 text-muted-foreground" />
          <Input
            value={search}
            placeholder={t("Search segments")}
            aria-label={t("Search segments")}
            className="h-auto border-0 bg-transparent p-0 text-[15px] shadow-none focus-visible:ring-0 md:text-[15px] dark:bg-transparent"
            onChange={(event) => setSearch(event.target.value)}
          />
        </label>
      </HeadActions>
      <PageBody>
        <div
          data-columns={columns}
          className="grid grid-cols-[358px_minmax(0,1fr)] items-start gap-x-6"
        >
          <div className="grid gap-3.5">
            <SportChoices value={view} onChange={setView} />
            {groups.map(({ view, segments }) => (
              <section key={view} className="grid gap-2">
                <h2 className="text-[17px] leading-6 font-semibold">{sportName(view)}</h2>
                {segments.map((segment) => (
                  <SegmentButton
                    key={segment.id}
                    segment={segment}
                    isShown={segment.id === shown}
                    onClick={() => setPicked(segment.id)}
                  />
                ))}
              </section>
            ))}
          </div>
          {isPending ? (
            <Skeleton className="h-96 w-full" />
          ) : shown === null ? (
            <div className="flex flex-col items-center gap-2 py-16 text-center text-sm text-muted-foreground">
              <Route className="size-8" />
              {isNarrowed
                ? t("No segment matches the search.")
                : t("No segments yet. Mark one on the map in an activity's Segments page.")}
            </div>
          ) : (
            <SegmentView
              key={shown}
              segmentId={shown}
              isHidden={activityId !== null}
              onOpenActivity={(id) => clickActivity(id, setActivityId)}
            />
          )}
        </div>
      </PageBody>
      <ActivityPage activityId={activityId} onClose={() => setActivityId(null)} dataDir={dataDir} />
    </>
  );
}
