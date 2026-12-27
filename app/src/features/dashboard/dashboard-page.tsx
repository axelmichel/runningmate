import { useQuery } from "@tanstack/react-query";
import { convertFileSrc } from "@tauri-apps/api/core";
import { useCallback, useState } from "react";

import { PageBody, PageColumns } from "@/components/page";
import { StatCard } from "@/components/stat-card";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { ActivityDetailDialog } from "@/features/detail/activity-detail-dialog";
import { GoalChips } from "@/features/goals/goal-chips";
import { TrainingWeek } from "@/features/training/training-week";
import { useTrainingSessions } from "@/features/training/use-training";
import { FORM_SCALE, changeOf, formPercent, segmentOf, shareOf } from "@/features/health/scales";
import { useColumns } from "@/hooks/use-frame";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatHours, formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import { ActivityCalendar } from "./activity-calendar";
import { ActivityFeed } from "./activity-feed";
import { calendarWeeks, dashboardMoment, localDay, periodStart, queryEnd } from "./dashboard";
import { PeriodNav } from "./period-nav";
import { SideStats } from "./side-stats";
import { useToday } from "./use-today";
import { VolumeChart } from "./volume-chart";

/** Photos in the top row. */
const PHOTOS = 24;

function RecentPhotos({ onOpen }: { onOpen: (id: number) => void }) {
  const { data: photos = [] } = useQuery({
    queryKey: ["recentPhotos", PHOTOS],
    queryFn: () => api.recentPhotos(PHOTOS),
  });
  if (photos.length === 0) return null;
  return (
    <div className="flex gap-2 overflow-x-auto pb-1">
      {photos.map(({ activityId, media }) => (
        <button
          key={media.id}
          type="button"
          title={t("Open details")}
          className="size-32 shrink-0 overflow-hidden rounded-lg bg-muted transition-opacity hover:opacity-85 focus-visible:ring-3 focus-visible:ring-ring/50 focus-visible:outline-none"
          onClick={() => onOpen(activityId)}
        >
          <img
            src={convertFileSrc(media.filePath)}
            alt=""
            loading="lazy"
            className="size-full object-cover"
          />
        </button>
      ))}
    </div>
  );
}

/** Fitness and form at the end of the four weeks up to `moment`. */
function FitnessAndForm({ moment, onHealth }: { moment: Date; onHealth: () => void }) {
  const from = periodStart(moment);
  const to = queryEnd(moment);
  const { data: report } = useQuery({
    queryKey: ["health", from, to],
    queryFn: () => api.healthReport(from, to),
  });

  // As on the Fitness page: fitness against the personal best, form against fitness.
  const latest = report?.fitness.at(-1);
  const first = report?.fitness.at(0);
  const peak = report?.fitnessPeak ?? null;
  const fitnessShare = latest && peak ? shareOf(latest.fitness, peak.fitness) : null;
  const change =
    latest && first && first !== latest ? changeOf(first.fitness, latest.fitness) : null;
  // Rounded first, so a small drop doesn't show as "-0 %".
  const fitnessChange = change === null ? null : Math.round(change) || 0;
  const formShare = latest ? formPercent(latest.form, latest.fitness) : null;

  return (
    <div className="grid grid-cols-2 gap-2">
      <StatCard
        label={t("Fitness")}
        value={fitnessShare === null ? "–" : `${formatNumber(fitnessShare)} %`}
        hint={
          fitnessShare === null
            ? undefined
            : [
                t("of your best"),
                fitnessChange !== null &&
                  t("{{change}} % in 4 weeks", {
                    change: `${fitnessChange > 0 ? "+" : ""}${formatNumber(fitnessChange)}`,
                  }),
              ]
                .filter(Boolean)
                .join(" · ")
        }
        onClick={onHealth}
      />
      <StatCard
        label={t("Form")}
        value={formShare === null ? "–" : `${formatNumber(formShare)} %`}
        hint={formShare === null ? undefined : t(segmentOf(FORM_SCALE, formShare).label)}
        onClick={onHealth}
      />
    </div>
  );
}

/** The training calendar of the four weeks up to `moment`, and what they add up to. */
function FourWeeks({
  moment,
  live,
  onOpen,
  onTraining,
}: {
  moment: Date;
  /** Whether `moment` is now, rather than a day picked further back. */
  live: boolean;
  onOpen: (id: number) => void;
  onTraining: () => void;
}) {
  const from = periodStart(moment);
  const to = queryEnd(moment);
  const { data: summary } = useQuery({
    queryKey: ["activities", "summary", "All", "dashboard", from, to],
    queryFn: () => api.activitySummary("All", { minDate: from, maxDate: to }),
  });
  const weeks = calendarWeeks(moment);
  const calendarFrom = Math.floor(weeks[0][0].getTime() / 1000);
  const { data: sessions } = useTrainingSessions(
    localDay(weeks[0][0]),
    localDay(weeks.at(-1)!.at(-1)!),
  );
  const { data: calendar } = useQuery({
    queryKey: ["activities", "calendar", calendarFrom, to],
    queryFn: () =>
      api.listActivities({
        viewMode: "All",
        offset: 0,
        limit: 500,
        sortField: "date",
        sortDirection: "asc",
        filter: { minDate: calendarFrom, maxDate: to },
      }),
  });

  return (
    <>
      <Card size="sm">
        <CardHeader>
          <CardTitle>{t("Training calendar")}</CardTitle>
        </CardHeader>
        <CardContent>
          <ActivityCalendar
            rows={calendar?.rows ?? []}
            sessions={sessions}
            onOpen={onOpen}
            onSession={onTraining}
            today={moment}
          />
        </CardContent>
      </Card>
      <StatCard
        label={live ? t("Activities in the last 4 weeks") : t("Activities in these 4 weeks")}
        value={formatNumber(summary?.count)}
        hint={
          summary
            ? `${formatNumber(summary.distance, 1)} km · ${formatHours(summary.duration)}`
            : undefined
        }
      />
    </>
  );
}

/**
 * The start page: the last four weeks with goals and training, then photos, volume and the feed,
 * then fitness, form and the statistics.
 */
export function DashboardPage({
  dataDir,
  onHealth,
  onGoals,
  onTraining,
}: {
  dataDir?: string;
  onHealth: () => void;
  onGoals: () => void;
  onTraining: () => void;
}) {
  const [detailId, setDetailId] = useState<number | null>(null);
  const today = useToday();
  // The last day shown, picked with the arrows or the date field; `null` follows today.
  const [day, setDay] = useState<Date | null>(null);
  const moment = dashboardMoment(day, today);
  const at = day ? Math.floor(moment.getTime() / 1000) : undefined;
  const [feedIds, setFeedIds] = useState<number[]>([]);
  const onLoaded = useCallback((ids: number[]) => setFeedIds(ids), []);
  // Previous/next in the detail window walk through the feed as far as it is loaded.
  const index = detailId === null ? -1 : feedIds.indexOf(detailId);
  const neighbour = (delta: -1 | 1) => {
    const id = index < 0 ? undefined : feedIds[index + delta];
    return id === undefined ? undefined : () => setDetailId(id);
  };

  const three = useColumns() === 3;

  return (
    <>
      <PageBody
        // WebKit paints Leaflet's GPU-composited tiles above the dialog's blurred backdrop
        // and even its content, whatever the z-index; the feed maps aren't needed behind it.
        className={cn(detailId !== null && "[&_.leaflet-container]:invisible")}
      >
        <PageColumns
          first={
            <>
              <PeriodNav day={day} today={today} onChange={setDay} />
              <FourWeeks
                moment={moment}
                live={day === null}
                onOpen={setDetailId}
                onTraining={onTraining}
              />
              <GoalChips onGoals={onGoals} at={at} />
              <TrainingWeek moment={moment} onTraining={onTraining} />
            </>
          }
          second={
            <>
              <RecentPhotos onOpen={setDetailId} />
              <VolumeChart today={moment} />
              <ActivityFeed onOpen={setDetailId} onLoaded={onLoaded} until={at} keep={detailId} />
            </>
          }
          third={
            // As a column of its own it stays in view while the feed scrolls, and scrolls itself
            // when taller than the window.
            <div
              className={cn(
                "grid gap-3.5",
                three && "sticky top-0 max-h-[calc(100svh-132px)] overflow-y-auto",
              )}
            >
              <FitnessAndForm moment={moment} onHealth={onHealth} />
              <SideStats onOpen={setDetailId} />
            </div>
          }
        />
      </PageBody>
      <ActivityDetailDialog
        activityId={detailId}
        onClose={() => setDetailId(null)}
        onPrevious={neighbour(-1)}
        onNext={neighbour(1)}
        dataDir={dataDir}
      />
    </>
  );
}
