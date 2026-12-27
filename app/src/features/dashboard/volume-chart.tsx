import { useState } from "react";

import type { ActivityRow } from "@/bindings/ActivityRow";
import type { ViewMode } from "@/bindings/ViewMode";
import { Choices } from "@/components/choice";
import { Card } from "@/components/ui/card";
import { Tooltip, TooltipContent, TooltipTrigger } from "@/components/ui/tooltip";
import { SPORT_COLORS, sportName } from "@/features/activities/view-mode";
import { useColumns } from "@/hooks/use-frame";
import i18n, { t, tk, withLabel } from "@/i18n";
import { formatNumber } from "@/lib/format";

import {
  CHART_SPORTS,
  chartBars,
  type ChartBar,
  type ChartGrouping,
  type ChartMetric,
} from "./dashboard";

const METRICS: { value: ChartMetric; label: string; unit: string; digits: number }[] = [
  { value: "distance", label: tk("Distance"), unit: "km", digits: 0 },
  { value: "duration", label: tk("Time"), unit: "h", digits: 1 },
  { value: "elevation", label: tk("Elevation"), unit: "m", digits: 0 },
];
const GROUPINGS: { value: ChartGrouping; label: string }[] = [
  { value: "month", label: tk("Months") },
  { value: "week", label: tk("Weeks") },
];
const STORAGE_KEY = "runningmate-dashboard-chart";
/** The height of the longest bar, in pixels. */
const HEIGHT = 190;

const nameOf = (sport: ViewMode) => (sport === "All" ? t("Other sports") : sportName(sport));
const colorOf = (sport: ViewMode) =>
  sport === "All" ? "var(--muted-foreground)" : SPORT_COLORS[sport];

function stored(): { metric: ChartMetric; grouping: ChartGrouping } {
  let value: { metric?: unknown; grouping?: unknown } = {};
  try {
    value = JSON.parse(localStorage.getItem(STORAGE_KEY) ?? "{}");
  } catch {
    // The first choices then.
  }
  return {
    metric: METRICS.find((m) => m.value === value.metric)?.value ?? "distance",
    grouping: value.grouping === "week" ? "week" : "month",
  };
}

function Dot({ sport }: { sport: ViewMode }) {
  return <span className="size-2.5 rounded-[3px]" style={{ background: colorOf(sport) }} />;
}

/** One week or month: the total above the bar, the sports in it and the start below. */
function Bar({
  bar,
  sports,
  longest,
  label,
  title,
  format,
}: {
  bar: ChartBar;
  sports: readonly ViewMode[];
  longest: number;
  label: string;
  title: string;
  format: (value: number) => string;
}) {
  const height = longest > 0 ? (bar.total / longest) * HEIGHT : 0;
  return (
    <Tooltip>
      <TooltipTrigger asChild>
        <div
          role="img"
          aria-label={withLabel(title, format(bar.total))}
          className="flex min-w-0 flex-col items-center"
        >
          <div
            className="flex w-full max-w-10 flex-col items-center justify-end"
            style={{ height: HEIGHT + 24 }}
          >
            {bar.total > 0 && (
              <span className="text-[13px] leading-5 font-semibold tabular-nums">
                {format(bar.total).split(" ")[0]}
              </span>
            )}
            <div
              className="mt-1 flex w-full shrink-0 flex-col-reverse overflow-hidden rounded-[9px]"
              style={{ height }}
            >
              {sports.map((sport) => (
                <div
                  key={sport}
                  style={{ flexGrow: bar[sport], flexBasis: 0, background: colorOf(sport) }}
                />
              ))}
            </div>
          </div>
          <span className="mt-1.5 text-[13px] leading-[18px] whitespace-nowrap text-muted-foreground">
            {label}
          </span>
        </div>
      </TooltipTrigger>
      <TooltipContent className="grid min-w-36 gap-1">
        <div className="font-medium">{title}</div>
        {[...sports].reverse().map((sport) => (
          <div key={sport} className="flex items-center justify-between gap-3">
            <span className="flex items-center gap-1.5">
              <Dot sport={sport} />
              {nameOf(sport)}
            </span>
            <span className="tabular-nums">{format(bar[sport])}</span>
          </div>
        ))}
        {sports.length > 1 && (
          <div className="flex justify-between gap-3 border-t pt-1 font-medium">
            <span>{t("Total")}</span>
            <span className="tabular-nums">{format(bar.total)}</span>
          </div>
        )}
      </TooltipContent>
    </Tooltip>
  );
}

/**
 * Distance, time or elevation of the 12 months or weeks up to `end`, stacked by sport, with the
 * total on each bar. The choices are remembered.
 */
export function VolumeChart({
  rows,
  view,
  end,
}: {
  rows: ActivityRow[];
  view: ViewMode;
  end: Date;
}) {
  const columns = useColumns();
  const [choice, setChoice] = useState(stored);
  const choose = (next: Partial<typeof choice>) => {
    const value = { ...choice, ...next };
    localStorage.setItem(STORAGE_KEY, JSON.stringify(value));
    setChoice(value);
  };
  const isWeek = choice.grouping === "week";
  // In two columns there is only room for the date of every other week.
  const step = columns === 2 && isWeek ? 2 : 1;
  const metric = METRICS.find((m) => m.value === choice.metric)!;
  const bars = chartBars(rows, choice.grouping, choice.metric, end);
  const longest = Math.max(...bars.map(({ total }) => total));
  // The other sports only show when there are any.
  const sports =
    view === "All"
      ? CHART_SPORTS.filter((sport) => sport !== "All" || bars.some((bar) => bar.All > 0))
      : [view];
  const date = (options: Intl.DateTimeFormatOptions) =>
    new Intl.DateTimeFormat(i18n.language, options);
  const label = date(isWeek ? { day: "numeric", month: "numeric" } : { month: "short" });
  const title = date(
    isWeek
      ? { day: "numeric", month: "short", year: "numeric" }
      : { month: "long", year: "numeric" },
  );
  const span = date(
    isWeek
      ? { day: "numeric", month: "short", year: "numeric" }
      : { month: "short", year: "numeric" },
  );

  return (
    <Card className="gap-4 rounded-[18px] px-4 pt-3.5 pb-4">
      <div className="flex flex-wrap items-center justify-between gap-x-4 gap-y-2">
        <h2 className="text-[17px] leading-6 font-semibold">{t("Volume")}</h2>
        <div className="flex flex-wrap gap-x-4 gap-y-2">
          <Choices
            label={t("Volume")}
            options={METRICS.map((m) => ({ value: m.value, label: t(m.label) }))}
            value={choice.metric}
            onChange={(next) => choose({ metric: next })}
          />
          <Choices
            label={t("Period")}
            options={GROUPINGS.map((g) => ({ value: g.value, label: t(g.label) }))}
            value={choice.grouping}
            onChange={(next) => choose({ grouping: next })}
          />
        </div>
      </div>
      <div className="grid grid-cols-12 gap-1">
        {bars.map((bar, i) => (
          <Bar
            key={bar.start.getTime()}
            bar={bar}
            sports={sports}
            longest={longest}
            label={(bars.length - 1 - i) % step === 0 ? label.format(bar.start) : "\u00a0"}
            title={
              isWeek
                ? t("Week of {{date}}", { date: title.format(bar.start) })
                : title.format(bar.start)
            }
            format={(value) =>
              `${formatNumber(value, metric.digits)} ${metric.unit === "h" ? t("h") : metric.unit}`
            }
          />
        ))}
      </div>
      <div className="flex flex-wrap items-center justify-between gap-x-4 gap-y-1 text-[13px] text-muted-foreground">
        <div className="flex flex-wrap gap-x-4 gap-y-1">
          {sports.map((sport) => (
            <span key={sport} className="flex items-center gap-1.5">
              <Dot sport={sport} />
              {nameOf(sport)}
            </span>
          ))}
        </div>
        <span>{span.formatRange(bars[0].start, end)}</span>
      </div>
    </Card>
  );
}
