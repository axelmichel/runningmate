import { afterEach, beforeEach, describe, expect, it } from "vitest";

import type { ActivityRow } from "@/bindings/ActivityRow";
import type { GoalProgress } from "@/bindings/GoalProgress";
import type { PlanSession } from "@/bindings/PlanSession";
import type { Verdict } from "@/bindings/Verdict";

import {
  THIS_MONTH,
  barHeight,
  circleDiameter,
  dayOfBand,
  dayStart,
  daysOf,
  goneTo,
  hasLater,
  markOf,
  openGoals,
  periodOf,
  reachedGoals,
  secondsOf,
  sessionsOf,
  timelineOf,
  totalsOf,
  turned,
  viewedAs,
  weeksOf,
  withPicked,
  type PeriodKind,
  type Shown,
} from "./period";

const TODAY = "2026-12-24";
const at = (day: string, hour = 12, minute = 0) => dayStart(day) + hour * 3600 + minute * 60;
const row = (date: number, distance: number | null, duration = 600, view = "Running") =>
  ({ id: date, date, distance, duration, movingTime: duration, viewMode: view }) as ActivityRow;

describe("a period", () => {
  it("is a week from Monday to Sunday, also across the turn of the year", () => {
    for (const day of ["2026-12-28", "2026-12-31", "2027-01-01", "2027-01-03"]) {
      expect(periodOf("week", day)).toMatchObject({ first: "2026-12-28", last: "2027-01-03" });
    }
    expect(periodOf("week", "2027-01-04").first).toBe("2027-01-04");
  });

  it("is a month as long as the calendar has it", () => {
    expect(periodOf("month", "2026-12-24")).toMatchObject({
      first: "2026-12-01",
      last: "2026-12-31",
    });
    expect(daysOf(periodOf("month", "2028-02-10"))).toHaveLength(29);
  });

  it("fills the weeks of a month", () => {
    const weeks = weeksOf(periodOf("month", "2026-12-24"));
    expect(weeks).toHaveLength(5);
    expect(weeks[0][0]).toBe("2026-11-30");
    expect(weeks[4][6]).toBe("2027-01-03");
    // Starts on a Monday and ends on a Sunday.
    expect(weeksOf(periodOf("month", "2027-02-01"))).toHaveLength(4);
    expect(weeksOf(periodOf("month", "2026-08-01"))).toHaveLength(6);
  });
});

describe("the clocks turned", () => {
  const { TZ } = process.env;
  beforeEach(() => void (process.env.TZ = "Europe/Berlin"));
  afterEach(() => {
    if (TZ === undefined) delete process.env.TZ;
    else process.env.TZ = TZ;
  });

  it("make a day an hour shorter or longer, not the next one", () => {
    const hours = (day: string) => {
      const { minDate, maxDate } = secondsOf(periodOf("day", day));
      return (maxDate + 1 - minDate) / 3600;
    };
    expect([hours("2026-03-28"), hours("2026-03-29"), hours("2026-10-25")]).toEqual([24, 23, 25]);
    expect(daysOf(periodOf("week", "2026-10-25")).at(-1)).toBe("2026-10-25");
  });

  it("don't end an activity before its start", () => {
    // Half past two in the summer, for 45 minutes: a quarter past two by the clock.
    const [mark] = timelineOf([row(Date.UTC(2026, 9, 25, 0, 30) / 1000, 5, 45 * 60)]).marks;
    expect(mark.width).toBe(0);
  });
});

describe("what is shown", () => {
  const shown = (kind: PeriodKind, day: string | null = null, picked: string | null = null) => ({
    kind,
    day,
    picked,
  });

  it("turns to the last day of the month, week or the same weekday", () => {
    expect(turned(THIS_MONTH, -1, TODAY)).toEqual(shown("month", "2026-11-30"));
    expect(turned(shown("month", "2026-11-30"), -1, TODAY).day).toBe("2026-10-31");
    expect(turned(shown("month", "2027-01-31"), -1, "2027-02-03").day).toBe("2026-12-31");
    expect(turned(shown("week"), -1, TODAY).day).toBe("2026-12-20");
    expect(turned(shown("day"), -1, TODAY).day).toBe("2026-12-17");
  });

  it("follows today again once it is reached", () => {
    expect(turned(shown("month", "2026-11-30"), 1, TODAY).day).toBeNull();
    expect(turned(shown("week", "2026-12-20"), 1, TODAY).day).toBeNull();
    // Saturday a week ago, and today is Thursday.
    expect(turned(shown("day", "2026-12-19"), 1, TODAY).day).toBeNull();
  });

  it("has nothing later than the current period", () => {
    for (const kind of ["day", "week", "month"] as const) {
      expect(hasLater(periodOf(kind, TODAY), TODAY)).toBe(false);
      expect(hasLater(periodOf(kind, "2026-12-01"), TODAY)).toBe(kind !== "month");
      expect(hasLater(periodOf(kind, "2027-01-05"), TODAY)).toBe(false);
    }
    // Yesterday, but this week.
    expect(hasLater(periodOf("day", "2026-12-23"), TODAY)).toBe(false);
  });

  it("goes to a date, at most to today", () => {
    const go = (day: string) => goneTo(shown("month", "2026-01-01", "2026-01-05"), day, TODAY);
    expect(go("2026-05-07")).toEqual(shown("month", "2026-05-07"));
    expect(go(TODAY).day).toBeNull();
    expect(go("2027-05-07").day).toBeNull();
    // Only the band has later days, those with a session.
    expect(dayOfBand(shown("day"), "2026-12-27", TODAY).day).toBe("2026-12-27");
    expect(dayOfBand(shown("day", "2026-12-23"), TODAY, TODAY).day).toBeNull();
  });

  it("is seen in another view from the picked day, else from the one shown", () => {
    const month = shown("month", "2026-11-30");
    expect(viewedAs(month, "week")).toEqual(shown("week", "2026-11-30"));
    expect(viewedAs(withPicked(month, "2026-11-10"), "day")).toEqual(shown("day", "2026-11-10"));
    const picked: Shown = withPicked(month, "2026-11-10");
    expect(viewedAs(picked, "month")).toBe(picked);
    expect(withPicked(picked, "2026-11-10").picked).toBeNull();
  });
});

describe("the figures", () => {
  it("add up whole metres, seconds and the days with any activity", () => {
    const rows = [
      row(at("2026-12-01", 0), 0.1),
      row(at("2026-12-01", 23, 59), 0.2),
      row(at("2026-12-02"), null, 3600, "All"),
    ];
    expect(totalsOf(rows)).toEqual({ metres: 300, seconds: 4800, activeDays: 2 });
    expect(totalsOf([])).toEqual({ metres: 0, seconds: 0, activeDays: 0 });
  });

  it("leave pauses out of the time, but not out of the timeline", () => {
    const paused = { ...row(at("2026-12-02", 8), 10, 3600), movingTime: 3300 };
    const unknown = { ...row(at("2026-12-03"), 5), duration: null, movingTime: null };
    expect(totalsOf([paused, unknown]).seconds).toBe(3300);
    expect(timelineOf([paused]).marks[0].width).toBeCloseTo(1 / 16);
  });

  it("make a circle by distance, full from 32 km on", () => {
    expect([0, 16_000, 32_000, 100_000].map(circleDiameter)).toEqual([29, 34, 38, 38]);
  });

  it("make a bar against the longest day", () => {
    expect([0, 1, 5000, 10_000].map((metres) => barHeight(metres, 10_000))).toEqual([
      4, 16, 58, 100,
    ]);
    expect(barHeight(0, 0)).toBe(4);
  });
});

describe("the timeline of a day", () => {
  const day = "2026-12-24";
  it("runs from 6 to 22, and wider for what lies outside", () => {
    expect(timelineOf([])).toEqual({ from: 6, to: 22, labels: [6, 10, 14, 18, 22], marks: [] });
    const early = timelineOf([row(at(day, 4, 30), 5, 3600)]);
    expect([early.from, early.to]).toEqual([4, 22]);
    expect(early.labels).toEqual([4, 9, 14, 19, 22]);
  });

  it("ends at midnight for what goes on", () => {
    const late = timelineOf([row(at(day, 23, 30), 5, 2 * 3600)]);
    expect(late.to).toBe(24);
    expect(late.marks[0].start + late.marks[0].width).toBeCloseTo(1);
  });

  it("places an activity by its time", () => {
    const [mark] = timelineOf([row(at(day, 14), 5, 4 * 3600)]).marks;
    expect(mark).toMatchObject({ start: 0.5, width: 0.25 });
  });
});

const session = (date: string, verdict: Verdict, runDay?: string) =>
  ({
    status: { session: { date }, run: runDay ? { day: runDay } : null, check: { verdict } },
  }) as PlanSession;

describe("the sessions", () => {
  it("belong to the day of their run, else to the planned one", () => {
    const week = periodOf("week", "2026-12-24");
    const moved = session("2026-12-20", "done", "2026-12-21");
    const away = session("2026-12-27", "done", "2026-12-28");
    const planned = session("2026-12-27", "planned");
    expect(sessionsOf([planned, moved, away], week)).toEqual([moved, planned]);
  });

  it("mark a day with what wasn't as planned first", () => {
    const mark = (...verdicts: Verdict[]) => markOf(verdicts.map((v) => session("x", v)));
    expect(mark()).toEqual({ verdict: null, isPlanned: false });
    expect(mark("planned")).toEqual({ verdict: null, isPlanned: true });
    expect(mark("done", "tooHard", "missed")).toEqual({ verdict: "tooHard", isPlanned: false });
    expect(mark("done", "planned")).toEqual({ verdict: "done", isPlanned: true });
  });
});

describe("the goals", () => {
  const goal = (
    period: string,
    start: string,
    { days = null as number | null, view = "All", achieved = true, metric = "distance" } = {},
  ) =>
    ({
      goal: { view, spec: { period, days, metric } },
      status: "active",
      asOf: null,
      current: { start: dayStart(start), achievedAt: achieved ? 1 : null },
    }) as GoalProgress;

  it("are reached in just the period shown", () => {
    const month = goal("month", "2026-12-01");
    const week = goal("week", "2026-12-21");
    const day = goal("days", TODAY, { days: 1 });
    const others = [
      goal("days", "2026-12-21", { days: 7 }),
      goal("days", "2026-12-01", { days: 31 }),
      goal("month", "2026-11-01"),
      goal("month", "2026-12-01", { achieved: false }),
      goal("year", "2026-01-01"),
    ];
    const all = [month, week, day, ...others];
    expect(reachedGoals(all, periodOf("month", TODAY), "All")).toEqual([month]);
    expect(reachedGoals(all, periodOf("week", TODAY), "All")).toEqual([week]);
    expect(reachedGoals(all, periodOf("day", TODAY), "All")).toEqual([day]);
    expect(reachedGoals(all, periodOf("month", TODAY), "Running")).toEqual([]);
  });

  it("are open while they run and aren't reached, what only the iPhone knows last", () => {
    const steps = goal("days", TODAY, { days: 1, metric: "steps", achieved: false });
    const rides = goal("week", "2026-12-21", { view: "Cycling", achieved: false });
    const over = { ...rides, status: "missed" } as GoalProgress;
    const all = [steps, rides, over, goal("week", "2026-12-21")];
    expect(openGoals(all, "All")).toEqual([rides, steps]);
    expect(openGoals(all, "Cycling")).toEqual([rides]);
    expect(openGoals(all, "Running")).toEqual([]);
  });
});
