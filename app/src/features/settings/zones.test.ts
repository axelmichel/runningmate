import { describe, expect, it } from "vitest";

import { zoneRanges } from "./zones";

describe("zoneRanges", () => {
  it("starts each zone above the previous bound", () => {
    expect(zoneRanges(117, [131, 144, 158, 171, 185])).toEqual([
      [117, 131],
      [132, 144],
      [145, 158],
      [159, 171],
      [172, 185],
    ]);
  });
});
