import { createElement, type ReactNode } from "react";
import { renderToString } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

// Without a window there is nothing that keeps state or runs effects between two renders, so the
// hooks the page uses are stood in for: one slot per call, in render order.
const hooks = vi.hoisted(() => ({
  slots: [] as { value?: unknown; deps?: unknown[] }[],
  next: 0,
  effects: [] as (() => void)[],
  slot() {
    return (this.slots[this.next++] ??= {});
  },
}));
vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  useState: (initial: unknown) => {
    const slot = hooks.slot();
    if (!("value" in slot)) slot.value = initial;
    return [slot.value, (value: unknown) => (slot.value = value)];
  },
  useRef: (initial: unknown) => {
    const slot = hooks.slot();
    slot.value ??= { current: initial };
    return slot.value;
  },
  useEffect: (effect: () => void, deps: unknown[]) => {
    const slot = hooks.slot();
    if (slot.deps?.every((dep, i) => Object.is(dep, deps[i]))) return;
    slot.deps = deps;
    hooks.effects.push(effect);
  },
}));

type HeatTrack = { view: string; line: string };
let result: { data: { tracks: HeatTrack[] }; isPlaceholderData: boolean };
let keys: unknown[][] = [];
vi.mock("@tanstack/react-query", () => ({
  keepPreviousData: undefined,
  useQuery: ({ queryKey }: { queryKey: unknown[] }) => {
    keys.push(queryKey);
    return result;
  },
}));
vi.mock("@/features/dashboard/use-today", () => ({ useToday: () => new Date(2026, 11, 24) }));
let pickPeriod: (period: string) => void;
vi.mock("@/components/choice", () => ({
  Choices: ({ label, onChange }: { label: string; onChange: typeof pickPeriod }) => {
    if (label === "Period") pickPeriod = onChange;
    return null;
  },
}));

const drawn: { color: string }[] = [];
const map = {
  fitBounds: vi.fn(),
  invalidateSize: () => {},
  getContainer: () => ({}),
};
vi.mock("react-leaflet", () => ({
  MapContainer: ({ children }: { children: ReactNode }) => children,
  useMap: () => map,
  ZoomControl: ({ zoomInTitle, zoomOutTitle }: Record<string, string>) =>
    `${zoomInTitle}, ${zoomOutTitle}`,
}));
vi.mock("leaflet", () => ({
  default: {
    canvas: () => ({ remove: () => {} }),
    polyline: (_: unknown, style: { color: string }) => drawn.push(style),
    layerGroup: () => ({ addTo: () => ({ remove: () => {} }) }),
  },
}));
vi.mock("@/features/detail/basemap", () => ({ Basemap: () => null, MapCredit: () => null }));
let pickRange: (range: { from: string; to: string }) => void;
vi.mock("@/features/connectors/range-fields", () => ({
  RangeFields: ({ onChange }: { onChange: typeof pickRange }) => {
    pickRange = onChange;
    return null;
  },
}));
vi.stubGlobal("document", { documentElement: { classList: { contains: () => false } } });
// The colour of a variable is its name.
vi.stubGlobal("getComputedStyle", () => ({ getPropertyValue: (name: string) => name }));
vi.stubGlobal(
  "ResizeObserver",
  class {
    observe() {}
    disconnect() {}
  },
);

const { RouteHeatmapPage } = await import("./route-heatmap-page");
const { setLanguage } = await import("@/i18n");

function render() {
  hooks.next = 0;
  const html = renderToString(createElement(RouteHeatmapPage));
  hooks.effects.splice(0).forEach((effect) => effect());
  return html;
}

// Encoded polylines of two points each.
const HERE = "_p~iF~ps|U_ulLnnqC";
const THERE = "_t~fGfzxbW_ulLnnqC";

describe("route heatmap", () => {
  it("fits the map to a new selection, not to tracks arriving for the same one", () => {
    const show = (lines: string[], isPlaceholderData = false) => {
      const tracks = lines.map((line) => ({ view: "Running", line }));
      result = { data: { tracks }, isPlaceholderData };
      render();
    };

    // The first track to arrive on an empty map is fitted.
    show([]);
    expect(map.fitBounds).toHaveBeenCalledTimes(0);
    show([HERE]);
    expect(map.fitBounds).toHaveBeenCalledTimes(1);

    // Another one in the background leaves the view where the user put it.
    show([HERE, THERE]);
    expect(map.fitBounds).toHaveBeenCalledTimes(1);

    // A new selection is fitted once its own tracks are there.
    pickPeriod("custom");
    show([HERE, THERE]);
    pickRange({ from: "2026-01-01", to: "" });
    show([HERE, THERE], true);
    expect(map.fitBounds).toHaveBeenCalledTimes(1);
    show([THERE]);
    expect(map.fitBounds).toHaveBeenCalledTimes(2);
  });

  it("names its zoom buttons in the language of the app", () => {
    hooks.slots = [];
    result = { data: { tracks: [] }, isPlaceholderData: false };
    setLanguage("de");
    expect(render()).toContain("Vergrößern, Verkleinern");
    setLanguage("en");
  });

  it("colours each line by its sport", () => {
    hooks.slots = [];
    drawn.length = 0;
    const views = ["Running", "Cycling", "Walking", "All"];
    result = {
      data: { tracks: views.map((view) => ({ view, line: HERE })) },
      isPlaceholderData: false,
    };
    render();
    expect(drawn.map(({ color }) => color)).toEqual([
      "--sport-running",
      "--sport-cycling",
      "--sport-walking",
      "--primary",
    ]);
  });

  it("asks for the days of the period chosen, with fields for days of one's own", () => {
    hooks.slots = [];
    result = { data: { tracks: [] }, isPlaceholderData: false };
    const asked = () => {
      keys = [];
      pickRange = undefined as never;
      render();
      return { filter: keys[0][3], hasFields: pickRange !== undefined };
    };
    const day = (month: number, date: number, ...time: number[]) =>
      new Date(2026, month, date, ...time).getTime() / 1000;

    expect(asked()).toEqual({ filter: {}, hasFields: false });
    pickPeriod("year");
    const year = { minDate: day(0, 1), maxDate: day(11, 31, 23, 59, 59) };
    expect(asked()).toEqual({ filter: year, hasFields: false });
    pickPeriod("custom");
    expect(asked()).toEqual({ filter: {}, hasFields: true });
    pickRange({ from: "2026-03-01", to: "" });
    expect(asked().filter).toEqual({ minDate: day(2, 1) });
    // Kept for coming back to it.
    pickPeriod("all");
    expect(asked()).toEqual({ filter: {}, hasFields: false });
    pickPeriod("custom");
    expect(asked().filter).toEqual({ minDate: day(2, 1) });
  });
});
