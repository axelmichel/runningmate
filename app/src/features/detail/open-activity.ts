import { toast } from "sonner";

import { t } from "@/i18n";
import { api } from "@/lib/api";

/** A second click on the same activity within this time (ms) makes it a double click. */
export const DOUBLE_CLICK = 300;

let clicked: { id: number; timer: ReturnType<typeof setTimeout> } | null = null;

export function openActivityWindow(id: number) {
  api
    .openActivityWindow(id)
    .catch((error) =>
      toast.error(t("Could not open the window: {{error}}", { error: String(error) })),
    );
}

/**
 * A click on what opens an activity: once in this window, by `open`, twice in a window of its own.
 * The first click waits for a second, which would otherwise land on the page opened by it.
 */
export function clickActivity(id: number, open: (id: number) => void) {
  const isSecond = clicked?.id === id;
  if (clicked) clearTimeout(clicked.timer);
  clicked = null;
  if (isSecond) return openActivityWindow(id);
  const timer = setTimeout(() => {
    clicked = null;
    open(id);
  }, DOUBLE_CLICK);
  clicked = { id, timer };
}
