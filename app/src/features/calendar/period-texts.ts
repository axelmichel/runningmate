import type { GoalProgress } from "@/bindings/GoalProgress";
import type { ViewMode } from "@/bindings/ViewMode";
import { parseLocalDay } from "@/features/dashboard/dashboard";
import { daysLeft, formatGoalValue, isKnownHere } from "@/features/goals/goal-math";
import { VERDICT_LABELS } from "@/features/training/training-math";
import i18n, { t } from "@/i18n";
import { formatNumber } from "@/lib/format";

import type { DayMark, Period } from "./period";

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

/** "December 2026", "December 21 – 27" or "Thu, Dec 24". */
export function periodTitle({ kind, first, last }: Period, today: string): string {
  if (kind === "day") return dayTitle(first, today);
  if (kind === "month") {
    const title = format({ month: "long", year: "numeric" }).format(parseLocalDay(first)!);
    return title.charAt(0).toLocaleUpperCase(i18n.language) + title.slice(1);
  }
  const isOneMonth = first.slice(0, 7) === last.slice(0, 7);
  const isThisYear = year(first) === year(today) && year(last) === year(today);
  return format({
    day: "numeric",
    month: isOneMonth && isThisYear ? "long" : "short",
    ...(!isThisYear && { year: "numeric" }),
  }).formatRange(parseLocalDay(first)!, parseLocalDay(last)!);
}

/** A sum of metres as kilometres, without the unit: "49.2". */
export const totalDistance = (metres: number) => formatNumber(metres / 1000, 1);

const pad = (value: number) => String(value).padStart(2, "0");

/** "13:11" hours; minutes that aren't full don't count. */
export function totalTime(seconds: number): string {
  const minutes = Math.floor(seconds / 60);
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

/** Why there are none, without claiming more than is known: other sports can have some. */
export function emptyText(period: Period, today: string, view: ViewMode): string {
  if (view !== "All") return t("No activities found.");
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
