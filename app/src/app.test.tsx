import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { DailyValuesInfo } from "@/bindings/DailyValuesInfo";
import type { IphoneStatus } from "@/bindings/IphoneStatus";
import { close, element, elements, openWindow, show } from "@/test/app-window";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
const backend = vi.hoisted(() => ({ listeners: {} as Record<string, (event: object) => void> }));
vi.mock("@tauri-apps/api/event", () => ({
  listen: async (name: string, callback: (event: object) => void) => {
    backend.listeners[name] = callback;
    return () => {};
  },
}));
vi.mock("@tauri-apps/api/core", () => ({ invoke: () => new Promise(() => {}) }));
vi.mock("@/hooks/use-theme", () => ({ useTheme: () => ({ setTheme: () => {} }) }));

// The pages only tell which one is shown, and in how many columns.
const page = vi.hoisted(() => (name: string) => async () => {
  const { useColumns } = await import("@/hooks/use-frame");
  const { createElement } = await import("react");
  const Page = () => createElement("main", null, `${name}, ${useColumns()} columns`);
  return { [`${name}Page`]: Page };
});
vi.mock("@/features/calendar/calendar-page", page("Calendar"));
vi.mock("@/features/compare/compare-page", page("Compare"));
vi.mock("@/features/daily-values/daily-values-page", page("DailyValues"));
vi.mock("@/features/gallery/gallery-page", page("Gallery"));
vi.mock("@/features/goals/goals-page", page("Goals"));
vi.mock("@/features/health/health-page", page("Health"));
vi.mock("@/features/route-heatmap/route-heatmap-page", page("RouteHeatmap"));
vi.mock("@/features/segments/segments-page", page("Segments"));
vi.mock("@/features/training/training-page", page("Training"));
vi.mock("@/features/about-dialog", () => ({ AboutDialog: () => null }));
vi.mock("@/features/connectors/connectors-dialog", () => ({ ConnectorsDialog: () => null }));
vi.mock("@/features/settings/system-settings-dialog", () => ({
  SystemSettingsDialog: () => null,
}));
vi.mock("@/features/settings/user-settings-dialog", () => ({ UserSettingsDialog: () => null }));

const { default: App } = await import("./App");
const { SidebarMenuButton, SidebarTrigger } = await import("@/components/ui/sidebar");
const { TooltipProvider } = await import("@/components/ui/tooltip");
const { AboutDialog } = await import("@/features/about-dialog");
const { ConnectorsDialog } = await import("@/features/connectors/connectors-dialog");
const { CalendarPage } = await import("@/features/calendar/calendar-page");
const { DailyValuesPage } = await import("@/features/daily-values/daily-values-page");
const { SystemSettingsDialog } = await import("@/features/settings/system-settings-dialog");
const { UserSettingsDialog } = await import("@/features/settings/user-settings-dialog");

const paired = (lastSync: number | null): IphoneStatus => ({
  on: true,
  paired: { name: "iPhone", pairedAt: 1, lastSync },
  request: null,
  failure: null,
});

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
  show(
    <QueryClientProvider client={client}>
      <TooltipProvider>
        <App />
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
  press = start(1440).press;
});

const PAGES = [
  // entry and title, menu item, page
  ["Activities", "calendar", "Calendar"],
  ["Daily values", "daily-values", "DailyValues"],
  ["Goals", "goals", "Goals"],
  ["Training", "training", "Training"],
  ["Routes", "segments", "Segments"],
  ["Fitness", "health", "Health"],
  ["Heatmap", "heatmap", "RouteHeatmap"],
  ["Gallery", "gallery", "Gallery"],
  ["Compare", "compare", "Compare"],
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

describe("what is no page", () => {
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

  it("opens the connections", () => {
    const connector = () => element((e) => e.type === ConnectorsDialog).props.connector;
    expect(connector()).toBeNull();
    click(entry("Connections"));
    expect(connector()).not.toBeNull();
    press = start(1440).press;
    menu("sync");
    expect(connector()).not.toBeNull();
    start(1440);
    click(button("Connections"));
    expect(connector()).not.toBeNull();
  });

  it("opens the iPhone's connection from the daily values", () => {
    menu("daily-values");
    const { props } = element((e) => e.type === DailyValuesPage);
    expect(props.isPaired).toBe(true);
    (props.onConnect as () => void)();
    show();
    expect(element((e) => e.type === ConnectorsDialog).props.connector).toBe("iphone");
  });

  it("opens the settings, and the user's from there", () => {
    click(entry("Settings"));
    expect(isOpen(SystemSettingsDialog)).toBe(true);
    const { onUserSettings } = element((e) => e.type === SystemSettingsDialog).props;
    (onUserSettings as () => void)();
    show();
    expect(isOpen(SystemSettingsDialog)).toBe(false);
    expect(isOpen(UserSettingsDialog)).toBe(true);
  });

  it("opens the user settings and the about window from the menu", () => {
    menu("user");
    expect(isOpen(UserSettingsDialog)).toBe(true);
    menu("about");
    expect(isOpen(AboutDialog)).toBe(true);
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
    const state = () => element((e) => e.props.role === "img" && "aria-label" in e.props);
    const text = "iPhone synced just now";
    expect(state().props["aria-label"]).toBe("iPhone paired, not synced yet");
    expect(show()).not.toContain("bg-success");
    start(1440, {}, paired(Math.floor(Date.now() / 1000)));
    expect(state().props["aria-label"]).toBe(text);
    expect(show()).toContain("bg-success");
  });
});

describe("the head of the page", () => {
  const subtitle = () => /<\/h1><p[^>]*>([^<]*)/.exec(show())?.[1];

  it("tells on the start page when the iPhone synced, once it has", () => {
    expect(subtitle()).toBeUndefined();
    start(1440, {}, paired(Math.floor(Date.now() / 1000)));
    expect(subtitle()).toBe("iPhone synced just now");
    menu("goals");
    expect(subtitle()).toBeUndefined();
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
