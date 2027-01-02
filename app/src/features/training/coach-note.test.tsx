import { beforeEach, describe, expect, it, vi } from "vitest";

import { close, show } from "@/test/app-window";
import { asked, loaded, resetBackend, textOf } from "@/test/backend";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("@tanstack/react-query", async () => (await import("@/test/backend")).queries);

const { CoachNote } = await import("./coach-note");

beforeEach(() => {
  close();
  resetBackend();
  loaded.settings = { ai_enabled: true, ai_model: "model" };
  loaded["training/note"] = null;
});

describe("the explanation of the AI", () => {
  it.each([
    [{ week: 3 }, "This week explained"],
    [{ week: 3, isNow: false }, "Week 4 explained"],
    [{ sessionId: 7 }, "Coach comment"],
  ])("of %j is titled: %s", (props, title) => {
    expect(textOf(show(<CoachNote planId={1} {...props} />))).toContain(`|${title}|`);
  });

  it.each([
    { ai_enabled: false, ai_model: "model" },
    { ai_enabled: true, ai_model: "" },
  ])("isn't there or asked for with %j", (settings) => {
    loaded.settings = settings;
    expect(show(<CoachNote planId={1} week={0} />)).toBe("");
    expect(asked["training/note"].enabled).toBe(false);
  });
});
