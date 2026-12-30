import { beforeEach, describe, expect, it, vi } from "vitest";

import type { ImportSummary } from "@/bindings/ImportSummary";
import { close, show } from "@/test/app-window";
import { calls, outdated, resetBackend } from "@/test/backend";

import type { ImportRuns } from "./use-import-runs";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("@tanstack/react-query", async () => (await import("@/test/backend")).queries);
vi.mock("@tauri-apps/api/core", async () => ({
  invoke: (await import("@/test/backend")).command,
}));
const listeners = vi.hoisted(() => new Map<string, (event: { payload: unknown }) => void>());
vi.mock("@tauri-apps/api/event", () => ({
  listen: async (name: string, tell: (event: { payload: unknown }) => void) => {
    listeners.set(name, tell);
    return () => listeners.delete(name);
  },
}));

const { ImportRunsProvider } = await import("./import-runs-provider");
const { useImportRuns } = await import("./use-import-runs");

let runs: ImportRuns;
const tell = (current: ImportRuns) => void (runs = current);
function Page() {
  tell(useImportRuns());
  return null;
}
const now = () => {
  show(
    <ImportRunsProvider>
      <Page />
    </ImportRunsProvider>,
  );
  return runs;
};
const SUMMARY = { imported: 1 } as unknown as ImportSummary;

/** A command that goes on until it is told to end. */
function command() {
  let end!: { done: (summary: ImportSummary) => void; failed: (error: unknown) => void };
  const run = vi.fn(() => new Promise<ImportSummary>((done, failed) => (end = { done, failed })));
  return { run, done: () => end.done(SUMMARY), failed: (error: string) => end.failed(error) };
}
const begun = (run: () => unknown) =>
  vi.waitFor(() => {
    expect(run).toHaveBeenCalledOnce();
  });

beforeEach(() => {
  close();
  resetBackend();
  listeners.clear();
});

describe("the runs of imports, syncs and uploads", () => {
  it("collect what is reported until the end, then refresh what they changed", async () => {
    const folder = command();
    const run = now().start("folder", folder.run);
    expect(now().running).toBe("folder");
    await begun(folder.run);
    listeners.get("import://reading")!({ payload: { done: 1, total: 2 } });
    listeners.get("import://progress")!({ payload: { file: "a.fit" } });
    listeners.get("import://progress")!({ payload: { file: "b.fit" } });
    expect(now().runs.folder).toMatchObject({
      running: true,
      reading: { done: 1, total: 2 },
      log: [{ file: "a.fit" }, { file: "b.fit" }],
    });
    expect(outdated).toEqual([]);
    folder.done();
    await run;
    expect(now().running).toBeNull();
    expect(now().runs.folder).toMatchObject({ running: false, summary: SUMMARY, error: null });
    expect(outdated).toEqual(
      expect.arrayContaining([
        "activities",
        "folderSync",
        "garmin",
        "garminCandidates",
        "training",
        "goals",
        "segmentEfforts",
      ]),
    );
    expect(listeners.size).toBe(0);
  });

  it("don't start while another one goes on, not even at the same moment", async () => {
    const [folder, files] = [command(), command()];
    const { start } = now();
    const first = start("folder", folder.run);
    await start("files", files.run);
    await now().start("files", files.run);
    expect(files.run).not.toHaveBeenCalled();
    expect(Object.keys(now().runs)).toEqual(["folder"]);
    await begun(folder.run);
    folder.done();
    await first;
    const second = now().start("files", files.run);
    await begun(files.run);
    files.done();
    await second;
    // What came of the first is still there.
    expect(Object.keys(now().runs)).toEqual(["folder", "files"]);
  });

  it("say how they ended, or that they didn't start, and when none goes on", async () => {
    await now().idle();
    const folder = command();
    const run = now().start("folder", folder.run);
    expect(await now().start("files", folder.run)).toBeNull();
    let isIdle = false;
    void now()
      .idle()
      .then(() => (isIdle = true));
    await begun(folder.run);
    expect(isIdle).toBe(false);
    folder.failed("no connection");
    expect(await run).toEqual({ error: "no connection" });
    await vi.waitFor(() => expect(isIdle).toBe(true));
    expect(await now().start("files", async () => SUMMARY)).toEqual({ error: null });
  });

  it("tell why one failed, and let the next one start afresh", async () => {
    const garmin = command();
    const run = now().start("garminImport", garmin.run);
    await begun(garmin.run);
    garmin.failed("no connection");
    await run;
    expect(now().runs.garminImport).toMatchObject({ running: false, error: "no connection" });
    expect(outdated).toContain("activities");
    const again = command();
    void now().start("garminImport", again.run);
    expect(now().runs.garminImport).toMatchObject({ running: true, error: null, log: [] });
  });

  it("are stopped after the current file, if one goes on", async () => {
    now().cancel();
    expect(calls).toEqual([]);
    const folder = command();
    const run = now().start("folder", folder.run);
    await begun(folder.run);
    now().cancel();
    expect(calls).toMatchObject([["cancel_import", undefined]]);
    expect(now().runs.folder).toMatchObject({ running: true, cancelling: true });
    folder.done();
    await run;
    expect(now().runs.folder!.running).toBe(false);
  });

  it("are forgotten one by one", async () => {
    const [folder, files] = [command(), command()];
    for (const [kind, { run, done }] of [
      ["folder", folder],
      ["files", files],
    ] as const) {
      const going = now().start(kind, run);
      await begun(run);
      done();
      await going;
    }
    now().forget("folder");
    expect(now().runs.folder).toBeUndefined();
    expect(now().runs.files).toBeDefined();
  });

  it("are only there around the pages", () => {
    expect(() => show(<Page />)).toThrow("ImportRunsProvider");
  });
});
