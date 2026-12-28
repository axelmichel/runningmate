import { useState } from "react";

import type { RankedEffort } from "@/bindings/RankedEffort";

/** Passes per page. */
export const PAGE_SIZE = 20;

/** A page of the passes at a time, at first the one with the first pass of activity `highlight`. */
export function usePasses(efforts: RankedEffort[], highlight?: number) {
  const pageCount = Math.max(1, Math.ceil(efforts.length / PAGE_SIZE));
  const [page, setPage] = useState(() => {
    const index = efforts.findIndex((e) => e.activityId === highlight);
    return index < 0 ? 0 : Math.floor(index / PAGE_SIZE);
  });
  // Passes can go away (an activity deleted) while they are shown.
  const current = Math.min(page, pageCount - 1);
  const shown = efforts.slice(current * PAGE_SIZE, (current + 1) * PAGE_SIZE);
  return { shown, pager: { current, pageCount, total: efforts.length, setPage } };
}
