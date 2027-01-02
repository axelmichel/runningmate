import type { ComponentProps } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { element, elements, show } from "@/test/app-window";

vi.mock("react/jsx-dev-runtime", async (original) =>
  (await import("@/test/app-window")).record(await original()),
);

const { Dialog, DialogClose, DialogContent } = await import("@/components/ui/dialog");
const { DialogFrame } = await import("./dialog-frame");

const onClose = vi.fn();
const onSubmit = vi.fn();
const NAME = "Rename";
/** Rendered as a page does it, so its content counts as an element too. */
function Page(props: Partial<ComponentProps<typeof DialogFrame>>) {
  return (
    <DialogFrame open onClose={onClose} title={NAME} {...props}>
      <input id="name" />
    </DialogFrame>
  );
}
const frame = (props: ComponentProps<typeof Page> = {}) => show(<Page {...props} />);

beforeEach(() => vi.clearAllMocks());

describe("a dialog", () => {
  it("closes when it is asked to, as by Escape", () => {
    frame();
    const change = element((e) => e.type === Dialog).props.onOpenChange as (open: boolean) => void;
    change(true);
    expect(onClose).not.toHaveBeenCalled();
    change(false);
    expect(onClose).toHaveBeenCalledOnce();
  });

  it("leaves Escape and the focus to the dialog below it", () => {
    frame();
    // `modal={false}` would let the focus out, and a handler of its own could stop Escape.
    expect(element((e) => e.type === Dialog).props).not.toHaveProperty("modal");
    const content = element((e) => e.type === DialogContent).props;
    const own = Object.keys(content).filter((name) => name.startsWith("on"));
    expect(own).toEqual([]);
  });

  it("has a title, a close button, content and buttons", () => {
    frame({ description: "For the plan", actions: <button id="save" /> });
    expect(element((e) => e.type === DialogClose).props["aria-label"]).toBe("Close");
    expect(element((e) => e.type === "footer").props.children).toMatchObject({
      props: { id: "save" },
    });
    expect(elements((e) => e.props.id === "name")).toHaveLength(1);
    expect(elements((e) => e.props.children === NAME)).toHaveLength(1);
    expect(elements((e) => e.props.children === "For the plan")).toHaveLength(1);
    expect(element((e) => e.type === DialogContent).props).not.toHaveProperty("aria-describedby");
  });

  it("leaves out what it has none of", () => {
    frame();
    expect(elements((e) => e.type === "footer" || e.type === "form")).toEqual([]);
    // Said to be missing on purpose.
    expect(element((e) => e.type === DialogContent).props).toHaveProperty("aria-describedby");
  });

  it("is a form when there is something to submit", () => {
    frame({ onSubmit });
    const event = { preventDefault: vi.fn() };
    (element((e) => e.type === "form").props.onSubmit as (e: object) => void)(event);
    expect(event.preventDefault).toHaveBeenCalledOnce();
    expect(onSubmit).toHaveBeenCalledOnce();
  });
});
