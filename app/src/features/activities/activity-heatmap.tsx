import type { ActivityRow } from "@/bindings/ActivityRow";
import type { Days } from "@/features/calendar/period";
import { clock, dayTitle } from "@/features/calendar/period-texts";
import { t, withLabel } from "@/i18n";
import { cn } from "@/lib/utils";

import { heatmapWeeks } from "./heatmap";

const LEVEL_CLASSES = [
  "bg-muted",
  "bg-primary/25",
  "bg-primary/50",
  "bg-primary/75",
  "bg-primary",
] as const;

/** A square per day and a column per week; the longer the training, the stronger the colour. */
export function ActivityHeatmap({
  rows,
  days,
  today,
}: {
  rows: ActivityRow[];
  days: Days;
  today: string;
}) {
  const weeks = heatmapWeeks(rows, days);
  return (
    <div
      role="img"
      aria-label={t("Training time per day")}
      className="grid gap-1"
      style={{ gridTemplateColumns: `repeat(${weeks.length}, minmax(0, 1fr))` }}
    >
      {weeks.map((week) => (
        <div key={week[0].day} className="grid gap-1">
          {week.map((cell) => (
            <div
              key={cell.day}
              title={
                cell.outside
                  ? undefined
                  : withLabel(
                      dayTitle(cell.day, today),
                      cell.seconds ? clock(cell.seconds) : t("no activity"),
                    )
              }
              className={cn(
                "h-[15px] rounded-[4px]",
                cell.outside ? "bg-transparent" : LEVEL_CLASSES[cell.level],
              )}
            />
          ))}
        </div>
      ))}
    </div>
  );
}
