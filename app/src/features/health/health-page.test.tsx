import type { ReactNode } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import type { FitnessDay } from "@/bindings/FitnessDay";
import { close, element, elements, show } from "@/test/app-window";
import { asked, loaded, resetBackend, textOf } from "@/test/backend";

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
// The charts need a browser to measure them.
vi.mock("@/components/ui/chart", async (original) => ({
  ...(await original<object>()),
  ChartContainer: ({ children }: { children: ReactNode }) => <div data-chart>{children}</div>,
}));
vi.mock("recharts", async (original) =>
  Object.fromEntries(
    Object.keys(await original<object>()).map((name) => [
      name,
      name.endsWith("Chart") ? ({ children }: { children: ReactNode }) => children : () => null,
    ]),
  ),
);

const { ReferenceLine } = await import("recharts");
const { ScaleBar } = await import("./scale-bar");
const { HealthPage } = await import("./health-page");

const day = (day: string, fitness: number, fatigue: number): FitnessDay => ({
  day,
  fitness,
  fatigue,
  form: fitness - fatigue,
});
const empty = {
  fitness: [] as FitnessDay[],
  fitnessPeak: null as FitnessDay | null,
  heartRate: [] as object[],
  references: null as number[] | null,
  zones: null as object[] | null,
  activities: 0,
  cardio: { vo2max: null, source: null, age: null, rating: null } as object,
};
const full = {
  ...empty,
  fitness: [day("2026-10-01", 192, 180), day("2026-12-24", 200, 212)],
  fitnessPeak: day("2026-08-01", 230, 230),
  heartRate: [
    { date: 1, viewMode: "Running", avgHeartRate: 140, trend: 143 },
    { date: 2, viewMode: "Cycling", avgHeartRate: 146, trend: 143 },
  ],
  references: [130, 160, 185],
  zones: [{ zone: 1, minBpm: 0, maxBpm: 130, percent: 100, seconds: 3600 }],
  activities: 3,
  cardio: {
    vo2max: 48.1,
    source: "heartRate",
    age: 40,
    rating: { level: "excellent", gender: "male", ageGroup: 40, bounds: [38.5, 42.4, 45.6, 50] },
  },
};
const open = (report?: object) => {
  if (report) loaded.health = report;
  return textOf(show(<HealthPage />));
};
const press = (label: string) => {
  const { onClick } = element(
    (e) => e.type === "button" && [e.props.children].flat().includes(label),
  ).props;
  (onClick as () => void)();
  return textOf(show());
};
const isPressed = (label: string) =>
  element((e) => e.type === "button" && [e.props.children].flat().includes(label)).props[
    "aria-pressed"
  ];
const date = (key: "from" | "to") =>
  element((e) => e.type === "input" && e.props.id === `health-${key}`).props;
const enter = (key: "from" | "to", value: string) => {
  (date(key).onChange as (event: object) => void)({ target: { value } });
  return textOf(show());
};
/** Bounds of the report as last asked for. */
const period = () => Object.values(asked).at(-1)!.queryKey.slice(1) as number[];

beforeEach(() => {
  vi.useFakeTimers({ toFake: ["Date"], now: new Date(2026, 11, 24, 12) });
  close();
  resetBackend();
});
afterEach(() => void vi.useRealTimers());

describe("the fitness", () => {
  it("is given with its cards, the time in zones below the heart rate", () => {
    const page = open(full);
    expect(page).toContain(
      "|Activities|3|2 with heart rate|Average heart rate|143|bpm|Fitness|87 %|of your best (Aug 1, 2026) · +4 %|Form|-6 %|Grey zone|",
    );
    expect(page).toContain("|Cardio fitness (VO2max)|Excellent for your age|48.1|ml/kg/min|");
    expect(page).toContain("|Estimated from heart rate: your runs from 3 km");
    expect(page).toContain("|Form|Grey zone|-6 %|of your fitness|");
    expect(page).toContain("|Fitness trend|91 days|Fitness|200|Fatigue|212|Form|-12|");
    const order = ["Average heart rate per activity", "Time in zones", "Form is fitness minus"];
    expect(order.map((text) => page.indexOf(text))).toEqual(
      order.map((text) => page.indexOf(text)).sort((a, b) => a - b),
    );
    expect(elements((e) => e.type === ScaleBar)).toHaveLength(2);
  });

  it("has lines where zones 2 and 4 begin", () => {
    const lines = () =>
      elements((e) => e.type === ReferenceLine && e.props.y !== 0).map(({ props }) => props.y);
    expect(open(full)).toContain("Lines: zone 2 and zone 4");
    expect(lines()).toEqual([130, 160]);
    expect(open({ ...full, references: null })).not.toContain("Lines: zone 2");
    expect(lines()).toEqual([]);
  });

  it("says what is missing for each card", () => {
    const page = open(empty);
    expect(page).toContain("|Activities|0|0 with heart rate|Average heart rate|–|");
    expect(page).toContain("An estimate needs a run of 3 km or more with heart rate");
    expect(page).toContain("No heart-rate data in this period.");
    expect(page).toContain("Set your heart-rate zones in the user settings to see this.");
    expect(page.match(/No activity with heart rate up to the end of this period\./g)).toHaveLength(
      2,
    );
    expect(page).not.toMatch(/Lines: zone 2|Grey zone/);
    close();
    expect(open({ ...empty, references: [130, 160] })).not.toContain("Lines: zone 2");
  });

  it("names the source of the VO2max", () => {
    for (const [source, text] of [
      ["measured", "Apple Health &amp; Garmin: the mean of"],
      ["appleHealth", "Apple Health: the latest value"],
      ["garmin", "Garmin: the latest value"],
      ["heartRate", "Estimated from heart rate:"],
      ["profile", "From your user settings:"],
    ]) {
      close();
      expect(open({ ...full, cardio: { ...full.cardio, source } })).toContain(`|${text}`);
    }
  });

  it("isn't rated without age and sex, and may be from the profile", () => {
    const cardio = { ...full.cardio, source: "profile", rating: null };
    const page = open({ ...full, cardio });
    expect(page).toContain("|48.1|ml/kg/min|From your user settings:");
    expect(page).toContain("Add your birthday and sex");
    expect(elements((e) => e.type === ScaleBar)).toHaveLength(1);
  });
});

describe("the period of the fitness", () => {
  it("is one of the last months, or has a first and last day", () => {
    open(full);
    expect(isPressed("3 months")).toBe(true);
    expect(elements((e) => e.props.type === "date")).toEqual([]);
    const before = period();
    press("Custom period");
    expect(isPressed("3 months")).toBe(false);
    expect([date("from").value, date("to").value]).toEqual(["2026-09-25", "2026-12-24"]);
    expect(period()).toEqual(before);
    expect(enter("from", "2026-12-01")).toContain("|Fitness trend|24 days|");
    expect(period()[0]).toBeGreaterThan(before[0]);
    press("1 month");
    press("Custom period");
    expect(date("from").value).toBe("2026-12-01");
  });

  it("isn't asked for as long as its days don't fit", () => {
    const hint = "Enter a first and a last day";
    expect(open(full)).not.toContain(hint);
    press("Custom period");
    expect(enter("from", "2026-12-25")).toContain(hint);
    expect(Object.values(asked).at(-1)!.enabled).toBe(false);
    expect(show()).toContain("Fitness trend");
    expect(textOf(show())).not.toMatch(/Fitness trend\|[^|]*day/);
    expect(enter("from", "")).toContain(hint);
    expect(enter("from", "2026-12-24")).not.toContain(hint);
  });
});
