import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { close, element, elements, show } from "@/test/app-window";
import { answers, asked, calls, loaded, outdated, resetBackend, textOf } from "@/test/backend";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("@tanstack/react-query", async () => (await import("@/test/backend")).queries);
vi.mock("@tauri-apps/api/core", async () => ({
  invoke: (await import("@/test/backend")).command,
}));
const nothing = vi.hoisted(() => (name: string) => () => ({ [name]: () => null }));
vi.mock("@/components/rename-dialog", nothing("RenameDialog"));
vi.mock("./coach-note", nothing("CoachNote"));
vi.mock("./plan-wizard-dialog", nothing("PlanWizardDialog"));
vi.mock("./session-dialog", nothing("SessionDialog"));
vi.mock("@/features/detail/activity-page", nothing("ActivityPage"));

const { RenameDialog } = await import("@/components/rename-dialog");
const { AlertDialogAction } = await import("@/components/ui/alert-dialog");
const { Badge } = await import("@/components/ui/badge");
const { Checkbox } = await import("@/components/ui/checkbox");
const { CoachNote } = await import("./coach-note");
const { PlanWizardDialog } = await import("./plan-wizard-dialog");
const { SessionDialog } = await import("./session-dialog");
const { TrainingPage } = await import("./training-page");

type Status = "upcoming" | "active" | "finished";
const summaryOf = (id: number, status: Status, start: string, end: string, archived = false) => ({
  plan: {
    id,
    name: `Plan ${id}`,
    target: "race",
    distance: 10,
    targetTime: null,
    start,
    end,
    weeks: 2,
    archived,
  },
  status,
  sessions: 3,
  trained: 2,
  done: 1,
  missed: 1,
  plannedKm: 21,
  doneKm: 11.1,
});
const active = summaryOf(1, "active", "2026-12-21", "2027-01-03");
const planned = summaryOf(2, "upcoming", "2027-02-01", "2027-02-14");
const ended = summaryOf(3, "finished", "2026-10-12", "2026-10-25");

const sessionOf = (id: number, date: string, verdict: string, own = {}) => ({
  session: { id, date, kind: "easy", distance: 5.5, pace: null, structure: null, note: "", ...own },
  check: { verdict },
  run: null as object | null,
});
const detailOf = (summary: ReturnType<typeof summaryOf>, own = {}) => ({
  summary,
  sessions: [
    {
      ...sessionOf(1, "2026-12-22", "done"),
      run: { id: 7, distance: 5, duration: 1500 },
    },
    sessionOf(2, "2026-12-23", "missed"),
    sessionOf(3, "2026-12-26", "planned", { note: "Park" }),
  ],
  weeks: [
    { week: 0, start: "2026-12-21", phase: "base", easier: false, plannedKm: 11, doneKm: 5 },
    { week: 1, start: "2026-12-28", phase: "taper", easier: true, plannedKm: 10, doneKm: 0 },
  ],
  paces: null,
  racePace: null,
  goal: null,
  ...own,
});

const open = () => textOf(show(<TrainingPage />));
const button = (label: string) =>
  element(
    (e) => e.type === "button" && [e.props.children, e.props["aria-label"]].flat().includes(label),
  ).props;
/** A button by the text in it, such as a plan or what can be done with one. */
const press = (matches: (label: string) => boolean) => {
  const found = elements(
    (e) => e.type === "button" && matches(JSON.stringify(e.props.children ?? "")),
  );
  expect(found).toHaveLength(1);
  (found[0].props.onClick as () => void)();
};
const settled = () => new Promise((resolve) => setImmediate(resolve));
/** The plan whose sessions are asked for. */
const chosen = () => asked["training/plan"].queryKey[2];

beforeEach(() => {
  vi.useFakeTimers({ toFake: ["Date"], now: new Date(2026, 11, 24, 12) });
  close();
  resetBackend();
  Object.assign(loaded, {
    "training/plans": [planned, active, ended],
    "training/plan": detailOf(active),
  });
});
afterEach(() => void vi.useRealTimers());

describe("the plans", () => {
  it("are side by side, with how each stands, and the first one is shown", () => {
    const page = open();
    expect(page).toContain(
      "|Plan 1|Active · Week 1 of 2|Plan 2|Planned · from Mon, Feb 1|Plan 3|Ended · Oct 25|",
    );
    expect(chosen()).toBe(1);
    press((label) => label.includes("Plan 3"));
    show();
    expect(chosen()).toBe(3);
  });

  it("include archived ones when asked for", () => {
    open();
    expect(asked["training/plans"].queryKey[2]).toBe(false);
    (element((e) => e.type === Checkbox).props.onCheckedChange as (on: boolean) => void)(true);
    show();
    expect(asked["training/plans"].queryKey[2]).toBe(true);
    loaded["training/plans"] = [summaryOf(4, "active", "2026-12-21", "2027-01-03", true)];
    close();
    expect(open()).toContain("|Plan 4|Archived|");
    expect(chosen()).toBe(4);
  });

  it("may be missing", () => {
    loaded["training/plans"] = [];
    expect(open()).toContain("No training plan yet.");
    expect(chosen()).toBeNull();
  });

  it("show a new one once it is made", () => {
    open();
    button("New training plan");
    const wizard = () => element((e) => e.type === PlanWizardDialog).props;
    expect(wizard().open).toBe(false);
    (button("New training plan").onClick as () => void)();
    show();
    expect(wizard().open).toBe(true);
    (wizard().onClose as (plan: object) => void)({ id: 2 });
    show();
    expect([wizard().open, chosen()]).toEqual([false, 2]);
  });
});

describe("the plan shown", () => {
  it("has its dates, how it goes and its weeks", () => {
    const page = open();
    expect(page).toContain("|Sun, January 3 · in 10 days|10 km|Active|");
    expect(page).toContain("|1|as planned|0|differently|1|missed|11.1 km|of 21|");
    expect(page).toContain("|Week 2|Taper, easier|0 / 10 km|");
    expect(page).toContain("|22|Easy run|5 km of 5.5|");
    expect(page).toContain("|26|Easy run|5.5 km|Park|");
    expect(element((e) => e.type === CoachNote).props).toMatchObject({
      planId: 1,
      week: 0,
      isNow: true,
    });
  });

  it("counts what is planned before it starts", () => {
    loaded["training/plan"] = detailOf(planned);
    const page = open();
    expect(page).toContain("|Sun, February 14 · in 52 days|");
    expect(page).toContain("|3|sessions|2|weeks|21 km|planned|");
  });

  it("says when it was once it is over, and is no longer adapted", () => {
    loaded["training/plan"] = detailOf(ended);
    expect(open()).toContain("|Oct 12 – Oct 25 · 2 weeks|10 km|Ended|");
    expect(element((e) => e.type === CoachNote).props).toMatchObject({ week: 1, isNow: false });
    const adapt = () => elements((e) => e.props.label === "Adapt plan")[0].props.disabled;
    expect(adapt()).toBe(true);
    loaded["training/plan"] = detailOf(active);
    show();
    expect(adapt()).toBe(false);
  });

  it("has the paces there are", () => {
    const pace = { fast: 300, slow: 310 };
    const paces = { easy: pace, threshold: pace, interval: pace, marathon: pace };
    const names = (own: object) => {
      close();
      loaded["training/plan"] = detailOf(active, own);
      const all = ["Easy", "Threshold", "Race", "Intervals", "Marathon pace"];
      return all.filter((name) => open().includes(`|5:00–5:10|${name}|`));
    };
    expect(names({})).toEqual([]);
    expect(names({ racePace: pace })).toEqual(["Race"]);
    expect(names({ paces })).toEqual(["Easy", "Threshold", "Intervals", "Marathon pace"]);
    expect(names({ paces, racePace: pace })).toHaveLength(5);
  });

  it("has a mark at the week it is in, and none before its start or after its end", () => {
    const marks = (summary: ReturnType<typeof summaryOf>) => {
      close();
      loaded["training/plan"] = detailOf(summary);
      open();
      return elements((e) => String(e.props.className).includes("border-t-foreground")).map(
        ({ props }) => props.style,
      );
    };
    expect(marks(active)).toEqual([{ left: "25%" }]);
    expect(marks(planned)).toEqual([]);
    expect(marks(ended)).toEqual([]);
  });

  it("says what it is for unless its name does, and its goal", () => {
    expect(open()).toContain("days|10 km|Active|");
    expect(elements((e) => e.type === Badge)).toEqual([]);
    const own = { ...active, plan: { ...active.plan, name: "10 km" } };
    loaded["training/plan"] = detailOf(own, { goal: { name: "Under 50" } });
    const page = open();
    expect(page).toContain("days|Active|Under 50|");
    expect(element((e) => e.type === Badge).props.title).toBe("Matching goal");
  });

  it("takes no sessions after its last day", () => {
    const plan = { ...active.plan, end: "2027-01-01" };
    loaded["training/plan"] = detailOf({ ...active, plan });
    open();
    expect(elements((e) => e.type === "button" && e.props.title === "Add session")).toHaveLength(
      12,
    );
  });

  it("opens a session, and adds one on a day", () => {
    open();
    const dialog = () => element((e) => e.type === SessionDialog).props;
    expect(dialog().open).toBe(false);
    const [first] = elements(
      (e) =>
        e.type === "button" && String(e.props["aria-label"]).startsWith("Tuesday, December 22"),
    );
    (first.props.onClick as () => void)();
    show();
    expect(dialog()).toMatchObject({ open: true, planId: 1, status: { session: { id: 1 } } });
    (dialog().onClose as () => void)();
    show();
    expect(dialog().open).toBe(false);
    const adds = elements((e) => e.type === "button" && e.props.title === "Add session");
    expect(adds).toHaveLength(14);
    (adds[4].props.onClick as () => void)();
    show();
    expect(dialog()).toMatchObject({ open: true, status: null, date: "2026-12-25" });
    (dialog().onClose as () => void)();
    show();
    expect(dialog().open).toBe(false);
  });
});

describe("what can be done with a plan", () => {
  it("is to adapt, archive or restore it", async () => {
    open();
    press((label) => label.includes("Adapt plan"));
    await settled();
    expect(outdated).toEqual(["training"]);
    press((label) => label.includes("Hides it"));
    await settled();
    expect(outdated).toEqual(["training", "training"]);
    loaded["training/plan"] = detailOf({ ...active, plan: { ...active.plan, archived: true } });
    show();
    press((label) => label.includes("Shows it"));
    await settled();
    expect(calls).toEqual([
      ["adapt_training_plan", { id: 1 }],
      ["archive_training_plan", { id: 1, archived: true }],
      ["archive_training_plan", { id: 1, archived: false }],
    ]);
  });

  it("is to rename it", async () => {
    open();
    press((label) => label.includes("Rename"));
    show();
    const { name, onSave } = element((e) => e.type === RenameDialog).props;
    expect(name).toBe("Plan 1");
    (onSave as (name: string) => void)("Spring");
    await settled();
    expect(calls).toEqual([["rename_training_plan", { id: 1, name: "Spring" }]]);
    expect(outdated).toContain("training");
    show();
    expect(elements((e) => e.type === RenameDialog)).toEqual([]);
  });

  it("is to delete it, which gives way to the first one", async () => {
    open();
    press((label) => label.includes("Plan 3"));
    loaded["training/plan"] = detailOf(ended);
    show();
    (button("Delete plan").onClick as () => void)();
    show();
    expect(calls).toEqual([]);
    answers.delete_training_plan = null;
    (element((e) => e.type === AlertDialogAction).props.onClick as () => void)();
    await settled();
    expect(calls).toEqual([["delete_training_plan", { id: 3 }]]);
    expect(outdated).toEqual(["training"]);
    show();
    expect(chosen()).toBe(1);
  });
});
