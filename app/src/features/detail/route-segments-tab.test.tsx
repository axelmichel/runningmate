import { beforeEach, describe, expect, it, vi } from "vitest";

import type { ActivitySegmentEffort } from "@/bindings/ActivitySegmentEffort";
import type { TrackPoint } from "@/bindings/TrackPoint";
import type { ViewMode } from "@/bindings/ViewMode";
import { close, element, elements, openWindow, show } from "@/test/app-window";
import { answers, calls, loaded, resetBackend, textOf } from "@/test/backend";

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
const toast = vi.hoisted(() => ({ success: vi.fn(), error: vi.fn(), info: vi.fn() }));
vi.mock("sonner", () => ({ toast }));
// A map needs a browser; clicks on it come as their place on a line from left to right.
const map = vi.hoisted(() => ({ click: (() => {}) as (event: object) => void }));
vi.mock("leaflet", () => ({ divIcon: () => ({}) }));
vi.mock("react-leaflet", () => ({
  Marker: () => null,
  Polyline: () => null,
  useMapEvents: ({ click }: { click: typeof map.click }) => {
    map.click = click;
    return {
      latLngToContainerPoint: ([, x]: number[]) => ({
        distanceTo: (at: number) => Math.abs(x - at),
      }),
    };
  },
}));
vi.mock("./map-frame", () => {
  const Part = (props: object) => (void props, null);
  return {
    MapFrame: ({ children }: { children: React.ReactNode }) => children,
    TrackLine: Part,
    EndMarks: Part,
    KilometreMarks: Part,
    Mark: (props: object) => (void props, null),
  };
});
vi.mock("@/features/segments/segment-detail-dialog", () => ({
  SegmentDetailDialog: (props: object) => (void props, null),
}));
vi.mock("@/features/segments/segment-profile", () => ({ SegmentProfile: () => "profile" }));
vi.mock("@/components/ui/slider", () => ({ Slider: (props: object) => (void props, null) }));

const { Polyline } = await import("react-leaflet");
const { Slider } = await import("@/components/ui/slider");
const { OpenCompareContext } = await import("@/features/compare/compare-context");
const { SegmentDetailDialog } = await import("@/features/segments/segment-detail-dialog");
const { MapFrame, Mark } = await import("./map-frame");
const { RouteSegmentsTab } = await import("./route-segments-tab");

/** 2 km in steps of 50 m, 10 pixels each. */
const points = Array.from({ length: 41 }, (_, i) => ({
  distance: i / 20,
  latitude: 50,
  longitude: 100 * i,
  elevation: i,
})) as TrackPoint[];
const effort = (id: number, more: Partial<ActivitySegmentEffort> = {}): ActivitySegmentEffort => ({
  id,
  segmentId: 10 * id,
  title: `Hill ${id}`,
  distance: 1050,
  avgGrade: 3.9,
  elevationGain: 41,
  startKm: 0.5 * id,
  endKm: 0.5 * id + 0.4,
  elapsed: 383,
  avgHeartRate: null,
  rank: 2,
  tries: 7,
  ...more,
});

const openCompare = vi.fn();
const open = (view: ViewMode = "Running", compare: typeof openCompare | null = openCompare) =>
  textOf(
    show(
      <OpenCompareContext value={compare}>
        <RouteSegmentsTab activityId={7} view={view} />
      </OpenCompareContext>,
    ),
  );
const button = (label: string) =>
  element((e) => typeof e.type !== "string" && e.props.children === label).props;
const lines = () =>
  elements((e) => e.type === Polyline).map(
    (e) => (e.props.pathOptions as { weight: number }).weight,
  );
const ends = () =>
  elements((e) => e.type === Mark && String(e.props.className).includes("map-handle")).map(
    (e) => (e.props.position as number[])[1],
  );
const has = (label: string) =>
  elements((e) => typeof e.type !== "string" && e.props.children === label).length > 0;
const press = (props: Record<string, unknown>) => {
  (props.onClick as () => void)();
  return textOf(show());
};
const cards = () =>
  elements((e) => e.type === "button" && e.props["aria-pressed"] !== undefined).map((e) => e.props);
const clickMap = (x: number) => {
  map.click({ containerPoint: x });
  return textOf(show());
};
const typeName = (value: string) => {
  const { onChange } = element((e) => typeof e.type !== "string" && "placeholder" in e.props).props;
  (onChange as (event: object) => void)({ target: { value } });
  show();
};
const submit = () => {
  const { onSubmit } = element((e) => e.type === "form").props;
  (onSubmit as (event: object) => void)({ preventDefault: () => {} });
};
const TOO_SHORT = "Too short to save: a segment needs at least 100 m.";

beforeEach(() => {
  close();
  resetBackend();
  vi.clearAllMocks();
  openWindow(1440);
  loaded.series = points;
  loaded.segmentEfforts = [effort(1), effort(2, { avgGrade: -1.1, rank: 4, tries: 1 })];
});

describe("the segments of an activity", () => {
  it("has every value of a pass, numbered as on the map, the first one selected", () => {
    const html = open();
    expect(html).toContain("|1|Hill 1|1.05 km · +3.9 % · 41 m|2 of 7|6:23|6:05 /km|");
    expect(html).toContain("|2|Hill 2|1.05 km · -1.1 % · 41 m|4 of 1|");
    expect(cards().map((card) => card["aria-pressed"])).toEqual([true, false]);
    expect(elements((e) => e.type === Mark).map((e) => e.props.text)).toEqual(["1", "2"]);
    expect(open("Cycling")).toContain("|9.9 km/h|");
  });

  it("opens the one that is selected, in the list or on the map", () => {
    open();
    const opened = () => {
      press(button("Open"));
      return element((e) => e.type === SegmentDetailDialog).props;
    };
    expect(opened()).toMatchObject({ segmentId: 10, highlight: 7 });
    expect(element((e) => e.type === MapFrame).props.isHidden).toBe(true);
    expect(lines()).toEqual([9, 6]);
    press(cards()[1]);
    expect(lines()).toEqual([6, 9]);
    expect(opened().segmentId).toBe(20);
    const [first] = elements((e) => e.type === Polyline);
    (first.props.eventHandlers as { click: () => void }).click();
    show();
    expect(opened().segmentId).toBe(10);
    // Deleted there, and the next one takes its place.
    loaded.segmentEfforts = [effort(2)];
    show();
    expect(cards().map((card) => card["aria-pressed"])).toEqual([true]);
  });

  it("compares this activity with the fastest passes", async () => {
    const pass = (activityId: number, elapsed: number) => ({
      activityId,
      elapsed,
      date: 0,
      startKm: 0.5,
      endKm: 0.9,
    });
    answers.get_segment = {
      segment: { id: 10, title: "Hill 1" },
      leaderboard: [pass(3, 300), pass(7, 383)],
    };
    open();
    press(button("Compare"));
    await vi.waitFor(() => expect(openCompare).toHaveBeenCalledOnce());
    const [selection] = openCompare.mock.calls[0];
    expect(selection.items.map((item: { id: number }) => item.id)).toEqual([7, 3]);
    expect(calls).toEqual([["get_segment", { id: 10 }]]);

    answers.get_segment = new Error("gone");
    press(button("Compare"));
    await vi.waitFor(() => expect(toast.error).toHaveBeenCalledOnce());
    // With one try there is nothing to compare.
    press(cards()[1]);
    expect(button("Compare").disabled).toBe(true);
  });

  it("can't compare in a window of its own", () => {
    open("Running", null);
    expect(has("Compare")).toBe(false);
    expect(has("Open")).toBe(true);
  });

  it("says so without any, which may still be marked", () => {
    loaded.segmentEfforts = [];
    expect(open()).toContain("|This activity passes no segment yet.|Mark new segment|");
    expect(has("Open")).toBe(false);
    delete loaded.segmentEfforts;
    expect(open()).not.toContain("no segment yet");
  });

  it("says so without a track", () => {
    loaded.series = null;
    expect(open()).toBe("|No archived TCX file for this activity.|");
  });
});

describe("marking a new segment", () => {
  it("takes a start and an end from the map, and saves them with a name", async () => {
    open();
    expect(press(button("Mark new segment"))).toContain("Click on the track where the segment");
    expect(element((e) => e.type === MapFrame).props.isMarking).toBe(true);
    clickMap(1050);
    expect(toast.info).toHaveBeenCalledOnce();
    expect(clickMap(995)).toContain("|Now click where it ends.|");
    expect(ends()).toEqual([1000]);
    expect(button("Save").disabled).toBe(true);
    const html = clickMap(1805);
    expect(ends()).toEqual([1000, 1800]);
    expect(html).toContain("|from|0.50 km|to|0.90 km|");
    expect(html).toContain("|Length|400 m|Grade|2.0 %|Elevation gain|8 m|profile|");
    expect(html).not.toContain(TOO_SHORT);
    // It has no name yet.
    expect(button("Save").disabled).toBe(true);
    submit();
    typeName("Hill");
    expect(button("Save").disabled).toBe(false);
    submit();
    await vi.waitFor(() => expect(toast.success).toHaveBeenCalledOnce());
    expect(calls).toEqual([
      ["create_segment", { activityId: 7, startKm: 0.5, endKm: 0.9, title: "Hill" }],
    ]);
    show();
    expect(has("Mark new segment")).toBe(true);
  });

  it("can't be saved below 100 m, and says why", () => {
    open();
    press(button("Mark new segment"));
    clickMap(1000);
    const html = clickMap(1100);
    typeName("Hill");
    expect(html).toContain("|50 m|");
    expect(textOf(show())).toContain(`|${TOO_SHORT}|`);
    expect(button("Save").disabled).toBe(true);
    submit();
    expect(calls).toEqual([]);

    const slide = (value: number[]) => {
      const { onValueChange } = element((e) => e.type === Slider).props;
      (onValueChange as (value: number[]) => void)(value);
      return textOf(show());
    };
    expect(slide([0.5, 0.6])).toContain("|100 m|");
    expect(textOf(show())).not.toContain(TOO_SHORT);
    expect(button("Save").disabled).toBe(false);
    expect(slide([0.5, 0.5])).toContain(`|${TOO_SHORT}|`);
    // A third click starts over.
    expect(clickMap(2000)).toContain("|Now click where it ends.|");
  });

  it("ends at the next pass where the track comes back", () => {
    // 1 km out and the same way back.
    loaded.series = points.map((point, i) => ({ ...point, longitude: 100 * Math.min(i, 40 - i) }));
    open();
    press(button("Mark new segment"));
    clickMap(1000);
    expect(clickMap(1000)).toContain("|from|0.50 km|to|1.50 km|");
  });

  it("doesn't select a pass, and is dropped when cancelled", () => {
    open();
    press(button("Mark new segment"));
    expect(lines()).toEqual([6, 6]);
    const [, second] = elements((e) => e.type === Polyline);
    (second.props.eventHandlers as { click: () => void }).click();
    clickMap(1000);
    press(button("Cancel"));
    expect(cards().map((card) => card["aria-pressed"])).toEqual([true, false]);
    expect(press(button("Mark new segment"))).toContain("Click on the track where the segment");
  });

  it("stays when it can't be saved", async () => {
    answers.create_segment = new Error("no");
    open();
    press(button("Mark new segment"));
    clickMap(1000);
    clickMap(1800);
    typeName("Hill");
    submit();
    await vi.waitFor(() => expect(toast.error).toHaveBeenCalledOnce());
    expect(textOf(show())).toContain("|400 m|");
  });
});
