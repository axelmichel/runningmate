import { X } from "lucide-react";
import type { ReactNode } from "react";

import {
  Dialog,
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogTitle,
} from "@/components/ui/dialog";
import { t } from "@/i18n";
import { cn } from "@/lib/utils";

/**
 * A dialog: title, close button, content and buttons. Escape, a click beside it and the close button
 * close it, and the focus stays inside until then. With `onSubmit` it is a form, so Return in a field
 * does what the submit button in `actions` does.
 */
export function DialogFrame({
  open,
  onClose,
  title,
  description,
  actions,
  onSubmit,
  className,
  children,
}: {
  open: boolean;
  onClose: () => void;
  title: string;
  description?: string;
  /** Buttons at the bottom, the main one last. */
  actions?: ReactNode;
  onSubmit?: () => void;
  /** For another width than 560 px. */
  className?: string;
  children?: ReactNode;
}) {
  const content = (
    <>
      <header className="flex items-start gap-3">
        <div className="grid min-w-0 flex-1 gap-1">
          <DialogTitle className="text-xl leading-[26px] font-semibold tracking-[-0.01em]">
            {title}
          </DialogTitle>
          {description && (
            <DialogDescription className="text-[13px] leading-[19px]">
              {description}
            </DialogDescription>
          )}
        </div>
        <DialogClose
          aria-label={t("Close")}
          title={t("Close")}
          className="flex size-10 shrink-0 items-center justify-center rounded-[13px] bg-muted outline-none hover:bg-muted/70 focus-visible:ring-3 focus-visible:ring-ring/50"
        >
          <X className="size-[18px]" />
        </DialogClose>
      </header>
      {/* The room around it keeps focus rings from being cut off. */}
      <div className="-m-1 min-h-0 overflow-y-auto p-1">{children}</div>
      {actions && <footer className="flex flex-wrap justify-between gap-2">{actions}</footer>}
    </>
  );
  const layout = "flex min-h-0 flex-col gap-4";
  return (
    <Dialog open={open} onOpenChange={(next) => !next && onClose()}>
      <DialogContent
        showCloseButton={false}
        // Radix warns about a missing description otherwise.
        {...(description ? {} : { "aria-describedby": undefined })}
        className={cn(
          "top-[90px] flex max-h-[calc(100svh-120px)] translate-y-0 flex-col rounded-3xl bg-page p-[22px] sm:max-w-[560px]",
          className,
        )}
      >
        {onSubmit ? (
          <form
            className={layout}
            onSubmit={(event) => {
              event.preventDefault();
              onSubmit();
            }}
          >
            {content}
          </form>
        ) : (
          <div className={layout}>{content}</div>
        )}
      </DialogContent>
    </Dialog>
  );
}

/** Classes of the buttons in `actions`. */
export const DIALOG_BUTTON = "h-11 rounded-xl px-[18px] text-[15px] font-semibold";
