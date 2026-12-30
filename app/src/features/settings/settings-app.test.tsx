import type { ReactNode } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { StorageInfo } from "@/bindings/StorageInfo";
import type { SystemSettings } from "@/bindings/SystemSettings";
import i18n, { setLanguage } from "@/i18n";
import { close, element, elements, openWindow, show } from "@/test/app-window";
import {
  answers,
  asked,
  calls,
  loaded,
  queues,
  resetBackend,
  stored,
  textOf,
} from "@/test/backend";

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
  DialogFrame: ({ title, description, actions, children }: Record<string, ReactNode>) => (
    <>
      {title}
      {description}
      {children}
      {actions}
    </>
  ),
}));
const setTheme = vi.hoisted(() => vi.fn());
vi.mock("@/hooks/use-theme", () => ({ useTheme: () => ({ setTheme }) }));
const toast = vi.hoisted(() => ({ error: vi.fn(), success: vi.fn() }));
vi.mock("sonner", () => ({ toast }));

const { Choices } = await import("@/components/choice");
const { DialogFrame } = await import("@/components/dialog-frame");
const { ActionRow, RadioRows, SelectRow, SwitchRow } = await import("@/components/form-parts");
const { MoreLink } = await import("@/features/calendar/section");
const { StepperRow } = await import("@/components/stepper-row");
const { AlertDialogAction } = await import("@/components/ui/alert-dialog");
const { Button } = await import("@/components/ui/button");
const { Checkbox } = await import("@/components/ui/checkbox");
const { Select } = await import("@/components/ui/select");
const { DetailsSection } = await import("./details-section");
const { ZonesSection } = await import("./zones-section");
const { AppSection } = await import("./app-section");
const { EquipmentList } = await import("./equipment-list");
const { PanelSection } = await import("./panel-section");
const { SettingsPage } = await import("./settings-page");
const { useSettings } = await import("./use-settings");

const SETTINGS: SystemSettings = {
  language: "en",
  measures: "metric",
  layout: "system",
  ai_enabled: true,
  ai_url: "http://localhost:11434",
  ai_model: "qwen2.5:14b",
  ai_period_weeks: 4,
  activity_panel_hidden: { running: ["weather"], cycling: [], walking: [] },
  location_lookup: true,
  photo_size: "recommended",
  keep_in_sync: false,
};
const USER = { hrMin: 50, hrMax: 185, zoneMethod: "percentMax", customZones: null, zones: null };
const MB = 1024 * 1024;
const STORAGE: StorageInfo = {
  dataDir: "/data",
  mediaFiles: 1200,
  mediaSize: 300 * MB,
  activityFiles: 1,
  activitySize: 150 * MB,
  keptOriginals: 0,
  keptOriginalsSize: 0,
  totalSize: 500 * MB,
};
const onSave = vi.fn();
const open = (page: ReactNode) => textOf(show(page));
const text = () => textOf(show());
type Handler = (...values: unknown[]) => void;
const row = (type: unknown, label: string) =>
  element((e) => e.type === type && e.props.label === label).props;
/** Does what a part does with one of its properties, and waits for the backend. */
const act = async (props: object, name: string, ...values: unknown[]) => {
  ((props as Record<string, unknown>)[name] as Handler)(...values);
  await new Promise((resolve) => setTimeout(resolve));
  return text();
};
const button = (label: string) =>
  element((e) => e.type === Button && e.props.children === label).props;
const submit = () => act(element((e) => e.type === DialogFrame).props, "onSubmit");
const app = (settings: Partial<SystemSettings> = {}) =>
  open(<AppSection settings={{ ...SETTINGS, ...settings }} onSave={onSave} />);

let storage: Map<string, string>;
beforeEach(() => {
  close();
  resetBackend();
  vi.clearAllMocks();
  storage = openWindow(1440).storage;
  Object.assign(loaded, {
    settings: SETTINGS,
    storage: STORAGE,
    photosToShrink: { photos: 0, bytes: 0 },
    dailyValues: { days: 3, asOf: 1_700_000_000, last: null, hasValues: true },
  });
});

describe("the page of the settings", () => {
  it("has everything of the user and of the app", () => {
    Object.assign(loaded, { user: USER, "equipment/shoe": [], "equipment/bike": [] });
    const page = open(<SettingsPage />);
    for (const part of [
      "About you",
      "Heart rate",
      "Only on the Mac",
      "Heart rate zones",
      "Method",
      "Shoes",
      "Bikes",
      "App",
      "Fields per sport",
    ])
      expect(page).toContain(`|${part}|`);
  });

  it("saves what is changed in each part", async () => {
    Object.assign(loaded, { user: USER, "equipment/shoe": [], "equipment/bike": [] });
    open(<SettingsPage />);
    const change = (part: unknown, by: object) =>
      act(element((e) => e.type === part).props, "onSave", by);
    await change(DetailsSection, { weight: 71 });
    await change(ZonesSection, { zoneMethod: "karvonen" });
    await change(AppSection, { location_lookup: false });
    await change(PanelSection, { language: "fr" });
    expect(calls).toMatchObject([
      ["save_user", { input: { weight: 71 } }],
      ["save_heart_rate_zones", { input: { method: "karvonen" } }],
      ["save_settings", { settings: { location_lookup: false } }],
      ["save_settings", { settings: { language: "fr" } }],
    ]);
    // One after another, so that none takes back what the one before changed.
    expect([...queues]).toEqual(expect.arrayContaining(["user", "settings"]));
  });

  it("tells why the settings of the app aren't known", () => {
    loaded.settings = new Error("unreadable");
    expect(open(<SettingsPage />)).toContain("unreadable");
  });

  it("offers no details to change while they aren't known, and tells why", () => {
    expect(open(<SettingsPage />)).not.toContain("About you");
    expect(asked["zonePreview/custom"].enabled).toBe(false);
    close();
    loaded.user = new Error("no database");
    const page = open(<SettingsPage />);
    expect(page).toContain("no database");
    expect(page).not.toContain("About you");
    expect(page).toContain("|App|");
  });

  it("saves a change on top of what is saved by then", async () => {
    let save!: ReturnType<typeof useSettings>["save"];
    function Page() {
      save = useSettings().save;
      return null;
    }
    open(<Page />);
    loaded.settings = { ...SETTINGS, language: "de" };
    answers.save_settings = { ...SETTINGS, layout: "dark", language: "de" };
    save.mutate({ layout: "dark" });
    save.mutate((current) => ({ ai_model: `${current.language}-model` }));
    await vi.waitFor(() => expect(setTheme).toHaveBeenCalledWith("dark"));
    await vi.waitFor(() => expect(i18n.language).toBe("de"));
    setLanguage("en");
    expect(calls).toEqual([
      ["save_settings", { settings: { ...SETTINGS, language: "de", layout: "dark" } }],
      ["save_settings", { settings: { ...SETTINGS, language: "de", ai_model: "de-model" } }],
    ]);
  });
});

it("tells when a setting couldn't be saved", async () => {
  answers.save_settings = new Error("disk full");
  open(<SettingsPage />);
  await act(element((e) => e.type === AppSection).props, "onSave", { layout: "dark" });
  expect(toast.error).toHaveBeenCalledWith("Could not save settings: Error: disk full");
  expect(setTheme).not.toHaveBeenCalled();
});

describe("how the app behaves", () => {
  it("changes at once", async () => {
    app();
    await act(row(SelectRow, "Language"), "onChange", "fr");
    expect(onSave).toHaveBeenLastCalledWith({ language: "fr" });
    await act(row(SelectRow, "Appearance"), "onChange", "dark");
    expect(onSave).toHaveBeenLastCalledWith({ layout: "dark" });
    await act(row(SwitchRow, "Look up place names"), "onChange", false);
    expect(onSave).toHaveBeenLastCalledWith({ location_lookup: false });
    onSave.mockClear();
    expect(row(SelectRow, "Photos from files").value).toBe("ask");
    await act(row(SelectRow, "Photos from files"), "onChange", "link");
    expect(row(SelectRow, "Photos from files").value).toBe("link");
    expect(storage.get("runningmate-media-mode")).toBe("link");
    expect(onSave).not.toHaveBeenCalled();
  });

  it.each<[string, Partial<SystemSettings>]>([
    ["On · local", {}],
    ["On · local", { ai_url: "http://127.0.0.1:11434" }],
    ["On", { ai_url: "http://studio.local:11434" }],
    ["On", { ai_url: "studio" }],
    ["No model chosen", { ai_model: "" }],
    ["Off", { ai_enabled: false, ai_model: "" }],
  ])("tells whether summaries are written: %s", (state, settings) => {
    expect(app(settings)).toContain(`|Summaries (AI)|${state}|Storage and photo size|500 MB|`);
  });
});

describe("the fields per sport", () => {
  it("are chosen for each sport on its own", async () => {
    open(<PanelSection settings={SETTINGS} onSave={onSave} />);
    const box = (label: string) =>
      element((e) => e.type === Checkbox && e.props["aria-label"] === label).props;
    expect(elements((e) => e.type === Checkbox)).toHaveLength(18);
    expect(box("Weather · Running").checked).toBe(false);
    expect(box("Weather · Cycling").checked).toBe(true);
    await act(box("Best segments · Running"), "onCheckedChange", false);
    const change = onSave.mock.lastCall![0] as (current: SystemSettings) => unknown;
    expect(change(SETTINGS)).toEqual({
      activity_panel_hidden: { running: ["weather", "best"], cycling: [], walking: [] },
    });
  });
});

describe("the summaries", () => {
  const dialog = async (settings: Partial<SystemSettings> = {}) => {
    app(settings);
    return act(row(ActionRow, "Summaries (AI)"), "onClick");
  };
  const url = (value: string) =>
    act(element((e) => e.type === "input" && e.props.id === "ai-url").props, "onChange", {
      target: { value },
    });
  const model = () => element((e) => e.type === Select && "disabled" in e.props);
  const leave = () =>
    act(element((e) => e.type === "input" && e.props.id === "ai-url").props, "onBlur");

  it("are switched on, with a period to compare with", async () => {
    await dialog();
    await act(row(SwitchRow, "Write summaries"), "onChange", false);
    expect(onSave).toHaveBeenLastCalledWith({ ai_enabled: false });
    const weeks = element((e) => e.type === Choices).props;
    expect(weeks.value).toBe(4);
    await act(weeks, "onChange", 8);
    expect(onSave).toHaveBeenLastCalledWith({ ai_period_weeks: 8 });
  });

  it("ask the server typed for its models", async () => {
    await dialog();
    answers.ai_models = ["gemma3:12b", "qwen2.5:14b"];
    await url("http://studio.local:11434/ ");
    await leave();
    expect(onSave).toHaveBeenCalledExactlyOnceWith({ ai_url: "http://studio.local:11434" });
    const { value } = element((e) => e.type === "input" && e.props.id === "ai-url").props;
    expect(value).toBe("http://studio.local:11434");
    await act(button("Load models"), "onClick");
    expect(calls).toContainEqual(["ai_models", { url: "http://studio.local:11434" }]);
    expect(text()).toContain("|Connected, 2 models found|");
    // They say nothing about another server.
    expect(await url("http://other.local")).not.toContain("Connected");
    answers.ai_models = [];
    expect(await act(button("Load models"), "onClick")).toContain("No models installed.");
    answers.ai_models = new Error("refused");
    await act(button("Load models"), "onClick");
    expect(toast.error).toHaveBeenCalledWith("Could not reach Ollama: Error: refused");
  });

  it("keep the chosen model to pick without a list, and need one otherwise", async () => {
    expect(await dialog()).toContain("work well.");
    expect(model().props).toMatchObject({
      value: "qwen2.5:14b",
      disabled: false,
    });
    await act(model().props, "onValueChange", "gemma3:12b");
    expect(onSave).toHaveBeenLastCalledWith({ ai_model: "gemma3:12b" });
    close();
    await dialog({ ai_model: "" });
    expect(model().props.disabled).toBe(true);
  });

  it("save an address that is still being typed when closed", async () => {
    await dialog();
    await url("http://studio.local:11434");
    expect(onSave).not.toHaveBeenCalled();
    await act(element((e) => e.type === DialogFrame).props, "onClose");
    expect(onSave).toHaveBeenCalledExactlyOnceWith({ ai_url: "http://studio.local:11434" });
    expect(elements((e) => e.type === DialogFrame)).toEqual([]);
  });

  it("save nothing when closed as they are", async () => {
    await dialog();
    await submit();
    expect(onSave).not.toHaveBeenCalled();
  });
});

describe("the storage", () => {
  const dialog = async (info: Partial<StorageInfo> = {}, settings = {}) => {
    loaded.storage = { ...STORAGE, ...info };
    app(settings);
    return act(row(ActionRow, "Storage and photo size"), "onClick");
  };

  it("is divided into parts that add up", async () => {
    const page = await dialog();
    expect(page).toContain(
      "|500 MB|/data|Photos and videos|1,200 files|300 MB|Activity files|1 file|150 MB|Database and other|50.0 MB|",
    );
    close();
    expect(await dialog({ keptOriginals: 2, keptOriginalsSize: MB })).toContain(
      "1 file · including 2 originals kept by fixes (1.0 MB)",
    );
  });

  it("limits the size of photos, and shrinks those stored", async () => {
    loaded.photosToShrink = { photos: 86, bytes: 410 * MB };
    expect(await dialog()).toContain(
      "86 stored photos are larger than this size (410 MB together).",
    );
    expect(button("Shrink…").disabled).toBe(false);
    await act(element((e) => e.type === RadioRows).props, "onChange", "small");
    expect(onSave).toHaveBeenCalledExactlyOnceWith({ photo_size: "small" });
    close();
    loaded.photosToShrink = { photos: 0, bytes: 0 };
    expect(await dialog()).toContain("All stored photos fit this size.");
    expect(button("Shrink…").disabled).toBe(true);
    close();
    expect(await dialog({}, { photo_size: "original" })).not.toContain("Shrink");
  });

  it("holds the daily values, which can be deleted", async () => {
    expect(await dialog()).toContain("|Daily values from the iPhone|");
    expect(button("Delete…").disabled).toBe(false);
  });
});

describe("shoes and bikes", () => {
  const SHOE = { id: 1, name: "Blue", distance: 412.4, weight: null, inUse: true };
  const BIKE = { id: 7, name: "Road", distance: 2140, weight: 8.4, inUse: false };
  const list = (kind: "shoe" | "bike", items: object[]) => {
    loaded[`equipment/${kind}`] = items;
    return open(<EquipmentList kind={kind} />);
  };
  const type = (value: string) =>
    act(element((e) => e.type === "input" && e.props["aria-label"] === "Name").props, "onChange", {
      target: { value },
    });

  it("are listed with their distance, those no longer used, too", () => {
    expect(list("shoe", [SHOE])).toContain("|Shoes|Add|Blue|In use|412 km|");
    close();
    expect(list("bike", [BIKE])).toContain("|Road|No longer in use · 8.4 kg|2,140 km|");
    close();
    expect(list("bike", [])).toContain("|No bikes yet.|");
  });

  it("are added with a name, and bikes with a weight if it is known", async () => {
    list("bike", []);
    await act(element((e) => e.type === MoreLink).props, "onClick");
    await submit();
    expect(calls).toEqual([]);
    await type(" Gravel ");
    answers.add_equipment = [BIKE];
    await act(element((e) => e.type === StepperRow).props, "onChange", 50);
    expect(text()).toContain("Weight in kg, above 0 and below 50.");
    await submit();
    expect(calls).toEqual([]);
    await act(element((e) => e.type === StepperRow).props, "onChange", 9.200000000000001);
    await submit();
    expect(calls).toEqual([
      ["add_equipment", { kind: "bike", name: "Gravel", weight: 9.2, inUse: true }],
    ]);
    expect(stored["equipment/bike"]).toEqual([BIKE]);
    expect(elements((e) => e.type === DialogFrame)).toEqual([]);
  });

  it("are renamed and retired, keeping the rest", async () => {
    list("bike", [BIKE]);
    await act(row(ActionRow, "Road"), "onClick");
    await type("Race");
    await act(row(SwitchRow, "In use"), "onChange", true);
    await submit();
    expect(calls).toEqual([
      ["update_equipment", { kind: "bike", id: 7, name: "Race", weight: 8.4, inUse: true }],
    ]);
    close();
    calls.length = 0;
    list("shoe", [SHOE]);
    expect(await act(row(ActionRow, "Blue"), "onClick")).toContain("Offered for new activities");
    expect(elements((e) => e.type === StepperRow)).toEqual([]);
    await act(row(SwitchRow, "In use"), "onChange", false);
    expect(text()).toContain("isn't offered for new activities".replace("'", "&#x27;"));
    await submit();
    expect(calls).toEqual([
      ["update_equipment", { kind: "shoe", id: 1, name: "Blue", weight: null, inUse: false }],
    ]);
  });

  it("are deleted after a question", async () => {
    list("shoe", [SHOE]);
    await act(row(ActionRow, "Blue"), "onClick");
    await act(button("Delete…"), "onClick");
    expect(calls).toEqual([]);
    await act(element((e) => e.type === AlertDialogAction).props, "onClick");
    expect(calls).toEqual([["delete_equipment", { kind: "shoe", id: 1 }]]);
    expect(elements((e) => e.type === DialogFrame)).toEqual([]);
  });
});
