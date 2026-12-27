import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const backend = vi.hoisted(() => ({ openActivityWindow: vi.fn(), error: vi.fn() }));
vi.mock("@/lib/api", () => ({ api: backend }));
vi.mock("sonner", () => ({ toast: backend }));

const { DOUBLE_CLICK, clickActivity } = await import("./open-activity");

const open = vi.fn();
beforeEach(() => {
  vi.useFakeTimers();
  vi.clearAllMocks();
  backend.openActivityWindow.mockResolvedValue(undefined);
});
afterEach(() => {
  vi.runAllTimers();
  vi.useRealTimers();
});

describe("a click on an activity", () => {
  it("opens it in this window once no second can follow", () => {
    clickActivity(1, open);
    vi.advanceTimersByTime(DOUBLE_CLICK - 1);
    expect(open).not.toHaveBeenCalled();
    vi.advanceTimersByTime(1);
    expect(open).toHaveBeenCalledExactlyOnceWith(1);
    expect(backend.openActivityWindow).not.toHaveBeenCalled();
  });

  it("opens a window of its own with a second one, and only that", () => {
    clickActivity(1, open);
    vi.advanceTimersByTime(DOUBLE_CLICK - 1);
    clickActivity(1, open);
    vi.runAllTimers();
    expect(backend.openActivityWindow).toHaveBeenCalledExactlyOnceWith(1);
    expect(open).not.toHaveBeenCalled();
  });

  it("starts over after two, and after too long a pause", () => {
    for (let i = 0; i < 3; i++) clickActivity(1, open);
    vi.runAllTimers();
    expect(backend.openActivityWindow).toHaveBeenCalledTimes(1);
    expect(open).toHaveBeenCalledTimes(1);
    clickActivity(1, open);
    vi.runAllTimers();
    expect(open).toHaveBeenCalledTimes(2);
    expect(backend.openActivityWindow).toHaveBeenCalledTimes(1);
  });

  it("counts for the last of two different ones", () => {
    clickActivity(1, open);
    clickActivity(2, open);
    vi.runAllTimers();
    expect(open).toHaveBeenCalledExactlyOnceWith(2);
    expect(backend.openActivityWindow).not.toHaveBeenCalled();
  });

  it("tells when there is no window", async () => {
    backend.openActivityWindow.mockRejectedValue("activity 1 not found");
    clickActivity(1, open);
    clickActivity(1, open);
    await vi.runAllTimersAsync();
    expect(backend.error).toHaveBeenCalledWith("Could not open the window: activity 1 not found");
  });
});
