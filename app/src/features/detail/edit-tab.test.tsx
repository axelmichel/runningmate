import { beforeEach, describe, expect, it, vi } from "vitest";

import type { ActivityDetail } from "@/bindings/ActivityDetail";
import { close, element, elements, show } from "@/test/app-window";

const backend = vi.hoisted(() => ({
  /** What is stored, which the page may not have loaded yet. */
  stored: {} as object,
  updates: [] as object[],
  toast: { success: vi.fn(), error: vi.fn() },
}));
vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("sonner", () => ({ toast: backend.toast }));
vi.mock("@tanstack/react-query", () => ({
  useQueryClient: () => ({
    invalidateQueries: () => Promise.resolve(),
    setQueryData: () => {},
  }),
  useQuery: () => ({ data: [] }),
  useMutation: ({
    mutationFn,
    onSuccess,
    onError,
  }: {
    mutationFn: () => Promise<unknown>;
    onSuccess: (result: unknown) => void;
    onError: (error: unknown) => void;
  }) => {
    const mutateAsync = () =>
      mutationFn().then(onSuccess, (error) => {
        onError(error);
        throw error;
      });
    return { mutateAsync, mutate: () => void mutateAsync().catch(() => {}) };
  },
}));
vi.mock("@/lib/api", () => ({
  api: {
    getActivity: () => Promise.resolve(backend.stored),
    updateActivity: (update: object) => {
      backend.updates.push(update);
      return Promise.resolve(update);
    },
  },
}));
vi.mock("./media-gallery", () => ({ MediaGallery: () => null }));
vi.mock("@/components/ui/select", () => {
  const Part = () => null;
  return {
    Select: (props: object) => (void props, null),
    SelectContent: Part,
    SelectItem: Part,
    SelectTrigger: Part,
    SelectValue: Part,
  };
});

const { Select } = await import("@/components/ui/select");
const { ActivityActionsCard } = await import("./activity-actions");
const { EditTab } = await import("./edit-tab");
const { GuardContext } = await import("./use-unsaved-guard");

const run = {
  id: 1,
  title: "Morning run",
  comment: "",
  typeDetail: null,
  date: new Date(2026, 11, 24, 7, 12).getTime() / 1000,
  duration: 2778,
  distance: 8.42,
  elevationGain: 86,
  viewMode: "All",
} as ActivityDetail;
const stored = {
  id: 1,
  title: "Morning run",
  comment: "",
  typeDetail: null,
  date: run.date,
  duration: 2778,
  distance: 8.42,
  elevationGain: 86,
};

let editor: { dirty: boolean; save: () => Promise<unknown> } | null = null;
const guard = {
  register: (_: string, registered: typeof editor) => (editor = registered),
  guard: () => {},
  asking: false,
};
const onClose = vi.fn();
const onDelete = vi.fn();
/** Shows the page with the activity as it is loaded now. */
const page = (more: Partial<ActivityDetail> = {}) => {
  backend.stored = { ...run, ...more };
  show(
    <GuardContext value={guard}>
      <EditTab activity={{ ...run, ...more }} onClose={onClose} onDelete={onDelete} />
    </GuardContext>,
  );
};
const field = (id: string) =>
  element((e) => e.props.id === id && typeof e.type !== "string").props as {
    value: string;
    "aria-invalid"?: boolean;
    onChange: (event: object) => void;
  };
const type = (id: string, value: string) => {
  field(id).onChange({ target: { value } });
  show();
};
const pickType = (value: string) => {
  const { onValueChange } = element((e) => e.type === Select).props;
  (onValueChange as (value: string) => void)(value);
  show();
};
const save = async () => {
  await editor!.save();
  return backend.updates.at(-1);
};

beforeEach(() => {
  close();
  vi.clearAllMocks();
  backend.updates = [];
});

describe("the edit page", () => {
  it("saves what is edited, and leaves the rest as it is", async () => {
    page();
    expect(editor!.dirty).toBe(false);
    type("title", " Tempo run ");
    type("duration", "0:46:00");
    pickType("Trail");
    expect(editor!.dirty).toBe(true);
    expect(await save()).toEqual({
      ...stored,
      title: "Tempo run",
      duration: 2760,
      typeDetail: "Trail",
    });
    expect(onClose).toHaveBeenCalledOnce();
  });

  it("takes the type back to that of the sport", async () => {
    page({ typeDetail: "Trail" });
    pickType("default");
    expect(await save()).toEqual(stored);
  });

  it("follows the activity where nothing is edited", async () => {
    page();
    type("title", "Tempo run");
    // Read again from its file, with another comment from another window.
    page({ distance: 8.5, comment: "Windy" });
    expect([field("title"), field("distance"), field("comment")].map((f) => f.value)).toEqual([
      "Tempo run",
      "8.5",
      "Windy",
    ]);
    expect(await save()).toEqual({
      ...stored,
      title: "Tempo run",
      distance: 8.5,
      comment: "Windy",
    });
  });

  it("keeps what was saved elsewhere, even before it is loaded here", async () => {
    page();
    type("comment", "Windy");
    backend.stored = { ...run, title: "Tempo run" };
    expect(await save()).toEqual({ ...stored, title: "Tempo run", comment: "Windy" });
  });

  it("saves nothing over what can't be saved again", async () => {
    page();
    type("comment", "Windy");
    backend.stored = { ...run, title: null };
    await expect(editor!.save()).rejects.toThrow();
    expect(backend.updates).toEqual([]);
    expect(backend.toast.error).toHaveBeenCalledOnce();
  });

  it("has no unsaved changes once a field is as it is saved", () => {
    page();
    type("title", "Tempo run");
    type("title", "Morning run");
    expect(editor!.dirty).toBe(false);
    // Typed back is not edited, so it follows again.
    page({ title: "Long run" });
    expect(field("title").value).toBe("Long run");
    type("title", "Tempo run");
    page({ title: "Tempo run" });
    expect(editor!.dirty).toBe(false);
  });

  it.each([
    ["title", " "],
    ["duration", "soon"],
    ["date", ""],
    ["distance", "-1"],
    ["elevation", "-1"],
  ])("saves nothing with a wrong %s", async (id, value) => {
    page();
    type(id, value);
    await expect(editor!.save()).rejects.toThrow();
    expect(
      element((e) => e.props.type === "submit" && typeof e.type !== "string").props.disabled,
    ).toBe(true);
    expect(backend.updates).toEqual([]);
    // The form shows it already.
    expect(backend.toast.error).not.toHaveBeenCalled();
    expect(field("duration")["aria-invalid"]).toBe(id === "duration");
  });

  it("is left without saving, and has what else can be done with the activity", () => {
    page();
    type("title", "Tempo run");
    (
      element((e) => e.type === "button" && e.props.children === "Cancel").props
        .onClick as () => void
    )();
    expect(onClose).toHaveBeenCalledOnce();
    expect(backend.updates).toEqual([]);
    expect(element((e) => e.type === ActivityActionsCard).props).toEqual({ id: 1, onDelete });
  });

  it("has the shoes or the bike, where the sport has some", () => {
    const pickers = () =>
      elements((e) => typeof e.type === "function" && e.type.name === "EquipmentPicker").length;
    page();
    expect(pickers()).toBe(0);
    page({ viewMode: "Running" });
    expect(pickers()).toBe(1);
  });
});
