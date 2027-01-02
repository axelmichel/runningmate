import { beforeEach, describe, expect, it, vi } from "vitest";

import type { ActivityDetail } from "@/bindings/ActivityDetail";
import type { TrackPoint } from "@/bindings/TrackPoint";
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
vi.mock("@tauri-apps/api/core", async () => ({
  invoke: (await import("@/test/backend")).command,
  convertFileSrc: (path: string) => path,
}));
const dialog = vi.hoisted(() => ({ open: vi.fn(), save: vi.fn() }));
vi.mock("@tauri-apps/plugin-dialog", () => dialog);
vi.mock("@/components/ui/select", () => {
  const Part = (props: object) => (void props, null);
  return {
    Select: (props: object) => (void props, null),
    SelectContent: Part,
    SelectItem: Part,
    SelectTrigger: Part,
    SelectValue: Part,
  };
});

const { Select } = await import("@/components/ui/select");
const { ColumnsContext } = await import("@/hooks/use-frame");
const { ColorChoice, ColorField, Range, SizeInput, Swatch, Tick } =
  await import("./share-controls");
const { SelectionPanel } = await import("./selection-panel");
const { drawShareImage } = await import("./share-render");
const { DEFAULT_SCENE, infoItems, routeOf } = await import("./share-scene");
const { ShareTab } = await import("./share-tab");

const run = {
  id: 7,
  title: "Morning run",
  date: 0,
  distance: 8.4,
  duration: 2778,
  elevationGain: 86,
  viewMode: "Running",
} as ActivityDetail;
const points = [0, 1, 2].map((i) => ({ latitude: 50 + i / 100, longitude: 8 })) as TrackPoint[];

let page: ReturnType<typeof openWindow>;
const open = (more: Partial<ActivityDetail> = {}, columns: 2 | 3 = 3) => {
  page = openWindow(1440);
  vi.stubGlobal("document", { fonts: { load: () => Promise.resolve() } });
  return textOf(
    show(
      <ColumnsContext value={columns}>
        <ShareTab activity={{ ...run, ...more }} />
      </ColumnsContext>,
    ),
  );
};
/** The settings as they are kept for the next image. */
const scene = () => JSON.parse(page.storage.get("runningmate-share-scene")!);
/** Calls `handler` of the control with this label. */
const use = (type: unknown, label: string, handler: string, value?: unknown) => {
  const { props } = element((e) => e.type === type && e.props.label === label);
  (props[handler] as (value: unknown) => void)(value);
  return textOf(show());
};
const pick = (label: string) => {
  const { props } = element(
    (e) => e.type === "button" && [e.props.children].flat().includes(label),
  );
  (props.onClick as () => void)();
  return textOf(show());
};
/** The backgrounds as buttons: pressed, or not to be chosen. */
const swatches = (is: "aria-pressed" | "disabled") =>
  elements((e) => e.type === "button" && String(e.props.className).includes("size-11"))
    .filter((e) => e.props[is])
    .map((e) => e.props["aria-label"]);
const labels = (type: unknown) =>
  elements((e) => e.type === type).map((e) => [e.props.label, e.props.isDisabled ?? false]);

beforeEach(() => {
  close();
  resetBackend();
  loaded.series = points;
});

describe("the image of an activity", () => {
  it("has a size of a platform, or any other one", () => {
    expect(open()).toContain("|1080 × 1350 px|");
    expect(pick("Story 9:16")).toContain("|1080 × 1920 px|");
    expect(scene()).toMatchObject({ width: 1080, height: 1920 });
    expect(pick("Custom size")).toContain("|Width (px)|");
    use(SizeInput, "Width (px)", "onChange", 900);
    use(SizeInput, "Height (px)", "onChange", 700);
    expect(scene()).toMatchObject({ width: 900, height: 700 });
    expect(pick("Post 1:1")).not.toContain("Width (px)");
  });

  it("has every background with its settings", () => {
    open();
    expect(labels(Swatch).map(([label]) => label)).toEqual([
      "Gradient",
      "Single colour",
      "Photo",
      "Light map",
      "Dark map",
      "Transparent",
    ]);
    use(Swatch, "Gradient", "onClick");
    use(ColorField, "From", "onChange", "#010203");
    use(ColorField, "To", "onChange", "#040506");
    use(Range, "Direction", "onChange", 90);
    expect(scene()).toMatchObject({
      background: "gradient",
      gradientFrom: "#010203",
      gradientTo: "#040506",
      gradientAngle: 90,
    });
    expect(labels(Range).map(([label]) => label)).not.toContain("Darken");
    use(Swatch, "Single colour", "onClick");
    use(ColorField, "Colour", "onChange", "#070809");
    expect(scene()).toMatchObject({ background: "color", color: "#070809" });
    use(Swatch, "Dark map", "onClick");
    expect(swatches("aria-pressed")).toEqual(["Dark map"]);
    use(Range, "Darken", "onChange", 0.4);
    expect(scene()).toMatchObject({ background: "map", mapDark: true, dim: 0.4 });
    use(Swatch, "Light map", "onClick");
    expect(scene().mapDark).toBe(false);
    expect(use(Swatch, "Photo", "onClick")).toContain("|Choose image…|This activity has no photos");
    use(Swatch, "Transparent", "onClick");
    expect(scene().background).toBe("transparent");
  });

  it("offers the photos of the activity", () => {
    loaded.media = [
      { id: 1, mediaType: "image", missing: false, filePath: "a.jpg" },
      { id: 2, mediaType: "image", missing: false, filePath: "b.jpg" },
      { id: 3, mediaType: "video", missing: false, filePath: "c.mp4" },
    ];
    open();
    expect(use(Swatch, "Photo", "onClick")).not.toContain("no photos");
    const photos = () =>
      elements((e) => e.type === "button" && /jpg|mp4/.test(String(e.props.title)));
    expect(photos().map((e) => e.props["aria-pressed"])).toEqual([true, false]);
    (photos()[1].props.onClick as () => void)();
    show();
    expect(photos().map((e) => e.props["aria-pressed"])).toEqual([false, true]);
  });

  it("takes any other picture", async () => {
    dialog.open.mockResolvedValue("other.jpg");
    open();
    use(Swatch, "Photo", "onClick");
    pick("Choose image…");
    await vi.waitFor(() => expect(textOf(show())).not.toContain("no photos"));
  });

  it("shows the route and the facts that are ticked", () => {
    open();
    use(Tick, "Show the route", "onChange", false);
    use(Tick, "Pace", "onChange", !DEFAULT_SCENE.info.fields.includes("pace"));
    expect(scene().route.show).toBe(false);
    expect(scene().info.fields.includes("pace")).toBe(!DEFAULT_SCENE.info.fields.includes("pace"));
    use(Tick, "Show the facts", "onChange", false);
    expect(scene().info.show).toBe(false);
    expect(labels(Tick).map(([label]) => label)).not.toContain("Pace");
  });

  it("has neither a route nor a map without GPS, and the speed of a ride", () => {
    loaded.series = null;
    open({ viewMode: "Cycling" });
    expect(swatches("disabled")).toEqual(["Light map", "Dark map"]);
    expect(labels(Tick)).toContainEqual(["This activity has no GPS track.", true]);
    expect(labels(Tick)).toContainEqual(["Average speed", false]);
  });

  it("has all settings beside it at any width", () => {
    for (const columns of [3, 2] as const) {
      const html = open({}, columns);
      expect(html.match(/\|Background\|/g)).toHaveLength(1);
      expect(html.match(/\|Nothing selected\|/g)).toHaveLength(1);
      close();
    }
  });

  it("looks the same in light and dark", () => {
    const drawn = (theme: string) => {
      vi.stubGlobal("document", { documentElement: { className: theme } });
      vi.stubGlobal("getComputedStyle", () => ({ getPropertyValue: () => theme, color: theme }));
      const calls: unknown[] = [];
      const ctx = new Proxy({} as Record<string, unknown>, {
        get: (_, name) => {
          if (name === "canvas") return { width: 1080, height: 1080 };
          return (...input: unknown[]) => {
            calls.push([name, input]);
            return { width: 100, addColorStop: (...stop: unknown[]) => calls.push(stop) };
          };
        },
        set: (_, name, value) => (calls.push([name, typeof value === "object" ? "" : value]), true),
      });
      drawShareImage(
        ctx as unknown as CanvasRenderingContext2D,
        DEFAULT_SCENE,
        routeOf(points),
        infoItems(run, DEFAULT_SCENE.info.fields),
        { tile: () => undefined, background: undefined },
      );
      return calls;
    };
    expect(drawn("light").length).toBeGreaterThan(10);
    expect(JSON.stringify(drawn("dark"))).toBe(JSON.stringify(drawn("light")));
  });
});

describe("what is selected on the image", () => {
  const set = vi.fn();
  const does = {
    onAlign: vi.fn(),
    onDistribute: vi.fn(),
    onGroup: vi.fn(),
    onUngroup: vi.fn(),
    onReset: vi.fn(),
  };
  type Props = Parameters<typeof SelectionPanel>[0];
  const panel = (more: Partial<Props>) => {
    openWindow(1440);
    return textOf(
      show(
        <SelectionPanel
          scene={DEFAULT_SCENE}
          set={set}
          shown={["route", "distance", "pace"]}
          selected={[]}
          units={[]}
          isGrouped={false}
          isRide={false}
          {...does}
          {...more}
        />,
      ),
    );
  };
  const isOff = (label: string) =>
    element((e) => e.type === "button" && (e.props["aria-label"] ?? e.props.children) === label)
      .props.disabled;

  it("has the look of everything while nothing is", () => {
    const html = panel({});
    expect(html).toContain("|Nothing selected|");
    expect(elements((e) => e.type === ColorChoice)).toHaveLength(2);
    expect(labels(Range).map(([label]) => label)).toEqual(["Size", "Line width", "Text size"]);
    expect(isOff("Align left edges")).toBe(true);
    expect([isOff("Group"), isOff("Ungroup")]).toEqual([true, true]);
  });

  it("has the look of the route or of the texts, and lines one up on the image", () => {
    expect(panel({ selected: ["route"], units: [["route"]] })).toMatch(/^\|Route\|/);
    expect(labels(Range).map(([label]) => label)).toEqual(["Size", "Line width"]);
    use(Range, "Size", "onChange", 0.5);
    expect(set).toHaveBeenLastCalledWith({ route: { ...DEFAULT_SCENE.route, size: 0.5 } });
    use(Range, "Line width", "onChange", 2);
    expect(set).toHaveBeenLastCalledWith({ route: { ...DEFAULT_SCENE.route, lineWidth: 2 } });
    expect(isOff("Left edge of the image")).toBe(false);
    expect(isOff("Group")).toBe(true);
    const ride = panel({ selected: ["pace"], units: [["pace"]], isRide: true });
    expect(ride).toMatch(/^\|Average speed\|/);
    expect(labels(Range).map(([label]) => label)).toEqual(["Text size"]);
    use(Range, "Text size", "onChange", 0.7);
    expect(set).toHaveBeenLastCalledWith({ info: { ...DEFAULT_SCENE.info, size: 0.7 } });
  });

  it("lines several up with each other, spreads and groups them", () => {
    const selected: Props["selected"] = ["route", "distance", "pace"];
    const html = panel({ selected, units: selected.map((id) => [id]) });
    expect(html).toContain("|3 selected|");
    const click = (label: string) =>
      (
        element((e) => e.type === "button" && (e.props["aria-label"] ?? e.props.children) === label)
          .props.onClick as () => void
      )();
    click("Align left edges");
    click("Align top edges");
    expect(does.onAlign.mock.calls).toEqual([["left"], ["top"]]);
    click("Group");
    click("Reset positions");
    expect(does.onGroup).toHaveBeenCalledOnce();
    expect(does.onReset).toHaveBeenCalledOnce();
    panel({ selected, units: [selected], isGrouped: true });
    expect([isOff("Group"), isOff("Ungroup")]).toEqual([true, false]);
    click("Ungroup");
    expect(does.onUngroup).toHaveBeenCalledOnce();
  });

  it("snaps to a grid of the chosen size", () => {
    expect(panel({})).not.toContain("Hold Option");
    use(Tick, "Show the grid and snap to it", "onChange", true);
    expect(set).toHaveBeenLastCalledWith({ grid: { ...DEFAULT_SCENE.grid, show: true } });
    const grid = { ...DEFAULT_SCENE.grid, show: true };
    expect(panel({ scene: { ...DEFAULT_SCENE, grid } })).toContain("Hold Option");
    const { onValueChange } = element((e) => e.type === Select).props;
    (onValueChange as (value: string) => void)("8");
    expect(set).toHaveBeenLastCalledWith({ grid: { ...grid, divisions: 8 } });
  });
});
