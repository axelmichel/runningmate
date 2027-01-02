import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { DailyValuesInfo } from "@/bindings/DailyValuesInfo";
import type { ImportSummary } from "@/bindings/ImportSummary";
import type { IphoneStatus } from "@/bindings/IphoneStatus";
import type { useOpenCompare } from "@/features/compare/compare-context";
import type { ActivitySlot } from "@/features/detail/activity-slot";
import { GuardContext } from "@/features/detail/use-unsaved-guard";
import type { ImportRuns } from "@/features/import/use-import-runs";
import i18n, { setLanguage } from "@/i18n";
import { close, element, elements, openWindow, show } from "@/test/app-window";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
const backend = vi.hoisted(() => ({
  listeners: {} as Record<string, (event: object) => void>,
  settings: { layout: "light", language: "en", keep_in_sync: false },
  commands: [] as string[],
  setTheme: vi.fn(),
}));
vi.mock("@tauri-apps/api/event", () => ({
  listen: async (name: string, callback: (event: object) => void) => {
    backend.listeners[name] = callback;
    return () => {};
  },
}));
vi.mock("@tauri-apps/api/core", () => ({
  invoke: (command: string) => {
    backend.commands.push(command);
    return command === "get_settings" ? Promise.resolve(backend.settings) : new Promise(() => {});
  },
}));
vi.mock("@/hooks/use-theme", () => ({ useTheme: () => ({ setTheme: backend.setTheme }) }));

/** What the pages get to show an activity over them. */
const over = vi.hoisted(
  () =>
    ({}) as {
      props: object;
      slot: ActivitySlot;
      compare: ReturnType<typeof useOpenCompare>;
      back: { current: (() => void) | null };
      imports: ImportRuns;
    },
);

// The pages only tell which one is shown, and in how many columns.
const page = vi.hoisted(() => (name: string) => async () => {
  const { useColumns } = await import("@/hooks/use-frame");
  const { createElement } = await import("react");
  const { ActivitySlotContext } = await import("@/features/detail/activity-slot");
  const { OpenCompareContext } = await import("@/features/compare/compare-context");
  const { useContext } = await import("react");
  const { BackSlotContext } = await import("@/components/back-slot");
  const { useImportRuns } = await import("@/features/import/use-import-runs");
  const Page = (props: object) => {
    over.props = props;
    over.slot = useContext(ActivitySlotContext);
    over.compare = useContext(OpenCompareContext);
    over.back = useContext(BackSlotContext)!;
    over.imports = useImportRuns();
    return createElement("main", null, `${name}, ${useColumns()} columns`);
  };
  return { [`${name}Page`]: Page };
});
vi.mock("@/features/calendar/calendar-page", page("Calendar"));
vi.mock("@/features/compare/compare-page", page("Compare"));
vi.mock("@/features/connectors/connections-page", page("Connections"));
vi.mock("@/features/daily-values/daily-values-page", page("DailyValues"));
vi.mock("@/features/gallery/gallery-page", page("Gallery"));
vi.mock("@/features/goals/goals-page", page("Goals"));
vi.mock("@/features/health/health-page", page("Health"));
vi.mock("@/features/route-heatmap/route-heatmap-page", page("RouteHeatmap"));
vi.mock("@/features/segments/segments-page", page("Segments"));
vi.mock("@/features/settings/settings-page", page("Settings"));
vi.mock("@/features/training/training-page", page("Training"));
// Rendered at once: the pages the app loads when first shown are the ones above.
vi.mock("@/lazy-pages", async () => ({
  ...(await import("@/features/compare/compare-page")),
  ...(await import("@/features/connectors/connections-page")),
  ...(await import("@/features/daily-values/daily-values-page")),
  ...(await import("@/features/gallery/gallery-page")),
  ...(await import("@/features/goals/goals-page")),
  ...(await import("@/features/health/health-page")),
  ...(await import("@/features/route-heatmap/route-heatmap-page")),
  ...(await import("@/features/segments/segments-page")),
  ...(await import("@/features/settings/settings-page")),
  ...(await import("@/features/training/training-page")),
}));
vi.mock("@/features/about-dialog", () => ({ AboutDialog: () => null }));

const { default: App } = await import("./App");
const { HeadSlotContext } = await import("@/components/head-slot");
const { SidebarMenuButton, SidebarTrigger } = await import("@/components/ui/sidebar");
const { TooltipProvider } = await import("@/components/ui/tooltip");
const { AboutDialog } = await import("@/features/about-dialog");
const { CalendarPage } = await import("@/features/calendar/calendar-page");
const { DailyValuesPage } = await import("@/features/daily-values/daily-values-page");

let queries: QueryClient;
/** What unsaved changes hold back, while there are any. */
let held: (() => void)[] | null = null;
const guard = {
  register: () => {},
  guard: (action: () => void) => void (held ? held.push(action) : action()),
  asking: false,
};

const paired = (
  lastSync: number | null,
  lastError: IphoneStatus["lastError"] = null,
): IphoneStatus => ({
  on: true,
  paired: { name: "iPhone", pairedAt: 1, lastSync },
  connected: false,
  syncWanted: false,
  request: null,
  failure: null,
  lastError,
  syncing: null,
  lastResult: null,
});

/** A sync just now that failed at the goals. */
const failed = () => {
  const time = Math.floor(Date.now() / 1000);
  const error = { path: "GET /v1/goals", status: 500, message: "disk full", time };
  return paired(time, { step: "goals", ...error });
};
const FAILED = "Sync failed at goals: disk full · just now";

function start(
  width: number,
  stored: Record<string, string> = {},
  status = paired(null),
  dailyValues: DailyValuesInfo = { days: 0, asOf: null, last: null, hasValues: false },
) {
  close();
  const window = openWindow(width, stored);
  const client = new QueryClient({ defaultOptions: { queries: { gcTime: Infinity } } });
  client.setQueryData(["iphone"], status);
  client.setQueryData(["dailyValues"], dailyValues);
  client.setQueryData(["appInfo"], { dataDir: "/data" });
  queries = client;
  show(
    <QueryClientProvider client={client}>
      <TooltipProvider>
        <GuardContext value={guard}>
          <App />
        </GuardContext>
      </TooltipProvider>
    </QueryClientProvider>,
  );
  return window;
}

type Click = { onClick: () => void };
const click = ({ props }: { props: object }) => {
  (props as Click).onClick();
  return show();
};
const entry = (label: string) =>
  element((e) => {
    if (e.type !== SidebarMenuButton) return false;
    const [, name] = e.props.children as unknown as [unknown, { props: { children: string } }];
    return name.props.children === label;
  });
const syncEntry = () => element((e) => e.props["data-slot"] === "sync-state");
const button = (label: string) =>
  element((e) => e.type === "button" && e.props["aria-label"] === label);
const menu = (id: string) => {
  backend.listeners.menu({ payload: id });
  return show();
};
const calendar = () => element((e) => e.type === CalendarPage).props;
/** Does what the page of the activities does with one of its properties. */
const act = (prop: string, ...value: unknown[]) => {
  (calendar()[prop] as (...value: unknown[]) => void)(...value);
  return show();
};
const title = () => /<h1[^>]*>([^<]*)/.exec(show())![1];
const shown = () => /<main>(\w+), (\d) columns/.exec(show())!.slice(1);
const sidebar = () => {
  const html = show();
  const floats = html.includes('data-slot="sidebar-backdrop"');
  return `${/data-state="(expanded|collapsed)"/.exec(html)![1]}${floats ? ", over the content" : ""}`;
};
const trigger = () => element((e) => e.type === SidebarTrigger).props;
/** Opens the collapsed sidebar. */
const toggle = () => {
  expect(trigger()["aria-expanded"]).toBe(false);
  // The button does what ⌘B does; its click handler sits in the shadcn part.
  return press("b", { metaKey: true });
};
let press: ReturnType<typeof openWindow>["press"];
const isOpen = (dialog: unknown) => element((e) => e.type === dialog).props.open;

beforeEach(() => {
  held = null;
  press = start(1440).press;
});

const PAGES = [
  // entry and title, menu item, page
  ["Activities", "calendar", "Calendar"],
  ["Daily values", "daily-values", "DailyValues"],
  ["Connections", "sync", "Connections"],
  ["Goals", "goals", "Goals"],
  ["Training", "training", "Training"],
  ["Routes", "segments", "Segments"],
  ["Fitness", "health", "Health"],
  ["Heatmap", "heatmap", "RouteHeatmap"],
  ["Gallery", "gallery", "Gallery"],
  ["Compare", "compare", "Compare"],
  ["Settings", "settings", "Settings"],
];

describe("every page", () => {
  it.each(PAGES)("%s opens from the sidebar", (label, id, name) => {
    menu(id === "goals" ? "training" : "goals");
    click(entry(label));
    expect(shown()[0]).toBe(name);
    expect(title()).toBe(label);
    const active = elements((e) => e.type === SidebarMenuButton && e.props.isActive);
    expect(active).toHaveLength(1);
    expect(entry(label).props["aria-current"]).toBe("page");
  });

  it.each(PAGES)("%s opens from the menu and by its shortcut", (label, id, name) => {
    menu(id === "goals" ? "training" : "goals");
    menu(id);
    expect(shown()[0]).toBe(name);
    expect(title()).toBe(label);
  });

  it.each([
    [1440, "3"],
    [960, "2"],
  ])("knows at %i px that it has %s columns", (width, columns) => {
    start(width);
    for (const [, id] of PAGES) {
      menu(id);
      expect(shown()[1]).toBe(columns);
    }
  });

  it("opens from the start page", () => {
    expect(shown()[0]).toBe("Calendar");
    for (const [prop, name] of [
      ["onHealth", "Health"],
      ["onGoals", "Goals"],
      ["onTraining", "Training"],
    ]) {
      menu("calendar");
      act(prop);
      expect(shown()[0]).toBe(name);
    }
  });

  it("has one entry, with nothing below it", () => {
    for (const label of ["Dashboard", "Runs", "Rides", "Walks"]) {
      expect(elements((e) => e.props["aria-label"] === label)).toEqual([]);
    }
  });

  it("of the activities keeps what it shows", () => {
    expect(calendar()).toMatchObject({
      shown: { kind: "month", day: null, picked: null },
      isList: false,
      view: "All",
      filter: {},
      dataDir: "/data",
    });
    const kept = {
      shown: { kind: "year", day: "2025-12-20", picked: null },
      view: "Cycling",
      filter: { minDistance: 5 },
    };
    act("onShownChange", kept.shown);
    act("onViewChange", kept.view);
    act("onFilterChange", kept.filter);
    act("onListChange", true);
    expect(calendar()).toMatchObject({ ...kept, isList: true });
    menu("goals");
    menu("calendar");
    // Its entry leads back from the list to the year shown before.
    expect(calendar()).toMatchObject({ ...kept, isList: false });
  });
});

describe("an activity over the page", () => {
  const closeIt = vi.fn();
  const openOne = () => {
    closeIt.mockClear();
    over.slot.onOpened(closeIt);
  };
  const ways: [string, () => unknown][] = [
    ["the entry of the page itself", () => click(entry("Activities"))],
    ["another entry", () => click(entry("Goals"))],
    ["the search", () => menu("search")],
    ["the settings", () => menu("user")],
    ["the state of the sync", () => click(syncEntry())],
    ["the comparison", () => over.compare!({ items: [], segment: null })],
  ];

  it.each(ways)("is closed by %s", (_, go) => {
    openOne();
    go();
    expect(closeIt).toHaveBeenCalledOnce();
  });

  it.each(ways)("is left by %s only after asking about unsaved changes", (_, go) => {
    openOne();
    held = [];
    go();
    show();
    expect(closeIt).not.toHaveBeenCalled();
    expect(shown()[0]).toBe("Calendar");
    expect(calendar().isList).toBe(false);
    held[0]();
    expect(closeIt).toHaveBeenCalledOnce();
  });

  it("stays below the about window", () => {
    openOne();
    held = [];
    menu("about");
    expect(isOpen(AboutDialog)).toBe(true);
    expect(closeIt).not.toHaveBeenCalled();
    expect(held).toEqual([]);
  });

  it("takes what is to be compared along", () => {
    const selection = { items: [{ id: 7, slot: 0 }], segment: null };
    over.compare!(selection);
    show();
    expect(over.props).toMatchObject({ selection });
  });

  it("has its place beside the page", () => {
    const place = {} as HTMLElement;
    const { ref } = element(
      (e) => e.type === "div" && e.props.ref && e.props.className !== "contents",
    ).props;
    (ref as (element: HTMLElement) => void)(place);
    show();
    expect(over.slot.element).toBe(place);
  });

  it("isn't closed once it is gone", () => {
    openOne();
    over.slot.onOpened(null);
    click(entry("Goals"));
    expect(closeIt).not.toHaveBeenCalled();
  });

  it("hides the page below it, whose maps would show through", () => {
    expect(show()).toContain("group-has-data-[slot=activity-page]/inset:invisible");
  });
});

describe("what the backend tells", () => {
  const known = (key: unknown[]) => {
    queries.setQueryData(key, []);
    return () => queries.getQueryState(key)?.isInvalidated;
  };

  it("loads again what was fetched, found or fixed in the background", () => {
    const others = [known(["weather", 2]), known(["aiSummary", 2]), known(["series", 2])];
    const fetched = [known(["weather", 1]), known(["aiSummary", 1])];
    backend.listeners["activity://updated"]({ payload: 1 });
    expect(fetched.map((isStale) => isStale())).toEqual([true, true]);
    const track = known(["series", 1]);
    backend.listeners["track://changed"]({ payload: 1 });
    expect(track()).toBe(true);
    const passes = known(["segmentEfforts", 1]);
    backend.listeners["segments://updated"]({ payload: 1 });
    expect(passes()).toBe(true);
    expect(others.map((isStale) => isStale())).toEqual([false, false, false]);
  });

  it("goes by settings changed in another window", async () => {
    const settings = known(["settings"]);
    await vi.waitFor(() => expect(backend.setTheme).toHaveBeenLastCalledWith("light"));
    backend.settings = { layout: "dark", language: "de", keep_in_sync: false };
    backend.listeners["settings://changed"]({});
    expect(settings()).toBe(true);
    await vi.waitFor(() => expect(backend.setTheme).toHaveBeenLastCalledWith("dark"));
    await vi.waitFor(() => expect(i18n.language).toBe("de"));
    setLanguage("en");
    backend.settings = { layout: "light", language: "en", keep_in_sync: false };
  });
});

describe("what is no page", () => {
  it("goes back to the current period from the menu, unless an activity lies over it", () => {
    const back = vi.fn();
    // Without anything to go back to, nothing happens.
    menu("current-period");
    expect(shown()[0]).toBe("Calendar");
    over.back.current = back;
    menu("current-period");
    expect(back).toHaveBeenCalledOnce();
    expect(shown()[0]).toBe("Calendar");
    over.slot.onOpened(() => {});
    menu("current-period");
    expect(back).toHaveBeenCalledOnce();
    over.slot.onOpened(null);
    menu("current-period");
    expect(back).toHaveBeenCalledTimes(2);
  });

  it("opens the list for the search, with the cursor in the field, from everywhere", () => {
    const state = () => [calendar().isList, calendar().isSearching];
    expect(state()).toEqual([false, false]);
    for (const search of [() => click(entry("Search")), () => menu("search")]) {
      for (const from of ["calendar", "goals"]) {
        menu(from);
        search();
        expect(state()).toEqual([true, true]);
        expect(title()).toBe("Activities");
        expect(entry("Search").props.isActive).toBe(false);
        expect(entry("Activities").props.isActive).toBe(true);
        act("onSearched");
        expect(state()).toEqual([true, false]);
      }
    }
    // In the list it goes back to the field.
    menu("search");
    expect(state()).toEqual([true, true]);
  });

  it("opens the connections from the start page and the daily values", () => {
    click(button("Connections"));
    expect(shown()[0]).toBe("Connections");
    menu("daily-values");
    const { props } = element((e) => e.type === DailyValuesPage);
    expect(props.isPaired).toBe(true);
    (props.onConnect as () => void)();
    show();
    expect(shown()[0]).toBe("Connections");
  });

  it("opens what belongs to the user on the page of the settings", () => {
    menu("user");
    expect(shown()[0]).toBe("Settings");
    expect(title()).toBe("Settings");
  });

  it("opens the about window from the menu", () => {
    menu("about");
    expect(isOpen(AboutDialog)).toBe(true);
  });
});

describe("a running import", () => {
  const SUMMARY = { imported: 2 } as unknown as ImportSummary;
  const told = async (name: string, payload: object) => {
    await vi.waitFor(() => expect(backend.listeners[name]).toBeDefined());
    backend.listeners[name]({ payload });
    show();
  };

  it("goes on when another page is shown, and is there again afterwards", async () => {
    menu("sync");
    queries.setQueryData(["activities"], []);
    let finish!: (summary: ImportSummary) => void;
    const command = vi.fn(() => new Promise<ImportSummary>((done) => (finish = done)));
    const run = over.imports.start("folder", command);
    show();
    expect(over.imports.running).toBe("folder");
    await vi.waitFor(() => expect(command).toHaveBeenCalledOnce());
    menu("goals");
    expect(shown()[0]).toBe("Goals");
    await told("import://progress", { file: "a.tcx" });
    expect(over.imports.runs.folder).toMatchObject({ running: true, log: [{ file: "a.tcx" }] });
    // Finished while its page isn't shown.
    expect(queries.getQueryState(["activities"])!.isInvalidated).toBe(false);
    finish(SUMMARY);
    await run;
    expect(queries.getQueryState(["activities"])!.isInvalidated).toBe(true);
    menu("sync");
    expect(over.imports.running).toBeNull();
    expect(over.imports.runs.folder).toMatchObject({ running: false, summary: SUMMARY });
  });
});

describe("opening the app with Keep all in sync", () => {
  it.each([true, false])("syncs without the connections being shown: %s", async (isOn) => {
    backend.settings = { ...backend.settings, keep_in_sync: isOn };
    backend.commands.length = 0;
    start(1440);
    await new Promise((resolve) => setTimeout(resolve));
    expect(shown()[0]).toBe("Calendar");
    expect(backend.commands.includes("garmin_status")).toBe(isOn);
    backend.settings = { ...backend.settings, keep_in_sync: false };
  });
});

describe("the sidebar", () => {
  it("is collapsed at the first start of a window without room for three columns", () => {
    expect(sidebar()).toBe("expanded");
    start(1280);
    expect(sidebar()).toBe("collapsed");
    expect(shown()[1]).toBe("3");
  });

  it("remembers what was chosen with room for it", () => {
    const window = start(1280);
    press = window.press;
    toggle();
    expect(sidebar()).toBe("expanded");
    expect(trigger()["aria-expanded"]).toBe(true);
    expect(shown()[1]).toBe("2");
    expect(window.storage.get("runningmate-sidebar")).toBe("open");
    window.resize(960);
    expect(sidebar()).toBe("collapsed");
    window.resize(1280);
    expect(sidebar()).toBe("expanded");

    start(1280, Object.fromEntries(window.storage));
    expect(sidebar()).toBe("expanded");
    start(1440, { "runningmate-sidebar": "closed" });
    expect(sidebar()).toBe("collapsed");
    expect(shown()[1]).toBe("3");
  });

  it("lies over the content without room beside it, until something is opened", () => {
    const window = start(960);
    press = window.press;
    const open = () => {
      toggle();
      expect(sidebar()).toBe("expanded, over the content");
    };
    open();
    // The content keeps its place.
    expect(show()).toContain("[&amp;_[data-slot=sidebar-gap]]:w-(--sidebar-width-icon)");
    expect(shown()[1]).toBe("2");
    expect(window.storage.has("runningmate-sidebar")).toBe(false);

    press("a");
    expect(sidebar()).toBe("expanded, over the content");
    press("Escape");
    expect(sidebar()).toBe("collapsed");
    open();
    click(element((e) => e.props["data-slot"] === "sidebar-backdrop"));
    expect(sidebar()).toBe("collapsed");
    open();
    click(entry("Goals"));
    expect(sidebar()).toBe("collapsed");
    expect(shown()[0]).toBe("Goals");
    open();
    // Not opened again by making the window larger and smaller.
    window.resize(1440);
    window.resize(960);
    expect(sidebar()).toBe("collapsed");
  });

  it("stays open beside the content", () => {
    click(entry("Goals"));
    press("Escape");
    expect(sidebar()).toBe("expanded");
  });

  it("tells the state of the sync", () => {
    const state = syncEntry;
    const text = "iPhone synced just now";
    expect(state().props["aria-label"]).toBe("iPhone paired, not synced yet");
    expect(show()).not.toContain("bg-success");
    start(1440, {}, paired(Math.floor(Date.now() / 1000)));
    expect(state().props["aria-label"]).toBe(text);
    expect(show()).toContain("bg-success");
    start(1440, {}, failed());
    expect(state().props["aria-label"]).toBe(FAILED);
    expect(show()).not.toContain("bg-success");
  });
});

describe("the state of the sync in the sidebar", () => {
  it("shows how far a running one is", () => {
    expect(show()).not.toContain("animate-spin");
    const syncing = { id: "a", phase: "activities", done: 12, total: 40, startedAt: 0 } as const;
    start(1440, {}, { ...paired(Math.floor(Date.now() / 1000)), syncing });
    expect(syncEntry().props["aria-label"]).toBe("Syncing activities 12/40");
    const html = show();
    expect(html).toContain("animate-spin");
    expect(html).toContain("translateX(-70%)");
    expect(html).not.toContain("bg-success");
  });

  it.each([1440, 960])("leads to the connection with the iPhone, %i px wide", (width) => {
    start(width);
    if (width === 960) toggle();
    click(syncEntry());
    expect(shown()[0]).toBe("Connections");
    expect(sidebar()).toBe(width === 960 ? "collapsed" : "expanded");
  });
});

describe("the head of the page", () => {
  const subtitle = () => /<\/h1><p[^>]*>([^<]*)/.exec(show())?.[1];

  it("tells on the start page when the iPhone synced, once it has", () => {
    expect(subtitle()).toBeUndefined();
    start(1440, {}, paired(Math.floor(Date.now() / 1000)));
    expect(subtitle()).toBe("iPhone synced just now");
  });

  it.each(["goals", "training"])(
    "tells above the %s that they are synced, once they were",
    (id) => {
      menu(id);
      expect(subtitle()).toBeUndefined();
      start(1440, {}, paired(null));
      menu(id);
      expect(subtitle()).toBeUndefined();
      start(1440, {}, paired(Math.floor(Date.now() / 1000)));
      menu(id);
      expect(subtitle()).toBe("Synced with your iPhone");
      start(1440, {}, failed());
      menu(id);
      expect(subtitle()).toBe(FAILED);
    },
  );

  it("tells above the routes how many segments there are, once that is known", () => {
    const options = () =>
      queries.getQueryCache().find({ queryKey: ["routeSegments", "All", ""] })!.options;
    menu("goals");
    expect(options()).toMatchObject({ enabled: false });
    menu("segments");
    expect(options()).toMatchObject({ enabled: true });
    expect(subtitle()).toBeUndefined();
    queries.setQueryData(["routeSegments", "All", ""], [{}, {}]);
    menu("segments");
    expect(subtitle()).toBe("2 segments · mark new ones on the map of an activity");
  });

  it.each([
    ["heatmap", "All tracks on one map. The stronger the line, the more often you were there."],
    ["gallery", "Photos and videos of your activities"],
    ["compare", "Up to ten activities side by side"],
  ])("tells above the %s what it shows", (id, text) => {
    menu(id);
    expect(subtitle()).toBe(text);
  });

  it("tells above the fitness what it is from", () => {
    menu("health");
    expect(subtitle()).toBe("Fitness, form and heart rate from your activities");
  });

  it("tells above the connections how the last sync went, also before the first", () => {
    menu("sync");
    expect(subtitle()).toBe("iPhone paired, not synced yet");
    start(1440, {}, failed());
    menu("sync");
    expect(subtitle()).toBe(FAILED);
  });

  it("tells above the settings whom the details go to", () => {
    menu("settings");
    expect(subtitle()).toBe("All details are optional · synced with your iPhone, if allowed there");
    start(1440, {}, { ...paired(null), paired: null });
    menu("settings");
    expect(subtitle()).toBe("All details are optional");
  });

  it("gives the page a place in its head", () => {
    const place = {} as HTMLElement;
    const { ref } = element((e) => e.type === "div" && e.props.className === "contents").props;
    (ref as (element: HTMLElement) => void)(place);
    show();
    expect(element((e) => e.type === HeadSlotContext).props.value).toBe(place);
  });

  const actions = () =>
    elements((e) => e.type === "button" && e.props["aria-label"] === "Connections");

  it("tells the state of the sync above the daily values as long as there are none", () => {
    menu("daily-values");
    expect(subtitle()).toBe("iPhone paired, not synced yet");
    expect(actions()).toEqual([]);
    const empty = { days: 9, asOf: 1, last: "2026-12-24", hasValues: false };
    start(1440, {}, paired(null), empty);
    menu("daily-values");
    expect(subtitle()).toBe("iPhone paired, not synced yet");
  });

  it.each([
    [90, "1 min ago"],
    [26 * 3600, "1 day ago"],
    [3.5 * 86_400, "3 days ago"],
  ])("tells how old the daily values are, %i s, also without an iPhone", (age, text) => {
    const alone: IphoneStatus = { ...paired(null), paired: null };
    const asOf = Math.floor(Date.now() / 1000) - age;
    start(1440, {}, alone, { days: 9, asOf, last: "2026-12-24", hasValues: true });
    menu("daily-values");
    expect(subtitle()).toBe(`From your iPhone · ${text}`);
    expect(actions()).toHaveLength(1);
    menu("goals");
    expect(subtitle()).toBeUndefined();
    expect(actions()).toEqual([]);
  });

  it("leads from the daily values to the goals", () => {
    menu("daily-values");
    (element((e) => e.type === DailyValuesPage).props.onGoals as () => void)();
    show();
    expect(title()).toBe("Goals");
  });

  it("keeps the details of the list, the third column", () => {
    const window = start(1440);
    type Details = { open: boolean; floats: boolean; setOpen: (open: boolean) => void };
    const details = () => {
      const { open, floats } = calendar().details as Details;
      return { open, floats };
    };
    const setOpen = (open: boolean) => {
      (calendar().details as Details).setOpen(open);
      show();
    };
    expect(details()).toEqual({ open: true, floats: false });
    window.resize(960);
    expect(details()).toEqual({ open: false, floats: false });
    setOpen(true);
    expect(details()).toEqual({ open: true, floats: true });
    expect(window.storage.has("runningmate-details-panel")).toBe(false);
    window.resize(1440);
    setOpen(false);
    expect(details()).toEqual({ open: false, floats: false });
    expect(window.storage.get("runningmate-details-panel")).toBe("closed");
  });
});
