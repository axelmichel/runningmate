import { useContext, type ReactNode } from "react";
import { createPortal } from "react-dom";

import { HeadSlotContext } from "./head-slot";

/** What a page has at the right of its head, such as a button or a search field. */
export function HeadActions({ children }: { children: ReactNode }) {
  const slot = useContext(HeadSlotContext);
  // Without a head it stands where it is.
  if (slot === undefined) return children;
  return slot && createPortal(children, slot);
}
