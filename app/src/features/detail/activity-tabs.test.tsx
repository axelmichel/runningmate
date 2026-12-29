import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

import type { ActivityDetail } from "@/bindings/ActivityDetail";
import type { TrackPoint } from "@/bindings/TrackPoint";
import { ColumnsContext } from "@/hooks/use-frame";

vi.mock("@tauri-apps/api/core", async (original) => ({
  ...(await original<typeof import("@tauri-apps/api/core")>()),
  convertFileSrc: (path: string) => path,
}));
// Maps and charts need a browser.
const drawn = vi.hoisted(() => ({
  passes: undefined as unknown,
  charts: [] as unknown[],
  html: "",
}));
vi.mock("@/features/dashboard/route-map", () => ({
  RouteMap: ({ passes }: { passes: unknown }) => {
    drawn.passes = passes;
    return "map";
  },
}));
vi.mock("recharts", async (original) => {
  const chart = (props: { data: unknown }) => {
    drawn.charts.push(props.data);
    return null;
  };
  return {
    ...(await original<typeof import("recharts")>()),
    ResponsiveContainer: ({ children }: { children: React.ReactNode }) => children,
    LineChart: chart,
    BarChart: chart,
    ComposedChart: chart,
  };
});
vi.mock("@/features/dashboard/use-today", () => ({ useToday: () => new Date(2026, 11, 24) }));

const { AnalysisTab } = await import("./analysis-tab");
const { OverviewTab } = await import("./overview-tab");

const at = (hour: number, minute: number) => new Date(2026, 11, 24, hour, minute).getTime() / 1000;
const run = {
  id: 1,
  title: "Morning run",
  viewMode: "Running",
  activityType: "Running",
  distance: 8.42,
  duration: 2778,
  elevationGain: 86,
  calories: 612,
  avgSpeed: 10.9,
  avgPace: "05:30",
  avgGap: "05:21",
  fastestPace: "04:41",
  slowestPace: "07:05",
  avgHeartRate: 151,
  avgPower: 248,
  avgSteps: 172,
  totalSteps: 7999,
  pause: "00:45",
  comment: "Through the park.",
  equipment: { id: 1, name: "Blue shoes", distance: 312, inUse: true },
  source: "healthkit",
  sourceId: "A1",
  fromIphone: true,
  addedAt: at(9, 20),
} as Partial<ActivityDetail>;

/** Five points, a kilometre and 330 seconds apart. */
const points = [
  { elevation: 12, heartRate: 118, pace: 6, gap: 5.9, cadence: 160, power: 200 },
  { elevation: 30, heartRate: 140, pace: 5.5, gap: 5.4, cadence: 170, power: 240 },
  { elevation: 43, heartRate: 156, pace: 6.73, gap: 4.97, cadence: 172, power: 251 },
  { elevation: 58, heartRate: 168, pace: 5, gap: 5.1, cadence: null, power: 260 },
  { elevation: 20, heartRate: 160, pace: 5.2, gap: 5.2, cadence: 180, power: 230 },
].map((point, i) => ({ ...point, distance: i, elapsed: i * 330 })) as TrackPoint[];

const zones = [
  [92, 111, 0, 0],
  [112, 129, 345, 12],
  [130, 148, 376, 14],
  [149, 166, 1898, 68],
  [167, 185, 158, 6],
].map(([minBpm, maxBpm, seconds, percent], i) => ({
  zone: i + 1,
  minBpm,
  maxBpm,
  seconds,
  percent,
}));

const known: Record<string, unknown> = {
  '["settings"]': {
    ai_enabled: true,
    ai_model: "m",
    activity_panel_hidden: { running: [], cycling: [], walking: [], hiking: [] },
  },
  '["series",1]': points,
  '["zones",1]': zones,
  '["aiSummary",1]': { text: "Faster than before.", model: "a model" },
  '["media",1]': [{ id: 1, mediaType: "image", filePath: "a.jpg", missing: true }],
  '["goalHits",1]': [{ goalId: 3, name: "40 km a week" }],
  '["segmentEfforts",1]': [
    { id: 5, title: "Hill", distance: 1050, avgGrade: 3.9, elapsed: 383, rank: 2, tries: 7 },
    { id: 6, title: "Avenue", distance: 900, avgGrade: -1.1, elapsed: 420, rank: 4, tries: 12 },
  ],
  '["weather",1]': { minTemp: 6, maxTemp: 8, weatherCode: 61, maxWindSpeed: 18, precipitation: 2 },
  '["bestPerformances",1]': [{ distance: 5, pace: 5.25 }],
  '["links",1]': [
    { connector: "garmin", remoteId: "99", direction: "export", linkedAt: at(9, 21) },
  ],
  '["trainingEffect",1]': {
    aerobic: 3.4,
    anaerobic: 0,
    peakEpoc: 54,
    recoveryHours: 30,
    maxHeartRate: 185,
    maxHeartRateSource: "entered",
    restingHeartRate: 52,
    restingHeartRateSource: "appleHealth",
    vo2max: 48.3,
    vo2maxSource: "heartRate",
    fromSplits: true,
  },
  '["effectScore",1]': { score: 7, edited: false, calculated: 7, recoveryHours: 18 },
  '["fitness",1]': [
    { day: "2026-11-30", fitness: 190, fatigue: 180, form: 10 },
    { day: "2026-12-24", fitness: 199.2, fatigue: 211.4, form: -12.2 },
  ],
  '["heartRateTrend",1]': {
    points: [{ date: at(7, 12), avgHeartRate: 151, trend: 149 }],
    references: [111, 148, 185],
  },
};

const text = (html: string) =>
  html
    .replace(/<\/?(span|b)[^>]*>/g, "|")
    .replace(/<[^>]*>/g, "|")
    .replace(/[|\s]*\|[|\s]*/g, "|");

function tab(
  kind: "overview" | "analysis",
  more: Partial<ActivityDetail> = {},
  loaded: Record<string, unknown> = {},
) {
  drawn.passes = undefined;
  drawn.charts = [];
  const client = new QueryClient();
  for (const [key, data] of Object.entries({ ...known, ...loaded })) {
    if (data !== undefined) client.setQueryData(JSON.parse(key), data);
  }
  const activity = { ...run, ...more } as ActivityDetail;
  drawn.html = renderToStaticMarkup(
    <QueryClientProvider client={client}>
      <ColumnsContext value={3}>
        {kind === "overview" ? (
          <OverviewTab activity={activity} onOpen={() => {}} />
        ) : (
          <AnalysisTab activity={activity} />
        )}
      </ColumnsContext>
    </QueryClientProvider>,
  );
  return text(drawn.html);
}

describe("the overview", () => {
  it("has every figure of an activity", () => {
    const html = tab("overview");
    for (const figures of [
      "|Distance|8.42|km|Duration|46:18|",
      "|Pace|5:30|/km|Heart rate|151|bpm|Elevation|86|m|",
      "|40 km a week|Reached with this activity|",
      "|Shoes|Blue shoes|",
      "|map|",
      "|1|Hill|1.05 km · +3.9 %|6:23|2 of 7|",
      "|2|Avenue|900 m · -1.1 %|7:00|4 of 12|",
      "|Photos and note|Add|",
      "|Through the park.|",
      "|Summary|Rewrite|Faster than before.|Written by a model on this computer.",
      "|Heart rate|max. 168 bpm|0:00|22:00|",
      "|Further values|GAP|5:21 /km|Calories|612 kcal|Power|248 W|Steps|7,999|Cadence|172 spm|" +
        "Pauses|0:45|Average speed|10.9 km/h|Fastest pace|4:41 /km|Slowest pace|7:05 /km|",
      "|7.0 °C|Wind|up to 18 km/h|Precipitation|2.0 mm|",
      "|Best segments|5 km|5:15 /km|",
      "|Synced with|iPhone|Apple Health · Received today, 9:20 AM|Source|" +
        "Garmin Connect|Uploaded today, 9:21 AM|",
    ]) {
      expect(html).toContain(figures);
    }
    expect(drawn.passes).toHaveLength(2);
  });

  it("tells the speed of a ride, and its pace further below", () => {
    const html = tab("overview", { viewMode: "Cycling", avgSpeed: 24.3, avgPace: "02:28" });
    expect(html).toContain("|Speed|24.3|km/h|Heart rate|");
    expect(html).toContain("|Average pace|2:28 /km|");
    expect(html).toContain("|Bike|Blue shoes|");
    expect(html).not.toMatch(/GAP|Steps|Cadence|Average speed/);
  });

  it("leaves out what isn't known", () => {
    const nothing = Object.fromEntries(Object.keys(known).map((key) => [key, null]));
    const none = {
      ...nothing,
      '["segmentEfforts",1]': [],
      '["goalHits",1]': [],
      '["media",1]': [],
      '["links",1]': [],
    };
    const html = tab(
      "overview",
      {
        ...Object.fromEntries(Object.keys(run).map((key) => [key, null])),
        id: 1,
        viewMode: "All",
      },
      none,
    );
    expect(html).toContain("|Distance|–|km|Duration|–|Pace|–|/km|Heart rate|–|Elevation|–|m|");
    expect(html).not.toMatch(/Further|Segments|Synced|Weather|max\.|Shoes|Summary|map/);
    expect(html).toContain("No photos or videos yet.");
  });

  it("takes a heart rate of 0 for none", () => {
    expect(tab("overview", { avgHeartRate: 0 })).toContain("|Heart rate|–|Elevation|");
  });

  it("has a place for shoes not chosen yet", () => {
    expect(tab("overview", { equipment: null })).toContain("|Shoes|None|");
  });

  it("goes by the boxes left out in the settings", () => {
    const running = ["map", "links", "achievements", "weather", "best"];
    const html = tab("overview", {}, { '["settings"]': { activity_panel_hidden: { running } } });
    expect(html).not.toMatch(/map|Garmin|40 km a week|Hill|Wind|Best segments/);
    expect(html).toContain("|iPhone|");
  });
});

describe("the analysis", () => {
  it("has every value of the old charts at the line, which starts in the middle", () => {
    const html = tab("analysis");
    for (const figures of [
      "|Curves|km 2.0|after 11:00|",
      "|Elevation|12–58 m|43|m|",
      "|Heart rate|118–168 bpm|156|bpm|",
      "|Pace and GAP|faster at the top|Pace|6:44|/km|GAP|4:58|/km|",
      "|Cadence|160–180 spm|172|spm|",
      "|Power|200–260 W|251|W|",
      "|0 km|1|2|3|4|",
    ]) {
      expect(html).toContain(figures);
    }
  });

  it("has the speed of a ride, and no cadence", () => {
    const html = tab("analysis", { viewMode: "Cycling" });
    expect(html).toContain("|Speed|9–12 km/h|6:44 /km|8.9|km/h|");
    expect(html).not.toMatch(/GAP|Cadence/);
    expect(tab("analysis", { viewMode: "Walking" })).not.toContain("Cadence");
  });

  it("leaves out curves without values, and goes by the time without a distance", () => {
    const bare = points.map((point) => ({
      ...point,
      distance: 0,
      pace: null,
      gap: null,
      power: null,
      heartRate: null,
    }));
    const html = tab("analysis", {}, { '["series",1]': bare });
    expect(html).toContain("|Curves|after 11:00|");
    expect(html).toContain("|0 min|5|10|15|20|");
    expect(html).not.toMatch(/Pace|GAP|Power|\|Heart rate\|/);
    const paceOnly = points.map((point) => ({ ...point, gap: null }));
    expect(tab("analysis", {}, { '["series",1]': paceOnly })).toContain(
      "|Pace|faster at the top|Pace|6:44|/km|",
    );
  });

  it.each([[null], [[]], [points.slice(0, 1)]])("says so without a track", (series) => {
    expect(tab("analysis", {}, { '["series",1]': series })).toContain(
      "|Curves|No archived TCX file for this activity.|",
    );
  });

  it("has the time in each zone, the training effect and what it is based on", () => {
    const html = tab("analysis");
    for (const figures of [
      "|Heart rate zones|average 151 bpm|Zone 5|167–185|2:38|6 %|Zone 4|149–166|31:38|68 %|",
      "|Zone 1|92–111|0:00|0 %|",
      "|Aerobic|3.4|Improving|Anaerobic|0.0|No effect|",
      "|Recovery time|1 day|Peak EPOC|54 ml/kg|",
      "|Maximum heart rate 185 bpm, as you entered it.|Resting heart rate 52 bpm from Apple Health.|",
      "|Rated for your VO2max of 48.3, estimated from heart rate.|Calculated from the split averages",
      "|Effect score|7|/ 12|Tempo – effective for increasing endurance performance.|",
      "|To fully recover you should rest for 18 hours.|",
    ]) {
      expect(html).toContain(figures);
    }
  });

  it("marks a corrected effect score, beside the training effect", () => {
    expect(tab("analysis")).not.toContain("Edited");
    const corrected = { score: 9, edited: true, calculated: 7, recoveryHours: 74 };
    const html = tab("analysis", {}, { '["effectScore",1]': corrected });
    expect(html).toContain("|Effect score|Edited|9|/ 12|Threshold – very strong");
    expect(html).toContain("|Aerobic|3.4|Improving|");
  });

  it("measures the zones by the one with the most time", () => {
    tab("analysis");
    const widths = [...drawn.html.matchAll(/width:([\d.]+)%;(min-width:0.75rem;)?background/g)];
    expect(widths.map(([, width]) => Math.round(Number(width)))).toEqual([8, 100, 20, 18, 0]);
    // A short time can still be seen, none at all can't.
    expect(widths.map(([, , least]) => !!least)).toEqual([true, true, true, true, false]);
  });

  it("has the fitness of the last weeks, what the form means, and the heart rates", () => {
    const html = tab("analysis");
    expect(html).toContain("|Fitness trend|90 days|Fitness|199|Fatigue|211|Form|-12|");
    expect(html).toContain("|Grey zone|Maintaining: not much building, not much recovering.|");
    expect(html).toContain("|Heart-rate trend|90 days, same activity type|");
    expect(drawn.charts).toEqual([
      known['["fitness",1]'],
      known['["fitness",1]'],
      (known['["heartRateTrend",1]'] as { points: unknown }).points,
    ]);
  });

  it("has no form of -0", () => {
    const even = [{ day: "2026-12-24", fitness: 200, fatigue: 200.3, form: -0.3 }];
    expect(tab("analysis", {}, { '["fitness",1]': even })).toContain("|Form|0|");
  });

  it("says what is missing", () => {
    const html = tab(
      "analysis",
      { avgHeartRate: null },
      {
        '["zones",1]': null,
        '["trainingEffect",1]': null,
        '["fitness",1]': [],
        '["heartRateTrend",1]': { points: [], references: null },
      },
    );
    for (const missing of [
      "|Heart rate zones|Set your heart-rate zones in the user settings to see this.|",
      "|Training effect|No heart rate recorded, so there is no training effect.|",
      "|Fitness trend|90 days|No activity with heart rate up to this one.|",
      "|No heart-rate data in this period.|",
    ]) {
      expect(html).toContain(missing);
    }
  });
});
