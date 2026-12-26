import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import { ActivityPanel } from "./activity-panel";

function panel(source: string | null, sourceId: string | null, direction?: string): string {
  const client = new QueryClient();
  if (direction) {
    client.setQueryData(["links", 1], [{ connector: "garmin", remoteId: "99", direction }]);
  }
  client.setQueryData(["activity", 1], {
    id: 1,
    viewMode: "Running",
    date: 1_700_000_000,
    title: "A run",
    source,
    sourceId,
  });
  return renderToStaticMarkup(
    <QueryClientProvider client={client}>
      <ActivityPanel activityId={1} />
    </QueryClientProvider>,
  );
}

describe("activity details", () => {
  it("name the source of the activity", () => {
    expect(panel("garmin", "99")).toContain('title="99">Source: Garmin Connect<');
    expect(panel("apple_health", "A1")).toContain("Source: Apple Health<");
    // As the iPhone app names it.
    expect(panel("healthkit", "A1")).toContain("Source: Apple Health<");
    expect(panel("file", "a_run")).toContain("Source: File import<");
  });

  it("do not claim an import from Garmin for an activity from elsewhere", () => {
    expect(panel("garmin", "99", "import")).toContain("Garmin Connect · imported<");
    expect(panel("file", "a_run", "export")).toContain("Garmin Connect · uploaded<");
    expect(panel("file", "a_run", "import")).toContain(">Garmin Connect<");
  });

  it("leave the line out without a source", () => {
    expect(panel(null, null)).not.toContain("Source:");
  });
});
