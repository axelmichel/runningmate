import { afterEach, describe, expect, it } from "vitest";

import { setLanguage } from "@/i18n";

import { draftToFilter, filterChips, quickPeriods } from "./filters";

const empty = {
  minDate: "",
  maxDate: "",
  minDistance: "",
  maxDistance: "",
  minDuration: "",
  maxDuration: "",
  minElevation: "",
  maxElevation: "",
};

describe("draftToFilter", () => {
  it("drops empty fields and keeps the search text", () => {
    expect(draftToFilter(empty, "hill")).toEqual({ searchText: "hill" });
  });

  it("converts units and raises a max below its min", () => {
    const filter = draftToFilter({
      ...empty,
      minDistance: "10",
      maxDistance: "5",
      minDuration: "30",
    });
    expect(filter).toEqual({ minDistance: 10, maxDistance: 10, minDuration: 1800 });
  });

  it("uses local midnight and end of day for dates", () => {
    const filter = draftToFilter({ ...empty, minDate: "2025-05-06", maxDate: "2025-05-06" });
    expect(new Date(filter.minDate! * 1000).getHours()).toBe(0);
    expect(new Date(filter.maxDate! * 1000).getHours()).toBe(23);
  });
});

describe("the chips", () => {
  afterEach(() => setLanguage("en"));
  const today = "2026-12-24";
  const at = (...date: [number, number, number, number?, number?, number?]) =>
    Math.floor(new Date(...date).getTime() / 1000);

  it("name each part, and leave the others when one is taken out", () => {
    const december = { minDate: at(2026, 11, 1), maxDate: at(2026, 11, 31, 23, 59, 59) };
    const filter = { searchText: "park", ...december, minDistance: 5, maxDuration: 3600 };
    const chips = filterChips(filter, today);
    expect(chips.map(({ label }) => label.replace(/\u2009/g, " "))).toEqual([
      "Search: park",
      "Date: Dec 1 – 31",
      "Distance: ≥ 5 km",
      "Duration: ≤ 60 min",
    ]);
    expect(chips[1].rest).toEqual({ searchText: "park", minDistance: 5, maxDuration: 3600 });
    expect(chips[0].rest).toEqual({ ...december, minDistance: 5, maxDuration: 3600 });
    expect(filterChips({}, today)).toEqual([]);
    setLanguage("fr");
    expect(filterChips({ minElevation: 100 }, today)[0].label).toBe("Dénivelé\u00a0: ≥ 100 m");
  });
});

describe("the periods to click", () => {
  it("are whole ones, also around the turn of the year", () => {
    const days = (today: string) => quickPeriods(today).map((p) => [p.days.first, p.days.last]);
    expect(days("2027-01-01")).toEqual([
      ["2026-12-28", "2027-01-03"],
      ["2027-01-01", "2027-01-31"],
      ["2027-01-01", "2027-12-31"],
      ["2026-01-01", "2026-12-31"],
    ]);
  });
});
