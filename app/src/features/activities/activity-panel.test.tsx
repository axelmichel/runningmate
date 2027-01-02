import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

import type { SessionKind } from "@/bindings/SessionKind";
import type { Verdict } from "@/bindings/Verdict";

// Its map needs a browser.
vi.mock("@/features/dashboard/route-map", () => ({ RouteMap: () => "map" }));

const { ActivityPanel } = await import("./activity-panel");

const text = (html: string) => html.replace(/<[^>]*>/g, "|").replace(/\|+/g, "|");

type Extra = {
  /** Of the activity. */
  more?: object;
  /** What else is known, by its key as JSON. */
  loaded?: Record<string, unknown>;
  onOpenDetails?: () => void;
};

function panel(
  source: string | null,
  sourceId: string | null,
  direction?: string,
  { more = {}, loaded = {}, onOpenDetails }: Extra = {},
): string {
  const client = new QueryClient();
  for (const [key, data] of Object.entries(loaded)) client.setQueryData(JSON.parse(key), data);
  if (direction) {
    client.setQueryData(["links", 1], [{ connector: "garmin", remoteId: "99", direction }]);
  }
  client.setQueryData(["activity", 1], {
    id: 1,
    viewMode: "Running",
    date: 1_700_000_000,
    title: "A run",
    source,
    sourceId,
    ...more,
  });
  return renderToStaticMarkup(
    <QueryClientProvider client={client}>
      <ActivityPanel activityId={1} onOpenDetails={onOpenDetails} />
    </QueryClientProvider>,
  );
}

describe("activity details", () => {
  it("name the source of the activity", () => {
    expect(panel("garmin", "99")).toContain('title="99">Source: Garmin Connect<');
    expect(panel("apple_health", "A1")).toContain("Source: Apple Health<");
    // As the iPhone app names it.
    expect(panel("healthkit", "A1")).toContain("Source: Apple Health<");
    expect(panel("file", "a_run")).toContain("Source: File import<");
  });

  it("do not claim an import from Garmin for an activity from elsewhere", () => {
    expect(panel("garmin", "99", "import")).toContain("Garmin Connect · imported<");
    expect(panel("file", "a_run", "export")).toContain("Garmin Connect · uploaded<");
    expect(panel("file", "a_run", "import")).toContain(">Garmin Connect<");
  });

  it("leave the line out without a source", () => {
    expect(panel(null, null)).not.toContain("Source:");
  });
});

describe("the figures", () => {
  const more = { distance: 8.42, duration: 2778, elevationGain: 86, avgHeartRate: 151 };
  const run = { ...more, avgPace: "05:30", avgGap: "05:21" };

  it("are pace and GAP on foot, and speed on a bike", () => {
    expect(text(panel(null, null, undefined, { more: run }))).toContain(
      "|Distance|8.42 km|Duration|46:18|Pace|5:30 /km|GAP|5:21 /km|Elevation|86 m|Heart rate|151|",
    );
    const ride = { ...run, viewMode: "Cycling", avgSpeed: 22.51 };
    const html = text(panel(null, null, undefined, { more: ride }));
    expect(html).toContain("|Speed|22.5 km/h|Elevation|");
    expect(html).not.toContain("|GAP|");
  });

  it("leave out what isn't known", () => {
    expect(text(panel(null, null))).not.toMatch(/GAP|Heart rate|Weather|Training|Top 3|Reached/);
  });

  it("offer to open the activity only beside the list", () => {
    expect(panel(null, null)).not.toContain("Open activity");
    expect(panel(null, null, undefined, { onOpenDetails: () => {} })).toContain("Open activity");
  });

  it("clamp a long comment to three lines, without a padding that shows more", () => {
    const html = panel(null, null, undefined, {
      more: { comment: "One\nTwo\nThree\nFour" },
      onOpenDetails: () => {},
    });
    const [, classes] = /<p [^>]*class="([^"]*)">One\n/.exec(html)!;
    expect(classes.split(" ")).toContain("line-clamp-3");
    expect(classes).not.toMatch(/(^| )p[tby]?-/);
  });

  it("tell the goals, the places on segments, the weather and the route", () => {
    const loaded = {
      '["goalHits",1]': [{ goalId: 3, name: "40 km a week" }],
      '["segmentEfforts",1]': [{ rank: 2 }, { rank: 4 }],
      '["series",1]': [{}, {}],
      '["weather",1]': { minTemp: 6, maxTemp: 8, weatherCode: 61, maxWindSpeed: 18 },
    };
    const html = text(panel(null, null, undefined, { loaded }));
    expect(html).toContain("|40 km a week|Reached with this activity|");
    expect(html).toContain("|Top 3 on 1 segment|");
    expect(html).toContain("|7.0 °C|Wind|up to 18 km/h|");
    expect(html).not.toContain("Precipitation");
    expect(html).toContain("|map|");

    const hidden = { running: ["map", "achievements", "weather"], cycling: [], walking: [] };
    const without = text(
      panel(null, null, undefined, {
        loaded: { ...loaded, '["settings"]': { activity_panel_hidden: hidden } },
      }),
    );
    expect(without).not.toMatch(/map|40 km|Top 3|Wind/);
  });
});

describe("the training", () => {
  const card = (kind: SessionKind, verdict: Verdict, check: object = {}, more: object = {}) => {
    const found = {
      planId: 1,
      planName: "Plan",
      status: {
        session: { id: 1, week: 3, kind, distance: 6.5, pace: { fast: 335, slow: 370 } },
        run: { id: 1, distance: 8.42, pace: 330, heartRate: 151, ...more },
        check: {
          verdict,
          workPace: null,
          aboveZoneTwo: false,
          tooFast: false,
          tooLong: false,
          ...check,
        },
      },
    };
    const loaded = {
      '["training","activity",1]': found,
      '["user"]': { zones: { upper: [110, 129, 150, 170, 190] } },
    };
    const html = panel(null, null, undefined, { loaded });
    const signs = [...html.matchAll(/aria-label="((?:not )?as planned)"/g)].map(([, sign]) => sign);
    return { html: text(html), signs };
  };

  it("stands beside what was planned, with what made the difference", () => {
    const { html, signs } = card("easy", "tooHard", { aboveZoneTwo: true });
    expect(html).toContain("|Easy run, week 4|Harder than planned|planned|run|");
    expect(html).toContain("|Distance|6.5 km|8.42 km|Pace|5:35–6:10 /km|5:30 /km|");
    expect(html).toContain("|Heart rate|up to 129, zone 2|151|");
    expect(html).toContain(
      "|Your average heart rate was above zone 2. Run easy sessions so calmly that you can still hold a conversation.|Open session|",
    );
    expect(signs).toEqual(["as planned", "as planned", "not as planned"]);
  });

  it("names every reason", () => {
    const { html, signs } = card("easy", "tooHard", { tooFast: true, tooLong: true });
    expect(html).toContain("You ran faster than planned. You ran much farther than planned. Run");
    expect(signs).toEqual(["not as planned", "not as planned", "as planned"]);
    expect(card("easy", "tooHard", { tooLong: true }).html).toContain(
      "|You ran much farther than planned.|",
    );
  });

  it("counts the fastest kilometres of fast sessions, and no heart rate", () => {
    const { html, signs } = card("intervals", "tooEasy", { workPace: 400 });
    expect(html).toContain("|Fastest km|5:35–6:10 /km|6:40 /km|");
    expect(html).toContain("Your fastest kilometers were slower than planned.");
    expect(html).not.toContain("zone 2");
    expect(signs).toEqual(["as planned", "not as planned"]);
    // Without splits there are none.
    expect(card("tempo", "partial").html).not.toContain("Fastest km");
  });

  it("tells a run too short, and doesn't rate the pace of a race", () => {
    expect(card("long", "partial")).toMatchObject({
      html: expect.stringContaining("You ran less than 80% of the planned distance."),
      signs: ["not as planned", "as planned", "as planned"],
    });
    const race = card("race", "partial");
    expect(race.html).toContain("The run was shorter than the race.");
    expect(race.signs).toEqual(["not as planned"]);
  });

  it("gives no reasons for a run as planned", () => {
    expect(card("easy", "done", {}, { heartRate: null }).html).toContain("5:30 /km|Open session|");
  });
});
