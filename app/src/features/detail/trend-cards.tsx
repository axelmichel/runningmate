import { useQuery } from "@tanstack/react-query";
import {
  Bar,
  BarChart,
  CartesianGrid,
  ComposedChart,
  Line,
  LineChart,
  ReferenceLine,
  Scatter,
  XAxis,
  YAxis,
} from "recharts";

import {
  ChartContainer,
  ChartTooltip,
  ChartTooltipContent,
  type ChartConfig,
} from "@/components/ui/chart";
import { dayTitle } from "@/features/calendar/period-texts";
import { parseLocalDay } from "@/features/dashboard/dashboard";
import { FORM_SCALE, formPercent, segmentOf } from "@/features/health/scales";
import i18n, { t } from "@/i18n";
import { api } from "@/lib/api";
import { formatDate, formatNumber } from "@/lib/format";

import { LineLegend } from "./curve";
import { SectionCard } from "./section-card";

const FITNESS = [
  { key: "fitness", label: () => t("Fitness"), color: "var(--primary)", isDashed: false },
  { key: "fatigue", label: () => t("Fatigue"), color: "var(--curve-beside)", isDashed: true },
  { key: "form", label: () => t("Form"), color: "var(--curve-behind)", isDashed: false },
] as const;

const month = (day: string) =>
  new Intl.DateTimeFormat(i18n.language, { month: "short" }).format(parseLocalDay(day)!);

/** Fitness, fatigue and form in the 90 days up to the activity, and what the form means. */
export function FitnessTrendCard({ activityId }: { activityId: number }) {
  const { data: days } = useQuery({
    queryKey: ["fitness", activityId],
    queryFn: () => api.fitnessTrend(activityId),
  });
  const config = Object.fromEntries(
    FITNESS.map(({ key, label, color }) => [key, { label: label(), color }]),
  ) satisfies ChartConfig;
  const last = days?.at(-1);
  const share = last ? formPercent(last.form, last.fitness) : null;
  const zone = share === null ? null : segmentOf(FORM_SCALE, share);
  // One label for each month, at its first day here.
  const months = (days ?? [])
    .filter(({ day }, i, all) => i > 0 && day.slice(0, 7) !== all[i - 1].day.slice(0, 7))
    .map(({ day }) => day);
  const tooltip = (
    <ChartTooltip
      content={
        <ChartTooltipContent
          labelFormatter={(_, payload) => {
            const day = payload?.[0]?.payload?.day as string | undefined;
            return day && last ? dayTitle(day, last.day) : "";
          }}
        />
      }
    />
  );
  return (
    <SectionCard title={t("Fitness trend")} aside={t("90 days")}>
      {days?.length === 0 && (
        <p className="text-sm text-muted-foreground">
          {t("No training in the 90 days before this activity.")}
        </p>
      )}
      {last && (
        <>
          <div className="grid grid-cols-3 gap-2">
            {FITNESS.map(({ key, label, color, isDashed }) => (
              <LineLegend key={key} color={color} isDashed={isDashed} label={label()}>
                <span className="text-xl leading-7 font-semibold tabular-nums">
                  {/* Without "-0". */}
                  {formatNumber(Math.round(last[key]) || 0)}
                </span>
              </LineLegend>
            ))}
          </div>
          <div>
            <ChartContainer config={config} className="aspect-auto h-[100px] w-full">
              <LineChart data={days} syncId="fitness" margin={{ top: 2, bottom: 2 }}>
                <CartesianGrid vertical={false} />
                <XAxis dataKey="day" hide />
                <YAxis hide domain={["dataMin", "dataMax"]} />
                {tooltip}
                {FITNESS.slice(0, 2).map(({ key, color, isDashed }) => (
                  <Line
                    key={key}
                    dataKey={key}
                    stroke={color}
                    strokeWidth={isDashed ? 1.5 : 2}
                    strokeDasharray={isDashed ? "4 3" : undefined}
                    dot={false}
                    isAnimationActive={false}
                  />
                ))}
              </LineChart>
            </ChartContainer>
            <ChartContainer config={config} className="aspect-auto h-[76px] w-full">
              <BarChart data={days} syncId="fitness" barCategoryGap={0.5}>
                <XAxis
                  dataKey="day"
                  ticks={months}
                  tickFormatter={month}
                  interval={0}
                  tickLine={false}
                  axisLine={false}
                  height={24}
                />
                <YAxis hide />
                {tooltip}
                <Bar dataKey="form" fill="var(--curve-behind)" isAnimationActive={false} />
              </BarChart>
            </ChartContainer>
          </div>
          {zone && (
            <div className="flex items-start gap-2.5 border-t pt-3 text-sm">
              <span className="rounded-full bg-muted px-2.5 py-1 text-[13px] leading-4 font-semibold whitespace-nowrap">
                {t(zone.label)}
              </span>
              {zone.description && <span className="pt-0.5">{t(zone.description)}</span>}
            </div>
          )}
        </>
      )}
    </SectionCard>
  );
}

const heartRateConfig = () =>
  ({
    avgHeartRate: { label: t("Activity"), color: "var(--curve-behind)" },
    trend: { label: t("Trend"), color: "var(--primary)" },
  }) satisfies ChartConfig;

/** The average heart rates of the activities of the same type in the 90 days up to this one. */
export function HeartRateTrendCard({ activityId }: { activityId: number }) {
  const { data: trend } = useQuery({
    queryKey: ["heartRateTrend", activityId],
    queryFn: () => api.heartRateTrend(activityId),
  });
  return (
    <SectionCard title={t("Heart-rate trend")} aside={t("90 days, same activity type")}>
      {!trend?.points.length ? (
        <p className="text-sm text-muted-foreground">{t("No heart-rate data in this period.")}</p>
      ) : (
        <ChartContainer config={heartRateConfig()} className="aspect-auto h-44 w-full">
          <ComposedChart data={trend.points}>
            <CartesianGrid vertical={false} />
            <XAxis
              dataKey="date"
              type="number"
              domain={["dataMin", "dataMax"]}
              tickFormatter={(v: number) => formatDate(v)}
              tickLine={false}
              axisLine={false}
              minTickGap={40}
            />
            <YAxis
              width={32}
              tickLine={false}
              axisLine={false}
              domain={["dataMin - 10", "dataMax + 10"]}
              tickFormatter={(v: number) => formatNumber(v)}
            />
            <ChartTooltip
              content={
                <ChartTooltipContent labelFormatter={(_, p) => formatDate(p?.[0]?.payload?.date)} />
              }
            />
            {trend.references?.map((bpm, i) => (
              <ReferenceLine
                key={i}
                y={bpm}
                stroke="var(--muted-foreground)"
                strokeDasharray="4 4"
                label={{
                  value: `${[t("Min"), t("Ideal"), t("Max")][i]} ${bpm}`,
                  position: "insideTopLeft",
                  fontSize: 10,
                }}
              />
            ))}
            <Scatter
              dataKey="avgHeartRate"
              fill="var(--color-avgHeartRate)"
              isAnimationActive={false}
            />
            <Line
              dataKey="trend"
              type="monotone"
              stroke="var(--color-trend)"
              strokeWidth={2}
              dot={false}
              isAnimationActive={false}
            />
          </ComposedChart>
        </ChartContainer>
      )}
    </SectionCard>
  );
}
