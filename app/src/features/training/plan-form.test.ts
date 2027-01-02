import { describe, expect, it } from "vitest";

import type { Baseline } from "@/bindings/Baseline";
import type { PlanWarning } from "@/bindings/PlanWarning";
import type { Preview } from "@/bindings/Preview";

import {
  emptyPlanForm,
  firstTargetTime,
  goalOfPlan,
  nextMonday,
  planGaps,
  planInput,
  toggleDay,
  warningTexts,
  type PlanForm,
} from "./plan-form";

// Sunday, November 15.
const form = emptyPlanForm(new Date(2026, 10, 15));

describe("the form for a plan", () => {
  it("starts on the next Monday", () => {
    expect([15, 16, 17].map((day) => nextMonday(new Date(2026, 10, day)))).toEqual([
      "2026-11-16",
      "2026-11-16",
      "2026-11-23",
    ]);
  });

  it("becomes a plan named after its target", () => {
    expect(planInput({ ...form, race: "half", targetTime: 6300 })).toEqual({
      name: "Half marathon in 1:45:00",
      target: "race",
      distance: 21.0975,
      targetTime: 6300,
      start: "2026-11-16",
      weeks: 8,
      days: [1, 3, 6],
      longDay: 6,
    });
    expect(planInput({ ...form, race: "custom", otherKm: 15.5 }).distance).toBe(15.5);
  });

  it("forgets the race for another target", () => {
    const input = planInput({ ...form, target: "shape", race: "half", targetTime: 6300 });
    expect(input).toMatchObject({ name: "Get in shape", distance: null, targetTime: null });
  });

  it.each<[string, Partial<PlanForm>, string[]]>([
    ["nothing changed", {}, []],
    ["no distance", { race: "custom" }, ["distance"]],
    ["less than a kilometer", { race: "custom", otherKm: 0.9 }, ["distance"]],
    ["the shortest", { race: "custom", otherKm: 1 }, []],
    ["the longest", { race: "custom", otherKm: 100 }, []],
    ["too far", { race: "custom", otherKm: 101 }, ["distance"]],
    ["no distance, but no race either", { target: "shape", race: "custom" }, []],
    ["no start", { start: "" }, ["start"]],
    ["no weeks", { weeks: null }, ["weeks"]],
    ["zero weeks", { weeks: 0 }, ["weeks"]],
    ["one week", { weeks: 1 }, []],
    ["the most weeks", { weeks: 52 }, []],
    ["too many weeks", { weeks: 53 }, ["weeks"]],
  ])("knows its gaps: %s", (_, change, gaps) => {
    expect(planGaps({ ...form, ...change })).toEqual(gaps);
  });

  it("always keeps a training day and a long run on one", () => {
    expect(toggleDay(form, 0)).toMatchObject({ days: [0, 1, 3, 6], longDay: 6 });
    expect(toggleDay(form, 3)).toMatchObject({ days: [1, 6], longDay: 6 });
    expect(toggleDay(form, 6)).toMatchObject({ days: [1, 3], longDay: 3 });
    expect(toggleDay({ ...form, days: [2], longDay: 2 }, 2)).toMatchObject({ days: [2] });
  });

  it("starts a target time at 6:00 per km", () => {
    expect(firstTargetTime(form)).toBe(3600);
    expect(firstTargetTime({ ...form, race: "custom" })).toBeUndefined();
    expect(firstTargetTime({ ...form, race: "custom", otherKm: 0.1 })).toBe(300);
  });

  it("says which goal goes with it", () => {
    const preview = { goalKm: 10, end: "2027-01-24" } as Preview;
    const goal = (change: Partial<PlanForm>) =>
      goalOfPlan(planInput({ ...form, ...change }), preview);
    expect(goal({})).toBe("10 km in one run by January 24");
    expect(goal({ targetTime: 2700 })).toBe("10 km in under 45:00 by January 24");
    expect(goal({ target: "fitness" })).toBe("10 km every week until January 24");
  });
});

// The texts of the iPhone app for the same plans.
describe("a warning", () => {
  const baseline = { weeklyKm: 4, vdot: 48 } as Baseline;
  const texts = (warning: PlanWarning, change: Partial<PlanForm> = {}) =>
    warningTexts(warning, planInput({ ...form, ...change }), baseline);

  it("is about a short plan", () => {
    expect(texts({ code: "tooShort", weeks: 6 }, { weeks: 4 })).toEqual({
      title: "Short plan",
      text: "Plans for 10 km usually take 6 weeks or more. Yours has 4.",
      action: { label: "Change weeks", field: "weeks" },
    });
  });

  it("is about little running, and says how the plan starts", () => {
    const text = "10 km usually build on about 15 km a week, you run 4 at the moment.";
    const low = (earlier: boolean, weeks: number) =>
      texts({ code: "lowVolume", km: 15, earlier }, { weeks });
    expect(low(false, 8)).toEqual({
      title: "Little running",
      text: `${text} The plan starts gently.`,
    });
    expect(low(true, 8).text).toBe(`${text} Before that you ran more, and the plan builds on it.`);
    expect([low(false, 1).text, low(true, 1).text]).toEqual([text, text]);
  });

  it("is about missing paces, with what gives some", () => {
    const none = (change: Partial<PlanForm>) => texts({ code: "noPaces" }, change);
    expect(none({})).toEqual({
      title: "No paces yet",
      text: "There are too few runs for paces, so the sessions only have distances. With a target time they get paces.",
      action: { label: "Set target time", field: "targetTime" },
    });
    expect(none({ targetTime: 36000 })).toEqual({
      title: "No paces yet",
      text: "There are too few runs for paces, and this target time gives none, either. Easy and long runs only have distances.",
      action: { label: "Change target time", field: "targetTime" },
    });
    expect(none({ target: "shape" })).toEqual({
      title: "No paces yet",
      text: "There are too few runs for paces, so the sessions only have distances. Only for a race can you set a target time that gives them paces.",
      action: { label: "Change target", field: "target" },
    });
  });

  it("is about an ambitious time", () => {
    expect(texts({ code: "ambitious", vdot: 55 }, { targetTime: 2280 })).toEqual({
      title: "Ambitious target time",
      text: "38:00 needs a VO2max of about 55, yours is 48. The training starts where you are.",
      action: { label: "Change target time", field: "targetTime" },
    });
  });
});
