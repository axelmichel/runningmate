import { useState } from "react";

import type { DailyKind } from "@/bindings/DailyKind";
import type { Measured } from "@/bindings/Measured";
import type { MonthView } from "@/bindings/MonthView";
import { Card } from "@/components/ui/card";
import { isIn, weeksOf, type Period } from "@/features/calendar/period";
import { dayTitle, longDay } from "@/features/calendar/period-texts";
import { weekdayNames } from "@/features/training/training-math";
import { t } from "@/i18n";
import { cn } from "@/lib/utils";

import { DayFill, Measure } from "./parts";
import { averageIn, changeText, kindName, measure, measureWithUnit } from "./value-texts";

/** A month with one kind of value: each day filled by it. A click on a day shows its value. */
export function MonthDays({
  month,
  kind,
  view,
  last,
  today,
}: {
  month: Period;
  kind: DailyKind;
  view: MonthView | null | undefined;
  /** The last day anything is known of. */
  last: string;
  today: string;
}) {
  const [picked, setPicked] = useState<string | null>(null);
  const days = new Map(view?.days.map((day) => [day.day, day]));
  // A value can be gone after another sync.
  const own = picked === null ? undefined : days.get(picked);
  return (
    <>
      <div className="grid grid-cols-7 gap-y-1">
        {weekdayNames().map((name) => (
          <span key={name} aria-hidden className="text-center text-xs text-muted-foreground">
            {name}
          </span>
        ))}
        {weeksOf(month)
          .flat()
          .map((day) => {
            const isHere = isIn(month, day);
            const found = isHere ? days.get(day) : undefined;
            const isKnown = isHere && day <= last;
            const cell = (
              <>
                <DayFill
                  fill={found?.fill ?? null}
                  isEmpty={!isKnown}
                  isPicked={!!own && day === picked}
                  isFaded={!!own && day !== picked}
                />
                <span
                  className={cn(
                    "text-xs tabular-nums",
                    !isKnown && "text-muted-foreground",
                    day === today && "font-semibold",
                  )}
                >
                  {Number(day.slice(8))}
                </span>
              </>
            );
            const layout = "flex flex-col items-center gap-[3px]";
            if (!isHere)
              return (
                <span key={day} aria-hidden className={layout}>
                  {cell}
                </span>
              );
            return (
              <button
                key={day}
                type="button"
                disabled={!found}
                aria-pressed={!!own && day === picked}
                aria-current={day === today ? "date" : undefined}
                aria-label={[
                  longDay(day),
                  ...(found ? [`${kindName(kind)} ${measureWithUnit(kind, found.value)}`] : []),
                ].join(", ")}
                className={cn(
                  layout,
                  "rounded-[9px] outline-none focus-visible:ring-3 focus-visible:ring-ring/50",
                )}
                onClick={() => setPicked(day === picked ? null : day)}
              >
                {cell}
              </button>
            );
          })}
      </div>
      {days.size > 0 && (
        <div className="mt-1.5 flex items-baseline justify-between gap-2 border-t pt-3 text-[13px] text-muted-foreground">
          {own ? dayTitle(own.day, today) : averageIn(month.first)}
          <Measure
            kind={kind}
            value={own ? own.value : view?.average}
            className="text-[17px] text-foreground"
          />
        </div>
      )}
    </>
  );
}

/** The highest and the lowest value of a month, and the change to the one before. */
export function MonthTiles({
  kind,
  view: { days, highest, lowest, change },
  today,
}: {
  kind: DailyKind;
  view: MonthView;
  today: string;
}) {
  if (days.length === 0) return null;
  const ofDay = (label: string, measured: Measured | null) => ({
    label,
    value: measured ? measure(kind, measured.value) : "–",
    note: measured ? dayTitle(measured.day, today) : "",
  });
  return (
    <div className="grid grid-cols-3 gap-2">
      {[
        ofDay(t("Highest"), highest),
        ofDay(t("Lowest"), lowest),
        {
          label: t("Change"),
          value: change === null ? "–" : changeText(kind, change),
          note: t("to the month before"),
        },
      ].map(({ label, value, note }) => (
        <Card key={label} className="gap-0 rounded-[16px] px-3 py-3">
          <span className="text-[13px] leading-[18px] text-muted-foreground">{label}</span>
          <span className="text-lg leading-[26px] font-semibold whitespace-nowrap tabular-nums">
            {value}
          </span>
          <span className="text-xs text-muted-foreground">{note}</span>
        </Card>
      ))}
    </div>
  );
}
