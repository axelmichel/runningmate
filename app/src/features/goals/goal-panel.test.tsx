import { beforeEach, describe, expect, it, vi } from "vitest";

import type { Goal } from "@/bindings/Goal";
import { close, element, elements, show } from "@/test/app-window";
import { calls, outdated, resetBackend, textOf } from "@/test/backend";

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

const { AlertDialog, AlertDialogAction } = await import("@/components/ui/alert-dialog");
const { Checkbox } = await import("@/components/ui/checkbox");
const { SwitchRow } = await import("@/components/form-parts");
const { StepperRow } = await import("@/components/stepper-row");
const { Button } = await import("@/components/ui/button");
const { GoalPanel } = await import("./goal-panel");

const goal: Goal = {
  id: 7,
  name: "Autumn",
  view: "Running",
  spec: { metric: "distance", target: 10, perActivity: false, period: "week", repeat: true },
  start: "2026-01-01",
  end: null,
  archived: false,
  created: 0,
};
const onDone = vi.fn();
const open = (own: Goal | null) => show(<GoalPanel goal={own} onDone={onDone} />);
const click = (label: string) => {
  const { onClick } = element(
    (e) => e.type === "button" && [e.props.children, e.props["aria-label"]].flat().includes(label),
  ).props;
  (onClick as () => void)();
  return textOf(show());
};
const row = (name: string) => element((e) => e.type === StepperRow && e.props.name === name).props;
const enter = (name: string, value: number | null) => {
  (row(name).onChange as (value: number | null) => void)(value);
  return textOf(show());
};
const field = (id: string) =>
  element((e) => e.type === "input" && e.props.id === `goal-${id}`).props;
const type = (id: string, value: string) => {
  (field(id).onChange as (event: object) => void)({ target: { value } });
  return textOf(show());
};
const settled = () => new Promise((resolve) => setTimeout(resolve));
const preventDefault = vi.fn();
const submit = () => {
  (element((e) => e.type === "form").props.onSubmit as (event: object) => void)({ preventDefault });
  show();
  return settled();
};
const canSubmit = () =>
  !element((e) => e.type === Button && e.props.type === "submit").props.disabled;

beforeEach(() => {
  close();
  resetBackend();
  onDone.mockClear();
});

describe("a new goal", () => {
  it("asks for what is missing next, and is only created without a gap", async () => {
    expect(textOf(open(null))).toContain("Your goal|What do you want to reach?");
    expect(click("Distance")).toContain("Your goal|Enter a target");
    expect(click("Increase: Distance")).toContain("Your goal|Choose a period");
    await submit();
    expect([canSubmit(), calls]).toEqual([false, []]);
    expect(click("Month")).toContain("Your goal|5 km every month");
    expect(canSubmit()).toBe(true);
    await submit();
    expect(calls).toMatchObject([
      [
        "create_goal",
        { input: { name: "5 km every month", spec: { target: 5, period: "month" } } },
      ],
    ]);
    expect(onDone).toHaveBeenCalledOnce();
  });

  it("begins again once it is made", async () => {
    const made = () => elements((e) => e.key?.startsWith("new-")).map(({ key }) => key);
    open(null);
    const before = made();
    click("Steps");
    click("Increase: Steps");
    click("Day");
    await submit();
    // Without this the page would be loaded again.
    expect(preventDefault).toHaveBeenCalled();
    show();
    expect(made()).toHaveLength(1);
    expect(made()).not.toEqual(before);
    expect(outdated).toContain("goals");
  });

  it("is stored with every value entered", async () => {
    open(null);
    click("Distance");
    click("Runs");
    enter("Distance", 10);
    click("In one activity");
    enter("Time limit", 3000);
    expect(click("Number of days")).toContain("Enter 1 to 3650 days");
    expect(row("Number of days").most).toBe(3650);
    enter("Number of days", 14);
    (element((e) => e.type === SwitchRow).props.onChange as (on: boolean) => void)(false);
    show();
    expect(type("start", "2026-03-02")).not.toContain("The period holding this day");
    const endless = () => element((e) => e.type === Checkbox).props;
    expect(endless().checked).toBe(true);
    (endless().onCheckedChange as (on: boolean) => void)(false);
    show();
    expect(field("end").value).toBe("2026-03-02");
    type("end", "2026-06-01");
    type("name", "Spring");
    await submit();
    expect(calls).toEqual([
      [
        "create_goal",
        {
          input: {
            name: "Spring",
            view: "Running",
            spec: {
              metric: "distance",
              target: 10,
              perActivity: true,
              maxDuration: 3000,
              period: "days",
              days: 14,
              repeat: false,
            },
            start: "2026-03-02",
            end: "2026-06-01",
          },
        },
      ],
    ]);
    expect(click("Month")).toContain("The period holding this day");
    (endless().onCheckedChange as (on: boolean) => void)(true);
    show();
    expect(elements((e) => e.props.id === "goal-end")).toEqual([]);
  });

  it("forgets the target when it is of another kind", () => {
    open(null);
    const shown = (label: string) =>
      elements((e) => e.type === StepperRow).find((e) => e.props.name === label)!.props.value;
    click("Distance");
    enter("Distance", 10);
    click("Activities");
    expect(shown("Activities")).toBeNull();
    // Nor does what is being typed stay in the field.
    expect(elements((e) => e.key === "count" && e.props.metric === "count")).toHaveLength(1);
  });

  it("is for hours, stored in seconds", () => {
    open(null);
    click("Time");
    click("Increase: Time");
    expect(row("Time").value).toBe(1);
    expect(click("Week")).toContain("Your goal|1 h every week");
  });

  it("offers what fits its kind", () => {
    open(null);
    const has = (html: string) =>
      ["Sport", "Counted", "Time limit", "Number of days"].map((part) =>
        html.includes(`|${part}|`),
      );
    expect(has(click("Steps"))).toEqual([false, false, false, false]);
    expect(has(click("Activities"))).toEqual([true, false, false, true]);
    expect(has(click("Distance"))).toEqual([true, true, false, true]);
    expect(has(click("In one activity"))).toEqual([true, true, true, true]);
    expect(has(click("Time"))).toEqual([true, true, false, true]);
    const repeats = (html: string) => html.includes("Starts over in every period");
    expect([repeats(click("Week")), repeats(click("No period"))]).toEqual([true, false]);
  });
});

describe("a goal that is changed", () => {
  it("is brought into sight, and left again without a change", () => {
    open(null);
    const scrollIntoView = vi.fn();
    const { ref } = element((e) => e.props["aria-live"] === "polite").props;
    (ref as { current: object }).current = { scrollIntoView };
    open(goal);
    expect(scrollIntoView).toHaveBeenCalledOnce();
    expect(elements((e) => String(e.key) === "7")).toHaveLength(1);
    click("Cancel");
    expect(onDone).toHaveBeenCalledOnce();
    expect(calls).toEqual([]);
  });

  it("keeps its own name", async () => {
    expect(textOf(open(goal))).toContain("Autumn|10 km every week");
    click("Increase: Distance");
    await submit();
    expect(calls).toMatchObject([
      ["update_goal", { id: 7, input: { name: "Autumn", spec: { target: 15 } } }],
    ]);
    expect(onDone).toHaveBeenCalledOnce();
  });

  it.each([
    [false, "Archive"],
    [true, "Restore"],
  ])("archived: %s, can be switched with %s", async (archived, label) => {
    open({ ...goal, archived });
    click(label);
    await settled();
    expect(calls).toEqual([["archive_goal", { id: 7, archived: !archived }]]);
    expect(onDone).toHaveBeenCalledOnce();
  });

  it("is deleted once that is confirmed", async () => {
    open(goal);
    click("Delete goal");
    expect(element((e) => e.type === AlertDialog).props.open).toBe(true);
    expect(calls).toEqual([]);
    // What is in an open dialog isn't rendered without a browser, but it is made.
    const [confirm] = elements((e) => e.type === AlertDialogAction);
    (confirm.props.onClick as () => void)();
    await settled();
    expect(calls).toEqual([["delete_goal", { id: 7 }]]);
    expect(onDone).toHaveBeenCalledOnce();
  });
});
