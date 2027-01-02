import type { ReactNode } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";

import {
  ImportRunsContext,
  type ImportRun,
  type ImportRuns,
} from "@/features/import/use-import-runs";
import { close, element, elements, show } from "@/test/app-window";
import { answers, asked, calls, loaded, outdated, resetBackend, textOf } from "@/test/backend";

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
// The window it stands in is a portal, which has no place without a browser.
vi.mock("@/components/dialog-frame", async (original) => ({
  ...(await original<object>()),
  DialogFrame: ({ open, title, description, actions, children }: Record<string, ReactNode>) =>
    open ? (
      <>
        {title}
        {description}
        {children}
        {actions}
      </>
    ) : null,
}));

const drop = vi.hoisted(() => ({
  files: (() => {}) as (files: string[]) => void,
  picked: null as unknown,
}));
vi.mock("@/hooks/use-file-drop", () => ({
  useFileDrop: (_: unknown, onDrop: typeof drop.files) => {
    drop.files = onDrop;
    return false;
  },
}));
vi.mock("@tauri-apps/plugin-dialog", () => ({ open: async () => drop.picked }));
const toast = vi.hoisted(() => ({ info: vi.fn(), success: vi.fn(), error: vi.fn() }));
vi.mock("sonner", () => ({ toast }));
vi.mock("@/hooks/use-theme", () => ({ useTheme: () => ({ setTheme: () => {} }) }));
// The map needs a browser.
vi.mock("@/features/detail/route-fix-editor", () => ({ RouteFixEditor: () => null }));

const { Button } = await import("@/components/ui/button");
const { ConnectionsPage } = await import("./connections-page");
const { FilesSection } = await import("./files-section");
const { FolderRow: Row } = await import("./folder-row");
const { GarminRow, GarminSection } = await import("./garmin-section");
const { PendingRoutes } = await import("./pending-routes");
const { RouteFixEditor } = await import("@/features/detail/route-fix-editor");
const { RangeFields } = await import("./range-fields");
const { KeepInSync } = await import("./keep-in-sync-row");
const { useGarmin } = await import("./use-garmin");

const { useState } = await import("react");
/** The row with its period, which the page holds. */
const FolderRow = () => {
  const [range, setRange] = useState({ from: "", to: "" });
  return <Row range={range} onRangeChange={setRange} />;
};

const RUN: ImportRun = {
  running: false,
  reading: null,
  log: [],
  summary: null,
  error: null,
  cancelling: false,
};
/** Runs the command at once, as the provider does while nothing else goes on. */
const start = vi.fn<ImportRuns["start"]>(async (_, command) => {
  await command();
  return { error: null };
});
const forget = vi.fn();
let runs: ImportRuns;
const open = (page: ReactNode) =>
  textOf(show(<ImportRunsContext value={runs}>{page}</ImportRunsContext>));
const text = () => textOf(show());
/** The first one: closed dialogs have theirs, too, below the page. */
const button = (label: string) =>
  elements((e) => e.type === Button && [e.props.children].flat().includes(label))[0].props;
const click = async (label: string) => {
  (button(label).onClick as () => void)();
  await new Promise((resolve) => setTimeout(resolve));
  return text();
};
const range = (from: string, to: string) => {
  const { onChange } = element((e) => e.type === RangeFields).props;
  (onChange as (range: object) => void)({ from, to });
  return text();
};

const GARMIN = { signedIn: true, lastSync: "2026-12-20", lastRun: null };
const FOLDER = { folder: "/exports/watch", lastSync: null, newFiles: ["a.fit", "b.fit"] };
const Garmin = () => {
  const garmin = useGarmin();
  return (
    <>
      <GarminSection garmin={garmin} />
      <GarminRow garmin={garmin} />
    </>
  );
};

beforeEach(() => {
  close();
  resetBackend();
  vi.clearAllMocks();
  drop.picked = null;
  runs = { runs: {}, running: null, start, idle: async () => {}, cancel: vi.fn(), forget };
  Object.assign(loaded, {
    garmin: GARMIN,
    today: Date.now(),
    garminCandidates: [{ id: 3 }, { id: 5 }],
    folderSync: FOLDER,
  });
});

describe("the page of the connections", () => {
  it("has the iPhone, every source and the files waiting for a route", () => {
    loaded.iphone = {
      on: true,
      paired: null,
      connected: false,
      syncWanted: false,
      request: null,
      failure: null,
      lastError: null,
      syncing: null,
      lastResult: null,
    };
    loaded.activities = [
      { fileId: "x", sport: "Running", viewMode: "Running", start: 0, duration: 60, distance: 5 },
    ];
    const page = open(<ConnectionsPage />);
    for (const part of ["No iPhone paired", "Garmin Connect", "Folder", "Files"])
      expect(page).toContain(`|${part}|`);
    expect(page).toContain("|Waiting for a route|");
    expect(page).toContain("Draw the route to import them.");
  });
});

describe("Keep all in sync", () => {
  it("is on the page, with the periods set up there", async () => {
    const periods = () => element((e) => e.type === KeepInSync).props.periods;
    loaded.settings = { keep_in_sync: false };
    expect(open(<ConnectionsPage />)).toContain("|Keep all in sync|");
    expect(periods()).toEqual({
      since: expect.stringMatching(/^\d{4}-\d\d-\d\d$/),
      range: { from: "", to: "" },
      folderRange: { from: "", to: "" },
    });
    // The folder's period is the one behind its own button.
    const setUp = element(
      (e) => e.props["aria-label"] === "Set up the folder" && e.type === Button,
    );
    (setUp.props.onClick as () => void)();
    text();
    const folder = elements((e) => e.type === RangeFields && e.props.id === "folder")[0];
    (folder.props.onChange as (range: object) => void)({ from: "2026-12-01", to: "" });
    text();
    expect(periods()).toMatchObject({ folderRange: { from: "2026-12-01", to: "" } });
  });
});

describe("a run", () => {
  it.each(["garminImport", "garminUpload", "files"] as const)(
    "of %s is told where it was started, and can be stopped there",
    async (kind) => {
      const page = kind === "files" ? <FilesSection /> : <Garmin />;
      runs.runs = { [kind]: { ...RUN, error: "disk full" } };
      expect(open(page)).toContain("disk full");
      close();
      runs.runs = { [kind]: { ...RUN, running: true } };
      open(page);
      await click("Cancel");
      expect(runs.cancel).toHaveBeenCalledOnce();
    },
  );
});

describe("drawing a route", () => {
  it("is waited for when the page is left", () => {
    loaded.activities = [
      { fileId: "x", sport: "Running", viewMode: "Running", start: 0, duration: 60, distance: 5 },
    ];
    loaded.pendingFixSource = {};
    answers.apply_pending_fix = { status: "imported" };
    open(<PendingRoutes />);
    (button("Draw").onClick as () => void)();
    text();
    const { onSave } = element((e) => e.type === RouteFixEditor).props;
    expect((onSave as (edits: unknown[]) => unknown)([])).toBeInstanceOf(Promise);
    expect(calls).toEqual([["apply_pending_fix", { fileId: "x", edits: [] }]]);
  });
});

describe("Garmin Connect", () => {
  it("tells the time of the last sync if it is known, else the day", () => {
    expect(open(<Garmin />)).toContain("|Last sync|Dec 20, 2026|");
    close();
    loaded.garmin = { ...GARMIN, lastRun: Math.floor(Date.now() / 1000) };
    expect(open(<Garmin />)).toContain("|Last sync|today, ");
  });

  it("offers to sign in, and nothing to exchange before that", () => {
    loaded.garmin = { signedIn: false, lastSync: null, lastRun: null };
    const page = open(<Garmin />);
    expect(page).toContain("|Not signed in|Sign in|");
    expect(page).not.toContain("Import now");
    const [, candidates] = Object.entries(asked).find(([key]) => key.startsWith("garminC"))!;
    expect(candidates.enabled).toBe(false);
  });

  it("imports what is new, or a period, and uploads what isn't there yet", async () => {
    const page = open(<Garmin />);
    expect(page).toContain("|Next import from|Dec 20, 2026|Ready to upload|2 activities|");
    await click("Import now");
    expect(start.mock.lastCall![0]).toBe("garminImport");
    expect(calls).toContainEqual(["garmin_sync", { range: {} }]);
    await click("Upload 2");
    expect(start.mock.lastCall![0]).toBe("garminUpload");
    expect(calls).toContainEqual(["garmin_upload", { ids: [3, 5] }]);
    await click("Set up");
    expect(range("2026-12-01", "")).toContain("|Import only|from Dec 1, 2026|");
    await click("Import now");
    expect(calls.at(-1)).toMatchObject(["garmin_sync", { range: { from: expect.any(Number) } }]);
  });

  it("has nothing to upload without such activities", () => {
    loaded.garminCandidates = [];
    open(<Garmin />);
    expect(button("Nothing to upload").disabled).toBe(true);
    expect(button("Import now").disabled).toBe(false);
  });

  it("asks to sign in again once Garmin refuses the stored sign-in", () => {
    runs.runs = { garminUpload: { ...RUN, error: "garmin-sign-in-required" } };
    const page = open(<Garmin />);
    expect(page).toContain("|Garmin asks you to sign in again|Sign in|");
    expect(page).not.toContain("Import now");
    // Another failure is no reason to.
    close();
    runs.runs = { garminUpload: { ...RUN, error: "no connection" } };
    expect(open(<Garmin />)).toContain("|Set up|");
  });

  it("forgets the account's runs when it signs out, but not while one goes on", async () => {
    open(<Garmin />);
    await click("Set up");
    await click("Sign out");
    expect(calls).toContainEqual(["garmin_sign_out", undefined]);
    expect(forget).toHaveBeenCalledWith("garminImport", "garminUpload");
    expect(outdated).toEqual(["garmin", "garminCandidates"]);
    close();
    runs.running = "folder";
    open(<Garmin />);
    await click("Set up");
    expect(button("Sign out").disabled).toBe(true);
    expect(button("Import now").disabled).toBe(true);
    expect(button("Upload 2").disabled).toBe(true);
  });

  it("asks for the code Garmin sends, then is signed in", async () => {
    loaded.garmin = { signedIn: false, lastSync: null, lastRun: null };
    open(<Garmin />);
    await click("Sign in");
    const type = (id: string, value: string) => {
      const { onChange } = element(
        (e) => e.props.id === id && e.props.onChange && typeof e.type !== "string",
      ).props;
      (onChange as (event: object) => void)({ target: { value } });
      return text();
    };
    const submit = async () => {
      const { onSubmit } = element((e) => e.props.onSubmit).props;
      (onSubmit as () => void)();
      await new Promise((resolve) => setTimeout(resolve));
      return text();
    };
    await submit();
    expect(calls).toEqual([]);
    type("garmin-user", "me@example.org");
    type("garmin-password", "secret");
    answers.garmin_sign_in = { status: "needsCode" };
    expect(await submit()).toContain("|Verification code|");
    type("garmin-code", "123456");
    await submit();
    expect(calls).toEqual([
      ["garmin_sign_in", { username: "me@example.org", password: "secret" }],
      ["garmin_submit_code", { code: "123456" }],
    ]);
    expect(forget).toHaveBeenCalledOnce();
    expect(outdated).toEqual(["garmin", "garminCandidates"]);
  });
});

describe("the folder", () => {
  it("is chosen first", async () => {
    loaded.folderSync = { folder: null, lastSync: null, newFiles: [] };
    const page = open(<FolderRow />);
    expect(page).toContain("Imports new TCX, GPX and FIT files");
    expect(page).not.toContain("|Sync|");
    drop.picked = "/exports/watch";
    await click("Choose…");
    expect(calls).toEqual([["set_sync_folder", { folder: "/exports/watch" }]]);
  });

  it("imports its new files, unless there are none or another run goes on", async () => {
    expect(open(<FolderRow />)).toContain("|watch · 2 new files|");
    await click("Sync");
    expect(start.mock.lastCall![0]).toBe("folder");
    expect(calls).toEqual([["sync_folder", { range: {} }]]);
    close();
    loaded.folderSync = { ...FOLDER, newFiles: [] };
    expect(open(<FolderRow />)).toContain("|watch · 0 new files|");
    expect(button("Sync").disabled).toBe(true);
    close();
    loaded.folderSync = FOLDER;
    runs.running = "garminImport";
    open(<FolderRow />);
    expect(button("Sync").disabled).toBe(true);
  });

  it("is limited to a period, and says so when it can't be used", async () => {
    open(<FolderRow />);
    expect(range("2026-12-01", "")).toContain("|watch · 2 new files · only from Dec 1, 2026|");
    await click("Sync");
    expect(calls).toMatchObject([["sync_folder", { range: { from: expect.any(Number) } }]]);
    drop.picked = "/gone";
    answers.set_sync_folder = new Error("no such folder");
    await click("Choose…");
    expect(toast.error).toHaveBeenCalledWith("Error: no such folder");
  });

  it("tells while it goes on, and what came of it", () => {
    runs.running = "folder";
    runs.runs = { folder: { ...RUN, running: true } };
    expect(open(<FolderRow />)).toContain("|Syncing…|");
    close();
    runs.running = null;
    runs.runs = { folder: { ...RUN, error: "disk full" } };
    expect(open(<FolderRow />)).toContain("disk full");
  });
});

describe("the files", () => {
  it("are imported when dropped, those that are activities", () => {
    open(<FilesSection />);
    drop.files(["/a/run.FIT", "/a/photo.jpg", "/a/ride.gpx"]);
    expect(calls).toEqual([["import_files", { paths: ["/a/run.FIT", "/a/ride.gpx"], range: {} }]]);
    drop.files(["/a/photo.jpg"]);
    expect(toast.info).toHaveBeenLastCalledWith("Only TCX, GPX and FIT files can be imported.");
    expect(start).toHaveBeenCalledOnce();
  });

  it("are imported when picked, within the period", async () => {
    open(<FilesSection />);
    await click("Choose files");
    expect(start).not.toHaveBeenCalled();
    const { onClick } = element((e) => e.props.label === "Limit the period").props;
    (onClick as () => void)();
    text();
    range("", "2026-12-24");
    expect(elements((e) => e.props.label === "until Dec 24, 2026")).toHaveLength(1);
    drop.picked = ["/a/run.tcx"];
    await click("Choose files");
    expect(calls).toMatchObject([
      ["import_files", { paths: ["/a/run.tcx"], range: { to: expect.any(Number) } }],
    ]);
  });

  it("wait while another run goes on", () => {
    runs.running = "folder";
    open(<FilesSection />);
    expect(button("Choose files").disabled).toBe(true);
    drop.files(["/a/run.fit"]);
    expect(start).not.toHaveBeenCalled();
    expect(toast.info).toHaveBeenCalledWith("Wait until the running import is over.");
  });
});
