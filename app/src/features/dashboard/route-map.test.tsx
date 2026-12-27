import { afterEach, describe, expect, it, vi } from "vitest";
import { renderToStaticMarkup } from "react-dom/server";

// Leaflet needs a browser: its lines and dots only tell where they are, and in which colour.
vi.mock("react-leaflet", () => {
  type Drawn = {
    positions?: unknown;
    center?: unknown;
    pathOptions: { color: string; fillColor?: string };
    children?: React.ReactNode;
  };
  const Part = ({ children }: { children?: React.ReactNode }) => children;
  const Shape = ({ positions, center, pathOptions, children }: Drawn) => (
    <i>
      {JSON.stringify(positions ?? center)} {pathOptions.fillColor ?? pathOptions.color} {children}
    </i>
  );
  return { MapContainer: Part, Tooltip: Part, Polyline: Shape, CircleMarker: Shape, useMap: vi.fn };
});
vi.mock("@/features/detail/basemap", () => ({ Basemap: () => null, MapCredit: () => null }));

const { RouteMap } = await import("./route-map");

const points = [0, 1, 2, 3].map((i) => ({ latitude: i, longitude: 0, distance: i }));
const drawn = (passes?: object[], isDark = false) => {
  vi.stubGlobal("document", { documentElement: { classList: { contains: () => isDark } } });
  const html = renderToStaticMarkup(<RouteMap points={points} passes={passes as never} />);
  return [...html.matchAll(/<i>(.*?)<\/i>/g)].map(([, shape]) => shape.trim());
};
afterEach(() => void vi.unstubAllGlobals());

describe("the route", () => {
  const [route, start, end] = ["[[0,0],[1,0],[2,0],[3,0]]", "[0,0] #f6b48f", "[3,0] #e13342"];

  it("is a line from its start to its end", () => {
    expect(drawn()).toEqual([`${route} #f37651`, start, end]);
  });

  it("has the passes over segments on it, numbered as they are listed", () => {
    const passes = [
      // Too short to be seen, so its number is left out.
      { id: 7, startKm: 0.2, endKm: 0.4 },
      { id: 8, startKm: 1, endKm: 2 },
    ];
    expect(drawn(passes)).toEqual([
      `${route} #701f57`,
      "[[1,0],[2,0]] #f37651",
      start,
      end,
      "[1,0] #f37651 2",
    ]);
    expect(drawn(passes, true).slice(0, 2)).toEqual([`${route} #f37651`, "[[1,0],[2,0]] #fde8dc"]);
  });
});
