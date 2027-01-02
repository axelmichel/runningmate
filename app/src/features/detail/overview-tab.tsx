import { useQuery } from "@tanstack/react-query";
import { openUrl } from "@tauri-apps/plugin-opener";
import {
  Bike,
  Check,
  ExternalLink,
  FileText,
  Footprints,
  Maximize2,
  Smartphone,
  Watch,
} from "lucide-react";
import type { LucideIcon } from "lucide-react";
import type { ReactNode } from "react";

import type { ActivityDetail } from "@/bindings/ActivityDetail";
import type { ActivitySegmentEffort } from "@/bindings/ActivitySegmentEffort";
import { PageColumns } from "@/components/page";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import {
  BestPerformances,
  GoalsAndSession,
  Line,
  RouteCard,
  Titled,
  WeatherCard,
} from "@/features/activities/activity-panel";
import { hiddenBoxes, type PanelBox } from "@/features/activities/panel-boxes";
import { clock } from "@/features/calendar/period-texts";
import { localDay } from "@/features/dashboard/dashboard";
import { useToday } from "@/features/dashboard/use-today";
import { formatGrade, formatSegmentDistance } from "@/features/segments/segment-math";
import { RankTrophy } from "@/features/segments/trophy";
import { useSegmentEfforts } from "@/features/segments/use-segment-efforts";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatMinSec, formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import type { Tab } from "./activity-view";
import { AiSummaryCard } from "./ai-summary-card";
import { axisOf, rangeOf, widened } from "./course-math";
import { Curve } from "./curve";
import { MediaGallery } from "./media-gallery";
import { SectionCard } from "./section-card";
import { syncedWith, type SyncedWith } from "./synced-with";
import { useSeries } from "./use-series";

function Tile({
  label,
  value,
  unit,
  size = "small",
  isPrimary,
}: {
  label: string;
  value: string;
  unit?: string;
  size?: "large" | "small";
  isPrimary?: boolean;
}) {
  const isLarge = size === "large";
  return (
    <Card
      className={cn(
        "gap-0 rounded-[18px]",
        isLarge ? "px-3.5 pt-3.5 pb-4" : "px-3.5 py-3.5",
        isPrimary && "border-primary bg-primary text-primary-foreground",
      )}
    >
      <div
        className={cn(
          "truncate text-[13px] leading-[18px]",
          isPrimary ? "opacity-90" : "text-muted-foreground",
        )}
      >
        {label}
      </div>
      <div
        className={cn(
          "font-semibold tracking-[-0.02em] whitespace-nowrap tabular-nums",
          isLarge ? "mt-3 text-[32px] leading-10" : "text-[21px] leading-7",
        )}
      >
        {value}
        {unit && (
          <span className={cn("ml-1 tracking-normal", isLarge ? "text-lg" : "text-[13px]")}>
            {unit}
          </span>
        )}
      </div>
    </Card>
  );
}

function Tiles({ activity }: { activity: ActivityDetail }) {
  const { duration, avgHeartRate } = activity;
  return (
    <div className="grid gap-2">
      <div className="grid grid-cols-2 gap-2">
        <Tile
          isPrimary
          size="large"
          label={t("Distance")}
          value={formatNumber(activity.distance, 2)}
          unit="km"
        />
        <Tile
          size="large"
          label={t("Duration")}
          value={duration === null ? "–" : clock(duration)}
        />
      </div>
      <div className="grid grid-cols-3 gap-2">
        {activity.viewMode === "Cycling" ? (
          <Tile
            label={t("Speed", { context: "metric" })}
            value={formatNumber(activity.avgSpeed, 1)}
            unit="km/h"
          />
        ) : (
          <Tile label={t("Pace")} value={formatMinSec(activity.avgPace)} unit="/km" />
        )}
        <Tile
          label={t("Heart rate", { context: "tile" })}
          value={formatNumber(avgHeartRate || null)}
          unit={avgHeartRate ? t("bpm") : undefined}
        />
        <Tile label={t("Elevation")} value={formatNumber(activity.elevationGain)} unit="m" />
      </div>
    </div>
  );
}

/** Shoes or bike; another is picked where the activity is edited. */
function Equipment({ activity, onEdit }: { activity: ActivityDetail; onEdit: () => void }) {
  const isRide = activity.viewMode === "Cycling";
  const Icon = isRide ? Bike : Footprints;
  return (
    <Card className="flex-row items-center gap-3 rounded-[18px] p-3 pr-4">
      <span className="flex size-11 shrink-0 items-center justify-center rounded-xl bg-muted text-primary">
        <Icon className="size-5" />
      </span>
      <span className="text-[15px] font-semibold">{isRide ? t("Bike") : t("Shoes")}</span>
      <button
        type="button"
        title={t("Edit")}
        className="ml-auto min-w-0 truncate rounded-sm text-[15px] text-primary outline-none hover:underline focus-visible:ring-3 focus-visible:ring-ring/50"
        onClick={onEdit}
      >
        {activity.equipment?.name ?? t("None")}
      </button>
    </Card>
  );
}

function Passes({ efforts }: { efforts: ActivitySegmentEffort[] }) {
  return (
    <SectionCard title={t("Segments", { context: "activity" })} className="gap-1 pb-1.5">
      <ol className="divide-y">
        {efforts.map((effort, i) => (
          <li key={effort.id} className="flex items-center gap-3 py-2.5 text-[13px] leading-[18px]">
            <span className="flex size-6 shrink-0 items-center justify-center rounded-full bg-(--pass) text-xs font-semibold text-[#35193e]">
              {i + 1}
            </span>
            <span className="min-w-0 flex-1 text-muted-foreground">
              <span
                data-private
                className="block truncate text-[15px] leading-5 font-semibold text-foreground"
              >
                {effort.title}
              </span>
              {formatSegmentDistance(effort.distance)} · {effort.avgGrade > 0 && "+"}
              {formatGrade(effort.avgGrade)}
            </span>
            <span className="text-right text-muted-foreground tabular-nums">
              <span className="block text-[15px] leading-5 font-semibold text-foreground">
                {clock(effort.elapsed)}
              </span>
              <span className="flex items-center justify-end gap-1">
                <RankTrophy rank={effort.rank} />
                {t("{{rank}} of {{tries}}", {
                  rank: formatNumber(effort.rank),
                  tries: formatNumber(effort.tries),
                  context: "place",
                })}
              </span>
            </span>
          </li>
        ))}
      </ol>
    </SectionCard>
  );
}

/** The heart rate in small; what it says at each point is in the analysis. */
function HeartRateCard({ activityId }: { activityId: number }) {
  const { data: points } = useSeries(activityId);
  const values = points?.map((p) => p.heartRate) ?? [];
  const range = rangeOf(values);
  if (!points || !range) return null;
  return (
    <SectionCard
      title={t("Heart rate")}
      aside={t("max. {{value}}", { value: `${formatNumber(range.max)} ${t("bpm")}` })}
    >
      <Curve
        axis={axisOf(points)}
        lines={[{ values, color: "var(--chart-3)" }]}
        range={widened(range, 20)}
        height={84}
      />
      <div className="flex justify-between text-xs text-muted-foreground tabular-nums">
        <span>{clock(0)}</span>
        <span>{clock(points[points.length - 1].elapsed)}</span>
      </div>
    </SectionCard>
  );
}

/** What the tiles don't have room for; only what is known. */
function FurtherValues({ activity }: { activity: ActivityDetail }) {
  const isRide = activity.viewMode === "Cycling";
  const pace = (value: string | null) => value && `${formatMinSec(value)} /km`;
  const amount = (value: number | null, unit?: string, digits = 0) =>
    value ? [formatNumber(value, digits), unit].filter(Boolean).join(" ") : null;
  const values: [string, string | null][] = [
    [t("GAP"), isRide ? null : pace(activity.avgGap)],
    [t("Calories"), amount(activity.calories, "kcal")],
    [t("Power"), amount(activity.avgPower, "W")],
    [t("Steps"), isRide ? null : amount(activity.totalSteps)],
    [t("Cadence"), isRide ? null : amount(activity.avgSteps, t("spm"))],
    [t("Pauses"), activity.pause && formatMinSec(activity.pause)],
    isRide
      ? [t("Average pace"), pace(activity.avgPace)]
      : [t("Average speed"), amount(activity.avgSpeed, "km/h", 1)],
    [t("Fastest pace"), pace(activity.fastestPace)],
    [t("Slowest pace"), pace(activity.slowestPace)],
  ];
  const known = values.filter((entry): entry is [string, string] => !!entry[1]);
  if (known.length === 0) return null;
  return (
    <Titled title={t("Further values")}>
      {known.map(([label, value]) => (
        <Line key={label} label={label} value={value} />
      ))}
    </Titled>
  );
}

const SERVICES: Record<SyncedWith["kind"], LucideIcon> = {
  iphone: Smartphone,
  garmin: Watch,
  file: FileText,
};

function SyncedWithCard({ activity, hasLinks }: { activity: ActivityDetail; hasLinks: boolean }) {
  const today = localDay(useToday());
  const { data: links = [] } = useQuery({
    queryKey: ["links", activity.id],
    queryFn: () => api.activityLinks(activity.id),
  });
  const rows = syncedWith(activity, hasLinks ? links : [], today);
  if (rows.length === 0) return null;
  return (
    <SectionCard title={t("Synced with")} className="pb-1">
      <ul className="divide-y border-t">
        {rows.map(({ kind, name, text, isSource, isUploaded, sourceId, garminId }) => {
          const Icon = SERVICES[kind];
          return (
            <li key={name} className="flex min-h-[60px] items-center gap-3 py-2">
              <span className="flex size-9 shrink-0 items-center justify-center rounded-[10px] bg-muted">
                <Icon className="size-[18px]" />
              </span>
              <span className="min-w-0 flex-1" title={sourceId ?? undefined}>
                <span className="block text-[15px] leading-5 font-medium">{name}</span>
                <span className="block text-[13px] leading-[18px] text-muted-foreground">
                  {text}
                </span>
              </span>
              {garminId && (
                <Button
                  variant="ghost"
                  size="icon-sm"
                  aria-label={t("Open in Garmin Connect")}
                  title={t("Open in Garmin Connect")}
                  onClick={() =>
                    void openUrl(`https://connect.garmin.com/modern/activity/${garminId}`)
                  }
                >
                  <ExternalLink />
                </Button>
              )}
              {isSource && (
                <span className="rounded-full bg-muted px-2.5 py-1 text-xs font-semibold text-muted-foreground">
                  {t("Source")}
                </span>
              )}
              {isUploaded && (
                <span className="flex size-6 shrink-0 items-center justify-center rounded-full bg-primary text-primary-foreground">
                  <Check aria-hidden className="size-3.5" />
                </span>
              )}
            </li>
          );
        })}
      </ul>
    </SectionCard>
  );
}

/** What an activity was, in the order of the iPhone app. */
export function OverviewTab({
  activity,
  dataDir,
  onOpen,
}: {
  activity: ActivityDetail;
  dataDir?: string;
  onOpen: (tab: Tab) => void;
}) {
  const { id, viewMode } = activity;
  const { data: settings } = useQuery({ queryKey: ["settings"], queryFn: api.getSettings });
  const { data: efforts = [] } = useSegmentEfforts(id);
  const hidden = hiddenBoxes(settings, viewMode);
  const box = (name: PanelBox, content: ReactNode) => !hidden.includes(name) && content;
  const passes = hidden.includes("achievements") ? [] : efforts;
  return (
    <PageColumns
      first={
        <>
          <Tiles activity={activity} />
          {box("achievements", <GoalsAndSession activityId={id} />)}
          {viewMode !== "All" && <Equipment activity={activity} onEdit={() => onOpen("edit")} />}
        </>
      }
      second={
        <>
          {box(
            "map",
            <div className="overflow-hidden rounded-[18px] empty:hidden [&:has(>*)]:border">
              <RouteCard activity={activity} dataDir={dataDir} height={302} passes={passes}>
                <Button
                  variant="outline"
                  className="absolute right-3 bottom-6 z-10 h-9 rounded-[10px] bg-card dark:bg-card"
                  onClick={() => onOpen("map")}
                >
                  <Maximize2 />
                  {t("Open map")}
                </Button>
              </RouteCard>
            </div>,
          )}
          {passes.length > 0 && <Passes efforts={passes} />}
          <MediaGallery activityId={id} isOverview>
            {activity.comment?.trim() && (
              <p data-private className="text-[15px] leading-[22px] whitespace-pre-wrap">
                {activity.comment}
              </p>
            )}
          </MediaGallery>
          <AiSummaryCard activityId={id} />
        </>
      }
      third={
        <>
          <HeartRateCard activityId={id} />
          <FurtherValues activity={activity} />
          {box("weather", <WeatherCard activityId={id} />)}
          {box("best", <BestPerformances activityId={id} />)}
          <SyncedWithCard activity={activity} hasLinks={!hidden.includes("links")} />
        </>
      }
    />
  );
}
