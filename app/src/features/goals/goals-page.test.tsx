import { beforeEach, describe, expect, it, vi } from "vitest";

import type { GoalProgress } from "@/bindings/GoalProgress";
import { formatDateTime } from "@/lib/format";
import { close, element, elements, show } from "@/test/app-window";

const seen = vi.hoisted(() => ({ goals: [] as unknown[], archived: false }));
vi.mock("./use-goals", () => ({
  useGoalProgress: (archived: boolean) => {
    seen.archived = archived;
    return { data: seen.goals, isPending: false };
  },
}));
vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("./goal-panel", () => ({ GoalPanel: () => null }));

// Its map needs a browser.
vi.mock("@/features/detail/activity-page", () => ({ ActivityPage: () => null }));

const { SportChoices } = await import("@/features/activities/sport-choices");
const { Checkbox } = await import("@/components/ui/checkbox");
const { GoalPanel } = await import("./goal-panel");
const { GoalsPage } = await import("./goals-page");

const NOW = Math.floor(Date.now() / 1000);

const steps = (asOf: number | null): GoalProgress => ({
  goal: {
    id: 1,
    name: "Daily steps",
    view: "All",
    spec: {
      metric: "steps",
      target: 10000,
      perActivity: false,
      period: "days",
      days: 1,
      repeat: true,
    },
    start: "2025-11-03",
    end: null,
    archived: false,
    created: 0,
  },
  asOf,
  status: "active",
  current: {
    start: NOW - 3600,
    end: NOW + 3600,
    value: 7240,
    activities: 0,
    achievedAt: null,
    achievedActivityId: null,
  },
  history: [],
  achieved: 1,
  windows: 2,
  streak: 1,
  hits: 0,
  lastHit: null,
  bestDuration: null,
});

const page = () => {
  close();
  return show(<GoalsPage />);
};

beforeEach(() => (seen.goals = []));

describe("a goal for a distance in one activity", () => {
  const distance = (hits: number, bestDuration: number | null): GoalProgress => {
    const { goal, ...progress } = steps(null);
    const spec = { ...goal.spec, metric: "distance" as const, target: 10, perActivity: true };
    return { ...progress, goal: { ...goal, spec }, hits, bestDuration };
  };

  it("shows the best time once it was reached", () => {
    seen.goals = [distance(2, 2900)];
    const html = page();
    expect(html).toContain("0:48:20");
    expect(html).toContain("Best time");
  });

  it("shows no best time before", () => {
    seen.goals = [distance(0, null)];
    const html = page();
    expect(html).toContain("Activities with a star");
    expect(html).not.toContain("Best time");
  });
});

describe("a goal for steps", () => {
  it("shows how it stood when the iPhone last told", () => {
    const asOf = NOW - 1800;
    seen.goals = [steps(asOf)];
    const html = page();
    expect(html).toContain("7,240");
    expect(html).toContain(`As of ${formatDateTime(asOf)}`);
    expect(html).not.toContain("State on the iPhone");
    expect(html).toContain("1 of 2");
    expect(html).not.toContain("Activities with a star");
  });

  it("leaves it to the iPhone as long as it isn't known", () => {
    seen.goals = [steps(null)];
    const html = page();
    expect(html).toContain("State on the iPhone");
    expect(html).not.toContain("7,240");
    expect(html).not.toContain("As of");
    expect(html).not.toContain("In a row");
  });
});

describe("the goals", () => {
  it("include archived ones when asked for", () => {
    page();
    expect(seen.archived).toBe(false);
    (element((e) => e.type === Checkbox).props.onCheckedChange as (on: boolean) => void)(true);
    show();
    expect(seen.archived).toBe(true);
  });

  it("are those of a sport, or say that there are none", () => {
    const pick = (view: string) => {
      const { onChange } = element((e) => e.type === SportChoices).props;
      (onChange as (view: string) => void)(view);
      return show();
    };
    expect(page()).toContain("No goals yet.");
    expect(pick("Running")).toContain("No goals for this sport.");
    seen.goals = [steps(null)];
    expect(show()).toContain("No goals for this sport.");
    expect(pick("All")).toContain("Daily steps");
  });

  it("are changed in the panel beside them, until that is done", () => {
    seen.goals = [steps(null)];
    page();
    const panel = () => element((e) => e.type === GoalPanel).props;
    const edit = () => elements((e) => e.type === "button" && e.props.children === "Edit")[0].props;
    expect([panel().goal, edit()["aria-pressed"]]).toEqual([null, false]);
    (edit().onClick as () => void)();
    show();
    expect([panel().goal, edit()["aria-pressed"]]).toEqual([steps(null).goal, true]);
    (panel().onDone as () => void)();
    show();
    expect(panel().goal).toBeNull();
  });

  it("without repeating have a state, unless only the iPhone knows it", () => {
    const once = (asOf: number | null) => {
      const progress = steps(asOf);
      progress.goal.spec.repeat = false;
      seen.goals = [progress];
      return page();
    };
    expect(once(NOW)).toContain("Status");
    expect(once(null)).not.toContain("Status");
  });
});
