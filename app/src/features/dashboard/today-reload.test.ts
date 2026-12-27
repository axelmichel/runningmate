import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { createElement, type FunctionComponent } from "react";
import { renderToString } from "react-dom/server";
import { afterEach, describe, expect, it, vi } from "vitest";

const heatmapEnds: string[] = [];
vi.mock("@/features/activities/activity-heatmap", () => ({
  ActivityHeatmap: ({ days }: { days: { last: string } }) => {
    heatmapEnds.push(days.last);
    return null;
  },
}));
// Only the pages' own queries matter; the rest needs a window.
vi.mock("@/features/calendar/period-head", () => ({ PeriodHead: () => null }));
vi.mock("@/features/dashboard/fitness-and-form", () => ({ FitnessAndForm: () => null }));
vi.mock("@/features/dashboard/volume-chart", () => ({ VolumeChart: () => null }));
vi.mock("@/features/detail/activity-detail-dialog", () => ({ ActivityDetailDialog: () => null }));

const { YearView } = await import("@/features/calendar/year-view");
const { SideStats } = await import("./side-stats");

/** Renders against one client, and loads "today" again as a data change does. */
function open<P extends object>(component: FunctionComponent<P>, props: P) {
  const client = new QueryClient();
  return {
    client,
    render: () =>
      renderToString(
        createElement(QueryClientProvider, { client }, createElement(component, props)),
      ),
    reload: () =>
      client
        .getQueryCache()
        .find({ queryKey: ["today"] })!
        .fetch(),
  };
}

describe("after midnight, once the data is loaded again", () => {
  afterEach(() => vi.useRealTimers());

  it("the sidebar counts from the new day", async () => {
    vi.useFakeTimers({ now: new Date(2026, 11, 31, 8, 0, 0) });
    const { client, render, reload } = open(SideStats, { onOpen: () => {} });
    const starts = () =>
      client
        .getQueryCache()
        .findAll({ queryKey: ["activities", "summary"] })
        .map((query) => query.queryKey.at(-1));
    const unix = (date: Date) => date.getTime() / 1000;
    const fourWeeks = 28 * 24 * 3600;

    render();
    vi.setSystemTime(new Date(2027, 0, 1, 7, 0, 0));
    await reload();
    render();

    expect(starts()).toContain(unix(new Date(2027, 0, 1)));
    expect(starts()).toContain(unix(new Date(2027, 0, 1, 7, 0, 0)) - fourWeeks);
  });

  it("the calendar of the year ends on the new day", async () => {
    vi.useFakeTimers({ now: new Date(2026, 9, 18, 8, 0, 0) });
    const { render, reload } = open(YearView, {
      toolbar: null,
      shown: { kind: "year", day: null, picked: null },
      onShownChange: () => {},
      view: "All",
      filter: {},
      onHealth: () => {},
    });
    const end = () => heatmapEnds.at(-1);

    render();
    vi.setSystemTime(new Date(2026, 9, 19, 7, 0, 0));
    render();
    expect(end()).toBe("2026-10-18");
    await reload();
    render();
    expect(end()).toBe("2026-10-19");
  });
});
