import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { createElement, type FunctionComponent } from "react";
import { renderToString } from "react-dom/server";
import { afterEach, describe, expect, it, vi } from "vitest";

const heatmapEnds: Date[] = [];
vi.mock("@/features/activities/activity-heatmap", () => ({
  ActivityHeatmap: ({ end }: { end: Date }) => {
    heatmapEnds.push(end);
    return null;
  },
}));
// Only the pages' own queries matter; the rest needs a window.
vi.mock("@/features/activities/activity-panel", () => ({ ActivityPanel: () => null }));
vi.mock("@/features/activities/activity-table", () => ({ ActivityTable: () => null }));
vi.mock("@/features/activities/info-cards", () => ({ InfoCards: () => null }));
vi.mock("@/features/detail/activity-detail-dialog", () => ({ ActivityDetailDialog: () => null }));
vi.stubGlobal("localStorage", { getItem: () => null, setItem: () => {} });

const { ActivitiesPage } = await import("@/features/activities/activities-page");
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

  it("the activity list's calendar ends on the new day", async () => {
    vi.useFakeTimers({ now: new Date(2026, 9, 18, 8, 0, 0) });
    const { render, reload } = open(ActivitiesPage, {
      view: "All",
      searchOpen: false,
      onSearchOpenChange: () => {},
      details: { open: false, floats: false, setOpen: () => {} },
    });
    const end = () => heatmapEnds.at(-1)!.getDate();

    render();
    vi.setSystemTime(new Date(2026, 9, 19, 7, 0, 0));
    render();
    expect(end()).toBe(18);
    await reload();
    render();
    expect(end()).toBe(19);
  });
});
