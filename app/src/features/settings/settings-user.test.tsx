import type { ReactNode } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import type { User } from "@/bindings/User";
import type { ZonesPreview } from "@/bindings/ZonesPreview";
import { setLanguage } from "@/i18n";
import { close, element, elements, show } from "@/test/app-window";
import { asked, calls, loaded, resetBackend, textOf } from "@/test/backend";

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
vi.mock("@/features/dashboard/use-today", () => ({ useToday: () => new Date(2026, 11, 29) }));

const { DialogFrame } = await import("@/components/dialog-frame");
const { ActionRow, RadioRows } = await import("@/components/form-parts");
const { StepperRow } = await import("@/components/stepper-row");
const { Button } = await import("@/components/ui/button");
const { DetailsSection } = await import("./details-section");
const { ZonesSection } = await import("./zones-section");

const USER: User = {
  id: 1,
  name: "Me",
  weight: 70.5,
  height: 175,
  birthday: "1980-12-30",
  gender: "female",
  hrMin: null,
  hrMax: null,
  vo2max: 0,
  zoneMethod: "percentMax",
  customZones: null,
  zones: { floor: 93, upper: [112, 130, 149, 168, 187] },
};
const PREVIEW: ZonesPreview = {
  range: { min: 93, max: 187, source: "ageAndSex" },
  defaultMin: 93,
  defaultMax: 187,
  defaultSource: "ageAndSex",
  resting: { bpm: 60, source: "default" },
  zones: { floor: 93, upper: [112, 130, 149, 168, 187] },
  suggested: [112, 130, 149, 168, 187],
};
const onSave = vi.fn();
const details = (user: User | null = USER, preview: Partial<ZonesPreview> = {}) =>
  textOf(show(<DetailsSection user={user} preview={{ ...PREVIEW, ...preview }} onSave={onSave} />));
const zones = (user: User | null = USER, preview: Partial<ZonesPreview> = {}) =>
  textOf(show(<ZonesSection user={user} preview={{ ...PREVIEW, ...preview }} onSave={onSave} />));
const text = () => textOf(show());
const edit = (label: string) => {
  (element((e) => e.type === ActionRow && e.props.label === label).props.onClick as () => void)();
  return text();
};
const isOpen = () => elements((e) => e.type === DialogFrame).length > 0;
const stepper = (name: string) =>
  element((e) => e.type === StepperRow && e.props.name === name).props;
const step = (name: string, value: number | null) => {
  (stepper(name).onChange as (value: number | null) => void)(value);
  return text();
};
const type = (value: string) => {
  const { onChange } = element((e) => e.type === "input" && "aria-invalid" in e.props).props;
  (onChange as (event: object) => void)({ target: { value } });
  return text();
};
const choose = (value: string) => {
  (element((e) => e.type === RadioRows).props.onChange as (value: string) => void)(value);
  return text();
};
const click = (label: string) => {
  (element((e) => e.type === Button && e.props.children === label).props.onClick as () => void)();
  return text();
};
const submit = () => {
  (element((e) => e.type === DialogFrame).props.onSubmit as () => void)();
  return text();
};

beforeEach(() => {
  close();
  resetBackend();
  onSave.mockClear();
});
afterEach(() => setLanguage("en"));

describe("the details", () => {
  it("are all shown with what they are for, and asked for where one is missing", () => {
    const page = details({ ...USER, name: null, birthday: null, hrMax: 185 });
    expect(page).toContain(
      "|Birthday|For your zones and the comparison of your VO2max|Enter|Sex|For your zones and the comparison of your VO2max|Female|Weight|For calories and power|70.5 kg|",
    );
    expect(page).toContain("|Maximum heart rate|For zones and training effect|185 bpm|");
    // 0 is no VO2max, as earlier versions stored it.
    expect(page).toContain("|Only on the Mac|Name|Enter|Height|175 cm|Own VO2max|Enter|");
  });

  it("can all be entered before anything is known", () => {
    const page = details(null, { defaultMin: 90, defaultMax: 180, defaultSource: "fallback" });
    expect(page.match(/\|Enter/g)).toHaveLength(8);
    expect(page).toContain("Without an entry 180 bpm: birthday or sex is missing.");
    edit("Weight");
    step("Weight", 70);
    submit();
    expect(onSave).toHaveBeenCalledExactlyOnceWith({ weight: 70 });
  });

  it("tell which heart rates count without an entry", () => {
    const page = details();
    expect(page).toContain("Without an entry 187 bpm: from your age and sex.");
    expect(page).toContain("Without an entry 93 bpm: half of the maximum heart rate.");
  });

  it("tell the age, with the birthday written out in the app's language", () => {
    // The birthday is only tomorrow.
    expect(details()).toContain("|45 years old|Dec 30, 1980|");
    expect(details({ ...USER, birthday: "1980-12-29" })).toContain("|46 years old|");
    setLanguage("de");
    expect(details()).toContain("|45 Jahre|30.12.1980|");
    setLanguage("fr");
    expect(details()).toContain("|45 ans|30 déc. 1980|");
  });

  it("are saved one by one, and only when they changed", () => {
    details();
    edit("Weight");
    step("Weight", 71.30000000000001);
    submit();
    expect(onSave).toHaveBeenLastCalledWith({ weight: 71.3 });
    expect(isOpen()).toBe(false);
    close();
    details();
    edit("Name");
    type(" You ");
    submit();
    expect(onSave).toHaveBeenLastCalledWith({ name: "You" });
    onSave.mockClear();
    close();
    details();
    edit("Height");
    submit();
    expect(onSave).not.toHaveBeenCalled();
    expect(isOpen()).toBe(false);
  });

  it("are removed, also by emptying them", () => {
    details();
    edit("Birthday");
    click("Remove");
    expect(onSave).toHaveBeenLastCalledWith({ birthday: null });
    close();
    details();
    edit("Height");
    step("Height", null);
    submit();
    expect(onSave).toHaveBeenLastCalledWith({ height: null });
    close();
    details();
    edit("Sex");
    // It has a choice for that.
    expect(elements((e) => e.type === Button && e.props.children === "Remove")).toEqual([]);
    choose("none");
    submit();
    expect(onSave).toHaveBeenLastCalledWith({ gender: null });
    close();
    details({ ...USER, name: null });
    edit("Name");
    expect(elements((e) => e.type === Button && e.props.children === "Remove")).toEqual([]);
  });

  it.each([
    ["Weight", 19, "Weight in kg, between 20 and 300."],
    ["Height", 99, "Height in cm, between 100 and 250."],
    ["Maximum heart rate", 119, "Maximum heart rate between 120 and 230 bpm."],
    ["Minimum heart rate", 39, "Minimum heart rate between 40 and 150 bpm."],
    ["Own VO2max", 101, "VO2max above 0 and up to 100."],
  ])("aren't saved while they can't be right: %s %i", (name, value, error) => {
    details();
    edit(name);
    expect(step(name, value)).toContain(error);
    expect(element((e) => e.type === Button && e.props.type === "submit").props.disabled).toBe(
      true,
    );
    submit();
    expect(onSave).not.toHaveBeenCalled();
    expect(isOpen()).toBe(true);
  });

  it("keep the minimum below the maximum, whichever is changed", () => {
    details({ ...USER, hrMin: 130 });
    edit("Maximum heart rate");
    expect(step("Maximum heart rate", 125)).toContain("Must be above the minimum heart rate.");
    // The default takes the place of a maximum that is removed.
    close();
    details({ ...USER, hrMin: 130, hrMax: 185 }, { defaultMax: 127 });
    edit("Maximum heart rate");
    expect(click("Remove")).toContain("Must be above the minimum heart rate.");
    expect(onSave).not.toHaveBeenCalled();
    close();
    details(USER, { defaultMax: 127 });
    edit("Minimum heart rate");
    expect(step("Minimum heart rate", 130)).toContain("Must be below the maximum heart rate.");
  });

  it("take only a real day as the birthday, and write it out", () => {
    details();
    edit("Birthday");
    expect(type("1980-02-29")).toContain("|Feb 29, 1980|");
    expect(type("1899-02-28")).toContain("Enter a date after 1900 that is not in the future.");
    submit();
    expect(onSave).not.toHaveBeenCalled();
  });
});

describe("the zones", () => {
  it("are shown as they count, with their method", () => {
    const page = zones();
    expect(page).toContain("|Zone 1|93–112|");
    expect(page).toContain("|Zone 5|169–187|");
    expect(element((e) => e.type === RadioRows).props.value).toBe("percentMax");
    expect(page).toContain("Calculated from a maximum heart rate of 187 bpm.");
  });

  it("wait for a method as long as none was chosen", () => {
    for (const user of [null, { ...USER, zoneMethod: "custom", zones: null } as User]) {
      close();
      expect(zones(user)).toContain("No zones yet.");
      expect(element((e) => e.type === RadioRows).props.value).toBeNull();
    }
    choose("percentMax");
    expect(onSave).toHaveBeenCalledExactlyOnceWith({ zoneMethod: "percentMax" });
  });

  it("take own limits only once there are some, starting with suggested ones", () => {
    zones();
    const page = choose("custom");
    expect(onSave).not.toHaveBeenCalled();
    expect(page).toContain("Suggested: 60 to 100 %");
    expect(stepper("Zone 5").value).toBe(187);
    step("Zone 1", 111);
    submit();
    expect(onSave).toHaveBeenCalledExactlyOnceWith({
      zoneMethod: "custom",
      customZones: [111, 130, 149, 168, 187],
    });
    expect(isOpen()).toBe(false);
  });

  it("go back to the own limits that were kept, and change them", () => {
    const customZones = [110, 130, 150, 165, 185] as User["customZones"];
    zones({ ...USER, customZones });
    choose("custom");
    expect(onSave).toHaveBeenCalledExactlyOnceWith({ zoneMethod: "custom" });
    expect(isOpen()).toBe(false);
    close();
    zones({ ...USER, zoneMethod: "custom", customZones });
    expect(click("Change limits…")).not.toContain("Suggested");
    expect(stepper("Zone 5").value).toBe(185);
  });

  it("tell where each own limit begins, as the backend will count", async () => {
    loaded.zonePreview = { ...PREVIEW, zones: { floor: 95, upper: [112, 130, 149, 168, 187] } };
    zones({ ...USER, hrMin: 95 });
    expect(choose("custom")).toContain("|Zone 1|from 95 bpm to|");
    expect(text()).toContain("|Zone 2|from 113 bpm to|");
    await asked["zonePreview/custom"].queryFn();
    expect(calls).toEqual([
      [
        "preview_heart_rate_zones",
        { method: "custom", hrMin: 95, hrMax: null, zones: [112, 130, 149, 168, 187] },
      ],
    ]);
    // Without a start of zone 1 while the limits can't be right.
    const wrong = step("Zone 1", 200);
    expect(wrong).toContain("Each zone must end above the previous one.");
    expect(wrong).not.toContain("from 95 bpm to");
    expect(asked["zonePreview/custom"].enabled).toBe(false);
    submit();
    expect(onSave).not.toHaveBeenCalled();
  });

  it("can't be changed before it is known where they begin", () => {
    const customZones = [110, 130, 150, 165, 185] as User["customZones"];
    const user: User = { ...USER, zoneMethod: "custom", customZones };
    show(<ZonesSection user={user} preview={undefined} onSave={onSave} />);
    const change = () => element((e) => e.type === Button).props;
    expect(change().disabled).toBe(true);
    zones(user);
    expect(change().disabled).toBe(false);
  });

  it("say when zone 1 can't start at the minimum", () => {
    const late = "it only starts at its end";
    const range = { min: 130, max: 185, source: "entered" } as const;
    const early = { floor: 111, upper: [111, 129, 148, 166, 185] } as User["zones"];
    expect(zones({ ...USER, zones: early }, { range })).toContain(late);
    expect(zones()).not.toContain(late);
    // Karvonen doesn't use the minimum.
    expect(zones({ ...USER, zoneMethod: "karvonen", zones: early }, { range })).not.toContain(late);
  });

  it("name the resting heart rate Karvonen counts with", () => {
    const user: User = { ...USER, zoneMethod: "karvonen" };
    expect(zones(user)).toContain("a resting heart rate of 60 bpm: no usable one");
    const resting = { bpm: 48, source: "appleHealth" } as const;
    expect(zones(user, { resting })).toContain("from Apple Health, 48 bpm.");
  });
});
