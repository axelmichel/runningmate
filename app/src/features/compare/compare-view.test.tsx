import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import type { TrackPoint } from "@/bindings/TrackPoint";
import { setLanguage } from "@/i18n";
import { close, element, elements, show } from "@/test/app-window";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
const details = vi.hoisted(() => ({ dates: [] as number[] }));
vi.mock("@tanstack/react-query", () => ({
  useQueryClient: () => ({}),
  useQuery: () => ({ data: [] }),
  useQueries: ({ queries }: { queries: { queryKey: [string, number] }[] }) =>
    queries.map(({ queryKey: [key, id] }) => ({
      data: key === "activity" ? { date: details.dates[id - 1], viewMode: "Running" } : undefined,
      isError: false,
    })),
}));
vi.mock("@/features/dashboard/use-today", () => ({ useToday: () => new Date(2026, 11, 29) }));
vi.mock("@/features/detail/activity-page", () => ({ ActivityPage: () => null }));
vi.mock("./activity-picker", () => ({ ActivityPicker: () => null }));
vi.mock("recharts", () => {
  const nothing = () => null;
  return Object.fromEntries(
    ["CartesianGrid", "Line", "LineChart", "ReferenceLine", "XAxis", "YAxis"].map((name) => [
      name,
      nothing,
    ]),
  );
});
vi.mock("@/components/ui/chart", () => ({
  ChartContainer: () => null,
  ChartTooltip: () => null,
  ChartTooltipContent: () => null,
}));

const { Switch } = await import("@/components/choice");
const { HeadButton } = await import("@/components/page-head");
const { HeadSlotContext } = await import("@/components/head-slot");
const { ColumnsContext } = await import("@/hooks/use-frame");
const { ActivityPicker } = await import("./activity-picker");
const { OverlayCharts, RaceChart, SplitsChart } = await import("./compare-charts");
const { KeyFigures } = await import("./compare-figures");
const { ComparePage } = await import("./compare-page");
const { useCompareData } = await import("./use-compare-data");

/** 2 km at `pace` min/km with every value recorded. */
const points = (pace: number): TrackPoint[] =>
  [0, 1, 2].map((km) => ({
    distance: km,
    elapsed: km * pace * 60,
    pace,
    gap: pace,
    heartRate: 140,
    elevation: 100,
    cadence: 170,
  })) as TrackPoint[];

const entry = (id: number, pace: number, view = "Running") =>
  ({
    id,
    key: `a${id}`,
    color: "red",
    label: `Day ${id}`,
    view,
    missing: false,
    stretch: null,
    series: points(pace),
    splits: [{ pace, speed: 3 }],
    detail: { distance: 2, duration: pace * 120 },
  }) as never;

/** The titles of the cards, in their order. */
const titles = (html: string) => [...html.matchAll(/<h2[^>]*>([^<]*)/g)].map(([, title]) => title);

beforeEach(() => close());
afterEach(() => setLanguage("en"));

describe("the cards of the charts", () => {
  const charts = (entries: never[], stretched = false) =>
    show(
      <OverlayCharts
        entries={entries}
        stretched={stretched}
        onOpen={() => {}}
        race={<RaceChart entries={entries} stretched={stretched} onOpen={() => {}} />}
      >
        <SplitsChart entries={entries} stretched={stretched} onOpen={() => {}} />
      </OverlayCharts>,
    );

  it("stand in the order of the design, the rest after them", () => {
    const html = charts([entry(1, 5), entry(2, 6)]);
    expect(titles(html)).toEqual([
      "Pace",
      "Heart rate",
      "Elevation",
      "Virtual race",
      "GAP",
      "Steps per minute",
      "Splits per km",
    ]);
    expect(html).toContain("faster at the top");
    expect(html).not.toContain("On the segment");
  });

  it("show the speed once a ride is among them", () => {
    const html = charts([entry(1, 5), entry(2, 3, "Cycling")]);
    expect(titles(html)[0]).toBe("Speed");
    expect(html).toContain("km/h");
  });

  it("switch between distance and time", () => {
    charts([entry(1, 5)]);
    const axis = () => element((e) => e.type === Switch).props;
    expect(axis().value).toBe("distance");
    (axis().onChange as (value: string) => void)("elapsed");
    show();
    expect(axis().value).toBe("elapsed");
  });

  it("say that they show the segment", () => {
    expect(charts([entry(1, 5)], true)).toContain("On the segment, from its start.");
  });

  it("leave the splits where there is nothing to draw, and no switch", () => {
    const bare = { ...(entry(1, 5) as object), series: null } as never;
    expect(titles(charts([bare]))).toEqual(["Splits per km"]);
    expect(elements((e) => e.type === Switch)).toEqual([]);
  });

  it.each([
    [[5], null],
    [[5, 5], "Behind at the end: 0 s"],
    [[5, 5.3], "Behind at the end: 36 s"],
    [[5, 5.3, 6], "Behind at the end: 36 s and 2:00"],
    [[5.3, 5, 5.5, 5.6], "Behind at the end: 36 s, 1:00, and 1:12"],
  ])("say how far the others are behind with paces of %o", (paces, text) => {
    const html = show(
      <RaceChart
        entries={paces.map((pace, i) => entry(i + 1, pace))}
        stretched={false}
        onOpen={() => {}}
      />,
    );
    if (text) expect(html).toContain(text);
    else expect(html).toBe("");
  });

  it("list those times as the language does", () => {
    setLanguage("de");
    const entries = [5, 5.3, 6].map((pace, i) => entry(i + 1, pace));
    const html = show(<RaceChart entries={entries} stretched={false} onOpen={() => {}} />);
    expect(html).toContain("Rückstand am Ende: 36 s und 2:00");
  });
});

describe("the key figures", () => {
  it.each([
    [3, true],
    [2, false],
  ] as const)("stand four beside each other with %i columns: %s", (columns, isFour) => {
    const html = show(
      <ColumnsContext value={columns}>
        <KeyFigures entries={[entry(1, 5), entry(2, 6)]} stretched={false} />
      </ColumnsContext>,
    );
    expect(html.includes("repeat(4,")).toBe(isFour);
    // Whose bar it is, without the colour.
    expect(html).toContain(`sr-only">${"Day 2"}<`);
  });
});

describe("the head of the comparison", () => {
  const page = (count: number) => {
    const items = Array.from({ length: count }, (_, i) => ({ id: i + 1, slot: i }));
    details.dates = items.map((_, i) => Date.UTC(2026, 11, i + 1, 12) / 1000);
    return show(<ComparePage selection={{ items, segment: null }} onSelectionChange={() => {}} />);
  };
  const add = () => element((e) => e.type === HeadButton).props;

  it.each([
    [0, false],
    [9, false],
    [10, true],
  ])("with %i activities has the button for more off: %s", (count, isOff) => {
    const html = page(count);
    expect(add().disabled).toBe(isOff);
    expect(html.includes(`${count} of 10`)).toBe(count > 0);
  });

  it("has its button for more in the head of the page", () => {
    const selection = { items: [], segment: null };
    const html = show(
      <HeadSlotContext value={null}>
        <ComparePage selection={selection} onSelectionChange={() => {}} />
      </HeadSlotContext>,
    );
    expect(html).not.toContain("<button");
  });

  it("opens the list to add from", () => {
    page(0);
    (add().onClick as () => void)();
    show();
    expect(element((e) => e.type === ActivityPicker).props.open).toBe(true);
  });
});

describe("the names of the compared activities", () => {
  const labels = (...dates: Date[]) => {
    details.dates = dates.map((date) => date.getTime() / 1000);
    let names: string[] = [];
    const Probe = () => {
      const items = dates.map((_, i) => ({ id: i + 1, slot: i }));
      names = useCompareData({ items, segment: null }).map(({ label }) => label);
      return null;
    };
    show(<Probe />);
    return names;
  };

  it("are the weekday and day, with the year when it is another one", () => {
    expect(labels(new Date(2026, 11, 24, 8), new Date(2025, 11, 15, 8))).toEqual([
      "Thu, Dec 24",
      "Mon, Dec 15, 2025",
    ]);
  });

  it("have the time when two share a day", () => {
    const [first, second] = labels(new Date(2026, 11, 24, 8), new Date(2026, 11, 24, 18));
    expect(first).toContain("8:00");
    expect(second).toContain("6:00");
  });
});
