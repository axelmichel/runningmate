import { renderToStaticMarkup } from "react-dom/server";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { User } from "@/bindings/User";

type Field = { id: string; value: string; onChange: (event: unknown) => void };
type Choice = { value: string; onValueChange: (value: string) => void };
type Mutation = { mutationFn: () => unknown; onSuccess: (saved: unknown) => void };

const seen = vi.hoisted(() => ({
  slots: [] as unknown[],
  next: 0,
  fields: new Map<string, unknown>(),
  options: [] as string[],
  sex: undefined as unknown,
  mutation: undefined as unknown,
  invoke: vi.fn(() => Promise.resolve()),
  invalidate: vi.fn(() => Promise.resolve()),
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
  useQueryClient: () => ({ setQueryData: () => {}, invalidateQueries: seen.invalidate }),
  useMutation: (options: unknown) => {
    seen.mutation = options;
    return { mutate: () => {}, isPending: false };
  },
}));
vi.mock("sonner", () => ({ toast: { success: () => {}, error: () => {} } }));
vi.mock("@/components/ui/input", () => ({
  Input: (props: Field) => {
    seen.fields.set(props.id, props);
    return null;
  },
}));
vi.mock("@/components/ui/select", () => ({
  Select: ({ children, ...props }: Choice & { children: React.ReactNode }) => {
    seen.sex = props;
    return children;
  },
  SelectContent: ({ children }: { children: React.ReactNode }) => children,
  SelectItem: ({ value }: { value: string }) => {
    seen.options.push(value);
    return null;
  },
  SelectTrigger: () => null,
  SelectValue: () => null,
}));

const { setLanguage } = await import("@/i18n");
const { ProfileFormView } = await import("./profile-form");

const USER = {
  id: 1,
  name: "Me",
  weight: 70,
  height: 175,
  birthday: "1980-02-29",
  gender: "female",
} as User;

function html(user: User | null): string {
  seen.next = 0;
  seen.options.length = 0;
  return renderToStaticMarkup(<ProfileFormView user={user} />);
}
const show = (user: User | null) => void html(user);
const field = (name: string) => seen.fields.get(`profile-${name}`) as Field;
const type = (name: string, value: string) => field(name).onChange({ target: { value } });
const sex = () => seen.sex as Choice;

function saved(): unknown {
  (seen.mutation as Mutation).mutationFn();
  return seen.invoke.mock.lastCall;
}

beforeEach(() => {
  seen.slots.length = 0;
  vi.clearAllMocks();
});

describe("the profile form", () => {
  it("clears the sex", () => {
    show(USER);
    expect(sex().value).toBe("female");
    expect(seen.options).toEqual(["none", "female", "male"]);
    sex().onValueChange("none");
    show(USER);
    expect(sex().value).toBe("none");
    expect(saved()).toEqual([
      "save_user",
      { input: expect.objectContaining({ gender: undefined, weight: 70 }) },
    ]);
    sex().onValueChange("male");
    show(USER);
    expect(saved()).toEqual(["save_user", { input: expect.objectContaining({ gender: "male" }) }]);
  });

  it("neither has nor saves the heart rates, which belong to the zones", () => {
    show({ ...USER, hrMin: 50, hrMax: 185 });
    expect([...seen.fields.keys()].filter((id) => id.includes("hr"))).toEqual([]);
    const [, { input }] = saved() as [string, { input: object }];
    expect(Object.keys(input).filter((key) => key.startsWith("hr"))).toEqual([]);
  });

  it("saves an emptied field as empty", () => {
    show(USER);
    type("weight", "");
    show(USER);
    expect(saved()).toEqual([
      "save_user",
      { input: expect.objectContaining({ weight: undefined, height: 175 }) },
    ]);
  });

  it("follows the iPhone in all fields that are not being edited", () => {
    show(USER);
    type("height", "176");
    const changed = { ...USER, weight: 72.1, birthday: null, gender: null } as User;
    show(changed);
    expect(field("weight").value).toBe("72.1");
    expect(field("birthday").value).toBe("");
    expect(field("height").value).toBe("176");
    // Otherwise saving would bring the old ones back.
    expect(saved()).toEqual([
      "save_user",
      {
        input: {
          name: "Me",
          weight: 72.1,
          height: 176,
          birthday: undefined,
          gender: undefined,
        },
      },
    ]);
  });

  it("shows and saves the birthday as an ISO date, written out in the app language", () => {
    for (const [language, written] of [
      ["en", "Feb 29, 1980"],
      ["de", "29.02.1980"],
      ["fr", "29 févr. 1980"],
    ]) {
      setLanguage(language);
      expect(html(USER), language).toContain(`>${written}</p>`);
    }
    setLanguage("en");
    expect(field("birthday")).toMatchObject({ type: "date", value: "1980-02-29" });
    expect(saved()).toEqual([
      "save_user",
      { input: expect.objectContaining({ birthday: "1980-02-29" }) },
    ]);
    // Nothing is written out without a whole date.
    for (const birthday of [null, "1899-02-28"]) {
      expect(html({ ...USER, birthday } as User)).not.toMatch(/1980|1899/);
    }
  });

  it("follows it in the saved fields, too", () => {
    show(USER);
    type("weight", "71");
    sex().onValueChange("male");
    show(USER);
    (seen.mutation as Mutation).onSuccess(USER);
    // Age and sex can change the default heart rates.
    expect(seen.invalidate).toHaveBeenCalledWith({ queryKey: ["zonePreview"] });
    show({ ...USER, weight: 72, gender: null });
    expect(field("weight").value).toBe("72");
    expect(sex().value).toBe("none");
  });
});
