import type { ReactNode } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";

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
vi.mock("@/features/activities/activity-heatmap", nothing("ActivityHeatmap"));
vi.mock("@/features/activities/activity-panel", nothing("ActivityPanel"));
vi.mock("@/features/activities/activity-table", nothing("ActivityTable"));
vi.mock("@/features/compare/activity-picker", nothing("ActivityPicker"));
vi.mock("@/features/dashboard/activity-calendar", nothing("ActivityCalendar"));
vi.mock("@/features/dashboard/activity-feed", nothing("ActivityFeed"));
vi.mock("@/features/dashboard/route-map", nothing("RouteMap"));
vi.mock("@/features/dashboard/side-stats", nothing("SideStats"));
vi.mock("@/features/dashboard/volume-chart", nothing("VolumeChart"));
vi.mock("@/features/detail/activity-detail-dialog", nothing("ActivityDetailDialog"));
vi.mock("react-leaflet", () => ({ MapContainer: () => null, useMap: () => {} }));
vi.mock("leaflet", () => ({ default: {} }));
vi.mock("@/features/detail/basemap", () => ({ Basemap: () => null, MapCredit: () => null }));
vi.mock("@/components/media-lightbox", nothing("MediaLightbox"));
vi.mock("@/features/goals/goal-form-dialog", nothing("GoalFormDialog"));
vi.mock("@/features/segments/segment-detail-dialog", nothing("SegmentDetailDialog"));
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

const { ColumnsContext } = await import("@/hooks/use-frame");
const { PageColumns } = await import("@/components/page");
const { Button } = await import("@/components/ui/button");
const { DialogFrame } = await import("@/components/dialog-frame");
const { ActivitiesPage } = await import("@/features/activities/activities-page");
const { FilterDialog } = await import("@/features/activities/filter-dialog");
const { KeyFigures } = await import("@/features/compare/compare-figures");
const { DailyValuesPage } = await import("@/features/daily-values/daily-values-page");
const { DashboardPage } = await import("@/features/dashboard/dashboard-page");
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
    const none = () => {};
    backend.data = { goals: [goal], routeSegments: [segment] };
    const pages = {
      dashboard: <DashboardPage onHealth={none} onGoals={none} onTraining={none} />,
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

describe("the daily values page", () => {
  const onConnect = vi.fn();
  const text = (days: number | null, isPaired: boolean | undefined) => {
    backend.data.dailyValues =
      days === null ? undefined : { days, asOf: days ? 1_790_000_000 : null };
    return show(<DailyValuesPage isPaired={isPaired} onConnect={onConnect} />);
  };
  const buttons = () => elements((e) => e.type === Button);

  it("offers to pair an iPhone while there is none", () => {
    const html = text(0, false);
    expect(html).toContain("No daily values yet");
    expect(html).toContain("Pair it in the same Wi-Fi.");
    (element((e) => e.type === Button).props.onClick as () => void)();
    expect(onConnect).toHaveBeenCalledOnce();
  });

  it("tells where to switch them on once an iPhone is paired", () => {
    const html = text(0, true);
    expect(html).toContain("No daily values yet");
    expect(html).toContain("You can switch them on");
    expect(buttons()).toEqual([]);
  });

  it.each([true, false])("tells what is stored, with an iPhone paired: %s", (isPaired) => {
    const html = text(12, isPaired);
    expect(html).toContain("Daily values from the iPhone");
    expect(html).toContain("12 days, as of");
    expect(buttons()).toEqual([]);
  });

  it("claims nothing before it is known", () => {
    expect(text(0, undefined)).not.toContain("daily values yet");
    expect(text(null, false)).not.toContain("daily values yet");
  });
});

describe("the details beside the list", () => {
  const panel = (open: boolean, floats: boolean) => {
    show(
      <ActivitiesPage
        view="All"
        searchOpen={false}
        onSearchOpenChange={() => {}}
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

  it("switch between the ranges of the daily values", () => {
    show(<DailyValuesPage isPaired onConnect={() => {}} />);
    choose("Week");
    expect(button("Day").props["aria-pressed"]).toBe(false);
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

describe("the former start page", () => {
  it("keeps the figures in view beside the feed, in a column of their own", () => {
    const figures = (columns: 2 | 3) => {
      close();
      return show(
        <ColumnsContext value={columns}>
          <DashboardPage onHealth={() => {}} onGoals={() => {}} onTraining={() => {}} />
        </ColumnsContext>,
      );
    };
    expect(figures(3)).toContain("sticky");
    expect(figures(2)).not.toContain("sticky");
  });

  it("leads from a figure to the page with more", () => {
    const onHealth = vi.fn();
    const day = { day: "2026-12-24", fitness: 40, fatigue: 30, form: 10 };
    backend.data = { health: { fitness: [day], fitnessPeak: day }, goals: [] };
    show(<DashboardPage onHealth={onHealth} onGoals={() => {}} onTraining={() => {}} />);
    const figures = elements((e) => e.type === "button" && e.props.onClick === onHealth);
    figures.forEach((e) => (e.props.onClick as () => void)());
    expect(onHealth).toHaveBeenCalledTimes(2);
  });
});

describe("the filter", () => {
  it("applies on submit, and closes", () => {
    const onApply = vi.fn();
    const onOpenChange = vi.fn();
    const filter = { minDistance: 5, searchText: "park" };
    show(<FilterDialog open onOpenChange={onOpenChange} filter={filter} onApply={onApply} />);
    const { onSubmit, onClose } = element((e) => e.type === DialogFrame).props;
    (onClose as () => void)();
    expect(onApply).not.toHaveBeenCalled();
    expect(onOpenChange).toHaveBeenLastCalledWith(false);
    onOpenChange.mockClear();
    (onSubmit as () => void)();
    expect(onApply.mock.calls[0][0]).toMatchObject(filter);
    expect(onOpenChange).toHaveBeenLastCalledWith(false);
  });
});
