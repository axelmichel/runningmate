import { createContext } from "react";

/** The right of the page's head; `null` until it is there. Provided by `App`. */
export const HeadSlotContext = createContext<HTMLElement | null | undefined>(undefined);
