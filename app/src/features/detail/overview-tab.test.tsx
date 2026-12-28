import type { ReactNode } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { ActivityDetail } from "@/bindings/ActivityDetail";
import { close, element, show } from "@/test/app-window";

const backend = vi.hoisted(() => ({
  answers: {} as Record<string, unknown>,
  openUrl: vi.fn(() => Promise.resolve()),
}));
vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("@tanstack/react-query", () => ({
  useQuery: ({ queryKey }: { queryKey: string[] }) => ({ data: backend.answers[queryKey[0]] }),
}));
vi.mock("@tauri-apps/plugin-opener", () => ({ openUrl: backend.openUrl }));
vi.mock("@/features/dashboard/use-today", () => ({ useToday: () => new Date(2026, 11, 24) }));
vi.mock("@/features/activities/activity-panel", async () => {
  const Part = ({ children }: { children?: ReactNode }) => children;
  return {
    BestPerformances: () => null,
    GoalsAndSession: () => null,
    WeatherCard: () => null,
    Line: () => null,
    Titled: Part,
    RouteCard: (props: { children?: ReactNode }) => Part(props),
  };
});
vi.mock("./media-gallery", () => ({ MediaGallery: () => null }));
vi.mock("./ai-summary-card", () => ({ AiSummaryCard: () => null }));

const { RouteCard } = await import("@/features/activities/activity-panel");
const { OverviewTab } = await import("./overview-tab");

const onOpen = vi.fn();
const open = (activity: Partial<ActivityDetail>) =>
  show(
    <OverviewTab
      activity={{ id: 1, viewMode: "Running", ...activity } as ActivityDetail}
      dataDir="/data"
      onOpen={onOpen}
    />,
  );
const press = (matches: (props: Record<string, unknown>) => unknown) =>
  (
    element((e) => typeof e.props.onClick === "function" && e.type !== "button" && matches(e.props))
      .props.onClick as () => void
  )();

beforeEach(() => {
  close();
  vi.clearAllMocks();
  backend.answers = {};
});

describe("the overview", () => {
  it("leads to the map, and to where the shoes are picked", () => {
    open({});
    // Of an activity without a file there is the image an earlier version wrote.
    expect(element((e) => e.type === RouteCard).props.dataDir).toBe("/data");
    press(({ children }) => [children].flat().includes("Open map"));
    expect(onOpen).toHaveBeenLastCalledWith("map");
    const shoes = element((e) => e.type === "button" && e.props.title === "Edit").props;
    (shoes.onClick as () => void)();
    expect(onOpen).toHaveBeenLastCalledWith("edit");
  });

  it("leads to Garmin Connect, and names the ID of the source", () => {
    backend.answers.links = [
      { connector: "garmin", remoteId: "99", direction: "import", linkedAt: null },
    ];
    expect(open({ source: "garmin", sourceId: "G-99", addedAt: null })).toContain('="G-99"');
    press((props) => props.title === "Open in Garmin Connect");
    expect(backend.openUrl).toHaveBeenCalledWith("https://connect.garmin.com/modern/activity/99");
  });
});
