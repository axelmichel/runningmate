import { Card } from "@/components/ui/card";
import { t } from "@/i18n";

import type { DayContents } from "./day-label";
import { MonthCalendar } from "./month-calendar";
import type { Period, Totals } from "./period";
import { PeriodHead } from "./period-head";
import { totalDistance, totalTime } from "./period-texts";
import { MarkLegend } from "./session-mark";
import { WeekBars } from "./week-bars";

function Total({ value, unit }: { value: string; unit: string }) {
  return (
    <span className="text-[13px] text-muted-foreground">
      <span className="text-[15px] font-semibold text-foreground tabular-nums">{value}</span> {unit}
    </span>
  );
}

/** The calendar of a month or the bars of a week, with what they add up to. */
export function PeriodCard({
  period,
  totals,
  picked,
  onPick,
  contents,
  ...head
}: {
  period: Period;
  /** `undefined` until it is known. */
  totals?: Totals;
  picked: string | null;
  onPick: (day: string) => void;
  contents: DayContents;
  title: string;
  day: string;
  today: string;
  hasNext: boolean;
  onTurn: (direction: -1 | 1) => void;
  onDay: (day: string) => void;
  onToday: () => void;
}) {
  const isWeek = period.kind === "week";
  const days = { ...contents, today: head.today, picked, onPick };
  return (
    <Card className="gap-0 rounded-[18px] px-2.5 pt-1.5 pb-3.5">
      <PeriodHead {...head} kind={isWeek ? "week" : "month"} />
      <div className="px-1.5">
        {isWeek ? <WeekBars week={period} {...days} /> : <MonthCalendar month={period} {...days} />}
        {contents.sessions.size > 0 && (
          <div className="pt-2">
            <MarkLegend />
          </div>
        )}
        <div className="mt-3 flex justify-between gap-2 border-t pt-3">
          <Total value={totals ? totalDistance(totals.metres) : "–"} unit="km" />
          <Total value={totals ? totalTime(totals.seconds) : "–"} unit={t("h")} />
          <Total
            value={totals ? String(totals.activeDays) : "–"}
            unit={t("active days", { count: totals?.activeDays ?? 0 })}
          />
        </div>
      </div>
    </Card>
  );
}
