import { QueryObserver, type QueryClient } from "@tanstack/react-query";
import { describe, expect, it, vi } from "vitest";

const listeners = new Map<string, () => void>();
vi.mock("@tauri-apps/api/event", () => ({
  listen: (event: string, handler: () => void) => {
    listeners.set(event, handler);
    return Promise.resolve(() => {});
  },
}));

// The app's start, without anything that needs a window.
let client: QueryClient | undefined;
vi.mock("react-dom/client", () => ({
  default: {
    createRoot: () => ({
      render: (tree: { props: { children: { props: { client: QueryClient } } } }) => {
        client = tree.props.children.props.client;
      },
    }),
  },
}));
vi.mock("../App", () => ({ default: () => null }));
vi.mock("@/features/detail/activity-window", () => ({ ActivityWindow: () => null }));
vi.mock("@/features/detail/unsaved-guard", () => ({ UnsavedGuardProvider: () => null }));
vi.stubGlobal("location", { search: "" });
vi.mock("@/components/theme-provider", () => ({ ThemeProvider: () => null }));
vi.mock("@/components/ui/sonner", () => ({ Toaster: () => null }));
vi.mock("@/components/ui/tooltip", () => ({ TooltipProvider: () => null }));
vi.mock("@/i18n", () => ({}));
vi.stubGlobal("document", { getElementById: () => null });

await import("../main");

describe("data://changed", () => {
  it("reloads lists, dashboard and details but not the editors", () => {
    const stale = [
      ["activities", "feed", undefined],
      ["activity", 1],
      ["health", 0, 1],
      ["recentPhotos", 24],
      ["goals", "progress"],
    ];
    const kept = [
      ["fixSource", 1],
      ["pendingFixSource", "a"],
      ["routeAlongPaths", "Running"],
      ["libraryThumbnail", "a"],
      ["photosToShrink", "large"],
      ["series", 1],
    ];
    for (const key of [...stale, ...kept]) client!.setQueryData(key, []);
    const invalidated = (key: unknown[]) => client!.getQueryState(key)?.isInvalidated;

    listeners.get("data://changed")!();

    for (const key of stale) expect(invalidated(key), String(key)).toBe(true);
    for (const key of kept) expect(invalidated(key), String(key)).toBe(false);
  });

  it("loads again what was still loading for the first time", async () => {
    let finish = () => {};
    const load = vi.fn(
      () => new Promise<number>((resolve) => (finish = () => resolve(load.mock.calls.length))),
    );
    const open = { queryKey: ["routeHeatmap", "open"], queryFn: load, staleTime: Infinity };
    const stop = new QueryObserver(client!, open).subscribe(() => {});
    // Left before it was done, so it loads again when opened next.
    let finishLeft = () => {};
    const left = client!.fetchQuery({
      queryKey: ["routeHeatmap", "left"],
      queryFn: () => new Promise<number>((resolve) => (finishLeft = () => resolve(1))),
    });

    listeners.get("data://changed")!();
    expect(load).toHaveBeenCalledTimes(1);
    finish();
    finishLeft();
    await left;

    await vi.waitFor(() => expect(load).toHaveBeenCalledTimes(2));
    expect(client!.getQueryState(["routeHeatmap", "left"])?.isInvalidated).toBe(true);
    finish();
    stop();
  });

  it("loads a finished view exactly once more", async () => {
    const load = vi.fn(() => Promise.resolve(load.mock.calls.length));
    const open = { queryKey: ["gear"], queryFn: load, staleTime: Infinity };
    const stop = new QueryObserver(client!, open).subscribe(() => {});
    await vi.waitFor(() => expect(client!.getQueryData(["gear"])).toBe(1));

    listeners.get("data://changed")!();
    await new Promise((resolve) => setTimeout(resolve));

    expect(load).toHaveBeenCalledTimes(2);
    stop();
  });

  it("lets a running refresh finish and loads once more, and leaves failed loads be", async () => {
    const finish: (() => void)[] = [];
    const load = vi.fn(() => new Promise<number>((resolve) => finish.push(() => resolve(1))));
    client!.setQueryData(["gallery"], 0);
    const stop = new QueryObserver(client!, { queryKey: ["gallery"], queryFn: load }).subscribe(
      () => {},
    );
    let fail = () => {};
    const failing = client!.fetchQuery({
      queryKey: ["links", 1],
      queryFn: () => new Promise((_, reject) => (fail = () => reject(new Error("offline")))),
      retry: false,
    });
    const failed = expect(failing).rejects.toThrow("offline");
    await vi.waitFor(() => expect(load).toHaveBeenCalledTimes(1));
    const tick = () => new Promise((resolve) => setTimeout(resolve));

    // Two changes during one load.
    listeners.get("data://changed")!();
    listeners.get("data://changed")!();
    expect(load).toHaveBeenCalledTimes(1);
    fail();
    await failed;
    finish[0]();
    await tick();
    expect(load).toHaveBeenCalledTimes(2);
    finish[1]();
    await tick();

    expect(load).toHaveBeenCalledTimes(2);
    stop();
  });
});
