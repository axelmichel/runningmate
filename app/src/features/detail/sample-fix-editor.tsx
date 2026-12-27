import { useMemo, useRef, useState } from "react";
import { CartesianGrid, Line, LineChart, ReferenceArea, XAxis, YAxis } from "recharts";

import type { FixSource } from "@/bindings/FixSource";
import type { SampleOp } from "@/bindings/SampleOp";
import { Choices } from "@/components/choice";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import {
  ChartContainer,
  ChartTooltip,
  ChartTooltipContent,
  type ChartConfig,
} from "@/components/ui/chart";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { t, tk } from "@/i18n";
import { formatNumber } from "@/lib/format";

import { FixesCard, ProblemsCard } from "./fix-cards";
import { cumulativeMetres, stretchText } from "./fix-math";
import {
  detectHeartRateIssues,
  detectStepsIssues,
  estimateStretch,
  previewSampleEdits,
  valueOf,
  type SampleChannel,
  type SampleEdit,
  type SampleIssue,
  type SampleIssueKind,
} from "./sample-fix-math";
import { SectionCard } from "./section-card";
import { useUnsavedChanges } from "./use-unsaved-guard";

/** The chart draws at most this many points; selections still resolve to single samples. */
const MAX_POINTS = 2000;

const ISSUE_LABELS: Record<SampleIssueKind, string> = {
  missing: tk("No values recorded"),
  dropout: tk("Dropout"),
  outlier: tk("Implausible values"),
  startArtifact: tk("Implausible start"),
};

/** Plot area inside the chart: the y-axis on the left, the margin on the right (px). */
const Y_AXIS_WIDTH = 44;
const MARGIN_RIGHT = 12;

const UNITS: Record<SampleChannel, string> = { heartRate: tk("bpm"), steps: tk("spm") };

type Point = {
  i: number;
  km: number;
  /** With the fixes. */
  value: number | null;
  /** Of a fixed stretch only: what was recorded, and what it is now. */
  original: number | null;
  edited: number | null;
};

/** How a stretch is fixed. */
type Way = "estimate" | "interpolate" | "set" | "offset";

const NOTE = "text-[13px] leading-[19px] text-muted-foreground";
const FIELD = "h-11 rounded-[13px] px-3";

function average(values: (number | null)[]): number | null {
  const valid = values.filter((v): v is number => v !== null);
  return valid.length ? valid.reduce((a, b) => a + b, 0) / valid.length : null;
}

/**
 * Corrects the heart rate or steps of stretches: drag over the chart (or pick a detected
 * problem) to select one, then estimate it, interpolate it, set it to a value or shift it. `onSave` gets
 * all corrections; the backend applies them to the track and recomputes the activity.
 */
export function SampleFixEditor({
  source,
  channel,
  saving,
  onSave,
  extraActions,
}: {
  source: FixSource;
  channel: SampleChannel;
  saving: boolean;
  /** Saves the corrections; a promise that fails when they couldn't be saved. */
  onSave: (edits: SampleEdit[]) => Promise<unknown>;
  /** Below Save, such as resetting to the original. */
  extraActions?: React.ReactNode;
}) {
  const { samples } = source;
  const unit = t(UNITS[channel]);
  const [edits, setEdits] = useState<SampleEdit[]>([]);
  /** Selected samples, both included. */
  const [range, setRange] = useState<[number, number] | null>(null);
  const [dragFrom, setDragFrom] = useState<number | null>(null);
  const [way, setWay] = useState<Way>("estimate");
  const [setValue, setSetValue] = useState("");
  const [offset, setOffset] = useState("");

  useUnsavedChanges(edits.length > 0, () => onSave(edits));

  const km = useMemo(() => cumulativeMetres(samples).map((m) => m / 1000), [samples]);
  const preview = useMemo(() => previewSampleEdits(samples, edits), [samples, edits]);
  const issues = useMemo(
    () => (channel === "heartRate" ? detectHeartRateIssues(samples) : detectStepsIssues(samples)),
    [samples, channel],
  );
  const data = useMemo<Point[]>(() => {
    const stride = Math.max(1, Math.ceil(samples.length / MAX_POINTS));
    const points: Point[] = [];
    for (let i = 0; i < samples.length; i += stride) {
      const { time } = samples[i];
      const isFixed = edits.some(({ from, to }) => time >= from && time <= to);
      const value = valueOf(preview[i], channel);
      points.push({
        i,
        km: km[i],
        value,
        original: isFixed ? valueOf(samples[i], channel) : null,
        edited: isFixed ? value : null,
      });
    }
    return points;
  }, [samples, preview, edits, km, channel]);
  const hasValues = samples.some((s) => valueOf(s, channel) !== null);

  // Selecting goes by the pointer's position along the axis, so stretches without any values
  // (nothing drawn there) can be selected too.
  const plot = useRef<HTMLDivElement>(null);
  const sampleAt = (clientX: number) => {
    const box = plot.current?.getBoundingClientRect();
    if (!box || samples.length === 0) return 0;
    const left = box.left + Y_AXIS_WIDTH;
    const share = Math.min(1, Math.max(0, (clientX - left) / (box.right - MARGIN_RIGHT - left)));
    const target = km[0] + share * (km[km.length - 1] - km[0]);
    let lo = 0;
    let hi = km.length - 1;
    while (lo < hi) {
      const mid = (lo + hi) >> 1;
      if (km[mid] < target) lo = mid + 1;
      else hi = mid;
    }
    return lo > 0 && target - km[lo - 1] < km[lo] - target ? lo - 1 : lo;
  };
  const sorted = (a: number, b: number): [number, number] => (a <= b ? [a, b] : [b, a]);
  const select = (issue: SampleIssue) => setRange([issue.start, issue.end]);
  const addEdit = () => {
    if (!range || !op) return;
    setEdits([...edits, { channel, from: samples[range[0]].time, to: samples[range[1]].time, op }]);
    setRange(null);
  };
  const nearest = (value: number) => {
    let best = 0;
    km.forEach((k, i) => {
      if (Math.abs(k - value) < Math.abs(km[best] - value)) best = i;
    });
    return best;
  };
  const kmOf = (time: number) =>
    km[
      Math.max(
        0,
        samples.findIndex((s) => s.time >= time),
      )
    ] ?? 0;
  // The estimate from the pace for the selected stretch, if the rest of the activity tells enough.
  const estimate = useMemo(
    () => (range ? estimateStretch(preview, channel, range[0], range[1]) : null),
    [preview, channel, range],
  );
  /** The fix as it is chosen; `null` while it can't be made. */
  const op = ((): SampleOp | null => {
    switch (way) {
      case "estimate":
        return estimate && { kind: "values", values: estimate };
      case "interpolate":
        return { kind: "interpolate" };
      case "set":
        return Number(setValue) > 0 ? { kind: "set", value: Number(setValue) } : null;
      case "offset":
        return Number(offset) ? { kind: "offset", value: Number(offset) } : null;
    }
  })();
  const opLabel = (op: SampleOp) =>
    op.kind === "interpolate"
      ? t("Interpolated")
      : op.kind === "values"
        ? t("Estimated from the pace")
        : op.kind === "set"
          ? t("Set to {{value}}", { value: `${formatNumber(op.value)} ${unit}` })
          : t("Shifted by {{value}}", {
              value: `${op.value > 0 ? "+" : ""}${formatNumber(op.value)} ${unit}`,
            });
  const before = average(samples.map((s) => valueOf(s, channel)));
  const after = average(preview.map((s) => valueOf(s, channel)));
  const selectionAverage = range
    ? average(preview.slice(range[0], range[1] + 1).map((s) => valueOf(s, channel)))
    : null;
  const amount = (value: number | null) =>
    value === null ? "–" : `${formatNumber(value)} ${unit}`;
  const config = {
    value: { label: edits.length > 0 ? t("After the fixes") : t("Recorded") },
    original: { label: t("Recorded") },
  };
  const legend = [
    { label: t("Recorded"), color: "bg-(--problem)" },
    ...(edits.length > 0 ? [{ label: t("After the fixes"), color: "bg-(--selection)" }] : []),
  ];
  const bound = (which: 0 | 1, id: string, label: string) =>
    range && (
      <div className="grid gap-[7px]">
        <Label htmlFor={id} className="gap-1">
          {label}
          <span className="font-normal text-muted-foreground">km</span>
        </Label>
        <Input
          id={id}
          type="number"
          step="0.01"
          min={0}
          className={FIELD}
          // Applied on leaving the field, so typing isn't snapped to a sample midway.
          key={range[which]}
          defaultValue={km[range[which]].toFixed(2)}
          onBlur={(event) =>
            setRange(sorted(nearest(Number(event.target.value)), range[which === 0 ? 1 : 0]))
          }
          onKeyDown={(event) => {
            if (event.key === "Enter") event.currentTarget.blur();
          }}
        />
      </div>
    );

  return (
    <div className="grid grid-cols-[minmax(0,1fr)_358px] items-start gap-x-6">
      <div className="sticky top-0 grid gap-3.5 select-none">
        <Card className="gap-2 rounded-[18px] px-4 pt-3.5 pb-3">
          <div className="flex justify-between gap-4 text-[13px] text-muted-foreground">
            <span>{unit}</span>
            <span className="flex gap-3.5">
              {legend.map(({ label, color }) => (
                <span key={label} className="flex items-center gap-1.5">
                  <span aria-hidden className={`size-2.5 rounded-[3px] ${color}`} />
                  {label}
                </span>
              ))}
            </span>
          </div>
          <div
            ref={plot}
            className="flex h-[min(440px,calc(100vh-20rem))] cursor-crosshair touch-none"
            onPointerDown={(event) => {
              if (event.button !== 0) return;
              event.currentTarget.setPointerCapture(event.pointerId);
              const i = sampleAt(event.clientX);
              setDragFrom(i);
              setRange([i, i]);
            }}
            onPointerMove={(event) => {
              if (dragFrom !== null) setRange(sorted(dragFrom, sampleAt(event.clientX)));
            }}
            onPointerUp={() => {
              setDragFrom(null);
              if (range && range[0] === range[1]) setRange(null);
            }}
          >
            <ChartContainer
              config={config satisfies ChartConfig}
              className="aspect-auto min-h-0 w-full flex-1"
            >
              <LineChart data={data} margin={{ top: 8, right: MARGIN_RIGHT, bottom: 0, left: 0 }}>
                <CartesianGrid vertical={false} />
                <XAxis
                  dataKey="km"
                  type="number"
                  domain={["dataMin", "dataMax"]}
                  tickFormatter={(v: number) => `${formatNumber(v, 1)} km`}
                  tickLine={false}
                  axisLine={false}
                />
                <YAxis
                  width={Y_AXIS_WIDTH}
                  tickLine={false}
                  axisLine={false}
                  domain={["dataMin - 5", "dataMax + 5"]}
                  tickFormatter={(v: number) => formatNumber(v)}
                />
                <ChartTooltip
                  content={
                    <ChartTooltipContent
                      labelFormatter={(_, payload) =>
                        `${formatNumber((payload?.[0]?.payload as Point | undefined)?.km, 2)} km`
                      }
                    />
                  }
                />
                {range && (
                  <ReferenceArea
                    x1={km[range[0]]}
                    x2={km[range[1]]}
                    fill="var(--selection)"
                    fillOpacity={0.13}
                    stroke="var(--selection)"
                  />
                )}
                <Line
                  dataKey="value"
                  type="linear"
                  stroke="var(--problem)"
                  dot={false}
                  strokeWidth={2}
                  connectNulls
                  isAnimationActive={false}
                />
                <Line
                  dataKey="original"
                  type="linear"
                  stroke="var(--problem)"
                  strokeDasharray="3 4"
                  dot={false}
                  strokeWidth={2}
                  isAnimationActive={false}
                />
                {/* Over the line with the fixes, where they are. */}
                <Line
                  dataKey="edited"
                  type="linear"
                  stroke="var(--selection)"
                  dot={false}
                  strokeWidth={3}
                  tooltipType="none"
                  isAnimationActive={false}
                />
              </LineChart>
            </ChartContainer>
          </div>
        </Card>
        <p className={NOTE}>
          {hasValues
            ? t("Drag over the chart to select a stretch, also where nothing was recorded.")
            : t("This activity has no values recorded here.")}
        </p>
      </div>

      <div className="grid gap-3.5">
        <ProblemsCard
          none={t("No problems found.")}
          problems={issues.map((issue) => ({
            label: t(ISSUE_LABELS[issue.kind]),
            detail: stretchText(km[issue.start], km[issue.end], 2),
            isSelected: range?.[0] === issue.start && range[1] === issue.end,
            onSelect: () => select(issue),
          }))}
        />
        {range && (
          <SectionCard title={t("Selected stretch")}>
            <div className="grid grid-cols-2 gap-2.5">
              {bound(0, "fix-from", t("From"))}
              {bound(1, "fix-to", t("To"))}
            </div>
            {selectionAverage !== null && (
              <p className="text-sm tabular-nums">
                {t("Average {{value}}", { value: amount(selectionAverage) })}
              </p>
            )}
            <Choices
              label={t("How to fix it")}
              options={[
                { value: "estimate", label: t("Estimate from the pace") },
                { value: "interpolate", label: t("Interpolate") },
                { value: "set", label: t("Set a fixed value") },
                { value: "offset", label: t("Shift") },
              ]}
              value={way}
              onChange={setWay}
            />
            {way === "estimate" && (
              <p className={NOTE}>
                {estimate
                  ? t("From your pace, the way the rest of the activity follows it")
                  : t("Not enough recorded values in the rest of the activity")}
              </p>
            )}
            {way === "set" && (
              <Input
                type="number"
                min={0}
                placeholder={unit}
                aria-label={t("Value")}
                className={FIELD}
                value={setValue}
                onChange={(e) => setSetValue(e.target.value)}
              />
            )}
            {way === "offset" && (
              <Input
                type="number"
                placeholder={`± ${unit}`}
                aria-label={t("Offset")}
                className={FIELD}
                value={offset}
                onChange={(e) => setOffset(e.target.value)}
              />
            )}
            <Button size="xl" disabled={!op} onClick={addEdit}>
              {t("Apply")}
            </Button>
            <Button size="xl" variant="ghost" onClick={() => setRange(null)}>
              {t("Cancel")}
            </Button>
          </SectionCard>
        )}
        <FixesCard
          fixes={edits.map((edit) => ({
            label: opLabel(edit.op),
            detail: stretchText(kmOf(edit.from), kmOf(edit.to), 2),
          }))}
          onRemove={(index) => setEdits(edits.filter((_, i) => i !== index))}
          recorded={amount(before)}
          after={amount(after)}
          isSaving={saving}
          onSave={() => void onSave(edits).catch(() => {})}
        >
          {extraActions}
        </FixesCard>
      </div>
    </div>
  );
}
