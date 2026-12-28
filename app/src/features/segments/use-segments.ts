import { keepPreviousData, useQuery } from "@tanstack/react-query";

import type { ViewMode } from "@/bindings/ViewMode";
import { api } from "@/lib/api";

/** The segments of a sport with `search` in their title, loaded while `enabled`. */
export function useSegments(view: ViewMode = "All", search = "", enabled = true) {
  return useQuery({
    queryKey: ["routeSegments", view, search],
    queryFn: () => api.listSegments(view, search),
    placeholderData: keepPreviousData,
    enabled,
  });
}
