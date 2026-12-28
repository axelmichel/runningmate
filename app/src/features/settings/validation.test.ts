import { describe, expect, it } from "vitest";

import { setLanguage } from "@/i18n";

import {
  formatBytes,
  isBirthday,
  profileInput,
  validateProfile,
  validateZones,
} from "./validation";

const valid = {
  name: "Me",
  weight: "68",
  height: "168",
  birthday: "1968-10-31",
  hrMin: "50",
  hrMax: "185",
};

describe("settings validation", () => {
  it("accepts a complete profile", () => {
    expect(validateProfile(valid)).toEqual({});
  });

  it("flags each invalid field", () => {
    const errors = validateProfile({
      name: "",
      weight: "abc",
      height: "99",
      birthday: "1968",
      hrMin: "190",
      hrMax: "99",
    });
    expect(Object.keys(errors).sort()).toEqual(["birthday", "height", "hrMax", "hrMin", "weight"]);
    expect(validateProfile({ ...valid, hrMin: "120", hrMax: "110" }).hrMax).toBeDefined();
  });

  it("lets every field be empty, alone and all together", () => {
    for (const key of Object.keys(valid)) {
      expect(validateProfile({ ...valid, [key]: " " }), key).toEqual({});
    }
    const empty = { name: "", weight: "", height: "", birthday: "", hrMin: "", hrMax: "" };
    expect(validateProfile(empty)).toEqual({});
    // Not as 0, which would be a value.
    expect(Object.values(profileInput(empty, null))).toEqual(Array(7).fill(undefined));
  });

  it("saves what was entered", () => {
    expect(profileInput({ ...valid, name: " Me ", hrMin: "" }, "male")).toEqual({
      name: "Me",
      weight: 68,
      height: 168,
      birthday: "1968-10-31",
      hrMax: 185,
      gender: "male",
    });
  });

  it("checks birthdays as real past dates", () => {
    const today = new Date(2026, 4, 6, 12);
    expect(isBirthday("1968-10-31", today)).toBe(true);
    expect(isBirthday("2026-05-06", today)).toBe(true);
    expect(isBirthday("2026-05-07", today)).toBe(false);
    expect(isBirthday("1901-01-01", today)).toBe(true);
    expect(isBirthday("1900-12-31", today)).toBe(false);
    expect(isBirthday("1990-02-31", today)).toBe(false);
    expect(isBirthday("31.10.1968", today)).toBe(false);
  });

  it("requires ascending zones", () => {
    expect(validateZones(["98", "114", "131", "147", "164"])).toBeNull();
    expect(validateZones(["98", "90", "131", "147", "164"])).toMatch(/above/);
    expect(validateZones(["98", "", "131", "147", "164"])).toMatch(/whole number/);
  });

  it("formats sizes", () => {
    expect(formatBytes(512)).toBe("512 B");
    expect(formatBytes(1536)).toMatch(/^1[.,]5 KB$/);
    expect(formatBytes(166 * 1024 * 1024)).toBe("166 MB");
    setLanguage("fr");
    expect(formatBytes(166 * 1024 * 1024)).toBe("166 Mo");
    setLanguage("en");
  });
});
