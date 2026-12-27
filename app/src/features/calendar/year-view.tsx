import type { ReactNode } from "react";
import { useState } from "react";

import type { ActivityFilter } from "@/bindings/ActivityFilter";
import type { ViewMode } from "@/bindings/ViewMode";
import { PageBody, WideColumns } from "@/components/page";
import { StatCard } from "@/components/stat-card";
import { Card } from "@/components/ui/card";
import { ActivityHeatmap } from "@/features/activities/activity-heatmap";
import { heatmapDays } from "@/features/activities/heatmap";
import { sportName } from "@/features/activities/view-mode";
import { chartStarts, localDay, parseLocalDay } from "@/features/dashboard/dashboard";
import { FitnessAndForm } from "@/features/dashboard/fitness-and-form";
import { SideStats } from "@/features/dashboard/side-stats";
import { useToday } from "@/features/dashboard/use-today";
import { VolumeChart } from "@/features/dashboard/volume-chart";
import { ActivityPage } from "@/features/detail/activity-page";
import { clickActivity } from "@/features/detail/open-activity";
import { t } from "@/i18n";
import { formatNumber } from "@/lib/format";

import { daysOf, goneTo, hasLater, isIn, periodOf, totalsOf, turned, type Shown } from "./period";
import { PeriodHead } from "./period-head";
import { periodTitle, totalDistance, totalTime } from "./period-texts";
import { useActivitiesOf } from "./use-activities";

/** A year: its sums, each day of it by the training time, and the volume by months or weeks. */
export function YearView({
  toolbar,
  shown,
  onShownChange,
  view,
  filter,
  dataDir,
  onHealth,
}: {
  toolbar: ReactNode;
  shown: Shown;
  onShownChange: (shown: Shown) => void;
  view: ViewMode;
  filter: ActivityFilter;
  dataDir?: string;
  onHealth: () => void;
}) {
  const [detailId, setDetailId] = useState<number | null>(null);
  const open = (id: number) => clickActivity(id, setDetailId);
  const now = useToday();
  const today = localDay(now);
  const day = shown.day ?? today;
  const year = periodOf("year", day);
  const isCurrent = isIn(year, today);
  const lastDay = isCurrent ? today : year.last;
  const end = parseLocalDay(lastDay)!;
  const heatmap = heatmapDays(year, today);
  // The calendar and the chart of the current year reach back into the one before.
  const first = [year.first, heatmap.first, localDay(chartStarts("month", end)[0])].sort()[0];
  const rows = useActivitiesOf({ first, last: year.last }, view, filter);
  const ofYear = rows?.filter(({ date }) => isIn(year, localDay(new Date(date! * 1000))));
  const totals = ofYear && totalsOf(ofYear);
  const title = periodTitle(year, today);

  return (
    <>
      <PageBody>
        {toolbar}
        <div className="mx-auto w-full max-w-[358px]">
          <PeriodHead
            kind="year"
            title={title}
            day={day}
            today={today}
            hasNext={hasLater(year, today)}
            onTurn={(direction) => onShownChange(turned(shown, direction, today))}
            onDay={(next) => onShownChange(goneTo(shown, next, today))}
            onToday={() => onShownChange(goneTo(shown, today, today))}
          />
        </div>
        <div className="grid grid-cols-4 gap-3.5">
          <StatCard label={t("Activities")} value={formatNumber(ofYear?.length)} hint={title} />
          <StatCard
            label={t("Distance")}
            value={totals ? `${totalDistance(totals.metres)} km` : "–"}
            hint={view === "All" ? t("all sports") : sportName(view)}
          />
          <StatCard
            label={t("Time")}
            value={totals ? `${totalTime(totals.seconds)} ${t("h")}` : "–"}
            hint={t("in motion")}
          />
          <StatCard
            label={t("Active days")}
            value={formatNumber(totals?.activeDays)}
            hint={t("of {{days}}", { days: daysOf({ first: year.first, last: lastDay }).length })}
          />
        </div>
        <Card className="gap-3 rounded-[18px] px-4 pt-3.5 pb-3.5">
          <div className="flex items-baseline justify-between gap-3">
            <h2 className="text-[17px] leading-6 font-semibold">
              {isCurrent ? t("The last 52 weeks") : t("{{year}} day by day", { year: title })}
            </h2>
            <span className="text-[13px] text-muted-foreground">
              {t("the stronger, the longer you trained")}
            </span>
          </div>
          <ActivityHeatmap rows={rows ?? []} days={heatmap} today={today} />
        </Card>
        <WideColumns
          wide={<VolumeChart rows={rows ?? []} view={view} end={end} />}
          side={
            <>
              <FitnessAndForm moment={isCurrent ? now : end} onHealth={onHealth} />
              <SideStats sport={view} onOpen={open} />
            </>
          }
        />
      </PageBody>
      <ActivityPage activityId={detailId} onClose={() => setDetailId(null)} dataDir={dataDir} />
    </>
  );
}
