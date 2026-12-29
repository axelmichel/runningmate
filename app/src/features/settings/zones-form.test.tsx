import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { User } from "@/bindings/User";
import type { ZonesPreview } from "@/bindings/ZonesPreview";

type Field = {
  value: string;
  placeholder?: string;
  "aria-invalid"?: boolean;
  onChange: (event: unknown) => void;
};
type Query = { queryKey: unknown[]; queryFn: () => unknown; enabled: boolean };
type Mutation = { mutationFn: () => unknown; onSuccess: (saved: unknown) => void };

const seen = vi.hoisted(() => ({
  slots: [] as unknown[],
  next: 0,
  fields: new Map<string, unknown>(),
  choose: undefined as unknown,
  blocked: undefined as boolean | undefined,
  query: undefined as unknown,
  answer: {} as unknown,
  mutation: undefined as unknown,
  invoke: vi.fn(() => Promise.resolve()),
  invalidate: vi.fn(() => Promise.resolve()),
  keep: () => {},
}));
// Edits need a browser: the state is kept here and the handlers are called directly.
vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  useState: (initial: unknown) => {
    const slot = seen.next++;
    if (!(slot in seen.slots)) seen.slots[slot] = initial;
    return [seen.slots[slot], (value: unknown) => (seen.slots[slot] = value)];
  },
}));
vi.mock("@tauri-apps/api/core", () => ({ invoke: seen.invoke }));
vi.mock("@tanstack/react-query", () => ({
  keepPreviousData: seen.keep,
  useQueryClient: () => ({ setQueryData: () => {}, invalidateQueries: seen.invalidate }),
  useQuery: (options: unknown) => {
    seen.query = options;
    return seen.answer;
  },
  useMutation: (options: unknown) => {
    seen.mutation = options;
    return { mutate: () => {}, isPending: false };
  },
}));
vi.mock("sonner", () => ({ toast: { success: () => {}, error: () => {} } }));
vi.mock("@/components/ui/input", () => ({
  Input: (props: Field & { id: string }) => {
    seen.fields.set(props.id, props);
    return null;
  },
}));
vi.mock("@/components/ui/radio-group", () => ({
  RadioGroup: (props: { children: React.ReactNode; onValueChange: unknown }) => {
    seen.choose = props.onValueChange;
    return props.children;
  },
  RadioGroupItem: () => null,
}));
vi.mock("@/components/ui/button", () => ({
  Button: ({ disabled }: { disabled: boolean }) => {
    seen.blocked = disabled;
    return null;
  },
}));

const { ZonesFormView } = await import("./zones-form");

const USER = {
  id: 1,
  hrMin: null,
  hrMax: null,
  vo2max: null,
  zoneMethod: "percentMax",
  customZones: null,
} as User;

const PREVIEW: ZonesPreview = {
  range: { min: 93, max: 187, source: "ageAndSex" },
  defaultMin: 93,
  defaultMax: 187,
  defaultSource: "ageAndSex",
  resting: { bpm: 60, source: "default" },
  zones: { floor: 93, upper: [112, 130, 149, 168, 187] },
  suggested: [112, 130, 149, 168, 187],
};

function html(user: User = USER, preview: Partial<ZonesPreview> | null = {}): string {
  seen.next = 0;
  seen.fields.clear();
  seen.answer = { data: preview ? { ...PREVIEW, ...preview } : undefined };
  return renderToStaticMarkup(<ZonesFormView user={user} />);
}
const field = (id: string) => seen.fields.get(id) as Field;
const type = (id: string, value: string) => field(id).onChange({ target: { value } });
const query = () => seen.query as Query;

/** What the form asks the backend for. */
function asked(): unknown {
  void query().queryFn();
  return seen.invoke.mock.lastCall;
}
function saved(): unknown {
  void (seen.mutation as Mutation).mutationFn();
  return seen.invoke.mock.lastCall;
}

beforeEach(() => {
  seen.slots.length = 0;
  vi.clearAllMocks();
});

describe("the zones form", () => {
  it("shows the defaults as placeholders and where they come from", () => {
    const known = html();
    expect(field("zones-hrMin")).toMatchObject({ value: "", placeholder: "93" });
    expect(field("zones-hrMax")).toMatchObject({ value: "", placeholder: "187" });
    expect(known).toContain("93 bpm: half of the maximum heart rate.");
    expect(known).toContain("187 bpm: from your age and sex.");

    const unknown = html(USER, { defaultMin: 90, defaultMax: 180, defaultSource: "fallback" });
    expect(field("zones-hrMax").placeholder).toBe("180");
    expect(unknown).toContain("180 bpm: birthday or sex is missing in the profile.");
    expect(unknown).not.toContain("from your age and sex");
  });

  it("previews what is typed, and saves it at once", () => {
    html();
    expect(asked()).toEqual([
      "preview_heart_rate_zones",
      { method: "percentMax", hrMin: null, hrMax: null, zones: null },
    ]);
    type("zones-hrMin", "70");
    html();
    type("zones-hrMax", "190");
    const range = { min: 70, max: 190, source: "entered" } as const;
    const zones = { floor: 70, upper: [114, 133, 152, 171, 190] } as ZonesPreview["zones"];
    const shown = html(USER, { range, zones });
    expect(query()).toMatchObject({
      queryKey: ["zonePreview", "percentMax", 70, 190, null],
      enabled: true,
    });
    expect(asked()).toEqual([
      "preview_heart_rate_zones",
      { method: "percentMax", hrMin: 70, hrMax: 190, zones: null },
    ]);
    expect(shown).toContain("70 –");
    expect(shown).toContain(">190<");
    expect(seen.blocked).toBe(false);
    const input = { vo2max: 0, hrMin: 70, hrMax: 190, method: "percentMax", zones: undefined };
    expect(saved()).toEqual(["save_heart_rate_zones", { input }]);
  });

  it("empties a heart rate, and follows the iPhone in the other one", () => {
    const user = { ...USER, hrMin: 50, hrMax: 185 };
    html(user);
    expect(field("zones-hrMin").value).toBe("50");
    type("zones-hrMin", "");
    html({ ...user, hrMax: 186 });
    expect(field("zones-hrMin").value).toBe("");
    expect(field("zones-hrMax").value).toBe("186");
    const input = expect.objectContaining({ hrMin: null, hrMax: 186 });
    expect(saved()).toEqual(["save_heart_rate_zones", { input }]);
    // Once saved it follows it in both, and what is drawn from the zones is fetched again.
    (seen.mutation as Mutation).onSuccess(user);
    expect(seen.invalidate).toHaveBeenCalledWith({ queryKey: ["zones"] });
    html({ ...user, hrMin: 55 });
    expect(field("zones-hrMin").value).toBe("55");
  });

  it("asks for nothing and saves nothing that can't be right", () => {
    html();
    type("zones-hrMax", "19");
    expect(html()).toContain("Maximum heart rate between 120 and 230 bpm.");
    // The preview stays as it was.
    expect(query()).toMatchObject({ enabled: false, placeholderData: seen.keep });
    expect(seen.blocked).toBe(true);
    // Below the default as long as there is no maximum.
    type("zones-hrMax", "");
    html();
    type("zones-hrMin", "130");
    expect(html(USER, { defaultMax: 127 })).toContain("Must be below the maximum heart rate.");
    expect(seen.blocked).toBe(true);
    html(USER, null);
    expect(seen.blocked).toBe(true);
    html();
    expect(seen.blocked).toBe(false);
    seen.next = 0;
    seen.answer = { data: PREVIEW, isPlaceholderData: true };
    renderToStaticMarkup(<ZonesFormView user={USER} />);
    expect(seen.blocked).toBe(true);
  });

  it("suggests own bounds from the maximum until some are typed or saved", () => {
    const user = { ...USER, zoneMethod: "custom" } as User;
    const suggested = html(user);
    expect(suggested).toContain("Suggested");
    expect(suggested).toContain("93 –");
    expect(field("zone-4").value).toBe("187");
    type("zone-0", "111");
    const zones = { floor: 93, upper: [111, 130, 149, 168, 187] } as ZonesPreview["zones"];
    expect(html(user, { zones })).toContain("93 –");
    const own = [111, 130, 149, 168, 187];
    expect(query().queryKey).toEqual(["zonePreview", "custom", null, null, own]);
    expect(saved()).toEqual([
      "save_heart_rate_zones",
      { input: expect.objectContaining({ method: "custom", zones: own }) },
    ]);

    // Without a start of zone 1 while the bounds can't be right.
    type("zone-0", "200");
    expect(html(user)).not.toContain("93 –");

    seen.slots.length = 0;
    expect(html({ ...user, customZones: [110, 130, 150, 165, 185] })).not.toContain("Suggested");
    expect(field("zone-4").value).toBe("185");
  });

  it("says when zone 1 can't start at the minimum", () => {
    const late = "it only starts at its end";
    const range = { min: 130, max: 185, source: "entered" } as const;
    const zones = { floor: 111, upper: [111, 129, 148, 166, 185] } as ZonesPreview["zones"];
    expect(html(USER, { range, zones })).toContain(late);
    expect(html()).not.toContain(late);
    // Karvonen doesn't use the minimum.
    seen.slots.length = 0;
    expect(html({ ...USER, zoneMethod: "karvonen" }, { range, zones })).not.toContain(late);
  });

  it("names the resting heart rate Karvonen counts with", () => {
    const user = { ...USER, zoneMethod: "karvonen" } as User;
    expect(html(user)).toContain("a resting heart rate of 60 bpm: no usable one");
    const resting = { bpm: 48, source: "appleHealth" } as const;
    expect(html(user, { resting })).toContain("from Apple Health, 48 bpm.");
    seen.slots.length = 0;
    html();
    (seen.choose as (method: string) => void)("karvonen");
    expect(html()).toContain("resting heart rate of 60 bpm");
    expect(asked()).toEqual([
      "preview_heart_rate_zones",
      { method: "karvonen", hrMin: null, hrMax: null, zones: null },
    ]);
  });
});
