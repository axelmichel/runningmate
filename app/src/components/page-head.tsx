import { useContext, type ComponentProps, type ReactNode } from "react";
import { createPortal } from "react-dom";

import { cn } from "@/lib/utils";

import { HeadSlotContext } from "./head-slot";

/** What a page has at the right of its head, such as a button or a search field. */
export function HeadActions({ children }: { children: ReactNode }) {
  const slot = useContext(HeadSlotContext);
  // Without a head it stands where it is.
  if (slot === undefined) return children;
  return slot && createPortal(children, slot);
}

/** Button with a text at the right of the head; `isPrimary` for what the page is there for. */
export function HeadButton({
  isPrimary,
  className,
  ...props
}: ComponentProps<"button"> & { isPrimary?: boolean }) {
  return (
    <button
      type="button"
      className={cn(
        "flex h-11 shrink-0 items-center gap-2 rounded-[14px] border bg-card px-4 text-[15px] font-semibold whitespace-nowrap outline-none hover:bg-muted focus-visible:ring-3 focus-visible:ring-ring/50 disabled:pointer-events-none disabled:opacity-40 [&_svg]:size-[18px]",
        isPrimary && "border-primary bg-primary text-primary-foreground hover:bg-primary/90",
        className,
      )}
      {...props}
    />
  );
}
