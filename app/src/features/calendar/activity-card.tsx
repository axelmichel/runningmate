import { useQuery } from "@tanstack/react-query";
import { convertFileSrc } from "@tauri-apps/api/core";
import { Activity } from "lucide-react";

import type { ActivityDetail } from "@/bindings/ActivityDetail";
import type { ActivityRow } from "@/bindings/ActivityRow";
import { Card } from "@/components/ui/card";
import { Skeleton } from "@/components/ui/skeleton";
import { SPORT_COLORS, VIEW_MODES, sportName } from "@/features/activities/view-mode";
import { localDay } from "@/features/dashboard/dashboard";
import { RouteMap } from "@/features/dashboard/route-map";
import { useSeries } from "@/features/detail/use-series";
import { GoalStar } from "@/features/goals/goal-star";
import { TrophyBadge } from "@/features/segments/trophy";
import { useInView } from "@/hooks/use-in-view";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatMinSec, formatNumber } from "@/lib/format";

import type { PeriodKind } from "./period";
import { atTime, clock, dayTitle, timeOfDay } from "./period-texts";
import { ActivitySessionMark } from "./session-mark";

/** Photos shown per card; the last one counts the rest. */
const PHOTOS = 5;

const TILES = {
  All: "var(--muted)",
  Running: "var(--tile-running)",
  Cycling: "var(--tile-cycling)",
  Walking: "var(--tile-walking)",
};

function SportTile({ view }: { view: ActivityRow["viewMode"] }) {
  // "All" stands for the other sports here.
  const Icon = view === "All" ? Activity : VIEW_MODES.find(({ mode }) => mode === view)!.icon;
  return (
    <span
      className="flex size-[42px] shrink-0 items-center justify-center rounded-[12px]"
      style={{
        background: TILES[view],
        color: view === "All" ? "var(--muted-foreground)" : SPORT_COLORS[view],
      }}
    >
      <Icon className="size-6" />
    </span>
  );
}

/** Map and photos, loaded once the card is scrolled to. */
function Media({
  activityId,
  visible,
  mapHeight,
}: {
  activityId: number;
  visible: boolean;
  mapHeight: number;
}) {
  const { data: points, isPending } = useSeries(activityId, visible);
  const { data: media = [] } = useQuery({
    queryKey: ["media", activityId],
    queryFn: () => api.listMedia(activityId),
    enabled: visible,
  });
  const photos = media.filter((m) => m.mediaType === "image" && !m.missing);
  const shown = photos.slice(0, PHOTOS);
  const hidden = photos.length - shown.length;
  return (
    <>
      {isPending ? (
        <Skeleton className="w-full rounded-none" style={{ height: mapHeight }} />
      ) : (
        points &&
        points.length >= 2 && (
          <div className="overflow-hidden bg-muted" style={{ height: mapHeight }}>
            <RouteMap points={points} />
          </div>
        )
      )}
      {shown.length > 0 && (
        <div className="grid grid-cols-5 gap-1 px-3.5 pt-2.5 last:pb-3.5">
          {shown.map((photo, i) => (
            <span key={photo.id} className="relative h-16 overflow-hidden rounded-[10px] bg-muted">
              <img
                src={convertFileSrc(photo.filePath)}
                alt=""
                loading="lazy"
                className="size-full object-cover"
              />
              {i === shown.length - 1 && hidden > 0 && (
                <span className="absolute inset-0 flex items-center justify-center bg-black/50 font-semibold text-white">
                  +{hidden}
                </span>
              )}
            </span>
          ))}
        </div>
      )}
    </>
  );
}

function Metric({ label, value }: { label: string; value: string }) {
  return (
    <div>
      <div className="text-xs text-muted-foreground">{label}</div>
      <div className="text-sm leading-5 font-semibold tabular-nums">{value}</div>
    </div>
  );
}

/** Pace or speed, climb and heart rate, as far as there are any. */
function Metrics({ row, detail }: { row: ActivityRow; detail?: ActivityDetail }) {
  const hours = (row.duration ?? 0) / 3600;
  const speed = detail?.avgSpeed ?? (row.distance && hours > 0 ? row.distance / hours : null);
  const pace = formatMinSec(detail?.avgPace);
  const metrics = [
    row.viewMode === "Cycling"
      ? speed && {
          label: t("Speed", { context: "metric" }),
          value: `${formatNumber(speed, 1)} km/h`,
        }
      : detail?.avgPace && row.distance && { label: t("Pace"), value: `${pace} /km` },
    row.elevationGain != null && {
      label: t("Elevation"),
      value: `${formatNumber(row.elevationGain)} m`,
    },
    detail?.avgHeartRate && {
      label: t("Heart rate", { context: "short" }),
      value: formatNumber(detail.avgHeartRate),
    },
  ].filter((metric) => !!metric);
  if (metrics.length === 0) return null;
  return (
    <div className="grid grid-cols-3 gap-3 px-3.5 pt-2.5 pb-3">
      {metrics.map((metric) => (
        <Metric key={metric.label} {...metric} />
      ))}
    </div>
  );
}

/**
 * An activity, opened with a click. In a month with its title, comment, map, photos and figures, on
 * a day with a larger map, in a week only its head.
 */
export function ActivityCard({
  row,
  kind,
  isNew,
  today,
  onOpen,
}: {
  row: ActivityRow;
  kind: PeriodKind;
  isNew: boolean;
  today: string;
  onOpen: (id: number) => void;
}) {
  const [ref, visible] = useInView<HTMLDivElement>();
  // The row has no comment and, across all sports, no pace; the detail has both.
  const { data: detail } = useQuery({
    queryKey: ["activity", row.id],
    queryFn: () => api.getActivity(row.id),
    enabled: visible && kind === "month",
  });
  const comment = kind === "month" ? detail?.comment?.trim() : undefined;
  const name =
    row.viewMode === "All"
      ? t(row.displayType || row.activityType || "Activity")
      : sportName(row.viewMode);
  const distance = row.distance ? `${formatNumber(row.distance, 2)} km` : null;
  const time = row.movingTime == null ? null : clock(row.movingTime);
  const when =
    row.date === null
      ? []
      : kind === "day"
        ? [atTime(row.date)]
        : [dayTitle(localDay(new Date(row.date * 1000)), today), timeOfDay(row.date)];

  return (
    <Card ref={ref} className="min-w-0 gap-0 overflow-hidden rounded-[16px] p-0">
      <button
        type="button"
        title={t("Open details")}
        className="block w-full rounded-[inherit] text-left outline-none hover:bg-muted/40 focus-visible:ring-3 focus-visible:ring-ring/50 focus-visible:ring-inset"
        onClick={() => onOpen(row.id)}
      >
        <div className="flex items-center gap-3 py-[11px] pr-3.5 pl-[11px]">
          <SportTile view={row.viewMode} />
          <div className="min-w-0 flex-1">
            <div className="flex items-center gap-2">
              <span className="truncate text-base leading-[22px] font-semibold">{name}</span>
              {isNew && (
                <span className="shrink-0 rounded-full bg-(--new-label) px-2 py-0.5 text-[11px] leading-[15px] font-semibold text-(--on-new-label)">
                  {t("New")}
                </span>
              )}
              <GoalStar
                activityId={row.id}
                enabled={visible}
                className="bg-transparent p-0 [&_svg]:size-4"
              />
              <ActivitySessionMark activityId={row.id} enabled={visible} />
              <TrophyBadge
                activityId={row.id}
                enabled={visible}
                className="bg-transparent p-0 [&_svg]:size-4"
              />
            </div>
            <div className="truncate text-[13px] leading-[18px] text-muted-foreground">
              {when.join(" · ")}
              {kind === "month" && row.title && <span data-private> · {row.title}</span>}
            </div>
          </div>
          <div className="shrink-0 text-right tabular-nums">
            <div className="text-base leading-[22px] font-semibold">{distance ?? time}</div>
            {distance && (
              <div className="text-[13px] leading-[18px] text-muted-foreground">{time}</div>
            )}
          </div>
        </div>
        {comment && (
          <p data-private className="line-clamp-4 px-3.5 pb-2.5 text-sm whitespace-pre-line">
            {comment}
          </p>
        )}
        {kind !== "week" && (
          <Media activityId={row.id} visible={visible} mapHeight={kind === "month" ? 112 : 140} />
        )}
        {kind === "month" && <Metrics row={row} detail={detail} />}
      </button>
    </Card>
  );
}
