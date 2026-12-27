import type { ReactNode } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { close, element, elements, openWindow, show } from "@/test/app-window";

const backend = vi.hoisted(() => ({
  activity: {} as object | undefined,
  isError: false,
  isFetched: true,
  /** What `api` was asked for, with its arguments. */
  calls: [] as unknown[][],
  closeRequested: null as ((event: { preventDefault: () => void }) => void) | null,
  listen: vi.fn(),
  destroy: vi.fn(() => Promise.resolve()),
}));
vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("react-dom", async (original) => ({
  ...(await original<typeof import("react-dom")>()),
  createPortal: (children: ReactNode) => children,
}));
vi.mock("@tanstack/react-query", () => ({
  useQueryClient: () => ({ invalidateQueries: () => Promise.resolve() }),
  useMutation: ({
    mutationFn,
    onSuccess,
  }: {
    mutationFn: (value: unknown) => unknown;
    onSuccess: (result: unknown, value: unknown) => void;
  }) => ({
    mutate: (value: unknown) => onSuccess(mutationFn(value), value),
  }),
  useQuery: ({ queryKey }: { queryKey: string[] }) =>
    queryKey[0] === "activity"
      ? {
          data: backend.activity,
          isError: backend.isError,
          isFetchedAfterMount: backend.isFetched,
        }
      : { data: { dataDir: "/data" } },
}));
vi.mock("@/lib/api", () => ({
  api: new Proxy(
    {},
    {
      get: (_, name) => (id: unknown) => {
        backend.calls.push([name, id]);
        return { imported: 1 };
      },
    },
  ),
}));
vi.mock("@tauri-apps/api/window", () => ({
  getCurrentWindow: () => ({
    onCloseRequested: async (handler: typeof backend.closeRequested) => {
      backend.closeRequested = handler;
      return () => {};
    },
    destroy: backend.destroy,
  }),
}));
vi.mock("@/hooks/use-backend-events", () => ({ useBackendEvents: backend.listen }));
vi.mock("@/features/dashboard/use-today", () => ({ useToday: () => new Date(2026, 11, 24) }));
vi.mock("@/lib/platform", () => ({ isMac: true }));
// What is in the menu is there without opening it.
vi.mock("@/components/ui/dropdown-menu", () => {
  const Part = ({ children }: { children?: ReactNode }) => children;
  return {
    DropdownMenu: Part,
    DropdownMenuContent: Part,
    DropdownMenuItem: (props: { children?: ReactNode }) => Part(props),
    DropdownMenuSeparator: () => null,
    DropdownMenuTrigger: Part,
  };
});
// The tabs only tell which one is shown; that for editing takes changes.
const tab = vi.hoisted(() => (name: string) => () => ({ [name]: () => `<${name}>` }));
vi.mock("./overview-tab", tab("OverviewTab"));
vi.mock("./analysis-tab", tab("AnalysisTab"));
vi.mock("./map-tab", tab("MapTab"));
vi.mock("./segments-tab", tab("SegmentsTab"));
vi.mock("./route-segments-tab", tab("RouteSegmentsTab"));
vi.mock("./edit-tab", tab("EditTab"));
vi.mock("./fix-tab", tab("FixTab"));
vi.mock("@/features/share/share-tab", tab("ShareTab"));

const { ColumnsContext } = await import("@/hooks/use-frame");
const { DropdownMenuItem } = await import("@/components/ui/dropdown-menu");
const { DeleteActivityDialog } = await import("./activity-actions");
const { ActivityPage } = await import("./activity-page");
const { ActivitySlotContext } = await import("./activity-slot");
const { ActivityWindow } = await import("./activity-window");
const { EditTab } = await import("./edit-tab");
const { OverviewTab } = await import("./overview-tab");
const { GuardContext } = await import("./use-unsaved-guard");

/** Ways out that were stopped by unsaved changes. */
let stopped: (() => void)[] = [];
let isDirty = false;
const guard = {
  register: () => {},
  guard: (action: () => void) => void (isDirty ? stopped.push(action) : action()),
  asking: false,
};

const leads = {
  onClose: vi.fn(),
  onPrevious: vi.fn(),
  onNext: vi.fn(),
  onDeleted: vi.fn(),
};
let closeFromOutside: (() => void) | null = null;
const page = (activityId: number | null, more: object = leads) =>
  show(
    <GuardContext value={guard}>
      <ActivitySlotContext
        value={{ element: {} as HTMLElement, onOpened: (close) => (closeFromOutside = close) }}
      >
        <ActivityPage activityId={activityId} onClose={leads.onClose} {...more} />
      </ActivitySlotContext>
    </GuardContext>,
  );
const button = (label: string) =>
  element(
    (e) => e.type === "button" && (e.props["aria-label"] ?? e.props.children?.toString()) === label,
  ).props;
const has = (label: string) => elements((e) => e.props["aria-label"] === label).length > 0;
const tabButton = (label: string) =>
  element((e) => e.type === "button" && [e.props.children].flat().includes(label)).props;
const click = (props: object) => {
  (props as { onClick: () => void }).onClick();
  return show();
};
const shownTab = (html = show()) => /&lt;(\w+)&gt;/.exec(html)?.[1];

beforeEach(() => {
  close();
  vi.clearAllMocks();
  openWindow(1440);
  backend.activity = {
    id: 1,
    title: "Morning run",
    viewMode: "Running",
    activityType: "Running",
    typeDetail: null,
    date: new Date(2026, 11, 24, 7, 12).getTime() / 1000,
    location: "Berlin",
    reviewed: true,
  };
  backend.isError = false;
  backend.isFetched = true;
  backend.calls = [];
  isDirty = false;
  stopped = [];
});

describe("an open activity", () => {
  it("has its title, when and what it was, and every tab", () => {
    const html = page(1).replace(/<[^>]*>/g, "|");
    expect(html).toContain("|Morning run|");
    expect(show().match(/data-private="true"/g)).toHaveLength(2);
    expect(html).toContain("|Thu, Dec 24 · 7:12 AM · Running · Berlin|");
    const tabs = {
      Overview: "OverviewTab",
      Analysis: "AnalysisTab",
      Map: "MapTab",
      Kilometers: "SegmentsTab",
      Segments: "RouteSegmentsTab",
      Share: "ShareTab",
      Edit: "EditTab",
      Fix: "FixTab",
    };
    for (const [label, name] of Object.entries(tabs)) {
      expect(shownTab(click(tabButton(label))), label).toBe(name);
      expect(tabButton(label)["aria-pressed"]).toBe(true);
    }
  });

  it("is nothing without one", () => {
    expect(page(null)).toBe("");
    expect(closeFromOutside).toBeNull();
  });

  it("starts with the overview, or for a new one with what is edited", () => {
    expect(shownTab(page(1))).toBe("OverviewTab");
    close();
    backend.activity = { ...backend.activity, reviewed: false };
    expect(shownTab(page(1))).toBe("EditTab");
    // Saved, and back.
    (element((e) => e.type === EditTab).props.onClose as () => void)();
    expect(shownTab()).toBe("OverviewTab");
  });

  it("stays where a new one is edited once a photo makes it reviewed", () => {
    const [seen, unseen] = [true, false].map((reviewed) => ({ ...backend.activity, reviewed }));
    backend.activity = unseen;
    expect(shownTab(page(1))).toBe("EditTab");
    backend.activity = seen;
    expect(shownTab()).toBe("EditTab");
    // Each one starts anew, and this one is no longer new.
    expect(shownTab(page(2))).toBe("OverviewTab");
    backend.activity = unseen;
    expect(shownTab(page(3))).toBe("EditTab");
    backend.activity = seen;
    expect(shownTab(page(1))).toBe("OverviewTab");
  });

  it("goes by what is stored now, not by what was loaded earlier", () => {
    const loaded = backend.activity;
    backend.activity = { ...loaded, reviewed: false };
    backend.isFetched = false;
    page(1);
    backend.activity = loaded;
    backend.isFetched = true;
    expect(shownTab()).toBe("OverviewTab");
    // So does the next one, whatever this one opened with.
    backend.activity = { ...loaded, reviewed: false };
    backend.isFetched = false;
    expect(shownTab(page(2))).toBe("EditTab");
  });

  it("settles on nothing before it is loaded", () => {
    const loaded = backend.activity;
    backend.activity = undefined;
    page(1);
    backend.activity = { ...loaded, reviewed: false };
    expect(shownTab()).toBe("EditTab");
  });

  it("keeps its tab from one to the next, until it is closed", () => {
    page(1);
    click(tabButton("Map"));
    expect(shownTab(page(2))).toBe("MapTab");
    click(button("Back"));
    expect(leads.onClose).toHaveBeenCalledOnce();
    expect(shownTab(page(2))).toBe("OverviewTab");
  });

  it("starts over with the next one, so nothing typed for one stays for another", () => {
    const contents = () => elements((e) => "openTab" in e.props).map(({ key }) => String(key));
    page(1);
    expect(contents()).toEqual(["1"]);
    page(2);
    expect(contents()).toEqual(["2"]);
  });

  it("leads to a tab from the overview", () => {
    page(1);
    (element((e) => e.type === OverviewTab).props.onOpen as (tab: string) => void)("map");
    expect(shownTab()).toBe("MapTab");
  });

  it("leads on, where there is one", () => {
    page(1);
    click(button("Previous activity"));
    click(button("Next activity"));
    expect(leads.onPrevious).toHaveBeenCalledOnce();
    expect(leads.onNext).toHaveBeenCalledOnce();
    page(1, { onNext: leads.onNext });
    expect(button("Previous activity").disabled).toBe(true);
    expect(button("Next activity").disabled).toBe(false);
    page(1, { onPrevious: leads.onPrevious });
    expect(button("Next activity").disabled).toBe(true);
    page(1, {});
    expect(has("Next activity")).toBe(false);
  });

  it("is closed by what else is opened", () => {
    page(1);
    closeFromOutside!();
    expect(leads.onClose).toHaveBeenCalledOnce();
    page(null);
    expect(closeFromOutside).toBeNull();
  });

  it("isn't left with unsaved changes before asking", () => {
    page(1);
    isDirty = true;
    // Already there.
    click(tabButton("Overview"));
    expect(stopped).toEqual([]);
    click(tabButton("Map"));
    click(button("Previous activity"));
    click(button("Next activity"));
    click(button("Back"));
    expect(shownTab()).toBe("OverviewTab");
    for (const lead of Object.values(leads)) expect(lead).not.toHaveBeenCalled();
    expect(stopped).toHaveLength(4);
    stopped.forEach((leave) => leave());
    expect(leads.onPrevious).toHaveBeenCalledOnce();
    expect(leads.onNext).toHaveBeenCalledOnce();
    expect(leads.onClose).toHaveBeenCalledOnce();
  });

  it("can be read again, uploaded and deleted", () => {
    page(1);
    const items = elements((e) => e.type === DropdownMenuItem);
    for (const { props } of items) (props.onSelect as () => void)();
    show();
    expect(backend.calls).toEqual([
      ["reimportActivity", 1],
      ["garminUpload", [1]],
    ]);
    // The last entry only asks.
    const dialog = element((e) => e.type === DeleteActivityDialog).props;
    expect(dialog.activity).toMatchObject({ id: 1, title: "Morning run" });
    // Nothing is left to be saved then.
    isDirty = true;
    (dialog.onDeleted as (id: number) => void)(1);
    expect(leads.onClose).toHaveBeenCalledOnce();
    expect(leads.onDeleted).toHaveBeenCalledWith(1);
  });

  it("asks before it is deleted where it is edited, too", () => {
    page(1);
    click(tabButton("Edit"));
    const asked = () => element((e) => e.type === DeleteActivityDialog).props.activity;
    expect(asked()).toBeNull();
    (element((e) => e.type === EditTab).props.onDelete as () => void)();
    show();
    expect(asked()).toMatchObject({ id: 1 });
  });

  it("says so when it is gone", () => {
    page(1);
    backend.isError = true;
    expect(show()).toContain("This activity no longer exists.");
    expect(shownTab()).toBeUndefined();
    expect(has("Back")).toBe(true);
    expect(has("Activity actions")).toBe(false);
  });
});

describe("a window of its own", () => {
  const start = (width = 1280) => {
    openWindow(width);
    return show(
      <GuardContext value={guard}>
        <ActivityWindow activityId={1} />
      </GuardContext>,
    );
  };
  const requestClose = () => {
    const preventDefault = vi.fn();
    backend.closeRequested!({ preventDefault });
    expect(preventDefault).toHaveBeenCalled();
  };

  it("shows the same, without a way back or on", () => {
    expect(shownTab(start())).toBe("OverviewTab");
    expect(element((e) => e.type === OverviewTab).props.dataDir).toBe("/data");
    expect(backend.listen).toHaveBeenCalled();
    expect(shownTab(click(tabButton("Analysis")))).toBe("AnalysisTab");
    expect([has("Back"), has("Next activity"), has("Activity actions")]).toEqual([
      false,
      false,
      true,
    ]);
  });

  it("has three columns with room for them", () => {
    const columns = (width: number) => {
      close();
      start(width);
      return element((e) => e.type === ColumnsContext).props.value;
    };
    expect([columns(1280), columns(1200), columns(1199), columns(960)]).toEqual([3, 3, 2, 2]);
  });

  it("closes, but asks first with unsaved changes", () => {
    start();
    isDirty = true;
    requestClose();
    expect(backend.destroy).not.toHaveBeenCalled();
    stopped[0]();
    expect(backend.destroy).toHaveBeenCalledOnce();
    isDirty = false;
    requestClose();
    expect(backend.destroy).toHaveBeenCalledTimes(2);
  });

  it("closes once its activity is deleted", () => {
    start();
    (element((e) => e.type === DeleteActivityDialog).props.onDeleted as (id: number) => void)(1);
    expect(backend.destroy).toHaveBeenCalledOnce();
  });
});
