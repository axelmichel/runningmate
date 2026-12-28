import { describe, expect, it, vi } from "vitest";

import type { IphoneError } from "@/bindings/IphoneError";

const query = vi.hoisted(() => ({
  data: undefined as unknown,
  options: {} as { refetchInterval: (query: { state: { status: string } }) => number | false },
}));
vi.mock("@tanstack/react-query", () => ({
  useQuery: (options: typeof query.options) => {
    query.options = options;
    return { data: query.data };
  },
}));
vi.mock("@/hooks/use-now", () => ({ useNow: () => NOW }));

const NOW = 1_790_000_000;
const { syncState, useSyncState } = await import("./sync-state");

const status = (lastSync: number | null, on = true) => ({
  on,
  paired: { name: "iPhone", pairedAt: NOW - 90 * 86_400, lastSync },
  request: null,
  failure: null,
  lastError: null as IphoneError | null,
});

describe("the state of the sync", () => {
  it("is that no iPhone is paired", () => {
    const none = { on: true, paired: null, request: null, failure: null, lastError: null };
    expect(syncState(none, NOW)).toEqual({
      text: "No iPhone paired",
      hasFailed: false,
      isCurrent: false,
      isPaired: false,
      hasSynced: false,
    });
  });

  it("is that the iPhone hasn't synced yet", () => {
    expect(syncState(status(null), NOW)).toEqual({
      text: "iPhone paired, not synced yet",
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

  it("is asked for again and again, but not after an error", () => {
    query.data = undefined;
    expect(useSyncState()).toBeNull();
    query.data = status(NOW - 60);
    expect(useSyncState()?.text).toBe("iPhone synced 1 min ago");
    const interval = query.options.refetchInterval;
    expect(interval({ state: { status: "success" } })).toBe(30_000);
    expect(interval({ state: { status: "error" } })).toBe(false);
  });
});
