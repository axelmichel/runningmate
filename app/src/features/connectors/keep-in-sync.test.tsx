import { beforeEach, describe, expect, it, vi } from "vitest";

import type { ImportRuns } from "@/features/import/use-import-runs";
import { close, element, show } from "@/test/app-window";
import { answers, calls, loaded, resetBackend, textOf } from "@/test/backend";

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
vi.mock("@tauri-apps/api/event", () => ({ listen: async () => () => {} }));
vi.mock("@/hooks/use-theme", () => ({ useTheme: () => ({ setTheme: () => {} }) }));
vi.mock("sonner", () => ({ toast: { error: vi.fn() } }));

const { SwitchRow } = await import("@/components/form-parts");
const { ImportRunsProvider } = await import("@/features/import/import-runs-provider");
const { useImportRuns } = await import("@/features/import/use-import-runs");
const { KeepInSync } = await import("./keep-in-sync-row");
const { SyncOnOpen } = await import("./sync-on-open");
const { defaultPeriods, stopSyncing } = await import("./keep-in-sync");

let runs: ImportRuns;
const tell = (current: ImportRuns) => void (runs = current);
function Probe() {
  tell(useImportRuns());
  return null;
}
let periods = defaultPeriods();
let onOpen = false;
const render = () =>
  textOf(
    show(
      <ImportRunsProvider>
        {onOpen && <SyncOnOpen />}
        <Probe />
        <KeepInSync periods={periods} />
      </ImportRunsProvider>,
    ),
  );
/** Lets the backend answer, and renders what came of it. */
const settle = async () => {
  for (let i = 0; i < 5; i++) {
    await new Promise((resolve) => setTimeout(resolve));
    render();
  }
};
const row = () => element((e) => e.type === SwitchRow).props;
const flip = async (isOn: boolean) => {
  answers.save_settings = { keep_in_sync: isOn, layout: "system", language: "en" };
  (row().onChange as (isOn: boolean) => void)(isOn);
  await settle();
};
const open = async () => {
  onOpen = true;
  render();
  await settle();
};
const STARTS = ["garmin_sync", "garmin_upload", "sync_folder"];
const started = () => calls.map(([name]) => name).filter((name) => STARTS.includes(name));
const argsOf = (name: string) => calls.find(([called]) => called === name)?.[1];
/** An answer that is given only when told to. */
function later() {
  let done!: () => void;
  let failed!: (error: unknown) => void;
  const answer = new Promise((resolve, reject) => {
    done = () => resolve({});
    failed = reject;
  });
  return { answer, done, failed };
}

const SIGNED_IN = { signedIn: true, lastSync: null, lastRun: null };
const FOLDER = { folder: "/exports/watch", lastSync: null, newFiles: ["a.fit"] };

beforeEach(() => {
  close();
  stopSyncing();
  resetBackend();
  onOpen = false;
  periods = defaultPeriods();
  loaded.settings = { keep_in_sync: false };
  Object.assign(answers, {
    get_settings: { keep_in_sync: true },
    garmin_status: SIGNED_IN,
    garmin_export_candidates: [{ id: 3 }, { id: 5 }],
    folder_sync_status: FOLDER,
  });
});

describe("opening the app", () => {
  it("imports from Garmin Connect, uploads to it and syncs the folder, one after the other", async () => {
    const [imported, uploaded] = [later(), later()];
    answers.garmin_sync = imported.answer;
    answers.garmin_upload = uploaded.answer;
    await open();
    expect(started()).toEqual(["garmin_sync"]);
    expect(runs.running).toBe("garminImport");
    imported.done();
    await settle();
    expect(started()).toEqual(["garmin_sync", "garmin_upload"]);
    expect(runs.running).toBe("garminUpload");
    uploaded.done();
    await settle();
    expect(started()).toEqual(STARTS);
    expect(Object.keys(runs.runs)).toEqual(["garminImport", "garminUpload", "folder"]);
    expect(argsOf("garmin_sync")).toEqual({ range: {} });
    expect(argsOf("garmin_upload")).toEqual({ ids: [3, 5] });
    expect(argsOf("sync_folder")).toEqual({ range: {} });
    const days =
      (Date.now() / 1000 - (argsOf("garmin_export_candidates") as never)["since"]) / 86_400;
    expect(Math.floor(days)).toBe(30);
  });

  it.each([
    ["it is off", { get_settings: { keep_in_sync: false } }, []],
    ["the settings can't be read", { get_settings: new Error("unreadable") }, []],
    ["not signed in", { garmin_status: { signedIn: false } }, ["sync_folder"]],
    [
      "no folder is chosen",
      { folder_sync_status: { folder: null, newFiles: [] } },
      ["garmin_sync", "garmin_upload"],
    ],
    [
      "the folder has nothing new",
      { folder_sync_status: { ...FOLDER, newFiles: [] } },
      ["garmin_sync", "garmin_upload"],
    ],
    [
      "there is nothing to upload",
      { garmin_export_candidates: [] },
      ["garmin_sync", "sync_folder"],
    ],
    ["the import fails", { garmin_sync: new Error("offline") }, STARTS],
    ["the upload fails", { garmin_upload: new Error("offline") }, STARTS],
    [
      "Garmin refuses the sign-in",
      { garmin_sync: new Error("garmin-sign-in-required") },
      ["garmin_sync", "sync_folder"],
    ],
  ])("when %s", async (_, given, expected) => {
    Object.assign(answers, given);
    await open();
    expect(started()).toEqual(expected);
  });

  it("tells in the row what couldn't be found out, and goes on", async () => {
    answers.garmin_status = new Error("no keychain");
    await open();
    expect(runs.runs.garminImport?.error).toBe("Error: no keychain");
    expect(runs.runs.garminUpload?.error).toBe("Error: no keychain");
    expect(started()).toEqual(["sync_folder"]);
  });

  it("asks again before each part, so signing out in between counts", async () => {
    const imported = later();
    answers.garmin_sync = imported.answer;
    await open();
    answers.garmin_status = { signedIn: false };
    imported.done();
    await settle();
    expect(started()).toEqual(["garmin_sync", "sync_folder"]);
  });
});

describe("the switch", () => {
  it("is off at first, and shows what is stored", () => {
    render();
    expect(row()).toMatchObject({ label: "Keep all in sync", isOn: false, disabled: false });
    loaded.settings = { keep_in_sync: true };
    render();
    expect(row().isOn).toBe(true);
    close();
    delete loaded.settings;
    render();
    expect(row()).toMatchObject({ isOn: false, disabled: true });
  });

  it("saves, and syncs right away with what is set up on the page", async () => {
    periods = {
      since: "2026-12-01",
      range: { from: "2026-12-02", to: "" },
      folderRange: { from: "", to: "2026-12-24" },
    };
    render();
    await flip(true);
    expect(argsOf("save_settings")).toEqual({ settings: { keep_in_sync: true } });
    expect(started()).toEqual(STARTS);
    const at = (...day: [number, number, number, number?, number?, number?]) =>
      new Date(...day).getTime() / 1000;
    expect(argsOf("garmin_sync")).toEqual({ range: { from: at(2026, 11, 2) } });
    expect(argsOf("garmin_export_candidates")).toEqual({ since: at(2026, 11, 1) });
    expect(argsOf("sync_folder")).toEqual({ range: { to: at(2026, 11, 24, 23, 59, 59) } });
  });

  it("uploads nothing while the day to upload from is none", async () => {
    periods = { ...periods, since: "" };
    render();
    await flip(true);
    expect(started()).toEqual(["garmin_sync", "sync_folder"]);
  });

  it("syncs nothing if it couldn't be saved", async () => {
    render();
    answers.save_settings = new Error("disk full");
    (row().onChange as (isOn: boolean) => void)(true);
    await settle();
    expect(started()).toEqual([]);
  });

  it("leaves Garmin Connect out once it has refused the sign-in", async () => {
    render();
    await runs.start("garminUpload", () => Promise.reject("garmin-sign-in-required"));
    render();
    await flip(true);
    expect(started()).toEqual(["sync_folder"]);
  });

  it("waits while another run goes on", async () => {
    const files = later();
    render();
    void runs.start("files", () => files.answer as never);
    render();
    await flip(true);
    expect(started()).toEqual([]);
    files.done();
    await settle();
    expect(started()).toEqual(STARTS);
  });

  it("doesn't lose a part to a run that gets in just before it", async () => {
    const files = later();
    const status = later();
    answers.garmin_status = status.answer.then(() => SIGNED_IN);
    render();
    await flip(true);
    void runs.start("files", () => files.answer as never);
    status.done();
    await settle();
    expect(started()).toEqual([]);
    files.done();
    await settle();
    expect(started()).toEqual(STARTS);
  });

  it("starts nothing more once switched off, and only once again when switched on", async () => {
    const imported = later();
    answers.garmin_sync = imported.answer;
    render();
    await flip(true);
    await flip(false);
    expect(calls.filter(([name]) => name === "save_settings").at(-1)?.[1]).toMatchObject({
      settings: { keep_in_sync: false },
    });
    imported.done();
    await settle();
    expect(started()).toEqual(["garmin_sync"]);

    calls.length = 0;
    const again = later();
    answers.garmin_sync = again.answer;
    await flip(true);
    await flip(true);
    again.done();
    await settle();
    // The running import and, once it is over, one round more.
    expect(started()).toEqual(["garmin_sync", "garmin_sync", "garmin_upload", "sync_folder"]);
  });
});
