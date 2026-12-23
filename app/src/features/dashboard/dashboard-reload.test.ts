import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { createElement } from "react";
import { renderToString } from "react-dom/server";
import { afterAll, describe, expect, it, vi } from "vitest";

// Only the page's own queries and the chart's matter; the rest needs a window.
vi.mock("@/features/detail/activity-detail-dialog", () => ({ ActivityDetailDialog: () => null }));
vi.mock("@/features/goals/goal-chips", () => ({ GoalChips: () => null }));
vi.mock("@/features/training/training-week", () => ({ TrainingWeek: () => null }));
vi.mock("./activity-calendar", () => ({ ActivityCalendar: () => null }));
vi.mock("./activity-feed", () => ({ ActivityFeed: () => null }));
vi.mock("./side-stats", () => ({ SideStats: () => null }));
vi.stubGlobal("localStorage", { getItem: () => null, setItem: () => {} });

const { DashboardPage } = await import("./dashboard-page");

describe("dashboard queries", () => {
  afterAll(() => vi.useRealTimers());

  it("reach to the end of today, so activities arriving later are included", async () => {
    vi.useFakeTimers({ now: new Date(2026, 9, 18, 8, 0, 0) });
    const client = new QueryClient();
    const page = createElement(DashboardPage, {
      onHealth: () => {},
      onGoals: () => {},
      onTraining: () => {},
    });
    const render = () => renderToString(createElement(QueryClientProvider, { client }, page));
    /** The keys of summary, health, calendar and volume bounded by the end of that day. */
    const reaching = (day: number) => {
      const end = Math.floor(new Date(2026, 9, day, 23, 59, 59).getTime() / 1000);
      return client
        .getQueryCache()
        .getAll()
        .map((query) => query.queryKey)
        .filter(([first, second]) => first === "health" || first === "activities" || !second)
        .filter((key) => key.at(-1) === end);
    };

    const reload = () =>
      client
        .getQueryCache()
        .find({ queryKey: ["today"] })!
        .fetch();
    const summaries = () => client.getQueryCache().findAll({ queryKey: ["activities", "summary"] });

    render();
    expect(reaching(18)).toHaveLength(4);

    // Later the same day, a reload leaves the period as it was.
    vi.setSystemTime(new Date(2026, 9, 18, 12, 0, 0));
    await reload();
    render();
    expect(summaries()).toHaveLength(1);

    // Past midnight: once loaded again, as after a data change, the bound is the new day's.
    vi.setSystemTime(new Date(2026, 9, 19, 0, 30, 0));
    await reload();
    render();
    expect(reaching(19)).toHaveLength(4);
  });
});
