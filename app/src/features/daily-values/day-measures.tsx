import type { DailyKind } from "@/bindings/DailyKind";
import type { DayMeasure } from "@/bindings/DayMeasure";
import type { DayView } from "@/bindings/DayView";
import type { Usual } from "@/bindings/Usual";
import { dayTitle } from "@/features/calendar/period-texts";
import { SectionHead } from "@/features/calendar/section";
import { t } from "@/i18n";
import { cn } from "@/lib/utils";

import { Measure } from "./parts";
import { kindName, positionText } from "./value-texts";

/** A measured value; a click shows its trend. */
export const MEASURE_ROW =
  "w-full rounded-[16px] border bg-card px-3.5 text-left outline-none hover:bg-muted/40 focus-visible:ring-3 focus-visible:ring-ring/50 aria-pressed:border-primary";

/** The note beside the value says the same in words. */
function RangeBar({ places: { low, high, value } }: Pick<Usual, "places">) {
  return (
    <span aria-hidden className="relative block h-2 rounded-full bg-muted">
      <span
        className="absolute inset-y-0 min-w-2 rounded-full bg-(--usual-range)"
        style={{ left: `${low * 100}%`, width: `${(high - low) * 100}%` }}
      />
      <span
        className="absolute -top-1 size-4 -translate-x-1/2 rounded-full border-3 border-card bg-primary shadow-[0_0_0_1px_var(--border)]"
        style={{ left: `${value * 100}%` }}
      />
    </span>
  );
}

/** Where the value lies, or when it was measured if that wasn't on `day`. */
function noteOf({ latest, usual }: DayMeasure, day: string, today: string): string | null {
  if (latest.day !== day) return t("last {{date}}", { date: dayTitle(latest.day, today) });
  return usual && positionText(usual.position);
}

/** The measured values of a day, each as a point in its usual range. */
export function DayMeasures({
  view: { day, measures },
  today,
  picked,
  onPick,
}: {
  view: DayView;
  today: string;
  /** The one the trend shows. */
  picked: DailyKind;
  onPick: (kind: DailyKind) => void;
}) {
  if (measures.length === 0) return null;
  return (
    <section className="grid gap-2">
      <SectionHead title={t("Measurements")}>
        {measures.some(({ usual }) => usual) && (
          <span className="flex items-center gap-1.5 text-[13px] text-muted-foreground">
            <span className="h-2 w-[18px] rounded-full bg-(--usual-range)" />
            {t("your usual range")}
          </span>
        )}
      </SectionHead>
      {measures.map((measured) => {
        const { kind, latest, usual } = measured;
        const note = noteOf(measured, day, today);
        return (
          <button
            key={kind}
            type="button"
            aria-pressed={kind === picked}
            className={cn(MEASURE_ROW, "grid gap-2.5 pt-3 pb-3.5")}
            onClick={() => onPick(kind)}
          >
            <span className="flex items-baseline justify-between gap-2.5">
              <span className="text-[15px] leading-5 font-semibold">
                {kindName(kind)}
                {note && (
                  <span className="text-[13px] font-normal text-muted-foreground"> {note}</span>
                )}
              </span>
              <Measure kind={kind} value={latest.value} className="text-lg leading-[22px]" />
            </span>
            {usual && <RangeBar places={usual.places} />}
          </button>
        );
      })}
    </section>
  );
}
