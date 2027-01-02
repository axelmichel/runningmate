import type { ActivityRow } from "@/bindings/ActivityRow";
import { Card } from "@/components/ui/card";
import { SPORT_COLORS } from "@/features/activities/view-mode";
import { t } from "@/i18n";

import { timelineOf, totalsOf } from "./period";
import { DateChoice } from "./period-head";
import { hourOfDay, totalDistance, totalTime } from "./period-texts";

/** What a day adds up to, and when on it the activities were. */
export function DayCard({
  rows,
  ...choice
}: {
  /** `undefined` until they are known. */
  rows?: ActivityRow[];
  title: string;
  day: string;
  today: string;
  onDay: (day: string) => void;
  onToday: () => void;
}) {
  const totals = rows && totalsOf(rows);
  const { from, to, labels, marks } = timelineOf(rows ?? []);
  const value = "font-semibold text-foreground tabular-nums";
  return (
    <Card className="gap-3 rounded-[18px] px-4 pt-3.5 pb-3">
      <div className="flex items-center justify-between gap-2">
        <DateChoice {...choice} className="-ml-2" />
        <span className="shrink-0 text-sm text-muted-foreground">
          <span className={value}>{totals ? totalDistance(totals.metres) : "–"}</span> km ·{" "}
          <span className={value}>{totals ? totalTime(totals.seconds) : "–"}</span> {t("h")}
        </span>
      </div>
      <div aria-hidden className="relative h-[26px] overflow-hidden rounded-[9px] bg-muted">
        {marks.map(({ id, view, start, width }) => (
          <span
            key={id}
            className="absolute inset-y-0 min-w-1.5 rounded-[6px]"
            style={{
              left: `min(${start * 100}%, 100% - 6px)`,
              width: `${width * 100}%`,
              background: view === "All" ? "var(--muted-foreground)" : SPORT_COLORS[view],
            }}
          />
        ))}
      </div>
      <div aria-hidden className="relative h-4 text-xs text-muted-foreground">
        {labels.map((hour, i) => {
          const isLast = i === labels.length - 1;
          const share = ((hour - from) / (to - from)) * 100;
          return (
            <span
              key={hour}
              className="absolute whitespace-nowrap"
              style={{
                left: `${share}%`,
                transform: `translateX(-${i === 0 ? 0 : isLast ? 100 : 50}%)`,
              }}
            >
              {hourOfDay(hour, i === 0 || isLast)}
            </span>
          );
        })}
      </div>
    </Card>
  );
}
