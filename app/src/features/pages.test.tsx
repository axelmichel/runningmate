import type { ReactNode } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { close, element, elements, openWindow, show } from "@/test/app-window";

const backend = vi.hoisted(() => ({
  /** Answers by the first part of the query's key. */
  data: {} as Record<string, unknown>,
  keys: [] as unknown[][],
  invoke: vi.fn(() => Promise.resolve()),
}));
vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("@tauri-apps/api/core", () => ({
  invoke: backend.invoke,
  convertFileSrc: (path: string) => path,
}));
vi.mock("@tanstack/react-query", () => ({
  keepPreviousData: null,
  useQueryClient: () => ({ invalidateQueries: () => Promise.resolve() }),
  useMutation: ({ mutationFn }: { mutationFn: (value: unknown) => unknown }) => ({
    mutate: (value: unknown) => void mutationFn(value),
    isPending: false,
  }),
  useQuery: ({ queryKey }: { queryKey: string[] }) => {
    backend.keys.push(queryKey);
    return { data: backend.data[queryKey[0]] };
  },
}));
// What fills the pages needs a browser or data of its own.
const nothing = vi.hoisted(() => (name: string) => () => ({ [name]: () => null }));
vi.mock("@/features/activities/activity-panel", nothing("ActivityPanel"));
vi.mock("@/features/activities/activity-table", nothing("ActivityTable"));
vi.mock("@/features/compare/activity-picker", nothing("ActivityPicker"));
vi.mock("@/features/dashboard/route-map", nothing("RouteMap"));
vi.mock("@/features/detail/activity-page", nothing("ActivityPage"));
vi.mock("react-leaflet", () => ({ MapContainer: () => null, useMap: () => {} }));
vi.mock("leaflet", () => ({ default: {} }));
vi.mock("@/features/detail/basemap", () => ({ Basemap: () => null, MapCredit: () => null }));
vi.mock("@/components/media-lightbox", nothing("MediaLightbox"));
vi.mock("@/features/goals/goal-form-dialog", nothing("GoalFormDialog"));
vi.mock("@/features/segments/segment-detail-dialog", nothing("SegmentDetailDialog"));
vi.mock("@/features/compare/compare-charts", () => {
  const chart = () => () => null;
  return { OverlayCharts: chart(), RaceChart: chart(), SplitsChart: chart() };
});
vi.mock("@/features/compare/use-compare-data", () => ({ useCompareData: () => [run(1), run(2)] }));
vi.mock("@/features/segments/segment-highlights", nothing("SegmentHighlights"));
vi.mock("@/features/training/coach-note", nothing("CoachNote"));
vi.mock("@/features/training/plan-wizard-dialog", nothing("PlanWizardDialog"));
vi.mock("@/features/training/session-dialog", nothing("SessionDialog"));
vi.mock("@/features/dashboard/use-today", () => ({ useToday: () => new Date(2026, 11, 24) }));
vi.mock("@/features/goals/use-goals", () => ({
  useGoalProgress: () => ({ data: backend.data.goals }),
}));

vi.mock("@/features/training/use-training", () => ({
  useTrainingPlans: () => ({ data: [plan.summary] }),
  useTrainingPlan: () => ({ data: plan }),
  useTrainingSessions: () => ({ data: [] }),
}));

const { MediaLightbox } = await import("@/components/media-lightbox");
const { OverlayCharts, RaceChart, SplitsChart } = await import("@/features/compare/compare-charts");
const { ComparePage } = await import("@/features/compare/compare-page");
const { ActivityPage } = await import("@/features/detail/activity-page");
const { SegmentDetailDialog } = await import("@/features/segments/segment-detail-dialog");
const { ColumnsContext } = await import("@/hooks/use-frame");
const { PageColumns } = await import("@/components/page");
const { Choices } = await import("@/components/choice");
const { Button } = await import("@/components/ui/button");
const { DialogFrame } = await import("@/components/dialog-frame");
const { ActivityList } = await import("@/features/activities/activity-list");
const { FilterDialog } = await import("@/features/activities/filter-dialog");
const { KeyFigures } = await import("@/features/compare/compare-figures");
const { GalleryPage } = await import("@/features/gallery/gallery-page");
const { GoalsPage } = await import("@/features/goals/goals-page");
const { HealthPage } = await import("@/features/health/health-page");
const { RouteHeatmapPage } = await import("@/features/route-heatmap/route-heatmap-page");
const { SegmentsPage } = await import("@/features/segments/segments-page");
const { TrainingPage } = await import("@/features/training/training-page");

const segment = {
  id: 1,
  title: "Hill",
  view: "Running",
  distance: 500,
  avgGrade: 4,
  elevationGain: 20,
  tries: 1,
  points: [],
};
const goal = {
  goal: {
    id: 1,
    name: "Weekly distance",
    view: "Running",
    spec: { metric: "distance", target: 10, perActivity: false, period: "week", days: null },
    start: "2026-01-01",
    end: null,
    archived: false,
    created: 0,
  },
  status: "active",
  current: { start: 1, end: 2, value: 5, activities: 1, achievedAt: null },
  history: [],
  achieved: 0,
  windows: 0,
  streak: 0,
  hits: 0,
  lastHit: null,
  bestDuration: null,
};
const plan = {
  summary: {
    plan: {
      id: 1,
      name: "Race",
      target: "race",
      distance: 10,
      targetTime: 3000,
      start: "2026-11-30",
      end: "2026-12-06",
      weeks: 1,
      archived: false,
    },
    status: "active",
    sessions: 0,
    trained: 0,
    done: 0,
    missed: 0,
    plannedKm: 0,
    doneKm: 0,
  },
  sessions: [],
  weeks: [{ week: 0, start: "2026-11-30", phase: "base", plannedKm: 0, doneKm: 0 }],
  paces: null,
  goal: null,
};
const run = (id: number) => ({
  id,
  key: `run${id}`,
  color: "red",
  label: "Run",
  view: "Running",
  missing: false,
  stretch: null,
  detail: { distance: 5, duration: 1500, avgHeartRate: 140, elevationGain: 10 },
});

const columnsOf = (page: ReactNode, columns: 2 | 3) => {
  close();
  const html = show(<ColumnsContext value={columns}>{page}</ColumnsContext>);
  return [...html.matchAll(/data-columns="(\d)"/g)].map(([, found]) => Number(found));
};

beforeEach(() => {
  close();
  vi.clearAllMocks();
  backend.data = {};
});

describe("the columns of the frame", () => {
  it.each([2, 3] as const)("are %i on the pages", (columns) => {
    backend.data = { goals: [goal], routeSegments: [segment] };
    const pages = {
      goals: <GoalsPage />,
      training: <TrainingPage />,
      routes: <SegmentsPage />,
      fitness: <HealthPage />,
      compare: <KeyFigures entries={[run(1), run(2)] as never} stretched={false} />,
    };
    for (const [name, page] of Object.entries(pages)) {
      expect(columnsOf(page, columns), name).toEqual([columns]);
    }
  });

  it("puts the third below the first, or below the second", () => {
    const parts = { first: "a", second: "b", third: "c" };
    const classes = (columns: 2 | 3, thirdUnder?: "second") => {
      show(
        <ColumnsContext value={columns}>
          <PageColumns {...parts} thirdUnder={thirdUnder} />
        </ColumnsContext>,
      );
      return ["a", "b", "c"].map((text) => {
        const { className } = element((e) => e.type === "div" && e.props.children === text).props;
        return (className as string).split(" ").filter((name) => /^(row|col)-/.test(name));
      });
    };
    expect(classes(3)).toEqual([[], [], []]);
    // The one it doesn't go under takes both rows, and the third the free place.
    expect(classes(2)).toEqual([[], ["row-span-2"], []]);
    expect(classes(2, "second")).toEqual([["row-span-2"], [], ["col-start-2"]]);
  });
});

describe("the details beside the list", () => {
  const panel = (open: boolean, floats: boolean) => {
    show(
      <ActivityList
        view="All"
        filter={{}}
        onFilterChange={() => {}}
        isSearching={false}
        onSearched={() => {}}
        details={{ open, floats, setOpen: () => {} }}
      />,
    );
    const { className, inert } = element((e) => e.type === "aside").props;
    return { classes: (className as string).split(" "), inert };
  };

  it("take room there, or lie over the list", () => {
    expect(panel(true, false).classes).toContain("w-[382px]");
    expect(panel(true, false).classes).not.toContain("absolute");
    expect(panel(true, true).classes).toContain("absolute");
    expect(panel(false, false).classes).toContain("w-0");
  });

  it("can't be reached with the keyboard while they are closed", () => {
    expect([panel(true, false).inert, panel(false, false).inert]).toEqual([false, true]);
  });
});

describe("a training plan", () => {
  it("is renamed in a dialog", () => {
    const dialog = () => elements((e) => e.type === DialogFrame);
    const rename = () => {
      const { onClick } = element((e) => e.type === Button && e.props.title === "Rename").props;
      (onClick as () => void)();
      show();
    };
    show(<TrainingPage />);
    expect(dialog()).toEqual([]);
    rename();
    (dialog()[0].props.onClose as () => void)();
    show();
    expect(dialog()).toEqual([]);
    expect(backend.invoke).not.toHaveBeenCalled();
    rename();
    (dialog()[0].props.onSubmit as () => void)();
    const plan = { id: 1, name: "Race" };
    expect(backend.invoke).toHaveBeenCalledExactlyOnceWith("rename_training_plan", plan);
  });
});

describe("an activity on a page", () => {
  beforeEach(() => void vi.useFakeTimers());
  afterEach(() => void vi.useRealTimers());

  const opened = () => element((e) => e.type === ActivityPage).props.activityId;
  const windows = () =>
    (backend.invoke.mock.calls as unknown[][]).filter(([name]) => name === "open_activity_window");
  const wait = () => {
    vi.advanceTimersByTime(300);
    return show();
  };
  /** Two clicks open activity `id` in a window of its own, one in this window. */
  const opens = (id: number, press: () => void) => {
    press();
    press();
    wait();
    expect(opened()).toBeNull();
    expect(windows()).toEqual([["open_activity_window", { id }]]);
    press();
    wait();
    expect(opened()).toBe(id);
    expect(windows()).toHaveLength(1);
    (element((e) => e.type === ActivityPage).props.onClose as () => void)();
    show();
    expect(opened()).toBeNull();
    backend.invoke.mockClear();
  };
  const button = (index = 0) => {
    const { onClick } = elements((e) => e.type === "button" && e.props.title === "Open details")[
      index
    ].props;
    return onClick as () => void;
  };
  const open = (type: unknown, name = "onOpen") =>
    element((e) => e.type === type).props[name] as (id: number) => void;

  it("opens from a goal it reached", () => {
    backend.data = { goals: [{ ...goal, lastHit: { id: 7, title: "Tour", date: 1 } }] };
    show(<GoalsPage />);
    opens(7, () => button()());
  });

  it("opens from the session it did", () => {
    const session = { id: 1, date: "2026-12-02", kind: "easy", distance: 5, skipped: false };
    const check = { verdict: "done" };
    const status = { session, check, run: { id: 7, distance: 5, duration: 1500 } };
    const { sessions } = plan;
    plan.sessions = [status] as never[];
    show(<TrainingPage />);
    opens(7, () => button()());
    plan.sessions = sessions;
  });

  it("opens from a segment, whose window is back after it", () => {
    backend.data = { routeSegments: [segment] };
    show(<SegmentsPage />);
    const dialog = () => element((e) => e.type === SegmentDetailDialog).props;
    (
      element((e) => "segments" in e.props && "onOpen" in e.props).props.onOpen as (
        n: number,
      ) => void
    )(1);
    show();
    expect(dialog().segmentId).toBe(1);
    opens(7, () => open(SegmentDetailDialog, "onOpenActivity")(7));
    open(SegmentDetailDialog, "onOpenActivity")(7);
    wait();
    expect(dialog().segmentId).toBeNull();
    open(ActivityPage, "onClose")(7);
    show();
    expect(dialog().segmentId).toBe(1);
  });

  it("opens from the comparison and its charts", () => {
    const items = [1, 2].map((id, slot) => ({ id, slot }));
    show(<ComparePage selection={{ items, segment: null }} onSelectionChange={() => {}} />);
    opens(2, () => button(1)());
    // From its menu at once, where a second click means nothing.
    const entry = elements(
      (e) => e.props.children === "Open details" && typeof e.props.onSelect === "function",
    )[1];
    (entry.props.onSelect as () => void)();
    show();
    expect(opened()).toBe(2);
    open(ActivityPage, "onClose")(2);
    show();
    for (const chart of [OverlayCharts, RaceChart, SplitsChart]) opens(2, () => open(chart)(2));
  });

  it("opens from the gallery and its photos", () => {
    openWindow(1440, { "runningmate-gallery-layout": "activities" });
    const media = { id: 1, mediaType: "image", filePath: "a.jpg", linked: false, missing: false };
    const item = { activityTitle: "Tour", activityDate: 1, viewMode: "Running", media };
    backend.data = { gallery: [{ activityId: 7, ...item }] };
    show(<GalleryPage />);
    opens(7, () => button()());
    const lightbox = () => element((e) => e.type === MediaLightbox).props;
    (lightbox().onIndexChange as (index: number) => void)(0);
    show();
    const press = () => open(MediaLightbox, "onOpenActivity")(7);
    press();
    press();
    wait();
    expect(lightbox().index).toBe(0);
    backend.invoke.mockClear();
    opens(7, press);
    // Not over the activity.
    expect(lightbox().index).toBeNull();
    vi.unstubAllGlobals();
  });
});

describe("the choices on the pages", () => {
  const button = (label: string) =>
    element((e) => e.type === "button" && [e.props.children].flat().includes(label));
  /** Clicks it, and returns the page after it with what it asked for. */
  const choose = (label: string) => {
    (button(label).props.onClick as () => void)();
    backend.keys = [];
    const html = show();
    expect(button(label).props["aria-pressed"]).toBe(true);
    return { html, keys: backend.keys };
  };

  it("narrow the goals down to a sport", () => {
    backend.data = { goals: [goal] };
    expect(show(<GoalsPage />)).toContain("Weekly distance");
    expect(choose("Rides").html).not.toContain("Weekly distance");
  });

  it("narrow the routes down to a sport", () => {
    show(<SegmentsPage />);
    expect(choose("Rides").keys).toContainEqual(["routeSegments", "Cycling", ""]);
  });

  it("narrow the heatmap down to a sport", () => {
    vi.stubGlobal("document", { documentElement: { classList: { contains: () => false } } });
    show(<RouteHeatmapPage />);
    expect(choose("Rides").keys[0].slice(0, 3)).toEqual(["activities", "routeHeatmap", "Cycling"]);
    vi.unstubAllGlobals();
  });

  it("set the period of the fitness", () => {
    show(<HealthPage />);
    const before = backend.keys.at(-1)!;
    const [after] = choose("1 year").keys;
    expect(after[1]).toBeLessThan(before[1] as number);
    expect(after[2]).toBe(before[2]);
  });

  it("narrow the gallery down and keep how it is laid out", () => {
    const { storage } = openWindow(1440);
    const item = (viewMode: string) => ({
      activityId: 1,
      activityTitle: "Tour",
      activityDate: 1,
      viewMode,
      media: { id: 1, mediaType: "image", filePath: "a.jpg", linked: false, missing: false },
    });
    backend.data = { gallery: [item("Running"), item("Cycling")] };
    expect(show(<GalleryPage />)).toContain("2 photos and videos");
    expect(choose("Rides").html).toContain("1 photo");
    choose("By activity");
    expect(storage.get("runningmate-gallery-layout")).toBe("activities");
    vi.unstubAllGlobals();
  });
});

describe("the filter", () => {
  const apply = vi.fn();
  const onOpenChange = vi.fn();
  const filter = { minDistance: 5, searchText: "park" };
  const open = (own: object = filter) =>
    show(
      <FilterDialog
        open
        onOpenChange={onOpenChange}
        view="Cycling"
        today="2026-12-24"
        filter={own}
        onApply={apply}
      />,
    );
  const frame = () => element((e) => e.type === DialogFrame).props;
  const click = (label: string) => {
    const found = element(
      (e) => (e.type === "button" || e.type === Button) && e.props.children === label,
    );
    (found.props.onClick as () => void)();
    return show();
  };
  const periods = () => element((e) => e.type === Choices).props;
  const submit = () =>
    element((e) => e.type === Button && e.props.type === "submit").props.children;
  const applied = () => {
    (frame().onSubmit as () => void)();
    return apply.mock.lastCall![0];
  };

  it("applies on submit, and closes", () => {
    open();
    (frame().onClose as () => void)();
    expect(apply).not.toHaveBeenCalled();
    expect(onOpenChange).toHaveBeenLastCalledWith(false);
    onOpenChange.mockClear();
    expect(applied()).toEqual(filter);
    expect(onOpenChange).toHaveBeenLastCalledWith(false);
  });

  it("takes the days of a period clicked, until they are changed", () => {
    open();
    (periods().onChange as (period: string) => void)("lastYear");
    show();
    expect(periods().value).toBe("lastYear");
    const { minDate, maxDate, ...rest } = applied();
    expect(rest).toEqual(filter);
    expect(new Date(minDate * 1000)).toEqual(new Date(2025, 0, 1));
    expect(new Date(maxDate * 1000)).toEqual(new Date(2025, 11, 31, 23, 59, 59));
    const { onChange } = element((e) => e.props.id === "maxDate" && !!e.props.onChange).props;
    (onChange as (event: object) => void)({ target: { value: "2025-06-30" } });
    show();
    expect(periods().value).toBeNull();
  });

  it.each([
    [undefined, "Show activities"],
    [0, "Show 0 activities"],
    [1, "Show 1 activity"],
    [15, "Show 15 activities"],
  ])("with %s hits says so in the button", (count, text) => {
    backend.data.activities = count === undefined ? undefined : { count };
    open();
    expect(submit()).toBe(text);
  });

  it("counts what is chosen, of the sport shown", () => {
    backend.keys = [];
    open();
    expect(backend.keys).toContainEqual(["activities", "summary", "Cycling", filter]);
  });

  it("counts what the fields say, before it applies", () => {
    open();
    const { onChange } = element((e) => e.props.id === "minDistance" && !!e.props.onChange).props;
    (onChange as (event: object) => void)({ target: { value: "8" } });
    backend.keys = [];
    show();
    const chosen = { searchText: "park", minDistance: 8 };
    expect(backend.keys).toContainEqual(["activities", "summary", "Cycling", chosen]);
  });

  it("clears its fields, but not the search beside it", () => {
    open();
    click("Reset");
    expect(applied()).toEqual({ searchText: "park" });
  });
});
