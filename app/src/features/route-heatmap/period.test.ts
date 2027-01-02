import { describe, expect, it } from "vitest";

import { OPEN_RANGE } from "@/features/connectors/range";

import { periodRange } from "./period";

const today = new Date(2026, 11, 29);
const own = { from: "2026-03-01", to: "" };

describe("the periods of the heat map", () => {
  it("leaves everything open since the start, whatever was typed in", () => {
    expect(periodRange("all", own, today)).toEqual(OPEN_RANGE);
  });

  it("takes the whole running year", () => {
    const year = { from: "2026-01-01", to: "2026-12-31" };
    expect(periodRange("year", own, today)).toEqual(year);
    expect(periodRange("year", own, new Date(2027, 0, 1)).from).toBe("2027-01-01");
  });

  it.each([
    OPEN_RANGE,
    own,
    { from: "", to: "2026-03-01" },
    { from: "2026-03-01", to: "2026-03-01" },
  ])("takes the days of one's own as they are: %o", (range) => {
    expect(periodRange("custom", range, today)).toEqual(range);
  });
});
