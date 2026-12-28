import { createContext, type RefObject } from "react";

/** The page's way back to the current period, for the menu and its shortcut. Provided by `App`. */
export const BackSlotContext = createContext<RefObject<(() => void) | null> | null>(null);
