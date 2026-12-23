import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import { ImportProgressView } from "./import-progress";

describe("import progress", () => {
  it("says which activities were deleted before", () => {
    const html = renderToStaticMarkup(
      <ImportProgressView
        run={{
          running: false,
          cancelling: false,
          reading: null,
          log: [{ done: 1, total: 1, file: "run.tcx", outcome: { status: "deleted" } }],
          summary: {
            imported: 0,
            duplicates: 0,
            failed: 0,
            needsRoute: 0,
            deleted: 1,
            cancelled: false,
          },
          error: null,
        }}
      />,
    );
    expect(html).toContain("Deleted before, not imported again");
    expect(html).toContain("1 deleted before");
    expect(html).toContain("lucide-copy");
  });
});
