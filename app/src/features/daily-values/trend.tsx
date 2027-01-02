import { useState } from "react";

import type { DailyKind } from "@/bindings/DailyKind";
import type { TrendSpan } from "@/bindings/TrendSpan";
import type { TrendView } from "@/bindings/TrendView";
import { Switch } from "@/components/choice";
import { Card } from "@/components/ui/card";
import { SectionHead } from "@/features/calendar/section";
import { addDays } from "@/features/training/training-math";
import { t } from "@/i18n";
import { formatNumber } from "@/lib/format";

import { Legend, LoadError, Measure } from "./parts";
import { useTrend } from "./use-daily-values";
import {
  SPANS,
  changeText,
  dayAndMonth,
  daysUpTo,
  kindName,
  measure,
  measureWithUnit,
} from "./value-texts";

const percent = (share: number) => `${share * 100}%`;

/** How one kind of daily value changed up to the last day known. */
export function Trend({
  kind,
  span,
  onSpan,
  today,
}: {
  kind: DailyKind;
  span: TrendSpan;
  onSpan: (span: TrendSpan) => void;
  today: string;
}) {
  const { data: trend, error } = useTrend(kind, span);
  return (
    <section className="grid gap-3.5">
      <SectionHead title={t("Trend")} />
      <Switch
        label={t("Period")}
        options={SPANS.map(({ span, label }) => ({ value: span, label: t(label) }))}
        value={span}
        onChange={onSpan}
        className="w-full auto-cols-[minmax(0,1fr)] [&>button]:px-1 [&>button]:text-sm"
      />
      <LoadError error={error} />
      {trend &&
        (trend.average === null ? (
          <Card className="rounded-[18px] px-6 py-10 text-center text-[17px] font-semibold">
            {t("No values in this time")}
          </Card>
        ) : (
          <TrendCard kind={kind} trend={trend} today={today} />
        ))}
    </section>
  );
}

/** The curve above the kilometres per week. One line through both shows the value there. */
export function TrendCard({
  kind,
  trend,
  today,
}: {
  kind: DailyKind;
  /** With at least one value. */
  trend: TrendView;
  today: string;
}) {
  /** The day the line was moved to, only for this trend: another one begins at its end. */
  const [moved, setMoved] = useState<{ trend: TrendView | null; index: number }>({
    trend: null,
    index: 0,
  });
  const { line, values, usual, change, averagedDays, weeks } = trend;
  const last = line.length - 1;
  const index = moved.trend === trend ? moved.index : last;
  const dayAt = (i: number) => addDays(trend.first, i);
  const value = line[index];

  // The line can begin with days before the first one shown.
  const known = [...values, ...line].filter((value) => value !== null);
  const lowest = Math.min(...known);
  const highest = Math.max(...known);
  const beside = highest > lowest ? (highest - lowest) * 0.06 : 1;
  const x = (i: number) => i / last;
  const y = (value: number) => 1 - (value - lowest + beside) / (highest - lowest + 2 * beside);
  // Where nothing was measured for so long the line breaks.
  const path = line
    .map((value, i) =>
      value === null ? "" : `${(line[i - 1] ?? null) === null ? "M" : "L"}${x(i)} ${y(value)}`,
    )
    .join("");
  const most = Math.max(...weeks.map(({ kilometers }) => kilometers));
  const cursor = (
    <div
      className="absolute inset-y-0 w-[1.5px] -translate-x-1/2 bg-foreground"
      style={{ left: percent(x(index)) }}
    />
  );
  const upTo = daysUpTo(averagedDays, dayAt(index), today);

  return (
    <Card className="gap-3.5 rounded-[18px] px-4 py-4">
      <div className="flex items-end justify-between gap-2.5 text-[13px] leading-[18px] text-muted-foreground">
        <div>
          {upTo}
          <div>
            <Measure
              kind={kind}
              value={value}
              className="text-[30px] leading-9 tracking-[-0.02em] text-foreground"
              unitClassName="text-[15px]"
            />
          </div>
        </div>
        {change !== null && (
          <div className="text-right">
            {t("Change")}
            <div className="text-base leading-[21px] font-semibold text-foreground tabular-nums">
              {changeText(kind, change)}
            </div>
          </div>
        )}
      </div>
      <div className="relative grid gap-2.5">
        <div
          role="img"
          aria-label={t("{{name}} from {{lowest}} to {{highest}}", {
            name: kindName(kind),
            lowest: measure(kind, trend.lowest!),
            highest: measureWithUnit(kind, trend.highest!),
          })}
          className="relative aspect-[324/170] border-y"
        >
          <div className="absolute inset-x-0 top-1/2 border-t" />
          {usual && (
            <div
              className="absolute inset-x-0 min-h-px bg-(--usual-range) opacity-60"
              style={{ top: percent(y(usual.high)), height: percent(y(usual.low) - y(usual.high)) }}
            />
          )}
          <svg className="absolute inset-0 size-full overflow-visible">
            {values.map(
              (value, i) =>
                value !== null && (
                  <circle
                    key={i}
                    cx={percent(x(i))}
                    cy={percent(y(value))}
                    r={values.length > 100 ? 1.25 : 2}
                    fill="var(--single-days)"
                  />
                ),
            )}
          </svg>
          <svg
            viewBox="0 0 1 1"
            preserveAspectRatio="none"
            className="absolute inset-0 size-full overflow-visible"
          >
            <path
              d={path}
              fill="none"
              stroke="var(--primary)"
              strokeWidth={2.5}
              strokeLinecap="round"
              strokeLinejoin="round"
              vectorEffect="non-scaling-stroke"
            />
          </svg>
          {cursor}
          {value !== null && (
            <div
              className="absolute size-[15px] -translate-1/2 rounded-full border-3 border-card bg-primary"
              style={{ left: percent(x(index)), top: percent(y(value)) }}
            />
          )}
        </div>
        {/* Nobody who only rides or swims needs a row of empty weeks. */}
        {most > 0 && (
          <>
            <div className="text-[13px] leading-[18px] font-semibold">
              {t("Running and walking")}{" "}
              <span className="font-normal text-muted-foreground">{t("km per week")}</span>
            </div>
            <div className="relative h-[46px] border-b">
              {weeks.map(({ from, to, kilometers }) => (
                <div
                  key={from}
                  title={`${dayAndMonth(dayAt(from))} – ${dayAndMonth(dayAt(to - 1))} · ${formatNumber(kilometers, 1)} km`}
                  className="absolute bottom-0 border-x border-card bg-(--sport-running) bg-clip-padding"
                  style={{
                    left: percent(from / line.length),
                    width: percent((to - from) / line.length),
                    height: percent(kilometers / most),
                  }}
                />
              ))}
              {cursor}
            </div>
          </>
        )}
        <div className="flex justify-between text-xs text-muted-foreground">
          {[0, Math.floor(last / 2), last].map((i) => (
            <span key={i}>{dayAndMonth(dayAt(i))}</span>
          ))}
        </div>
        <input
          type="range"
          min={0}
          max={last}
          value={index}
          aria-label={t("Day of the trend")}
          aria-valuetext={[upTo, ...(value === null ? [] : [measureWithUnit(kind, value)])].join(
            ", ",
          )}
          // As wide as the curve plus half a handle at each end, so that it follows the mouse.
          className="peer absolute -left-2 m-0 h-full w-[calc(100%+16px)] cursor-ew-resize opacity-0"
          onChange={(event) => setMoved({ trend, index: Number(event.target.value) })}
        />
        <div className="pointer-events-none absolute -inset-1.5 rounded-lg peer-focus-visible:ring-3 peer-focus-visible:ring-ring/50" />
      </div>
      <Legend
        entries={[
          { label: t("{{count}}-day average", { count: averagedDays }), color: "var(--primary)" },
          { label: t("single days"), color: "var(--single-days)" },
          ...(usual ? [{ label: t("usual range"), color: "var(--usual-range)" }] : []),
        ]}
      />
    </Card>
  );
}
