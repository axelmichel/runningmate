import { beforeEach, describe, expect, it, vi } from "vitest";

import type { DailyKind } from "@/bindings/DailyKind";
import type { DailyValuesInfo } from "@/bindings/DailyValuesInfo";
import type { MonthView } from "@/bindings/MonthView";
import type { TrendView } from "@/bindings/TrendView";
import type { WeekView } from "@/bindings/WeekView";
import { setLanguage } from "@/i18n";
import { close, element, elements, openWindow, show } from "@/test/app-window";

// What the calculation gives for made-up values, checked by its tests on the Mac and the iPhone.
import autumn from "../../../src-tauri/tests/fixtures/daily_values/autumn.expected.json";
import spring from "../../../src-tauri/tests/fixtures/daily_values/spring.expected.json";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
/** Answers at once; `undefined` is a load that hasn't ended. */
const backend = vi.hoisted(() => ({
  answer: (() => undefined) as (command: string, args: never) => unknown,
  error: null as string | null,
}));
vi.mock("@tauri-apps/api/core", () => ({
  invoke: (command: string, args: never) => backend.answer(command, args),
}));
vi.mock("@tanstack/react-query", () => ({
  keepPreviousData: null,
  useQueryClient: () => ({}),
  useMutation: () => ({ mutate: () => {} }),
  useQuery: ({ queryFn }: { queryFn: () => unknown }) => {
    const data = queryFn();
    return { data, error: data === undefined ? backend.error : null };
  },
}));
const today = vi.hoisted(() => ({ now: new Date() }));
vi.mock("@/features/dashboard/use-today", () => ({ useToday: () => today.now }));
// The real one is beside the page, which these tests can't show.
vi.mock("@/components/ui/sheet", () => ({
  Sheet: ({ open, children }: { open: boolean; children: React.ReactNode }) =>
    open ? children : null,
  SheetContent: "aside",
  SheetTitle: "h2",
  SheetDescription: "p",
}));

const { BackSlotContext } = await import("@/components/back-slot");
const { Switch } = await import("@/components/choice");
const { PageColumns } = await import("@/components/page");
const { Button } = await import("@/components/ui/button");
const { Input } = await import("@/components/ui/input");
const { Sheet } = await import("@/components/ui/sheet");
const { DateChoice, TurnButton } = await import("@/features/calendar/period-head");
const { timeOfDay } = await import("@/features/calendar/period-texts");
const { DailyValuesPage } = await import("./daily-values-page");
const { Explanation } = await import("./explanation");
const { DayFill, Legend } = await import("./parts");
const { TrendCard } = await import("./trend");

type Views = Record<string, unknown>;
let views: Views = {};
let info: DailyValuesInfo | undefined;
let goals: object[] = [];
let calls: [string, Record<string, unknown> | undefined][] = [];

const at = (day: string, hour = 0) => new Date(`${day}T00:00`).setHours(hour) / 1000;

/** The iPhone sent the days of an example up to `last`, and today is `now`. */
function example(all: object, last: string, now = last) {
  views = { ...all };
  info = { days: 70, asOf: at(last, 14), last, hasValues: true };
  today.now = new Date(at(now, 18) * 1000);
}

beforeEach(() => {
  close();
  openWindow(1440);
  setLanguage("en");
  example(autumn, "2030-11-02");
  goals = [];
  calls = [];
  backend.error = null;
  backend.answer = (command, args: Record<string, string>) => {
    calls.push([command, args]);
    const found = (start: string, is: (view: never) => boolean) =>
      Object.entries(views).find(
        ([name, view]) => name.startsWith(start) && is(view as never),
      )?.[1];
    switch (command) {
      case "daily_values_info":
        return info;
      case "daily_values_day":
        return views[`day ${args.day}`];
      case "daily_values_week":
        return found("week", (view: WeekView) => view.days[0].day === args.day);
      case "daily_values_month": {
        const name = `month ${args.kind} ${args.day.slice(0, 7)}`;
        return found(name, () => true);
      }
      case "daily_values_trend":
        return views[`trend ${args.kind} ${args.span}`];
      case "goal_progress":
        return goals;
    }
  };
});

const onConnect = vi.fn();
const onGoals = vi.fn();
const open = (isPaired: boolean | null = true) =>
  show(
    <DailyValuesPage isPaired={isPaired ?? undefined} onConnect={onConnect} onGoals={onGoals} />,
  );
const texts = (children: unknown): string[] =>
  [children].flat(9).filter((child) => typeof child === "string");
/** The one with this text, or this name for screen readers. */
const button = (label: string) => {
  const has = ({ props }: { props: Record<string, unknown> }) =>
    props["aria-label"] === label || texts(props.children).includes(label);
  // A `Button` makes another element with the same text.
  const [own] = elements((e) => e.type === Button && has(e));
  return own ?? element((e) => e.type === "button" && has(e));
};
const click = (label: string) => {
  (button(label).props.onClick as () => void)();
  return show();
};
/** What can be read, with a line between the parts that stand apart. */
const read = (html = show()) =>
  html
    .replace(/<[^>]*>/g, "|")
    .replace(/\|+/g, "|")
    .replace(/\| | \|/g, " ")
    .replaceAll("&#x27;", "'");
/** The row of a measured value. */
const row = (name: string) => {
  const rows = show().match(/<button[^>]*aria-pressed[^>]*>.*?<\/button>/g)!;
  const found = rows.map((html) => read(html)).filter((text) => text.startsWith(`|${name}`));
  // The last one: the choice of the trend has the same name.
  return found.sort((a, b) => b.length - a.length)[0];
};
/** What screen readers get of what isn't text. */
const names = () =>
  elements((e) => !!e.props["aria-label"]).map(({ props }) => props["aria-label"]);
const legend = () =>
  elements((e) => e.type === Legend).map(({ props }) =>
    (props.entries as { label: string }[]).map(({ label }) => label),
  );
const asked = (command: string) => calls.filter(([name]) => name === command).at(-1)![1];

/** Where the day has come to. */
const NOW_LINE = "border-l-[1.5px] border-dashed";

describe("without values", () => {
  const nothing = { days: 0, asOf: null, last: null, hasValues: false };

  it("offers to pair an iPhone while there is none", () => {
    info = nothing;
    expect(open(false)).toContain("No daily values yet");
    expect(read()).toContain("Pair it in the same Wi-Fi.");
    click("Pair iPhone");
    expect(onConnect).toHaveBeenCalledOnce();
  });

  it("tells where to switch them on once an iPhone is paired", () => {
    info = nothing;
    expect(open()).toContain("No daily values yet");
    expect(read()).toContain("You can switch them on");
    expect(elements((e) => e.type === Button)).toEqual([]);
  });

  it.each([true, false])("says so if none came with the days, with an iPhone: %s", (isPaired) => {
    info = { days: 9, asOf: 1, last: "2030-11-02", hasValues: false };
    expect(open(isPaired)).toContain("No daily values yet");
    expect(read()).toContain("none has a value");
    expect(elements((e) => e.type === Button)).toEqual([]);
  });

  it("claims nothing before it is known", () => {
    info = nothing;
    expect(open(null)).not.toContain("daily values yet");
    close();
    info = undefined;
    expect(open(false)).not.toContain("daily values yet");
  });

  it("says why they can't be read", () => {
    info = undefined;
    backend.error = "The database is locked";
    expect(open()).toContain("The database is locked");
  });
});

describe("a day", () => {
  it("shows the steps, and each value in its usual range", () => {
    open(false);
    expect(read()).toContain("|Steps|13,183|usual until now|4,750|");
    expect(row("Sleep")).toBe("|Sleep as usual|7 h 06 min|");
    expect(row("Resting heart rate")).toBe("|Resting heart rate as usual|54 bpm|");
    expect(show()).toContain("left:49.55687986666164%");
    expect(show()).toContain(NOW_LINE);
    expect(legend()[0]).toEqual(["Sleep", "Everyday", "Running", "Walking", "usual"]);
    expect(show()).toContain("13,183 steps, Everyday 4,135, Training 9,048");
  });

  it("tells values of an earlier day apart", () => {
    open();
    click("Friday, November 1");
    expect(row("HRV")).toBe("|HRV last Thu, Oct 31|53 ms|");
    expect(row("Sleep")).toContain("as usual|");
    expect(read()).toContain("|usual for a day|8,750|");
  });

  it("goes without a range or position while there are too few values", () => {
    example(spring, "2030-04-03");
    open();
    expect(row("Sleep")).toBe("|Sleep|6 h 16 min|");
    expect(read()).not.toMatch(/usual/);
  });

  it("doesn't tell training steps apart as long as they aren't known", () => {
    example(autumn, "2030-08-25");
    open();
    expect(read()).toContain("|Steps|8,614|");
    expect(legend()[0]).toEqual([]);
    expect(names()).toContain("8,614 steps");
  });

  it("without steps has a dash", () => {
    example(autumn, "2030-10-10");
    open();
    expect(read()).toContain("|Steps|–|");
  });

  it("without any measured value has no list of them", () => {
    const view = (autumn as Views)["day 2030-11-02"] as object;
    open();
    expect(read()).toContain("|Measurements|");
    views["day 2030-11-02"] = { ...view, measures: [] };
    expect(read()).not.toContain("|Measurements|");
  });
});

describe("each view", () => {
  it.each(["Day", "Week", "Month"])("says why it can't be loaded: %s", (view) => {
    open();
    views = {};
    backend.error = "The database is locked";
    // The view itself and the trend.
    expect(click(view).match(/The database is locked/g)).toHaveLength(2);
  });
});

describe("days the iPhone hasn't sent yet", () => {
  beforeEach(() => example(autumn, "2030-11-02", "2030-11-05"));

  it("are left out: the page opens on the last one sent", () => {
    open(false);
    expect(asked("daily_values_day")).toEqual({ day: "2030-11-02" });
    // It isn't today, so nothing is called so.
    expect(read()).toContain(`|usual until ${timeOfDay(1919856000)}|`);
    expect(read()).toContain("|7 days to Nov 2|");
    expect(show()).not.toMatch(/until now|to today|aria-current="date"/);
    expect(show()).not.toContain(NOW_LINE);
    expect(button("Sunday, November 3").props.disabled).toBe(true);
    expect(button("Next week").props.disabled).toBe(true);
    expect(button("Previous week").props.disabled).toBeFalsy();
  });

  it("can't be chosen in the week or month either", () => {
    open();
    for (const view of ["Week", "Month"]) {
      click(view);
      expect(button(`Next ${view.toLowerCase()}`).props.disabled).toBe(true);
      const { today, todayLabel } = element((e) => e.type === DateChoice).props;
      expect([today, todayLabel]).toEqual(["2030-11-02", "Last synced day"]);
    }
    expect(button("Sunday, November 3").props.disabled).toBe(true);
    // A box is for a day without a value, not for one nothing is known of.
    const empty = elements((e) => e.type === DayFill && e.props.isEmpty === false);
    expect(empty).toHaveLength(2);
  });

  it("are reached again from an earlier period", () => {
    open();
    click("Week");
    click("Previous week");
    expect(asked("daily_values_week")).toEqual({ day: "2030-10-21" });
    click("Last synced day");
    expect(asked("daily_values_week")).toEqual({ day: "2030-10-28" });
  });
});

describe("the day of a week or month", () => {
  it("is chosen by a date", () => {
    open();
    click("Week");
    const { onChange } = element((e) => e.type === Input).props;
    (onChange as (event: object) => void)({ target: { value: "2030-10-12" } });
    show();
    expect(asked("daily_values_week")).toEqual({ day: "2030-10-07" });
  });
});

describe("a week", () => {
  const week = (all: object, last: string) => {
    example(all, last);
    open();
    click("Week");
  };

  it("shows the steps of its days and the change to the week before", () => {
    week(autumn, "2030-11-02");
    expect(read()).toContain("|15.3k|");
    expect(show()).toContain("Tuesday, October 29, 15,256 steps, Everyday 6,616, Training 8,640");
    expect(legend()[0]).toEqual(["Everyday", "Training", "usual 8,700"]);
    // The day that isn't over counts in the total only.
    expect(read()).toContain("|8,982 steps on average|58,093 in total|");
    expect(row("Sleep")).toBe("|Sleep|7 h 07 min|−34 min|");
    expect(row("Resting heart rate")).toBe("|Resting heart rate|53 bpm|+3|");
  });

  it("marks today and the usual steps, if there are any", () => {
    const marks = () => [
      show().includes("border-2 border-primary"),
      show().includes("border-dashed"),
    ];
    week(autumn, "2030-11-02");
    expect(marks()).toEqual([true, true]);
    close();
    example(spring, "2030-04-03", "2030-04-04");
    open();
    click("Week");
    expect(button("Next week").props.disabled).toBe(true);
    expect(marks()).toEqual([true, false]);
    today.now = new Date(2030, 3, 9);
    show();
    expect(marks()).toEqual([false, false]);
  });

  it("has no average before a day is over", () => {
    week(spring, "2030-04-03");
    const view = (spring as Views)["week 2030-04-03"] as WeekView;
    views["week 2030-04-03"] = { ...view, averageSteps: null };
    expect(read()).toContain("|18,762 in total|");
    expect(read()).not.toContain("steps on average");
  });

  it("without one before has no change, and no value never measured", () => {
    week(spring, "2030-03-31");
    expect(row("Sleep")).toBe("|Sleep|7 h 14 min|");
    close();
    week(spring, "2030-04-03");
    expect(row("Weight")).toBe("|Weight|70.0 kg|same|");
    // Only the choice of the trend is left.
    expect(row("VO2max")).toBe("|VO2max|");
  });

  it("marks the days whose training isn't known", () => {
    week(autumn, "2030-08-25");
    expect(legend()[0]).toEqual(["Everyday", "Training", "Steps"]);
    expect(names()).toContain("Sunday, August 25, 8,614 steps");
    expect(names()).toContain("Monday, August 19");
    // Its bar isn't in the colour of everyday steps.
    expect(show().match(/ bg-\(--usual-steps\)/g)).toHaveLength(1);
  });
});

describe("a month", () => {
  const month = (all: object, last: string, kind?: string) => {
    example(all, last);
    open();
    click("Month");
    if (kind) click(kind);
  };

  it("shows how high each day is, and the average", () => {
    month(autumn, "2030-10-31");
    expect(asked("daily_values_month")).toEqual({ kind: "steps", day: "2030-10-01" });
    expect(read()).toContain("|Average in October|9,282|");
    expect(read()).toContain("|Highest|30,608|Sun, Oct 6|Lowest|5,517|Mon, Oct 21|");
    expect(read()).toContain("|Change|+1,094|to the month before|");
    const view = (autumn as Views)["month steps 2030-10-05"] as MonthView;
    const fills = elements((e) => e.type === DayFill && typeof e.props.fill === "number");
    expect(fills.slice(0, 31).map(({ props }) => props.fill)).toEqual(
      expect.arrayContaining(view.days.map(({ fill }) => fill)),
    );
  });

  it("shows the value of a day clicked, until the next click", () => {
    month(autumn, "2030-10-31");
    const day = "Sunday, October 6, Steps 30,608";
    click(day);
    expect(read()).toContain("|Sun, Oct 6|30,608|Highest|");
    expect(button(day).props["aria-pressed"]).toBe(true);
    const faded = () => elements((e) => e.type === DayFill && e.props.isFaded);
    expect(faded().length).toBeGreaterThan(28);
    click(day);
    expect(faded()).toEqual([]);
    expect(read()).toContain("|Average in October|");
  });

  it("isn't compared with one that isn't known whole", () => {
    month(spring, "2030-04-03", "Weight");
    expect(read()).toContain("|Average in April|70.0 kg|");
    expect(read()).toContain("|Change|–|to the month before|");
  });

  it("without a value has no highest or lowest", () => {
    month(spring, "2030-02-20", "VO2max");
    expect(asked("daily_values_month")).toEqual({ kind: "vo2max", day: "2030-02-01" });
    expect(read()).not.toMatch(/\|Average in|\|Highest\|–/);
  });

  it("has its explanation below the trend if there are only two columns", () => {
    month(autumn, "2030-10-31");
    expect(element((e) => e.type === PageColumns).props.thirdUnder).toBe("second");
  });

  it("explains its value on the page", () => {
    month(autumn, "2030-10-31", "Sleep");
    expect(asked("daily_values_trend")).toMatchObject({ kind: "sleep" });
    expect(read()).toContain("|How to read the calendar|");
    expect(show()).not.toContain("<aside");
    const scrollIntoView = vi.fn();
    const getElementById = vi.fn(() => ({ scrollIntoView }));
    vi.stubGlobal("document", { getElementById });
    click("Values explained");
    expect(show()).toContain(`id="${(getElementById.mock.calls as unknown[][])[0][0]}"`);
    expect(scrollIntoView).toHaveBeenCalledOnce();
    expect(show()).not.toContain("<aside");
  });
});

describe("the trend", () => {
  it("shows the value clicked, over the time chosen", () => {
    open();
    expect(asked("daily_values_trend")).toEqual({ kind: "restingHeartRate", span: "quarter" });
    const sleep = element(
      (e) =>
        e.type === "button" &&
        "aria-pressed" in e.props &&
        !!e.props.className &&
        JSON.stringify(e.props.children).includes("426.1"),
    );
    (sleep.props.onClick as () => void)();
    show();
    click("1 month");
    expect(asked("daily_values_trend")).toEqual({ kind: "sleep", span: "month" });
    expect(names()).toContain("Sleep from 6 h 15 to 8 h 16 min");
    click("Steps");
    expect(asked("daily_values_trend")).toEqual({ kind: "steps", span: "month" });
  });

  it("tells the average up to the day under the line", () => {
    const { line } = (autumn as unknown as Record<string, TrendView>)[
      "trend restingHeartRate quarter"
    ];
    open();
    const range = () => element((e) => e.type === "input" && e.props.type === "range").props;
    expect(range()["aria-valuetext"]).toBe(`7 days to today, ${Math.round(line[89]!)} bpm`);
    const move = (to: number) => {
      (range().onChange as (event: object) => void)({ target: { value: String(to) } });
      show();
    };
    move(80);
    expect(range()["aria-valuetext"]).toBe(`7 days to Oct 24, ${Math.round(line[80]!)} bpm`);
    expect(read()).toContain("|7 days to Oct 24|");
    // Before the first value.
    move(3);
    expect(range()["aria-valuetext"]).toBe("7 days to Aug 8");
    expect(read()).toContain("|7 days to Aug 8|–|");
    // Another trend begins at its end.
    click("Steps");
    click("1 month");
    expect(range()["aria-valuetext"]).toMatch(/^7 days to today, /);
  });

  const card = (trend: Partial<TrendView>, kind: DailyKind = "hrv") => {
    const known = (autumn as unknown as Record<string, TrendView>)["trend hrv halfYear"];
    close();
    return show(<TrendCard kind={kind} trend={{ ...known, ...trend }} today="2030-11-02" />);
  };

  it("breaks the curve where nothing was measured", () => {
    const line = [1, 2, null, 3, 4];
    card({ first: "2030-10-29", line, values: line, weeks: [{ from: 0, to: 5, kilometers: 0 }] });
    const { d } = element((e) => e.type === "path").props;
    expect((d as string).match(/M/g)).toHaveLength(2);
    expect((d as string).match(/L/g)).toHaveLength(2);
    // Nor are there bars of nothing.
    expect(read()).not.toContain("km per week");
  });

  it("goes without a range or change that isn't known", () => {
    expect(read(card({}))).toContain("|Change|−2|");
    expect(legend()[0]).toEqual(["7-day average", "single days", "usual range"]);
    expect(read(card({ usual: null, change: null }))).not.toContain("|Change|");
    expect(legend()[0]).toEqual(["7-day average", "single days"]);
  });

  it("says so if there is nothing in the time", () => {
    views["trend restingHeartRate quarter"] = { average: null };
    expect(open()).toContain("No values in this time");
  });
});

describe("what the values mean", () => {
  it.each(["Day", "Week"])("opens beside the %s, for the value of the trend", (view) => {
    open();
    click(view);
    expect(show()).not.toContain("<aside");
    click("Values explained");
    const bar = () => /<aside.*<\/aside>/.exec(show())![0];
    expect(read(bar())).toContain("|Resting heart rate|Heartbeats per minute");
    const { onChange } = elements(
      (e) => !!e.props.onChange && e.props.value === "restingHeartRate",
    ).at(-1)!.props;
    (onChange as (kind: string) => void)("weight");
    expect(read(bar())).not.toContain("Heartbeats per minute");
    // The trend stays as it is.
    expect(asked("daily_values_trend")).toMatchObject({ kind: "restingHeartRate" });
    (element((e) => e.type === Sheet).props.onOpenChange as (open: boolean) => void)(false);
    expect(show()).not.toContain("<aside");
  });

  it("shows examples as high as the calendar would", () => {
    const fills = (kind: DailyKind) => {
      close();
      show(<Explanation kind={kind} />);
      return elements((e) => e.type === DayFill).map(({ props }) => props.fill);
    };
    // Steps begin at nothing, all others a little below the lowest value.
    expect(fills("steps")).toEqual([0.2, 0.55, 1, null]);
    const [low, medium, high] = fills("sleep") as number[];
    expect(low).toBeCloseTo(0.28 / 1.08);
    expect(medium).toBeCloseTo(0.63 / 1.08);
    expect(high).toBe(1);
  });

  it("is told in the language of the app", () => {
    for (const [language, text] of [
      ["de", "So liest du den Kalender"],
      ["fr", "Comment lire le calendrier"],
    ]) {
      setLanguage(language);
      close();
      open();
      click(language === "de" ? "Werte erklärt" : "Valeurs expliquées");
      expect(show()).toContain(text);
    }
  });
});

describe("the goals", () => {
  const goal = (name: string, spec: object, start: string, more: object = {}, current = {}) => ({
    goal: {
      id: name,
      name,
      view: "All",
      spec: { metric: "steps", target: 10_000, perActivity: false, days: null, ...spec },
    },
    asOf: at("2030-11-02", 14),
    status: "active",
    ...more,
    current: {
      start: at(start),
      end: at("2030-11-03"),
      value: 8000,
      activities: 0,
      achievedAt: null,
      ...current,
    },
  });
  const daily = { period: "days", days: 1 };
  const weekly = { period: "week", target: 40, metric: "distance" };
  const standing = () =>
    /\|Goals\|Show all\|(.*?)\|(?:Measurements|Trend|Resting)/.exec(read())?.[1];

  it("of a day tell what is missing", () => {
    goals = [
      goal("Daily", daily, "2030-11-02"),
      goal("Weekly", weekly, "2030-10-28", { asOf: null }),
    ];
    open();
    expect(asked("goal_progress")).toEqual({ includeArchived: false, at: null });
    expect(standing()).toBe("Daily|8,000 / 10,000|2,000 to go");
    click("Show all");
    expect(onGoals).toHaveBeenCalledOnce();
  });

  it("of a week tell the days left", () => {
    goals = [
      goal("Daily", daily, "2030-11-02"),
      goal("Weekly", weekly, "2030-10-28", { asOf: null }, { value: 12, end: at("2030-11-04") }),
    ];
    open();
    click("Week");
    expect(standing()).toMatch(/^Weekly\|12.* \/ 40.*\|2 days left$/);
  });

  it("are reached", () => {
    goals = [goal("Daily", daily, "2030-11-02", {}, { value: 12_000, achievedAt: 5 })];
    open();
    expect(standing()).toBe("Daily|12,000 / 10,000|reached");
  });

  it("tell the best activity so far", () => {
    const run = { ...daily, metric: "distance", target: 10, perActivity: true };
    goals = [goal("One run", run, "2030-11-02", { asOf: null }, { value: 8 })];
    open();
    expect(standing()).toBe("One run|8 km / 10 km|best so far · 1 day left");
  });

  it("have no days left once they are over", () => {
    goals = [
      goal(
        "Weekly",
        weekly,
        "2030-10-28",
        { asOf: null, status: "ended" },
        { end: at("2030-11-04") },
      ),
    ];
    open();
    click("Week");
    expect(standing()).not.toContain("left");
  });

  it("can't be told without the steps", () => {
    goals = [goal("Daily", daily, "2030-11-02", { asOf: null }, { achievedAt: 5 })];
    open();
    expect(standing()).toBe("Daily|10,000|State on the iPhone");
    expect(show()).not.toContain("lucide-star");
  });

  it("of an earlier day are asked for as they ended", () => {
    goals = [
      goal("Daily", daily, "2030-11-01", {}, { end: at("2030-11-02") }),
      goal(
        "One run",
        { ...daily, metric: "distance", target: 10, perActivity: true },
        "2030-11-01",
        {
          asOf: null,
        },
      ),
    ];
    open();
    click("Friday, November 1");
    expect(asked("goal_progress")).toEqual({
      includeArchived: false,
      at: at("2030-11-02") - 1,
    });
    expect(standing()).toContain("|2,000 short|One run|");
    expect(standing()).toMatch(/\|missed$/);
  });

  it("aren't missed as long as the iPhone hasn't sent all steps", () => {
    example(autumn, "2030-11-02", "2030-11-05");
    goals = [goal("Daily", daily, "2030-11-02")];
    open();
    expect(standing()).toMatch(/^Daily\|8,000 \/ 10,000\|As of /);
    expect(read()).not.toMatch(/short|missed/);
  });

  it("are missing, or there are none for this period", () => {
    open();
    expect(read()).not.toContain("|Goals|");
    goals = [goal("Weekly", weekly, "2030-10-28", { asOf: null })];
    show();
    expect(standing()).toBe("No daily goal on this day");
  });
});

describe("the way back to the current period", () => {
  /** What the menu and its shortcut call. */
  const slot: { current: (() => void) | null } = { current: null };
  const openPage = () =>
    show(
      <BackSlotContext value={slot}>
        <DailyValuesPage isPaired onConnect={onConnect} onGoals={onGoals} />
      </BackSlotContext>,
    );
  const offered = () =>
    elements((e) => e.type === Button && String(e.props.title).endsWith("(⌘T)"));
  const labels = () => offered().map((e) => e.props.title);
  const back = () => {
    (offered()[0].props.onClick as () => void)();
    return show();
  };
  const VIEWS = {
    Day: ["Previous week", "daily_values_day", "2030-11-02", "2030-10-26"],
    Week: ["Previous week", "daily_values_week", "2030-10-28", "2030-10-21"],
    Month: ["Previous month", "daily_values_month", "2030-11-01", "2030-10-01"],
  };

  it.each([
    // The iPhone sent up to today.
    ["2030-11-02", "Day", "Today"],
    ["2030-11-02", "Week", "This week"],
    ["2030-11-02", "Month", "This month"],
    // Up to yesterday, in the same week and month.
    ["2030-11-03", "Day", "Last synced day"],
    ["2030-11-03", "Week", "This week"],
    ["2030-11-03", "Month", "This month"],
    // Longer ago.
    ["2030-12-20", "Day", "Last synced day"],
    ["2030-12-20", "Week", "Last synced week"],
    ["2030-12-20", "Month", "Last synced month"],
  ] as const)("on %s, %s: is “%s”, and brings it back", (now, view, label) => {
    const [previous, command, current, before] = VIEWS[view];
    example(autumn, "2030-11-02", now);
    openPage();
    click(view);
    expect(labels()).toEqual([]);
    expect(slot.current).toBeNull();
    click(previous);
    expect(asked(command)).toMatchObject({ day: before });
    expect(labels()).toEqual([`${label} (⌘T)`]);
    back();
    expect(asked(command)).toMatchObject({ day: current });
    expect(labels()).toEqual([]);
    // The same from the menu.
    click(previous);
    slot.current!();
    show();
    expect(asked(command)).toMatchObject({ day: current });
    expect(slot.current).toBeNull();
  });

  it("is not there while nothing came", () => {
    info = { days: 0, asOf: null, last: null, hasValues: false };
    openPage();
    expect(labels()).toEqual([]);
    expect(slot.current).toBeNull();
  });

  it.each([
    ["de", ["Letzter gesendeter Tag", "Letzte gesendete Woche", "Letzter gesendeter Monat"]],
    ["fr", ["Dernier jour envoyé", "Dernière semaine envoyée", "Dernier mois envoyé"]],
  ])("speaks %s", (language, expected) => {
    example(autumn, "2030-11-02", "2030-12-20");
    setLanguage(language);
    openPage();
    const names =
      language === "de"
        ? [
            ["Tag", "Vorherige Woche"],
            ["Woche", "Vorherige Woche"],
            ["Monat", "Vorheriger Monat"],
          ]
        : [
            ["Jour", "Semaine précédente"],
            ["Semaine", "Semaine précédente"],
            ["Mois", "Mois précédent"],
          ];
    for (const [i, view] of ["day", "week", "month"].entries()) {
      const { onChange } = element(
        (e) => e.type === Switch && (e.props.options as { value: string }[])[0].value === "day",
      ).props;
      (onChange as (value: string) => void)(view);
      show();
      const previous = element((e) => e.type === TurnButton && e.props.label === names[i][1]);
      (previous.props.onClick as () => void)();
      show();
      expect(labels()).toEqual([`${expected[i]} (⌘T)`]);
    }
  });
});
