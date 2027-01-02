import type { SegmentRow } from "@/bindings/SegmentRow";
import type { ViewMode } from "@/bindings/ViewMode";
import { Card } from "@/components/ui/card";
import { t } from "@/i18n";
import { cn } from "@/lib/utils";

import { formatTempo, splitName, tempoOf, timeOf } from "./splits";
import { splitEnds } from "./track-position";

const COLUMNS = "grid grid-cols-[34px_1fr_auto] items-center gap-2 px-4";

/** The kilometers beside the map; picking one shows on it where that kilometer ends. */
export function SplitsPanel({
  rows,
  view,
  selected,
  onSelect,
}: {
  rows: SegmentRow[];
  view: ViewMode;
  /** Which row is picked. */
  selected: number | null;
  onSelect: (row: number | null, endKm: number) => void;
}) {
  const ends = splitEnds(rows);
  return (
    <div className="relative w-[250px] shrink-0">
      {/* As tall as the map beside it, however many there are. */}
      <Card className="absolute inset-0 gap-0 rounded-[18px] py-0">
        <div className={cn(COLUMNS, "h-9 shrink-0 border-b text-[13px] text-muted-foreground")}>
          <span>{t("km")}</span>
          <span>{t("Time")}</span>
          <span>{view === "Cycling" ? t("km/h") : t("Pace")}</span>
        </div>
        <div className="scrollbar-visible min-h-0 flex-1 overflow-y-auto">
          {rows.map((row, i) => (
            <button
              key={row.index}
              type="button"
              aria-pressed={selected === i}
              className={cn(
                COLUMNS,
                "h-11 w-full border-b text-left text-[15px] tabular-nums outline-none last:border-b-0 hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50 focus-visible:ring-inset",
                selected === i && "bg-primary/10 hover:bg-primary/15",
              )}
              onClick={() => onSelect(selected === i ? null : i, ends[i])}
            >
              <span className="font-semibold">{splitName(row, view)}</span>
              <span className="text-muted-foreground">{timeOf(row)}</span>
              <span className="font-semibold">{formatTempo(tempoOf(row, view), view)}</span>
            </button>
          ))}
          {rows.length === 0 && (
            <p className="px-4 py-3 text-sm text-muted-foreground">
              {t("No kilometers for this activity.")}
            </p>
          )}
        </div>
      </Card>
    </div>
  );
}
