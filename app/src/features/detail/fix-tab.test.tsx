import { beforeEach, describe, expect, it, vi } from "vitest";

import type { FixSource } from "@/bindings/FixSource";
import type { ViewMode } from "@/bindings/ViewMode";
import { close, element, elements, openWindow, show, type Seen } from "@/test/app-window";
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
// A map needs a browser.
const map = vi.hoisted(() => ({ click: (() => {}) as (event: object) => void }));
vi.mock("react-leaflet", () => ({
  Marker: () => null,
  Polyline: () => null,
  useMapEvents: ({ click }: { click?: typeof map.click }) => {
    if (click) map.click = click;
    return {
      latLngToContainerPoint: ([lat]: number[]) => ({
        distanceTo: (at: number) => Math.abs(lat - at) * 10_000,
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
    Mark: Part,
  };
});
vi.mock("./map-icons", () => ({ GRAB_ICON: {}, HANDLE_ICON: {} }));
vi.mock("recharts", async (original) => ({
  ...(await original<typeof import("recharts")>()),
  ResponsiveContainer: ({ children }: { children: React.ReactNode }) => children,
  LineChart: (props: object) => (void props, null),
}));

const { LineChart } = await import("recharts");
const { AlertDialogAction } = await import("@/components/ui/alert-dialog");
const { Input } = await import("@/components/ui/input");
const { FixTab } = await import("./fix-tab");
const { MapFrame } = await import("./map-frame");
const { GuardContext } = await import("./use-unsaved-guard");

/** A minute due north, 10 m a second, then a bit too high a heart rate and none at all. */
const samples = Array.from({ length: 61 }, (_, i) => ({
  time: 1_000_000 + i * 1000,
  lat: 50 + (i * 10) / 111_195,
  lon: 8,
  elevation: 0,
  heartRate: i >= 20 && i < 35 ? null : 140,
  steps: 170,
}));
const source: FixSource = {
  samples,
  issues: [{ kind: "spike", start: 30, end: 40 }],
  hasOriginal: true,
  center: null,
  view: "Running",
};

let isStopped = false;
const guard = {
  register: () => {},
  guard: (action: () => void) => void (isStopped || action()),
  asking: false,
};
const open = (view: ViewMode = "Running") =>
  textOf(
    show(
      <GuardContext value={guard}>
        <FixTab activityId={7} view={view} />
      </GuardContext>,
    ),
  );
const isButton = (e: Seen, label: string) =>
  e.type === "button" && [e.props.children].flat().includes(label);
const button = (label: string) => element((e) => isButton(e, label)).props;
const has = (label: string) => elements((e) => isButton(e, label)).length > 0;
const press = (props: Record<string, unknown>) => {
  (props.onClick as (event?: object) => void)({});
  return textOf(show());
};
const problem = () =>
  element(
    (e) => e.type === "button" && String(e.props.className).includes("w-full items-center gap-3"),
  ).props;
/** Changes to another part, whose editor starts afresh after the two states of the tab. */
const choose = (part: string) => {
  (button(part).onClick as () => void)();
  close(2);
  return textOf(show());
};
const clickMap = (lat: number) => {
  map.click({ latlng: { lat, lng: 8 }, containerPoint: lat });
  return textOf(show());
};
const SAVE = "Save and recompute";

beforeEach(() => {
  close();
  resetBackend();
  vi.clearAllMocks();
  openWindow(1440, { "runningmate-fix-snap": "off" });
  isStopped = false;
  loaded.fixSource = source;
});

describe("fixing the route", () => {
  it("names the problems, where and when, and the length of the route", () => {
    const html = open();
    expect(html).toContain("|Problems found|GPS spike|km 0.3 to 0.4 · 0:10 long, after 0:30|");
    expect(html).toContain("|Recorded|0.60 km|After the fixes|0.60 km|Save and recompute|");
    expect(html).toContain("|Reset to original|The original file is kept.|");
    expect(button(SAVE).disabled).toBe(true);
    expect(html).toContain("Drag the track to move it, or pick a stretch to redraw.");
  });

  it("redraws a problem and saves it", async () => {
    open();
    const html = press(problem());
    expect(html).toContain("|Redraw|Click the route on the map; drag points to move them.|");
    expect(html).toContain("|100 m|instead of 100 m|km 0.3 to 0.4 · 0:10 long, after 0:30|");
    expect(problem()["aria-pressed"]).toBe(true);
    expect(button("Undo point").disabled).toBe(true);
    clickMap(50.0032);
    expect(button("Undo point").disabled).toBe(false);
    const used = press(button("Use route"));
    expect(used).toContain("|Fixes|Route redrawn|km 0.3 to 0.4 · 0:10 long, after 0:30|");
    press(button(SAVE));
    await vi.waitFor(() => expect(toast.success).toHaveBeenCalledOnce());
    expect(calls).toHaveLength(1);
    expect(calls[0]).toMatchObject([
      "apply_activity_fix",
      { id: 7, edits: [{ from: samples[30].time, to: samples[40].time }] },
    ]);
    press(element((e) => e.props["aria-label"] === "Remove" && typeof e.type !== "string").props);
    expect(textOf(show())).toContain("|No fixes yet.|");
  });

  it("redraws a stretch picked on the map", () => {
    open();
    expect(press(button("Pick a stretch on the map"))).toContain("Click where the stretch starts.");
    expect(has("Pick a stretch on the map")).toBe(false);
    expect(element((e) => e.type === MapFrame).props.isMarking).toBe(true);
    clickMap(51);
    expect(toast.info).toHaveBeenCalledOnce();
    expect(clickMap(samples[10].lat)).toContain("Click where the stretch ends.");
    expect(clickMap(samples[20].lat)).toContain("|100 m|instead of 100 m|km 0.1 to 0.2 ·");
    expect(has("Pick another stretch")).toBe(true);
    expect(press(button("Cancel"))).toContain("Drag the track to move it");
  });

  it("draws the whole route where there was no GPS", () => {
    loaded.fixSource = {
      ...source,
      samples: samples.map((sample) => ({ ...sample, lat: null, lon: null })),
      issues: [{ kind: "noGps", start: 0, end: 60 }],
    };
    const html = open();
    expect(html).toContain("|No GPS|1:00 long, after 0:00|");
    expect(html).toContain("|0 m|1:00 long, after 0:00|");
    expect(html).not.toMatch(/instead of|Pick a/);
    expect(press(button("Cancel"))).toContain("Choose the problem above to draw the route.");
  });

  it("resets to the original once confirmed, if there is one", async () => {
    open();
    press(button("Reset to original"));
    expect(element((e) => e.type === MapFrame).props.isHidden).toBe(true);
    press(element((e) => e.type === AlertDialogAction).props);
    await vi.waitFor(() => expect(toast.success).toHaveBeenCalledOnce());
    expect(calls).toEqual([["revert_activity_fix", { id: 7 }]]);
    loaded.fixSource = { ...source, hasOriginal: false, issues: [] };
    const html = open();
    expect(html).toContain("|No GPS problems found.|");
    expect(html).not.toContain("Reset to original|The");
  });
});

describe("fixing the heart rate and steps", () => {
  const select = (label = "Heart rate") => {
    open();
    choose(label);
    return press(problem());
  };
  const data = () =>
    element((e) => e.type === LineChart).props.data as {
      value: number | null;
      original: number | null;
      edited: number | null;
    }[];
  const typeIn = (label: string, value: string) => {
    const { onChange } = element((e) => e.type === Input && e.props["aria-label"] === label).props;
    (onChange as (event: object) => void)({ target: { value } });
    show();
  };

  it("fixes a stretch the chosen way, one after the other", async () => {
    const html = select();
    expect(html).toContain("|bpm|Recorded|");
    expect(html).toMatch(/\|Dropout\|km 0\.\d\d to 0\.\d\d\|/);
    // Too little is recorded to go by the pace, and it says so.
    expect(html).toContain("|Not enough recorded values in the rest of the activity|");
    expect(button("Apply").disabled).toBe(true);
    press(button("Interpolate"));
    expect(button("Apply").disabled).toBe(false);
    expect(data().every(({ original, edited }) => original === null && edited === null)).toBe(true);
    expect(problem()["aria-pressed"]).toBe(true);
    const fixed = press(button("Apply"));
    expect(fixed).not.toContain("|Selected stretch|");
    expect(problem()["aria-pressed"]).toBe(false);
    expect(fixed).toContain("|Fixes|Interpolated|km 0.");
    expect(fixed).toContain("|bpm|Recorded|After the fixes|");
    expect(data()[25]).toMatchObject({ value: 140, original: null, edited: 140 });
    expect(data()[5]).toMatchObject({ value: 140, original: null, edited: null });

    press(problem());
    press(button("Set a fixed value"));
    expect(button("Apply").disabled).toBe(true);
    typeIn("Value", "150");
    expect(press(button("Apply"))).toContain("|Set to 150 bpm|");
    press(problem());
    press(button("Shift"));
    expect(button("Apply").disabled).toBe(true);
    typeIn("Offset", "-5");
    expect(press(button("Apply"))).toContain("|Shifted by -5 bpm|");
    press(button(SAVE));
    await vi.waitFor(() => expect(toast.success).toHaveBeenCalledOnce());
    const [[command, { edits }]] = calls as [[string, { edits: { op: object }[] }]];
    expect(command).toBe("apply_sample_fix");
    expect(edits.map(({ op }) => op)).toEqual([
      { kind: "interpolate" },
      { kind: "set", value: 150 },
      { kind: "offset", value: -5 },
    ]);
  });

  it("fixes any stretch, and still shows what was recorded there", () => {
    select();
    for (const [id, km] of [
      ["fix-from", "0.05"],
      ["fix-to", "0.10"],
    ]) {
      const { onBlur } = element((e) => e.type === Input && e.props.id === id).props;
      (onBlur as (event: object) => void)({ target: { value: km } });
      show();
    }
    expect(textOf(show())).toContain("|Average 140 bpm|");
    press(button("Set a fixed value"));
    typeIn("Value", "150");
    expect(press(button("Apply"))).toContain("|Set to 150 bpm|km 0.05 to 0.10|");
    expect(data()[7]).toMatchObject({ value: 150, original: 140, edited: 150 });
  });

  it("estimates from the pace where enough is recorded", () => {
    const long = Array.from({ length: 1801 }, (_, i) => ({
      ...samples[0],
      time: 1_000_000 + i * 1000,
      lat: 50 + (i * 3 + 40 * Math.sin(i / 60)) / 111_195,
      heartRate: i >= 600 && i < 660 ? null : 140,
    }));
    loaded.fixSource = { ...source, samples: long, issues: [] };
    const html = select();
    expect(html).toContain("|From your pace, the way the rest of the activity follows it|");
    expect(press(button("Apply"))).toContain("|Estimated from the pace|");
  });

  it("has no steps of a ride, and asks before leaving with unsaved fixes", () => {
    open("Cycling");
    expect(has("Steps")).toBe(false);
    expect(has("Heart rate")).toBe(true);
    isStopped = true;
    expect(press(button("Heart rate"))).toContain("|Redraw|");
  });

  it("says so without any values, and where nothing is wrong", () => {
    loaded.fixSource = { ...source, samples: samples.map((s) => ({ ...s, steps: null })) };
    open();
    expect(choose("Steps")).toContain("|This activity has no values recorded here.|");
    loaded.fixSource = { ...source, samples: samples.map((s) => ({ ...s, heartRate: 140 })) };
    expect(choose("Heart rate")).toContain("|No problems found.|");
  });

  it("keeps the fixes when they can't be saved", async () => {
    answers.apply_sample_fix = new Error("no");
    select();
    press(button("Interpolate"));
    press(button("Apply"));
    press(button(SAVE));
    await vi.waitFor(() => expect(toast.error).toHaveBeenCalledOnce());
    expect(textOf(show())).toContain("|Interpolated|");
  });
});
