import { describe, expect, it } from "vitest";

import { setLanguage } from "@/i18n";

import {
  formatBytes,
  isBirthday,
  heartRate,
  profileInput,
  validateHeartRates,
  validateProfile,
  validateZones,
} from "./validation";

const valid = {
  name: "Me",
  weight: "68",
  height: "168",
  birthday: "1968-10-31",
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
    });
    expect(Object.keys(errors).sort()).toEqual(["birthday", "height", "weight"]);
  });

  it("lets every field be empty, alone and all together", () => {
    for (const key of Object.keys(valid)) {
      expect(validateProfile({ ...valid, [key]: " " }), key).toEqual({});
    }
    const empty = { name: "", weight: "", height: "", birthday: "" };
    expect(validateProfile(empty)).toEqual({});
    // Not as 0, which would be a value.
    expect(Object.values(profileInput(empty, null))).toEqual(Array(5).fill(undefined));
  });

  it("saves what was entered", () => {
    expect(profileInput({ ...valid, name: " Me " }, "male")).toEqual({
      name: "Me",
      weight: 68,
      height: 168,
      birthday: "1968-10-31",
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

  it("limits the heart rates, with the minimum below the maximum", () => {
    const wrong = (hrMin: string, hrMax: string, defaultMax?: number) =>
      Object.keys(validateHeartRates({ hrMin, hrMax }, defaultMax));
    for (const [hrMin, hrMax] of [
      ["", ""],
      ["40", "120"],
      ["150", "230"],
      ["129", "130"],
      ["", "150"],
      ["150", ""],
    ]) {
      expect(wrong(hrMin, hrMax), `${hrMin}/${hrMax}`).toEqual([]);
    }
    for (const hrMin of ["39", "151", "50.5", "abc"]) expect(wrong(hrMin, "")).toEqual(["hrMin"]);
    for (const hrMax of ["119", "231", "180.5"]) expect(wrong("", hrMax)).toEqual(["hrMax"]);
    expect(wrong("130", "130")).toEqual(["hrMin"]);
    // Without an entered maximum its default counts.
    expect(wrong("127", "", 127)).toEqual(["hrMin"]);
    expect(wrong("126", "", 127)).toEqual([]);
    expect(wrong("127", "128", 127)).toEqual([]);
    expect([heartRate(" "), heartRate("185")]).toEqual([null, 185]);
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
