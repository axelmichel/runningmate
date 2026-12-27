import { QueryClient, QueryClientProvider, type QueryObserver } from "@tanstack/react-query";
import { createElement, type ReactNode } from "react";
import { renderToString } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

// Without a window there is nothing that keeps state or runs effects between two renders, so
// React's hooks are stood in for: one slot per call, in render order. The queries run on a real
// query cache, through the observers react-query itself uses.
const hooks = vi.hoisted(() => ({
  slots: [] as { value?: unknown; deps?: unknown[] }[],
  next: 0,
  effects: [] as (() => void)[],
  /** Whether state was set since the render started. */
  dirty: false,
  slot() {
    return (this.slots[this.next++] ??= {});
  },
}));
vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  useState: (initial: unknown) => {
    const slot = hooks.slot();
    if (!("value" in slot)) slot.value = initial;
    const set = (value: unknown) => {
      if (Object.is(slot.value, value)) return;
      slot.value = value;
      hooks.dirty = true;
    };
    return [slot.value, set];
  },
  useRef: (initial: unknown) => {
    const slot = hooks.slot();
    slot.value ??= { current: initial };
    return slot.value;
  },
  useEffect: (effect: () => void, deps: unknown[]) => {
    const slot = hooks.slot();
    if (slot.deps?.every((dep, i) => Object.is(dep, deps[i]))) return;
    slot.deps = deps;
    hooks.effects.push(effect);
  },
}));

/** All activity ids, newest first, as the backend has them. */
let stored: number[] = [];
const rowsOf = (ids: number[]) => ids.map((id) => ({ id }));
/** While set, the backend keeps its answers back until they are released. */
let held: (() => void)[] | undefined;

let client: QueryClient;
vi.mock("@tanstack/react-query", async (original) => {
  const actual = await original<typeof import("@tanstack/react-query")>();
  type Observer = new (client: QueryClient, options: never) => QueryObserver;
  const observe = (Kind: Observer, options: object) => {
    const slot = hooks.slot();
    // As react-query's hooks ask for it: a load about to start already shows as running.
    const defaulted = {
      ...client.defaultQueryOptions(options as never),
      _optimisticResults: "optimistic",
    } as never;
    if (!slot.value) {
      const created = new Kind(client, defaulted);
      created.subscribe(() => {});
      slot.value = created;
    }
    const observer = slot.value as QueryObserver;
    const result = observer.getOptimisticResult(defaulted);
    hooks.effects.push(() => observer.setOptions(defaulted));
    return result;
  };
  return {
    ...actual,
    useQueryClient: () => client,
    useMutation: () => ({ mutate: () => {} }),
    useQuery: (options: object) => observe(actual.QueryObserver as Observer, options),
  };
});
vi.mock("@/lib/api", () => ({
  api: {
    listActivities: async ({ offset, limit }: { offset: number; limit: number }) => {
      if (held) await new Promise<void>((resolve) => held!.push(resolve));
      return { rows: rowsOf(stored.slice(offset, offset + limit)), total: stored.length };
    },
    activitySummary: () => Promise.resolve({}),
  },
}));
let pageShown = 0;
type Dialog = {
  activityId: number | null;
  onClose: () => void;
  onPrevious?: () => void;
  onNext?: () => void;
};
let dialog: Dialog;
vi.mock("@/features/detail/activity-detail-dialog", () => ({
  ActivityDetailDialog: (props: Dialog) => {
    dialog = props;
    return null;
  },
}));
let open: (id: number) => void;
vi.mock("@/features/activities/activity-table", () => ({
  ActivityTable: ({
    pageIndex,
    onOpenDetails,
  }: {
    pageIndex: number;
    onOpenDetails: (row: { id: number }) => void;
  }) => {
    pageShown = pageIndex;
    open = (id) => onOpenDetails({ id });
    return null;
  },
}));
vi.mock("@/features/activities/activity-panel", () => ({ ActivityPanel: () => null }));
vi.mock("@/features/activities/info-cards", () => ({ InfoCards: () => null }));
vi.mock("@/components/ui/scroll-area", () => ({
  ScrollArea: ({ children }: { children: ReactNode }) => children,
}));
vi.mock("./use-today", () => ({ useToday: () => new Date(2026, 9, 18) }));
vi.stubGlobal("localStorage", { getItem: () => null, setItem: () => {} });

const { ActivityList } = await import("@/features/activities/activity-list");

const tick = () => new Promise((resolve) => setTimeout(resolve));

/** Renders as React does: at once again while a render sets state, up to its limit. */
function render(page: () => ReactNode) {
  for (let i = 0; i < 25; i++) {
    hooks.next = 0;
    hooks.dirty = false;
    hooks.effects = [];
    renderToString(createElement(QueryClientProvider, { client }, page()));
    if (!hooks.dirty) return;
  }
  throw new Error("Too many re-renders");
}

/** Renders until what was loaded and set by the effects has arrived. */
async function settle(page: () => ReactNode) {
  for (let i = 0; i < 6; i++) {
    render(page);
    hooks.effects.splice(0).forEach((effect) => effect());
    await tick();
  }
}

/** What a data change does to the queries. */
const reload = () => void client.invalidateQueries({}, { cancelRefetch: false });

const ids = (from: number, count: number) => Array.from({ length: count }, (_, i) => from + i);

beforeEach(() => {
  client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  hooks.slots = [];
  stored = ids(1, 60);
  held = undefined;
});

describe("previous and next after newer activities arrived", () => {
  const everything = {};
  const list = () =>
    createElement(ActivityList, {
      view: "All",
      filter: everything,
      onFilterChange: () => {},
      isSearching: false,
      onSearched: () => {},
      details: { open: false, floats: false, setOpen: () => {} },
    });
  /** Changes the activities behind the page's back and lets it notice. */
  const change = async (page: () => ReactNode, next: number[]) => {
    stored = next;
    reload();
    await settle(page);
  };
  const neighbours = async (page: () => ReactNode) => {
    const at = dialog.activityId!;
    expect(dialog.onPrevious).toBeDefined();
    expect(dialog.onNext).toBeDefined();
    dialog.onNext!();
    await settle(page);
    expect(dialog.activityId).toBe(stored[stored.indexOf(at) + 1]);
  };

  it("keep working in the list, and turn the table to the neighbour", async () => {
    await settle(list);
    open(25);
    await settle(list);

    await change(list, [100, ...stored]);
    expect(dialog.activityId).toBe(25);
    await neighbours(list);
    expect(pageShown).toBe(1);
  });

  it("follow the activity through one burst of imports after another", async () => {
    await settle(list);
    open(24);
    await settle(list);

    for (const from of [100, 200, 300]) {
      await change(list, [...ids(from, 20), ...stored]);
      expect(dialog.onPrevious).toBeDefined();
      expect(dialog.onNext).toBeDefined();
    }
    // One cached search, wherever the activity moved: nothing old to switch back and forth with.
    expect(client.getQueryCache().findAll({ queryKey: ["activities", "around"] })).toHaveLength(1);
    await neighbours(list);
  });

  it("keep working when an activity above was deleted, moving the open one up a page", async () => {
    await settle(list);
    open(25);
    await settle(list);
    dialog.onNext!();
    await settle(list);
    expect(dialog.activityId).toBe(26);

    await change(
      list,
      stored.filter((id) => id !== 1),
    );
    dialog.onPrevious!();
    await settle(list);
    expect(dialog.activityId).toBe(25);
  });

  it("survive the open activity moving down and back up again", async () => {
    await settle(list);
    open(25);
    await settle(list);

    const first = [...ids(100, 6), ...stored];
    for (const next of [first, [106, ...first], first, [106, ...first]]) {
      await change(list, next);
    }
    await neighbours(list);
  });

  it("are not led astray by an old result for an earlier order", async () => {
    await settle(list);
    open(25);
    await settle(list);
    for (const from of [100, 200, 300]) await change(list, [...ids(from, 20), ...stored]);
    // Closed, so the search around it rests while much is deleted.
    dialog.onClose();
    await settle(list);
    await change(list, ids(1, 60));
    open(25);
    await settle(list);
    expect(dialog.activityId).toBe(25);
    await change(list, [...ids(400, 20), ...stored]);
    await neighbours(list);
  });
});
