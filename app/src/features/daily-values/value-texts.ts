import type { DailyKind } from "@/bindings/DailyKind";
import type { DailyValuesInfo } from "@/bindings/DailyValuesInfo";
import type { GoalProgress } from "@/bindings/GoalProgress";
import type { Position } from "@/bindings/Position";
import type { TrendSpan } from "@/bindings/TrendSpan";
import type { Period } from "@/features/calendar/period";
import { atTime } from "@/features/calendar/period-texts";
import { ago } from "@/features/connectors/sync-state";
import { parseLocalDay } from "@/features/dashboard/dashboard";
import {
  daysLeft,
  formatGoalValue,
  goalHint,
  isKnownHere,
  stepsAsOf,
} from "@/features/goals/goal-math";
import { dailyValuesStored } from "@/features/settings/daily-values-text";
import i18n, { t, tk } from "@/i18n";
import { formatNumber } from "@/lib/format";

// The texts say the same as those of the iPhone app (`mobile/lib/texts.dart`).

const KINDS: Record<DailyKind, { name: string; digits: number }> = {
  steps: { name: tk("Steps"), digits: 0 },
  sleep: { name: tk("Sleep"), digits: 0 },
  restingHeartRate: { name: tk("Resting heart rate"), digits: 0 },
  hrv: { name: tk("HRV"), digits: 0 },
  weight: { name: tk("Weight"), digits: 1 },
  vo2max: { name: tk("VO2max"), digits: 1 },
};

/** The order of the month and of the explanations. */
export const MONTH_KINDS: DailyKind[] = [
  "steps",
  "sleep",
  "restingHeartRate",
  "hrv",
  "weight",
  "vo2max",
];
/** The order of the trend. */
export const TREND_KINDS: DailyKind[] = [
  "restingHeartRate",
  "hrv",
  "sleep",
  "steps",
  "weight",
  "vo2max",
];

export const SPANS: { span: TrendSpan; label: string }[] = [
  { span: "month", label: tk("1 month") },
  { span: "quarter", label: tk("3 months") },
  { span: "halfYear", label: tk("6 months") },
  { span: "year", label: tk("1 year") },
];

export const kindName = (kind: DailyKind) => t(KINDS[kind].name);

export const kindOptions = (kinds: DailyKind[]) =>
  kinds.map((kind) => ({ value: kind, label: kindName(kind) }));

/** A value without its unit; sleep as "7 h 05". */
export function measure(kind: DailyKind, value: number): string {
  if (kind !== "sleep") return formatNumber(value, KINDS[kind].digits);
  const minutes = Math.round(value);
  return `${Math.floor(minutes / 60)} h ${String(minutes % 60).padStart(2, "0")}`;
}

/** Empty for a kind without one. */
export function unitOf(kind: DailyKind): string {
  switch (kind) {
    case "sleep":
      return "min";
    case "restingHeartRate":
      return t("bpm", { context: "daily" });
    case "hrv":
      return "ms";
    case "weight":
      return "kg";
    default:
      return "";
  }
}

export const measureWithUnit = (kind: DailyKind, value: number) =>
  `${measure(kind, value)} ${unitOf(kind)}`.trim();

/** "+3", "−9 min" or "same". */
export function changeText(kind: DailyKind, change: number): string {
  const { digits } = KINDS[kind];
  const size = formatNumber(Math.abs(change), digits);
  if (size === formatNumber(0, digits)) return t("same");
  return `${change > 0 ? "+" : "−"}${size}${kind === "sleep" ? " min" : ""}`;
}

const POSITIONS: Record<Position, string> = {
  below: tk("lower than usual"),
  within: tk("as usual"),
  above: tk("higher than usual"),
};
export const positionText = (position: Position) => t(POSITIONS[position]);

/** Rounded to the next `to`, as usual steps are only an average. */
export const rounded = (steps: number, to: number) => formatNumber(Math.round(steps / to) * to);

/** "10.5k" steps above a bar. */
export const thousands = (steps: number) => `${formatNumber(steps / 1000, 1)}k`;

/** What the usual steps beside those of a day stand for: up to `until`, or a whole day. */
export function usualStepsLabel(until: number | null, isToday: boolean): string {
  if (until === null) return t("usual for a day");
  return isToday ? t("usual until now") : t("usual until {{time}}", { time: atTime(until) });
}

/** "12,669 steps, Everyday 640, Training 12,029", for screen readers. */
export const stepsSpoken = (steps: number, training: number | null) =>
  [
    t("{{value}} steps", { value: formatNumber(steps) }),
    ...(training === null
      ? []
      : [
          `${t("Everyday")} ${formatNumber(steps - training)}`,
          `${t("Training")} ${formatNumber(training)}`,
        ]),
  ].join(", ");

/** "Dec 24". */
export const dayAndMonth = (day: string) =>
  new Intl.DateTimeFormat(i18n.language, { day: "numeric", month: "short" }).format(
    parseLocalDay(day)!,
  );

/** "7 days to today" or "7 days to Nov 3". */
export const daysUpTo = (count: number, day: string, today: string) =>
  day === today
    ? t("{{count}} days to today", { count })
    : t("{{count}} days to {{date}}", { count, date: dayAndMonth(day) });

/** "Average in December". */
export const averageIn = (month: string) =>
  t("Average in {{month}}", {
    month: new Intl.DateTimeFormat(i18n.language, { month: "long" }).format(parseLocalDay(month)!),
  });

const DAY = 86_400;

/** Below the title: whose values they are, and as of when; nothing while there are none. */
export function sourceText(info: DailyValuesInfo | undefined, now: number): string | undefined {
  if (!info?.hasValues || info.asOf === null) return undefined;
  const days = Math.floor((now - info.asOf) / DAY);
  return t("From your iPhone · {{ago}}", {
    ago: days < 1 ? ago(info.asOf, now) : t("{{count}} days ago", { count: days }),
  });
}

/** Why there are no values, and what helps. */
export function emptyText(info: DailyValuesInfo, isPaired: boolean): string {
  if (info.days > 0)
    return t(
      "The iPhone sent its days, but none has a value. Check on the iPhone whether RunningMate may read them in Apple Health.",
    );
  return isPaired
    ? dailyValuesStored(info)
    : t(
        "Steps, sleep, resting heart rate, HRV, weight and VO2max come from Apple Health on your iPhone. Pair it in the same Wi-Fi. The values go directly to this Mac.",
      );
}

const NO_GOAL = {
  day: tk("No daily goal on this day"),
  week: tk("No weekly goal in this week"),
  month: tk("No monthly goal in this month"),
};
export const noGoalText = (kind: keyof typeof NO_GOAL) => t(NO_GOAL[kind]);

/**
 * How a goal stands in the period shown, which has the goal's current window. What the iPhone hasn't
 * told about isn't called missed.
 */
export function goalState(progress: GoalProgress, period: Period, today: string, now: number) {
  const { goal, current, status, asOf } = progress;
  const { metric, target, perActivity } = goal.spec;
  if (!isKnownHere(progress)) return t("State on the iPhone");
  if (current.achievedAt !== null) return t("reached");
  const missing =
    period.kind === "day" && !perActivity ? formatGoalValue(metric, target - current.value) : null;
  if (period.last < today) {
    if (asOf !== null && current.end !== null && asOf < current.end) return stepsAsOf(progress)!;
    return missing === null ? t("missed") : t("{{value}} short", { value: missing });
  }
  if (status !== "active") return goalHint(progress, now) ?? "";
  if (missing !== null) return t("{{value}} to go", { value: missing });
  const days = daysLeft(current, now);
  return [
    ...(perActivity && current.value > 0 ? [t("best so far")] : []),
    ...(days === null ? [] : [t("{{count}} days left", { count: days })]),
  ].join(" · ");
}
