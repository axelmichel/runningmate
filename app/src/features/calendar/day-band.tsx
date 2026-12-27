import { ChevronLeft, ChevronRight } from "lucide-react";

import { weekdayNames } from "@/features/training/training-math";
import { t } from "@/i18n";
import { cn } from "@/lib/utils";

import { NO_ROWS, NO_SESSIONS, dayLabel, type DayContents } from "./day-label";
import { daysOf, markOf, periodOf } from "./period";
import { TurnButton } from "./period-head";
import { SessionMark } from "./session-mark";

/** The week around the day shown, to go to another one. Later days only open with a session. */
export function DayBand({
  day,
  today,
  last = today,
  onDay,
  onTurn,
  hasNext,
  ...contents
}: DayContents & {
  day: string;
  today: string;
  /** The last day that opens also without a session. */
  last?: string;
  onDay: (day: string) => void;
  onTurn: (direction: -1 | 1) => void;
  hasNext: boolean;
}) {
  const names = weekdayNames();
  return (
    <div className="flex items-center gap-1">
      <TurnButton icon={ChevronLeft} label={t("Previous week")} onClick={() => onTurn(-1)} />
      <div className="grid min-w-0 flex-1 grid-cols-7 gap-1.5">
        {daysOf(periodOf("week", day)).map((own, i) => {
          const isShown = own === day;
          const { verdict, isPlanned } = markOf(contents.sessions.get(own) ?? NO_SESSIONS);
          const mark = verdict ?? (isPlanned ? "planned" : null);
          return (
            <button
              key={own}
              type="button"
              aria-label={dayLabel(own, contents)}
              aria-current={own === today ? "date" : undefined}
              aria-pressed={isShown}
              disabled={own > last && !contents.sessions.has(own)}
              className={cn(
                "flex h-[76px] flex-col items-center rounded-[16px] border bg-card pt-2.5 outline-none enabled:hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50 disabled:bg-transparent disabled:text-muted-foreground",
                isShown &&
                  "border-primary bg-primary text-primary-foreground enabled:hover:bg-primary/90",
              )}
              onClick={() => onDay(own)}
            >
              <span className="text-xs">{names[i]}</span>
              <span
                className={cn(
                  "mt-0.5 text-[17px] leading-[22px] font-semibold tabular-nums",
                  own === today && !isShown && "text-primary",
                )}
              >
                {Number(own.slice(8))}
              </span>
              <span className="mt-1 flex h-3.5 items-center gap-1">
                {(contents.rows.get(own) ?? NO_ROWS).length > 0 && (
                  <span className="size-1.5 rounded-full bg-current" />
                )}
                {mark && (
                  <SessionMark
                    verdict={mark}
                    size={14}
                    className={cn(isShown && mark === "planned" && "border-current")}
                  />
                )}
              </span>
            </button>
          );
        })}
      </div>
      <TurnButton
        icon={ChevronRight}
        label={t("Next week")}
        disabled={!hasNext}
        onClick={() => onTurn(1)}
      />
    </div>
  );
}
