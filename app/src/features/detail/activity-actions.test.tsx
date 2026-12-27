import { beforeEach, describe, expect, it, vi } from "vitest";

import { close, element, show } from "@/test/app-window";

type Mutation = {
  mutationFn: (id: number) => Promise<unknown>;
  onSuccess: (result: unknown, id: number) => void;
  onError: (error: unknown) => void;
};
const backend = vi.hoisted(() => ({
  answer: (() => Promise.resolve()) as () => Promise<unknown>,
  stale: [] as unknown[],
  toast: { success: vi.fn(), error: vi.fn(), info: vi.fn() },
}));
vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("@tauri-apps/api/core", () => ({ invoke: () => backend.answer() }));
vi.mock("sonner", () => ({ toast: backend.toast }));
vi.mock("@tanstack/react-query", () => ({
  useQueryClient: () => ({
    invalidateQueries: ({ queryKey }: { queryKey: unknown[] }) => {
      backend.stale.push(queryKey.join(" "));
      return Promise.resolve();
    },
  }),
  useMutation: ({ mutationFn, onSuccess, onError }: Mutation) => ({
    mutate: (id: number) =>
      mutationFn(id).then(
        (result) => onSuccess(result, id),
        (error) => onError(error),
      ),
  }),
}));
vi.mock("@/components/ui/dropdown-menu", () => ({
  DropdownMenuItem: () => null,
  DropdownMenuSeparator: () => null,
}));

const { AlertDialogAction } = await import("@/components/ui/alert-dialog");
const { ActivityMenuItems, DeleteActivityDialog } = await import("./activity-actions");

/** Clicks what has this text, and waits for what comes of it. */
const pick = async (text: string) => {
  const { onSelect } = element((e) => [e.props.children].flat().includes(text)).props;
  await (onSelect as () => unknown)();
  await Promise.resolve();
};
const upload = async (answer: () => Promise<unknown>) => {
  backend.answer = answer;
  await pick("Upload to Garmin Connect");
  await vi.waitFor(() =>
    expect(Object.values(backend.toast).flatMap((toast) => toast.mock.calls)).toHaveLength(1),
  );
  const calls = Object.entries(backend.toast).flatMap(([kind, toast]) =>
    toast.mock.calls.map(([text]) => [kind, text]),
  );
  vi.clearAllMocks();
  return calls[0];
};

beforeEach(() => {
  close();
  vi.clearAllMocks();
  backend.stale = [];
  backend.answer = () => Promise.resolve();
});

describe("the menu of an activity", () => {
  it("reads it again, and with it whatever shows it", async () => {
    show(<ActivityMenuItems id={7} onDelete={() => {}} />);
    await pick("Re-import from TCX");
    await vi.waitFor(() => expect(backend.toast.success).toHaveBeenCalled());
    expect(backend.stale).toEqual(
      expect.arrayContaining(["activities", "activity 7", "bestPerformances 7"]),
    );
  });

  it("uploads it, and tells how that went", async () => {
    show(<ActivityMenuItems id={7} onDelete={() => {}} />);
    const summary = (imported: number, duplicates: number) => () =>
      Promise.resolve({ imported, duplicates });
    expect(await upload(summary(1, 0))).toEqual(["success", "Uploaded to Garmin Connect"]);
    expect(backend.stale).toEqual(["links 7"]);
    expect(await upload(summary(0, 1))).toEqual([
      "info",
      "Garmin Connect already has this activity",
    ]);
    const failed = ["error", "The upload to Garmin Connect failed"];
    expect(await upload(summary(0, 0))).toEqual(failed);
    expect(await upload(() => Promise.reject(new Error("offline")))).toEqual(failed);
    expect(await upload(() => Promise.reject("garmin-sign-in-required"))).toEqual([
      "error",
      "Sign in to Garmin Connect under Connections first.",
    ]);
  });

  it("deletes it once confirmed", async () => {
    const onDeleted = vi.fn();
    const dialog = (activity: { id: number; title: string } | null) =>
      show(<DeleteActivityDialog activity={activity} onClose={() => {}} onDeleted={onDeleted} />);
    const confirm = () => {
      const { onClick } = element((e) => e.type === AlertDialogAction).props;
      (onClick as () => void)();
    };
    dialog(null);
    confirm();
    dialog({ id: 7, title: "Tour" });
    confirm();
    await vi.waitFor(() => expect(onDeleted).toHaveBeenCalledExactlyOnceWith(7));
    expect(backend.stale).toEqual(
      expect.arrayContaining(["activities", "gallery", "recentPhotos"]),
    );
  });
});
