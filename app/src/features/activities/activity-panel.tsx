import { useQuery } from "@tanstack/react-query";
import { convertFileSrc } from "@tauri-apps/api/core";
import { save } from "@tauri-apps/plugin-dialog";
import { openUrl } from "@tauri-apps/plugin-opener";
import {
  Download,
  ExternalLink,
  Images,
  MapPin,
  Maximize2,
  MessageSquareText,
  Sparkles,
  Star,
  Trophy,
} from "lucide-react";
import type { LucideIcon } from "lucide-react";
import { useState, type ReactNode } from "react";
import { toast } from "sonner";

import type { ActivityDetail } from "@/bindings/ActivityDetail";
import { Button } from "@/components/ui/button";
import { Card, CardContent } from "@/components/ui/card";
import { Skeleton } from "@/components/ui/skeleton";
import { atTime, clock, dayTitle } from "@/features/calendar/period-texts";
import { localDay } from "@/features/dashboard/dashboard";
import { RouteMap, type Pass } from "@/features/dashboard/route-map";
import { useToday } from "@/features/dashboard/use-today";
import { clickActivity } from "@/features/detail/open-activity";
import { useSeries } from "@/features/detail/use-series";
import { useGoalHits } from "@/features/goals/use-goals";
import { trophyCount } from "@/features/segments/segment-math";
import { useSegmentEfforts } from "@/features/segments/use-segment-efforts";
import { SessionCard } from "@/features/training/session-card";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatMinSec, formatNumber, formatPace } from "@/lib/format";

import { hiddenBoxes, type PanelBox } from "./panel-boxes";
import { sourceLabel } from "./source-label";
import { SportTile } from "./sport-tile";
import { weatherLabel } from "./weather";
import { WeatherIcon } from "./weather-icon";

function Metric({ label, value, title }: { label: string; value: string; title?: string }) {
  return (
    <div title={title}>
      <div className="text-[13px] leading-[18px] text-muted-foreground">{label}</div>
      <div className="text-[17px] leading-6 font-semibold tabular-nums">{value}</div>
    </div>
  );
}

/** A value with its name, below others. */
export function Line({ label, value }: { label: string; value: string }) {
  return (
    <div className="flex min-h-[39px] items-center justify-between gap-3 text-sm">
      <span className="text-muted-foreground">{label}</span>
      <span className="font-semibold tabular-nums">{value}</span>
    </div>
  );
}

export function Titled({ title, children }: { title: string; children: ReactNode }) {
  return (
    <Card className="gap-1.5 rounded-[18px] px-4 pt-3.5 pb-2">
      <h3 className="text-[17px] leading-6 font-semibold">{title}</h3>
      <div className="grid divide-y">{children}</div>
    </Card>
  );
}

/** White-on-transparent route image that earlier versions wrote on import. */
function TrackImage({ dataDir, fileId }: { dataDir: string; fileId: string }) {
  const [failed, setFailed] = useState(false);
  if (failed) return null;
  return (
    <div className="bg-[#35193e] p-3">
      <img
        src={convertFileSrc(`${dataDir}/images/${fileId}_track.png`)}
        alt={t("Route")}
        className="mx-auto h-[126px] object-contain"
        onError={() => setFailed(true)}
      />
    </div>
  );
}

/**
 * The route on a map, with a button that saves it as an image; without the archived file the
 * image an earlier version wrote, if there is one.
 */
export function RouteCard({
  activity,
  dataDir,
  height = 150,
  passes,
  children,
}: {
  activity: ActivityDetail;
  dataDir?: string;
  height?: number;
  /** Passes over segments, numbered on the map. */
  passes?: Pass[];
  /** Over the map. */
  children?: ReactNode;
}) {
  const { data: points, isPending } = useSeries(activity.id);
  if (isPending) return <Skeleton className="w-full rounded-none" style={{ height }} />;
  if (!points || points.length < 2) {
    return dataDir && activity.fileId ? (
      <TrackImage dataDir={dataDir} fileId={activity.fileId} />
    ) : null;
  }
  const exportImage = async () => {
    const path = await save({
      defaultPath: `${activity.fileId ?? `activity-${activity.id}`}_track.png`,
      filters: [
        { name: "PNG", extensions: ["png"] },
        { name: "SVG", extensions: ["svg"] },
      ],
    });
    if (!path) return;
    try {
      await api.exportRouteImage(activity.id, path);
      toast.success(t("Route image saved"));
    } catch (error) {
      toast.error(t("Could not save the route image: {{error}}", { error: String(error) }));
    }
  };
  return (
    <div className="group relative bg-muted" style={{ height }}>
      <RouteMap points={points} passes={passes} />
      {/* White on transparent, for sharing or laying over photos. */}
      <Button
        variant="secondary"
        size="icon-sm"
        aria-label={t("Save route image…")}
        title={t("Save route image…")}
        className="absolute top-2 right-2 opacity-0 transition-opacity group-hover:opacity-100 focus-visible:opacity-100"
        onClick={() => void exportImage()}
      >
        <Download />
      </Button>
      {children}
    </div>
  );
}

function Overview({
  activity,
  dataDir,
  shown,
}: {
  activity: ActivityDetail;
  dataDir?: string;
  shown: (box: PanelBox) => boolean;
}) {
  const isRide = activity.viewMode === "Cycling";
  const today = localDay(useToday());
  const { date } = activity;
  const about = [
    ...(date === null ? [] : [dayTitle(localDay(new Date(date * 1000)), today), atTime(date)]),
    t(activity.typeDetail || activity.activityType || ""),
  ].filter(Boolean);
  return (
    <Card className="gap-0 overflow-hidden rounded-[18px] p-0">
      <div className="flex gap-3 px-4 py-3.5">
        <SportTile view={activity.viewMode} size={44} />
        <div className="min-w-0 flex-1 text-[13px] leading-[18px] text-muted-foreground">
          <h3
            data-private
            className="text-[17px] leading-6 font-semibold break-words text-foreground"
          >
            {activity.title}
          </h3>
          {about.join(" · ")}
          {activity.source && (
            <span className="block" title={activity.sourceId ?? undefined}>
              {t("Source: {{source}}", { source: sourceLabel(activity.source) })}
            </span>
          )}
          {activity.location && (
            <span className="flex items-center gap-1" title={activity.location}>
              <MapPin className="size-3 shrink-0" />
              <span data-private className="truncate">
                {activity.location}
              </span>
            </span>
          )}
        </div>
      </div>
      {shown("map") && <RouteCard activity={activity} dataDir={dataDir} />}
      <div className="grid grid-cols-3 gap-x-3 gap-y-2 px-4 py-3.5">
        <Metric label={t("Distance")} value={`${formatNumber(activity.distance, 2)} km`} />
        <Metric
          label={t("Duration")}
          value={activity.duration == null ? "–" : clock(activity.duration)}
        />
        {isRide ? (
          <Metric
            label={t("Speed", { context: "metric" })}
            value={`${formatNumber(activity.avgSpeed, 1)} km/h`}
          />
        ) : (
          <Metric label={t("Pace")} value={`${formatMinSec(activity.avgPace)} /km`} />
        )}
        {!isRide && activity.avgGap && (
          <Metric
            label={t("GAP")}
            value={`${formatMinSec(activity.avgGap)} /km`}
            title={t("Grade-adjusted pace: the pace on the flat for the same effort")}
          />
        )}
        <Metric label={t("Elevation")} value={`${formatNumber(activity.elevationGain)} m`} />
        {activity.avgHeartRate != null && (
          <Metric
            label={t("Heart rate", { context: "short" })}
            value={formatNumber(activity.avgHeartRate)}
          />
        )}
      </div>
      {shown("links") && <Links activityId={activity.id} source={activity.source} />}
    </Card>
  );
}

/** The goals the activity reached and the session it did. */
export function GoalsAndSession({ activityId }: { activityId: number }) {
  const { data: hits = [] } = useGoalHits(activityId);
  return (
    <>
      {hits.map((hit) => (
        <Card key={hit.goalId} className="flex-row items-center gap-3 rounded-[16px] px-4 py-2.5">
          <Star className="size-5 shrink-0 fill-current text-primary" />
          <div className="min-w-0">
            <div className="text-[15px] leading-5 font-semibold">{hit.name}</div>
            <div className="text-[13px] leading-[18px] text-muted-foreground">
              {t("Reached with this activity")}
            </div>
          </div>
        </Card>
      ))}
      <SessionCard key={activityId} activityId={activityId} />
    </>
  );
}

/** Beside those its places on segments, in short. */
function Achievements({ activityId }: { activityId: number }) {
  const { data: efforts = [] } = useSegmentEfforts(activityId);
  const trophies = trophyCount(efforts);
  return (
    <>
      <GoalsAndSession activityId={activityId} />
      {trophies > 0 && (
        <Card className="flex-row items-center gap-3 rounded-[16px] px-4 py-3.5">
          <Trophy className="size-5 shrink-0 text-[#b8890a] dark:text-[#f0c53a]" />
          <div className="text-[15px] leading-5 font-semibold">
            {t("Top 3 on {{count}} segments", { count: trophies })}
          </div>
        </Card>
      )}
    </>
  );
}

/** Services this activity is linked to, e.g. "Garmin Connect · uploaded" with a link. */
function Links({ activityId, source }: { activityId: number; source: string | null }) {
  const { data: links = [] } = useQuery({
    queryKey: ["links", activityId],
    queryFn: () => api.activityLinks(activityId),
  });
  const garmin = links.find((link) => link.connector === "garmin");
  if (!garmin) return null;
  // Garmin may also know an activity that came from elsewhere; the source line says from where.
  const direction =
    garmin.direction === "export" ? t("uploaded") : source === "garmin" ? t("imported") : null;
  return (
    <div className="flex min-h-11 items-center justify-between gap-2 border-t px-4 text-[13px] text-muted-foreground">
      <span>{direction ? `Garmin Connect · ${direction}` : "Garmin Connect"}</span>
      {garmin.remoteId && (
        <Button
          variant="ghost"
          size="icon-sm"
          aria-label={t("Open in Garmin Connect")}
          title={t("Open in Garmin Connect")}
          onClick={() =>
            void openUrl(`https://connect.garmin.com/modern/activity/${garmin.remoteId}`)
          }
        >
          <ExternalLink />
        </Button>
      )}
    </div>
  );
}

function Excerpt({ icon: Icon, label, text }: { icon: LucideIcon; label: string; text: string }) {
  return (
    <div className="flex gap-2">
      <Icon className="mt-0.5 size-4 shrink-0 text-primary" aria-label={label} />
      <p data-private className="line-clamp-3 text-sm whitespace-pre-line">
        {text}
      </p>
    </div>
  );
}

/**
 * Photos, comment and AI summary at a glance; opens the activity, where they are in full.
 */
function NotesCard({
  activity,
  onOpenDetails,
}: {
  activity: ActivityDetail;
  onOpenDetails: (id: number) => void;
}) {
  const { data: media = [] } = useQuery({
    queryKey: ["media", activity.id],
    queryFn: () => api.listMedia(activity.id),
  });
  const { data: summary } = useQuery({
    queryKey: ["aiSummary", activity.id],
    queryFn: () => api.getAiSummary(activity.id),
  });
  const photos = media.filter((m) => m.mediaType === "image" && !m.missing).length;
  const comment = activity.comment?.trim();
  if (!photos && !comment && !summary) return null;

  return (
    <Card className="rounded-[18px] p-0">
      <button
        type="button"
        title={t("Open details")}
        className="rounded-[inherit] py-3.5 text-left transition-colors hover:bg-muted/50 focus-visible:ring-3 focus-visible:ring-ring/50 focus-visible:outline-none"
        onClick={() => clickActivity(activity.id, onOpenDetails)}
      >
        <CardContent className="grid gap-2.5">
          {photos > 0 && (
            <div className="flex items-center gap-2 text-sm">
              <Images className="size-4 shrink-0 text-primary" />
              {t("{{count}} photo", { count: photos })}
            </div>
          )}
          {comment && <Excerpt icon={MessageSquareText} label={t("Comment")} text={comment} />}
          {summary && <Excerpt icon={Sparkles} label={t("Summary")} text={summary.text} />}
        </CardContent>
      </button>
    </Card>
  );
}

export function WeatherCard({ activityId }: { activityId: number }) {
  const { data: weather } = useQuery({
    queryKey: ["weather", activityId],
    queryFn: () => api.getWeather(activityId),
  });
  if (!weather) return null;
  const avg =
    weather.maxTemp != null && weather.minTemp != null
      ? (weather.maxTemp + weather.minTemp) / 2
      : (weather.maxTemp ?? weather.minTemp);
  return (
    <Titled title={t("Weather")}>
      <div className="flex min-h-[39px] items-center gap-2 text-sm">
        <WeatherIcon code={weather.weatherCode} className="size-5 shrink-0 text-primary" />
        <span className="min-w-0 flex-1 text-muted-foreground">
          {weatherLabel(weather.weatherCode)}
        </span>
        <span className="font-semibold tabular-nums">{formatNumber(avg, 1)} °C</span>
      </div>
      {weather.maxWindSpeed != null && (
        <Line
          label={t("Wind")}
          value={t("up to {{speed}} km/h", { speed: formatNumber(weather.maxWindSpeed) })}
        />
      )}
      {weather.precipitation != null && (
        <Line label={t("Precipitation")} value={`${formatNumber(weather.precipitation, 1)} mm`} />
      )}
    </Titled>
  );
}

export function BestPerformances({ activityId }: { activityId: number }) {
  const { data: performances } = useQuery({
    queryKey: ["bestPerformances", activityId],
    queryFn: () => api.activityBestPerformances(activityId),
  });
  if (!performances?.length) return null;
  return (
    <Titled title={t("Best segments")}>
      {performances.map((p) => (
        <Line
          key={p.distance}
          label={`${formatNumber(p.distance)} km`}
          value={`${formatPace(p.pace)} /km`}
        />
      ))}
    </Titled>
  );
}

/** The figures of an activity, beside the list. */
export function ActivityPanel({
  activityId,
  dataDir,
  onOpenDetails,
}: {
  activityId?: number;
  dataDir?: string;
  /** Shows a button that opens the activity. */
  onOpenDetails?: (id: number) => void;
}) {
  const {
    data: activity,
    isPending,
    isError,
  } = useQuery({
    queryKey: ["activity", activityId],
    queryFn: () => api.getActivity(activityId!),
    enabled: activityId != null,
  });
  const { data: settings } = useQuery({ queryKey: ["settings"], queryFn: api.getSettings });

  if (activityId == null) {
    return <p className="p-2 text-sm text-muted-foreground">{t("No activity yet.")}</p>;
  }
  // Deleted meanwhile, such as in a window of its own.
  if (isError) {
    return (
      <p className="p-2 text-sm text-muted-foreground">{t("This activity no longer exists.")}</p>
    );
  }
  if (isPending || !activity) {
    return <Skeleton className="h-80 w-full" />;
  }
  const hidden = hiddenBoxes(settings, activity.viewMode);
  const shown = (box: PanelBox) => !hidden.includes(box);
  return (
    <div className="grid content-start gap-3.5">
      <Overview activity={activity} dataDir={dataDir} shown={shown} />
      {onOpenDetails && (
        <Button
          className="h-11 rounded-[13px] text-[15px] font-semibold"
          onClick={() => clickActivity(activity.id, onOpenDetails)}
        >
          <Maximize2 />
          {t("Open activity")}
        </Button>
      )}
      {shown("achievements") && <Achievements activityId={activity.id} />}
      {onOpenDetails && shown("notes") && (
        <NotesCard activity={activity} onOpenDetails={onOpenDetails} />
      )}
      {shown("weather") && <WeatherCard activityId={activity.id} />}
      {shown("best") && <BestPerformances activityId={activity.id} />}
    </div>
  );
}
