import { beforeEach, describe, expect, it, vi } from "vitest";

import type { User } from "@/bindings/User";
import { close, show } from "@/test/app-window";
import { answers, calls, loaded, outdated, resetBackend } from "@/test/backend";

vi.mock("@tanstack/react-query", async () => (await import("@/test/backend")).queries);
vi.mock("@tauri-apps/api/core", async () => ({
  invoke: (await import("@/test/backend")).command,
}));
const toast = vi.hoisted(() => ({ error: vi.fn() }));
vi.mock("sonner", () => ({ toast }));

const { useUser } = await import("./use-user");

const USER = {
  id: 1,
  name: "Me",
  weight: 70,
  height: 175,
  birthday: "1980-02-29",
  gender: "female",
  hrMin: 50,
  hrMax: 185,
  vo2max: 0,
  zoneMethod: "percentMax",
  customZones: null,
  zones: null,
} satisfies User;

/** Changes something, and returns the commands called for it. */
async function change(by: Parameters<ReturnType<typeof useUser>["save"]["mutate"]>[0]) {
  let save!: ReturnType<typeof useUser>["save"];
  function Page() {
    save = useUser().save;
    return null;
  }
  show(<Page />);
  calls.length = 0;
  save.mutate(by);
  await new Promise((resolve) => setTimeout(resolve));
  return calls;
}

beforeEach(() => {
  close();
  resetBackend();
  toast.error.mockClear();
  loaded.user = USER;
});

describe("what is entered about the user", () => {
  it("is saved with the details beside it, as the iPhone may have changed them", async () => {
    const profile = { name: "Me", height: 175, birthday: "1980-02-29", gender: "female" };
    expect(await change({ weight: 71 })).toEqual([
      ["save_user", { input: { ...profile, weight: 71 } }],
    ]);
    loaded.user = { ...USER, height: 176, gender: null };
    expect(await change({ weight: null })).toEqual([
      ["save_user", { input: { ...profile, height: 176, gender: undefined, weight: undefined } }],
    ]);
  });

  it("leaves the zones alone with the heart rates and the VO2max", async () => {
    expect(await change({ hrMax: null })).toEqual([
      ["save_heart_rates", { input: { hrMin: 50, hrMax: null, vo2max: null } }],
    ]);
    expect(await change({ vo2max: 48.5 })).toEqual([
      ["save_heart_rates", { input: { hrMin: 50, hrMax: 185, vo2max: 48.5 } }],
    ]);
  });

  it("keeps own limits when another method is chosen", async () => {
    const input = { vo2max: 0, hrMin: 50, hrMax: 185 };
    expect(await change({ zoneMethod: "karvonen" })).toEqual([
      ["save_heart_rate_zones", { input: { ...input, method: "karvonen", zones: undefined } }],
    ]);
    const customZones: User["customZones"] = [110, 130, 150, 165, 185];
    expect(await change({ zoneMethod: "custom", customZones })).toEqual([
      ["save_heart_rate_zones", { input: { ...input, method: "custom", zones: customZones } }],
    ]);
  });

  it("can be anything first", async () => {
    loaded.user = null;
    expect(await change({ hrMax: 185 })).toEqual([
      ["save_heart_rates", { input: { hrMin: null, hrMax: 185, vo2max: null } }],
    ]);
  });

  it("fetches again what is drawn from the zones, or tells why it failed", async () => {
    await change({ birthday: null });
    expect(outdated).toEqual(expect.arrayContaining(["zones", "zonePreview"]));
    outdated.length = 0;
    answers.save_user = new Error("disk full");
    await change({ birthday: null });
    expect(toast.error).toHaveBeenCalledWith("Could not save: Error: disk full");
    expect(outdated).toEqual([]);
  });
});
