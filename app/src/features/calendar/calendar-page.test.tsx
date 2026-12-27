import type { ReactNode } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { ActivityQuery } from "@/bindings/ActivityQuery";
import type { ActivityRow } from "@/bindings/ActivityRow";
import type { GoalProgress } from "@/bindings/GoalProgress";
import type { PlanSession } from "@/bindings/PlanSession";
import type { Verdict } from "@/bindings/Verdict";
import type { ViewMode } from "@/bindings/ViewMode";
import { close, element, elements, show } from "@/test/app-window";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
/** Answers at once, by the command; `undefined` is a load that hasn't ended. */
const backend = vi.hoisted(() => ({
  answer: (() => undefined) as (command: string, args: never) => unknown,
  calls: [] as [string, Record<string, unknown>][],
  loaded: new Map<string, unknown>(),
}));
vi.mock("@tauri-apps/api/core", () => ({
  invoke: (command: string, args: never) => {
    backend.calls.push([command, args]);
    return backend.answer(command, args);
  },
  convertFileSrc: (path: string) => path,
}));
vi.mock("@tanstack/react-query", () => ({
  useQuery: (query: { queryKey: unknown[]; queryFn: () => unknown; enabled?: boolean }) => {
    // What was loaded before shows without loading it, too.
    const key = JSON.stringify(query.queryKey);
    if (query.enabled !== false) backend.loaded.set(key, query.queryFn());
    const data = backend.loaded.get(key);
    return { data, isPending: data === undefined };
  },
}));
const today = vi.hoisted(() => ({ now: new Date(2026, 11, 24, 18) }));
vi.mock("@/features/dashboard/use-today", () => ({ useToday: () => today.now }));
vi.mock("@/hooks/use-in-view", () => ({ useInView: () => [null, true] }));
vi.mock("@/features/dashboard/route-map", () => ({ RouteMap: () => "map" }));
vi.mock("@/features/detail/activity-detail-dialog", () => ({ ActivityDetailDialog: () => null }));

const { ActivityDetailDialog } = await import("@/features/detail/activity-detail-dialog");
const { Button } = await import("@/components/ui/button");
const { Popover } = await import("@/components/ui/popover");
const { Input } = await import("@/components/ui/input");
const { ColumnsContext } = await import("@/hooks/use-frame");
const { useState } = await import("react");
const { ActivityCard } = await import("./activity-card");
const { CalendarPage } = await import("./calendar-page");
const { SessionMark } = await import("./session-mark");
const { DayCard } = await import("./day-card");
const { PeriodCard } = await import("./period-card");
const { THIS_MONTH } = await import("./period");

const time = (month: number, day: number, hour = 12, minute = 0, year = 2026) =>
  new Date(year, month - 1, day, hour, minute).getTime() / 1000;
let rows: ActivityRow[] = [];
const add = (
  date: number,
  distance: number | null,
  viewMode: ViewMode = "Running",
  more: Partial<ActivityRow> = {},
) => {
  const id = rows.length + 1;
  const row = { id, date, distance, duration: 1830, viewMode, title: `No. ${id}`, ...more };
  rows.push({ movingTime: row.duration, ...row } as never);
  return id;
};

const session = (id: number, date: string, verdict: Verdict, runDay?: string) =>
  ({
    planId: 1,
    planName: "Plan",
    status: {
      session: { id, date, kind: "easy", distance: 6.5, pace: null, structure: null },
      run: runDay ? { id: 1, day: runDay, distance: 8.42, pace: 330 } : null,
      check: { verdict, ratio: null, workPace: null, aboveZoneTwo: false },
    },
  }) as unknown as PlanSession;
const goal = (name: string, period: string, start: number, more: object = {}, spec: object = {}) =>
  ({
    goal: {
      id: name,
      name,
      view: "All",
      spec: { metric: "distance", target: 40, period, days: null, ...spec },
    },
    asOf: null,
    status: "active",
    current: { start, end: time(12, 28, 0), value: 12.3, achievedAt: null },
    ...more,
  }) as unknown as GoalProgress;

let answers: Record<string, unknown> = {};
beforeEach(() => {
  close();
  rows = [];
  today.now = new Date(2026, 11, 24, 18);
  answers = {
    new_activities: [],
    training_sessions_between: [],
    goal_progress: [],
    recent_photos: [],
    top_best_performances: [],
  };
  backend.calls = [];
  backend.loaded.clear();
  backend.answer = (command, args) => {
    const { query } = (args ?? {}) as { query: ActivityQuery };
    const from = args as { from: string; to: string };
    if (command === "training_sessions_between")
      return (answers[command] as PlanSession[]).filter(
        ({ status }) => status.session.date >= from.from && status.session.date <= from.to,
      );
    if (command !== "list_activities" || command in answers) return answers[command];
    const { minDate = 0, maxDate = Infinity } = query.filter;
    const found = rows
      .filter(({ date }) => date! >= minDate && date! <= maxDate)
      .filter(({ viewMode }) => query.viewMode === "All" || viewMode === query.viewMode)
      .sort((a, b) => b.date! - a.date!);
    return { rows: found.slice(query.offset, query.offset + query.limit), total: found.length };
  };
});

const leads = {
  onList: vi.fn(),
  onHealth: vi.fn(),
  onGoals: vi.fn(),
  onTraining: vi.fn(),
};
/** The page with the state the app keeps for it. */
function Page() {
  const [shown, setShown] = useState(THIS_MONTH);
  const [view, setView] = useState<ViewMode>("All");
  return (
    <CalendarPage
      {...leads}
      shown={shown}
      onShownChange={setShown}
      view={view}
      onViewChange={setView}
      dataDir="/data"
    />
  );
}
const open = (page: ReactNode = <Page />) => show(page);

const named = (label: string) => (e: { type: unknown; props: Record<string, unknown> }) =>
  e.type === "button" &&
  (e.props["aria-label"] ??
    [e.props.children]
      .flat()
      .filter((c) => typeof c === "string")
      .join("")) === label;
const sports = ["Running", "Cycling", "Walking"];
/** Of the choice above, not of the statistics, whose buttons only have an icon. */
const sport = (label: string) => (e: Parameters<ReturnType<typeof named>>[0]) =>
  named(label)(e) && !("title" in e.props);
const click = (label: string) => {
  const { props } = element(sports.includes(label) ? sport(label) : named(label));
  expect(props.disabled ?? false).toBe(false);
  backend.calls = [];
  (props.onClick as () => void)();
  return show();
};
/** A day of the calendar, the bars or the band. */
const day = (label: string) =>
  element((e) => e.type === "button" && `${String(e.props["aria-label"])},`.startsWith(`${label},`))
    .props;
const pick = (label: string) => {
  (day(label).onClick as () => void)();
  return show();
};
const listed = () =>
  elements((e) => e.type === ActivityCard).map((e) => (e.props.row as ActivityRow).id);
const totals = () => element((e) => e.type === PeriodCard).props.totals;
const text = (html: string) => html.replace(/<[^>]*>/g, "|").replace(/\|+/g, "|");
const asked = (command: string) =>
  backend.calls.filter(([name]) => name === command).map(([, args]) => args);

describe("the same activities", () => {
  beforeEach(() => {
    add(time(11, 30, 23, 59), 50);
    add(time(12, 1, 0, 0), 5.05);
    add(time(12, 21, 7), 6.054);
    add(time(12, 24, 7), 8.424);
    add(time(12, 24, 8), 3.1, "Walking");
    add(time(12, 22, 23, 30), null, "All", { activityType: "Yoga", duration: 7200 });
    add(time(12, 23, 14), 31.6, "Cycling");
    add(time(12, 31, 23, 59), 2);
  });

  it("add up to the same in the month, its weeks and its days", () => {
    open();
    const month = totals() as { metres: number; seconds: number; activeDays: number };
    expect(month).toEqual({ metres: 56_228, seconds: 6 * 1830 + 7200, activeDays: 6 });
    expect(text(show())).toContain("|56.2| km");
    expect(text(show())).toContain("|5:03| h");
    expect(text(show())).toContain("|6| active days");
    expect(listed()).toHaveLength(7);

    click("Week");
    expect(totals()).toEqual({ metres: 49_178, seconds: 4 * 1830 + 7200, activeDays: 4 });

    click("Day");
    // The band has all of the week.
    expect(day("Monday, December 21")["aria-label"]).toContain("1 activity, 6.1 km");
    const metres = ["Monday", "Tuesday", "Wednesday", "Thursday"].map((name) => {
      pick(name);
      const own = element((e) => e.type === DayCard).props.rows as ActivityRow[];
      return own.reduce((sum, { distance }) => sum + Math.round((distance ?? 0) * 1000), 0);
    });
    expect(metres).toEqual([6054, 0, 31_600, 11_524]);
    expect(metres.reduce((a, b) => a + b)).toBe(49_178);
  });

  it("are narrowed down to a sport everywhere, as in the list", () => {
    answers.recent_photos = [];
    open();
    click("Cycling");
    expect(totals()).toEqual({ metres: 31_600, seconds: 1830, activeDays: 1 });
    expect(listed()).toEqual([7]);
    expect(asked("recent_photos").at(-1)).toEqual({ limit: 24, view: "Cycling", until: null });
    expect(asked("top_best_performances").at(-1)).toEqual({ viewMode: "Cycling" });
    click("Week");
    expect(listed()).toEqual([7]);
    click("Day");
    expect(listed()).toEqual([]);
    expect(text(show())).toContain("No activities found.");
    pick("Wednesday");
    expect(listed()).toEqual([7]);
  });

  it("show the day's distance as the size of its circle", () => {
    const size = (label: string) =>
      (day(label).children as { props: { style: { width: number } } }).props.style.width;
    open();
    // 5.05 km, none, 11.524 and 31.6 km.
    expect(size("Tuesday, December 1")).toBe(30);
    expect(size("Tuesday, December 22")).toBe(29);
    expect(size("Thursday, December 24")).toBe(32);
    expect(size("Wednesday, December 23")).toBe(38);
  });

  it("open in the detail window, which walks through those listed", () => {
    open();
    const dialog = () => element((e) => e.type === ActivityDetailDialog).props;
    (elements((e) => e.type === ActivityCard)[2].props.onOpen as (id: number) => void)(4);
    show();
    expect(dialog().activityId).toBe(4);
    (dialog().onNext as () => void)();
    show();
    expect(dialog().activityId).toBe(7);
    (dialog().onPrevious as () => void)();
    (dialog().onPrevious as () => void)();
    show();
    expect(dialog()).toMatchObject({ activityId: 4, dataDir: "/data" });
    const mapsHidden = () => show().includes("leaflet-container]:invisible");
    expect(mapsHidden()).toBe(true);
    (dialog().onClose as () => void)();
    show();
    expect(dialog().activityId).toBeNull();
    expect(mapsHidden()).toBe(false);
    pick("Monday, December 21");
    (elements((e) => e.type === ActivityCard)[0].props.onOpen as (id: number) => void)(3);
    show();
    expect([dialog().onPrevious, dialog().onNext]).toEqual([undefined, undefined]);
  });
});

describe("the photos and the records", () => {
  it("open their activity", () => {
    const media = { id: 9, mediaType: "image", filePath: "a.jpg", missing: false };
    answers.recent_photos = [{ activityId: 7, media }];
    answers.top_best_performances = [{ activityId: 8, distance: 5, pace: 4.64, startTime: null }];
    const html = open();
    const opened = () => element((e) => e.type === ActivityDetailDialog).props.activityId;
    const photo = element((e) => e.type === "button" && e.props.title === "Open details");
    (photo.props.onClick as () => void)();
    show();
    expect(opened()).toBe(7);
    const record = element((e) => e.type === "button" && /4:38 \/km/.test(String(e.props.title)));
    (record.props.onClick as () => void)();
    show();
    expect(opened()).toBe(8);
    expect(text(html)).toContain("|5 km|23:12|");
    // A week has no room for the photos.
    expect(html).toContain("a.jpg");
    expect(click("Week")).not.toContain("a.jpg");
  });

  it("of another sport can be looked at alone", () => {
    open();
    const icon = element((e) => named("Cycling")(e) && "title" in e.props);
    (icon.props.onClick as () => void)();
    backend.calls = [];
    expect(text(show())).toContain("No records yet.");
    expect(asked("top_best_performances").at(-1)).toEqual({ viewMode: "Cycling" });
    expect(asked("list_activities")[0]).toMatchObject({ query: { viewMode: "All" } });
    answers.top_best_performances = undefined;
    expect(text(show())).not.toContain("No records yet.");
  });
});

describe("going through time", () => {
  it("turns to the month before, across the turn of the year", () => {
    today.now = new Date(2027, 0, 1, 9);
    add(time(12, 31, 23, 59), 3);
    add(time(1, 1, 0, 0, 2027), 4);
    expect(text(open())).toContain("|January 2027|");
    expect(listed()).toEqual([2]);
    expect(element(named("Next month")).props.disabled).toBe(true);
    expect(text(click("Previous month"))).toContain("|December 2026|");
    expect(listed()).toEqual([1]);
    click("Next month");
    expect(listed()).toEqual([2]);
    // The week has both.
    click("Week");
    expect(listed()).toEqual([2, 1]);
    click("Previous week");
    expect(listed()).toEqual([]);
    click("Day");
    click("Next week");
    expect(listed()).toEqual([2]);
  });

  it("goes to a chosen date, and back to today", () => {
    const run = add(time(5, 7), 5);
    open();
    const choose = (value: string) => {
      const { onChange } = element((e) => e.type === Input).props;
      (onChange as (event: object) => void)({ target: { value } });
      return text(show());
    };
    expect(choose("2026-05-07")).toContain("|May 2026|");
    expect(listed()).toEqual([run]);
    // While the year is typed.
    expect(choose("0202-05-07")).toContain("|May 2026|");
    expect(choose("")).toContain("|May 2026|");
    const { open: isOpen, onOpenChange } = element((e) => e.type === Popover).props;
    expect(isOpen).toBe(false);
    (onOpenChange as (open: boolean) => void)(true);
    show();
    expect(element((e) => e.type === Popover).props.open).toBe(true);
    const now = element((e) => e.type === Button && e.props.children === "Today");
    (now.props.onClick as () => void)();
    expect(text(show())).toContain("|December 2026|");
    expect(element((e) => e.type === Popover).props.open).toBe(false);
  });

  it("looks back with the photos, the goals and the fitness, but not with the present", () => {
    open();
    expect(asked("goal_progress").at(-1)).toEqual({ includeArchived: false, at: null });
    expect(asked("health_report").at(-1)!.to).toBe(time(12, 25, 0) - 1);
    click("Previous month");
    const end = time(12, 1, 0) - 1;
    expect(asked("goal_progress").at(-1)).toEqual({ includeArchived: false, at: end });
    expect(asked("recent_photos").at(-1)).toEqual({ limit: 24, view: "All", until: end });
    expect(asked("health_report").at(-1)!.to).toBe(end);
  });
});

describe("a picked day", () => {
  beforeEach(() => {
    add(time(12, 23, 7), 5);
    add(time(12, 24, 7), 6);
    answers.new_activities = [1, 2];
    answers.training_sessions_between = [
      session(1, "2026-12-23", "done", "2026-12-23"),
      session(2, "2026-12-29", "planned"),
    ];
  });

  it("is shown alone in the month, and no longer after another click", () => {
    expect(text(open())).toContain("|2 activities|2 new|");
    const html = text(pick("Wednesday, December 23"));
    expect(listed()).toEqual([1]);
    expect(html).toContain("|Wed, Dec 23|");
    expect(html).not.toContain("2 new");
    expect(day("Wednesday, December 23")["aria-pressed"]).toBe(true);
    // The others step back; both the picked day and today have a ring.
    const looks = (label: string) =>
      (day(label).children as { props: { style: { opacity?: number; boxShadow?: string } } }).props
        .style;
    expect(looks("Wednesday, December 23").opacity).toBeUndefined();
    expect(looks("Thursday, December 24").opacity).toBe(0.45);
    expect(looks("Wednesday, December 23").boxShadow).toBeDefined();
    expect(looks("Thursday, December 24").boxShadow).toBeDefined();
    expect(looks("Tuesday, December 22").boxShadow).toBeUndefined();
    // Its session is done, which the mark tells.
    expect(html).not.toContain("|Training|Show plan|");
    // The sums stay those of the month.
    expect(totals()).toMatchObject({ metres: 11_000 });
    pick("Wednesday, December 23");
    expect(listed()).toEqual([2, 1]);
    pick("Wednesday, December 23");
    click("Show all days");
    expect(listed()).toEqual([2, 1]);
    pick("Wednesday, December 23");
    click("Day");
    expect(listed()).toEqual([1]);
  });

  it("can be one with only a session ahead", () => {
    open();
    expect(day("Friday, December 25").disabled).toBe(true);
    const html = text(pick("Tuesday, December 29"));
    expect(html).toContain("|Training|Show plan|Easy run|Tue, Dec 29|6.5 km|planned|");
    expect(html).toContain("No activity yet.");
  });

  it("shows its own sessions in the week", () => {
    open();
    click("Week");
    expect(text(show())).toContain("|Easy run|Wed, Dec 23|6.5 km|8.42 run|");
    pick("Thursday, December 24");
    expect(text(show())).not.toContain("8.42 run");
    pick("Wednesday, December 23");
    expect(text(show())).toContain("8.42 run");
  });
});

describe("the training", () => {
  beforeEach(() => {
    answers.training_sessions_between = [
      // Run before the day it was planned for.
      session(3, "2026-12-29", "partial", "2026-12-26"),
      // Run on Monday although planned for the Sunday before.
      session(1, "2026-12-20", "tooHard", "2026-12-21"),
      session(2, "2026-12-27", "planned"),
    ];
  });

  it("is that of this week in the current month, on the days it was run", () => {
    const html = text(open());
    expect(html).toContain("|Training this week|Show plan|Easy run|Mon, Dec 21|");
    expect(html).toContain("|Easy run|Sun, Dec 27|6.5 km|planned|");
    expect(day("Monday, December 21")["aria-label"]).toBe(
      "Monday, December 21, Harder than planned",
    );
    expect(day("Sunday, December 20").disabled).toBe(true);
    expect(html).toContain("|Training planned|");
    expect(text(click("Previous month"))).not.toContain("Training");
  });

  it("marks the days", () => {
    const marks = () =>
      elements((e) => e.type === SessionMark && Number(e.props.size) < 15).map(
        (e) => e.props.verdict,
      );
    // The last two are the legend.
    const all = ["tooHard", "partial", "planned", "done"];
    open();
    expect(marks()).toEqual(all);
    click("Week");
    expect(marks()).toEqual(all);
    click("Day");
    expect(marks()).toEqual(["tooHard", "partial", "planned"]);
  });

  it("stays that of this week when another date of the month was chosen", () => {
    open();
    const { onChange } = element((e) => e.type === Input).props;
    (onChange as (event: object) => void)({ target: { value: "2026-12-02" } });
    expect(text(show())).toContain("|Training this week|Show plan|Easy run|Mon, Dec 21|");
  });

  it("is only for running", () => {
    open();
    expect(text(click("Running"))).toContain("Training this week");
    const html = text(click("Walking"));
    expect(html).not.toContain("Training this week");
    expect(day("Monday, December 21").disabled).toBe(true);
  });

  it("opens a later day of the band, and the day's sessions with it", () => {
    open();
    click("Day");
    expect(day("Friday, December 25").disabled).toBe(true);
    const html = text(pick("Sunday, December 27"));
    expect(html).toContain("|Training|Show plan|Easy run|Sun, Dec 27|");
    expect(html).toContain("No activity yet.");
  });

  it("leads to the plan", () => {
    open();
    click("Show plan");
    expect(leads.onTraining).toHaveBeenCalled();
  });
});

describe("the goals", () => {
  const reached = (at: number, value: number) => ({
    current: { start: at, value, achievedAt: at },
  });

  it("reached show in the month, week and day they are for", () => {
    const month = time(12, 1, 0);
    answers.goal_progress = [
      goal("Monthly", "month", month, {
        current: { start: month, value: 180.4, achievedAt: time(12, 23) },
      }),
      goal("Daily", "days", time(12, 24, 0), reached(time(12, 24, 0), 12_669), {
        metric: "steps",
        days: 1,
      }),
    ];
    const html = text(open());
    expect(html).toContain("|Monthly|Reached on Wed, Dec 23|180.4 km|");
    expect(html).not.toContain("Daily");
    expect(html).not.toContain("Open goals");
    answers.training_sessions_between = [session(1, "2026-12-29", "planned")];
    show();
    expect(text(pick("Tuesday, December 29"))).not.toContain("Monthly");
    pick("Tuesday, December 29");
    click("Day");
    expect(text(show())).toContain("|Daily|Reached|12,669|");
  });

  it("open show how far they are, in the current period only", () => {
    answers.goal_progress = [
      goal("Total", "week", time(12, 21, 0)),
      goal("Single", "open", 0, {}, { perActivity: true }),
      goal(
        "None yet",
        "open",
        0,
        { current: { start: 0, end: null, value: 0, achievedAt: null } },
        { perActivity: true },
      ),
      goal("Steps", "week", time(12, 21, 0), {}, { metric: "steps" }),
    ];
    const page = open();
    const html = text(page);
    expect(html).toContain("|Total|12.3 km of 40 km · 4 days left|");
    expect(html).toContain("|Single|best so far 12.3 km|");
    expect(html).toContain("|None yet|Not reached yet|");
    expect(html).toContain("|Steps|State on the iPhone|");
    // Without a bar for what isn't known.
    expect(page.match(/h-2 overflow-hidden/g)).toHaveLength(3);
    click("Show all");
    expect(leads.onGoals).toHaveBeenCalledOnce();
    expect(text(click("Running"))).not.toContain("Open goals");
    expect(text(show())).not.toContain("Set a goal");
    click("All");
    expect(text(click("Week"))).toContain("Open goals");
    expect(text(click("Previous week"))).not.toContain("Open goals");
  });

  it("can be set while there are none", () => {
    open();
    leads.onGoals.mockClear();
    (
      element((e) => e.type === "button" && e.props.onClick === leads.onGoals).props
        .onClick as () => void
    )();
    expect(leads.onGoals).toHaveBeenCalledOnce();
    expect(text(show())).toContain("Set a goal");
    answers.goal_progress = undefined;
    expect(text(show())).not.toContain("Set a goal");
  });
});

describe("what is not there", () => {
  it("is not claimed before it is known", () => {
    answers.list_activities = undefined;
    for (const view of ["Month", "Week", "Day"]) {
      open();
      const html = text(click(view));
      expect(html).toContain("|–| km");
      expect(html).not.toMatch(/No activit|Nothing was/);
    }
  });

  it("is told by the period", () => {
    expect(text(open())).toContain("No activity yet.");
    expect(text(click("Previous month"))).toContain("No activities found.");
    expect(text(click("Day"))).toContain("Nothing was recorded on this day.");
    expect(text(click("Running"))).toContain("No activities found.");
  });
});

describe("the cards", () => {
  it("come ten at a time", () => {
    for (let i = 1; i <= 10; i++) add(time(12, i), 5);
    open();
    expect(listed()).toHaveLength(10);
    expect(elements(named("Show more"))).toEqual([]);
    add(time(12, 11), 5);
    show();
    expect(listed()).toHaveLength(10);
    click("Show more");
    expect(listed()).toHaveLength(11);
    // Another list starts over.
    click("Running");
    expect(listed()).toHaveLength(10);
  });

  it("tell the comment, the figures and what is new", () => {
    const id = add(time(12, 24, 7, 12), 8.42, "Running", {
      elevationGain: 86,
      duration: 3078,
      movingTime: 2778,
    });
    add(time(12, 23, 14, 5), 31.6, "Cycling", { duration: 5045 });
    add(time(12, 22, 9), null, "All", { displayType: "Yoga" });
    answers.new_activities = [id];
    answers.get_activity = { comment: "Through the park", avgPace: "05:30", avgHeartRate: 151 };
    answers.activity_goal_hits = [{ goalId: 1, name: "Far" }];
    answers.activity_segment_efforts = [{ rank: 2 }];
    answers.activity_training_session = session(1, "2026-12-24", "tooHard", "2026-12-24");
    // The last one is missing.
    answers.list_media = Array.from({ length: 8 }, (_, i) => ({
      id: i,
      mediaType: "image",
      filePath: "a.jpg",
      missing: i === 7,
    }));
    answers.activity_series = [{}, {}];
    const html = text(open()).replace(/\u202f/g, " ");
    expect(html).toContain("|Running|New|1|Thu, Dec 24 · 7:12 AM| · No. 1|8.42 km|46:18|");
    expect(html).toContain("|Through the park|map|+2|Pace|5:30 /km|Elevation|86 m|Heart rate|151|");
    for (const label of [
      "Goal reached: Far",
      "Top 3 on 1 segment",
      "Plan: Easy run · Harder than planned · 8.4 / 6.5 km · 5:30 /km",
    ]) {
      const marks = elements((e) => e.type === "span" && e.props["aria-label"] === label);
      expect(marks, label).toHaveLength(3);
    }
    expect(elements((e) => String(e.props.className).includes("bg-(--new-dot)"))).toHaveLength(1);
    expect(html).toContain("|Speed|22.5 km/h|");
    expect(html).toContain("|Yoga|1|Tue, Dec 22 · 9:00 AM| · No. 3|30:30|");
    expect(day("Thursday, December 24")["aria-label"]).toBe(
      "Thursday, December 24, 1 activity, 8.4 km, New",
    );
    const week = text(click("Week"));
    expect(week).toContain("|1 new|");
    expect(week).not.toContain("map");
    expect(week).not.toContain("Through the park");
    answers.new_activities = [];
    expect(text(show())).not.toContain(" new|");
    const own = text(click("Day")).replace(/\u202f/g, " ");
    expect(own).toContain("|7:12 AM|8.42 km|46:18|map|");
  });
});

describe("the page", () => {
  it("leads to the list and to the fitness; the year does nothing yet", () => {
    open();
    const before = show();
    const year = element(named("Year")).props;
    expect(year["aria-disabled"]).toBe(true);
    expect(year.onClick).toBeUndefined();
    expect(show()).toBe(before);
    click("List");
    expect(leads.onList).toHaveBeenCalledOnce();
    expect(elements((e) => e.type === "button" && e.props.onClick === leads.onHealth)).toHaveLength(
      2,
    );
  });

  it.each([2, 3] as const)("has %i columns in every view", (columns) => {
    add(time(12, 24), 5);
    open(
      <ColumnsContext value={columns}>
        <Page />
      </ColumnsContext>,
    );
    for (const view of ["Month", "Week", "Day"]) {
      const found = [...click(view).matchAll(/data-columns="(\d)"/g)].map(([, n]) => Number(n));
      expect(found, view).toEqual([columns]);
    }
    expect(show().includes("grid-cols-[repeat(2")).toBe(columns === 3);
  });
});
