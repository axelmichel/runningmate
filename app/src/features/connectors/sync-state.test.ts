import { describe, expect, it, vi } from "vitest";

import type { IphoneError } from "@/bindings/IphoneError";
import type { IphoneStatus } from "@/bindings/IphoneStatus";
import type { IphoneSyncProgress } from "@/bindings/IphoneSyncProgress";
import type { IphoneSyncResult } from "@/bindings/IphoneSyncResult";

const query = vi.hoisted(() => ({
  data: undefined as unknown,
  options: {} as { refetchInterval: (query: { state: { status: string } }) => number | false },
  invalidated: [] as unknown[],
  tell: undefined as undefined | ((event: { payload: unknown }) => void),
}));
vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  useEffect: (effect: () => void) => effect(),
}));
vi.mock("@tauri-apps/api/event", () => ({
  listen: async (name: string, tell: typeof query.tell) => {
    if (name === "iphone://sync") query.tell = tell;
    return () => {};
  },
}));
vi.mock("@tanstack/react-query", () => ({
  useQueryClient: () => ({
    setQueryData: (_: unknown, update: (data: unknown) => unknown) => {
      query.data = update(query.data);
    },
    invalidateQueries: (filter: unknown) => {
      query.invalidated.push(filter);
      return Promise.resolve();
    },
  }),
  useQuery: (options: typeof query.options) => {
    query.options = options;
    return { data: query.data };
  },
}));
vi.mock("@/hooks/use-now", () => ({ useNow: () => NOW }));

const NOW = 1_790_000_000;
const { syncState, syncTitle, useSyncState } = await import("./sync-state");

const status = (lastSync: number | null, on = true): IphoneStatus => ({
  on,
  paired: { name: "iPhone", pairedAt: NOW - 90 * 86_400, lastSync },
  connected: false,
  syncWanted: false,
  request: null,
  failure: null,
  lastError: null,
  syncing: null,
  lastResult: null,
});

const progress = (over: Partial<IphoneSyncProgress> = {}): IphoneSyncProgress => ({
  id: "a",
  phase: "activities",
  done: 12,
  total: 40,
  startedAt: NOW - 5,
  ...over,
});

const result = (over: Partial<IphoneSyncResult> = {}): IphoneSyncResult => ({
  id: "a",
  finishedAt: NOW - 120,
  outcome: "complete",
  counts: { sent: 12, received: 3, deleted: 0, failed: 0 },
  dailyValues: "sent",
  days: 366,
  ...over,
});

describe("the state of the sync", () => {
  it("is that no iPhone is paired", () => {
    const none = { ...status(null), paired: null };
    expect(syncState(none, NOW)).toEqual({
      text: "No iPhone paired",
      running: null,
      hasFailed: false,
      isCurrent: false,
      isPaired: false,
      hasSynced: false,
    });
  });

  it("is that the iPhone hasn't synced yet", () => {
    expect(syncState(status(null), NOW)).toEqual({
      text: "iPhone paired, not synced yet",
      running: null,
      hasFailed: false,
      isCurrent: false,
      isPaired: true,
      hasSynced: false,
    });
  });

  it.each([
    [-5, "just now", true], // the clock was set back
    [59, "just now", true],
    [60, "1 min ago", true],
    [3599, "59 min ago", true],
    [3600, "1 h ago", true],
    [86_399, "23 h ago", true],
  ])("after %i s is %s", (seconds, text, isCurrent) => {
    expect(syncState(status(NOW - seconds), NOW)).toEqual({
      text: `iPhone synced ${text}`,
      running: null,
      hasFailed: false,
      isCurrent,
      isPaired: true,
      hasSynced: true,
    });
  });

  it("is the date after a day", () => {
    const state = syncState(status(NOW - 86_400), NOW);
    expect(state.text).toMatch(/^iPhone synced on \w+ \d+, \d{4}$/);
    expect(state.isCurrent).toBe(false);
  });

  it("tells that no sync can come while it is switched off", () => {
    expect(syncState(status(NOW - 60, false), NOW)).toMatchObject({
      text: "iPhone synced 1 min ago · not reachable while switched off",
      hasFailed: false,
      isCurrent: false,
    });
  });

  describe("after a failure", () => {
    const failed = (step: IphoneError["step"], seconds = 120, on = true) => ({
      ...status(NOW - 60, on),
      lastError: { step, path: "GET /v1/goals", status: 500, message: "full", time: NOW - seconds },
    });

    it.each([
      ["details", "your details"],
      ["activities", "activities"],
      ["gear", "shoes and bikes"],
      ["goals", "goals"],
      ["training", "training plans"],
      ["segments", "segments"],
      ["dailyValues", "daily values"],
    ] as const)("at %s names it, also if the sync went on to its end", (step, name) => {
      expect(syncState(failed(step), NOW)).toEqual({
        text: `Sync failed at ${name}: full · 2 min ago`,
        running: null,
        hasFailed: true,
        isCurrent: false,
        isPaired: true,
        hasSynced: true,
      });
    });

    it("of a request this version doesn't know names no step", () => {
      expect(syncState(failed(null), NOW).text).toBe("Sync failed: full · 2 min ago");
    });

    it("still tells that it is switched off", () => {
      expect(syncState(failed("goals", 5, false), NOW).text).toBe(
        "Sync failed at goals: full · just now · not reachable while switched off",
      );
    });
  });

  describe("while one runs", () => {
    it.each([
      [progress(), "Syncing activities 12/40", 30],
      [progress({ phase: "dailyValues", done: 62, total: 366 }), "Syncing daily values 62/366", 17],
      [progress({ phase: "segments", done: 0, total: 0 }), "Syncing segments…", null],
    ])("tells the phase and how far it is", (syncing, text, percent) => {
      expect(syncState({ ...status(NOW - 60), syncing }, NOW)).toMatchObject({
        text,
        running: { percent },
      });
    });

    it("tells that and not how the one before ended", () => {
      const lastError = { step: null, path: "", status: 500, message: "full", time: NOW };
      const state = syncState(
        { ...status(null), lastError, lastResult: result(), syncing: progress() },
        NOW,
      );
      expect(state.text).toBe("Syncing activities 12/40");
    });
  });

  describe("after its end", () => {
    const after = (over: Partial<IphoneSyncResult>) =>
      syncState({ ...status(NOW - 120), lastResult: result(over) }, NOW);
    const nothing = { sent: 0, received: 0, deleted: 0, failed: 0 };

    it.each<[Partial<IphoneSyncResult>, string]>([
      [{}, "12 from the iPhone, 3 to the iPhone · daily values: 366 days"],
      [{ counts: nothing, days: 1 }, "daily values: 1 day"],
      [{ counts: nothing, days: 0 }, "daily values not sent yet"],
      [
        { counts: { ...nothing, deleted: 2 }, dailyValues: "off" },
        "2 deleted · daily values not sent: switched off on the iPhone",
      ],
      [
        { counts: { sent: 1, received: 0, deleted: 0, failed: 1 }, outcome: "incomplete" },
        "not everything was synced · 1 from the iPhone, 0 to the iPhone, 1 failed · daily values: 366 days",
      ],
      [
        { counts: nothing, outcome: "incomplete", dailyValues: "tooOld", days: 0 },
        "not everything was synced · daily values not sent: RunningMate on this computer is too old",
      ],
      [
        { counts: nothing, outcome: "incomplete", dailyValues: "failed" },
        "not everything was synced · daily values not all sent, tried again with the next sync",
      ],
    ])("tells the result %j", (over, text) => {
      const state = after(over);
      expect(state.text).toBe(`iPhone synced 2 min ago · ${text}`);
      expect(state.hasFailed).toBe(over.outcome === "incomplete");
      expect(state.isCurrent).toBe(over.outcome !== "incomplete");
    });

    it("tells that it was interrupted, and nothing of what was exchanged", () => {
      expect(after({ outcome: "interrupted" })).toMatchObject({
        text: "Sync interrupted 2 min ago",
        hasFailed: true,
        isCurrent: false,
      });
    });

    it("tells it also if the time couldn't be stored", () => {
      const state = syncState({ ...status(null), lastResult: result() }, NOW);
      expect(state.text).toMatch(/^iPhone synced 2 min ago · 12 from/);
    });
  });

  it("follows what the backend tells, and asks how it ended", () => {
    query.data = undefined;
    useSyncState();
    query.tell!({ payload: progress() });
    expect(query.data).toBeUndefined();
    query.data = status(NOW - 60);
    query.tell!({ payload: progress() });
    expect(useSyncState()?.text).toBe("Syncing activities 12/40");
    expect(query.invalidated).toEqual([]);
    query.tell!({ payload: null });
    expect(query.invalidated).toEqual([{ queryKey: ["iphone"] }]);
  });

  it("is asked for again and again, but not after an error", () => {
    query.data = undefined;
    expect(useSyncState()).toBeNull();
    query.data = status(NOW - 60);
    expect(useSyncState()?.text).toBe("iPhone synced 1 min ago");
    const interval = query.options.refetchInterval;
    expect(interval({ state: { status: "success" } })).toBe(5_000);
    expect(interval({ state: { status: "error" } })).toBe(false);
  });
});

describe("the title above the iPhone", () => {
  const error: IphoneError = {
    step: "goals",
    path: "GET /v1/goals",
    status: 500,
    message: "disk full",
    time: NOW,
  };
  const ended = (outcome: IphoneSyncResult["outcome"]) => ({ outcome }) as IphoneSyncResult;
  it.each<[string, Partial<IphoneStatus>]>([
    ["No iPhone paired", { paired: null }],
    ["Not synced yet", { paired: { name: "iPhone", pairedAt: NOW, lastSync: null } }],
    ["Synced", {}],
    ["Syncing…", { syncing: progress(), lastError: error }],
    ["Everything is synced", { lastResult: ended("complete") }],
    ["Not everything was synced", { lastResult: ended("incomplete") }],
    ["Not everything was synced", { lastError: error }],
    ["Sync interrupted", { lastResult: ended("interrupted"), lastError: error }],
  ])("is “%s”", (title, over) => {
    expect(syncTitle({ ...status(NOW - 60), ...over })).toBe(title);
  });
});
