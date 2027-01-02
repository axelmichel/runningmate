import { useQuery } from "@tanstack/react-query";
import { useMemo, useState, type PointerEvent, type ReactNode } from "react";

import type { TrackPoint } from "@/bindings/TrackPoint";
import type { ViewMode } from "@/bindings/ViewMode";
import { Skeleton } from "@/components/ui/skeleton";
import { clock } from "@/features/calendar/period-texts";
import { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatNumber, formatPace } from "@/lib/format";

import { axisOf, placeOf, pointAt, rangeOf, ticksOf, widened, type Range } from "./course-math";
import { Curve, LineLegend, type Line } from "./curve";
import { SectionCard } from "./section-card";
import { speedFromPace } from "./track-position";
import { useSeries } from "./use-series";

const HEIGHT = 84;
/** Steps of the line for the keyboard and the pointer. */
const STEPS = 500;
/** Half a thumb of the line in pixels: how far it reaches beyond the curves. */
const HALF_THUMB = 8;

/** "12–58 m" */
const between = ({ min, max }: Range, unit: string) =>
  `${formatNumber(min)}–${formatNumber(max)} ${unit}`;

type CurveOf = {
  title: string;
  lines: Line[];
  /** Beside the title. */
  note: string;
  /** Beside the note, or the legend of more than one line. */
  value: ReactNode;
  height?: number;
  range: Range;
  isReversed?: boolean;
  zoneBounds?: number[];
};

function Value({ value, unit }: { value: string; unit: string }) {
  return (
    <span className="text-[15px] font-semibold whitespace-nowrap tabular-nums">
      {value} <span className="text-[13px]">{unit}</span>
    </span>
  );
}

/** The curves there is something to show for, with their values at a point. */
function curvesOf(
  points: TrackPoint[],
  { heartRate, pace, gap, cadence, power, elevation }: TrackPoint,
  view: ViewMode,
  zoneBounds?: number[],
): CurveOf[] {
  const curves: CurveOf[] = [];
  const add = (
    values: (number | null)[],
    least: number,
    unit: string,
    curve: Omit<CurveOf, "lines" | "note" | "range"> & Omit<Line, "values">,
  ) => {
    const range = rangeOf(values);
    if (!range) return;
    const { color, isFilled, ...rest } = curve;
    curves.push({
      ...rest,
      lines: [{ values, color, isFilled }],
      note: between(range, unit),
      range: widened(range, least),
    });
  };

  add(
    points.map((p) => p.elevation),
    20,
    "m",
    {
      title: t("Elevation", { context: "altitude" }),
      color: "var(--curve)",
      isFilled: true,
      height: 72,
      value: <Value value={formatNumber(elevation)} unit="m" />,
    },
  );
  add(
    points.map((p) => p.heartRate),
    20,
    t("bpm"),
    {
      title: t("Heart rate"),
      color: "var(--chart-3)",
      zoneBounds,
      value: <Value value={formatNumber(heartRate)} unit={t("bpm")} />,
    },
  );
  if (view === "Cycling") {
    add(
      points.map((p) => speedFromPace(p.pace)),
      5,
      "km/h",
      {
        title: t("Speed", { context: "metric" }),
        color: "var(--primary)",
        value: (
          <>
            <span className="ml-auto text-[13px] text-muted-foreground tabular-nums">
              {formatPace(pace)} /km
            </span>
            <Value value={formatNumber(speedFromPace(pace), 1)} unit="km/h" />
          </>
        ),
      },
    );
  } else {
    const paces = points.map((p) => p.pace);
    const gaps = points.map((p) => p.gap);
    const range = rangeOf(paces, gaps);
    if (range) {
      const hasGap = rangeOf(gaps) !== null;
      const paceColor = hasGap ? "var(--curve-behind)" : "var(--primary)";
      const legend = (label: string, color: string, value: number | null) => (
        <span className="flex items-center gap-1.5">
          <LineLegend color={color} label={label} />
          <span className="text-[13px] tabular-nums">
            <span className="font-semibold">{formatPace(value)}</span>{" "}
            <span className="text-muted-foreground">/km</span>
          </span>
        </span>
      );
      curves.push({
        title: hasGap ? t("Pace and GAP") : t("Pace"),
        note: t("faster at the top"),
        lines: [
          { values: paces, color: paceColor },
          ...(hasGap ? [{ values: gaps, color: "var(--primary)" }] : []),
        ],
        value: (
          <div className="flex w-full flex-wrap gap-x-[18px]">
            {legend(t("Pace"), paceColor, pace)}
            {hasGap && legend(t("GAP"), "var(--primary)", gap)}
          </div>
        ),
        range: widened(range, 1),
        isReversed: true,
      });
    }
  }
  if (view === "Running") {
    add(
      points.map((p) => p.cadence),
      20,
      t("spm"),
      {
        title: t("Cadence"),
        color: "var(--curve)",
        value: <Value value={formatNumber(cadence)} unit={t("spm")} />,
      },
    );
  }
  add(
    points.map((p) => p.power),
    20,
    "W",
    {
      title: t("Power"),
      color: "var(--curve)",
      value: <Value value={formatNumber(power)} unit="W" />,
    },
  );
  return curves;
}

/** The curves of an activity over each other, with a line across all of them at `place`, 0–1. */
export function Curves({
  title,
  points,
  view,
  zoneBounds,
  place,
  onMove,
  followsPointer = false,
}: {
  title: string;
  points: TrackPoint[];
  view: ViewMode;
  zoneBounds?: number[];
  place: number;
  onMove: (place: number) => void;
  /** Moves the line without a button held, too. */
  followsPointer?: boolean;
}) {
  const axis = useMemo(() => axisOf(points), [points]);
  const index = pointAt(axis, place);
  const point = points[index];
  const curves = curvesOf(points, point, view, zoneBounds);
  const ticks = ticksOf(axis);
  const lineAt = placeOf(axis, index);
  const isDistance = axis.unit === "km";
  const at = isDistance
    ? t("km {{km}}", { km: formatNumber(point.distance, point.distance < 100 ? 1 : 0) })
    : null;
  const after = t("after {{time}}", { time: clock(point.elapsed) });
  const placeOfTick = (tick: number) => (tick - axis.first) / (axis.last - axis.first);

  const follow = ({ clientX, currentTarget }: PointerEvent) => {
    const { left, width } = currentTarget.getBoundingClientRect();
    onMove(Math.min(1, Math.max(0, (clientX - left - HALF_THUMB) / (width - 2 * HALF_THUMB))));
  };

  return (
    <SectionCard
      title={title}
      aside={
        <span className="shrink-0 text-sm text-muted-foreground tabular-nums">
          {at && <span className="font-semibold text-foreground">{at} </span>}
          {after}
        </span>
      }
    >
      <div className="relative grid gap-4">
        {curves.map(
          ({ title, note, value, lines, range, height = HEIGHT, isReversed, zoneBounds }) => (
            <div key={title} className="grid gap-2">
              <div className="flex flex-wrap items-baseline justify-between gap-x-2 gap-y-1">
                <span className="text-sm font-semibold">
                  {title}{" "}
                  <span className="text-[13px] font-normal text-muted-foreground tabular-nums">
                    {note}
                  </span>
                </span>
                {value}
              </div>
              <div className="relative">
                <Curve
                  axis={axis}
                  lines={lines}
                  range={range}
                  height={height}
                  isReversed={isReversed}
                  ticks={ticks.slice(1).map(placeOfTick)}
                  zoneBounds={zoneBounds}
                />
                <span
                  aria-hidden
                  className="absolute inset-y-0 w-0.5 -translate-x-1/2 bg-foreground"
                  style={{ left: `${lineAt * 100}%` }}
                />
              </div>
            </div>
          ),
        )}
        <div className="relative h-[26px] text-xs text-muted-foreground tabular-nums">
          {ticks.map((tick, i) => (
            <span
              key={tick}
              className={i === 0 ? "absolute bottom-0" : "absolute bottom-0 -translate-x-1/2"}
              style={{ left: `${placeOfTick(tick) * 100}%` }}
            >
              {formatNumber(tick, Number.isInteger(tick) ? 0 : 1)}
              {i === 0 && ` ${axis.unit}`}
            </span>
          ))}
          <span
            aria-hidden
            className="absolute -top-3 size-[22px] -translate-x-1/2 rounded-full border-4 border-card bg-foreground shadow-[0_0_0_1px_var(--border)]"
            style={{ left: `${lineAt * 100}%` }}
          />
        </div>
        {/* Over all the curves, so the line is moved wherever they are touched. It reaches half a
            thumb beyond them at both ends, where a browser keeps the thumb inside. */}
        <input
          type="range"
          min={0}
          max={STEPS}
          value={Math.round(place * STEPS)}
          aria-label={t("Place in the activity")}
          aria-valuetext={[at, after].filter(Boolean).join(" ")}
          className="absolute -inset-x-2 inset-y-0 h-full w-[calc(100%+1rem)] cursor-ew-resize appearance-none opacity-0 [&::-webkit-slider-thumb]:size-4 [&::-webkit-slider-thumb]:appearance-none"
          onChange={(event) => onMove(Number(event.target.value) / STEPS)}
          onPointerMove={followsPointer ? follow : undefined}
        />
      </div>
    </SectionCard>
  );
}

/**
 * Elevation, heart rate, pace or speed, cadence and power over the same distance, with a line to
 * move along them that tells the values there.
 */
export function CourseCard({ activityId, view }: { activityId: number; view: ViewMode }) {
  const { data: points, isPending } = useSeries(activityId);
  const { data: zones } = useQuery({
    queryKey: ["zones", activityId],
    queryFn: () => api.activityHeartRateZones(activityId),
  });
  const [place, setPlace] = useState(0.5);
  if (isPending) return <Skeleton className="h-96 w-full" />;
  if (!points || points.length < 2) {
    return (
      <SectionCard title={t("Curves")}>
        <p className="text-sm text-muted-foreground">
          {t("No archived TCX file for this activity.")}
        </p>
      </SectionCard>
    );
  }
  return (
    <Curves
      title={t("Curves")}
      points={points}
      view={view}
      zoneBounds={zones?.map((zone) => zone.maxBpm)}
      place={place}
      onMove={setPlace}
    />
  );
}
