import { X } from "lucide-react";
import { useState } from "react";

import type { ActivityRow } from "@/bindings/ActivityRow";
import { Card } from "@/components/ui/card";
import { useColumns } from "@/hooks/use-frame";
import { t } from "@/i18n";
import { cn } from "@/lib/utils";

import { ActivityCard } from "./activity-card";
import type { PeriodKind } from "./period";
import { dayTitle } from "./period-texts";
import { SectionHead } from "./section";

/** Cards at first, and how many more with each click. */
const STEP = 10;

/** The activities of the period or the picked day, newest first, ten at a time. */
export function ActivityCards({
  list,
  rows,
  kind,
  picked,
  newIds,
  today,
  empty,
  onUnpick,
  onOpen,
}: {
  /** Names what is listed; another list starts with ten again. */
  list: string;
  /** `undefined` until they are known. */
  rows?: ActivityRow[];
  kind: PeriodKind;
  picked: string | null;
  newIds: Set<number>;
  today: string;
  empty: string;
  onUnpick: () => void;
  onOpen: (id: number) => void;
}) {
  const [more, setMore] = useState({ of: list, shown: STEP });
  const shown = more.of === list ? more.shown : STEP;
  const beside = useColumns() === 3 && kind === "day";
  if (!rows) return null;
  const isNew = rows.filter(({ id }) => newIds.has(id)).length;
  return (
    <section className="grid gap-2.5">
      {picked ? (
        <SectionHead title={dayTitle(picked, today)}>
          <button
            type="button"
            title={t("Show all days")}
            aria-label={t("Show all days")}
            className="flex size-6 shrink-0 items-center justify-center self-center rounded-full bg-muted text-muted-foreground outline-none hover:text-foreground focus-visible:ring-3 focus-visible:ring-ring/50"
            onClick={onUnpick}
          >
            <X className="size-3.5" />
          </button>
        </SectionHead>
      ) : (
        kind !== "day" &&
        rows.length > 0 && (
          <SectionHead title={t("{{count}} activities", { count: rows.length })}>
            {isNew > 0 && (
              <span className="shrink-0 text-sm font-medium text-(--new-label)">
                {t("{{count}} new", { count: isNew })}
              </span>
            )}
          </SectionHead>
        )
      )}
      {rows.length === 0 && (
        <Card className="rounded-[16px] px-4 py-8 text-center text-sm text-muted-foreground">
          {empty}
        </Card>
      )}
      <div
        className={cn(
          "grid items-start",
          kind === "week" ? "gap-2" : "gap-3.5",
          beside && "grid-cols-[repeat(2,minmax(0,1fr))] gap-6",
        )}
      >
        {rows.slice(0, shown).map((row) => (
          <ActivityCard
            key={row.id}
            row={row}
            kind={kind}
            isNew={newIds.has(row.id)}
            today={today}
            onOpen={onOpen}
          />
        ))}
      </div>
      {rows.length > shown && (
        <button
          type="button"
          className="h-12 rounded-[16px] border bg-card text-[15px] font-medium outline-none hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50"
          onClick={() => setMore({ of: list, shown: shown + STEP })}
        >
          {t("Show more")}
        </button>
      )}
    </section>
  );
}
