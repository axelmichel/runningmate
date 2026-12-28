import { describe, expect, it } from "vitest";

import type { TrainingSession } from "@/bindings/TrainingSession";

import {
  isTimed,
  sessionChange,
  sessionForm,
  sessionGap,
  sessionInput,
  type SessionForm,
} from "./session-form";

const session = {
  id: 1,
  date: "2026-12-24",
  kind: "easy",
  distance: 8,
  pace: { fast: 330, slow: 360 },
  structure: null,
  note: "Park",
  activityId: null,
  unlinked: false,
  skipped: false,
} as unknown as TrainingSession;
const form = sessionForm(session, session.date);
const plan: [string, string] = ["2026-12-07", "2027-01-03"];

describe("the form of a session", () => {
  it("is an easy run on its day for a new one, without a distance", () => {
    const added = sessionForm(undefined, "2026-12-25");
    expect(added).toMatchObject({ date: "2026-12-25", kind: "easy", distance: null });
    expect(sessionGap(added, plan)).toBe("distance");
  });

  it.each<[string, Partial<SessionForm>, string | null]>([
    ["nothing changed", {}, null],
    ["no date", { date: "" }, "date"],
    ["before the plan", { date: "2026-12-06" }, "date"],
    ["the first day", { date: "2026-12-07" }, null],
    ["the last day", { date: "2027-01-03" }, null],
    ["after the plan", { date: "2027-01-04" }, "date"],
    ["no distance", { distance: null }, "distance"],
    ["the longest", { distance: 200 }, null],
    ["too far", { distance: 200.5 }, "distance"],
    ["one end of the pace", { slow: null }, "pace"],
    ["no pace", { fast: null, slow: null }, null],
    ["no repetitions, but none are asked for", { reps: null }, null],
    ["no repetitions", { kind: "intervals", reps: null }, "repetitions"],
    ["no distance each", { kind: "intervals", metres: null }, "each"],
    ["no time each, which isn't used", { kind: "intervals", minutes: null }, null],
    ["no time each", { kind: "tempo", minutes: null }, "each"],
  ])("knows what is missing: %s", (_, change, gap) => {
    expect(sessionGap({ ...form, ...change }, plan)).toBe(gap);
  });

  it("puts the faster end of the pace first", () => {
    const pace = (fast: number, slow: number) => sessionInput({ ...form, fast, slow }).pace;
    expect(pace(360, 330)).toEqual({ fast: 330, slow: 360 });
    expect(pace(330, 330)).toEqual({ fast: 330, slow: 330 });
    expect(sessionInput({ ...form, fast: null, slow: null }).pace).toBeNull();
  });

  it("has fast parts only for a kind with some, a tempo run by time", () => {
    const structure = (change: Partial<SessionForm>) =>
      sessionInput({ ...form, ...change }).structure;
    expect(structure({})).toBeNull();
    expect(structure({ kind: "intervals" })).toEqual({ reps: 4, metres: 1000, rest: 120 });
    expect(structure({ kind: "tempo" })).toEqual({ reps: 4, seconds: 600, rest: 120 });
    expect(structure({ kind: "tempo", timed: false, rest: null })).toEqual({
      reps: 4,
      metres: 1000,
      rest: 0,
    });
    const timed = { ...session, structure: { reps: 1, seconds: 90, rest: 0 } };
    expect(isTimed(sessionForm(timed, ""))).toBe(true);
    expect(sessionForm(timed, "").minutes).toBe(1.5);
  });
});

describe("a change of a session", () => {
  it("holds only what differs", () => {
    const run = { activityId: 7, unlinked: false };
    expect(sessionChange(session, form)).toEqual({ task: null, run: null, skipped: null });
    expect(sessionChange(session, { ...form, run })).toEqual({ task: null, run, skipped: null });
    expect(sessionChange(session, form, true)).toEqual({ task: null, run: null, skipped: true });
    expect(sessionChange(session, { ...form, note: " Lake " })).toMatchObject({
      task: { distance: 8, note: "Lake" },
      run: null,
    });
  });

  it("knows a run that was chosen before", () => {
    const linked = { ...session, activityId: 7 };
    const automatic = { activityId: null, unlinked: false };
    const own = sessionForm(linked, session.date);
    expect(sessionChange(linked, own).run).toBeNull();
    expect(sessionChange(linked, { ...own, run: automatic }).run).toEqual(automatic);
  });
});
