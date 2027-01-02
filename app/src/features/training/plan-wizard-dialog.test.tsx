import type { ReactNode } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";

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
// The window it stands in is a portal, which has no place without a browser.
vi.mock("@/components/dialog-frame", async (original) => ({
  ...(await original<object>()),
  DialogFrame: ({ description, actions, children }: Record<string, ReactNode>) => (
    <>
      {description}
      {children}
      {actions}
    </>
  ),
}));

const { Choices } = await import("@/components/choice");
const { DialogFrame } = await import("@/components/dialog-frame");
const { SwitchRow } = await import("@/components/form-parts");
const { Button } = await import("@/components/ui/button");
const { StepperRow } = await import("@/components/stepper-row");
const { PlanWizardDialog } = await import("./plan-wizard-dialog");

const baseline = { weeklyKm: 4, runsPerWeek: 1, longestKm: 5, vdot: 48 };
const preview = {
  sessions: [{ week: 0, date: "2026-12-29", kind: "easy", distance: 5 }],
  weeks: [{ phase: "base", easier: false, plannedKm: 5 }],
  end: "2027-01-03",
  goalKm: 10,
  paces: null,
  warnings: [],
};
const onClose = vi.fn();
const open = () => textOf(show(<PlanWizardDialog open onClose={onClose} />));
const click = (label: string) => {
  const { onClick } = element(
    (e) => e.type === "button" && [e.props.children, e.props["aria-label"]].flat().includes(label),
  ).props;
  (onClick as () => void)();
  return textOf(show());
};
const submit = async () => {
  (element((e) => e.type === DialogFrame).props.onSubmit as () => void)();
  await new Promise((resolve) => setTimeout(resolve));
  return textOf(show());
};
const stepper = (name: string) =>
  element((e) => e.type === StepperRow && e.props.name === name).props;
const enter = (name: string, value: number | null) => {
  (stepper(name).onChange as (value: number | null) => void)(value);
  return textOf(show());
};
const back = () => element((e) => e.type === Button && e.props.children === "Back").props;
const canGoOn = () =>
  !element((e) => e.type === Button && e.props.type === "submit").props.disabled;

beforeEach(() => {
  close();
  resetBackend();
  onClose.mockClear();
  Object.assign(loaded, { "training/baseline": baseline, "training/preview": preview });
});

describe("a new plan", () => {
  it("is made in three steps, back and forth", async () => {
    expect(open()).toContain("Step 1 of 3");
    click("Half marathon");
    expect(await submit()).toContain("Step 2 of 3");
    expect(click("Back")).toContain("Step 1 of 3");
    await submit();
    expect(click("Monday")).toContain("Step 2 of 3");
    expect(await submit()).toContain("Step 3 of 3");
    expect(calls).toEqual([]);
    answers.create_training_plan = { id: 9 };
    await submit();
    expect(calls).toMatchObject([
      [
        "create_training_plan",
        { input: { name: "Half marathon", days: [0, 1, 3, 6] }, createGoal: false },
      ],
    ]);
    expect(onClose).toHaveBeenCalledExactlyOnceWith({ id: 9 });
    expect(outdated).toEqual(["training"]);
  });

  it("shows the plan as it is entered", async () => {
    open();
    await submit();
    enter("Weeks", 1);
    const page = await submit();
    expect(page).toContain("1 session until Sun, January 3");
    expect(page).toContain("|4 km|a week|1 run|a week|5 km|longest|48|VO2max|");
    await asked["training/preview"].queryFn();
    expect(calls).toMatchObject([["preview_training_plan", { input: { weeks: 1 } }]]);
  });

  it("takes the target time and the day of the long run", async () => {
    open();
    expect(back().disabled).toBe(true);
    expect(stepper("Target time").first).toBe(3600);
    enter("Target time", 2700.4);
    await submit();
    expect(back().disabled).toBe(false);
    const { onChange } = element(
      (e) => e.type === Choices && e.props.label === "Long run on",
    ).props;
    (onChange as (day: number) => void)(3);
    show();
    await submit();
    await submit();
    expect(calls).toMatchObject([
      ["create_training_plan", { input: { targetTime: 2700, longDay: 3 } }],
    ]);
  });

  it("has a goal if asked for one", async () => {
    open();
    await submit();
    expect(await submit()).toContain("Also create as a goal|10 km in one run by January 3");
    (element((e) => e.type === SwitchRow).props.onChange as (on: boolean) => void)(true);
    show();
    await submit();
    expect(calls).toMatchObject([["create_training_plan", { createGoal: true }]]);
    expect(outdated).toContain("goals");
  });

  it("can't go on without a distance or weeks, and says what fits", async () => {
    open();
    expect(elements((e) => e.type === StepperRow && e.props.name === "Distance")).toEqual([]);
    expect(click("Other distance")).toContain("1 to 100 km");
    expect(canGoOn()).toBe(false);
    expect(await submit()).toContain("Step 1 of 3");
    expect(stepper("Distance").most).toBe(100);
    expect(enter("Distance", 12)).not.toContain("1 to 100 km");
    expect(await submit()).toContain("Step 2 of 3");
    expect(stepper("Weeks").most).toBe(52);
    expect(enter("Weeks", 53)).toContain("1 to 52");
    expect(canGoOn()).toBe(false);
  });

  it("has no race for another target, whatever is left there", async () => {
    open();
    click("Other distance");
    expect(click("Get in shape")).not.toContain("Target time");
    expect(await submit()).not.toContain("The race is on this day");
  });
});

describe("the warnings of a new plan", () => {
  const warned = async (...warnings: object[]) => {
    loaded["training/preview"] = { ...preview, warnings };
    open();
    await submit();
    return submit();
  };

  it("are all shown, and keep no plan from being made", async () => {
    const page = await warned(
      { code: "tooShort", weeks: 6 },
      { code: "lowVolume", km: 15, earlier: false },
    );
    expect(page).toContain("Short plan");
    expect(page).toContain("Little running");
    expect(canGoOn()).toBe(true);
  });

  it("aren't there without one", async () => {
    expect(await warned()).not.toMatch(/Short plan|Little running|No paces yet|Ambitious/);
  });

  it("lead to what they are about", async () => {
    await warned({ code: "tooShort", weeks: 6 });
    expect(click("Change weeks")).toContain("Step 2 of 3");
    expect(stepper("Weeks").autoFocus).toBe(true);
    click("Back");
    expect(stepper("Target time").autoFocus).toBe(false);
    await submit();
    expect(stepper("Weeks").autoFocus).toBe(false);
    close();
    await warned({ code: "noPaces" });
    expect(click("Set target time")).toContain("Step 1 of 3");
    expect(stepper("Target time").autoFocus).toBe(true);
  });
});
