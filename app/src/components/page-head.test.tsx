import type { ReactNode } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { expect, it, vi } from "vitest";

const createPortal = vi.hoisted(() => vi.fn((children: ReactNode) => children));
vi.mock("react-dom", () => ({ createPortal }));

const { HeadSlotContext } = await import("./head-slot");
const { HeadActions } = await import("./page-head");

it("what a page has in its head goes to the place there, once there is one", () => {
  const show = (place: HTMLElement | null) =>
    renderToStaticMarkup(
      <HeadSlotContext value={place}>
        <HeadActions>new</HeadActions>
      </HeadSlotContext>,
    );
  expect(show(null)).toBe("");
  const place = {} as HTMLElement;
  expect(show(place)).toBe("new");
  expect(createPortal).toHaveBeenCalledExactlyOnceWith("new", place);
});
