import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

import type { ImportOutcome } from "@/bindings/ImportOutcome";

const mutations: { onSuccess: (outcome: ImportOutcome) => void }[] = [];
vi.mock("@tanstack/react-query", () => ({
  useQueryClient: () => ({ invalidateQueries: () => Promise.resolve() }),
  useQuery: () => ({ data: undefined }),
  useMutation: (options: (typeof mutations)[number]) => {
    mutations.push(options);
    return { mutate: () => {}, isPending: false };
  },
}));
const toast = vi.hoisted(() => ({ info: vi.fn(), success: vi.fn(), error: vi.fn() }));
vi.mock("sonner", () => ({ toast }));
// The map needs a browser.
vi.mock("@/features/detail/route-fix-editor", () => ({ RouteFixEditor: () => null }));

const { DrawRouteDialog } = await import("./pending-routes");

describe("drawing the route of a deleted activity", () => {
  it("closes the dialog without reporting an import", () => {
    const onClose = vi.fn();
    const file = {
      fileId: "treadmill",
      sport: "Running",
      viewMode: "Running" as const,
      start: 0,
      duration: 60,
      distance: null,
    };
    renderToStaticMarkup(<DrawRouteDialog file={file} onClose={onClose} />);
    for (const mutation of mutations) mutation.onSuccess({ status: "deleted" });
    expect(onClose).toHaveBeenCalled();
    expect(toast.info).toHaveBeenCalledWith("Deleted before, not imported again");
    expect(toast.success).not.toHaveBeenCalled();
  });
});
