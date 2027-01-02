import { createContext } from "react";

export type ActivitySlot = {
  /** Where the open activity is shown, over the page it was opened from. */
  element: HTMLElement | null;
  /** Tells how the open activity is closed, and `null` once there is none. */
  onOpened: (close: (() => void) | null) => void;
};

/** The place of an open activity in the main window. Provided by `App`. */
export const ActivitySlotContext = createContext<ActivitySlot>({
  element: null,
  onOpened: () => {},
});
