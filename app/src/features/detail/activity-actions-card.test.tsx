import { beforeEach, describe, expect, it, vi } from "vitest";

import { close, element, elements, openWindow, show } from "@/test/app-window";
import { answers, calls, resetBackend, textOf } from "@/test/backend";

const pending = vi.hoisted(() => ({ is: false }));
vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("@tanstack/react-query", async () => {
  const { queries } = await import("@/test/backend");
  return {
    ...queries,
    useMutation: (options: Parameters<typeof queries.useMutation>[0]) => ({
      ...queries.useMutation(options),
      isPending: pending.is,
    }),
  };
});
vi.mock("@tauri-apps/api/core", async () => ({
  invoke: (await import("@/test/backend")).command,
}));
const toast = vi.hoisted(() => ({ success: vi.fn(), error: vi.fn(), info: vi.fn() }));
vi.mock("sonner", () => ({ toast }));

const { ActivityActionsCard } = await import("./activity-actions");

const onDelete = vi.fn();
const open = () => textOf(show(<ActivityActionsCard id={7} onDelete={onDelete} />));
const press = (label: string) =>
  (
    element((e) => e.type === "button" && [e.props.children].flat().includes(label)).props
      .onClick as () => void
  )();

beforeEach(() => {
  close();
  resetBackend();
  vi.clearAllMocks();
  openWindow(1440);
  pending.is = false;
});

describe("what can be done with an activity, on its page", () => {
  it("reads it again, uploads it, and leaves deleting to the page", async () => {
    answers.garmin_upload = { imported: 1, duplicates: 0 };
    expect(open()).toBe("|Re-import from TCX|Upload to Garmin Connect|Delete…|");
    press("Re-import from TCX");
    press("Upload to Garmin Connect");
    await vi.waitFor(() => expect(toast.success).toHaveBeenCalledTimes(2));
    expect(calls).toEqual([
      ["reimport_activity", { id: 7 }],
      ["garmin_upload", { ids: [7] }],
    ]);
    press("Delete…");
    expect(onDelete).toHaveBeenCalledOnce();
    expect(calls).toHaveLength(2);
  });

  it("does nothing twice at the same time", () => {
    pending.is = true;
    open();
    const isOff = elements((e) => e.type === "button").map((e) => e.props.disabled ?? false);
    expect(isOff).toEqual([true, true, false]);
  });
});
