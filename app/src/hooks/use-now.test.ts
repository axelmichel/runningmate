import { afterEach, beforeEach, expect, it, vi } from "vitest";

import { close, show } from "@/test/app-window";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));

const { createElement } = await import("react");
const { useNow } = await import("./use-now");

beforeEach(() => void vi.useFakeTimers({ now: 5_000_000 }));
afterEach(() => vi.useRealTimers());

it("looks at the clock again and again", () => {
  const Clock = () => String(useNow(30_000));
  expect(show(createElement(Clock))).toBe("5000");
  vi.advanceTimersByTime(60_000);
  expect(show()).toBe("5060");
  close();
  expect(vi.getTimerCount()).toBe(0);
});
