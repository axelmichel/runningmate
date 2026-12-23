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

let result: { data: { tracks: string[] }; isPlaceholderData: boolean };
vi.mock("@tanstack/react-query", () => ({
  keepPreviousData: undefined,
  useQuery: () => result,
}));

const map = {
  fitBounds: vi.fn(),
  invalidateSize: () => {},
  getContainer: () => ({}),
};
vi.mock("react-leaflet", () => ({
  MapContainer: ({ children }: { children: ReactNode }) => children,
  useMap: () => map,
}));
vi.mock("leaflet", () => ({
  default: {
    canvas: () => ({ remove: () => {} }),
    polyline: () => ({}),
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
vi.stubGlobal(
  "ResizeObserver",
  class {
    observe() {}
    disconnect() {}
  },
);

const { RouteHeatmapPage } = await import("./route-heatmap-page");

function render() {
  hooks.next = 0;
  renderToString(createElement(RouteHeatmapPage));
  hooks.effects.splice(0).forEach((effect) => effect());
}

// Encoded polylines of two points each.
const HERE = "_p~iF~ps|U_ulLnnqC";
const THERE = "_t~fGfzxbW_ulLnnqC";

describe("route heatmap", () => {
  it("fits the map to a new selection, not to tracks arriving for the same one", () => {
    const show = (tracks: string[], isPlaceholderData = false) => {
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
    pickRange({ from: "2026-01-01", to: "" });
    show([HERE, THERE], true);
    expect(map.fitBounds).toHaveBeenCalledTimes(1);
    show([THERE]);
    expect(map.fitBounds).toHaveBeenCalledTimes(2);
  });
});
