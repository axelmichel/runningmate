import { describe, expect, it } from "vitest";

import type { GoalProgress } from "@/bindings/GoalProgress";
import type { GoalSpec } from "@/bindings/GoalSpec";

import {
  daysLeft,
  describeGoal,
  emptyGoalForm,
  formatGoalValue,
  goalForm,
  goalGap,
  goalHint,
  goalInput,
  isKnownHere,
  spansFor,
  stepsAsOf,
  streakText,
  windowPercent,
  withMetric,
  type GoalForm,
} from "./goal-math";

const form = (change: Partial<GoalForm>): GoalForm => ({
  ...emptyGoalForm(new Date(2025, 10, 3)),
  metric: "distance",
  target: 100,
  span: "month",
  ...change,
});

const spec = (change: Partial<GoalSpec>): GoalSpec => ({
  metric: "distance",
  target: 100,
  perActivity: false,
  period: "month",
  repeat: true,
  ...change,
});

describe("goal form", () => {
  it("starts today and suggests no goal", () => {
    expect(emptyGoalForm(new Date(2025, 10, 3))).toMatchObject({
      start: "2025-11-03",
      end: null,
      metric: null,
      target: null,
      span: null,
      days: null,
    });
  });

  it("says what is missing, in the order of the fields", () => {
    const empty = emptyGoalForm(new Date(2025, 10, 3));
    expect(goalGap(empty)).toBe("What do you want to reach?");
    expect(goalGap({ ...empty, metric: "distance" })).toBe("Enter a target");
    expect(goalGap({ ...empty, metric: "distance", target: 5 })).toBe("Choose a period");
    expect(goalGap(form({}))).toBeNull();
    expect(goalGap(form({ target: 0 }))).toBe("Enter a target");
  });

  it.each([
    [null, false],
    [0, false],
    [1, true],
    [3650, true],
    [3651, false],
  ])("takes %s days: %s", (days, isGoal) => {
    expect(goalGap(form({ span: "days", days }))).toBe(isGoal ? null : "Enter 1 to 3650 days");
    // Only that span asks for them.
    expect(goalGap(form({ span: "week", days }))).toBeNull();
  });

  it.each([
    ["2025-11-03", null, null],
    ["2025-11-03", "2025-11-03", null],
    ["2025-11-01", "2025-11-30", null],
    ["2025-11-03", "2025-11-02", "The end can't be before the start"],
    // A year typed with two digits is not a date yet.
    ["2025-11-03", "0025-11-30", "Pick an end date"],
    ["2025-11-03", "", "Pick an end date"],
    ["", null, "Pick a start date"],
  ])("from %s to %s: %s", (start, end, gap) => {
    expect(goalGap(form({ start, end }))).toBe(gap);
  });

  it("turns the form into what the backend stores", () => {
    expect(goalInput(form({ metric: "duration", target: 5400, span: "days", days: 10 }))).toEqual({
      name: "1 h 30 min every 10 days",
      view: "All",
      spec: {
        metric: "duration",
        target: 5400,
        perActivity: false,
        period: "days",
        days: 10,
        repeat: true,
      },
      start: "2025-11-03",
      end: null,
    });
    const fast = goalInput(
      form({
        name: " 10 k ",
        view: "Running",
        target: 10,
        perActivity: true,
        maxDuration: 3000,
        span: "open",
        end: "2025-12-31",
      }),
    );
    expect(fast.name).toBe("10 k");
    expect(fast.spec).toEqual({
      metric: "distance",
      target: 10,
      perActivity: true,
      maxDuration: 3000,
      period: "open",
      repeat: false,
    });
    expect(fast.end).toBe("2025-12-31");
    // A number of activities is always a total, and only one activity can have a time limit.
    const single = { target: 3, perActivity: true, maxDuration: 3000 };
    const { spec: count } = goalInput(form({ metric: "count", ...single }));
    expect([count.perActivity, count.maxDuration]).toEqual([false, undefined]);
    expect(
      goalInput(form({ perActivity: false, maxDuration: 3000 })).spec.maxDuration,
    ).toBeUndefined();
    expect(goalInput(form({ metric: "duration", ...single })).spec.maxDuration).toBeUndefined();
  });

  it("has steps for a day, a week or a month, without sport", () => {
    expect(spansFor("steps").map(({ span }) => span)).toEqual(["day", "week", "month"]);
    const ride = form({ view: "Cycling", perActivity: true, maxDuration: 3600, span: "day" });
    const steps = { ...withMetric(ride, "steps"), target: 10000 };
    expect(goalGap(steps)).toBeNull();
    expect(goalInput(steps)).toMatchObject({
      name: "10,000 steps every day",
      view: "All",
      spec: { metric: "steps", target: 10000, perActivity: false, period: "days", days: 1 },
    });
    expect(goalInput(steps).spec.maxDuration).toBeUndefined();
  });

  it("forgets what was entered for another kind", () => {
    const run = form({ span: "month", target: 10, maxDuration: 3000 });
    expect(withMetric(run, "steps")).toMatchObject({
      target: null,
      maxDuration: null,
      span: "month",
    });
    expect(withMetric(run, "distance")).toBe(run);
    // Steps have no years, everything else does.
    expect(withMetric(form({ span: "year" }), "steps").span).toBeNull();
    expect(withMetric(form({ span: "year" }), "count").span).toBe("year");
  });

  it.each([
    ["days", 10],
    ["day", null],
    ["week", null],
  ] as const)("round-trips a stored goal per %s", (span, days) => {
    const input = goalInput(form({ metric: "duration", target: 18000, span, days }));
    const stored = { id: 1, archived: false, created: 0, ...input };
    expect(goalForm(stored).span).toBe(span);
    expect(goalInput(goalForm(stored))).toEqual(input);
  });

  it("names a changed goal anew, unless the name was typed", () => {
    const stored = { id: 1, archived: false, created: 0, ...goalInput(form({})) };
    const renamed = (name: string) =>
      goalInput({ ...goalForm({ ...stored, name }), target: 120 }).name;
    expect(renamed("100 km every month")).toBe("120 km every month");
    expect(renamed("Autumn")).toBe("Autumn");
  });
});

describe("goal texts", () => {
  it("formats values with their unit", () => {
    expect(formatGoalValue("distance", 100)).toBe("100 km");
    expect(formatGoalValue("distance", 21.1)).toBe("21.1 km");
    expect(formatGoalValue("distance", 42.195)).toBe("42.20 km");
    expect(formatGoalValue("duration", 18000)).toBe("5 h");
    expect(formatGoalValue("duration", 5400)).toBe("1 h 30 min");
    expect(formatGoalValue("elevation", 1000)).toBe("1,000 m");
    expect(formatGoalValue("count", 3)).toBe("3");
  });

  it("describes a goal", () => {
    expect(describeGoal(spec({}))).toBe("100 km every month");
    expect(describeGoal(spec({ metric: "count", target: 3, period: "week" }))).toBe(
      "3 activities every week",
    );
    expect(
      describeGoal(
        spec({ target: 10, perActivity: true, maxDuration: 3000, period: "open", repeat: false }),
      ),
    ).toBe("10 km in under 0:50:00 in one activity");
    expect(describeGoal(spec({ metric: "elevation", target: 500, period: "days", days: 1 }))).toBe(
      "500 m climbed every day",
    );
    expect(describeGoal(spec({ period: "days", days: 30, repeat: false }))).toBe(
      "100 km in 30 days",
    );
  });
});

describe("a streak", () => {
  it.each([
    [{ period: "week" }, 2, "2 weeks"],
    [{ period: "week" }, 1, "1 week"],
    [{ period: "month" }, 3, "3 months"],
    [{ period: "year" }, 0, "0 years"],
    [{ period: "days", days: 1 }, 5, "5 days"],
    [{ period: "days", days: 10 }, 5, "5 periods"],
  ] as const)("in %o of %i is %s", (change, count, text) => {
    expect(streakText(spec(change), count)).toBe(text);
  });
});

describe("goal progress", () => {
  const window = {
    start: 0,
    end: 7 * 86400,
    value: 40,
    activities: 2,
    achievedAt: null,
    achievedActivityId: null,
  };

  it("caps the share of the target", () => {
    expect(windowPercent(spec({}), window)).toBe(40);
    expect(windowPercent(spec({}), { ...window, value: 140 })).toBe(100);
    expect(windowPercent(spec({}), { ...window, achievedAt: 10 })).toBe(100);
  });

  it("counts the days left", () => {
    expect(daysLeft(window, 0)).toBe(7);
    expect(daysLeft(window, 6 * 86400 + 1)).toBe(1);
    expect(daysLeft(window, 7 * 86400)).toBeNull();
    expect(daysLeft({ ...window, end: null }, 0)).toBeNull();
  });

  it("says what is left to do", () => {
    const progress: GoalProgress = {
      goal: {
        id: 1,
        name: "Monthly",
        view: "All",
        spec: spec({}),
        start: "2025-11-01",
        end: null,
        archived: false,
        created: 0,
      },
      asOf: null,
      status: "active",
      current: window,
      history: [],
      achieved: 0,
      windows: 0,
      streak: 0,
      hits: 0,
      lastHit: null,
      bestDuration: null,
    };
    expect(goalHint(progress, 5 * 86400)).toBe("60 km to go · 2 days left");
    expect(goalHint({ ...progress, status: "missed" }, 0)).toBe("Missed");
    // What is left of the steps is only known once the iPhone sent them.
    const steps = spec({ metric: "steps", target: 10000 });
    const unknown = { ...progress, goal: { ...progress.goal, spec: steps } };
    const known = { ...unknown, asOf: 5 * 86400 };
    expect([unknown, known, progress].map(isKnownHere)).toEqual([false, true, true]);
    expect(goalHint(unknown, 5 * 86400)).toBe("2 days left");
    expect(goalHint(known, 5 * 86400)).toBe("9,960 to go · 2 days left");
    expect([unknown, known, progress].map((it) => stepsAsOf(it) !== null)).toEqual([
      false,
      true,
      false,
    ]);
  });
});
