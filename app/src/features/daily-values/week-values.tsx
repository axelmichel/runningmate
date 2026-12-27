import type { DailyKind } from "@/bindings/DailyKind";
import type { WeekMeasure } from "@/bindings/WeekMeasure";
import type { WeekView } from "@/bindings/WeekView";
import { longDay } from "@/features/calendar/period-texts";
import { SectionHead } from "@/features/calendar/section";
import { weekdayNames } from "@/features/training/training-math";
import { t } from "@/i18n";
import { formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";

import { MEASURE_ROW } from "./day-measures";
import { Legend, Measure } from "./parts";
import { changeText, kindName, rounded, stepsSpoken, thousands } from "./value-texts";

/** The height of the bar for `steps` when `top` are the highest, in pixels. */
const barOf = (steps: number, top: number) => (top <= 0 ? 6 : 6 + (steps / top) * 114);

function Total({ value, name }: { value: number; name: string }) {
  return (
    <span>
      <span className="text-[15px] font-semibold text-foreground tabular-nums">
        {formatNumber(value)}
      </span>{" "}
      {name}
    </span>
  );
}

/** The steps of each day of a week, split into everyday and training, with the usual ones. */
export function WeekSteps({ view, today }: { view: WeekView; today: string }) {
  const { days, usualSteps, averageSteps, totalSteps } = view;
  const names = weekdayNames();
  const top = Math.max(0, usualSteps ?? 0, ...days.map(({ steps }) => steps ?? 0));
  const known = days.filter(({ steps }) => steps !== null);
  return (
    <div className="grid gap-2">
      <div className="relative grid grid-cols-7 gap-1">
        {usualSteps !== null && (
          <span
            aria-hidden
            className="absolute inset-x-0 border-t-[1.5px] border-dashed border-muted-foreground"
            style={{ top: 142 - barOf(usualSteps, top) }}
          />
        )}
        {days.map(({ day, steps, training }, i) => (
          <div
            key={day}
            role="img"
            aria-label={[
              longDay(day),
              ...(steps === null ? [] : [stepsSpoken(steps, training)]),
            ].join(", ")}
            className="relative grid justify-items-center gap-1.5"
          >
            <span className="flex h-[142px] flex-col items-center justify-end gap-[5px]">
              {steps !== null && (
                <span className="bg-card px-[3px] text-xs font-semibold tabular-nums">
                  {thousands(steps)}
                </span>
              )}
              <span
                className={cn(
                  "w-[30px] overflow-hidden rounded-[9px]",
                  // Not called everyday before it is known.
                  steps === null
                    ? "bg-border"
                    : training === null
                      ? "bg-(--usual-steps)"
                      : "bg-primary",
                )}
                style={{ height: steps === null ? 4 : barOf(steps, top) }}
              >
                {!!steps && training !== null && (
                  <span
                    className="block bg-(--sport-running)"
                    style={{ height: `${(training / steps) * 100}%` }}
                  />
                )}
              </span>
            </span>
            <span className="text-xs text-muted-foreground">{names[i]}</span>
            <span
              className={cn(
                "flex size-8 items-center justify-center rounded-full text-sm tabular-nums",
                day === today && "border-2 border-primary",
              )}
            >
              {Number(day.slice(8))}
            </span>
          </div>
        ))}
      </div>
      {totalSteps !== null && (
        <>
          <Legend
            entries={[
              ...(known.some(({ training }) => training !== null)
                ? [
                    { label: t("Everyday"), color: "var(--primary)" },
                    { label: t("Training"), color: "var(--sport-running)" },
                  ]
                : []),
              ...(known.some(({ training }) => training === null)
                ? [{ label: kindName("steps"), color: "var(--usual-steps)" }]
                : []),
              ...(usualSteps === null
                ? []
                : [
                    {
                      label: t("usual {{value}}", { value: rounded(usualSteps, 100) }),
                      color: "var(--muted-foreground)",
                      dashed: true,
                    },
                  ]),
            ]}
          />
          <div className="mt-1 flex flex-wrap justify-between gap-2 border-t pt-3 text-[13px] text-muted-foreground">
            {/* Not on a Monday that isn't over. */}
            {averageSteps !== null && <Total value={averageSteps} name={t("steps on average")} />}
            <Total value={totalSteps} name={t("in total")} />
          </div>
        </>
      )}
    </div>
  );
}

const LINE = { width: 126, height: 40 };

/** The values of the days of a week over the usual range. */
function WeekLine({ values, usual }: Pick<WeekMeasure, "values" | "usual">) {
  const known = [
    ...values.filter((value) => value !== null),
    ...(usual ? Object.values(usual) : []),
  ];
  const lowest = Math.min(...known);
  const highest = Math.max(...known);
  const beside = highest > lowest ? (highest - lowest) * 0.2 : 1;
  const y = (value: number) =>
    LINE.height * (1 - (value - lowest + beside) / (highest - lowest + 2 * beside));
  const points = values.flatMap((value, i) =>
    value === null ? [] : [{ x: 4 + (i * (LINE.width - 8)) / (values.length - 1), y: y(value) }],
  );
  return (
    <svg aria-hidden {...LINE} className="shrink-0">
      {usual && (
        <rect
          width={LINE.width}
          y={y(usual.high) - 0.5}
          // Also seen if it is one single value.
          height={y(usual.low) - y(usual.high) + 1}
          fill="var(--usual-range)"
          fillOpacity={0.65}
        />
      )}
      <polyline
        points={points.map((point) => `${point.x},${point.y}`).join(" ")}
        fill="none"
        stroke="var(--primary)"
        strokeWidth={2}
        strokeLinejoin="round"
      />
      {points.map((point) => (
        <circle key={point.x} cx={point.x} cy={point.y} r={3} fill="var(--primary)" />
      ))}
    </svg>
  );
}

/** The average of each measured value in a week, its days, and the change to the week before. */
export function WeekMeasures({
  measures,
  picked,
  onPick,
}: {
  measures: WeekMeasure[];
  /** The one the trend shows. */
  picked: DailyKind;
  onPick: (kind: DailyKind) => void;
}) {
  if (measures.length === 0) return null;
  return (
    <section className="grid gap-2">
      <SectionHead title={t("Measurements")}>
        <span className="text-[13px] text-muted-foreground">
          {t("Average, against the week before")}
        </span>
      </SectionHead>
      {measures.map(({ kind, average, change, values, usual }) => (
        <button
          key={kind}
          type="button"
          aria-pressed={kind === picked}
          className={cn(MEASURE_ROW, "flex items-center gap-3 py-3")}
          onClick={() => onPick(kind)}
        >
          <span className="min-w-0 flex-1">
            <span className="block text-[13px] leading-[18px] text-muted-foreground">
              {kindName(kind)}
            </span>
            <Measure kind={kind} value={average} className="text-lg leading-[23px]" />
          </span>
          <WeekLine values={values} usual={usual} />
          <span className="w-[62px] shrink-0 text-right text-sm font-medium whitespace-nowrap tabular-nums">
            {change !== null && changeText(kind, change)}
          </span>
        </button>
      ))}
    </section>
  );
}
