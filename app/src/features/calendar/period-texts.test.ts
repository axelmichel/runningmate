import { afterEach, describe, expect, it } from "vitest";

import { setLanguage } from "@/i18n";

import { periodOf } from "./period";
import { atTime, clock, dayTitle, hourOfDay, periodTitle, totalTime } from "./period-texts";

const TODAY = "2026-12-24";
/** Browsers differ in the spaces they write. */
const plain = (text: string) => text.replace(/\s/g, " ").replace(/ – /g, "–");

describe.each([
  ["en", "December 2026", "December 21–27", "Dec 28, 2026–Jan 3, 2027", "Thu, Dec 24"],
  ["de", "Dezember 2026", "21.–27. Dezember", "28. Dez. 2026–3. Jan. 2027", "Do, 24. Dez."],
  ["fr", "Décembre 2026", "21–27 décembre", "28 déc. 2026–3 janv. 2027", "jeu. 24 déc."],
])("in %s", (language, month, week, turnOfYear, day) => {
  afterEach(() => setLanguage("en"));

  it("a period has its name", () => {
    setLanguage(language);
    const title = (kind: "day" | "week" | "month", of: string) =>
      plain(periodTitle(periodOf(kind, of), TODAY));
    expect(title("month", TODAY)).toBe(month);
    expect(title("week", TODAY)).toBe(week);
    expect(title("week", "2026-12-31")).toBe(turnOfYear);
    expect(title("day", TODAY)).toBe(day);
    expect(dayTitle("2025-12-24", TODAY)).toContain("2025");
  });
});

describe("times", () => {
  afterEach(() => setLanguage("en"));

  it("are cut to full minutes in sums, and exact for one activity", () => {
    expect([0, 59, 3599, 47_519].map(totalTime)).toEqual(["0:00", "0:00", "0:59", "13:11"]);
    expect([0, 2778, 3600, 5045].map(clock)).toEqual(["0:00", "46:18", "1:00:00", "1:24:05"]);
  });

  it("are read off the clock of the language", () => {
    const morning = new Date(2026, 11, 24, 7, 12).getTime() / 1000;
    expect([
      plain(atTime(morning)),
      plain(hourOfDay(6, true)),
      plain(hourOfDay(14, false)),
    ]).toEqual(["7:12 AM", "6 AM", "2 PM"]);
    setLanguage("de");
    expect([atTime(morning), hourOfDay(24, true), hourOfDay(10, false)]).toEqual([
      "07:12 Uhr",
      "24 Uhr",
      "10",
    ]);
  });
});
