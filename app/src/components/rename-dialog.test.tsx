import { expect, it, vi } from "vitest";

import { element, show } from "@/test/app-window";

vi.mock("react", async (original) => ({
  ...(await original<typeof import("react")>()),
  ...(await import("@/test/app-window")).hooks,
}));
vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);
vi.mock("./dialog-frame", async (original) => ({
  ...(await original<object>()),
  DialogFrame: ({ children }: { children: string }) => children,
}));

const { DialogFrame } = await import("./dialog-frame");
const { RenameDialog } = await import("./rename-dialog");

it("a name is saved without spaces around it, and not an empty one", () => {
  const onSave = vi.fn();
  const rename = (name: string) => {
    const { onChange } = element((e) => e.type === "input").props;
    (onChange as (event: object) => void)({ target: { value: name } });
    show();
    (element((e) => e.type === DialogFrame).props.onSubmit as () => void)();
  };
  const props = { title: "Rename", name: "Hill", isPending: false, onClose: () => {}, onSave };
  show(<RenameDialog {...props} />);
  rename("  ");
  expect(onSave).not.toHaveBeenCalled();
  rename(" Park ");
  expect(onSave).toHaveBeenCalledExactlyOnceWith("Park");
  show(<RenameDialog {...props} isPending />);
  rename("Lake");
  expect(onSave).toHaveBeenCalledOnce();
});
