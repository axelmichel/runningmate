import { describe, expect, it } from "vitest";

import type { ConnectorLink } from "@/bindings/ConnectorLink";

import { syncedWith } from "./synced-with";

const at = (day: number, hour: number, minute: number) =>
  new Date(2026, 11, day, hour, minute).getTime() / 1000;
const link = (direction: "import" | "export", linkedAt: number | null = at(24, 9, 21)) =>
  ({ connector: "garmin", remoteId: "99", direction, linkedAt }) satisfies ConnectorLink;

const rows = (
  source: string | null,
  links: ConnectorLink[] = [],
  { fromIphone = false, addedAt = at(24, 9, 20) as number | null } = {},
) =>
  syncedWith({ source, sourceId: "A1", fromIphone, addedAt }, links, "2026-12-24").map(
    ({ name, text, isSource, isUploaded, garminId }) =>
      [name, text, isSource && "source", isUploaded && "uploaded", garminId]
        .filter(Boolean)
        .join(" | "),
  );

describe("synced with", () => {
  it("tells where the activity comes from, and when it came", () => {
    expect(rows("healthkit", [], { fromIphone: true })).toEqual([
      "iPhone | Apple Health · Received today, 9:20 AM | source",
    ]);
    expect(rows("file", [], { addedAt: at(21, 18, 5) })).toEqual([
      "File import | Imported Mon, Dec 21, 6:05 PM | source",
    ]);
    expect(rows("garmin", [link("import")])).toEqual([
      "Garmin Connect | Imported today, 9:20 AM | source | 99",
    ]);
  });

  it("names no time that isn't known", () => {
    const old = { addedAt: null };
    expect(rows("file", [link("export", null)], old)).toEqual([
      "File import | imported | source",
      "Garmin Connect | has this activity | uploaded | 99",
    ]);
    expect(rows("healthkit", [], { ...old, fromIphone: true })).toEqual([
      "iPhone | Apple Health · received | source",
    ]);
    // The time of the link may be missing or that of a later sync, so it isn't when it came.
    expect(rows("garmin", [link("import")], old)).toEqual([
      "Garmin Connect | imported | source | 99",
    ]);
  });

  it("tells of an upload to Garmin, but claims no import for one from elsewhere", () => {
    expect(rows("healthkit", [link("export")], { fromIphone: true })[1]).toBe(
      "Garmin Connect | Uploaded today, 9:21 AM | uploaded | 99",
    );
    expect(rows("file", [link("import")])[1]).toBe("Garmin Connect | 99");
    // Recorded with Garmin, but it came by the iPhone.
    expect(rows("garmin", [link("import")], { fromIphone: true })).toEqual([
      "iPhone | Garmin Connect · Received today, 9:20 AM | source",
      "Garmin Connect | 99",
    ]);
  });

  it("is empty when nothing is known", () => {
    expect(rows(null)).toEqual([]);
    expect(rows(null, [link("export")])).toHaveLength(1);
  });
});
