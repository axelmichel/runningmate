import { describe, expect, it } from "vitest";

import {
  addDays,
  firstPlan,
  phaseText,
  plansInRow,
  sessionDetail,
  structureLabel,
  targetLabel,
  weekOf,
  weekdayOf,
} from "./training-math";

import type { PlanStatus } from "@/bindings/PlanStatus";
import type { PlanSummary } from "@/bindings/PlanSummary";

const summary = (id: number, status: PlanStatus, archived = false) =>
  ({ plan: { id, archived }, status }) as PlanSummary;

describe("training math", () => {
  it("counts days and weekdays in local time", () => {
    expect(addDays("2026-12-30", 3)).toBe("2027-01-02");
    expect(addDays("2026-03-01", -1)).toBe("2026-02-28");
    expect(weekdayOf("2026-11-16")).toBe(0);
    expect(weekdayOf("2026-11-22")).toBe(6);
  });

  it("describes sessions", () => {
    expect(structureLabel({ reps: 6, metres: 800, rest: 120 })).toBe("6 × 800 m");
    expect(structureLabel({ reps: 5, metres: 1000, rest: 180 })).toBe("5 × 1 km");
    expect(structureLabel({ reps: 1, seconds: 1200, rest: 0 })).toBe("20 min");
    expect(
      sessionDetail({
        distance: 9,
        pace: { fast: 230, slow: 236 },
        structure: { reps: 5, metres: 1000, rest: 180 },
      }),
    ).toBe("9 km · 5 × 1 km @ 3:50–3:56 /km");
    expect(sessionDetail({ distance: 7.5, pace: null, structure: null })).toBe("7.5 km");
  });

  it("names the target", () => {
    expect(targetLabel({ target: "race", distance: 10, targetTime: null })).toBe("10 km");
    expect(targetLabel({ target: "race", distance: 42.195, targetTime: 12600 })).toBe(
      "Marathon in 3:30:00",
    );
    expect(targetLabel({ target: "fitness", distance: null, targetTime: null })).toBe(
      "More fitness",
    );
  });

  it("puts the plans side by side: active, planned with the next one first, ended", () => {
    const newestFirst = [
      summary(6, "upcoming"),
      summary(5, "upcoming"),
      summary(4, "active"),
      summary(3, "active", true),
      summary(2, "finished"),
      summary(1, "finished"),
    ];
    const ids = plansInRow(newestFirst).map(({ plan }) => plan.id);
    expect(ids).toEqual([4, 3, 5, 6, 2, 1]);
  });

  it("shows an archived plan first only without another one", () => {
    expect(firstPlan([])).toBeNull();
    expect(firstPlan([summary(1, "active", true), summary(2, "finished")])).toBe(2);
    expect(firstPlan([summary(1, "active", true)])).toBe(1);
  });

  it("knows the week of a day, at most the first or last one", () => {
    const plan = { start: "2026-12-07", weeks: 2 };
    expect(
      ["2026-12-01", "2026-12-07", "2026-12-13", "2026-12-14", "2026-12-20", "2026-12-21"].map(
        (day) => weekOf(plan, day),
      ),
    ).toEqual([0, 0, 0, 1, 1, 1]);
  });

  it("says that a week is easier, but not twice", () => {
    expect(phaseText({ phase: "build", easier: false })).toBe("Build");
    expect(phaseText({ phase: "build", easier: true })).toBe("Build, easier");
    expect(phaseText({ phase: "recovery", easier: true })).toBe("Easier week");
  });
});
