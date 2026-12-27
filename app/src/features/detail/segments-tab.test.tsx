import { beforeEach, describe, expect, it, vi } from "vitest";

import type { SegmentRow } from "@/bindings/SegmentRow";
import type { ViewMode } from "@/bindings/ViewMode";
import { close, element, elements, show } from "@/test/app-window";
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
const toast = vi.hoisted(() => ({ success: vi.fn(), error: vi.fn() }));
vi.mock("sonner", () => ({ toast }));

const { Input } = await import("@/components/ui/input");
const { SegmentsTab } = await import("./segments-tab");
const { GuardContext } = await import("./use-unsaved-guard");

const row = (index: number, more: Partial<SegmentRow>): SegmentRow => ({
  index,
  distance: 1,
  duration: 330,
  pace: 5.5,
  gap: 5.4,
  speed: 1000 / 330,
  heartRate: 150,
  power: 250,
  steps: 86,
  elevationGain: 12,
  start: index * 1000,
  end: index * 1000 + 1000,
  ...more,
});
const rows = [row(0, {}), row(1, { duration: 300, pace: 5 }), row(2, { distance: 0.42 })];
const activity = {
  distance: 2.42,
  duration: 771,
  avgPace: "05:19",
  avgGap: "05:12",
  avgSpeed: 11.3,
  avgHeartRate: 149,
  avgPower: 248,
  avgSteps: 172,
  elevationGain: 31,
};

let editor: { dirty: boolean } | null = null;
const guard = {
  register: (_: string, registered: typeof editor) => void (editor = registered),
  guard: () => {},
  asking: false,
};
const open = (view: ViewMode = "Running") =>
  textOf(
    show(
      <GuardContext value={guard}>
        <SegmentsTab activityId={7} view={view} />
      </GuardContext>,
    ),
  );
const buttons = (label: string) =>
  elements((e) => typeof e.type !== "string" && e.props.children === label);
const click = (label: string) => {
  (buttons(label)[0].props.onClick as () => void)();
  return textOf(show());
};
const field = (label: string) =>
  element((e) => e.type === Input && e.props["aria-label"] === label).props;
const type = (label: string, value: string) => {
  (field(label).onChange as (event: object) => void)({ target: { value } });
  show();
};

beforeEach(() => {
  close();
  resetBackend();
  vi.clearAllMocks();
  loaded.segments = rows;
  loaded.activity = activity;
});

describe("the kilometers of an activity", () => {
  it("has every value, and those of the whole below", () => {
    const html = open();
    for (const figures of [
      "|km|Time|Pace|GAP|Heart rate|Power|Steps/min|Elevation|",
      "|1|5:30|5:30|5:24|150|250 W|172|12 m|",
      "|3|0.42 km|5:30|5:30|",
      "|2.42|12:51|5:19|5:12|149|248 W|172|31 m|",
      "|Pace in minutes per kilometer.|",
    ]) {
      expect(html).toContain(figures);
    }
  });

  it("has a bar for each, the longest for the fastest full one", () => {
    open();
    const bars = elements((e) => e.type === "div" && e.props.style).map((e) => [
      (e.props.style as { width: string }).width,
      String(e.props.className).includes("--pass"),
    ]);
    expect(bars).toEqual([
      ["40%", false],
      ["85%", true],
      ["40%", false],
    ]);
  });

  it("has the speed of a ride, over 5 km each", () => {
    loaded.segments = rows.map((r) => ({ ...r, distance: 5, speed: 7, gap: null, steps: 0 }));
    const html = open("Cycling");
    expect(html).toContain("|km|Time|km/h|Heart rate|Power|Elevation|5|5:30|25.2|150|250 W|12 m|");
    expect(html).toContain("|2.42|12:51|11.3|149|248 W|31 m|");
    expect(html).toContain("|Speed in kilometers per hour, over 5 km each.|Correct heart rate|");
    expect(html).not.toMatch(/Pace|GAP|Steps/);
    expect(click("Correct heart rate")).toContain("|Enter the average that 5 km should have. ");
  });

  it("has a dash for what wasn't recorded, and then nothing to correct", () => {
    loaded.segments = [
      row(0, { heartRate: 0, power: 0, steps: 0, gap: null, elevationGain: null }),
    ];
    loaded.activity = { ...activity, avgHeartRate: 0, avgPower: 0, avgSteps: 0, avgGap: null };
    const html = open();
    expect(html).toContain("|1|5:30|5:30|–|–|–|–|– m|");
    expect(html).toContain("|5:19|–|–|–|–|31 m|");
    expect(html).not.toContain("Correct");
  });

  it("says so without any", () => {
    loaded.segments = [];
    expect(open()).toBe("|No kilometers for this activity.|");
  });

  it("saves the averages that were corrected", async () => {
    open();
    const html = click("Correct heart rate and steps");
    expect(html).toContain("|Enter the average a kilometer should have. The recorded values are");
    expect(field("Heart rate 1").value).toBe("150");
    const isOff = () => buttons("Save and recompute")[0].props.disabled;
    expect(isOff()).toBe(true);
    type("Heart rate 2", "140");
    type("Steps/min 2", "180");
    expect(isOff()).toBe(false);
    expect(editor?.dirty).toBe(true);
    click("Save and recompute");
    await vi.waitFor(() => expect(toast.success).toHaveBeenCalledOnce());
    expect(calls).toEqual([
      [
        "apply_sample_fix",
        {
          id: 7,
          edits: [
            { channel: "heartRate", from: 1000, to: 1999, op: { kind: "offset", value: -10 } },
            { channel: "steps", from: 1000, to: 1999, op: { kind: "offset", value: 8 } },
          ],
        },
      ],
    ]);
    show();
    expect(buttons("Save and recompute")).toHaveLength(0);
  });

  it("keeps what is typed when it can't be saved, until it is cancelled", async () => {
    answers.apply_sample_fix = new Error("no");
    open();
    click("Correct heart rate and steps");
    type("Heart rate 1", "140");
    click("Save and recompute");
    await vi.waitFor(() => expect(toast.error).toHaveBeenCalledOnce());
    show();
    expect(field("Heart rate 1").value).toBe("140");
    click("Cancel");
    expect(editor?.dirty).toBe(false);
    click("Correct heart rate and steps");
    expect(field("Heart rate 1").value).toBe("150");
  });
});
