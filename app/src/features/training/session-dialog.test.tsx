import type { ReactNode } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { SessionStatus } from "@/bindings/SessionStatus";
import { close, element, elements, show } from "@/test/app-window";
import { asked, calls, loaded, outdated, resetBackend, textOf } from "@/test/backend";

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
// The window it stands in is a portal, which has no place without a browser.
vi.mock("@/components/dialog-frame", async (original) => ({
  ...(await original<object>()),
  DialogFrame: ({ title, description, actions, children }: Record<string, ReactNode>) => (
    <>
      {title}|{description}
      {children}
      {actions}
    </>
  ),
}));
vi.mock("./coach-note", () => ({ CoachNote: () => null }));

const { AlertDialog, AlertDialogAction } = await import("@/components/ui/alert-dialog");
const { Choices } = await import("@/components/choice");
const { DialogFrame } = await import("@/components/dialog-frame");
const { RadioGroup } = await import("@/components/ui/radio-group");
const { Textarea } = await import("@/components/ui/textarea");
const { StepperRow } = await import("@/components/stepper-row");
const { CoachNote } = await import("./coach-note");
const { SessionDialog } = await import("./session-dialog");

const session = {
  id: 3,
  date: "2026-12-09",
  kind: "easy",
  distance: 8,
  pace: null,
  structure: null,
  note: "",
  activityId: null,
  unlinked: false,
  skipped: false,
};
const run = (id: number, day: string) => ({
  id,
  title: "Lake",
  day,
  distance: 8.42,
  duration: 2526,
  pace: 300,
  avgHeartRate: 140,
});
const statusOf = (own: object, ran: object | null = null) =>
  ({
    session: { ...session, ...own },
    run: ran,
    check: { verdict: ran ? "done" : "planned" },
  }) as unknown as SessionStatus;
const onClose = vi.fn();
const open = (status: SessionStatus | null) =>
  textOf(
    show(<SessionDialog open status={status} planId={5} date="2026-12-15" onClose={onClose} />),
  );
const click = (label: string) => {
  const { onClick } = element((e) => e.type === "button" && e.props.children === label).props;
  (onClick as () => void)();
  return textOf(show());
};
const choose = (label: string) => {
  const { options, onChange } = element(
    (e) =>
      e.type === Choices &&
      (e.props.options as { label: string }[]).some((option) => option.label === label),
  ).props as { options: { label: string; value: string }[]; onChange: (value: string) => void };
  onChange(options.find((option) => option.label === label)!.value);
  return textOf(show());
};
const settled = () => new Promise((resolve) => setTimeout(resolve));
const save = () => {
  (element((e) => e.type === DialogFrame).props.onSubmit as () => void)();
  return settled();
};
const enter = (name: string, value: number | null) => {
  const { onChange } = element((e) => e.type === StepperRow && e.props.name === name).props;
  (onChange as (value: number | null) => void)(value);
  return textOf(show());
};
const pick = (value: string) => {
  (element((e) => e.type === RadioGroup).props.onValueChange as (value: string) => void)(value);
  return textOf(show());
};
const setDate = (value: string) => {
  const { onChange } = element((e) => e.type === "input" && e.props.id === "session-date").props;
  (onChange as (event: object) => void)({ target: { value } });
  return textOf(show());
};

beforeEach(() => {
  // A day of another year is written with its year, so today is set.
  vi.useFakeTimers({ toFake: ["Date"], now: new Date(2026, 11, 15, 12) });
  close();
  resetBackend();
  onClose.mockClear();
  const week = { phase: "base", easier: false };
  Object.assign(loaded, {
    "training/plan": {
      summary: { plan: { start: "2026-12-07", end: "2026-12-20" } },
      weeks: [
        { ...week, week: 0, start: "2026-12-07" },
        { ...week, week: 1, start: "2026-12-14", easier: true },
      ],
    },
    "training/runs": { automatic: null, others: [] },
  });
});

describe("a session", () => {
  it("says its day and week, also as another date is entered", () => {
    expect(open(statusOf({}))).toContain("Wed, December 9|Week 1 of 2 · Base|");
    expect(setDate("2026-12-14")).toContain("Mon, December 14|Week 2 of 2 · Base, easier|");
    expect(setDate("2026-12-21")).toContain("Must lie within the plan");
    expect(setDate("")).toContain("Training|");
  });

  it("is stored with what changed", async () => {
    open(statusOf({}));
    enter("Distance", 9);
    await save();
    expect(calls).toMatchObject([
      [
        "change_training_session",
        { id: 3, change: { task: { distance: 9 }, run: null, skipped: null } },
      ],
    ]);
    expect(onClose).toHaveBeenCalledOnce();
    expect(outdated).toContain("training");
  });

  it("is stored with every value entered", async () => {
    open(statusOf({ kind: "intervals", structure: null }));
    choose("By distance");
    enter("Repetitions", 5.2);
    enter("Distance each", 800.4);
    enter("Rest", 90.3);
    enter("Pace from", 300);
    enter("Pace to", 310);
    const { onChange } = element((e) => e.type === Textarea).props;
    (onChange as (event: object) => void)({ target: { value: "Track" } });
    show();
    await save();
    choose("By time");
    enter("Time each", 2.5);
    await save();
    const tasks = calls.map(([, input]) => (input as { change: { task: object } }).change.task);
    const task = { note: "Track", pace: { fast: 300, slow: 310 } };
    expect(tasks).toMatchObject([
      { ...task, structure: { reps: 5, metres: 800, rest: 90 } },
      { ...task, structure: { reps: 5, seconds: 150, rest: 90 } },
    ]);
  });

  it("has limits that fit the plan and each other", () => {
    open(statusOf({}));
    const limits = (name: string) =>
      element((e) => e.type === StepperRow && e.props.name === name).props;
    const { min, max } = element((e) => e.type === "input" && e.props.id === "session-date").props;
    expect([min, max]).toEqual(["2026-12-07", "2026-12-20"]);
    expect(limits("Distance").most).toBe(200);
    expect([limits("Pace from"), limits("Pace to")]).toMatchObject([
      { first: 360, most: undefined, detail: undefined },
      { first: 360, least: undefined, detail: undefined },
    ]);
    enter("Pace from", 300);
    expect(limits("Pace to")).toMatchObject({ first: 300, least: 300, detail: "Still missing" });
    enter("Pace to", 320);
    enter("Pace from", null);
    expect(limits("Pace from")).toMatchObject({ first: 320, most: 320, detail: "Still missing" });
  });

  it("isn't stored as long as something is missing", async () => {
    open(statusOf({}));
    expect(enter("Distance", null)).toContain("Distance|Still missing");
    await save();
    expect(calls).toEqual([]);
    expect(enter("Distance", 201)).toContain("At most 200 km");
  });

  it.each([
    [false, "Skip"],
    [true, "Not skipped"],
  ])("that is skipped (%s) offers: %s", async (skipped, label) => {
    open(statusOf({ skipped }));
    click(label);
    await settled();
    expect(calls).toEqual([
      ["change_training_session", { id: 3, change: { task: null, run: null, skipped: !skipped } }],
    ]);
  });

  it("is deleted once that is confirmed", async () => {
    open(statusOf({}));
    const asks = () => element((e) => e.type === AlertDialog).props.open;
    expect(asks()).toBe(false);
    click("Delete session");
    expect(asks()).toBe(true);
    expect(calls).toEqual([]);
    (element((e) => e.type === AlertDialogAction).props.onClick as () => void)();
    await settled();
    expect(calls).toEqual([["delete_training_session", { id: 3 }]]);
    expect(onClose).toHaveBeenCalledOnce();
  });

  it("has fast parts for a tempo or interval run", () => {
    expect(open(statusOf({}))).not.toContain("Repetitions");
    expect(choose("Intervals")).toContain("Distance each");
    expect(choose("Tempo")).toContain("Time each");
    expect(choose("By distance")).toContain("Distance each");
  });

  it("is compared and explained with a run only", () => {
    const notes = () => elements((e) => e.type === CoachNote).map(({ props }) => props);
    expect(open(statusOf({}))).not.toContain("Done as planned");
    expect(notes()).toEqual([]);
    close();
    expect(open(statusOf({}, run(7, "2026-12-09")))).toContain("Done as planned");
    expect(notes()).toEqual([{ planId: 5, sessionId: 3 }]);
  });
});

describe("the run of a session", () => {
  it("is matched, another one or none", async () => {
    loaded["training/runs"] = {
      automatic: run(7, "2026-12-09"),
      others: [
        { run: run(8, "2026-12-10"), doneFor: null },
        { run: { ...run(9, "2026-12-11"), pace: null }, doneFor: "2026-12-11" },
      ],
    };
    const page = open(statusOf({}));
    expect(page).toContain("Match automatically|Run of Dec 9, 8.42 km");
    expect(page).toContain("Thu, Dec 10 · 8.42 km|5:00 /km");
    expect(page).toContain("Fri, Dec 11 · 8.42 km|Already belongs to Fri, Dec 11");
    pick("none");
    await save();
    pick("8");
    await save();
    pick("automatic");
    await save();
    const run_ = calls.map(([, input]) => (input as { change: { run: unknown } }).change.run);
    expect(run_).toEqual([
      { activityId: null, unlinked: true },
      { activityId: 8, unlinked: false },
      null,
    ]);
  });

  it("is looked for on the date and distance entered", async () => {
    open(statusOf({ activityId: 8 }));
    setDate("2026-12-14");
    enter("Distance", 12);
    await asked["training/runs"].queryFn();
    enter("Distance", null);
    await asked["training/runs"].queryFn();
    const asks = { id: 3, date: "2026-12-14", chosen: 8 };
    expect(calls).toEqual([
      ["training_run_choices", { ...asks, distance: 12 }],
      ["training_run_choices", { ...asks, distance: 0 }],
    ]);
    setDate("");
    expect(asked["training/runs"].enabled).toBe(false);
  });

  it("may be missing, which counts as missed once the day is over", () => {
    expect(open(statusOf({ date: "2020-01-01" }))).toContain("No matching run");
    expect(show()).toContain("Then counts as missed");
    setDate("2999-01-01");
    expect(show()).toContain("Counts as missed after its day");
  });
});

describe("a new session", () => {
  it("is added to the plan on its day", async () => {
    const page = open(null);
    expect(page).toContain("New session|Week 2 of 2");
    expect(page).not.toMatch(/Match automatically|Skip|Delete session/);
    await save();
    expect(calls).toEqual([]);
    enter("Distance", 6);
    await save();
    expect(calls).toMatchObject([
      ["add_training_session", { planId: 5, input: { date: "2026-12-15", distance: 6 } }],
    ]);
  });
});
