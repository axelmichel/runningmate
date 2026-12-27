import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { GoalProgress } from "@/bindings/GoalProgress";
import { formatDateTime } from "@/lib/format";

const seen = vi.hoisted(() => ({ goals: [] as unknown[] }));
vi.mock("./use-goals", () => ({
  useGoalProgress: () => ({ data: seen.goals, isPending: false }),
}));

// Its map needs a browser.
vi.mock("@/features/detail/activity-detail-dialog", () => ({ ActivityDetailDialog: () => null }));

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
  const client = new QueryClient();
  return renderToStaticMarkup(
    <QueryClientProvider client={client}>
      <GoalsPage />
    </QueryClientProvider>,
  );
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
    expect(html).not.toContain("Activities with a star");
  });

  it("leaves it to the iPhone as long as it isn't known", () => {
    seen.goals = [steps(null)];
    const html = page();
    expect(html).toContain("State on the iPhone");
    expect(html).not.toContain("7,240");
    expect(html).not.toContain("As of");
    expect(html).not.toContain("Periods reached");
  });
});
