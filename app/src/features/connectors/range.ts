import type { DateRange } from "@/bindings/DateRange";
import { parseLocalDay } from "@/features/dashboard/dashboard";
import { t } from "@/i18n";
import { formatDate } from "@/lib/format";

/** "YYYY-MM-DD" values of the date inputs; empty means open-ended. */
export type RangeInput = { from: string; to: string };

export const OPEN_RANGE: RangeInput = { from: "", to: "" };

/** Local start of the first day and end of the last, as Unix timestamps. */
export function toDateRange(range: RangeInput): DateRange {
  const day = (value: string, end: boolean) => {
    if (!value) return undefined;
    const [y, m, d] = value.split("-").map(Number);
    const date = end ? new Date(y, m - 1, d, 23, 59, 59) : new Date(y, m - 1, d);
    return Math.floor(date.getTime() / 1000);
  };
  const result: DateRange = {};
  const from = day(range.from, false);
  const to = day(range.to, true);
  if (from !== undefined) result.from = from;
  if (to !== undefined) result.to = to;
  return result;
}

/** "YYYY-MM-DD" written out; as it is while it is no real day, as a year being typed. */
export function dayText(day: string): string {
  const date = parseLocalDay(day);
  return date ? formatDate(date.getTime() / 1000) : day;
}

/** "Dec 1, 2026 – Dec 24, 2026", "from Dec 1, 2026" or "until Dec 24, 2026"; `null` for any time. */
export function rangeText({ from, to }: RangeInput): string | null {
  if (from && to) return `${dayText(from)} – ${dayText(to)}`;
  if (from) return t("from {{date}}", { date: dayText(from) });
  return to ? t("until {{date}}", { date: dayText(to) }) : null;
}
