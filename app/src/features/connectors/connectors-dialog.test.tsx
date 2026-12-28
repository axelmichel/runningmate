import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import type { ReactNode } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { afterEach, describe, expect, it, vi } from "vitest";

import { lastConnector } from "./connector";

// The dialog renders outside the page, which needs a browser.
vi.mock("@/components/ui/dialog", () => {
  const Plain = ({ children }: { children?: ReactNode }) => <div>{children}</div>;
  return {
    Dialog: Plain,
    DialogContent: Plain,
    DialogDescription: Plain,
    DialogHeader: Plain,
    DialogTitle: Plain,
  };
});
// The map needs a browser.
vi.mock("@/features/detail/route-fix-editor", () => ({ RouteFixEditor: () => null }));

const { ConnectorsDialog } = await import("./connectors-dialog");

afterEach(() => vi.unstubAllGlobals());

describe("the Sync dialog", () => {
  it("has an entry for the iPhone with its panel", () => {
    const client = new QueryClient();
    client.setQueryData(["iphone"], {
      on: false,
      paired: null,
      request: null,
      failure: null,
      lastError: null,
      syncing: null,
      lastResult: null,
    });
    const html = renderToStaticMarkup(
      <QueryClientProvider client={client}>
        <ConnectorsDialog connector="iphone" onConnectorChange={() => {}} />
      </QueryClientProvider>,
    );
    expect(html).toContain("directly in the local Wi-Fi");
    expect(html).toContain("Allow the connection with an iPhone");
  });

  it("opens on the iPhone again when it was used last", () => {
    vi.stubGlobal("localStorage", { getItem: () => "iphone" });
    expect(lastConnector()).toBe("iphone");
  });
});
