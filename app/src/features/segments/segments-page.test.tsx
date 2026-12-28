import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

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
const nothing = vi.hoisted(
  () =>
    (...names: string[]) =>
    () =>
      Object.fromEntries(names.map((name) => [name, () => null])),
);
vi.mock("@/features/detail/map-frame", nothing("MapFrame", "TrackLine", "EndMarks"));
vi.mock("@/features/detail/activity-page", nothing("ActivityPage"));
vi.mock("./segment-profile", nothing("SegmentProfile"));
vi.mock("./segment-progress-chart", nothing("SegmentProgressChart"));

const { AlertDialogAction } = await import("@/components/ui/alert-dialog");
const { Input } = await import("@/components/ui/input");
const { RenameDialog } = await import("@/components/rename-dialog");
const { OpenCompareContext } = await import("@/features/compare/compare-context");
const { SportChoices } = await import("@/features/activities/sport-choices");
const { ActivityPage } = await import("@/features/detail/activity-page");
const { MapFrame } = await import("@/features/detail/map-frame");
const { Leaderboard } = await import("./leaderboard");
const { SegmentProgressChart } = await import("./segment-progress-chart");
const { SegmentsPage } = await import("./segments-page");

const pass = (rank: number, day: Date, own: object = {}) => ({
  id: rank,
  activityId: 100 + rank,
  activityTitle: `Run ${rank}`,
  date: day.getTime() / 1000,
  elapsed: 360 + rank,
  avgHeartRate: 150,
  startKm: 0,
  endKm: 1,
  rank,
  ...own,
});
const best = pass(1, new Date(2026, 9, 1, 12));
const latest = pass(2, new Date(2026, 11, 24, 12), { avgHeartRate: null, activityTitle: null });
const segmentOf = (id: number, view = "Running", own: object = {}) => ({
  id,
  title: `Hill ${id}`,
  view,
  created: 0,
  distance: 1050,
  elevationGain: 41,
  avgGrade: 3.9,
  maxGrade: 8,
  minElevation: 13,
  maxElevation: 54,
  points: [
    { distance: 0, elevation: 13, latitude: 48, longitude: 11 },
    { distance: 1050, elevation: 54, latitude: 48.01, longitude: 11 },
  ],
  tries: 2,
  activities: 2,
  best: [best, latest],
  latest,
  bestThisYear: best,
  ...own,
});
const open = () => textOf(show(<SegmentsPage />));
const openWith = (leaderboard: object[], own: object = {}) => {
  loaded.routeSegment = { segment: segmentOf(1, "Running", own), leaderboard };
  return open();
};
/** The segment shown beside the list. */
const shown = () => asked["routeSegment/1"]?.queryKey[1] ?? asked["routeSegment/2"]?.queryKey[1];
const click = (label: string) => {
  const { onClick } = element(
    (e) => e.type === "button" && [e.props.children, e.props["aria-label"]].flat().includes(label),
  ).props;
  (onClick as () => void)();
  return textOf(show());
};
const settled = () => new Promise((resolve) => setImmediate(resolve));

beforeEach(() => {
  vi.useFakeTimers({
    toFake: ["Date", "setTimeout", "clearTimeout"],
    now: new Date(2026, 11, 24, 18),
  });
  close();
  resetBackend();
  Object.assign(loaded, {
    routeSegments: [segmentOf(2, "Cycling"), segmentOf(1)],
    routeSegment: { segment: segmentOf(1), leaderboard: [best, latest] },
  });
});
afterEach(() => void vi.useRealTimers());

describe("the routes", () => {
  it("are a list by sport with the first one beside it", () => {
    const page = open();
    expect(page).toContain(
      "|Running|Hill 1|1.05 km · +3.9 % · 2 tries|Best|6:01|latest|6:02|Cycling|Hill 2|",
    );
    expect(shown()).toBe(1);
  });

  it("show the one clicked", () => {
    open();
    const button = () =>
      elements((e) => e.type === "button" && e.props["aria-pressed"] !== undefined).at(-1)!.props;
    expect(button()["aria-pressed"]).toBe(false);
    delete asked["routeSegment/1"];
    (button().onClick as () => void)();
    show();
    expect(button()["aria-pressed"]).toBe(true);
    expect(shown()).toBe(2);
  });

  it("are searched by title, and may match nothing", () => {
    loaded.routeSegments = [];
    expect(open()).toContain("No segments yet.");
    (element((e) => e.type === Input).props.onChange as (event: object) => void)({
      target: { value: " park " },
    });
    expect(textOf(show())).toContain("No segment matches the search.");
    expect(asked["routeSegments/All"].queryKey[2]).toBe("park");
  });

  it("are of one sport if asked for, and may be none of it", () => {
    open();
    (element((e) => e.type === SportChoices).props.onChange as (view: string) => void)("Hiking");
    show();
    expect(asked["routeSegments/Hiking"].queryKey[2]).toBe("");
    loaded.routeSegments = [];
    expect(textOf(show())).toContain("No segment matches the search.");
  });

  it("aren't said to be missing before they are known", () => {
    delete loaded.routeSegments;
    expect(open()).not.toContain("No segments yet.");
  });

  it("may have no passes", () => {
    const own = { tries: 0, activities: 0, best: [], latest: null, bestThisYear: null };
    loaded.routeSegments = [segmentOf(1, "Running", own)];
    const page = openWith([], own);
    expect(page.match(/No passes over this segment yet\./g)).toHaveLength(2);
    expect(page).toContain("0 tries");
    expect(page).not.toMatch(/since|No try this year|Progress/);
  });
});

describe("a segment", () => {
  it("has its figures and every pass, fastest first", () => {
    const page = open();
    expect(page).toContain("|Running · 2 tries since October|");
    expect(page).toContain("|Length|1.05|km|Grade|3.9|%|Climb|41|m|");
    expect(page).toContain(
      "|Ranking|Best this year 6:01|Thu, Oct 1|Run 1|· 150 bpm|6:01|5:44 /km|Thu, Dec 24 · latest|Activity|6:02|",
    );
    expect(page).toContain("|Elevation profile|13–54 m, steepest 8.0 %|");
    expect(page).toContain("|Progress|Best 6:01|");
  });

  it("tells of activities that passed it several times, and of a year without a try", () => {
    const page = openWith([best, latest], { activities: 1, bestThisYear: null });
    expect(page).toContain("|Running · 2 tries since October · 1 activity|");
    expect(page).toContain("|Ranking|No try this year|");
  });

  it("has no progress with one pass only, and nothing to compare", () => {
    const has = () => elements((e) => e.type === SegmentProgressChart).length;
    const compare = vi.fn();
    const page = () =>
      textOf(
        show(
          <OpenCompareContext value={compare}>
            <SegmentsPage />
          </OpenCompareContext>,
        ),
      );
    expect(page()).toContain("|Compare|");
    expect(has()).toBe(1);
    click("Compare");
    expect(compare).toHaveBeenCalledOnce();
    expect(compare.mock.calls[0][0]).toMatchObject({
      items: [{ id: 101 }, { id: 102 }],
      segment: { id: 1 },
    });
    loaded.routeSegment = { segment: segmentOf(1), leaderboard: [best] };
    expect(page()).not.toContain("|Compare|");
    expect(has()).toBe(0);
  });

  it("shows 20 passes at a time", () => {
    const passes = Array.from({ length: 21 }, (_, i) => pass(i + 1, new Date(2026, 9, 1, 12)));
    expect(openWith(passes)).toContain("Page 1 / 2 · 1–20 of 21");
    expect(click("Next page")).toContain("|21|Thu, Oct 1|Run 21|");
  });

  it("says why it can't be shown", () => {
    loaded.routeSegment = new Error("No such segment");
    expect(open()).toContain("No such segment");
  });

  it("opens the activity of a pass from its progress, its map hidden meanwhile", () => {
    open();
    const isHidden = () => element((e) => e.type === MapFrame).props.isHidden;
    expect(isHidden()).toBe(false);
    (element((e) => e.type === SegmentProgressChart).props.onOpen as (id: number) => void)(101);
    vi.advanceTimersByTime(300);
    show();
    expect(element((e) => e.type === ActivityPage).props.activityId).toBe(101);
    expect(isHidden()).toBe(true);
  });

  it("is renamed, its map hidden meanwhile", async () => {
    open();
    const map = () => element((e) => e.type === MapFrame).props.isHidden;
    expect(map()).toBe(false);
    click("Rename");
    expect(map()).toBe(true);
    const { name, onSave } = element((e) => e.type === RenameDialog).props;
    expect(name).toBe("Hill 1");
    (onSave as (name: string) => void)("Park");
    await settled();
    expect(calls).toEqual([["rename_segment", { id: 1, title: "Park" }]]);
    expect(outdated).toContain("routeSegments");
    show();
    expect(elements((e) => e.type === RenameDialog)).toEqual([]);
  });

  it("is deleted once that is confirmed", async () => {
    open();
    click("Delete segment");
    expect(element((e) => e.type === MapFrame).props.isHidden).toBe(true);
    expect(calls).toEqual([]);
    (element((e) => e.type === AlertDialogAction).props.onClick as () => void)();
    await settled();
    expect(calls).toEqual([["delete_segment", { id: 1 }]]);
    expect(outdated).toContain("routeSegments");
  });

  it("without the Compare page has nothing to compare on", () => {
    expect(open()).not.toContain("|Compare|");
  });
});

describe("the ranking beside an activity", () => {
  it("begins with the page of its first pass", () => {
    const passes = Array.from({ length: 21 }, (_, i) => pass(i + 1, new Date(2026, 9, 1, 12)));
    const page = (highlight?: number) => {
      close();
      const props = { efforts: passes, view: "Running" as const, distance: 1050, highlight };
      return textOf(show(<Leaderboard {...props} />));
    };
    expect(page()).toContain("Page 1 / 2");
    expect(page(121)).toContain("Page 2 / 2 · 21–21 of 21");
  });
});
