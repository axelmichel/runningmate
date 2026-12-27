import type { ReactElement } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { show } from "@/test/app-window";

let shown: ReactElement;
vi.mock("react-dom/client", () => ({
  default: { createRoot: () => ({ render: (tree: ReactElement) => (shown = tree) }) },
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("@tauri-apps/api/event", () => ({ listen: () => Promise.resolve(() => {}) }));
vi.mock("./App", () => ({ default: () => "the app" }));
vi.mock("@/features/detail/activity-window", () => ({
  ActivityWindow: ({ activityId }: { activityId: number }) => `activity ${activityId}`,
}));
vi.mock("@/components/theme-provider", () => ({
  ThemeProvider: ({ children }: { children: ReactElement }) => children,
}));
vi.mock("@/components/ui/sonner", () => ({ Toaster: () => null }));

beforeEach(() => {
  vi.resetModules();
  vi.stubGlobal("document", { getElementById: () => null });
});

describe("a window", () => {
  it.each([
    ["", "the app"],
    ["?activity=7", "activity 7"],
    ["?activity=x", "the app"],
  ])("at the address %j shows %s", async (search, text) => {
    vi.stubGlobal("location", { search });
    await import("./main");
    expect(show(shown)).toBe(text);
  });
});
