import type { ReactNode } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import type { ActivityFilter } from "@/bindings/ActivityFilter";
import type { ActivityQuery } from "@/bindings/ActivityQuery";
import type { ActivityRow } from "@/bindings/ActivityRow";
import type { GoalProgress } from "@/bindings/GoalProgress";
import type { PlanSession } from "@/bindings/PlanSession";
import type { Verdict } from "@/bindings/Verdict";
import type { ViewMode } from "@/bindings/ViewMode";
import { DOUBLE_CLICK } from "@/features/detail/open-activity";
import { setLanguage } from "@/i18n";
import { close, element, elements, openWindow, show } from "@/test/app-window";

import type { Shown } from "./period";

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
  keepPreviousData: null,
  useQueryClient: () => ({}),
  useMutation: () => ({ mutate: () => {} }),
  useQuery: (query: { queryKey: unknown[]; queryFn: () => unknown; enabled?: boolean }) => {
    // What was loaded before shows without loading it, too.
    const key = JSON.stringify(query.queryKey);
    if (query.enabled !== false) backend.loaded.set(key, query.queryFn());
    const data = backend.loaded.get(key);
    if (data instanceof Error) return { isError: true, isPending: false };
    return { data, isPending: data === undefined };
  },
}));
const today = vi.hoisted(() => ({ now: new Date(2026, 11, 24, 18) }));
vi.mock("@/features/dashboard/use-today", () => ({ useToday: () => today.now }));
vi.mock("@/hooks/use-in-view", () => ({ useInView: () => [null, true] }));
vi.mock("@/features/dashboard/route-map", () => ({ RouteMap: () => "map" }));
// Its hooks come and go with it, which the ones standing in for React's can't follow.
vi.mock("@/features/activities/filter-dialog", () => ({ FilterDialog: () => null }));
vi.mock("@/features/detail/activity-page", () => ({ ActivityPage: () => null }));

const { ActivityPage } = await import("@/features/detail/activity-page");
const { Button } = await import("@/components/ui/button");
const { Popover } = await import("@/components/ui/popover");
const { TooltipProvider } = await import("@/components/ui/tooltip");
const { Input } = await import("@/components/ui/input");
const { ColumnsContext } = await import("@/hooks/use-frame");
const { BackSlotContext } = await import("@/components/back-slot");
const { ActivityCard } = await import("./activity-card");
const { CalendarPage } = await import("./calendar-page");
const { SessionMark } = await import("./session-mark");
const { StatCard } = await import("@/components/stat-card");
const { DayCard } = await import("./day-card");
const { PeriodCard } = await import("./period-card");
const { THIS_MONTH } = await import("./period");
const { FilterDialog } = await import("@/features/activities/filter-dialog");
const { ActivityTable } = await import("@/features/activities/activity-table");
const { TableCell, TableRow } = await import("@/components/ui/table");

type Open = (id: number) => void;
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

/** What the backend finds, newest first. */
const matching = (view: ViewMode, filter: ActivityFilter) =>
  rows
    .filter(({ date }) => date! >= (filter.minDate ?? 0) && date! <= (filter.maxDate ?? Infinity))
    .filter(({ distance }) => (distance ?? 0) >= (filter.minDistance ?? 0))
    .filter(({ viewMode }) => view === "All" || viewMode === view)
    .sort((a, b) => b.date! - a.date!);

/** Once is a click, twice a double click; and what is shown after it. */
const press = (open: () => void, times: 1 | 2 = 1) => {
  open();
  if (times === 2) open();
  vi.advanceTimersByTime(DOUBLE_CLICK);
  return show();
};

let answers: Record<string, unknown> = {};
afterEach(() => {
  vi.useRealTimers();
});
beforeEach(() => {
  vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] });
  close();
  openWindow(1440);
  app = start();
  rows = [];
  today.now = new Date(2026, 11, 24, 18);
  answers = {
    new_activities: [],
    open_activity_window: Promise.resolve(),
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
    if (command === "activity_summary") {
      const { viewMode, filter } = args as Pick<ActivityQuery, "viewMode" | "filter">;
      const found = matching(viewMode, filter);
      const sum = (key: "distance" | "movingTime" | "elevationGain") =>
        found.reduce((total, row) => total + (row[key] ?? 0), 0);
      return {
        count: found.length,
        distance: sum("distance"),
        movingTime: sum("movingTime"),
        elevationGain: sum("elevationGain"),
      };
    }
    if (command !== "list_activities" || command in answers) return answers[command];
    const found = matching(query.viewMode, query.filter);
    return { rows: found.slice(query.offset, query.offset + query.limit), total: found.length };
  };
});

const leads = {
  onHealth: vi.fn(),
  onGoals: vi.fn(),
  onTraining: vi.fn(),
};
/** What the app keeps for the page. */
const start = () => ({
  shown: THIS_MONTH as Shown,
  isList: false,
  view: "All" as ViewMode,
  filter: {} as ActivityFilter,
  isSearching: false,
  details: { open: true, floats: false },
});
let app = start();
const change = (part: Partial<typeof app>) => {
  const body = () => (app.isList ? "list" : app.shown.kind === "year" ? "year" : "period");
  const before = body();
  app = { ...app, ...part };
  // Another view starts anew.
  if (body() !== before) close();
};
function Page() {
  return (
    <CalendarPage
      {...leads}
      {...app}
      onShownChange={(shown) => change({ shown })}
      onListChange={(isList) => change({ isList })}
      onViewChange={(view) => change({ view })}
      onFilterChange={(filter) => change({ filter })}
      onSearched={() => change({ isSearching: false })}
      details={{
        ...app.details,
        setOpen: (open) => change({ details: { ...app.details, open } }),
      }}
      dataDir="/data"
    />
  );
}
const open = (page: ReactNode = <Page />) => show(<TooltipProvider>{page}</TooltipProvider>);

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
    expect(asked("recent_photos").at(-1)).toEqual({ limit: 24, view: "Cycling", filter: {} });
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

  it("open in this window, which walks through those listed", () => {
    open();
    const dialog = () => element((e) => e.type === ActivityPage).props;
    press(() => (elements((e) => e.type === ActivityCard)[2].props.onOpen as Open)(4));
    expect(dialog().activityId).toBe(4);
    press(() => (elements((e) => e.type === ActivityCard)[2].props.onOpen as Open)(4), 2);
    expect(asked("open_activity_window")).toEqual([{ id: 4 }]);
    (dialog().onNext as () => void)();
    show();
    expect(dialog().activityId).toBe(7);
    (dialog().onPrevious as () => void)();
    (dialog().onPrevious as () => void)();
    show();
    expect(dialog()).toMatchObject({ activityId: 4, dataDir: "/data" });
    (dialog().onClose as () => void)();
    show();
    expect(dialog().activityId).toBeNull();
    pick("Monday, December 21");
    press(() => (elements((e) => e.type === ActivityCard)[0].props.onOpen as Open)(3));
    expect([dialog().onPrevious, dialog().onNext]).toEqual([undefined, undefined]);
  });
});

/** The figures at the top of the year and of the list, by their names. */
const figures = () =>
  Object.fromEntries(
    elements((e) => e.type === StatCard).map(({ props }) => [props.label, props.value]),
  );
const DECEMBER = { minDate: time(12, 1, 0), maxDate: time(1, 1, 0, 0, 2027) - 1 };

describe("the year and the list", () => {
  beforeEach(() => {
    add(time(12, 31, 23, 59, 2025), 21);
    add(time(1, 1, 0, 0), 10);
    add(time(12, 1, 0, 0), 5.05);
    // With an hour of pause, and another sport.
    add(time(12, 22, 23, 30), null, "All", { duration: 10_800, movingTime: 7200 });
    add(time(12, 23, 14), 31.6, "Cycling", { duration: 5430, movingTime: 1830 });
    add(time(12, 24, 7), 8.424);
  });

  it("add up to the same as the month", () => {
    app.filter = DECEMBER;
    open();
    expect(totals()).toEqual({ metres: 45_074, seconds: 3 * 1830 + 7200, activeDays: 4 });
    const sums = { Activities: "4", Distance: "45.1 km", Time: "3:31 h" };
    click("Year");
    expect(figures()).toMatchObject(sums);
    click("List");
    expect(figures()).toMatchObject(sums);
    const { page } = element((e) => e.type === ActivityTable).props as { page: { total: number } };
    expect(page.total).toBe(4);
    // The other views come back to it.
    click("Month");
    expect(totals()).toMatchObject({ metres: 45_074 });
  });

  it("count a year from January to December", () => {
    open();
    const html = text(click("Year"));
    expect(html).toContain("|2026|");
    expect(figures()).toEqual({
      Activities: "5",
      Distance: "55.1 km",
      Time: "4:02 h",
      "Active days": "5",
      Fitness: "–",
      Form: "–",
    });
    // The days gone by.
    expect(html).toContain("|of 358|");
    expect(html).toContain("|The last 52 weeks|");
    expect(element(named("Next year")).props.disabled).toBe(true);

    const before = text(click("Previous year"));
    expect(before).toContain("|2025|");
    expect(before).toContain("|2025 day by day|");
    expect(before).toContain("|of 365|");
    expect(figures()).toMatchObject({ Activities: "1", Distance: "21.0 km" });
    click("Next year");
    expect(figures()).toMatchObject({ Activities: "5" });
  });

  it("count the new year from its first day", () => {
    today.now = new Date(2027, 0, 1, 9);
    add(time(1, 1, 0, 0, 2027), 4);
    open();
    click("Year");
    expect(figures()).toMatchObject({ Activities: "1", Distance: "4.0 km" });
    // The calendar and the chart still have the days before.
    expect(elements((e) => e.props.title === "Thu, Dec 24, 2026: 30:30")).toHaveLength(1);
    expect(text(show())).toContain("|Feb 2026");
    click("Previous year");
    click("Month");
    expect(text(show())).toContain("|December 2026|");
  });

  it("show the volume of twelve months or weeks, with all sports", () => {
    open();
    click("Year");
    const bars = () =>
      elements((e) => e.type === "div" && e.props.role === "img")
        .map((e) => String(e.props["aria-label"]))
        .filter((label) => label.includes(":"));
    expect(bars()).toHaveLength(12);
    expect(bars()[0]).toBe("January 2026: 10 km");
    expect(bars()[11]).toBe("December 2026: 45 km");
    expect(text(show())).not.toContain("Other sports");
    click("Time");
    expect(bars()[11]).toBe("December 2026: 3.5 h");
    expect(text(show())).toContain("Other sports");
    click("Weeks");
    expect(bars()).toHaveLength(12);
    expect(bars()[11]).toBe("Week of Dec 21, 2026: 3.0 h");
    // Kept for the next time.
    click("Month");
    click("Year");
    expect(bars()[11]).toContain("Week of");
    // Of a chosen sport only its own.
    click("Cycling");
    expect(bars()[11]).toBe("Week of Dec 21, 2026: 0.5 h");
  });

  it("have room for the date of every other week only in two columns", () => {
    localStorage.setItem("runningmate-dashboard-chart", JSON.stringify({ grouping: "week" }));
    app.shown = { kind: "year", day: null, picked: null };
    const dates = (columns: 2 | 3) => {
      close();
      const html = open(
        <ColumnsContext value={columns}>
          <Page />
        </ColumnsContext>,
      );
      return text(html).match(/\|\d+\/\d+(?=\|)/g);
    };
    expect(dates(3)).toHaveLength(12);
    expect(dates(2)).toHaveLength(6);
    expect(dates(2)!.at(-1)).toBe("|12/21");
  });

  it("go to a chosen date, and back to today", () => {
    open();
    click("Year");
    const { onChange } = element((e) => e.type === Input).props;
    (onChange as (event: object) => void)({ target: { value: "2025-05-07" } });
    expect(text(show())).toContain("|2025 day by day|");
    // Fitness and form are as of the end of the year.
    expect(asked("health_report").at(-1)!.to).toBe(time(1, 1, 0) - 1);
    const now = element((e) => e.type === Button && e.props.children === "Today");
    (now.props.onClick as () => void)();
    expect(text(show())).toContain("|The last 52 weeks|");
  });

  it("follow the sport with the chart and the statistics", () => {
    open();
    click("Year");
    expect(text(click("Cycling")).replace(/\u2009/g, " ")).toContain("|Cycling|Jan – Dec 2026|");
    expect(asked("top_best_performances").at(-1)).toEqual({ viewMode: "Cycling" });
    // Without the pauses, as in the year above.
    expect(text(show())).toContain("|This year|Activities|1|Distance|31.6 km|Time|0:30 h|");
  });

  it("claim nothing before it is known", () => {
    answers.list_activities = undefined;
    open();
    click("Year");
    expect(new Set(Object.values(figures()))).toEqual(new Set(["–"]));
  });

  it("open a record in this window, without neighbours", () => {
    answers.top_best_performances = [{ activityId: 4, distance: 5, pace: 4.64, startTime: null }];
    open();
    click("Year");
    const record = element((e) => e.type === "button" && /4:38 \/km/.test(String(e.props.title)));
    press(record.props.onClick as () => void);
    const { props } = element((e) => e.type === ActivityPage);
    expect(props).toMatchObject({ activityId: 4, dataDir: "/data" });
    expect(props.onNext).toBeUndefined();
    (props.onClose as () => void)();
    press(record.props.onClick as () => void, 2);
    expect(asked("open_activity_window")).toEqual([{ id: 4 }]);
    expect(element((e) => e.type === ActivityPage).props.activityId).toBeNull();
  });
});

describe("the filter", () => {
  const VIEWS = ["Day", "Week", "Month", "Year", "List"];
  beforeEach(() => {
    add(time(12, 24, 7), 5);
    add(time(12, 24, 9), 12);
  });

  it("narrows down every view, and is named there", () => {
    app.filter = { minDistance: 10 };
    open();
    for (const view of VIEWS) {
      click(view);
      expect(text(show()), view).toContain("|Distance: ≥ 10 km|");
      if (view === "Year" || view === "List") expect(figures().Activities, view).toBe("1");
      else expect(listed(), view).toEqual([2]);
    }
    click("Month");
    expect(asked("recent_photos").at(-1)).toMatchObject({ filter: { minDistance: 10 } });
    const chip = element((e) => e.type === "button" && e.props.title === "Remove this filter");
    (chip.props.onClick as () => void)();
    show();
    expect(listed()).toEqual([2, 1]);
    expect(show()).not.toContain("Remove this filter");
  });

  it("reads what is searched for in every view as in the list", () => {
    app.filter = { searchText: "park >10" };
    open();
    for (const view of VIEWS) {
      const html = text(click(view));
      const queries = asked("list_activities").map(
        (args) => (args as { query: ActivityQuery }).query.filter,
      );
      expect(queries, view).toContainEqual(
        expect.objectContaining({ searchText: "park", minDistance: 10 }),
      );
      // The list has it in its field.
      expect(html.includes("|Search: park &gt;10|"), view).toBe(view !== "List");
    }
  });

  it("narrows down the band of the day, and starts the cards over", () => {
    open();
    click("Day");
    expect(day("Thursday, December 24")["aria-label"]).toContain("2 activities");
    change({ filter: { minDistance: 10 } });
    show();
    expect(day("Thursday, December 24")["aria-label"]).toContain("1 activity");
    for (let i = 1; i <= 15; i++) add(time(12, i), 11);
    click("Month");
    click("Show more");
    expect(listed()).toHaveLength(16);
    change({ filter: { minDistance: 11 } });
    show();
    expect(listed()).toHaveLength(10);
  });

  it("of dates outside the period leaves nothing there", () => {
    app.filter = { minDate: time(1, 1, 0), maxDate: time(1, 31, 23, 59) };
    expect(text(open())).toContain("No activities found.");
    expect(listed()).toEqual([]);
    click("Year");
    expect(figures().Activities).toBe("0");
  });

  it("is set in the list, for the sport shown", () => {
    app.isList = true;
    app.view = "Running";
    open();
    click("Filter");
    const { props } = element((e) => e.type === FilterDialog);
    expect(props).toMatchObject({ open: true, view: "Running", today: "2026-12-24" });
    (props.onApply as (filter: ActivityFilter) => void)({ minDistance: 10 });
    show();
    expect(figures().Activities).toBe("1");
    expect(text(show())).toContain("|with this filter|");
    expect(asked("activity_summary").at(-1)).toEqual({
      viewMode: "Running",
      filter: { minDistance: 10 },
    });
  });
});

describe("the list", () => {
  beforeEach(() => {
    for (let i = 1; i <= 30; i++) add(time(12, 24, 0, i), i, i === 30 ? "Cycling" : "Running");
    app.isList = true;
  });
  const body = () => text(show()).replace(/\u202f/g, " ");

  it("comes page by page, and starts over with another filter or sport", () => {
    open();
    expect(body()).toContain("|1–25 of 30|");
    expect(body()).toContain("|Page 1 of 2|");
    click("Next page");
    expect(body()).toContain("|26–30 of 30|");
    change({ filter: { minDistance: 3 } });
    expect(body()).toContain("|1–25 of 28|");
    click("Next page");
    click("Running");
    expect(body()).toContain("|1–25 of 27|");
    change({ filter: { minDistance: 20 } });
    expect(body()).toContain("|1–10 of 10|");
    expect(elements(named("Next page"))).toEqual([]);
    // The sums read the search as the table does.
    change({ filter: { searchText: ">25" } });
    show();
    expect(figures().Activities).toBe("5");
  });

  it("names an activity with its marks, and opens it by its title", () => {
    answers.activity_goal_hits = [{ goalId: 1, name: "Far" }];
    open();
    expect(body()).toContain("|Thu, Dec 24 · 12:30 AM|No. 30|");
    expect(body()).toContain("|30:30|30.00 km|");
    expect(elements((e) => e.props.title === "Goal reached: Far").length).toBeGreaterThan(20);
    const title = element((e) => e.type === "button" && e.props.title === "No. 30");
    const stopPropagation = vi.fn();
    press(() => (title.props.onClick as (event: object) => void)({ stopPropagation }));
    expect(stopPropagation).toHaveBeenCalled();
    expect(element((e) => e.type === ActivityPage).props.activityId).toBe(30);
  });

  it("takes the cursor to the search field, and opens the activity from the details", () => {
    app.isSearching = true;
    answers.get_activity = { id: 30, viewMode: "Cycling", date: time(12, 24), title: "Tour" };
    open();
    expect(app.isSearching).toBe(false);
    const button = element(
      (e) => e.type === Button && [e.props.children].flat().includes("Open activity"),
    );
    press(button.props.onClick as () => void);
    expect(element((e) => e.type === ActivityPage).props.activityId).toBe(30);
  });

  it("opens the activity from its note in the details, too", () => {
    answers.get_activity = { id: 30, viewMode: "Cycling", date: time(12, 24), comment: "Windy." };
    open();
    const note = () =>
      element((e) => e.type === "button" && e.props.title === "Open details").props;
    press(note().onClick as () => void, 2);
    expect(asked("open_activity_window")).toEqual([{ id: 30 }]);
    expect(element((e) => e.type === ActivityPage).props.activityId).toBeNull();
    press(note().onClick as () => void);
    expect(element((e) => e.type === ActivityPage).props.activityId).toBe(30);
  });

  it("says so when the selected one was deleted in another window", () => {
    answers.get_activity = new Error();
    open();
    expect(body()).toContain("|This activity no longer exists.|");
  });

  it("selects an activity by a click on its row, and opens it in a window of its own by two", () => {
    open();
    const row = element((e) => e.type === TableRow && String(e.key) === "7");
    press(row.props.onClick as () => void);
    const table = () => element((e) => e.type === ActivityTable).props;
    expect(table().activeId).toBe(7);
    const opened = () => element((e) => e.type === ActivityPage).props.activityId;
    expect(opened()).toBeNull();
    (row.props.onDoubleClick as () => void)();
    expect(asked("open_activity_window")).toEqual([{ id: 7 }]);
    expect(opened()).toBeNull();
    // The two clicks on the title are counted there, not by the row once more.
    const title = element((e) => e.type === "button" && e.props.title === "No. 7");
    const stopPropagation = vi.fn();
    (title.props.onDoubleClick as (event: object) => void)({ stopPropagation });
    expect(stopPropagation).toHaveBeenCalled();
    // Nor do two clicks on its menu open anything.
    const menus = elements((e) => e.type === TableCell && "onDoubleClick" in e.props);
    (menus[0].props.onDoubleClick as (event: object) => void)({ stopPropagation });
    expect(stopPropagation).toHaveBeenCalledTimes(2);
    press(() => (title.props.onClick as (event: object) => void)({ stopPropagation }), 2);
    expect(asked("open_activity_window")).toHaveLength(2);
    expect(opened()).toBeNull();
  });

  it("forgets the selected one once it is deleted", () => {
    open();
    const table = () => element((e) => e.type === ActivityTable).props;
    for (const deleted of [table, () => element((e) => e.type === ActivityPage).props]) {
      (table().onActivate as Open)(7);
      show();
      (deleted().onDeleted as Open)(8);
      show();
      expect(table().activeId).toBe(7);
      (deleted().onDeleted as Open)(7);
      show();
      // The latest one again.
      expect(table().activeId).toBe(30);
    }
  });

  it("shows and hides the details with the button beside the filter", () => {
    open();
    const toggle = () =>
      element(
        (e) =>
          e.type === "button" &&
          "aria-pressed" in e.props &&
          e.props["aria-label"] === "Toggle details panel",
      ).props;
    expect(toggle()["aria-pressed"]).toBe(true);
    (toggle().onClick as () => void)();
    show();
    expect(toggle()["aria-pressed"]).toBe(false);
    expect(element((e) => e.type === "aside").props.inert).toBe(true);
  });
});

describe("the photos and the records", () => {
  it("open their activity", () => {
    const media = { id: 9, mediaType: "image", filePath: "a.jpg", missing: false };
    answers.recent_photos = [{ activityId: 7, media }];
    answers.top_best_performances = [{ activityId: 8, distance: 5, pace: 4.64, startTime: null }];
    const html = open();
    const opened = () => element((e) => e.type === ActivityPage).props.activityId;
    const photo = element((e) => e.type === "button" && e.props.title === "Open details");
    press(photo.props.onClick as () => void);
    expect(opened()).toBe(7);
    const record = element((e) => e.type === "button" && /4:38 \/km/.test(String(e.props.title)));
    press(record.props.onClick as () => void);
    expect(opened()).toBe(8);
    press(photo.props.onClick as () => void, 2);
    press(record.props.onClick as () => void, 2);
    expect(asked("open_activity_window")).toEqual([{ id: 7 }, { id: 8 }]);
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
    expect(asked("recent_photos").at(-1)).toEqual({
      limit: 24,
      view: "All",
      filter: { maxDate: end },
    });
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

  // Without a browser only the classes can be checked: a padding shows what the clamp hides.
  it("clamp a long comment to four lines, spaced by a margin", () => {
    add(time(12, 24), 8.42, "Running");
    const comment = "One\nTwo\nThree\nFour\nFive\nSix";
    answers.get_activity = { comment };
    open();
    const { props } = element((e) => e.type === "p" && e.props.children === comment);
    const classes = String(props.className).split(" ");
    expect(classes).toEqual(
      expect.arrayContaining(["line-clamp-4", "whitespace-pre-line", "mx-3.5", "mb-2.5"]),
    );
    expect(classes.filter((c) => /^p[tby]?-/.test(c))).toEqual([]);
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
    expect(html).toContain("|No. 1|New|1|Thu, Dec 24 · 7:12 AM · Running|8.42 km|46:18|");
    // Map and two photos; the other five are counted.
    expect(html).toContain("|Through the park|map|+5|Pace|5:30 /km|Elevation|86 m|Heart rate|151|");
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
    expect(html).toContain("|No. 3|1|Tue, Dec 22 · 9:00 AM · Yoga|30:30|");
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
  it("leads to the fitness", () => {
    for (const view of ["Month", "Year"]) {
      open();
      click(view);
      const found = elements((e) => e.type === "button" && e.props.onClick === leads.onHealth);
      expect(found, view).toHaveLength(2);
    }
  });

  it.each([2, 3] as const)("has %i columns in every view", (columns) => {
    add(time(12, 24), 5);
    open(
      <ColumnsContext value={columns}>
        <Page />
      </ColumnsContext>,
    );
    for (const view of ["Month", "Week", "Day", "Year"]) {
      const found = [...click(view).matchAll(/data-columns="(\d)"/g)].map(([, n]) => Number(n));
      expect(found, view).toEqual([columns]);
    }
  });

  it("shows three photos of an activity without a map", () => {
    add(time(12, 24), 5);
    answers.activity_series = [];
    const photo = { mediaType: "image", filePath: "a.jpg", missing: false };
    answers.list_media = [1, 2, 3].map((id) => ({ id, ...photo }));
    expect(open().match(/<img/g)).toHaveLength(3);
    expect(text(show())).not.toContain("|+");
    answers.list_media = [1, 2, 3, 4].map((id) => ({ id, ...photo }));
    expect(show().match(/<img/g)).toHaveLength(3);
    expect(text(show())).toContain("|+1|");
  });
});

describe("the way back to the current period", () => {
  /** What the menu and its shortcut call. */
  const slot: { current: (() => void) | null } = { current: null };
  const openPage = () =>
    open(
      <BackSlotContext value={slot}>
        <Page />
      </BackSlotContext>,
    );
  const offered = () =>
    elements((e) => e.type === Button && String(e.props.title).endsWith("(⌘T)")).map(
      (e) => e.props.title,
    );
  const title = (label: string) => {
    const { props } = element((e) => e.type === Button && e.props.title === `${label} (⌘T)`);
    (props.onClick as () => void)();
    return show();
  };

  it.each([
    ["Day", "Today", "Previous week", "2026-12-17"],
    ["Week", "This week", "Previous week", "2026-12-20"],
    ["Month", "This month", "Previous month", "2026-11-30"],
  ])("%s: is offered only away from it, and brings it back", (view, label, previous, day) => {
    openPage();
    click(view);
    expect(offered()).toEqual([]);
    expect(slot.current).toBeNull();
    click(previous);
    expect(app.shown.day).toBe(day);
    expect(offered()).toEqual([`${label} (⌘T)`]);
    title(label);
    expect(app.shown).toMatchObject({ day: null, picked: null });
    expect(offered()).toEqual([]);
    // The same from the menu.
    click(previous);
    slot.current!();
    show();
    expect(app.shown.day).toBeNull();
    expect(slot.current).toBeNull();
  });

  it("is offered on a later day, too", () => {
    answers.training_sessions_between = [session(1, "2026-12-25", "planned")];
    openPage();
    click("Day");
    pick("Friday");
    expect(offered()).toEqual(["Today (⌘T)"]);
    title("Today");
    expect(app.shown.day).toBeNull();
  });

  it("is not there for a year or the list, which have no such period", () => {
    openPage();
    click("Week");
    click("Previous week");
    for (const view of ["Year", "List"]) {
      click(view);
      expect(offered()).toEqual([]);
      expect(slot.current).toBeNull();
    }
    click("Year");
    click("Previous year");
    expect(offered()).toEqual([]);
  });

  it.each([
    ["de", ["Heute", "Diese Woche", "Dieser Monat"]],
    ["fr", ["Aujourd’hui", "Cette semaine", "Ce mois-ci"]],
  ])("speaks %s", (language, labels) => {
    setLanguage(language);
    for (const [i, kind] of (["day", "week", "month"] as const).entries()) {
      app = { ...app, shown: { kind, day: "2026-10-01", picked: null } };
      openPage();
      expect(offered()).toEqual([`${labels[i]} (⌘T)`]);
    }
    setLanguage("en");
  });
});
