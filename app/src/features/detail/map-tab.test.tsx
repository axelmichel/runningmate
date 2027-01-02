import { beforeEach, describe, expect, it, vi } from "vitest";

import type { SegmentRow } from "@/bindings/SegmentRow";
import type { TrackPoint } from "@/bindings/TrackPoint";
import type { ViewMode } from "@/bindings/ViewMode";
import { close, element, elements, openWindow, show } from "@/test/app-window";
import { loaded, resetBackend, textOf } from "@/test/backend";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("@tanstack/react-query", async () => (await import("@/test/backend")).queries);
// A map needs a browser.
const map = vi.hoisted(() => ({ isInView: true, panTo: vi.fn() }));
vi.mock("react-leaflet", () => ({
  useMap: () => ({
    getBounds: () => ({ contains: () => map.isInView }),
    panTo: map.panTo,
  }),
  Polyline: () => null,
}));
vi.mock("./map-frame", () => {
  const Part = (props: object) => (void props, null);
  return {
    MapFrame: ({ children }: { children: React.ReactNode }) => children,
    Casing: Part,
    TrackLine: (props: object) => (void props, null),
    EndMarks: Part,
    KilometreMarks: (props: object) => (void props, null),
    Mark: (props: object) => (void props, null),
  };
});

const { Polyline } = await import("react-leaflet");
const { KilometreMarks, Mark, TrackLine } = await import("./map-frame");
const { MapTab } = await import("./map-tab");

/** Five points, a kilometre apart. */
const points = [6, 5.5, 5, 5.5, 6].map((pace, i) => ({
  distance: i,
  elapsed: i * 330,
  latitude: 50 + i / 100,
  longitude: 8,
  elevation: 10 * i,
  heartRate: 120 + 10 * i,
  pace,
  gap: null,
  cadence: null,
  power: null,
})) as TrackPoint[];
const splits = [330, 315, 325, 345].map((duration, index) => ({
  index,
  duration,
  distance: 1,
  pace: duration / 60,
  speed: 1000 / duration,
})) as SegmentRow[];

const COLORING = "runningmate-map-coloring";
let storage: Map<string, string>;
const open = (stored: Record<string, string> = {}, view: ViewMode = "Running") => {
  ({ storage } = openWindow(1440, stored));
  return textOf(show(<MapTab activityId={1} view={view} />));
};
const button = (label: string) =>
  element((e) => e.type === "button" && [e.props.children].flat().includes(label)).props;
const click = (props: Record<string, unknown>) => {
  (props.onClick as () => void)();
  return textOf(show());
};
const runs = () =>
  elements((e) => e.type === Polyline).map((e) => (e.props.pathOptions as { color: string }).color);
const dots = () => elements((e) => e.type === Mark).map((e) => e.props.position);
const split = (time: string) =>
  element((e) => e.type === "button" && JSON.stringify(e.props.children).includes(`"${time}"`))
    .props;

beforeEach(() => {
  close();
  resetBackend();
  vi.clearAllMocks();
  map.isInView = true;
  loaded.series = points;
  loaded.segments = splits;
});

describe("the map", () => {
  it("has everything at first: the route, marks, kilometers and charts", () => {
    const html = open();
    expect(elements((e) => e.type === TrackLine)).toHaveLength(1);
    expect(elements((e) => e.type === KilometreMarks)).toHaveLength(1);
    expect(html).toContain("|km|Time|Pace|1|5:30|5:30|2|5:15|5:15|");
    expect(html).toContain("|Charts|km 2.0|after 11:00|Elevation|0–40 m|20|m|Heart rate|");
    expect(dots()).toEqual([[50.02, 8]]);
  });

  it.each([
    ["Pace", "6:00 /km", "5:00 /km"],
    ["Heart rate", "120 bpm", "160 bpm"],
    ["Elevation", "0 m", "40 m"],
  ])("is coloured by %s, with its scale, and keeps that", (label, low, high) => {
    open();
    const html = click(button(label));
    expect(html).toContain(`|${low}|${high}|`);
    expect(button(label)["aria-pressed"]).toBe(true);
    expect(elements((e) => e.type === TrackLine)).toHaveLength(0);
    // From the first colour to the last, or from there and back.
    expect(runs().some((color) => color.includes("0%, var(--zone-5)"))).toBe(true);
    const stored = Object.fromEntries(storage);
    close();
    open(stored);
    expect(button(label)["aria-pressed"]).toBe(true);
  });

  it("is coloured by the speed of a ride", () => {
    const html = open({ [COLORING]: "pace" }, "Cycling");
    expect(html).toContain("|Track|Speed|Heart rate|Elevation|10.0 km/h|12.0 km/h|");
    expect(html).toContain("|km|Time|km/h|5|5:30|10.9|");
  });

  it("isn't coloured by what wasn't recorded, but remembers the choice", () => {
    // Without elevations a file has 0 m everywhere.
    loaded.series = points.map((point) => ({
      ...point,
      elevation: 0,
      heartRate: null,
      pace: null,
    }));
    open({ [COLORING]: "elevation" });
    expect(["Pace", "Heart rate", "Elevation"].map((label) => button(label).disabled)).toEqual([
      true,
      true,
      true,
    ]);
    expect(button("Track")).toMatchObject({ disabled: false, "aria-pressed": true });
    expect(runs()).toEqual([]);
    expect(storage.get(COLORING)).toBe("elevation");
  });

  it("is in one colour after a choice it doesn't know", () => {
    open({ [COLORING]: "weather", "runningmate-map-charts": "" });
    expect(button("Track")["aria-pressed"]).toBe(true);
    expect(button("Charts")["aria-pressed"]).toBe(true);
  });

  it("is grey where there is no value", () => {
    loaded.series = points.map((point, i) => (i === 2 ? { ...point, pace: null } : point));
    open({ [COLORING]: "pace" });
    expect(runs()).toHaveLength(4);
    expect(runs()[1]).toBe("var(--curve-behind)");
  });

  it("hides marks, kilometers and charts, and keeps that", () => {
    open();
    for (const label of ["Marks", "Kilometers", "Charts"]) click(button(label));
    expect(Object.fromEntries(storage)).toEqual({
      "runningmate-map-distance-markers": "hidden",
      "runningmate-map-splits": "hidden",
      "runningmate-map-charts": "hidden",
    });
    const stored = Object.fromEntries(storage);
    close();
    const html = open(stored);
    expect(elements((e) => e.type === KilometreMarks)).toHaveLength(0);
    expect(html).not.toMatch(/5:15|after/);
    expect(dots()).toEqual([]);
    click(button("Marks"));
    expect(elements((e) => e.type === KilometreMarks)).toHaveLength(1);
    expect(storage.get("runningmate-map-distance-markers")).toBe("shown");
  });

  it("goes to the end of a kilometer that is picked, until the line is moved", () => {
    map.isInView = false;
    open();
    const html = click(split("5:15"));
    expect(split("5:15")["aria-pressed"]).toBe(true);
    expect(dots()).toEqual([[50.02, 8]]);
    expect(click(split("5:30"))).toContain("|km 1.0|after 5:30|");
    expect(html).toContain("|km 2.0|");
    expect(map.panTo).toHaveBeenLastCalledWith([50.01, 8]);

    const line = element((e) => e.type === "input").props;
    (line.onChange as (event: object) => void)({ target: { value: "500" } });
    expect(textOf(show())).toContain("|km 4.0|after 22:00|");
    expect(dots()).toEqual([[50.04, 8]]);
    expect(split("5:30")["aria-pressed"]).toBe(false);
    // Under the pointer, without a button held.
    (line.onPointerMove as (event: object) => void)({
      clientX: 8 + 300,
      currentTarget: { getBoundingClientRect: () => ({ left: 0, width: 416 }) },
    });
    show();
    expect(dots()).toEqual([[50.03, 8]]);
    // The line is as far as the pointer, whose way ends half a thumb before the edges.
    expect(element((e) => e.type === "input").props.value).toBe(375);
  });

  it("shows a picked kilometer without the charts, too", () => {
    open({ "runningmate-map-charts": "hidden" });
    click(split("5:15"));
    expect(dots()).toEqual([[50.02, 8]]);
    expect(map.panTo).not.toHaveBeenCalled();
    click(split("5:15"));
    expect(dots()).toEqual([]);
    click(split("5:15"));
    // Nothing tells any more what the dot is.
    click(button("Kilometers"));
    expect(dots()).toEqual([]);
  });

  it.each([[null], [[]], [points.slice(0, 1)]])("says so without a track", (series) => {
    loaded.series = series;
    expect(open()).toBe("|No archived TCX file for this activity.|");
  });

  it("says so without kilometers", () => {
    loaded.segments = [];
    expect(open()).toContain("|No kilometers for this activity.|");
  });
});
