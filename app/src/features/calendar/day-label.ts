import type { ActivityRow } from "@/bindings/ActivityRow";
import type { PlanSession } from "@/bindings/PlanSession";
import { t } from "@/i18n";

import { totalsOf, markOf } from "./period";
import { longDay, markTexts, totalDistance } from "./period-texts";

/** What there is of each day, for the calendar, the bars and the band. */
export type DayContents = {
  rows: Map<string, ActivityRow[]>;
  sessions: Map<string, PlanSession[]>;
  /** The ids of the new activities. */
  newIds: Set<number>;
};

export const NO_ROWS: ActivityRow[] = [];
export const NO_SESSIONS: PlanSession[] = [];

/** All a day shows, in words. */
export function dayLabel(day: string, { rows, sessions, newIds }: DayContents): string {
  const own = rows.get(day) ?? NO_ROWS;
  const { metres } = totalsOf(own);
  return [
    longDay(day),
    ...(own.length > 0 ? [t("{{count}} activities", { count: own.length })] : []),
    ...(metres > 0 ? [`${totalDistance(metres)} km`] : []),
    ...(own.some(({ id }) => newIds.has(id)) ? [t("New")] : []),
    ...markTexts(markOf(sessions.get(day) ?? NO_SESSIONS)),
  ].join(", ");
}
