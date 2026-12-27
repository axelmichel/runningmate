import type { ActivityFilter } from "@/bindings/ActivityFilter";
import { periodOf, type Days } from "@/features/calendar/period";
import { dayRange, dayTitle } from "@/features/calendar/period-texts";
import { addDays } from "@/features/training/training-math";
import { t, withLabel } from "@/i18n";
import { formatNumber } from "@/lib/format";

/** Form values as typed; empty strings mean "not set". */
export type Draft = Record<
  | "minDate"
  | "maxDate"
  | "minDistance"
  | "maxDistance"
  | "minDuration"
  | "maxDuration"
  | "minElevation"
  | "maxElevation",
  string
>;

function toDateInput(timestamp: number | undefined): string {
  if (timestamp == null) return "";
  const date = new Date(timestamp * 1000);
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

/** "YYYY-MM-DD" → Unix timestamp of local midnight (or the end of that day). */
function fromDateInput(value: string, endOfDay: boolean): number | undefined {
  if (!value) return undefined;
  const [y, m, d] = value.split("-").map(Number);
  const date = endOfDay ? new Date(y, m - 1, d, 23, 59, 59) : new Date(y, m - 1, d);
  return Math.floor(date.getTime() / 1000);
}

const num = (value: string, scale = 1): number | undefined =>
  value.trim() === "" || Number.isNaN(Number(value)) ? undefined : Number(value) * scale;

const str = (value: number | undefined, scale = 1) =>
  value == null ? "" : String(Math.round((value / scale) * 100) / 100);

export function toDraft(filter: ActivityFilter): Draft {
  return {
    minDate: toDateInput(filter.minDate),
    maxDate: toDateInput(filter.maxDate),
    minDistance: str(filter.minDistance),
    maxDistance: str(filter.maxDistance),
    minDuration: str(filter.minDuration, 60),
    maxDuration: str(filter.maxDuration, 60),
    minElevation: str(filter.minElevation),
    maxElevation: str(filter.maxElevation),
  };
}

/** Builds the filter; a max below its min is raised to the min, as the Python dialog did. */
export function draftToFilter(draft: Draft, searchText?: string): ActivityFilter {
  const range = (min: number | undefined, max: number | undefined) =>
    [min, min != null && max != null && max < min ? min : max] as const;
  const [minDate, maxDate] = range(
    fromDateInput(draft.minDate, false),
    fromDateInput(draft.maxDate, true),
  );
  const [minDistance, maxDistance] = range(num(draft.minDistance), num(draft.maxDistance));
  const [minDuration, maxDuration] = range(num(draft.minDuration, 60), num(draft.maxDuration, 60));
  const [minElevation, maxElevation] = range(num(draft.minElevation), num(draft.maxElevation));
  const filter: ActivityFilter = {
    searchText,
    minDate,
    maxDate,
    minDistance,
    maxDistance,
    minDuration: minDuration == null ? undefined : Math.round(minDuration),
    maxDuration: maxDuration == null ? undefined : Math.round(maxDuration),
    minElevation,
    maxElevation,
  };
  return Object.fromEntries(
    Object.entries(filter).filter(([, value]) => value !== undefined && value !== ""),
  ) as ActivityFilter;
}

export type FilterChip = {
  key: string;
  /** "Distance: ≥ 5 km". */
  label: string;
  /** The filter without this part. */
  rest: ActivityFilter;
};

/** What the filter asks for, part by part; empty while everything is shown. */
export function filterChips(filter: ActivityFilter, today: string): FilterChip[] {
  const range = (
    key: "Date" | "Distance" | "Duration" | "Elevation",
    label: string,
    show: (value: number) => string,
    both = (min: number, max: number) => `${show(min)} – ${show(max)}`,
  ): FilterChip[] => {
    const { [`min${key}` as const]: min, [`max${key}` as const]: max, ...rest } = filter;
    if (min == null && max == null) return [];
    const text =
      min != null && max != null
        ? both(min, max)
        : min != null
          ? `≥ ${show(min)}`
          : `≤ ${show(max!)}`;
    return [{ key, label: withLabel(label, text), rest }];
  };
  const { searchText, ...others } = filter;
  return [
    ...(searchText
      ? [{ key: "searchText", label: withLabel(t("Search"), searchText), rest: others }]
      : []),
    ...range(
      "Date",
      t("Date"),
      (time) => dayTitle(toDateInput(time), today),
      (min, max) => dayRange({ first: toDateInput(min), last: toDateInput(max) }, today),
    ),
    ...range("Distance", t("Distance"), (v) => `${formatNumber(v, v % 1 === 0 ? 0 : 1)} km`),
    ...range("Duration", t("Duration"), (v) => `${Math.round(v / 60)} min`),
    ...range("Elevation", t("Elevation"), (v) => `${formatNumber(v)} m`),
  ];
}

export type QuickPeriod = "week" | "month" | "year" | "lastYear";

/** The periods the filter dialog offers to click. */
export function quickPeriods(today: string): { period: QuickPeriod; label: string; days: Days }[] {
  const year = periodOf("year", today);
  return [
    { period: "week", label: t("This week"), days: periodOf("week", today) },
    { period: "month", label: t("This month"), days: periodOf("month", today) },
    { period: "year", label: t("This year"), days: year },
    { period: "lastYear", label: t("Last year"), days: periodOf("year", addDays(year.first, -1)) },
  ];
}
