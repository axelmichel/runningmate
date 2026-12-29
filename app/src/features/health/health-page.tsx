import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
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

import type { CardioFitness } from "@/bindings/CardioFitness";
import type { Vo2maxSource } from "@/bindings/Vo2maxSource";
import type { FitnessDay } from "@/bindings/FitnessDay";
import type { HealthHeartPoint } from "@/bindings/HealthHeartPoint";
import type { HealthReport } from "@/bindings/HealthReport";
import { Choices } from "@/components/choice";
import { PageBody, WideColumns } from "@/components/page";
import { StatCard } from "@/components/stat-card";
import {
  ChartContainer,
  ChartLegend,
  ChartLegendContent,
  ChartTooltip,
  ChartTooltipContent,
  type ChartConfig,
} from "@/components/ui/chart";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import type { RangeInput } from "@/features/connectors/range";
import { SectionCard } from "@/features/detail/section-card";
import { ZoneBars } from "@/features/detail/zone-bars";
import { t, tk } from "@/i18n";
import { api } from "@/lib/api";
import { formatDate, formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import {
  DEFAULT_MONTHS,
  PRESET_MONTHS,
  lastMonths,
  periodBounds,
  periodDays,
  type Preset,
} from "./period";
import { ScaleBar } from "./scale-bar";
import {
  CARDIO_LEVELS,
  FORM_SCALE,
  cardioScale,
  changeOf,
  formPercent,
  segmentOf,
  shareOf,
} from "./scales";

const fitnessConfig = () =>
  ({
    fitness: { label: t("Fitness"), color: "var(--primary)" },
    fatigue: { label: t("Fatigue"), color: "var(--fatigue)" },
    form: { label: t("Form"), color: "#8f8f8f" },
  }) satisfies ChartConfig;

const heartConfig = () =>
  ({
    Running: { label: t("Runs"), color: "var(--sport-running)" },
    Cycling: { label: t("Rides"), color: "var(--sport-cycling)" },
    Walking: { label: t("Walks"), color: "var(--sport-walking)" },
    // Neutral, so it doesn't read as a fourth sport.
    trend: { label: t("Trend"), color: "var(--muted-foreground)" },
  }) satisfies ChartConfig;

const TYPES = ["Running", "Cycling", "Walking"] as const;

const NOTE = "text-[13px] leading-[19px] text-muted-foreground";

/** Day string ("YYYY-MM-DD", UTC) as a Unix timestamp for the date formatter. */
const dayTimestamp = (day: string) => Date.parse(`${day}T12:00:00Z`) / 1000;
const formatDay = (day: string) => formatDate(dayTimestamp(day));

/** The last months, or with `custom` a first and last day of its own. */
function PeriodPicker({
  preset,
  range,
  onPreset,
  onRange,
}: {
  preset: Preset;
  range: RangeInput;
  onPreset: (preset: Preset) => void;
  onRange: (range: RangeInput) => void;
}) {
  return (
    <div className="flex flex-wrap items-center gap-x-6 gap-y-3">
      <Choices<Preset>
        label={t("Period")}
        options={[
          ...PRESET_MONTHS.map((months) => ({
            value: months,
            label: months === 12 ? t("1 year") : t("{{count}} month", { count: months }),
          })),
          { value: "custom", label: t("Custom period") },
        ]}
        value={preset}
        onChange={onPreset}
      />
      {preset === "custom" && (
        <div className="flex items-center gap-4">
          {(["from", "to"] as const).map((key) => (
            <div key={key} className="flex items-center gap-2">
              <Label htmlFor={`health-${key}`} className="text-sm font-normal">
                {key === "from" ? t("From") : t("To")}
              </Label>
              <Input
                id={`health-${key}`}
                type="date"
                className="h-10 w-40 rounded-[13px] bg-card px-3"
                value={range[key]}
                min={key === "to" ? range.from : undefined}
                max={key === "from" ? range.to : undefined}
                onChange={(event) => onRange({ ...range, [key]: event.target.value })}
              />
            </div>
          ))}
        </div>
      )}
    </div>
  );
}

/** A figure that a card is about, with its unit. */
function Figure({ value, unit }: { value: string; unit: string }) {
  return (
    <p className="text-[30px] leading-9 font-semibold tabular-nums">
      {value} <span className="text-[15px] font-medium">{unit}</span>
    </p>
  );
}

/** Where the VO2max comes from; all of it goes by the end of the period, not by its length. */
const VO2MAX_SOURCES: Record<Vo2maxSource, string> = {
  measured: tk(
    "Apple Health & Garmin: the mean of their latest values, at most 90 days old at the end of the period.",
  ),
  appleHealth: tk("Apple Health: the latest value, at most 90 days old at the end of the period."),
  garmin: tk("Garmin: the latest value, at most 90 days old at the end of the period."),
  heartRate: tk(
    "Estimated from heart rate: your runs from 3 km in the 90 days up to the end of the period. Nothing was measured in that time.",
  ),
  profile: tk(
    "From your user settings: in the 90 days up to the end of the period nothing was measured, and no run allows an estimate.",
  ),
};

/** VO2max against people of the same age group and sex (Cooper Institute norms). */
function CardioCard({ cardio }: { cardio: CardioFitness }) {
  const { vo2max, source, rating } = cardio;
  return (
    <SectionCard
      title={t("Cardio fitness (VO2max)")}
      aside={rating && t("{{level}} for your age", { level: t(CARDIO_LEVELS[rating.level]) })}
    >
      {vo2max === null ? (
        <p className={NOTE}>
          {t(
            "Neither Apple Health nor Garmin has a value from the 90 days up to the end of the period. An estimate needs a run of 3 km or more with heart rate, at a steady effort.",
          )}
        </p>
      ) : (
        <>
          <Figure value={formatNumber(vo2max, 1)} unit="ml/kg/min" />
          {rating && <ScaleBar scale={cardioScale(rating.bounds)} value={vo2max} />}
          <p className={NOTE}>{source && t(VO2MAX_SOURCES[source])}</p>
          {rating ? (
            // Age group and sex are personal; blurred in privacy mode.
            <p data-private className={NOTE}>
              {rating.gender === "female"
                ? t(
                    "Compared with women aged {{from}}–{{to}} (Cooper Institute norms, as used by Garmin).",
                    { from: rating.ageGroup, to: rating.ageGroup + 9 },
                  )
                : t(
                    "Compared with men aged {{from}}–{{to}} (Cooper Institute norms, as used by Garmin).",
                    { from: rating.ageGroup, to: rating.ageGroup + 9 },
                  )}
            </p>
          ) : (
            <p className={NOTE}>
              {t(
                "Add your birthday and sex in the user settings to compare with people of your age.",
              )}
            </p>
          )}
        </>
      )}
    </SectionCard>
  );
}

/** Form of the last day as a share of fitness, in the training zones of TrainingPeaks and intervals.icu. */
function FormCard({ latest }: { latest: FitnessDay | undefined }) {
  const percent = latest ? formPercent(latest.form, latest.fitness) : null;
  const zone = percent === null ? null : segmentOf(FORM_SCALE, percent);
  return (
    <SectionCard title={t("Form")} aside={zone && t(zone.label)}>
      {percent === null || !zone || !latest ? (
        <p className={NOTE}>{t("No activity with heart rate up to the end of this period.")}</p>
      ) : (
        <>
          <Figure value={`${formatNumber(percent)} %`} unit={t("of your fitness")} />
          <ScaleBar scale={FORM_SCALE} value={percent} />
          {zone.description && <p className={NOTE}>{t(zone.description)}</p>}
          <p className={NOTE}>
            {t("Form is fitness minus fatigue, on {{date}}.", { date: formatDay(latest.day) })}
          </p>
        </>
      )}
    </SectionCard>
  );
}

const LINES = ["fitness", "fatigue", "form"] as const;

/** Fitness and fatigue as lines with the form as bars below, each named with its last value. */
function TrendCard({ fitness, days }: { fitness: FitnessDay[]; days: number | null }) {
  const latest = fitness.at(-1);
  const config = fitnessConfig();
  const tooltip = (
    <ChartTooltip
      content={
        <ChartTooltipContent labelFormatter={(_, p) => formatDay(String(p?.[0]?.payload?.day))} />
      }
    />
  );
  return (
    <SectionCard
      title={t("Fitness trend")}
      aside={days !== null && t("{{count}} day", { count: days })}
    >
      {!latest ? (
        <p className={NOTE}>{t("No activity with heart rate up to the end of this period.")}</p>
      ) : (
        <>
          <div className="flex gap-2.5">
            {LINES.map((key) => (
              <div key={key} className="min-w-0 flex-1">
                <div className="flex items-center gap-1.5 text-[13px] leading-[18px] text-muted-foreground">
                  <svg aria-hidden width="16" height="4" className="shrink-0">
                    <path
                      d="M1 2H15"
                      stroke={config[key].color}
                      strokeWidth={3}
                      strokeDasharray={key === "fatigue" ? "4 5" : undefined}
                    />
                  </svg>
                  {config[key].label}
                </div>
                <div className="text-xl leading-[25px] font-semibold tabular-nums">
                  {formatNumber(latest[key])}
                </div>
              </div>
            ))}
          </div>
          <div>
            <ChartContainer config={config} className="aspect-auto h-28 w-full">
              <LineChart data={fitness} syncId="fitness" margin={{ top: 4, bottom: 4 }}>
                <CartesianGrid vertical={false} />
                <XAxis dataKey="day" hide />
                <YAxis hide domain={["auto", "auto"]} />
                {tooltip}
                {(["fatigue", "fitness"] as const).map((key) => (
                  <Line
                    key={key}
                    dataKey={key}
                    type="monotone"
                    stroke={`var(--color-${key})`}
                    strokeWidth={key === "fitness" ? 2.5 : 2}
                    strokeDasharray={key === "fatigue" ? "4 4" : undefined}
                    dot={false}
                    isAnimationActive={false}
                  />
                ))}
              </LineChart>
            </ChartContainer>
            <ChartContainer config={config} className="aspect-auto h-20 w-full">
              <BarChart data={fitness} syncId="fitness" margin={{ top: 4, bottom: 0 }}>
                <XAxis
                  dataKey="day"
                  tickLine={false}
                  axisLine={false}
                  minTickGap={40}
                  tickFormatter={formatDay}
                />
                <YAxis hide />
                {tooltip}
                <ReferenceLine y={0} stroke="var(--border)" />
                <Bar dataKey="form" fill="var(--color-form)" isAnimationActive={false} />
              </BarChart>
            </ChartContainer>
          </div>
          <p className={cn(NOTE, "border-t pt-3")}>
            {t(
              "Fitness is your training load averaged over about six weeks, fatigue over about one week; form is the difference. The load comes from the heart rate of your activities, whatever the sport: compare the values over time, not with other apps.",
            )}
          </p>
        </>
      )}
    </SectionCard>
  );
}

function HeartRateCard({
  points,
  references,
}: {
  points: HealthHeartPoint[];
  references: HealthReport["references"];
}) {
  // One scatter series per activity type, keyed by the type so each gets its colour and label.
  const series = TYPES.map((type) => ({
    type,
    data: points
      .filter((p) => p.viewMode === type)
      .map((p) => ({ date: p.date, [type]: p.avgHeartRate })),
  })).filter((s) => s.data.length > 0);
  // The upper ends of zones 1 and 3, where zones 2 and 4 begin.
  const lines = references?.slice(0, 2);
  return (
    <SectionCard
      title={t("Average heart rate per activity")}
      aside={lines && points.length > 0 && t("Lines: zone 2 and zone 4")}
    >
      {points.length === 0 ? (
        <p className={NOTE}>{t("No heart-rate data in this period.")}</p>
      ) : (
        <ChartContainer config={heartConfig()} className="aspect-auto h-56 w-full">
          <ComposedChart data={points}>
            <CartesianGrid vertical={false} />
            <XAxis
              dataKey="date"
              type="number"
              domain={["dataMin", "dataMax"]}
              padding={{ left: 8, right: 8 }}
              tickFormatter={(v: number) => formatDate(v)}
              tickLine={false}
              axisLine={false}
              minTickGap={40}
            />
            <YAxis
              width={40}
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
            <ChartLegend content={<ChartLegendContent />} />
            {lines?.map((bpm) => (
              <ReferenceLine
                key={bpm}
                y={bpm}
                stroke="var(--muted-foreground)"
                strokeDasharray="4 5"
                label={{ value: bpm, position: "insideTopLeft", fontSize: 11 }}
              />
            ))}
            {series.map(({ type, data }) => (
              <Scatter
                key={type}
                name={type}
                data={data}
                dataKey={type}
                fill={`var(--color-${type})`}
                isAnimationActive={false}
              />
            ))}
            <Line
              dataKey="trend"
              type="monotone"
              stroke="var(--color-trend)"
              strokeWidth={2.5}
              strokeOpacity={0.6}
              dot={false}
              isAnimationActive={false}
            />
          </ComposedChart>
        </ChartContainer>
      )}
    </SectionCard>
  );
}

/** Fitness and heart rate over a chosen period (the last three months by default). */
export function HealthPage() {
  const [preset, setPreset] = useState<Preset>(DEFAULT_MONTHS);
  // Kept when it isn't used, and the period shown before it is chosen for the first time.
  const [custom, setCustom] = useState<RangeInput | null>(null);
  const range = preset === "custom" ? custom! : lastMonths(preset);
  const bounds = periodBounds(range);
  const { data: report, error } = useQuery({
    queryKey: ["health", bounds?.from, bounds?.to],
    queryFn: () => api.healthReport(bounds!.from, bounds!.to),
    enabled: bounds !== null,
    placeholderData: (previous) => previous,
  });
  // Hardly anyone knows what the load numbers mean, so fitness is shown against the personal best
  // and form against fitness.
  const latest = report?.fitness.at(-1);
  const first = report?.fitness.at(0);
  const peak = report?.fitnessPeak ?? null;
  const fitnessShare = latest && peak ? shareOf(latest.fitness, peak.fitness) : null;
  const fitnessChange =
    latest && first && first !== latest ? changeOf(first.fitness, latest.fitness) : null;
  const formShare = latest ? formPercent(latest.form, latest.fitness) : null;
  const heart = report?.heartRate ?? [];
  const averageHeartRate = heart.length
    ? heart.reduce((sum, p) => sum + p.avgHeartRate, 0) / heart.length
    : null;

  return (
    <PageBody>
      <PeriodPicker
        preset={preset}
        range={range}
        onPreset={(next) => {
          if (next === "custom") setCustom(custom ?? range);
          setPreset(next);
        }}
        onRange={setCustom}
      />
      {!bounds && (
        <p className="text-sm text-destructive">
          {t("Enter a first and a last day, the first one not after the last.")}
        </p>
      )}
      {error && <p className="text-sm break-words text-destructive">{String(error)}</p>}
      <div className={cn("grid grid-cols-4 gap-3.5", !bounds && "opacity-60")}>
        <StatCard
          label={t("Activities")}
          value={formatNumber(report?.activities)}
          hint={t("{{count}} with heart rate", { count: heart.length })}
        />
        <StatCard
          label={t("Average heart rate")}
          value={formatNumber(averageHeartRate)}
          hint={t("bpm", { context: "daily" })}
        />
        <StatCard
          label={t("Fitness")}
          value={fitnessShare === null ? "–" : `${formatNumber(fitnessShare)} %`}
          hint={
            peak && fitnessShare !== null
              ? [
                  t("of your best ({{date}})", { date: formatDay(peak.day) }),
                  fitnessChange !== null &&
                    `${fitnessChange >= 0 ? "+" : ""}${formatNumber(fitnessChange)} %`,
                ]
                  .filter(Boolean)
                  .join(" · ")
              : undefined
          }
        />
        <StatCard
          label={t("Form")}
          value={formShare === null ? "–" : `${formatNumber(formShare)} %`}
          hint={formShare === null ? undefined : t(segmentOf(FORM_SCALE, formShare).label)}
        />
      </div>
      <WideColumns
        wide={
          <>
            {report && <CardioCard cardio={report.cardio} />}
            <HeartRateCard points={heart} references={report?.references ?? null} />
            {report && (
              <SectionCard title={t("Time in zones")}>
                {report.zones ? (
                  <ZoneBars zones={report.zones} />
                ) : (
                  <p className={NOTE}>
                    {t("Set your heart-rate zones in the user settings to see this.")}
                  </p>
                )}
              </SectionCard>
            )}
          </>
        }
        side={
          <>
            {report && <FormCard latest={latest} />}
            <TrendCard fitness={report?.fitness ?? []} days={bounds && periodDays(range)} />
          </>
        }
      />
    </PageBody>
  );
}
