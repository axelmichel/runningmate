import type { ActivityRow } from "@/bindings/ActivityRow";
import type { GoalProgress } from "@/bindings/GoalProgress";
import type { PlanSession } from "@/bindings/PlanSession";
import type { SessionStatus } from "@/bindings/SessionStatus";
import type { Verdict } from "@/bindings/Verdict";
import type { ViewMode } from "@/bindings/ViewMode";
import { byDay, localDay, parseLocalDay } from "@/features/dashboard/dashboard";
import { isKnownHere } from "@/features/goals/goal-math";
import { addDays, weekdayOf } from "@/features/training/training-math";

// Days are "YYYY-MM-DD" by the clock of this computer, so they compare as text. Everything counts
// as on the iPhone (`mobile/lib/health/period.dart`): weeks start on Monday, and an activity
// belongs to the day it started on.

export type PeriodKind = "day" | "week" | "month" | "year";
/** From the first to the last day. */
export type Days = { first: string; last: string };
export type Period = Days & { kind: PeriodKind };

/** What the page shows. */
export type Shown = {
  kind: PeriodKind;
  /** A day in the period; `null` follows today. */
  day: string | null;
  /** The day picked in the week or month. */
  picked: string | null;
};

export const THIS_MONTH: Shown = { kind: "month", day: null, picked: null };

export const mondayOf = (day: string) => addDays(day, -weekdayOf(day));

/** The day a month starts on, `months` later or earlier. */
function monthStart(day: string, months = 0): string {
  const date = parseLocalDay(day)!;
  return localDay(new Date(date.getFullYear(), date.getMonth() + months, 1));
}

export function periodOf(kind: PeriodKind, day: string): Period {
  if (kind === "day") return { kind, first: day, last: day };
  if (kind === "week") return { kind, first: mondayOf(day), last: addDays(mondayOf(day), 6) };
  if (kind === "year")
    return { kind, first: `${day.slice(0, 4)}-01-01`, last: `${day.slice(0, 4)}-12-31` };
  return { kind, first: monthStart(day), last: addDays(monthStart(day, 1), -1) };
}

export const isIn = ({ first, last }: Days, day: string) => first <= day && day <= last;

export function daysOf({ first, last }: Days): string[] {
  const days = [];
  for (let day = first; day <= last; day = addDays(day, 1)) days.push(day);
  return days;
}

/** The full weeks a calendar needs for the period. */
export function weeksOf({ first, last }: Days): string[][] {
  const weeks = [];
  for (let monday = mondayOf(first); monday <= last; monday = addDays(monday, 7))
    weeks.push(daysOf(periodOf("week", monday)));
  return weeks;
}

/** Unix timestamp of the day's first moment. */
export const dayStart = (day: string) => Math.floor(parseLocalDay(day)!.getTime() / 1000);

/** The first and the last second of the period, which can be an hour longer or shorter. */
export const secondsOf = ({ first, last }: Days) => ({
  minDate: dayStart(first),
  maxDate: dayStart(addDays(last, 1)) - 1,
});

/** The day to show for one that was asked for: later ones aren't offered, today is followed. */
const upToToday = (day: string, today: string) => (day >= today ? null : day);

/** The year, month, week or, by weeks, the day before or after. */
export function turned(shown: Shown, direction: -1 | 1, today: string): Shown {
  const { kind } = shown;
  const day = shown.day ?? today;
  const year = periodOf("year", day);
  const next =
    kind === "year"
      ? direction < 0
        ? addDays(year.first, -1)
        : periodOf("year", addDays(year.last, 1)).last
      : kind === "month"
        ? addDays(monthStart(day, direction + 1), -1)
        : addDays(kind === "week" ? periodOf("week", day).last : day, 7 * direction);
  return { kind, day: upToToday(next, today), picked: null };
}

/** Whether there is a later period to turn to; the days of the band turn by weeks. */
export const hasLater = (period: Period, today: string) =>
  (period.kind === "day" ? periodOf("week", period.first) : period).last < today;

/** Another view of the picked day, or of the one shown so far. */
export const viewedAs = (shown: Shown, kind: PeriodKind): Shown =>
  kind === shown.kind ? shown : { kind, day: shown.picked ?? shown.day, picked: null };

/** A day chosen by its date. */
export const goneTo = (shown: Shown, day: string, today: string): Shown => ({
  ...shown,
  day: upToToday(day, today),
  picked: null,
});

/** A day of the band, where a later one with a session can be looked at. */
export const dayOfBand = (shown: Shown, day: string, today: string): Shown => ({
  ...shown,
  day: day === today ? null : day,
});

/** The day picked, or no longer if it already was. */
export const withPicked = (shown: Shown, day: string): Shown => ({
  ...shown,
  picked: shown.picked === day ? null : day,
});

/** Whole metres, so sums don't depend on the order. */
export const metresOf = ({ distance }: Pick<ActivityRow, "distance">) =>
  Math.round((distance ?? 0) * 1000);

export type Totals = { metres: number; seconds: number; activeDays: number };

/**
 * A day is active with any activity, also one without a distance. The time is the one without
 * pauses, as on the iPhone; the goals have it with them. The sums of the backend
 * (`activity_summary`) count alike.
 */
export const totalsOf = (rows: ActivityRow[]): Totals => ({
  metres: rows.reduce((sum, row) => sum + metresOf(row), 0),
  seconds: rows.reduce((sum, row) => sum + (row.movingTime ?? 0), 0),
  activeDays: byDay(rows).size,
});

/** The day's distance from which on its circle has its full size. */
const FULL_CIRCLE = 32_000;

/** The diameter of an active day's circle in the calendar, in pixels. */
export const circleDiameter = (metres: number) =>
  Math.round(29 + Math.min(1, metres / FULL_CIRCLE) * 9);

/** The height of a day's bar in the week, against the longest day, in pixels. */
export const barHeight = (metres: number, longest: number) =>
  metres > 0 ? Math.round(16 + (metres / longest) * 84) : 4;

/** The day a session stands for: the one it was run on, else the planned one. */
export const sessionDay = ({ run, session }: SessionStatus) => run?.day ?? session.date;

/** A run can do a session up to this many days off. */
export const SESSION_REACH = 3;

/** The sessions of the period, by day. */
export function sessionsOf(sessions: PlanSession[], period: Period): PlanSession[] {
  return sessions
    .filter(({ status }) => isIn(period, sessionDay(status)))
    .sort((a, b) => sessionDay(a.status).localeCompare(sessionDay(b.status)));
}

export function sessionsByDay(sessions: PlanSession[]): Map<string, PlanSession[]> {
  const days = new Map<string, PlanSession[]>();
  for (const session of sessions) {
    const day = sessionDay(session.status);
    days.set(day, [...(days.get(day) ?? []), session]);
  }
  return days;
}

/** What a day shows of its sessions. */
export type DayMark = {
  /** How it went: the first that wasn't as planned, else the first. `null` with none rated. */
  verdict: Verdict | null;
  /** Whether one is still ahead. */
  isPlanned: boolean;
};

export function markOf(sessions: PlanSession[]): DayMark {
  const verdicts = sessions.map(({ status }) => status.check.verdict);
  const rated = verdicts.filter((verdict) => verdict !== "planned");
  return {
    verdict: rated.find((verdict) => verdict !== "done") ?? rated[0] ?? null,
    isPlanned: rated.length < verdicts.length,
  };
}

/** The training plans are for running. */
export const showsTraining = (view: ViewMode) => view === "All" || view === "Running";

/** The goals for just this period, not for a longer or shorter one. */
export function goalsOf(goals: GoalProgress[], period: Period): GoalProgress[] {
  const start = dayStart(period.first);
  return goals.filter(({ goal: { spec }, current }) => {
    const isOfKind =
      period.kind === "day"
        ? spec.period === "days" && spec.days === 1
        : spec.period === period.kind;
    return isOfKind && current.start === start;
  });
}

/** Those of them that were reached in it. */
export const reachedGoals = (goals: GoalProgress[], period: Period, view: ViewMode) =>
  goalsOf(goals, period).filter(
    ({ goal, current }) => isOfView(goal.view, view) && current.achievedAt !== null,
  );

/** The goals that still can be reached; those only the iPhone can tell about come last. */
export const openGoals = (goals: GoalProgress[], view: ViewMode) =>
  goals
    .filter(
      ({ goal, status, current }) =>
        status === "active" && current.achievedAt === null && isOfView(goal.view, view),
    )
    .sort((a, b) => Number(isKnownHere(b)) - Number(isKnownHere(a)));

const isOfView = (goalView: ViewMode, view: ViewMode) => view === "All" || goalView === view;

export type Timeline = {
  /** Hours. */
  from: number;
  to: number;
  labels: number[];
  /** Shares of the width, 0–1. */
  marks: { id: number; view: ViewMode; start: number; width: number }[];
};

/** When on the day the activities were; what goes past midnight ends there. */
export function timelineOf(rows: ActivityRow[]): Timeline {
  const times = rows.flatMap((row) => {
    if (row.date === null) return [];
    const clock = (time: number) => {
      const date = new Date(time * 1000);
      return date.getHours() + date.getMinutes() / 60 + date.getSeconds() / 3600;
    };
    const end = row.date + (row.duration ?? 0);
    const start = clock(row.date);
    const endsToday = localDay(new Date(end * 1000)) === localDay(new Date(row.date * 1000));
    // The clock can be turned back meanwhile.
    return [{ row, start, end: endsToday ? Math.max(start, clock(end)) : 24 }];
  });
  const from = Math.floor(Math.min(6, ...times.map(({ start }) => start)));
  const to = Math.ceil(Math.max(22, ...times.map(({ end }) => end)));
  const step = Math.ceil((to - from) / 4);
  const labels = [from];
  // The last one leaves room for the end.
  for (let hour = from + step; hour + step / 2 < to; hour += step) labels.push(hour);
  labels.push(to);
  return {
    from,
    to,
    labels,
    marks: times.map(({ row, start, end }) => ({
      id: row.id,
      view: row.viewMode,
      start: (start - from) / (to - from),
      width: (end - start) / (to - from),
    })),
  };
}
