import type { GoalProgress } from "@/bindings/GoalProgress";
import { parseLocalDay } from "@/features/dashboard/dashboard";
import { daysLeft, formatGoalValue, isKnownHere } from "@/features/goals/goal-math";
import { VERDICT_LABELS } from "@/features/training/training-math";
import i18n, { t, tk } from "@/i18n";
import { formatNumber } from "@/lib/format";

import { isIn, periodOf, type DayMark, type Days, type Period } from "./period";

const format = (options: Intl.DateTimeFormatOptions) =>
  new Intl.DateTimeFormat(i18n.language, options);
const year = (day: string) => day.slice(0, 4);
/** German has a full stop after a short weekday, before the comma. */
const withoutStop = (date: string) => date.replace(".,", ",");

/** "Thu, Dec 24", in German "Do, 24. Dez."; with the year if it isn't that of `today`. */
export function dayTitle(day: string, today: string): string {
  return withoutStop(
    format({
      weekday: "short",
      day: "numeric",
      month: "short",
      ...(year(day) !== year(today) && { year: "numeric" }),
    }).format(parseLocalDay(day)!),
  );
}

/** "Thursday, December 24", for screen readers. */
export const longDay = (day: string) =>
  format({ weekday: "long", day: "numeric", month: "long" }).format(parseLocalDay(day)!);

/** "Thu, December 24". */
export const weekdayAndDate = (day: string) =>
  withoutStop(
    format({ weekday: "short", day: "numeric", month: "long" }).format(parseLocalDay(day)!),
  );

/** "Dec 24"; with the year if it isn't that of `today`. */
export const dateInYear = (day: string, today: string) =>
  format({
    day: "numeric",
    month: "short",
    ...(year(day) !== year(today) && { year: "numeric" }),
  }).format(parseLocalDay(day)!);

/** "Dec 1 – 31"; with the years if they aren't that of `today`. */
export function dayRange({ first, last }: Days, today: string, month: "long" | "short" = "short") {
  const isThisYear = year(first) === year(today) && year(last) === year(today);
  return format({
    day: "numeric",
    month,
    ...(!isThisYear && { year: "numeric" }),
  }).formatRange(parseLocalDay(first)!, parseLocalDay(last)!);
}

/** "2026", "December 2026", "December 21 – 27" or "Thu, Dec 24". */
export function periodTitle({ kind, first, last }: Period, today: string): string {
  if (kind === "day") return dayTitle(first, today);
  if (kind === "month") {
    const title = format({ month: "long", year: "numeric" }).format(parseLocalDay(first)!);
    return title.charAt(0).toLocaleUpperCase(i18n.language) + title.slice(1);
  }
  if (kind === "year") return year(first);
  const isOneMonth = first.slice(0, 7) === last.slice(0, 7);
  const isThisYear = year(first) === year(today) && year(last) === year(today);
  return dayRange({ first, last }, today, isOneMonth && isThisYear ? "long" : "short");
}

/** A sum of metres as kilometres, without the unit: "49.2", and "2,162" from 1000 on. */
export const totalDistance = (metres: number) =>
  formatNumber(metres / 1000, metres < 1_000_000 ? 1 : 0);

const pad = (value: number) => String(value).padStart(2, "0");

/** "13:11" hours, and "168" from 100 on; what isn't full doesn't count. */
export function totalTime(seconds: number): string {
  const minutes = Math.floor(seconds / 60);
  if (minutes >= 6000) return formatNumber(Math.floor(minutes / 60));
  return `${Math.floor(minutes / 60)}:${pad(minutes % 60)}`;
}

/** The time of one activity: "46:18" or "1:24:05". */
export function clock(seconds: number): string {
  const total = Math.round(seconds);
  const hours = Math.floor(total / 3600);
  const minutes = Math.floor((total % 3600) / 60);
  return hours > 0
    ? `${hours}:${pad(minutes)}:${pad(total % 60)}`
    : `${minutes}:${pad(total % 60)}`;
}

/** "7:12 AM", "07:12". */
export const timeOfDay = (timestamp: number) =>
  format({ timeStyle: "short" }).format(new Date(timestamp * 1000));

/** "7:12 AM", in German "07:12 Uhr", where it stands alone. */
export const atTime = (timestamp: number) => t("{{time}}", { time: timeOfDay(timestamp) });

/** Below the timeline: "6 AM", in German "6 Uhr" at the ends and "10" between them. */
export function hourOfDay(hour: number, atEnd: boolean): string {
  if (i18n.language === "en") return format({ hour: "numeric" }).format(new Date(2000, 0, 1, hour));
  return atEnd ? t("{{hour}} o’clock", { hour }) : String(hour);
}

/**
 * Why there are none, without claiming more than is known: narrowed down to a sport or by a filter,
 * there can be others.
 */
export function emptyText(period: Period, today: string, isNarrowed: boolean): string {
  if (isNarrowed) return t("No activities found.");
  if (period.last >= today) return t("No activity yet.");
  return period.kind === "day" ? t("Nothing was recorded on this day.") : t("No activities found.");
}

/** How far an open goal is, and how long there is for it. */
export function openGoalText(progress: GoalProgress, now: number): string {
  const { goal, current } = progress;
  const { metric, target, perActivity } = goal.spec;
  if (!isKnownHere(progress)) return t("State on the iPhone");
  if (perActivity) {
    return current.value > 0
      ? t("best so far {{value}}", { value: formatGoalValue(metric, current.value) })
      : t("Not reached yet");
  }
  const days = daysLeft(current, now);
  return [
    t("{{value}} of {{target}}", {
      value: formatGoalValue(metric, current.value),
      target: formatGoalValue(metric, target),
    }),
    ...(days === null ? [] : [t("{{count}} days left", { count: days })]),
  ].join(" · ");
}

/** What a mark says, for screen readers. */
export const markTexts = ({ verdict, isPlanned }: DayMark): string[] => [
  ...(verdict ? [t(VERDICT_LABELS[verdict])] : []),
  ...(isPlanned ? [t("Training planned")] : []),
];

/** By whether it holds today, or only the last day there is something of. */
const BACK_LABELS = {
  day: [tk("Today"), tk("Last synced day")],
  week: [tk("This week"), tk("Last synced week")],
  month: [tk("This month"), tk("Last synced month")],
};

/**
 * What leads back to the current day, week or month, from `latest`, the last day to turn to. `null`
 * while that is shown, and for a year, which has no way back of its own.
 */
export function backLabel(period: Period, latest: string, today: string): string | null {
  if (period.kind === "year" || isIn(period, latest)) return null;
  const [current, synced] = BACK_LABELS[period.kind];
  return t(isIn(periodOf(period.kind, latest), today) ? current : synced);
}
