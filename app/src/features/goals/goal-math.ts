import type { QueryClient } from "@tanstack/react-query";

import type { Goal } from "@/bindings/Goal";
import type { GoalInput } from "@/bindings/GoalInput";
import type { GoalMetric } from "@/bindings/GoalMetric";
import type { GoalPeriod } from "@/bindings/GoalPeriod";
import type { GoalProgress } from "@/bindings/GoalProgress";
import type { GoalSpec } from "@/bindings/GoalSpec";
import type { GoalWindow } from "@/bindings/GoalWindow";
import type { ViewMode } from "@/bindings/ViewMode";
import { localDay } from "@/features/dashboard/dashboard";
import { t, tk } from "@/i18n";
import {
  formatDate,
  formatDateTime,
  formatDuration,
  formatHours,
  formatNumber,
} from "@/lib/format";

/** Longest window of a "days" goal, as in `src-tauri/src/db/goals.rs`. */
export const MAX_DAYS = 3650;

/** Labels are translation keys. */
export const METRICS: { metric: GoalMetric; label: string; unit: string }[] = [
  { metric: "distance", label: tk("Distance"), unit: "km" },
  { metric: "duration", label: tk("Time"), unit: "h" },
  { metric: "elevation", label: tk("Elevation"), unit: "m" },
  { metric: "count", label: tk("Activities"), unit: "" },
  { metric: "steps", label: tk("Steps"), unit: "" },
];

/** The periods to choose from. A "day" is a number of days, namely one. */
export type GoalSpan = GoalPeriod | "day";

export const SPANS: { span: GoalSpan; label: string }[] = [
  { span: "day", label: tk("Day") },
  { span: "week", label: tk("Week") },
  { span: "month", label: tk("Month") },
  { span: "year", label: tk("Year") },
  { span: "days", label: tk("Number of days") },
  { span: "open", label: tk("No period") },
];

/** Steps are for a day, a week or a month. */
export const spansFor = (metric: GoalMetric) => (metric === "steps" ? SPANS.slice(0, 3) : SPANS);

/**
 * A goal as far as it is entered, as `GoalDraft` of the iPhone app. A new one begins without kind,
 * value and period: the app never suggests them.
 */
export type GoalForm = {
  /** Empty for what the goal asks for. */
  name: string;
  view: ViewMode;
  metric: GoalMetric | null;
  /** km, seconds, m, activities or steps. */
  target: number | null;
  perActivity: boolean;
  /** Seconds; `null` for no limit. */
  maxDuration: number | null;
  span: GoalSpan | null;
  /** For the span "days". */
  days: number | null;
  repeat: boolean;
  /** "YYYY-MM-DD". */
  start: string;
  /** `null` runs for good. */
  end: string | null;
};

export function emptyGoalForm(today = new Date()): GoalForm {
  return {
    name: "",
    view: "All",
    metric: null,
    target: null,
    perActivity: false,
    maxDuration: null,
    span: null,
    days: null,
    repeat: true,
    start: localDay(today),
    end: null,
  };
}

export function goalForm(goal: Goal): GoalForm {
  const { spec } = goal;
  return {
    // A made-up name follows the goal.
    name: goal.name === describeGoal(spec) ? "" : goal.name,
    view: goal.view,
    metric: spec.metric,
    target: spec.target,
    perActivity: spec.perActivity,
    maxDuration: spec.maxDuration ?? null,
    span: spec.period === "days" && spec.days === 1 ? "day" : spec.period,
    days: spec.days ?? null,
    // Without a period it says nothing about the next one.
    repeat: spec.repeat || spec.period === "open",
    start: goal.start,
    end: goal.end,
  };
}

/** "YYYY-MM-DD" with a four-digit year; a date field gives "0026-…" for a year typed as 26. */
const isDate = (value: string) => /^\d{4}-\d{2}-\d{2}$/.test(value) && value >= "1900";

/** The form with another metric. What was entered for the one before means nothing for it. */
export function withMetric(form: GoalForm, metric: GoalMetric): GoalForm {
  if (metric === form.metric) return form;
  const isAllowed = spansFor(metric).some(({ span }) => span === form.span);
  return {
    ...form,
    metric,
    target: null,
    maxDuration: null,
    span: isAllowed ? form.span : null,
  };
}

/** Whether the goal is for a sport: steps are counted all day. */
export const allowsSport = ({ metric }: GoalForm) => metric !== null && metric !== "steps";
/** Whether the form allows one activity to reach the goal, and a time limit for it. */
export const allowsPerActivity = (form: GoalForm) => allowsSport(form) && form.metric !== "count";
export const allowsTimeLimit = (form: GoalForm) =>
  form.perActivity && allowsPerActivity(form) && form.metric !== "duration";
export const allowsRepeat = (form: GoalForm) => form.span !== "open";

/** What has to be entered next, as a translation key; `null` once it is a goal. */
export function goalGap(form: GoalForm): string | null {
  const { metric, target, span, days, start, end } = form;
  if (metric === null) return tk("What do you want to reach?");
  if (target === null || !(target > 0)) return tk("Enter a target");
  if (span === null) return tk("Choose a period");
  if (span === "days" && !(days !== null && days >= 1 && days <= MAX_DAYS))
    return tk("Enter 1 to 3650 days");
  if (!isDate(start)) return tk("Pick a start date");
  if (end !== null && !isDate(end)) return tk("Pick an end date");
  if (end !== null && end < start) return tk("The end can't be before the start");
  return null;
}

/** Only for a form without a gap. */
export function goalSpec(form: GoalForm): GoalSpec {
  const { metric, target, span, days } = form;
  return {
    metric: metric!,
    target: target!,
    perActivity: form.perActivity && allowsPerActivity(form),
    ...(allowsTimeLimit(form) && form.maxDuration ? { maxDuration: form.maxDuration } : {}),
    period: span === "day" ? "days" : span!,
    ...(span === "day" ? { days: 1 } : span === "days" ? { days: days! } : {}),
    repeat: form.repeat && allowsRepeat(form),
  };
}

/** What the backend stores; an empty name becomes the description. */
export function goalInput(form: GoalForm): GoalInput {
  const spec = goalSpec(form);
  return {
    name: form.name.trim() || describeGoal(spec),
    view: allowsSport(form) ? form.view : "All",
    spec,
    start: form.start,
    end: form.end,
  };
}

/** Seconds → "5 h" for whole hours, otherwise "1 h 30 min". */
function formatTime(seconds: number): string {
  return seconds % 3600 === 0 ? `${formatNumber(seconds / 3600)} h` : formatHours(seconds);
}

/** A value of the metric with its unit, e.g. "12.5 km". */
export function formatGoalValue(metric: GoalMetric, value: number): string {
  switch (metric) {
    case "distance": {
      const tenths = value * 10;
      const digits = Number.isInteger(value)
        ? 0
        : Math.abs(tenths - Math.round(tenths)) < 1e-6
          ? 1
          : 2;
      return `${formatNumber(value, digits)} km`;
    }
    case "duration":
      return formatTime(value);
    case "elevation":
      return `${formatNumber(value)} m`;
    case "count":
    case "steps":
      return formatNumber(value);
  }
}

/** "100 km every month", "10 km in under 0:50:00 in one activity", "3 activities every week". */
export function describeGoal(spec: GoalSpec): string {
  const amount =
    spec.metric === "count"
      ? t("{{count}} activities", { count: spec.target })
      : spec.metric === "elevation"
        ? t("{{value}} climbed", { value: formatGoalValue("elevation", spec.target) })
        : spec.metric === "steps"
          ? t("{{value}} steps", { value: formatGoalValue("steps", spec.target) })
          : formatGoalValue(spec.metric, spec.target);
  const parts = [amount];
  if (spec.perActivity) {
    if (spec.maxDuration)
      parts.push(t("in under {{time}}", { time: formatDuration(spec.maxDuration) }));
    parts.push(t("in one activity"));
  }
  const count = spec.days ?? 1;
  const period: Record<GoalPeriod, string> = spec.repeat
    ? {
        week: t("every week"),
        month: t("every month"),
        year: t("every year"),
        days: t("every {{count}} days", { count }),
        open: "",
      }
    : {
        week: t("in a week"),
        month: t("in a month"),
        year: t("in a year"),
        days: t("in {{count}} days", { count }),
        open: "",
      };
  parts.push(period[spec.period]);
  return parts.filter(Boolean).join(" ");
}

/** Whether the Mac can say how the goal stands: steps are only known if the iPhone sent them. */
export const isKnownHere = ({ goal, asOf }: Pick<GoalProgress, "goal" | "asOf">) =>
  goal.spec.metric !== "steps" || asOf !== null;

/** When the iPhone read the steps a goal counts; `null` for goals that count activities. */
export const stepsAsOf = ({ asOf }: Pick<GoalProgress, "asOf">) =>
  asOf === null ? null : t("As of {{date}}", { date: formatDateTime(asOf) });

/** Share of the target reached in the window, 0–100. */
export function windowPercent(spec: GoalSpec, window: GoalWindow): number {
  if (window.achievedAt !== null) return 100;
  return Math.max(0, Math.min(100, (window.value / spec.target) * 100));
}

/** "3 Nov 2025 – 9 Nov 2025", "2025", or "Since 1 Nov 2025" for an open window. */
export function windowLabel(spec: GoalSpec, window: GoalWindow): string {
  if (window.end === null) return t("Since {{date}}", { date: formatDate(window.start) });
  if (spec.period === "year") return String(new Date(window.start * 1000).getFullYear());
  const last = window.end - 1;
  return `${formatDate(window.start)} – ${formatDate(last)}`;
}

/** Whole days until the window ends, at least one while it runs; `null` when open or over. */
export function daysLeft(window: GoalWindow, now: number): number | null {
  if (window.end === null || window.end <= now) return null;
  return Math.ceil((window.end - now) / 86400);
}

/** Short state line under a goal: reached, days left, upcoming, missed or ended. */
export function goalHint(progress: GoalProgress, now: number): string | null {
  const { current, status, goal } = progress;
  switch (status) {
    case "upcoming":
      return t("Starts {{date}}", { date: formatDate(current.start) });
    case "achieved":
      return t("Reached {{date}}", { date: formatDate(current.achievedAt) });
    case "missed":
      return t("Missed");
    case "ended":
      return t("Ended");
    case "active": {
      if (current.achievedAt !== null)
        return t("Reached {{date}}", { date: formatDate(current.achievedAt) });
      const days = daysLeft(current, now);
      if (days === null) return null;
      const missing =
        goal.spec.perActivity || !isKnownHere(progress) ? null : goal.spec.target - current.value;
      const left = t("{{count}} days left", { count: days });
      return missing && missing > 0
        ? `${t("{{value}} to go", { value: formatGoalValue(goal.spec.metric, missing) })} · ${left}`
        : left;
    }
  }
}

/** "2 weeks": how many periods in a row were reached. */
export function streakText({ period, days }: GoalSpec, count: number): string {
  if (period === "week") return t("{{count}} week", { count });
  if (period === "month") return t("{{count}} month", { count });
  if (period === "year") return t("{{count}} year", { count });
  return days === 1 ? t("{{count}} day", { count }) : t("{{count}} period", { count });
}

/** Everything that shows goals or the stars of activities. */
export function invalidateGoals(queryClient: QueryClient) {
  void queryClient.invalidateQueries({ queryKey: ["goals"] });
  void queryClient.invalidateQueries({ queryKey: ["goalHits"] });
}
